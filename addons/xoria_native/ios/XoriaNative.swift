// XoriaNative bridge
//
// Xoria's native iPhone and iPad code (addons/xoria_native). At export it
// takes the place of the empty dummy.swift in Godot's Xcode project, and
// dummy.cpp starts it as the app loads (export_plugin.gd).
//
// The game talks to it over a TCP socket on 127.0.0.1 (net/native_bridge.gd):
// one JSON object per line. The port and a one-time token are in the
// XORIA_NATIVE environment variable ("<port> <token>"); the game's first line
// is {"op":"hello","token":...} and anything else closes the socket.
//
//   game -> native   share {text, url}        opens the share sheet
//                    ble_start {token}        advertise and scan (nearby play)
//                    ble_stop                 stop advertising and scanning
//                    ble_close                also drop every Bluetooth link
//                    ble_send {link, data}    base64 bytes to one link
//                    lan_start {name, port}   show this phone on the Wi-Fi
//                                             and look for others (nearby play)
//                    lan_stop                 stop both
//                    push_check               say whether notifications are on
//                    push_ask                 ask the player (iOS asks once)
//                    widgets {snapshot}       what the widgets show (game/widget_feed.gd)
//                    live {game, friend, mark, state}  start or update the
//                                             game's Live Activity (game/live_feed.gd)
//                    live_end {game, state, now}  end it (now: take it away at once)
//   native -> game   ready {features}
//                    link {url}               an invite or widget link opened the app
//                    shared {done}            the share sheet closed
//                    ble_state {state}        on, off, unauthorized, ...
//                    ble_up / ble_down {link} a Bluetooth link opened / closed
//                    ble_data {link, data}    base64 bytes from one link
//                    lan_found / lan_lost {ip}  another iPhone or iPad on the
//                                             Wi-Fi opened / left nearby play
//                    push_state {state}       allowed, denied or undecided
//                    push_token {token, sandbox}  this device's push address
//                    live_token {game, token, sandbox}  where Apple reaches
//                                             the game's Live Activity
//                    fold {x, y, w, h, half}  the strip at the hinge of a
//                                             folding iPhone, in screen pixels,
//                                             and whether it is half open
//
// Nothing here knows the game's messages: Bluetooth carries whole byte
// strings, and the game says hello on each link (net/ble_transport.gd).

import ActivityKit
import CoreBluetooth
import Foundation
import ObjectiveC
import UIKit
import UserNotifications
import WidgetKit

@_cdecl("xoria_native_start")
public func xoria_native_start() {
	XoriaNative.shared.start()
}

final class XoriaNative: NSObject {
	static let shared = XoriaNative()

	/// The environment variable the game reads to find this side.
	static let envName = "XORIA_NATIVE"
	/// More than this waiting without a newline closes the socket.
	static let maxLine = 1 << 20

	private let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
	private var started = false
	private var listenSource: DispatchSourceRead?
	private var clientSource: DispatchSourceRead?
	private var clientFD: Int32 = -1
	private var greeted = false
	private var inbox = Data()
	private var outbox = Data()
	private var flushQueued = false
	/// An invite link that arrived before the game connected.
	private var pendingLink: String?
	lazy var ble = XoriaBle(native: self)
	lazy var lan = XoriaLan(native: self)
	lazy var push = XoriaPush(native: self)
	lazy var live = XoriaLive(native: self)

	func start() {
		if started {
			return
		}
		started = true
		XoriaLinkHooks.install { url in
			XoriaNative.shared.linkArrived(url)
		}
		XoriaWindowRoom.start()
		XoriaFoldWatch.start()
		push.start()
		DispatchQueue.main.async {
			self.listenOnLoopback()
		}
	}

	// MARK: The socket to the game

	private func listenOnLoopback() {
		let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
		if fd < 0 {
			return
		}
		var yes: Int32 = 1
		setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
		var addr = sockaddr_in()
		addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
		addr.sin_family = sa_family_t(AF_INET)
		addr.sin_port = 0
		addr.sin_addr.s_addr = inet_addr("127.0.0.1")
		let bound = withUnsafePointer(to: &addr) { ptr in
			ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
				Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		if bound != 0 || Darwin.listen(fd, 4) != 0 {
			Darwin.close(fd)
			return
		}
		var len = socklen_t(MemoryLayout<sockaddr_in>.size)
		let named = withUnsafeMutablePointer(to: &addr) { ptr in
			ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
				getsockname(fd, sa, &len)
			}
		}
		if named != 0 {
			Darwin.close(fd)
			return
		}
		let port = Int(UInt16(bigEndian: addr.sin_port))
		_ = fcntl(fd, F_SETFL, O_NONBLOCK)
		let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
		source.setEventHandler { [weak self] in
			self?.acceptClient(fd)
		}
		source.resume()
		listenSource = source
		setenv(XoriaNative.envName, "\(port) \(token)", 1)
	}

