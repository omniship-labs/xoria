extends GutTest
## Sending an invite (issue #326): the share sheet where there is one, the
## link copied everywhere else, and words that carry the code to read out.

var copied := ""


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


func test_no_link_sends_nothing() -> void:
	assert_eq(_share(false, false).send("hi", ""), XoriaShare.Way.NONE)
	assert_eq(copied, "")


func test_the_words_name_the_sender_and_spell_the_code() -> void:
	assert_eq(XoriaShare.invite_text("Sunny Cloud", "KQ7RMP"),
		"Sunny Cloud invites you to a game of Xoria. Code: K Q 7 R M P")
	assert_eq(XoriaShare.invite_text("  ", "AB"), "Play a game of Xoria with me. Code: A B")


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
