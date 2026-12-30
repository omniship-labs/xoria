// Bluetooth for nearby play on iPhone and iPad, and on the Mac. On iPhone and
// iPad the export puts it after XoriaNative.swift (export_plugin.gd); on the Mac
// it is compiled into the small program beside the game (native/bluetooth/mac).
// Each has a class XoriaNative, whose send() passes a message to the game.

import CoreBluetooth
import Foundation

/// Each device is both a Bluetooth peripheral (it advertises Xoria's service,
/// named "X" and the game's short token) and a central (it scans for the
/// service). Of two phones, the one with the smaller token connects, so a
/// pair has one link. A central writes to the inbox characteristic; a
/// peripheral notifies on the outbox one. Each chunk starts with one byte, 1
/// when more of the same message follows and 0 on its last chunk, so a
/// message of any length goes over in pieces that fit the link.
///
/// Android phones speak the same way (android/XoriaBle.kt), but can't choose
/// the name they advertise, so theirs is in the service's data.
final class XoriaBle: NSObject, CBCentralManagerDelegate, CBPeripheralManagerDelegate, CBPeripheralDelegate {
	static let service = CBUUID(string: "8F3A1C20-6B5E-4D7A-9C41-2E7B0D5A6F10")
	static let inboxUUID = CBUUID(string: "8F3A1C21-6B5E-4D7A-9C41-2E7B0D5A6F10")
	static let outboxUUID = CBUUID(string: "8F3A1C22-6B5E-4D7A-9C41-2E7B0D5A6F10")
	/// A message longer than this (put together from its chunks) is dropped.
	static let maxMessage = 64 * 1024
	/// The longest value Bluetooth allows, whatever the link can carry.
	static let maxValue = 512

	private weak var native: XoriaNative?
	private var central: CBCentralManager?
	private var peripheralManager: CBPeripheralManager?
	private var outbox: CBMutableCharacteristic?
	private var serviceAdded = false
	private var token = ""
	/// Advertising and scanning are wanted (the game's nearby screen is open).
	private var wanted = false
	private var lastState = ""

	/// Links where this phone is the central: the other phone, its inbox once
	/// found, and chunks waiting to be written.
	private var peripherals: [UUID: CBPeripheral] = [:]
	/// Their tokens. An Android phone goes by a new id every few minutes, so
	/// this says whether there is a link to it already.
	private var tokens: [UUID: String] = [:]
	private var inboxes: [UUID: CBCharacteristic] = [:]
	private var writeQueue: [UUID: [Data]] = [:]
	private var writing: Set<UUID> = []
	/// Links where this phone is the peripheral: the central that subscribed.
	private var centrals: [UUID: CBCentral] = [:]
	private var notifyQueue: [(UUID, Data)] = []
	/// Chunks of a message still coming, by link.
	private var partial: [UUID: Data] = [:]
	private var up: Set<UUID> = []

	init(native: XoriaNative) {
		self.native = native
	}

	func start(token: String) {
		self.token = String(token.prefix(16))
		wanted = !self.token.isEmpty
		// The first use asks for Bluetooth (NSBluetoothAlwaysUsageDescription).
		if central == nil {
			central = CBCentralManager(delegate: self, queue: .main)
		}
		if peripheralManager == nil {
			peripheralManager = CBPeripheralManager(delegate: self, queue: .main)
		}
		startRadios()
	}

	func stop() {
		wanted = false
		central?.stopScan()
		peripheralManager?.stopAdvertising()
	}

	func close() {
		stop()
		for p in peripherals.values {
			central?.cancelPeripheralConnection(p)
		}
		for id in Array(up) {
			linkDown(id)
		}
		peripherals.removeAll()
		tokens.removeAll()
		inboxes.removeAll()
		centrals.removeAll()
	}

	/// Tells a game that just connected where Bluetooth stands.
	func announce() {
		if !lastState.isEmpty {
			native?.send(["op": "ble_state", "state": lastState])
		}
		for id in up {
			native?.send(["op": "ble_up", "link": id.uuidString])
		}
	}

	func send(_ data: Data, to link: String) {
		guard let id = UUID(uuidString: link) else {
			return
		}
		if let p = peripherals[id], inboxes[id] != nil {
			let size = min(XoriaBle.maxValue, max(20, p.maximumWriteValueLength(for: .withResponse))) - 1
			writeQueue[id, default: []].append(contentsOf: XoriaBle.chunks(data, size))
			pumpWrites(id)
		} else if let c = centrals[id] {
			let size = min(XoriaBle.maxValue, max(20, c.maximumUpdateValueLength)) - 1
			for chunk in XoriaBle.chunks(data, size) {
				notifyQueue.append((id, chunk))
			}
			pumpNotify()
		}
	}