	private func acceptClient(_ listenFD: Int32) {
		let fd = Darwin.accept(listenFD, nil, nil)
		if fd < 0 {
			return
		}
		// One game at a time: a new connection replaces the old one.
		dropClient()
		_ = fcntl(fd, F_SETFL, O_NONBLOCK)
		var one: Int32 = 1
		setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
		clientFD = fd
		greeted = false
		inbox = Data()
		outbox = Data()
		let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
		source.setEventHandler { [weak self] in
			self?.readClient()
		}
		source.setCancelHandler {
			Darwin.close(fd)
		}
		source.resume()
		clientSource = source
	}

	private func dropClient() {
		clientSource?.cancel()
		clientSource = nil
		clientFD = -1
		greeted = false
		inbox = Data()
		outbox = Data()
	}

	private func readClient() {
		if clientFD < 0 {
			return
		}
		let size = 65536
		var buffer = [UInt8](repeating: 0, count: size)
		let n = Darwin.read(clientFD, &buffer, size)
		if n < 0 && (errno == EAGAIN || errno == EINTR) {
			return
		}
		if n <= 0 {
			dropClient()
			return
		}
		inbox.append(contentsOf: buffer[0..<n])
		while let newline = inbox.firstIndex(of: 10) {
			let line = inbox.subdata(in: inbox.startIndex..<newline)
			inbox = inbox.subdata(in: (newline + 1)..<inbox.endIndex)
			handleLine(line)
			if clientFD < 0 {
				return
			}
		}
		if inbox.count > XoriaNative.maxLine {
			dropClient()
		}
	}

	/// Sends one message to the game, once it has said hello.
	func send(_ message: [String: Any]) {
		guard clientFD >= 0, greeted,
			let data = try? JSONSerialization.data(withJSONObject: message)
		else {
			return
		}
		outbox.append(data)
		outbox.append(10)
		flush()
	}

	private func flush() {
		while !outbox.isEmpty && clientFD >= 0 {
			let fd = clientFD
			let n = outbox.withUnsafeBytes { raw in
				Darwin.write(fd, raw.baseAddress, raw.count)
			}
			if n > 0 {
				outbox = outbox.subdata(in: (outbox.startIndex + n)..<outbox.endIndex)
			} else if n < 0 && (errno == EAGAIN || errno == EINTR) {
				// The game hasn't read yet: try again shortly.
				if !flushQueued {
					flushQueued = true
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
						self?.flushQueued = false
						self?.flush()
					}
				}
				return
			} else {
				dropClient()
				return
			}
		}
	}

	private func handleLine(_ line: Data) {
		guard let parsed = try? JSONSerialization.jsonObject(with: line),
			let message = parsed as? [String: Any],
			let op = message["op"] as? String
		else {
			return
		}
		if !greeted {
			guard op == "hello", (message["token"] as? String) == token else {
				dropClient()
				return
			}
			greeted = true
			var features = ["share", "links", "ble", "lan", "push"]
			if XoriaWidgetStore.available() {
				features.append("widgets")
			}
			if live.available() {
				features.append("live")
			}
			send(["op": "ready", "features": features])
			if let url = pendingLink {
				pendingLink = nil
				send(["op": "link", "url": url])
			}
			ble.announce()
			XoriaFoldWatch.announce()
			return
		}
		switch op {
		case "share":
			share(text: message["text"] as? String ?? "", url: message["url"] as? String ?? "")
		case "ble_start":
			ble.start(token: message["token"] as? String ?? "")
		case "ble_stop":
			ble.stop()
		case "ble_close":
			ble.close()
		case "lan_start":
			lan.start(name: message["name"] as? String ?? "", port: message["port"] as? Int ?? 0)
		case "lan_stop":
			lan.stop()
		case "push_check":
			push.check(ask: false)
		case "push_ask":
			push.check(ask: true)
		case "widgets":
			if let snapshot = message["snapshot"] as? [String: Any] {
				XoriaWidgetStore.write(snapshot)
			}
		case "live":
			live.show(message)
		case "live_end":
			live.end(message)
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

	// MARK: Invite links

	/// An invite link (https://xoria.omniship.dev/?join=...) or a widget's
	/// link (xoria://game?id=..., xoria://achievements) opened the app.
	func linkArrived(_ url: URL) {
		let text = url.absoluteString
		guard text.contains("join=") || url.scheme == "xoria" else {
			return
		}
		if clientFD >= 0 && greeted {
			send(["op": "link", "url": text])
		} else {
			pendingLink = text
		}
	}

	// MARK: The share sheet

	private func share(text: String, url: String) {
		var items: [Any] = []
		if !text.isEmpty {
			items.append(text)
		}
		if !url.isEmpty, let link = URL(string: url) {
			items.append(link)
		}
		guard !items.isEmpty, let top = XoriaNative.topViewController() else {
			send(["op": "shared", "done": false])
			return
		}
		let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
		sheet.completionWithItemsHandler = { [weak self] _, done, _, _ in
			self?.send(["op": "shared", "done": done])
		}
		if let popover = sheet.popoverPresentationController {
			// iPad: a sheet in the middle of the screen, with no arrow.
			popover.sourceView = top.view
			popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
			popover.permittedArrowDirections = []
		}
		top.present(sheet, animated: true)
	}

	private static func topViewController() -> UIViewController? {
		let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
		let windows = scenes.flatMap { $0.windows }
		let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
		var top = window?.rootViewController
		while let next = top?.presentedViewController {
			top = next
		}
		return top
	}
}

// MARK: - iPad windows

/// Keeps the game's buttons clear of the window controls iPadOS 26 draws in
/// the top left corner of an app that isn't full screen. The safe area leaves
/// them out, so the game (which reads the safe area) would draw under them:
/// this adds the height they take to the safe area's top.
///
/// It is an empty view behind the game's own, in the window itself, whose safe
/// area that addition doesn't change. iOS lays it out at every resize.
final class XoriaWindowRoom: UIView {
	/// The smallest window the menus are laid out for, in points.
	static let smallest = CGSize(width: 375, height: 600)

	private static var observer: NSObjectProtocol?

	static func start() {
		observer = NotificationCenter.default.addObserver(
			forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main
		) { note in
			guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad,
				let window = note.object as? UIWindow, window.rootViewController != nil,
				!window.subviews.contains(where: { $0 is XoriaWindowRoom }) else {
				return
			}
			window.windowScene?.sizeRestrictions?.minimumSize = smallest
			let room = XoriaWindowRoom(frame: window.bounds)
			room.autoresizingMask = [.flexibleWidth, .flexibleHeight]
			room.isUserInteractionEnabled = false
			window.insertSubview(room, at: 0)
		}
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		update()
	}

	override func safeAreaInsetsDidChange() {
		super.safeAreaInsetsDidChange()
		setNeedsLayout()
	}

	private func update() {
		guard #available(iOS 26.0, *), let root = window?.rootViewController else {
			return
		}
		let clear = edgeInsets(for: .safeArea(cornerAdaptation: .vertical))
		let more = max(clear.top - safeAreaInsets.top, 0)
		if abs(root.additionalSafeAreaInsets.top - more) > 0.5 {
			root.additionalSafeAreaInsets.top = more
		}
	}
}

