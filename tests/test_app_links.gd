extends GutTest
## Links that open the app on a computer (net/app_links.gd).

const LINK := "xoria://invite?join=KQ7RMP&from=Sunny%20Cloud"

var first: XoriaAppLinks


func before_each() -> void:
	first = XoriaAppLinks.new()
	# A port the system picks, so a game open on this computer is left alone.
	var probe := PacketPeerUDP.new()
	probe.bind(0, XoriaAppLinks.HOST)
	first.port = probe.get_local_port()
	probe.close()


func after_each() -> void:
	first.close()


func test_the_apps_own_link_reads_like_the_invite_link() -> void:
	assert_eq(XoriaInviteLink.parse(LINK), {"code": "KQ7RMP", "from": "Sunny Cloud"})


func test_finds_the_link_the_system_started_the_app_with() -> void:
	var none := PackedStringArray()
	assert_eq(XoriaAppLinks.from_arguments(none, ["--open=" + LINK]), LINK, "Windows and Linux")
	assert_eq(XoriaAppLinks.from_arguments(["--uri=\"%s\"" % LINK], none), LINK, "the Mac")
	assert_eq(XoriaAppLinks.from_arguments(["--fullscreen"], ["--join=KQ7RMP"]), "")
	for bad in ["", "https://example.com", "file:///etc/passwd", "xoria", "xoria://" + "a".repeat(3000)]:
		assert_eq(XoriaAppLinks.from_arguments(none, ["--open=" + bad]), "", bad.left(20))


func test_a_second_copy_hands_its_link_to_the_first() -> void:
	watch_signals(first)
	first.listen()
	var second := XoriaAppLinks.new()
	second.port = first.port
	# The first copy goes on drawing frames meanwhile: another thread here.
	var stop := [false]
	var frames := Thread.new()
	frames.start(func() -> void:
		while not stop[0]:
			first.poll()
			OS.delay_msec(2))
	assert_true(second.hand_over(LINK))
	stop[0] = true
	frames.wait_to_finish()
	await wait_physics_frames(1)
	assert_signal_emitted_with_parameters(first, "opened", [LINK])


func test_the_only_copy_keeps_its_link() -> void:
	var alone := XoriaAppLinks.new()
	alone.port = first.port
	assert_false(alone.hand_over(LINK), "nobody answers")
	assert_false(alone.hand_over(""), "no link, nothing to ask")


func test_only_links_of_ours_are_taken_from_the_port() -> void:
	watch_signals(first)
	first.listen()
	var other := PacketPeerUDP.new()
	other.connect_to_host(XoriaAppLinks.HOST, first.port)
	for text in ["hello", "xoria-open https://example.com", "xoria-open ", LINK]:
		other.put_packet(text.to_utf8_buffer())
	for i in 10:
		first.poll()
		OS.delay_msec(2)
	assert_signal_not_emitted(first, "opened")
	assert_eq(other.get_available_packet_count(), 0, "and no answer")


func test_what_windows_is_told() -> void:
	var text := XoriaAppLinks.windows_file("C:/Games/My Xoria/Xoria.exe")
	assert_string_starts_with(text, "Windows Registry Editor Version 5.00\r\n")
	assert_string_contains(text, "[HKEY_CURRENT_USER\\Software\\Classes\\xoria]\r\n@=\"URL:Xoria\"\r\n\"URL Protocol\"=\"\"")
	assert_string_contains(text, "[HKEY_CURRENT_USER\\Software\\Classes\\xoria\\shell\\open\\command]\r\n"
		+ "@=\"\\\"C:\\\\Games\\\\My Xoria\\\\Xoria.exe\\\" -- \\\"--open=%1\\\"\"")
	assert_false(text.contains("HKEY_LOCAL_MACHINE"), "this user only")


func test_what_linux_is_told() -> void:
	var text := XoriaAppLinks.linux_file("/home/me/My games/Xoria.x86_64")
	assert_string_contains(text, "Exec=\"/home/me/My games/Xoria.x86_64\" -- --open=%u\n")
	assert_string_contains(text, "MimeType=x-scheme-handler/xoria;")
	assert_string_contains(text, "NoDisplay=true")


func test_the_mac_app_says_it_takes_the_links() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	for section in cfg.get_sections():
		if cfg.get_value(section, "name", "") == "macOS":
			assert_string_contains(cfg.get_value(section + ".options", "application/additional_plist_content", ""),
				"<key>CFBundleURLSchemes</key><array><string>xoria</string></array>")
			return
	fail_test("no macOS preset")


func test_nothing_is_registered_outside_an_exported_app() -> void:
	assert_false(XoriaAppLinks.wanted())
