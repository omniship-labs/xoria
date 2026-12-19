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

## The app's native code, when this build has it (main.gd sets it).
var native: XoriaNativeBridge

## Tests swap these: whether the native sheet or the browser's share is
## there, and where the copy goes.
var has_plugin: Callable = func() -> bool:
	return native != null and native.available()
var is_web: Callable = func() -> bool: return OS.has_feature("web")
var copy: Callable = func(text: String) -> void: DisplayServer.clipboard_set(text)
## The last text handed to a sheet (tests read it).
var last_text := ""


## The words that go with the link: who it's from, and the code to read out.
static func invite_text(from_name: String, code: String) -> String:
	var who := from_name.strip_edges()
	var spaced := " ".join(code.split(""))
	if who.is_empty():
		return "Play a game of Xoria with me. Code: %s" % spaced
	return "%s invites you to a game of Xoria. Code: %s" % [who, spaced]


## Sends the link with its words. Returns how it went out, so the screen can
## say "Link copied" when no sheet opened.
func send(text: String, url: String) -> Way:
	if url.is_empty():
		return Way.NONE
	last_text = text
	if has_plugin.call() and native != null and native.send({"op": "share", "text": text, "url": url}):
		return Way.SHEET
	if is_web.call() and _web_share(text, url):
		return Way.SHEET
	copy.call(url)
	return Way.COPIED


## Opens the browser's share sheet; false when it has none. A refused or
## failed sheet copies the link in the page instead.
func _web_share(text: String, url: String) -> bool:
	if not ClassDB.class_exists("JavaScriptBridge"):
		return false
	var has: Variant = JavaScriptBridge.eval("typeof navigator.share === 'function'", true)
	if not has:
		return false
	var js := "navigator.share({title: 'Xoria', text: %s, url: %s}).catch(function(e) {" \
		+ " if (e && e.name !== 'AbortError' && navigator.clipboard) navigator.clipboard.writeText(%s); });"
	JavaScriptBridge.eval(js % [JSON.stringify(text), JSON.stringify(url), JSON.stringify(url)], true)
	return true
