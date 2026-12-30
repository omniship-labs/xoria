// Xoria's Bluetooth on the Mac (../README.md): the same small program as on
// Windows and Linux, with the iPhone's own Bluetooth code in it
// (addons/xoria_native/ios/XoriaBle.swift). A Mac advertises too, so Macs find
// each other as well as phones, and Windows and Linux computers find Macs.
//
// The game starts it with XORIA_BLUETOOTH="<port> <token>" set, listens on
// that port of this computer, and takes only a caller that knows the token.
// It ends when the game does: the line between them closes.

import Foundation

/// The line to the game: one JSON object per line.
final class XoriaNative {
	private let socket: Int32
	private var buffer = Data()
	private var source: DispatchSourceRead?
	private lazy var ble = XoriaBle(native: self)

	init?(port: UInt16) {
		socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
		var address = sockaddr_in()
		address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = port.bigEndian
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		let connected = withUnsafePointer(to: &address) {
			$0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
				connect(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		guard socket >= 0, connected == 0 else {
			return nil
		}
		var on: Int32 = 1
		setsockopt(socket, IPPROTO_TCP, TCP_NODELAY, &on, socklen_t(MemoryLayout<Int32>.size))
	}

	func listen() {
		let reading = DispatchSource.makeReadSource(fileDescriptor: socket, queue: .main)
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
				let n = write(socket, bytes.baseAddress! + sent, bytes.count - sent)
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
		let n = Darwin.read(socket, &chunk, chunk.count)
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
let asked = (ProcessInfo.processInfo.environment["XORIA_BLUETOOTH"] ?? "").split(separator: " ")
guard asked.count == 2, let port = UInt16(asked[0]) else {
	FileHandle.standardError.write(Data("Xoria starts this program itself, for Bluetooth play.\n".utf8))
	exit(2)
}
guard let game = XoriaNative(port: port) else {
	exit(1)
}
game.send(["op": "hello", "token": String(asked[1])])
game.listen()
RunLoop.main.run()