	static func chunks(_ data: Data, _ size: Int) -> [Data] {
		var out: [Data] = []
		var start = data.startIndex
		repeat {
			let end = min(data.endIndex, start + size)
			var chunk = Data([UInt8(end < data.endIndex ? 1 : 0)])
			chunk.append(data.subdata(in: start..<end))
			out.append(chunk)
			start = end
		} while start < data.endIndex
		return out
	}

	private func startRadios() {
		guard wanted else {
			return
		}
		if let c = central, c.state == .poweredOn, !c.isScanning {
			c.scanForPeripherals(withServices: [XoriaBle.service],
				options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
		}
		if let pm = peripheralManager, pm.state == .poweredOn {
			if !serviceAdded {
				let inbox = CBMutableCharacteristic(type: XoriaBle.inboxUUID, properties: [.write],
					value: nil, permissions: [.writeable])
				let out = CBMutableCharacteristic(type: XoriaBle.outboxUUID, properties: [.notify],
					value: nil, permissions: [.readable])
				let svc = CBMutableService(type: XoriaBle.service, primary: true)
				svc.characteristics = [inbox, out]
				outbox = out
				serviceAdded = true
				pm.add(svc)
				return // advertises once the service is added
			}
			if !pm.isAdvertising {
				pm.startAdvertising([
					CBAdvertisementDataServiceUUIDsKey: [XoriaBle.service],
					CBAdvertisementDataLocalNameKey: "X" + token,
				])
			}
		}
	}

	private func report(_ state: CBManagerState) {
		var text: String
		switch state {
		case .poweredOn: text = "on"
		case .poweredOff: text = "off"
		case .unauthorized: text = "unauthorized"
		case .unsupported: text = "unsupported"
		case .resetting: text = "resetting"
		default: text = "unknown"
		}
		if CBManager.authorization == .denied || CBManager.authorization == .restricted {
			text = "unauthorized"
		}
		if text != lastState {
			lastState = text
			native?.send(["op": "ble_state", "state": text])
		}
	}

	private func linkUp(_ id: UUID) {
		if up.insert(id).inserted {
			native?.send(["op": "ble_up", "link": id.uuidString])
		}
	}

	private func linkDown(_ id: UUID) {
		partial.removeValue(forKey: id)
		writeQueue.removeValue(forKey: id)
		writing.remove(id)
		notifyQueue.removeAll(where: { $0.0 == id })
		if up.remove(id) != nil {
			native?.send(["op": "ble_down", "link": id.uuidString])
		}
	}

	private func forgetPeripheral(_ id: UUID) {
		peripherals.removeValue(forKey: id)
		tokens.removeValue(forKey: id)
		inboxes.removeValue(forKey: id)
		linkDown(id)
	}

	private func received(_ chunk: Data, from id: UUID) {
		guard let more = chunk.first else {
			return
		}
		var message = partial[id] ?? Data()
		message.append(chunk.dropFirst())
		if message.count > XoriaBle.maxMessage {
			partial.removeValue(forKey: id)
			return
		}
		if more != 0 {
			partial[id] = message
			return
		}
		partial.removeValue(forKey: id)
		native?.send(["op": "ble_data", "link": id.uuidString, "data": message.base64EncodedString()])
	}

	private func pumpWrites(_ id: UUID) {
		guard !writing.contains(id), var queue = writeQueue[id], !queue.isEmpty,
			let p = peripherals[id], let inbox = inboxes[id]
		else {
			return
		}
		let chunk = queue.removeFirst()
		writeQueue[id] = queue
		writing.insert(id)
		p.writeValue(chunk, for: inbox, type: .withResponse)
	}

	private func pumpNotify() {
		guard let pm = peripheralManager, let out = outbox else {
			notifyQueue.removeAll()
			return
		}
		while let (id, chunk) = notifyQueue.first {
			guard let c = centrals[id] else {
				notifyQueue.removeFirst()
				continue
			}
			if !pm.updateValue(chunk, for: out, onSubscribedCentrals: [c]) {
				return // peripheralManagerIsReady(toUpdateSubscribers:) carries on
			}
			notifyQueue.removeFirst()
		}
	}

	// MARK: Central: finding and connecting to other phones

	func centralManagerDidUpdateState(_ c: CBCentralManager) {
		report(c.state)
		if c.state == .poweredOn {
			startRadios()
		} else {
			for id in Array(peripherals.keys) {
				forgetPeripheral(id)
			}
		}
	}

	func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
		advertisementData: [String: Any], rssi RSSI: NSNumber)
	{
		guard wanted, peripherals[p.identifier] == nil else {
			return
		}
		let theirs = XoriaBle.token(advertisementData)
		// The phone with the smaller token connects; the other one waits.
		guard !theirs.isEmpty, token < theirs, !tokens.values.contains(theirs) else {
			return
		}
		peripherals[p.identifier] = p
		tokens[p.identifier] = theirs
		p.delegate = self
		c.connect(p, options: nil)
	}

