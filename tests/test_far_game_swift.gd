extends GutTest
## XoriaKit's FarGame (native/XoriaKit) plays a friend through the relay from
## Swift, for the App Clip and the Watch. Its messages are tested in Swift;
## these checks keep its constants in step with the game's.

const SOURCE := "res://native/XoriaKit/Sources/XoriaKit/FarGame.swift"
const M := preload("res://net/messages.gd")


func _source() -> String:
	return FileAccess.get_file_as_string(SOURCE)


func test_the_protocol_version_matches() -> void:
	assert_string_contains(_source(), "static let protocolVersion = %d" % M.PROTOCOL)


func test_names_are_cut_like_the_games() -> void:
	assert_string_contains(_source(), "static let maxName = %d" % M.MAX_NAME)


func test_it_opens_the_same_relay() -> void:
	var host := XoriaRelayTransport.URL.trim_prefix("wss://")
	assert_string_contains(_source(), "host: String = \"%s\"" % host)


func test_codes_use_the_same_alphabet_and_length() -> void:
	var src := _source()
	assert_string_contains(src, "\"%s\"" % XoriaCodes.ALPHABET)
	assert_string_contains(src, "c.count == %d" % XoriaRelayTransport.CODE_LENGTH)


func test_it_speaks_every_message_a_joiner_needs() -> void:
	var src := _source()
	for t in [M.HELLO, M.INVITE, M.ACCEPT, M.DECLINE, M.MOVE, M.ACK, M.RESIGN, "_room", "_peer"]:
		assert_string_contains(src, "\"%s\"" % t, t)
