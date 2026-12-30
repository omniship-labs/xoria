package dev.omniship.xoria

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.util.Base64
import android.util.Log
import java.util.UUID

/**
 * Bluetooth for nearby play, speaking with the iPhone's (XoriaBle in
 * ios/XoriaNative.swift) and with other Android phones. Each phone advertises
 * Xoria's service and scans for it at once; of two phones, the one with the
 * smaller token connects. That one writes to the inbox characteristic, the
 * other notifies on the outbox one, in chunks (XoriaBleWire).
 *
 * Android 12 and later only: before that Android asks for the player's
 * location to scan, which a board game has no business asking for.
 *
 * Android calls back on threads of its own; everything here runs on the main
 * one.
 */
@SuppressLint("MissingPermission") // allowed() is checked before the radio is used
class XoriaBle(
	private val activity: () -> Activity?,
	private val say: (op: String, fields: Array<out Pair<String, Any>>) -> Unit,
) {
	/** A link to another phone, by which side of it this phone is on. */
	private sealed class Link(val id: String) {
		val joiner = XoriaBleWire.Joiner()
		val waiting = ArrayDeque<ByteArray>()
		var mtu = XoriaBleWire.FIRST_MTU
		/** A chunk is on its way: the next one waits for Android's word. */
		var busy = false
		var tries = 0
		var up = false
	}

	/** This phone connected to the other one. */
	private class Outgoing(val address: String, val token: String) : Link("c$address") {
		var gatt: BluetoothGatt? = null
		var inbox: BluetoothGattCharacteristic? = null
		var discovering = false
	}

	/** The other phone connected to this one. */
	private class Incoming(val device: BluetoothDevice) : Link("s" + device.address) {
		var long = ByteArray(0)
	}

	private val main = Handler(Looper.getMainLooper())
	private val service = UUID.fromString(XoriaBleWire.SERVICE)
	private val inboxId = UUID.fromString(XoriaBleWire.INBOX)
	private val outboxId = UUID.fromString(XoriaBleWire.OUTBOX)

	/** The standard switch a phone writes to be notified. */
	private val switchId = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

	private var token = ""

	/** Advertising and scanning are wanted (the game's nearby screen is open). */
	private var wanted = false
	private var asked = false
	private var lastState = ""
	private var watching: BroadcastReceiver? = null
	private var scanning = false
	private var advertiser: BluetoothLeAdvertiser? = null
	private var server: BluetoothGattServer? = null
	private var outbox: BluetoothGattCharacteristic? = null
	private var served = false

	private val outgoing = HashMap<String, Outgoing>()
	private val incoming = HashMap<String, Incoming>()

	/** Phones a connection to just failed: token -> when to try again. */
	private val later = HashMap<String, Long>()

	private val context: Context?
		get() = activity()?.applicationContext

	private val adapter: BluetoothAdapter?
		get() = context?.getSystemService(BluetoothManager::class.java)?.adapter

	// What the game asks for

	/** Whether this phone can do any of this. */
	fun available(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
		context?.packageManager?.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE) == true

	fun start(token: String) {
		this.token = token.take(TOKEN_LENGTH)
		wanted = this.token.isNotEmpty()
		main.removeCallbacks(quietScan)
		if (!wanted) {
			return
		}
		if (!available()) {
			report("unsupported")
			return
		}
		watchSwitch()
		if (!allowed() && !asked) {
			// Android's own question, "nearby devices": once a run.
			asked = true
			activity()?.requestPermissions(PERMISSIONS, PERMISSION_REQUEST)
			return
		}
		startRadios()
	}

	/** The player answered Android's question. */
	fun permissionAnswered(requestCode: Int) {
		if (requestCode == PERMISSION_REQUEST) {
			startRadios()
		}
	}

	/** Back in the app, perhaps from Settings with Bluetooth now allowed. */
	fun resumed() {
		if (wanted && available()) {
			startRadios()
		}
	}

	fun stop() {
		wanted = false
		stopAdvertising()
		// Android stops answering an app that starts more than five scans in
		// half a minute, so a player going in and out keeps the one they have.
		main.removeCallbacks(quietScan)
		main.postDelayed(quietScan, SCAN_LINGER_MS)
	}

	fun close() {
		stop()
		dropLinks()
		server?.close()
		server = null
		outbox = null
		served = false
	}

	/** The app is going away. */
	fun destroy() {
		close()
		main.removeCallbacks(quietScan)
		stopScan()
		watching?.let { context?.unregisterReceiver(it) }
		watching = null
	}

	/** Tells a game that just said hello where things stand. */
	fun announce() {
		if (lastState.isNotEmpty()) {
			say("ble_state", arrayOf("state" to lastState))
		}
		for (link in outgoing.values + incoming.values) {
			if (link.up) {
				say("ble_up", arrayOf("link" to link.id))
			}
		}
	}

	fun send(to: String, data: String) {
		val link = (outgoing.values + incoming.values).firstOrNull { it.id == to && it.up } ?: return
		val bytes = try {
			Base64.decode(data, Base64.DEFAULT)
		} catch (e: IllegalArgumentException) {
			return
		}
		link.waiting.addAll(XoriaBleWire.chunks(bytes, link.mtu))
		pump(link)
	}

	// The radio

	private fun allowed(): Boolean = PERMISSIONS.all {
		context?.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
	}

	private fun report(state: String) {
		if (state != lastState) {
			lastState = state
			say("ble_state", arrayOf("state" to state))
		}
	}

	/** Follows the phone's Bluetooth switch. */
	private fun watchSwitch() {
		if (watching != null) {
			return
		}
		val receiver = object : BroadcastReceiver() {
			override fun onReceive(c: Context, i: Intent) {
				when (i.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)) {
					BluetoothAdapter.STATE_ON -> startRadios()
					BluetoothAdapter.STATE_TURNING_OFF, BluetoothAdapter.STATE_OFF -> switchedOff()
				}
			}
		}
		context?.registerReceiver(receiver, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED))
		watching = receiver
	}

	private fun switchedOff() {
		dropLinks()
		scanning = false
		advertiser = null
		server?.close()
		server = null
		outbox = null
		served = false
		report("off")
	}

	private fun startRadios() {
		if (!wanted) {
			return
		}
		if (!allowed()) {
			report("unauthorized")
			return
		}
		val radio = adapter
		if (radio == null || !radio.isEnabled) {
			report("off")
			return
		}
		report("on")
		serve()
		startAdvertising()
		startScan()
	}

	private fun startScan() {
		val scanner = adapter?.bluetoothLeScanner
		if (scanning || scanner == null) {
			return
		}
		scanning = true
		scanner.startScan(
			listOf(ScanFilter.Builder().setServiceUuid(ParcelUuid(service)).build()),
			ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),
			scans)
	}

	private val quietScan = Runnable { stopScan() }

	private fun stopScan() {
		if (scanning && allowed()) {
			adapter?.bluetoothLeScanner?.stopScan(scans)
		}
		scanning = false
	}

	private val scans = object : ScanCallback() {
		override fun onScanResult(callbackType: Int, result: ScanResult) {
			main.post { seen(result) }
		}

		override fun onScanFailed(errorCode: Int) {
			Log.w(TAG, "Can't scan: $errorCode")
			main.post {
				scanning = false
				main.postDelayed({ startRadios() }, SCAN_RETRY_MS)
			}
		}
	}

	/** Advertises once the service is up, and only while it is wanted. */
	private fun startAdvertising() {
		val by = adapter?.bluetoothLeAdvertiser
		if (!wanted || !served || advertiser != null || by == null) {
			return
		}
		advertiser = by
		val settings = AdvertiseSettings.Builder()
			.setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
			.setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
			.setConnectable(true).build()
		// 31 bytes each: the service's id fills most of the first, and its id
		// again with the token fits the second to the byte.
		val first = AdvertiseData.Builder().addServiceUuid(ParcelUuid(service)).build()
		val second = AdvertiseData.Builder()
			.addServiceData(ParcelUuid(service), token.toByteArray(Charsets.US_ASCII)).build()
		by.startAdvertising(settings, first, second, adverts)
	}

	private fun stopAdvertising() {
		if (advertiser != null && allowed() && adapter?.isEnabled == true) {
			advertiser?.stopAdvertising(adverts)
		}
		advertiser = null
	}

	private val adverts = object : AdvertiseCallback() {
		override fun onStartFailure(errorCode: Int) {
			Log.w(TAG, "Can't advertise: $errorCode")
			main.post {
				if (errorCode != ADVERTISE_FAILED_ALREADY_STARTED) {
					advertiser = null
				}
			}
		}
	}

	// Links

	private fun linkUp(link: Link) {
		if (!link.up) {
			link.up = true
			say("ble_up", arrayOf("link" to link.id))
		}
	}

	private fun linkDown(link: Link) {
		link.waiting.clear()
		if (link.up) {
			link.up = false
			say("ble_down", arrayOf("link" to link.id))
		}
	}

	private fun dropLinks() {
		for (link in outgoing.values.toList()) {
			forget(link, false)
		}
		for (link in incoming.values.toList()) {
			if (allowed()) {
				server?.cancelConnection(link.device)
			}
			incoming.remove(link.device.address)
			linkDown(link)
		}
		later.clear()
	}

	private fun received(link: Link, chunk: ByteArray) {
		val whole = link.joiner.add(chunk) ?: return
		say("ble_data", arrayOf("link" to link.id, "data" to Base64.encodeToString(whole, Base64.NO_WRAP)))
	}

	/** Sends a link's next chunk, once the one before it has gone. */
	private fun pump(link: Link) {
		if (link.busy || !link.up || !allowed()) {
			return
		}
		val chunk = link.waiting.firstOrNull() ?: return
		link.busy = true
		val sent = when (link) {
			is Outgoing -> write(link, chunk)
			is Incoming -> notify(link, chunk)
		}
		if (sent) {
			link.waiting.removeFirst()
			link.tries = 0
			return
		}
		// Android is still busy with something else on this link.
		link.tries++
		if (link.tries > MAX_TRIES) {
			drop(link)
			return
		}
		main.postDelayed({
			link.busy = false
			pump(link)
		}, BUSY_RETRY_MS)
	}

	private fun gone(link: Link, ok: Boolean) {
		link.busy = false
		if (ok) {
			pump(link)
		} else {
			drop(link)
		}
	}

	private fun drop(link: Link) {
		when (link) {
			is Outgoing -> forget(link, true)
			is Incoming -> {
				server?.cancelConnection(link.device)
				incoming.remove(link.device.address)
				linkDown(link)
			}
		}
	}

	// Connecting to another phone

	private fun seen(result: ScanResult) {
		if (!wanted || !allowed()) {
			return
		}
		val record = result.scanRecord ?: return
		val theirs = XoriaBleWire.token(record.deviceName, record.getServiceData(ParcelUuid(service)))
		if (!XoriaBleWire.connects(token, theirs, advertiser != null)) {
			return
		}
		// A phone changes its address now and then, so its token says whether
		// there is a link to it already.
		val address = result.device.address
		if (outgoing.containsKey(address) || outgoing.values.any { it.token == theirs }) {
			return
		}
		if (System.currentTimeMillis() < (later[theirs] ?: 0L)) {
			return
		}
		val link = Outgoing(address, theirs)
		outgoing[address] = link
		link.gatt = result.device.connectGatt(context, false, Calls(link), BluetoothDevice.TRANSPORT_LE)
		main.postDelayed({
			if (outgoing[address] === link && !link.up) {
				forget(link, true)
			}
		}, CONNECT_TIMEOUT_MS)
	}

	private fun forget(link: Outgoing, retryLater: Boolean) {
		if (outgoing[link.address] === link) {
			outgoing.remove(link.address)
		}
		if (retryLater) {
			later[link.token] = System.currentTimeMillis() + RECONNECT_MS
		}
		if (allowed()) {
			link.gatt?.disconnect()
			link.gatt?.close()
		}
		link.gatt = null
		linkDown(link)
	}

	private fun discover(link: Outgoing) {
		if (!link.discovering) {
			link.discovering = true
			if (link.gatt?.discoverServices() != true) {
				forget(link, true)
			}
		}
	}

	/** Found the service: asks to be told what the other phone says. */
	private fun subscribe(link: Outgoing) {
		val gatt = link.gatt
		val found = gatt?.getService(service)
		val out = found?.getCharacteristic(outboxId)
		val switch = out?.getDescriptor(switchId)
		link.inbox = found?.getCharacteristic(inboxId)
		if (gatt == null || out == null || switch == null || link.inbox == null ||
			!gatt.setCharacteristicNotification(out, true) ||
			!writeSwitch(gatt, switch)
		) {
			forget(link, true)
		}
	}

	private fun writeSwitch(gatt: BluetoothGatt, switch: BluetoothGattDescriptor): Boolean {
		val on = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			return gatt.writeDescriptor(switch, on) == BluetoothStatusCodes.SUCCESS
		}
		@Suppress("DEPRECATION")
		return switch.setValue(on) && gatt.writeDescriptor(switch)
	}

	private fun write(link: Outgoing, chunk: ByteArray): Boolean {
		val gatt = link.gatt ?: return false
		val inbox = link.inbox ?: return false
		val kind = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			return gatt.writeCharacteristic(inbox, chunk, kind) == BluetoothStatusCodes.SUCCESS
		}
		inbox.writeType = kind
		@Suppress("DEPRECATION")
		return inbox.setValue(chunk) && gatt.writeCharacteristic(inbox)
	}

	/** Android's word on a link this phone opened. */
	private inner class Calls(private val link: Outgoing) : BluetoothGattCallback() {
		private fun onMain(what: () -> Unit) {
			main.post {
				if (outgoing[link.address] === link) {
					what()
				}
			}
		}

		override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) = onMain {
			link.gatt = gatt
			if (status != BluetoothGatt.GATT_SUCCESS || newState == BluetoothProfile.STATE_DISCONNECTED) {
				forget(link, true)
			} else if (newState == BluetoothProfile.STATE_CONNECTED) {
				// Room for a whole move in one packet; then look for the service.
				if (!gatt.requestMtu(WANTED_MTU)) {
					discover(link)
				}
			}
		}

		override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) = onMain {
			if (status == BluetoothGatt.GATT_SUCCESS) {
				link.mtu = mtu
			}
			discover(link)
		}

		override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) = onMain { subscribe(link) }

		override fun onDescriptorWrite(gatt: BluetoothGatt, d: BluetoothGattDescriptor, status: Int) = onMain {
			if (status == BluetoothGatt.GATT_SUCCESS) {
				linkUp(link)
				pump(link)
			} else {
				forget(link, true)
			}
		}

		override fun onCharacteristicWrite(gatt: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) =
			onMain { gone(link, status == BluetoothGatt.GATT_SUCCESS) }

		// Android 13 and later call this one, earlier ones the one after it.
		override fun onCharacteristicChanged(gatt: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray) =
			onMain { received(link, value) }

		@Deprecated("Android 12 calls it")
		override fun onCharacteristicChanged(gatt: BluetoothGatt, c: BluetoothGattCharacteristic) {
			@Suppress("DEPRECATION")
			val value = c.value ?: return
			onMain { received(link, value) }
		}
	}

	// Being connected to by another phone

	private fun serve() {
		if (server != null) {
			return
		}
		val manager = context?.getSystemService(BluetoothManager::class.java) ?: return
		val opened = manager.openGattServer(context, serving) ?: return
		val inbox = BluetoothGattCharacteristic(inboxId,
			BluetoothGattCharacteristic.PROPERTY_WRITE, BluetoothGattCharacteristic.PERMISSION_WRITE)
		val out = BluetoothGattCharacteristic(outboxId,
			BluetoothGattCharacteristic.PROPERTY_NOTIFY, BluetoothGattCharacteristic.PERMISSION_READ)
		out.addDescriptor(BluetoothGattDescriptor(switchId,
			BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE))
		val offered = BluetoothGattService(service, BluetoothGattService.SERVICE_TYPE_PRIMARY)
		offered.addCharacteristic(inbox)
		offered.addCharacteristic(out)
		server = opened
		outbox = out
		opened.addService(offered)
	}

	private fun notify(link: Incoming, chunk: ByteArray): Boolean {
		val out = outbox ?: return false
		val by = server ?: return false
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			return by.notifyCharacteristicChanged(link.device, out, false, chunk) == BluetoothStatusCodes.SUCCESS
		}
		@Suppress("DEPRECATION")
		return out.setValue(chunk) && by.notifyCharacteristicChanged(link.device, out, false)
	}

	/** Phones that haven't asked to be notified yet, by address: their mtu. */
	private val mtus = HashMap<String, Int>()

	private val serving = object : BluetoothGattServerCallback() {
		override fun onServiceAdded(status: Int, added: BluetoothGattService) {
			main.post {
				served = status == BluetoothGatt.GATT_SUCCESS && server != null
				startAdvertising()
			}
		}

		// Also told of the links this phone opened itself, which matter only
		// once the other side subscribes: a phone never does both.
		override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) {
			if (newState != BluetoothProfile.STATE_DISCONNECTED) {
				return
			}
			main.post {
				mtus.remove(device.address)
				incoming.remove(device.address)?.let { linkDown(it) }
			}
		}

		override fun onMtuChanged(device: BluetoothDevice, mtu: Int) {
			main.post {
				mtus[device.address] = mtu
				incoming[device.address]?.mtu = mtu
			}
		}

		override fun onDescriptorWriteRequest(device: BluetoothDevice, requestId: Int, d: BluetoothGattDescriptor,
			preparedWrite: Boolean, responseNeeded: Boolean, offset: Int, value: ByteArray?) {
			main.post {
				val known = d.uuid == switchId && d.characteristic?.uuid == outboxId
				if (responseNeeded) {
					answer(device, requestId, known, offset, value)
				}
				if (known && value != null && value.isNotEmpty()) {
					subscribed(device, value[0].toInt() and 1 != 0)
				}
			}
		}

		override fun onDescriptorReadRequest(device: BluetoothDevice, requestId: Int, offset: Int,
			d: BluetoothGattDescriptor) {
			main.post {
				val on = incoming.containsKey(device.address)
				answer(device, requestId, true, offset, byteArrayOf(if (on) 1 else 0, 0))
			}
		}

		override fun onCharacteristicWriteRequest(device: BluetoothDevice, requestId: Int,
			c: BluetoothGattCharacteristic, preparedWrite: Boolean, responseNeeded: Boolean, offset: Int,
			value: ByteArray?) {
			main.post {
				val link = incoming[device.address]
				val ok = link != null && c.uuid == inboxId && value != null &&
					(!preparedWrite || offset == link.long.size && offset + value.size <= XoriaBleWire.MAX_VALUE)
				if (responseNeeded) {
					answer(device, requestId, ok, offset, value)
				}
				if (ok) {
					// A chunk too long for one packet comes in parts.
					if (preparedWrite) {
						link.long += value
					} else {
						received(link, value)
					}
				}
			}
		}

		override fun onExecuteWrite(device: BluetoothDevice, requestId: Int, execute: Boolean) {
			main.post {
				answer(device, requestId, true, 0, null)
				val link = incoming[device.address]
				if (link != null) {
					val chunk = link.long
					link.long = ByteArray(0)
					if (execute) {
						received(link, chunk)
					}
				}
			}
		}

		override fun onNotificationSent(device: BluetoothDevice, status: Int) {
			main.post { incoming[device.address]?.let { gone(it, status == BluetoothGatt.GATT_SUCCESS) } }
		}
	}

	private fun answer(device: BluetoothDevice, requestId: Int, ok: Boolean, offset: Int, value: ByteArray?) {
		if (allowed()) {
			server?.sendResponse(device, requestId,
				if (ok) BluetoothGatt.GATT_SUCCESS else BluetoothGatt.GATT_FAILURE, offset, value)
		}
	}

	private fun subscribed(device: BluetoothDevice, on: Boolean) {
		if (!on) {
			incoming.remove(device.address)?.let { linkDown(it) }
			return
		}
		val link = incoming.getOrPut(device.address) { Incoming(device) }
		link.mtu = mtus[device.address] ?: XoriaBleWire.FIRST_MTU
		linkUp(link)
	}

	companion object {
		private const val TAG = "XoriaBle"
		private const val PERMISSION_REQUEST = 0x5870
		/** What is left for it beside the service's id in one advert. */
		private const val TOKEN_LENGTH = 12
		private const val WANTED_MTU = 517
		private const val CONNECT_TIMEOUT_MS = 12000L
		private const val RECONNECT_MS = 2000L
		private const val SCAN_LINGER_MS = 8000L
		private const val SCAN_RETRY_MS = 10000L
		private const val BUSY_RETRY_MS = 15L
		private const val MAX_TRIES = 200

		private val PERMISSIONS = arrayOf(
			Manifest.permission.BLUETOOTH_SCAN,
			Manifest.permission.BLUETOOTH_ADVERTISE,
			Manifest.permission.BLUETOOTH_CONNECT,
		)
	}
}
