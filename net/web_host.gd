class_name XoriaWebHost
extends RefCounted
## Lets a friend without the app play in their browser (Technical design,
## Nearby play): the app serves the web build on the local network, and the
## browser talks to the app over a WebSocket. No internet is needed.
##
## The web build travels inside the app as one zip (xoria-web.zip, added at
## export). Files are served from it by GET only. WebSockets come in on the
## next port up; each one is handed to whoever listens on socket_opened.

## The page's port. The WebSocket is on the next one.
const HTTP_PORT := 47865
const ZIP_PATH := "res://xoria-web.zip"
const MAX_CLIENTS := 8
## How much of a file goes out each poll.
const CHUNK := 256 * 1024
const MAX_REQUEST := 8192
const TYPES := {
	"html": "text/html; charset=utf-8", "js": "text/javascript", "wasm": "application/wasm",
	"pck": "application/octet-stream", "png": "image/png", "json": "application/json",
	"svg": "image/svg+xml", "ico": "image/x-icon", "css": "text/css",
}

## A browser opened a WebSocket (not yet open: poll it).
signal socket_opened(ws: WebSocketPeer)

var http_port := HTTP_PORT
var zip_path := ZIP_PATH

var _zip: ZIPReader
var _files := {}
var _http: TCPServer
var _wss: TCPServer
## Page requests in flight: StreamPeerTCP -> {"buf": request so far, "out":
## bytes left to send, "at": how far sent}.
var _clients := {}


## Whether the web build is inside this app.
func has_web_build() -> bool:
	return FileAccess.file_exists(zip_path)


## Starts serving. Returns false when there is no web build or a port is taken.
func start() -> bool:
	if _http != null:
		return true
	if not has_web_build():
		return false
	_zip = ZIPReader.new()
	if _zip.open(zip_path) != OK:
		_zip = null
		return false
	for f in _zip.get_files():
		_files[f.trim_prefix("./")] = f
	_http = TCPServer.new()
	_wss = TCPServer.new()
	if _http.listen(http_port) != OK or _wss.listen(http_port + 1) != OK:
		stop()
		return false
	return true


func stop() -> void:
	if _http:
		_http.stop()
	if _wss:
		_wss.stop()
	_http = null
	_wss = null
	for c in _clients:
		(c as StreamPeerTCP).disconnect_from_host()
	_clients.clear()
	if _zip:
		_zip.close()
		_zip = null
	_files.clear()


func is_serving() -> bool:
	return _http != null


## The link the QR code holds, for this device's address.
func url(ip: String, code: String) -> String:
	return "http://%s:%d/#%s" % [ip, http_port, code]


func poll() -> void:
	if _http == null:
		return
	while _http.is_connection_available() and _clients.size() < MAX_CLIENTS:
		_clients[_http.take_connection()] = {"buf": PackedByteArray(), "out": PackedByteArray(), "at": 0}
	while _http.is_connection_available():
		_http.take_connection().disconnect_from_host()
	while _wss.is_connection_available():
		var ws := WebSocketPeer.new()
		if ws.accept_stream(_wss.take_connection()) == OK:
			socket_opened.emit(ws)
	for c in _clients.keys():
		_serve(c)


func _serve(c: StreamPeerTCP) -> void:
	c.poll()
	var st: Dictionary = _clients[c]
	if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_clients.erase(c)
		return
	var out: PackedByteArray = st["out"]
	if out.is_empty():
		var got := c.get_partial_data(c.get_available_bytes())
		if got[0] == OK:
			st["buf"].append_array(got[1])
		var text := (st["buf"] as PackedByteArray).get_string_from_ascii()
		var end := text.find("\r\n\r\n")
		if end < 0:
			if (st["buf"] as PackedByteArray).size() > MAX_REQUEST:
				_drop(c)
			return
		st["out"] = _response(text.substr(0, end))
		st["at"] = 0
		out = st["out"]
	var at: int = st["at"]
	if at < out.size():
		var sent := c.put_partial_data(out.slice(at, mini(at + CHUNK, out.size())))
		if sent[0] != OK:
			_drop(c)
			return
		st["at"] = at + int(sent[1])
	if int(st["at"]) >= out.size():
		_drop(c)


func _drop(c: StreamPeerTCP) -> void:
	c.disconnect_from_host()
	_clients.erase(c)


## The whole response for a request's head: a file from the web build, or 404.
func _response(head: String) -> PackedByteArray:
	var first := head.get_slice("\r\n", 0).split(" ")
	if first.size() < 2 or first[0] != "GET":
		return _status(405, "Method Not Allowed")
	var path := first[1].get_slice("?", 0).get_slice("#", 0).uri_decode().trim_prefix("/")
	if path.is_empty():
		path = "index.html"
	if ".." in path or path.begins_with("/") or not _files.has(path):
		return _status(404, "Not Found")
	var body := _zip.read_file(_files[path])
	var kind: String = TYPES.get(path.get_extension().to_lower(), "application/octet-stream")
	var header := "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n" \
		% [kind, body.size()]
	var out := header.to_ascii_buffer()
	out.append_array(body)
	return out


static func _status(code: int, words: String) -> PackedByteArray:
	return ("HTTP/1.1 %d %s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" % [code, words]).to_ascii_buffer()
