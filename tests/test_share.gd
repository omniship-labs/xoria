extends GutTest
## Sending an invite (issue #326): the share sheet where there is one, the
## link copied everywhere else, and words that carry the code to read out.

var copied := ""


## Native code that keeps what it is asked to share.
class SheetBridge:
	extends XoriaNativeBridge
	var sent: Array[Dictionary] = []

	func available() -> bool:
		return true

	func send(msg: Dictionary) -> bool:
		sent.append(msg)
		return true


func _share(plugin: bool, web: bool) -> XoriaShare:
	var s := XoriaShare.new()
	s.has_plugin = func() -> bool: return plugin
	s.is_web = func() -> bool: return web
	s.copy = func(t: String) -> void: copied = t
	return s


func before_each() -> void:
	copied = ""


func test_without_a_sheet_the_link_is_copied() -> void:
	var s := _share(false, false)
	assert_eq(s.send("hi", "https://xoria.omniship.dev/?join=KQ7RMP"), XoriaShare.Way.COPIED)
	assert_eq(copied, "https://xoria.omniship.dev/?join=KQ7RMP")


func test_a_browser_without_share_copies_too() -> void:
	# Headless has no JavaScriptBridge page, so the browser path falls back.
	var s := _share(false, true)
	assert_eq(s.send("hi", "https://x/?join=A"), XoriaShare.Way.COPIED)
	assert_eq(copied, "https://x/?join=A")


func test_on_iphone_the_native_sheet_opens() -> void:
	var s := _share(true, false)
	s.native = SheetBridge.new()
	assert_eq(s.send("Alex invites you", "https://x/?join=KQ7RMP"), XoriaShare.Way.SHEET)
	assert_eq((s.native as SheetBridge).sent, [{"op": "share", "text": "Alex invites you", "url": "https://x/?join=KQ7RMP"}])
	assert_eq(copied, "", "nothing copied when the sheet opens")


func test_by_default_the_sheet_is_there_only_with_native_code() -> void:
	var s := XoriaShare.new()
	s.copy = func(t: String) -> void: copied = t
	s.is_web = func() -> bool: return false
	assert_false(s.has_plugin.call(), "no native code")
	s.native = SheetBridge.new()
	assert_true(s.has_plugin.call())
	assert_eq(s.send("hi", "https://x/?join=A"), XoriaShare.Way.SHEET)


func test_no_link_sends_nothing() -> void:
	assert_eq(_share(false, false).send("hi", ""), XoriaShare.Way.NONE)
	assert_eq(copied, "")


func test_the_words_name_the_sender_and_give_the_code() -> void:
	assert_eq(XoriaShare.invite_text("Sunny Cloud", "KQ7RMP"),
		"Sunny Cloud wants to play Xoria with you!\n\nTap the link to join, or enter this code in the game: KQ7 RMP")
	assert_eq(XoriaRelayTransport.clean_code("KQ7 RMP"), "KQ7RMP", "typed as it is written")
	assert_eq(XoriaShare.invite_text("  ", "KQ7RMP"),
		"Let's play Xoria!\n\nTap the link to join, or enter this code in the game: KQ7 RMP")


func test_send_again_and_the_main_flow_copy_the_link_on_a_desktop() -> void:
	var st := XoriaSettings.load_from("user://test_share.cfg")
	st.player_id = "aaaa0001aaaa0001"
	st.set_value("player_name", "Alex")
	var main: Node = preload("res://game/main.tscn").instantiate()
	main.settings_path = "user://test_share.cfg"
	main.ask_name = false
	main.ask_rules = false
	main.transport = XoriaFakeTransport.new(XoriaFakeTransport.Air.new())
	var relay := XoriaRelayTransport.new("")
	var fake := XoriaFakeRelay.new()
	relay.make_socket = fake.socket
	main.far_transport = relay
	add_child_autofree(main)
	main.share = _share(false, false)
	main.open_nearby()
	main.screens.nearby.invite_button.pressed.emit()
	assert_string_contains(copied, "?join=" + main.far_waiting)
	assert_string_contains(main.screens.far_sent.note_label.text, "Link copied")
	if FileAccess.file_exists("user://test_share.cfg"):
		DirAccess.remove_absolute("user://test_share.cfg")


func test_the_sheet_says_whether_the_link_went() -> void:
	var s := _share(true, false)
	var bridge := SheetBridge.new()
	s.native = bridge
	var got := []
	s.finished.connect(func(way: XoriaShare.Way) -> void: got.append(way))
	assert_eq(s.send("hi", "https://x/?join=A"), XoriaShare.Way.SHEET)
	assert_true(s.waiting)
	bridge.message.emit("shared", {"done": false})
	assert_eq(got, [XoriaShare.Way.NONE], "closed without sending")
	s.send("hi", "https://x/?join=A")
	bridge.message.emit("shared", {"done": true})
	assert_eq(got, [XoriaShare.Way.NONE, XoriaShare.Way.SHEET], "sent")
	bridge.message.emit("shared", {"done": true})
	assert_eq(got.size(), 2, "nothing more once the sheet has closed")


func test_invite_sent_waits_for_the_sheet() -> void:
	var st := XoriaSettings.load_from("user://test_share.cfg")
	st.player_id = "aaaa0001aaaa0001"
	st.set_value("player_name", "Alex")
	var main: Node = preload("res://game/main.tscn").instantiate()
	main.settings_path = "user://test_share.cfg"
	main.ask_name = false
	main.ask_rules = false
	main.transport = XoriaFakeTransport.new(XoriaFakeTransport.Air.new())
	var relay := XoriaRelayTransport.new("")
	var fake := XoriaFakeRelay.new()
	relay.make_socket = fake.socket
	main.far_transport = relay
	add_child_autofree(main)
	var bridge := SheetBridge.new()
	var s := _share(true, false)
	s.native = bridge
	main.share = s
	main.open_nearby()
	main.screens.nearby.invite_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.nearby, "nothing sent yet while the sheet is open")
	assert_eq(main.far_waiting, "")
	bridge.message.emit("shared", {"done": false})
	assert_eq(main.screens.current, main.screens.nearby, "closed without sending: still here")
	assert_eq(main.far_waiting, "")
	main.screens.nearby.invite_button.pressed.emit()
	bridge.message.emit("shared", {"done": true})
	assert_eq(main.screens.current, main.screens.far_sent, "Invite sent once it went")
	assert_false(main.far_waiting.is_empty())
	if FileAccess.file_exists("user://test_share.cfg"):
		DirAccess.remove_absolute("user://test_share.cfg")


func test_words_alone_are_copied_where_no_sheet_opens() -> void:
	var share := XoriaShare.new()
	var copied: Array[String] = []
	share.has_plugin = func() -> bool: return false
	share.is_web = func() -> bool: return false
	share.copy = func(text: String) -> void: copied.append(text)
	assert_eq(share.send_words("Performance check"), XoriaShare.Way.COPIED)
	assert_eq(copied, ["Performance check"] as Array[String])
	assert_eq(share.send_words(""), XoriaShare.Way.NONE)
