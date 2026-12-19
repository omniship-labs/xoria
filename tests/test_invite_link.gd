extends GutTest
## Invite links (issue #328): a link carries the relay code and the inviter's
## name; opening the game from one shows that friend's banner on the title,
## and Play joins their game.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_invite_link.cfg"
const SAVES := ["user://test_invite_link_a.json", "user://test_invite_link_b.json"]

var relay: XoriaFakeRelay


func after_each() -> void:
	for p in SAVES + [SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func test_a_link_holds_the_code_and_the_name() -> void:
	var url := XoriaInviteLink.make("KQ7RMP", "Sunny Cloud")
	assert_eq(url, "https://xoria.omniship.dev/?join=KQ7RMP&from=Sunny%20Cloud")
	assert_eq(XoriaInviteLink.parse(url), {"code": "KQ7RMP", "from": "Sunny Cloud"})
	assert_eq(XoriaInviteLink.make("KQ7RMP"), "https://xoria.omniship.dev/?join=KQ7RMP")
	assert_eq(XoriaInviteLink.make(""), "")


func test_parsing_is_forgiving_and_safe() -> void:
	assert_eq(XoriaInviteLink.parse("?from=Jo+Jo&join=kq7rmp#x"), {"code": "KQ7RMP", "from": "Jo Jo"})
	assert_eq(XoriaInviteLink.parse("https://xoria.omniship.dev/")["code"], "")
	assert_eq(XoriaInviteLink.parse("?join=NOPE")["code"], "", "not a code")
	assert_eq(XoriaInviteLink.parse("?join=KQ7RMP&from=%0Abad")["from"], "bad", "control characters dropped")


func test_opening_from_a_link_shows_the_friends_banner_and_play_joins() -> void:
	relay = XoriaFakeRelay.new()
	var mk := func(save: String) -> XoriaRelayTransport:
		var t := XoriaRelayTransport.new(save)
		t.make_socket = relay.socket
		return t
	var sam := XoriaNearbyLobby.new(mk.call(""), XoriaNearbyGames.load_from(SAVES[1]), "ffff0002ffff0002", "Sam")
	sam.open()
	var code := sam.far_code()
	for i in 4:
		sam.poll()
	var s := XoriaSettings.load_from(SETTINGS)
	s.player_id = "aaaa0001aaaa0001"
	s.set_value("player_name", "Alex")
	var main: Node = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.nearby_games_path = SAVES[0]
	main.ask_rules = false
	main.transport = XoriaFakeTransport.new(XoriaFakeTransport.Air.new())
	main.far_transport = mk.call("")
	main.opened_link = XoriaInviteLink.parse(XoriaInviteLink.make(code, "Sam"))
	add_child_autofree(main)
	main.show_title()
	var banner: XoriaInviteBanner = main.screens.invite
	assert_true(banner.visible, "the friend's banner shows on the title")
	assert_eq(banner.name_label.text, "Sam")
	assert_false(banner.globe.visible, "how the friend is reached is never shown")
	banner.play_button.pressed.emit()
	for i in 8:
		main.lobby.poll()
		sam.poll()
	assert_eq(sam.pending.size(), 1, "Sam's game asks Sam's device")
	sam.accept(sam.pending.keys()[0])
	for i in 8:
		main.lobby.poll()
		sam.poll()
	assert_true(main.in_game)
	main.show_title()
	assert_false(banner.visible, "the link is used once")


func test_a_link_that_opens_the_app_shows_the_friends_banner() -> void:
	# iPhone and iPad: the native code hands over the link that opened the app
	# (net/native_bridge.gd), before or after the title is up.
	var s := XoriaSettings.load_from(SETTINGS)
	s.player_id = "aaaa0001aaaa0001"
	s.set_value("player_name", "Alex")
	var main: Node = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.nearby_games_path = SAVES[0]
	main.ask_rules = false
	main.transport = XoriaFakeTransport.new(XoriaFakeTransport.Air.new())
	relay = XoriaFakeRelay.new()
	var far := XoriaRelayTransport.new("")
	far.make_socket = relay.socket
	main.far_transport = far
	add_child_autofree(main)
	main.show_title()
	var banner: XoriaInviteBanner = main.screens.invite
	assert_false(banner.visible)
	main.native.link_opened.emit("https://xoria.omniship.dev/?join=KQ7RMP&from=Sam")
	assert_true(banner.visible, "a link while the app is open shows the banner at once")
	assert_eq(banner.name_label.text, "Sam")
	banner.hide_invite()
	main.native.link_opened.emit("https://xoria.omniship.dev/about/")
	assert_false(banner.visible, "a link with no code shows nothing")
