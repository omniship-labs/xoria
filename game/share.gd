class_name XoriaShare
extends RefCounted
## Sends an invite link (issue #326): the phone's share sheet where the app has
## one, the browser's own share on the web, and Copy link everywhere else.
##
## On iPhone and iPad the sheet is the app's own native code
## (addons/xoria_native), reached through XoriaNativeBridge. Android has no
## native code yet, so it copies the link like a desktop does. In a browser,
## navigator.share opens the sheet; where it is missing or refused, the link is
## copied there instead.

## How the link went out.
enum Way { SHEET, COPIED, NONE }

## A share sheet that opened has closed: SHEET when the player sent the link,
## COPIED when the browser's sheet failed and the link was copied instead,
## NONE when they closed the sheet without sending it.
signal finished(way: Way)

## The app's native code, when this build has it (main.gd sets it).
var native: XoriaNativeBridge:
	set(v):
		if native and native.message.is_connected(_on_native):
			native.message.disconnect(_on_native)
		native = v
		if native:
			native.message.connect(_on_native)
## A sheet is open and has not said yet whether the link went.
var waiting := false

## Tests swap these: whether the native sheet or the browser's share is
## there, and where the copy goes.
var has_plugin: Callable = func() -> bool:
	return native != null and native.available()
var is_web: Callable = func() -> bool: return OS.has_feature("web")
var copy: Callable = func(text: String) -> void: DisplayServer.clipboard_set(text)
## The last text handed to a sheet (tests read it).
var last_text := ""


## The words that go with the link: who it's from, then what to do, with the
## code in two halves so it is easy to read out and type.
static func invite_text(from_name: String, code: String) -> String:
	var who := from_name.strip_edges()
	var hello := "Let's play Xoria!" if who.is_empty() else "%s wants to play Xoria with you!" % who
	var half := ceili(code.length() / 2.0)
	var spaced := ("%s %s" % [code.left(half), code.substr(half)]).strip_edges()
	return "%s\n\nTap the link to join, or enter this code in the game: %s" % [hello, spaced]


## Sends the link with its words. Returns how it went out, so the screen can
## say "Link copied" when no sheet opened.
func send(text: String, url: String) -> Way:
	return Way.NONE if url.is_empty() else _send(text, url)


## Sends words alone, such as a test tool's results; they are what is copied
## when no sheet opens.
func send_words(text: String) -> Way:
	return Way.NONE if text.is_empty() else _send(text, "")


func _send(text: String, url: String) -> Way:
	last_text = text
	if has_plugin.call() and native != null and native.send({"op": "share", "text": text, "url": url}):
		waiting = true
		return Way.SHEET
	if is_web.call() and _web_share(text, url):
		waiting = true
		return Way.SHEET
	copy.call(text if url.is_empty() else url)
	return Way.COPIED


## The sheet closed (the native side's "shared" message, or the browser's
## share settling): says whether the link went.
func sheet_closed(way: Way) -> void:
	if not waiting:
		return
	waiting = false
	finished.emit(way)


func _on_native(op: String, msg: Dictionary) -> void:
	if op == "shared":
		sheet_closed(Way.SHEET if bool(msg.get("done", false)) else Way.NONE)


## Call every frame: a browser's sheet reports back through the page.
func poll() -> void:
	if not waiting or not is_web.call() or not ClassDB.class_exists("JavaScriptBridge"):
		return
	var state: Variant = JavaScriptBridge.eval("window.xoriaShare || ''", true)
	match str(state):
		"sent":
			sheet_closed(Way.SHEET)
		"copied":
			sheet_closed(Way.COPIED)
		"cancelled":
			sheet_closed(Way.NONE)


## Opens the browser's share sheet; false when it has none. A refused or
## failed sheet copies the link in the page instead.
func _web_share(text: String, url: String) -> bool:
	if not ClassDB.class_exists("JavaScriptBridge"):
		return false
	var has: Variant = JavaScriptBridge.eval("typeof navigator.share === 'function'", true)
	if not has:
		return false
	# window.xoriaShare says how the sheet closed; poll() reads it.
	var js := "window.xoriaShare = 'open';" \
		+ " navigator.share({title: 'Xoria', text: %s, url: %s}).then(function() {" \
		+ " window.xoriaShare = 'sent'; }).catch(function(e) {" \
		+ " if (e && e.name === 'AbortError') { window.xoriaShare = 'cancelled'; return; }" \
		+ " if (navigator.clipboard) navigator.clipboard.writeText(%s);" \
		+ " window.xoriaShare = 'copied'; });"
	if url.is_empty():
		js = js.replace(", url: %s", "")
		JavaScriptBridge.eval(js % [JSON.stringify(text), JSON.stringify(text)], true)
		return true
	JavaScriptBridge.eval(js % [JSON.stringify(text), JSON.stringify(url), JSON.stringify(url)], true)
	return true
