extends GutTest
## Play online's one list: this player's turns first, a friend listed once,
## and each row's words and button.

const SAVE := "user://test_play_online_list.json"

var air: XoriaFakeTransport.Air
var lobby: XoriaNearbyLobby
var scr: XoriaNearbyScreen


func before_each() -> void:
	after_each()
	air = XoriaFakeTransport.Air.new()
	lobby = XoriaNearbyLobby.new(XoriaFakeTransport.new(air), XoriaNearbyGames.load_from(SAVE), "me000001", "Me")
	lobby.open()
	scr = XoriaNearbyScreen.new()
	add_child_autofree(scr)


func after_each() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func _friend(id: String, n: String) -> void:
	var t := XoriaFakeTransport.new(air)
	t.advertise(id, {"name": n, "protocol": XoriaNetMessages.PROTOCOL})
	lobby.poll()


func _row(list: VBoxContainer, i: int) -> HBoxContainer:
	return list.get_child(i).get_meta("row")


func _says(row: HBoxContainer) -> String:
	return (row.get_child(1).get_child(1) as Label).text


func test_an_empty_list_says_what_to_do() -> void:
	scr.show_lobby(lobby)
	assert_true(scr.empty_label.visible)


func test_your_turns_come_first_and_a_friend_shows_once() -> void:
	_friend("bbbb0002", "Bo")
	_friend("cccc0003", "Cy")
	_friend("dddd0004", "Di")
	lobby.games.keep("g1", "bbbb0002", "Bo", XoriaRules.CROSS, XoriaRecord.new_game({}))
	lobby.games.keep("g2", "cccc0003", "Cy", XoriaRules.RING, XoriaRecord.new_game({}))
	scr.show_lobby(lobby)
	assert_false(scr.empty_label.visible)
	assert_eq(scr.games_rows.get_child_count(), 2)
	var first := _row(scr.games_rows, 0)
	assert_eq(first.get_meta("game"), "g1")
	assert_eq(_says(first), "Your turn")
	assert_eq((first.get_meta("continue") as Button).text, "Play")
	var second := _row(scr.games_rows, 1)
	assert_eq(_says(second), "Their turn")
	assert_eq((second.get_meta("continue") as Button).text, "Open")
	assert_eq(scr.friend_rows.get_child_count(), 1, "only Di has no game going on")
	assert_eq(_says(_row(scr.friend_rows, 0)), "Ready to play")


func test_a_game_that_ended_while_closed_says_so() -> void:
	_friend("bbbb0002", "Bo")
	lobby.games.keep("g1", "bbbb0002", "Bo", XoriaRules.CROSS, XoriaRecord.new_game({}))
	lobby.games.keep_ending("g1", XoriaNetMessages.resign("g1"))
	scr.show_lobby(lobby)
	assert_eq(_says(_row(scr.games_rows, 0)), "Finished")
