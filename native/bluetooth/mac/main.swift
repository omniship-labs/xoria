// Xoria's Bluetooth on the Mac (../README.md): the same small program as on
// Windows and Linux, with the iPhone's own Bluetooth code in it
// (addons/xoria_native/ios/XoriaBle.swift). A Mac advertises too, so Macs find
// each other as well as phones, and Windows and Linux computers find Macs.
//
// The game starts it and the two talk through its input and output, one JSON
// object per line. No socket: the Mac App Store app may not listen on one. It
// ends when the game does, because its input closes.

import Foundation

/// The line to the game: one JSON object per line.
final class XoriaNative {
	private var buffer = Data()
	private var source: DispatchSourceRead?
	private lazy var ble = XoriaBle(native: self)

	func listen() {
		let reading = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
		reading.setEventHandler { [weak self] in self?.read() }
		source = reading
		reading.resume()
	}

	func send(_ message: [String: Any]) {
		guard var line = try? JSONSerialization.data(withJSONObject: message) else {
			return
		}
		line.append(10)
		line.withUnsafeBytes { bytes in
			var sent = 0
			while sent < bytes.count {
				let n = write(STDOUT_FILENO, bytes.baseAddress! + sent, bytes.count - sent)
				if n <= 0 {
					if n < 0 && errno == EINTR {
						continue
					}
					exit(0) // the game is gone
				}
				sent += n
			}
		}
	}

	private func read() {
		var chunk = [UInt8](repeating: 0, count: 65536)
		let n = Darwin.read(STDIN_FILENO, &chunk, chunk.count)
		if n <= 0 {
			if n < 0 && errno == EINTR {
				return
			}
			ble.close()
			exit(0) // the game is gone
		}
		buffer.append(contentsOf: chunk[0..<n])
		while let end = buffer.firstIndex(of: 10) {
			let line = buffer.subdata(in: buffer.startIndex..<end)
			buffer.removeSubrange(buffer.startIndex...end)
			if let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] {
				heard(message)
			}
		}
	}

	private func heard(_ message: [String: Any]) {
		switch message["op"] as? String ?? "" {
		case "hello":
			send(["op": "ready", "features": ["ble"]])
		case "ble_start":
			ble.start(token: message["token"] as? String ?? "")
		case "ble_stop":
			ble.stop()
		case "ble_close":
			ble.close()
		case "ble_send":
			if let link = message["link"] as? String, let text = message["data"] as? String,
				let data = Data(base64Encoded: text)
			{
				ble.send(data, to: link)
			}
		default:
			break
		}
	}
}

signal(SIGPIPE, SIG_IGN)
let game = XoriaNative()
game.listen()
RunLoop.main.run()