// MARK: - Folding iPhones

/// Tells the game where the hinge of a folding iPhone (iPhone Duo) crosses its
/// screen and whether the phone is half open, so it can lay itself out round
/// the hinge. Bending the phone changes neither the screen's size nor its safe
/// area, so nothing else would make the game look again.
///
/// It is an empty view behind the game's own, like XoriaWindowRoom. iOS gives
/// the hinge's strip after the view's first layout, and reports each bend.
final class XoriaFoldWatch: UIView {
	private static var observer: NSObjectProtocol?
	private static weak var current: XoriaFoldWatch?

	private var last: [String: Any] = [:]

	static func start() {
		guard #available(iOS 27.1, *), UIDevice.current.userInterfaceIdiom == .phone else {
			return
		}
		observer = NotificationCenter.default.addObserver(
			forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main
		) { note in
			guard let window = note.object as? UIWindow, window.rootViewController != nil,
				!window.subviews.contains(where: { $0 is XoriaFoldWatch }) else {
				return
			}
			let watch = XoriaFoldWatch(frame: window.bounds)
			watch.autoresizingMask = [.flexibleWidth, .flexibleHeight]
			watch.isUserInteractionEnabled = false
			watch.addInteraction(UIHingeInteraction { [weak watch] _, _ in
				watch?.setNeedsLayout()
			})
			window.insertSubview(watch, at: 0)
			current = watch
		}
	}

	/// Says it again, to a game that has just connected.
	static func announce() {
		current?.last = [:]
		current?.setNeedsLayout()
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		guard #available(iOS 27.1, *) else {
			return
		}
		var fold: [String: Any] = ["op": "fold", "x": 0.0, "y": 0.0, "w": 0.0, "h": 0.0, "half": false]
		if let hinge = reservedRegions(kind: .division, options: .includeInactive).first {
			let scale = traitCollection.displayScale
			fold["x"] = Double(hinge.frame.minX * scale)
			fold["y"] = Double(hinge.frame.minY * scale)
			fold["w"] = Double(hinge.frame.width * scale)
			fold["h"] = Double(hinge.frame.height * scale)
			fold["half"] = hinge.isActive
		}
		if !NSDictionary(dictionary: fold).isEqual(to: last) {
			last = fold
			XoriaNative.shared.send(fold)
		}
	}
}

// MARK: - Closing the app

/// Ends the app soon after iOS asks it to close. Godot tidies up first, and
/// waits for every shader still being prepared: right after a first launch
/// that can take longer than the 5 s iOS allows, and iOS then kills the app
/// and calls it a crash. The game saves as it goes, and leaves its scene
/// before that wait, so the rest can be cut short.
enum XoriaQuickExit {
	/// How long Godot gets to tidy up, in seconds.
	static let grace = 2.0

