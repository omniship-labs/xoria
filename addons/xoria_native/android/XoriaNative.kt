package dev.omniship.xoria

// XoriaNative bridge: Xoria's own code in the Android app.
//
// Godot's Android build compiles these files with the rest of the app: the
// export step (addons/xoria_native/android_export.gd) copies them into the
// build template, so there is no prebuilt library. The game reaches this class
// as the engine singleton "XoriaNative" (net/native_bridge.gd) and speaks the
// same messages as with the iPhone's code (ios/XoriaNative.swift): one JSON
// object a line, the game's through send(), this side's through take(), which
// the game calls every frame.
//
// From the game:
//   {"op":"hello"}                       the game is up
//   {"op":"share","text":..,"url":..}    open the share sheet
//   {"op":"ble_start","token":..}        advertise and scan (nearby play)
//   {"op":"ble_stop"}                    stop both
//   {"op":"ble_close"}                   also drop every Bluetooth link
//   {"op":"ble_send","link":..,"data":..}  base64 bytes to one link
// To the game:
//   {"op":"ready","features":[..]}       the answer to hello
//   {"op":"link","url":..}               an invite link opened the app
//   {"op":"shared","done":true|false}    an app was picked in the sheet, or not
//   {"op":"ble_state","state":..}        on, off, unauthorized or unsupported
//   {"op":"ble_up"|"ble_down","link":..}  a Bluetooth link opened / closed
//   {"op":"ble_data","link":..,"data":..}  base64 bytes from one link

import android.app.Activity
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

class XoriaNative(godot: Godot) : GodotPlugin(godot) {
	private val outbox = XoriaOutbox()
	private val main = Handler(Looper.getMainLooper())
	private val ble = XoriaBle({ activity }, ::say)
	private var greeted = false

	/** An invite link that arrived before the game said hello. */
	private var pendingLink: String? = null

	/** The share sheet is open and nothing has been picked in it yet. */
	private var sharing = false
	private var picked: BroadcastReceiver? = null

	override fun getPluginName(): String = "XoriaNative"

	/** A message from the game. It arrives on the game's thread. */
	@UsedByGodot
	fun send(line: String) {
		val message = try {
			JSONObject(line)
		} catch (e: JSONException) {
			return
		}
		main.post { handle(message) }
	}

	/** What this side has said since the last call, a line each. */
	@UsedByGodot
	fun take(): String = outbox.take()

	private fun say(op: String, vararg fields: Pair<String, Any>) {
		val message = JSONObject().put("op", op)
		for ((key, value) in fields) {
			message.put(key, value)
		}
		outbox.add(message.toString())
	}

	private fun handle(message: JSONObject) {
		when (message.optString("op")) {
			"hello" -> {
				greeted = true
				val features = listOf("share", "links") + if (ble.available()) listOf("ble") else emptyList()
				say("ready", "features" to JSONArray(features))
				pendingLink?.let { say("link", "url" to it) }
				pendingLink = null
				ble.announce()
			}
			"share" -> share(message.optString("text"), message.optString("url"))
			"ble_start" -> ble.start(message.optString("token"))
			"ble_stop" -> ble.stop()
			"ble_close" -> ble.close()
			"ble_send" -> ble.send(message.optString("link"), message.optString("data"))
		}
	}

	// Invite links

	override fun onMainCreate(activity: Activity?): View? {
		readLink(activity?.intent)
		return null
	}

	/** Android hands a link to an app that is already open just before this. */
	override fun onMainResume() {
		readLink(activity?.intent)
		ble.resumed()
	}

	override fun onMainRequestPermissionsResult(requestCode: Int, permissions: Array<out String>?,
		grantResults: IntArray?) {
		ble.permissionAnswered(requestCode)
	}

	override fun onMainDestroy() {
		forgetPicked()
		ble.destroy()
	}

	/** Passes on the link the app was opened with, once. */
	private fun readLink(intent: Intent?) {
		if (intent == null || intent.action != Intent.ACTION_VIEW) {
			return
		}
		val url = intent.dataString ?: return
		// Opening the app from the recent apps brings its last link back.
		val again = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
		intent.action = Intent.ACTION_MAIN
		intent.data = null
		if (again || !XoriaLinks.isOurs(url)) {
			return
		}
		if (greeted) {
			say("link", "url" to url)
		} else {
			pendingLink = url
		}
	}

	// The share sheet

	private fun share(text: String, url: String) {
		val on = activity
		if (on == null || (text.isEmpty() && url.isEmpty())) {
			say("shared", "done" to false)
			return
		}
		val words = listOf(text, url).filter { it.isNotEmpty() }.joinToString("\n\n")
		val sending = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, words)
		sharing = true
		try {
			on.startActivityForResult(
				Intent.createChooser(sending, null, whenPicked(on).intentSender), SHARE_REQUEST)
		} catch (e: ActivityNotFoundException) {
			Log.w(TAG, "No share sheet", e)
			sheetDone(false)
		}
	}

	/** Android tells this which app was picked in the sheet. */
	private fun whenPicked(context: Context): PendingIntent {
		forgetPicked()
		val action = context.packageName + ".SHARE_PICKED"
		val receiver = object : BroadcastReceiver() {
			override fun onReceive(c: Context, i: Intent) = sheetDone(true)
		}
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			context.applicationContext.registerReceiver(receiver, IntentFilter(action), Context.RECEIVER_NOT_EXPORTED)
		} else {
			@Suppress("UnspecifiedRegisterReceiverFlag")
			context.applicationContext.registerReceiver(receiver, IntentFilter(action))
		}
		picked = receiver
		// Android adds the app that was picked to the intent, so it can't be
		// an immutable one.
		val flags = PendingIntent.FLAG_UPDATE_CURRENT or
			if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
		return PendingIntent.getBroadcast(context, 0, Intent(action).setPackage(context.packageName), flags)
	}

	/** The sheet closed. Which app was picked may be told a moment later. */
	override fun onMainActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
		if (requestCode == SHARE_REQUEST) {
			main.postDelayed({ sheetDone(false) }, PICKED_WAIT_MS)
		}
	}

	private fun sheetDone(done: Boolean) {
		if (!sharing) {
			return
		}
		sharing = false
		forgetPicked()
		say("shared", "done" to done)
	}

	private fun forgetPicked() {
		picked?.let { activity?.applicationContext?.unregisterReceiver(it) }
		picked = null
	}

	companion object {
		private const val TAG = "XoriaNative"
		private const val SHARE_REQUEST = 0x586f
		private const val PICKED_WAIT_MS = 700L
	}
}
