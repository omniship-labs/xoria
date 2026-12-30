class_name XoriaNativeLanFinder
extends XoriaLanFinder
## The same Wi-Fi on iPhone and iPad: iOS looks for the other iPhones and iPads
## that have Xoria open (Bonjour), and tells the network that this one has, so
## the other apps find it (XoriaLanFinder). Both are the native side's
## (XoriaLan in addons/xoria_native/ios/XoriaNative.swift).

var native: XoriaNativeBridge
var _name_here := ""
## Address -> true.
var _found := {}


func _init(p_native: XoriaNativeBridge) -> void:
	native = p_native
	native.message.connect(_on_message)
	# The native side came up after we asked, or came back: ask again.
	native.opened.connect(func(_f: PackedStringArray) -> void:
		if not _name_here.is_empty():
			start(_name_here))


func start(name: String) -> void:
	_name_here = name
	_found.clear()
	native.send({"op": "lan_start", "name": name, "port": XoriaEnetTransport.DISCOVERY_PORT})


func stop() -> void:
	_name_here = ""
	_found.clear()
	native.send({"op": "lan_stop"})


func poll(_now: int) -> PackedStringArray:
	return PackedStringArray(_found.keys())


func _on_message(op: String, msg: Dictionary) -> void:
	var ip := str(msg.get("ip", ""))
	if not ip.is_valid_ip_address():
		return
	match op:
		"lan_found":
			_found[ip] = true
		"lan_lost":
			_found.erase(ip)