	static func hook(_ cls: AnyClass) {
		typealias Terminate = @convention(c) (AnyObject, Selector, UIApplication) -> Void
		let sel = NSSelectorFromString("applicationWillTerminate:")
		var old: IMP?
		let terminate: @convention(block) (AnyObject, UIApplication) -> Void = { me, app in
			// Not on the main queue: that is the one held up.
			DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + grace) {
				_exit(0)
			}
			if let old = old {
				unsafeBitCast(old, to: Terminate.self)(me, sel, app)
			}
		}
		old = XoriaLinkHooks.replace(cls, sel, imp_implementationWithBlock(terminate), "v@:@")
	}
}

// MARK: - Invite links that open the app

/// iOS hands a universal link (https://xoria.omniship.dev/?join=...) to the
/// scene delegate: in scene(_:willConnectTo:options:) when the link launched
/// the app, in scene(_:continue:) when it was already running. Godot's own
/// delegates don't pass links on, so these hooks wrap theirs (and add the
/// methods they lack) and hand each URL to XoriaNative. The app delegate gets
/// the same, for a build without scenes.
enum XoriaLinkHooks {
	static var onURL: ((URL) -> Void)?

	static func install(_ handler: @escaping (URL) -> Void) {
		onURL = handler
		guard let sceneProtocol = objc_getProtocol("UIWindowSceneDelegate"),
			let appProtocol = objc_getProtocol("UIApplicationDelegate")
		else {
			return
		}
		let expected = objc_getClassList(nil, 0)
		if expected <= 0 {
			return
		}
		let classes = UnsafeMutablePointer<AnyClass>.allocate(capacity: Int(expected))
		defer { classes.deallocate() }
		let count = objc_getClassList(AutoreleasingUnsafeMutablePointer<AnyClass>(classes), expected)
		// Godot's delegates are in the app's own executable; system ones are
		// left alone unless none are found there.
		let executable = Bundle.main.executableURL?.lastPathComponent ?? ""
		var scenes: [AnyClass] = []
		var apps: [AnyClass] = []
		var ownScenes: [AnyClass] = []
		var ownApps: [AnyClass] = []
		for i in 0..<Int(min(count, expected)) {
			let cls: AnyClass = classes[i]
			let isScene = class_conformsToProtocol(cls, sceneProtocol)
			let isApp = class_conformsToProtocol(cls, appProtocol)
			if !isScene && !isApp {
				continue
			}
			var own = false
			if let image = class_getImageName(cls), !executable.isEmpty {
				own = String(cString: image).hasSuffix("/" + executable)
			}
			if isScene {
				scenes.append(cls)
				if own {
					ownScenes.append(cls)
				}
			}
			if isApp {
				apps.append(cls)
				if own {
					ownApps.append(cls)
				}
			}
		}
		for cls in (ownScenes.isEmpty ? scenes : ownScenes) {
			hookScene(cls)
		}
		for cls in (ownApps.isEmpty ? apps : ownApps) {
			hookApp(cls)
		}
	}

	static func report(_ url: URL?) {
		if let url = url {
			XoriaLinkHooks.onURL?(url)
		}
	}

	/// Puts imp on cls for sel and returns the implementation it had (its own
	/// or its superclass's), or nil when it had none.
	fileprivate static func replace(_ cls: AnyClass, _ sel: Selector, _ imp: IMP, _ types: String) -> IMP? {
		if let method = class_getInstanceMethod(cls, sel) {
			let had = method_getImplementation(method)
			class_replaceMethod(cls, sel, imp, method_getTypeEncoding(method))
			return had
		}
		class_addMethod(cls, sel, imp, types)
		return nil
	}

	private static func hookScene(_ cls: AnyClass) {
		typealias Connect = @convention(c) (AnyObject, Selector, UIScene, UISceneSession, UIScene.ConnectionOptions) -> Void
		let connectSel = NSSelectorFromString("scene:willConnectToSession:options:")
		var oldConnect: IMP?
		let connect: @convention(block) (AnyObject, UIScene, UISceneSession, UIScene.ConnectionOptions) -> Void = {
			me, scene, session, options in
			if let old = oldConnect {
				unsafeBitCast(old, to: Connect.self)(me, connectSel, scene, session, options)
			}
			for activity in options.userActivities {
				XoriaLinkHooks.report(activity.webpageURL)
			}
			for context in options.urlContexts {
				XoriaLinkHooks.report(context.url)
			}
		}
		oldConnect = replace(cls, connectSel, imp_implementationWithBlock(connect), "v@:@@@")

		typealias Continue = @convention(c) (AnyObject, Selector, UIScene, NSUserActivity) -> Void
		let continueSel = NSSelectorFromString("scene:continueUserActivity:")
		var oldContinue: IMP?
		let resume: @convention(block) (AnyObject, UIScene, NSUserActivity) -> Void = { me, scene, activity in
			if let old = oldContinue {
				unsafeBitCast(old, to: Continue.self)(me, continueSel, scene, activity)
			}
			XoriaLinkHooks.report(activity.webpageURL)
		}
		oldContinue = replace(cls, continueSel, imp_implementationWithBlock(resume), "v@:@@")

		typealias OpenURLs = @convention(c) (AnyObject, Selector, UIScene, NSSet) -> Void
		let openSel = NSSelectorFromString("scene:openURLContexts:")
		var oldOpen: IMP?
		let open: @convention(block) (AnyObject, UIScene, NSSet) -> Void = { me, scene, contexts in
			if let old = oldOpen {
				unsafeBitCast(old, to: OpenURLs.self)(me, openSel, scene, contexts)
			}
			for item in contexts {
				XoriaLinkHooks.report((item as? UIOpenURLContext)?.url)
			}
		}
		oldOpen = replace(cls, openSel, imp_implementationWithBlock(open), "v@:@@")
	}