	/// The other phone's token: in the service's data from an Android phone,
	/// in the name from an iPhone ("X" and the token, cut short to what fits).
	static func token(_ advertised: [String: Any]) -> String {
		if let data = advertised[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
			let raw = data[XoriaBle.service], let text = String(data: raw, encoding: .ascii)
		{
			return text
		}
		guard let name = advertised[CBAdvertisementDataLocalNameKey] as? String, name.hasPrefix("X") else {
			return ""
		}
		return String(name.dropFirst())
	}

	func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
		p.discoverServices([XoriaBle.service])
	}

	func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
		forgetPeripheral(p.identifier)
	}

	func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
		forgetPeripheral(p.identifier)
	}

	func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
		guard error == nil, let svc = p.services?.first(where: { $0.uuid == XoriaBle.service }) else {
			central?.cancelPeripheralConnection(p)
			return
		}
		p.discoverCharacteristics([XoriaBle.inboxUUID, XoriaBle.outboxUUID], for: svc)
	}

	func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor svc: CBService, error: Error?) {
		guard error == nil, let chars = svc.characteristics,
			let inbox = chars.first(where: { $0.uuid == XoriaBle.inboxUUID }),
			let out = chars.first(where: { $0.uuid == XoriaBle.outboxUUID })
		else {
			central?.cancelPeripheralConnection(p)
			return
		}
		inboxes[p.identifier] = inbox
		p.setNotifyValue(true, for: out)
	}

	func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
		if error == nil && ch.isNotifying {
			linkUp(p.identifier)
		} else {
			central?.cancelPeripheralConnection(p)
		}
	}

	func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
		guard error == nil, ch.uuid == XoriaBle.outboxUUID, let value = ch.value else {
			return
		}
		received(value, from: p.identifier)
	}

	func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
		writing.remove(p.identifier)
		if error != nil {
			central?.cancelPeripheralConnection(p)
			return
		}
		pumpWrites(p.identifier)
	}

	// MARK: Peripheral: being found and connected to

	func peripheralManagerDidUpdateState(_ pm: CBPeripheralManager) {
		report(pm.state)
		if pm.state == .poweredOn {
			startRadios()
		} else {
			// Bluetooth went off: the service has to be added again.
			serviceAdded = false
			outbox = nil
			for id in Array(centrals.keys) {
				centrals.removeValue(forKey: id)
				linkDown(id)
			}
		}
	}

	func peripheralManager(_ pm: CBPeripheralManager, didAdd service: CBService, error: Error?) {
		if error != nil {
			serviceAdded = false
			return
		}
		startRadios()
	}

	func peripheralManager(_ pm: CBPeripheralManager, central: CBCentral, didSubscribeTo ch: CBCharacteristic) {
		guard ch.uuid == XoriaBle.outboxUUID else {
			return
		}
		centrals[central.identifier] = central
		linkUp(central.identifier)
	}

	func peripheralManager(_ pm: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom ch: CBCharacteristic) {
		guard ch.uuid == XoriaBle.outboxUUID else {
			return
		}
		centrals.removeValue(forKey: central.identifier)
		linkDown(central.identifier)
	}

	func peripheralManager(_ pm: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
		for request in requests where request.characteristic.uuid == XoriaBle.inboxUUID {
			if let value = request.value {
				received(value, from: request.central.identifier)
			}
		}
		if let first = requests.first {
			pm.respond(to: first, withResult: .success)
		}
	}

	func peripheralManagerIsReady(toUpdateSubscribers pm: CBPeripheralManager) {
		pumpNotify()
	}
}
