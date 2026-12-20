class_name XoriaPushNotes
extends RefCounted
## Notifications on iPhone and iPad (Technical design, Online play,
## Reminders). The native side (addons/xoria_native) asks iOS for permission
## and hands back the push address Apple gives the device; this side gives
## it to the relay, so a friend's Remind or move can reach this player while
## they are away.
##
## check() runs at start-up and never shows anything: if the player said yes
## before, the address comes back and goes to the relay. ask() shows iOS's
## question the first time (iOS asks only once; later calls just answer), and
## the game calls it when the player first plays a friend far away.

## iOS said what notifications may do: "allowed", "denied" or "undecided".
signal state_changed(state: String)

var native: XoriaNativeBridge
var relay: XoriaRelayTransport
## "unknown" until the native side answers.
var state := "unknown"
var token := ""
var sandbox := false
var _asked := false


func _init(p_native: XoriaNativeBridge, p_relay: XoriaRelayTransport) -> void:
	native = p_native
	relay = p_relay
	native.message.connect(_on_message)


## True on a build that can have notifications (an iPhone or iPad build).
func available() -> bool:
	return native.available()


## Asks the native side where things stand, without asking the player.
func check() -> void:
	if available():
		native.send({"op": "push_check"})


## Shows iOS's question if the player hasn't answered it yet. Once per run.
func ask() -> void:
	if _asked or not available() or state in ["allowed", "denied"]:
		return
	_asked = true
	native.send({"op": "push_ask"})


func _on_message(op: String, msg: Dictionary) -> void:
	match op:
		"push_state":
			var s := str(msg.get("state", ""))
			if not s in ["allowed", "denied", "undecided"]:
				return
			state = s
			if s != "allowed" and not token.is_empty():
				token = ""
				relay.set_push("", false)
			state_changed.emit(s)
		"push_token":
			var t := str(msg.get("token", "")).to_lower()
			if not is_token(t):
				return
			token = t
			sandbox = msg.get("sandbox") == true
			relay.set_push(token, sandbox)


## A push address as Apple gives it: hex, 32 bytes or more.
static func is_token(t: String) -> bool:
	if t.length() < 64 or t.length() > 200:
		return false
	for ch in t:
		if "0123456789abcdef".find(ch) < 0:
			return false
	return true
