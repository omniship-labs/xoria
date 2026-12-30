class_name XoriaAppLinks
extends RefCounted
## Links that open the app on a computer (Technical design, Online play, Invite
## links). A computer has no way to hand https://xoria.omniship.dev to an app
## as phones do, so the web game offers "Open the app" on an invite, a link of
## the app's own: xoria://invite?join=KQ7RMP&from=Sunny%20Cloud. The query is
## the invite link's, so XoriaInviteLink reads both.
##
## The system starts the app with the link among its arguments. If the game is
## open already, that second copy passes the link to it over a port on this
## computer only, and closes.
##
## The Mac learns about xoria:// links from the app itself (the macOS presets).
## Windows and Linux have to be told: register() does, for this user only.

## What a link starts with.
const SCHEME := "xoria://"
## The argument the system gives the app, after "--".
const ARGUMENT := "--open="
## The same from Godot's Mac app, which puts it in quotes.
const MAC_ARGUMENT := "--uri="
const HOST := "127.0.0.1"
const PORT := 47867
const ASK := "xoria-open "
const DONE := "xoria-opened"
## How long a second copy waits for the first one's word.
const WAIT_MS := 400
const MAX_LINK := 2048
## Where the last registered program is noted, so it is done once.
const NOTE := "user://app_links.txt"

## A link arrived from another copy of the game.
signal opened(url: String)

## Tests point this elsewhere.
var port := PORT
var _udp: PacketPeerUDP


## True in the apps for computers.
static func wanted() -> bool:
	return OS.has_feature("template") and (OS.has_feature("windows") or OS.has_feature("macos") or OS.has_feature("linux"))


## The link among the app's arguments, or "".
static func from_arguments(system: PackedStringArray, user: PackedStringArray) -> String:
	for arg in user:
		if arg.begins_with(ARGUMENT):
			return clean(arg.trim_prefix(ARGUMENT))
	for arg in system:
		if arg.begins_with(MAC_ARGUMENT):
			return clean(arg.trim_prefix(MAC_ARGUMENT))
	return ""


## The link this copy of the app was started with, or "".
static func started_with() -> String:
	return from_arguments(OS.get_cmdline_args(), OS.get_cmdline_user_args())


## A link of ours, without quotes round it; "" for anything else.
static func clean(link: String) -> String:
	var url := link.strip_edges().trim_prefix("\"").trim_suffix("\"")
	return url if url.length() <= MAX_LINK and url.to_lower().begins_with(SCHEME) else ""


## Gives link to a copy of the game that is open already. True when it took
## it, and this copy can close.
func hand_over(link: String) -> bool:
	if link.is_empty():
		return false
	var udp := PacketPeerUDP.new()
	if udp.connect_to_host(HOST, port) != OK or udp.put_packet((ASK + link).to_utf8_buffer()) != OK:
		return false
	var until := Time.get_ticks_msec() + WAIT_MS
	while Time.get_ticks_msec() < until:
		if udp.get_available_packet_count() > 0:
			return udp.get_packet().get_string_from_utf8() == DONE
		OS.delay_msec(5)
	return false


## Listens for links from later copies. On this computer only: nothing on the
## network reaches it.
func listen() -> void:
	_udp = PacketPeerUDP.new()
	if _udp.bind(port, HOST) != OK:
		_udp = null


func poll() -> void:
	if _udp == null:
		return
	while _udp.get_available_packet_count() > 0:
		var text := _udp.get_packet().get_string_from_utf8()
		var link := clean(text.trim_prefix(ASK)) if text.begins_with(ASK) else ""
		if link.is_empty():
			continue
		_udp.set_dest_address(_udp.get_packet_ip(), _udp.get_packet_port())
		_udp.put_packet(DONE.to_utf8_buffer())
		opened.emit(link)


func close() -> void:
	if _udp:
		_udp.close()
		_udp = null


## Tells Windows or Linux that xoria:// links open this program. Runs again
## only once the program has moved.
static func register() -> void:
	var program := OS.get_executable_path()
	if FileAccess.get_file_as_string(NOTE) == program:
		return
	if OS.has_feature("windows"):
		var path := ProjectSettings.globalize_path("user://xoria_links.reg")
		if not _store(path, windows_file(program), true) or OS.create_process("reg.exe", ["import", path]) < 0:
			return
	elif OS.has_feature("linux"):
		var home := OS.get_environment("XDG_DATA_HOME")
		if home.is_empty():
			home = OS.get_environment("HOME").path_join(".local/share")
		var dir := home.path_join("applications")
		DirAccess.make_dir_recursive_absolute(dir)
		if not _store(dir.path_join(LINUX_FILE), linux_file(program), false):
			return
		OS.create_process("xdg-mime", ["default", LINUX_FILE, "x-scheme-handler/xoria"])
	else:
		return
	_store(NOTE, program, false)


const LINUX_FILE := "dev.omniship.xoria.links.desktop"


## What goes into the Windows registry, for this user only.
static func windows_file(program: String) -> String:
	var command := "\"%s\" -- \"%s%%1\"" % [program.replace("/", "\\"), ARGUMENT]
	var root := "HKEY_CURRENT_USER\\Software\\Classes\\xoria"
	return "\r\n".join(PackedStringArray([
		"Windows Registry Editor Version 5.00", "",
		"[%s]" % root,
		"@=\"URL:Xoria\"",
		"\"URL Protocol\"=\"\"", "",
		"[%s\\shell\\open\\command]" % root,
		"@=\"%s\"" % command.replace("\\", "\\\\").replace("\"", "\\\""), "", ""]))


## The desktop entry that takes the links on Linux; it shows in no menu.
static func linux_file(program: String) -> String:
	var quoted := program
	for special in ["\\", "\"", "`", "$"]:
		quoted = quoted.replace(special, "\\" + special)
	return "\n".join(PackedStringArray([
		"[Desktop Entry]", "Type=Application", "Name=Xoria", "NoDisplay=true",
		"Exec=\"%s\" -- %s%%u" % [quoted.replace("\\", "\\\\").replace("%", "%%"), ARGUMENT],
		"MimeType=x-scheme-handler/xoria;", ""]))


static func _store(path: String, text: String, wide: bool) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	if wide: # UTF-16 with its mark, so a folder's name may hold any letter
		f.store_buffer(PackedByteArray([0xFF, 0xFE]))
		f.store_buffer(text.to_utf16_buffer())
	else:
		f.store_string(text)
	f.close()
	return true