	private static func hookApp(_ cls: AnyClass) {
		typealias Continue = @convention(c) (AnyObject, Selector, UIApplication, NSUserActivity, AnyObject?) -> Bool
		let continueSel = NSSelectorFromString("application:continueUserActivity:restorationHandler:")
		var oldContinue: IMP?
		let resume: @convention(block) (AnyObject, UIApplication, NSUserActivity, AnyObject?) -> Bool = {
			me, app, activity, handler in
			var handled = false
			if let old = oldContinue {
				handled = unsafeBitCast(old, to: Continue.self)(me, continueSel, app, activity, handler)
			}
			if let url = activity.webpageURL {
				XoriaLinkHooks.report(url)
				handled = true
			}
			return handled
		}
		oldContinue = replace(cls, continueSel, imp_implementationWithBlock(resume), "B@:@@@?")

		typealias OpenURL = @convention(c) (AnyObject, Selector, UIApplication, NSURL, NSDictionary) -> Bool
		let openSel = NSSelectorFromString("application:openURL:options:")
		var oldOpen: IMP?
		let open: @convention(block) (AnyObject, UIApplication, NSURL, NSDictionary) -> Bool = { me, app, url, options in
			var handled = false
			if let old = oldOpen {
				handled = unsafeBitCast(old, to: OpenURL.self)(me, openSel, app, url, options)
			}
			XoriaLinkHooks.report(url as URL)
			return handled || (url as URL).absoluteString.contains("join=")
		}
		oldOpen = replace(cls, openSel, imp_implementationWithBlock(open), "B@:@@@")

		XoriaLinkHooks.hookPush(cls)
		XoriaQuickExit.hook(cls)
	}

	/// Apple's answers about notifications come to the app delegate: the
	/// device's push address (or why there isn't one), and a silent push while
	/// the app is in the background. Each hook calls Godot's own method first,
	/// if it has one, then hands the answer to XoriaPush.
	private static func hookPush(_ cls: AnyClass) {
		typealias Token = @convention(c) (AnyObject, Selector, UIApplication, NSData) -> Void
		let tokenSel = NSSelectorFromString("application:didRegisterForRemoteNotificationsWithDeviceToken:")
		var oldToken: IMP?
		let token: @convention(block) (AnyObject, UIApplication, NSData) -> Void = { me, app, data in
			if let old = oldToken {
				unsafeBitCast(old, to: Token.self)(me, tokenSel, app, data)
			}
			XoriaNative.shared.push.registered(data as Data)
		}
		oldToken = replace(cls, tokenSel, imp_implementationWithBlock(token), "v@:@@")

		typealias Fail = @convention(c) (AnyObject, Selector, UIApplication, NSError) -> Void
		let failSel = NSSelectorFromString("application:didFailToRegisterForRemoteNotificationsWithError:")
		var oldFail: IMP?
		let fail: @convention(block) (AnyObject, UIApplication, NSError) -> Void = { me, app, error in
			if let old = oldFail {
				unsafeBitCast(old, to: Fail.self)(me, failSel, app, error)
			}
			XoriaNative.shared.push.failed()
		}
		oldFail = replace(cls, failSel, imp_implementationWithBlock(fail), "v@:@@")

		typealias Done = @convention(block) (UInt) -> Void
		typealias Remote = @convention(c) (AnyObject, Selector, UIApplication, NSDictionary, Done) -> Void
		let remoteSel = NSSelectorFromString("application:didReceiveRemoteNotification:fetchCompletionHandler:")
		var oldRemote: IMP?
		let remote: @convention(block) (AnyObject, UIApplication, NSDictionary, @escaping Done) -> Void = {
			me, app, info, done in
			// iOS wants the handler called once; Godot's method may call it too.
			var called = false
			let once: Done = { result in
				if !called {
					called = true
					done(result)
				}
			}
			if let old = oldRemote {
				unsafeBitCast(old, to: Remote.self)(me, remoteSel, app, info, once)
			}
			XoriaNative.shared.push.received(info as? [AnyHashable: Any] ?? [:]) {
				once(UIBackgroundFetchResult.newData.rawValue)
			}
		}
		oldRemote = replace(cls, remoteSel, imp_implementationWithBlock(remote), "v@:@@@?")
	}
}

// MARK: - Notifications

