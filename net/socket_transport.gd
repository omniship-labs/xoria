class_name XoriaSocketTransport
extends XoriaTransport
## The browser's side of joining an app (Technical design, Nearby play): the
## page came from a friend's app, and talks back to that app over a
## WebSocket on the next port up. The app is the only friend this side can
## see; it shows up once its hello arrives, as if reached by its code, so the
## lobby asks it to play straight away.

const M = preload("res://net/messages.gd")
const RETRY_MS := 3000
const MAX_PACKET := 16384

## Where the app's WebSocket is, such as ws://192.168.1.23:47866.
var url := ""
## Milliseconds now. Tests swap in their own clock.
var clock: Callable = Time.get_ticks_msec

var player_id := ""
var info := {}
var advertising := false
var _ws: WebSocketPeer
var _greeted := false
var _host_id := ""
var _retry_at := 0


## The WebSocket address for the page this browser opened, or "" when the
## page didn't come from an app.
static func url_for_page() -> String:
	if not OS.has_feature("web"):
		return ""
	var host: Variant = JavaScriptBridge.eval("location.hostname", true)
	var port: Variant = JavaScriptBridge.eval("location.port", true)
	if typeof(host) != TYPE_STRING or typeof(port) != TYPE_STRING:
		return ""
	if not (port as String).is_valid_int() or int(port) != XoriaWebHost.HTTP_PORT:
		return ""
	return "ws://%s:%d" % [host, int(port) + 1]


## The friend's code from the page's link (#K7RM), or "".
static func code_for_page() -> String:
	if not OS.has_feature("web"):
		return ""
	var h: Variant = JavaScriptBridge.eval("location.hash", true)
	return XoriaCodes.clean(str(h).trim_prefix("#")) if typeof(h) == TYPE_STRING else ""


func advertise(p_player_id: String, p_info: Dictionary) -> void:
	player_id = p_player_id
	info = p_info.duplicate()
	advertising = true
	if _ws == null:
		_connect()
	elif _greeted:
		_hello()


func stop_advertising() -> void:
	advertising = false


func send(peer_id: String, msg: Dictionary) -> bool:
	if peer_id != _host_id or _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	return _ws.send_text(JSON.stringify(msg)) == OK


func peers() -> PackedStringArray:
	return PackedStringArray([_host_id]) if not _host_id.is_empty() else PackedStringArray()


func poll() -> void:
	if _ws == null:
		if advertising and not url.is_empty() and clock.call() >= _retry_at:
			_connect()
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				_hello()
			while _ws.get_available_packet_count() > 0:
				_on_packet(_ws.get_packet())
		WebSocketPeer.STATE_CLOSED:
			_ws = null
			_greeted = false
			_retry_at = clock.call() + RETRY_MS
			if not _host_id.is_empty():
				var gone := _host_id
				_host_id = ""
				peer_lost.emit(gone)


func close() -> void:
	advertising = false
	if _ws:
		_ws.close()
	_ws = null


func _connect() -> void:
	if url.is_empty():
		return
	_ws = WebSocketPeer.new()
	if _ws.connect_to_url(url) != OK:
		_ws = null
		_retry_at = clock.call() + RETRY_MS


func _hello() -> void:
	_ws.send_text(JSON.stringify(M.hello(player_id, str(info.get("name", "")))))


func _on_packet(bytes: PackedByteArray) -> void:
	if bytes.size() > MAX_PACKET:
		return
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not M.validate(json.data):
		return
	var msg: Dictionary = json.data
	if msg["t"] == M.HELLO:
		if msg["id"] == player_id:
			return
		var first := _host_id.is_empty()
		_host_id = msg["id"]
		if first:
			peer_found.emit(_host_id, {"name": msg["name"], "code": true,
				"protocol": int(msg["protocol"])})
		return
	if not _host_id.is_empty():
		message_received.emit(_host_id, msg)
