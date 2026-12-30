class_name XoriaInviteLink
extends RefCounted
## Invite links for friends far away (issue #328):
## https://xoria.omniship.dev/?join=KQ7RMP&from=Sunny%20Cloud. The code is
## the relay code; from is the inviter's name, shown on the friend's banner
## before anything connects. The web game reads its own address; the phone
## and tablet apps get the link from their native code (XoriaNativeBridge's
## link_opened) once the system opens them with it (universal links on iPhone
## and iPad, app links on Android), and the apps for computers from the web
## game's "Open the app" (XoriaAppLinks).

const BASE := "https://xoria.omniship.dev/"


## The link for a code, with the inviter's name when there is one.
static func make(code: String, from_name: String = "") -> String:
	if code.is_empty():
		return ""
	var url := BASE + "?join=" + code
	var who := XoriaPlayerNames.clean(from_name)
	if not who.is_empty():
		url += "&from=" + who.uri_encode()
	return url


## {"code", "from"} from a link or its query ("?join=…&from=…"); an empty
## code when it holds no usable one.
static func parse(url: String) -> Dictionary:
	var out := {"code": "", "from": ""}
	var q := url
	var at := q.find("?")
	if at >= 0:
		q = q.substr(at + 1)
	var hash := q.find("#")
	if hash >= 0:
		q = q.substr(0, hash)
	for part in q.split("&", false):
		var kv := part.split("=", true, 1)
		if kv.size() != 2:
			continue
		var value := kv[1].replace("+", " ").uri_decode()
		match kv[0]:
			"join":
				out["code"] = XoriaRelayTransport.clean_code(value)
			"from":
				out["from"] = XoriaPlayerNames.clean(value)
	return out


## The link this copy of the game was opened with, or "". In a browser it is
## the page's address, and the join part is taken off it, so a reload doesn't
## join again.
static func opened_with() -> String:
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var href: Variant = JavaScriptBridge.eval("window.location.href", true)
		if typeof(href) == TYPE_STRING and (href as String).contains("join="):
			JavaScriptBridge.eval("history.replaceState(null, '', window.location.pathname)", true)
			return href
		return ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--join="):
			return BASE + "?join=" + arg.trim_prefix("--join=")
	return XoriaAppLinks.started_with()