/// Reminders from a friend far away (Technical design, Online play,
/// Reminders). The game asks for permission when the player first plays a
/// friend far away; once allowed, the app registers with Apple and passes the
/// device's push address to the game, which gives it to the relay. Opening
/// the app clears Xoria's notifications, and a silent push from the relay
/// takes one reminder away once its time is up.
final class XoriaPush: NSObject {
	private weak var native: XoriaNative?

	init(native: XoriaNative) {
		self.native = native
	}

	func start() {
		NotificationCenter.default.addObserver(
			forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
		) { _ in
			// Back in the game: the reminders have done their job.
			UNUserNotificationCenter.current().removeAllDeliveredNotifications()
		}
	}

	/// Says where notifications stand; with ask, shows iOS's question if the
	/// player hasn't answered it. Allowed always registers, so the push
	/// address comes back (Apple may change it between runs).
	func check(ask: Bool) {
		let center = UNUserNotificationCenter.current()
		center.getNotificationSettings { settings in
			DispatchQueue.main.async {
				switch settings.authorizationStatus {
				case .authorized, .provisional, .ephemeral:
					self.allowed()
				case .denied:
					self.native?.send(["op": "push_state", "state": "denied"])
				default:
					if !ask {
						self.native?.send(["op": "push_state", "state": "undecided"])
						return
					}
					center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
						DispatchQueue.main.async {
							if granted {
								self.allowed()
							} else {
								self.native?.send(["op": "push_state", "state": "denied"])
							}
						}
					}
				}
			}
		}
	}

	private func allowed() {
		native?.send(["op": "push_state", "state": "allowed"])
		UIApplication.shared.registerForRemoteNotifications()
	}

	func registered(_ token: Data) {
		let hex = token.map { String(format: "%02x", $0) }.joined()
		native?.send(["op": "push_token", "token": hex, "sandbox": XoriaPush.isSandbox()])
	}

	func failed() {
		// No push address this run (no network, or the build has no push
		// entitlement): reminders just don't reach this device.
	}

	/// A silent push: {"xoria":{"clear":"<code>"}} takes that code's reminder
	/// off the lock screen.
	func received(_ info: [AnyHashable: Any], done: @escaping () -> Void) {
		let xoria = info["xoria"] as? [String: Any]
		// A turn ping brings the board along: the widgets show it at once.
		if let board = xoria?["board"] as? [String: Any] {
			XoriaWidgetStore.apply(board)
		}
		guard let code = xoria?["clear"] as? String else {
			done()
			return
		}
		let center = UNUserNotificationCenter.current()
		center.getDeliveredNotifications { list in
			let ids = list.filter { note in
				let theirs = note.request.content.userInfo["xoria"] as? [String: Any]
				return (theirs?["remind"] as? String) == code
			}.map { $0.request.identifier }
			center.removeDeliveredNotifications(withIdentifiers: ids)
			done()
		}
	}

	/// True for a development build, whose push address is in Apple's
	/// sandbox: its provisioning profile says aps-environment development.
	/// TestFlight and App Store builds carry no profile.
	static func isSandbox() -> Bool {
		guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
			let data = FileManager.default.contents(atPath: path)
		else {
			return false
		}
		let text = String(decoding: data, as: UTF8.self)
		guard let key = text.range(of: "<key>aps-environment</key>") else {
			return false
		}
		let rest = text[key.upperBound...].prefix(80)
		return rest.contains("<string>development</string>")
	}
}

// MARK: - Bluetooth for nearby play

/// Each phone is both a Bluetooth peripheral (it advertises Xoria's service,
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

// MARK: - The same Wi-Fi for nearby play

/// Finding friends on the same Wi-Fi. iOS lets only apps with a permission
/// that Apple grants one by one send or hear a broadcast, which is how the
/// other apps look for each other. Bonjour needs no such permission: this
/// phone registers a service named after the game's short token, and iOS
/// itself answers whoever asks the network for it (net/lan_finder.gd). It
/// also looks for the same service on other iPhones and iPads, and tells the
/// game their addresses. The game does all the talking from there
/// (net/enet_transport.gd): nothing is sent or received here.
final class XoriaLan: NSObject, NetServiceDelegate, NetServiceBrowserDelegate {
	/// Also in the app's NSBonjourServices, without which iOS finds nothing.
	static let type = "_xoria._udp."

	private weak var native: XoriaNative?
	private var name = ""
	private var port: Int32 = 0
	private var mine: NetService?
	private var browser: NetServiceBrowser?
	/// Services found, kept while iOS looks up where they are.
	private var others: [NetService] = []
	/// Where each one is: its name -> addresses.
	private var places: [String: Set<String>] = [:]

	init(native: XoriaNative) {
		self.native = native
		super.init()
		// iOS drops the service and the search while the app is away, and
		// neither works until the player has allowed the local network.
		NotificationCenter.default.addObserver(self, selector: #selector(cameBack),
			name: UIApplication.didBecomeActiveNotification, object: nil)
	}

	func start(name: String, port: Int) {
		stop()
		guard !name.isEmpty, port > 0, port <= 65535 else {
			return
		}
		self.name = String(name.prefix(40))
		self.port = Int32(port)
		open()
	}

