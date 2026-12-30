class_name XoriaBluetoothHelper
extends XoriaNativeBridge
## Bluetooth on Windows, Linux and the Mac. Godot can't reach the radio there, so a
## small program beside the game does (native/bluetooth, put there by
## tools/ci/build_bluetooth.sh). It speaks the same lines as the phones' native
## code, so XoriaBleTransport works with either.
##
## The program starts when Bluetooth is first asked for (the Play online
## screen opens) and ends by itself when the game does. It calls the game, on
## this computer only, and has to know the one-time token it was started with.

const PROGRAM := "xoria-bluetooth"
const HELPER_ENV := "XORIA_BLUETOOTH"
## How long a started program has to call before it counts as failed.
const CALL_MS := 10000
## Starts that came to nothing before Bluetooth is left alone for this run.
const MAX_FAILS := 3

## Where the program is. Tests point it somewhere else.
var program := beside(OS.get_executable_path())
## Starts the program at path; returns its process id, or -1. Tests swap in
## their own.
var start_program: Callable = func(path: String) -> int:
	return OS.create_process(path, PackedStringArray())

var _server: TCPServer
var _caller: StreamPeerTCP
var _caller_line := PackedByteArray()
var _key := ""
var _fails := 0
var _call_by := 0
## Something was asked for: until then the program isn't started.
var _asked := false


## The program's path in the folder the game itself is in.
static func beside(game: String) -> String:
	return game.get_base_dir().path_join(PROGRAM + (".exe" if OS.has_feature("windows") else ""))


## The program is there. Running from the editor it isn't, unless it was built
## and put beside Godot.
func available() -> bool:
	return _fails < MAX_FAILS and FileAccess.file_exists(program)


## Nothing here comes from an engine singleton or the phones' variable.
func _android() -> Object:
	return null


func send(msg: Dictionary) -> bool:
	# Nothing to stop in a program that was never started.
	if not _asked and str(msg.get("op", "")) in ["ble_stop", "ble_close"]:
		return false
	_asked = _asked or available()
	return super(msg)


func poll() -> void:
	if not _asked:
		return
	super()


func close() -> void:
	_asked = false
	super()
	_hang_up()


func _connect() -> void:
	if _server == null:
		_start()
		return
	if _caller == null and _server.is_connection_available():
		_caller = _server.take_connection()
		_caller_line.clear()
	if _caller != null and _knows_the_key():
		_tcp = _caller
		_tcp.set_no_delay(true)
		_caller = null
		_hang_up()
	elif clock.call() > _call_by:
		_failed()
	else:
		# Look again next frame, not in a second.
		_next_try = 0


func _start() -> void:
	if not available():
		return
	_server = TCPServer.new()
	if _server.listen(0, HOST) != OK:
		_failed()
		return
	_key = Crypto.new().generate_random_bytes(16).hex_encode()
	_call_by = clock.call() + CALL_MS
	# The variable reaches only the program: it is gone again once it started.
	OS.set_environment(HELPER_ENV, "%d %s" % [_server.get_local_port(), _key])
	var pid: int = start_program.call(program)
	OS.unset_environment(HELPER_ENV)
	if pid <= 0:
		_failed()
	else:
		_next_try = 0


## Reads the caller's first line; true once it has the key. Anyone else is
## hung up on and the program can still call.
func _knows_the_key() -> bool:
	_caller.poll()
	if _caller.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_caller = null
		return false
	# A byte at a time, so nothing after the first line is taken from _read().
	while _caller.get_available_bytes() > 0:
		var byte := _caller.get_u8()
		if byte == 10:
			var said: Variant = JSON.parse_string(_caller_line.get_string_from_utf8())
			if said is Dictionary and str(said.get("token", "")) == _key:
				return true
			_caller = null
			return false
		_caller_line.append(byte)
		if _caller_line.size() > 256:
			_caller = null
			return false
	return false


func _failed() -> void:
	_fails += 1
	_hang_up()


func _hang_up() -> void:
	if _server:
		_server.stop()
	_server = null
	_caller = null


func _drop() -> void:
	var stopped := _tcp != null and _asked
	super()
	if stopped:
		# The program died, and every link with it. poll() starts it again.
		_fails += 1
		message.emit("ble_gone", {"op": "ble_gone"})