	func stop() {
		shut()
		name = ""
	}

	@objc private func cameBack() {
		if !name.isEmpty {
			shut()
			open()
		}
	}

	private func open() {
		let service = NetService(domain: "local.", type: XoriaLan.type, name: name, port: port)
		service.delegate = self
		service.publish()
		mine = service
		let search = NetServiceBrowser()
		search.delegate = self
		search.searchForServices(ofType: XoriaLan.type, inDomain: "local.")
		browser = search
	}

	private func shut() {
		mine?.delegate = nil
		mine?.stop()
		mine = nil
		browser?.delegate = nil
		browser?.stop()
		browser = nil
		for service in others {
			service.delegate = nil
			service.stop()
		}
		others.removeAll()
		for one in Array(places.keys) {
			lost(one)
		}
	}

	private func lost(_ service: String) {
		guard let gone = places.removeValue(forKey: service) else {
			return
		}
		for ip in gone where !places.values.contains(where: { $0.contains(ip) }) {
			native?.send(["op": "lan_lost", "ip": ip])
		}
	}

	func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
		// iOS adds a number to our own name when another device has it.
		if service.name == (mine?.name ?? name) {
			return
		}
		others.append(service)
		service.delegate = self
		service.resolve(withTimeout: 10)
	}

	func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
		others.removeAll(where: { $0.name == service.name })
		lost(service.name)
	}

	func netServiceDidResolveAddress(_ sender: NetService) {
		for data in sender.addresses ?? [] {
			guard let ip = XoriaLan.address(data) else {
				continue
			}
			if places[sender.name, default: []].insert(ip).inserted {
				native?.send(["op": "lan_found", "ip": ip])
			}
		}
	}

	/// The IPv4 address in a sockaddr, or nil for any other kind.
	static func address(_ data: Data) -> String? {
		guard data.count >= MemoryLayout<sockaddr_in>.size else {
			return nil
		}
		var place = data.withUnsafeBytes { $0.loadUnaligned(as: sockaddr_in.self) }
		guard Int32(place.sin_family) == AF_INET else {
			return nil
		}
		var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
		guard inet_ntop(AF_INET, &place.sin_addr, &text, socklen_t(INET_ADDRSTRLEN)) != nil else {
			return nil
		}
		return String(cString: text)
	}
}

// MARK: Widgets

/// What the widgets show (addons/xoria_native/ios/XoriaWidgets). The game
/// sends a snapshot of its games and stats; this keeps it in the App Group
/// the app and the widget extension share, then asks WidgetKit to redraw.
/// Without the App Group (a build signed without it) nothing is kept.
// MARK: Live Activity

// BEGIN XoriaGameAttributes (kept the same in XoriaWidgets/XoriaLive.swift; a test checks)
struct XoriaGameAttributes: ActivityAttributes {
	public struct ContentState: Codable, Hashable {
		/// 81 characters, land by land and field by field: "." "x" "o".
		var cells: String
		/// 9 characters for who holds each land: "." open, "x", "o", "t" a tie.
		var lands: String
		/// The last move (land * 9 + field), or -1.
		var last: Int
		/// The land the next move must be in, or -1 for anywhere or none.
		var sent: Int
		/// "x" or "o": whose move is next.
		var turn: String
		/// "" while the game goes on, then "x", "o" or "t" for a tie.
		var winner: String
	}

	/// The game's id, for the link that opens it.
	var game: String
	/// The friend's name.
	var friend: String
	/// "x" or "o": the player's own mark.
	var mark: String
}
// END XoriaGameAttributes

/// The game's Live Activity (game/live_feed.gd): started and updated while
/// the app runs, then by the relay's pushes while it is closed. One game at
/// a time. Needs iOS 16.2; on older systems it does nothing.
final class XoriaLive {
	weak var native: XoriaNative?
	/// Activities whose push address is already being passed on.
	private var watched = Set<String>()

	init(native: XoriaNative) {
		self.native = native
	}

	func available() -> Bool {
		if #available(iOS 16.2, *) {
			return ActivityAuthorizationInfo().areActivitiesEnabled
		}
		return false
	}

	static func state(_ message: [String: Any]) -> XoriaGameAttributes.ContentState? {
		guard let s = message["state"] as? [String: Any],
			let cells = s["cells"] as? String, cells.count == 81,
			let lands = s["lands"] as? String, lands.count == 9
		else {
			return nil
		}
		return XoriaGameAttributes.ContentState(cells: cells, lands: lands,
			last: (s["last"] as? Int) ?? -1, sent: (s["sent"] as? Int) ?? -1,
			turn: (s["turn"] as? String) == "o" ? "o" : "x",
			winner: (s["winner"] as? String) ?? "")
	}

	func show(_ message: [String: Any]) {
		guard #available(iOS 16.2, *), let state = XoriaLive.state(message),
			let game = message["game"] as? String, !game.isEmpty
		else {
			return
		}
		let content = ActivityContent(state: state, staleDate: nil)
		let all = Activity<XoriaGameAttributes>.activities
		for other in all where other.attributes.game != game {
			Task { await other.end(nil, dismissalPolicy: .immediate) }
		}
		if let current = all.first(where: { $0.attributes.game == game }) {
			watch(current)
			Task { await current.update(content) }
			return
		}
		let attributes = XoriaGameAttributes(game: game,
			friend: message["friend"] as? String ?? "",
			mark: (message["mark"] as? String) == "o" ? "o" : "x")
		do {
			watch(try Activity.request(attributes: attributes, content: content, pushType: .token))
		} catch {
			// Live Activities are off for Xoria, or too many are running.
		}
	}

	func end(_ message: [String: Any]) {
		guard #available(iOS 16.2, *), let game = message["game"] as? String else {
			return
		}
		let now = message["now"] as? Bool ?? false
		let content = XoriaLive.state(message).map { ActivityContent(state: $0, staleDate: nil) }
		for activity in Activity<XoriaGameAttributes>.activities where activity.attributes.game == game {
			Task {
				await activity.end(content,
					dismissalPolicy: now ? .immediate : .after(Date().addingTimeInterval(60 * 60)))
			}
		}
	}

	/// Passes on where Apple reaches the activity, each time it changes.
	@available(iOS 16.2, *)
	private func watch(_ activity: Activity<XoriaGameAttributes>) {
		guard !watched.contains(activity.id) else {
			return
		}
		watched.insert(activity.id)
		let game = activity.attributes.game
		Task { @MainActor [weak self] in
			for await data in activity.pushTokenUpdates {
				let hex = data.map { String(format: "%02x", $0) }.joined()
				self?.native?.send(["op": "live_token", "game": game, "token": hex,
					"sandbox": XoriaPush.isSandbox()])
			}
		}
	}
}

enum XoriaWidgetStore {
	static let appGroup = "group.dev.omniship.xoria"
	static let fileName = "widgets.json"

	static func folder() -> URL? {
		FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
	}

	static func available() -> Bool {
		folder() != nil
	}

	/// A friend's move, from the turn ping, put into the snapshot the game
	/// last wrote. The game itself hasn't run.
	static func apply(_ board: [String: Any]) {
		guard var snapshot = stored(),
			var games = snapshot["games"] as? [[String: Any]],
			let id = board["game"] as? String,
			let at = games.firstIndex(where: { $0["id"] as? String == id }),
			let cells = board["cells"] as? String,
			let lands = board["lands"] as? String,
			let turn = board["turn"] as? String,
			marks(cells) > marks(games[at]["cells"] as? String ?? "")
		else {
			return
		}
		if (board["winner"] as? String ?? "") != "" {
			games.remove(at: at)
		} else {
			let mine = (games[at]["mark"] as? Int ?? 1) == 1 ? "x" : "o"
			games[at]["cells"] = cells
			games[at]["lands"] = lands
			games[at]["my_turn"] = turn == mine
			games[at]["last"] = board["last"] as? Int ?? -1
			games[at]["sent_to"] = board["sent"] as? Int ?? -1
			games[at]["updated"] = Int(Date().timeIntervalSince1970)
		}
		let mineFirst = games.filter { $0["my_turn"] as? Bool == true }
		snapshot["games"] = mineFirst + games.filter { $0["my_turn"] as? Bool != true }
		snapshot["waiting"] = mineFirst.count
		snapshot["updated"] = Int(Date().timeIntervalSince1970)
		save(snapshot)
	}

	private static func stored() -> [String: Any]? {
		guard let dir = folder(),
			let data = try? Data(contentsOf: dir.appendingPathComponent(fileName))
		else {
			return nil
		}
		return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
	}

	private static func marks(_ cells: String) -> Int {
		cells.filter { $0 != "." }.count
	}

	static func write(_ snapshot: [String: Any]) {
		var snapshot = snapshot
		// A game that has only just started again may not have heard of a move
		// a turn ping already brought: the fuller board stays.
		if let old = stored()?["games"] as? [[String: Any]],
			var games = snapshot["games"] as? [[String: Any]] {
			for (i, game) in games.enumerated() {
				if let known = old.first(where: { $0["id"] as? String == game["id"] as? String }),
					marks(known["cells"] as? String ?? "") > marks(game["cells"] as? String ?? "") {
					games[i] = known
				}
			}
			snapshot["games"] = games
			snapshot["waiting"] = games.filter { $0["my_turn"] as? Bool == true }.count
		}
		save(snapshot)
	}

	private static func save(_ snapshot: [String: Any]) {
		guard let dir = folder(),
			JSONSerialization.isValidJSONObject(snapshot),
			let data = try? JSONSerialization.data(withJSONObject: snapshot)
		else {
			return
		}
		let file = dir.appendingPathComponent(fileName)
		if let old = try? Data(contentsOf: file), old == data {
			return
		}
		do {
			try data.write(to: file, options: .atomic)
		} catch {
			return
		}
		WidgetCenter.shared.reloadAllTimelines()
	}
}
