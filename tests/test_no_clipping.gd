extends GutTest
## Every menu stays inside the screen and keeps its words whole, at every text
## size, on the smallest phones upright and sideways and on tablets held
## upright (issue #363 follow-up:
## "Your friend" and "Thunderhead" were cut at their pill's edge, and the
## Accessibility page ran off the right with the largest text).

## Base sizes the UI draws on: upright small phone, a narrow Android phone,
## a phone held sideways, and tablets upright and in a square window, which
## use the wide layouts. Larger text shrinks the base, so the same
## interface draws bigger.
const LAYOUTS := {
	"small phone": Vector2(393, 700),
	"narrow phone": Vector2(360, 640),
	"sideways phone": Vector2(854, 480),
	"upright tablet": Vector2(744, 1100),
	"large upright tablet": Vector2(938, 1251),
	"square window": Vector2(764, 720),
}
const PHONES_UPRIGHT := ["small phone", "narrow phone"]
const TEXT_SCALES := [1.0, 1.15, 1.3]


func after_each() -> void:
	XoriaUI.text_scale = 1.0


## Puts a screen on a host the size of the UI base for this layout and text
## size, laid out the way the game does.
func _show(screen: Control, base: Vector2, scale: float, portrait: bool, short: bool) -> Control:
	XoriaUI.text_scale = scale
	var host := Control.new()
	host.size = (base / scale).round()
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	host.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.set_portrait(portrait)
	if screen.has_method("set_short"):
		screen.set_short(short)
	if screen.has_method("fit_text"):
		screen.fit_text()
	return host


## The innermost visible controls that stick out to the right of (or left of)
## the host: a container that is only wide because something in it is wide is
## not named, the wide thing is.
func _poking_out(host: Control, node: Node, out: Array[String]) -> void:
	var inner := false
	for ch in node.get_children():
		var before := out.size()
		_poking_out(host, ch, out)
		inner = inner or out.size() > before
	if inner or not (node is Control) or node == host:
		return
	var c := node as Control
	# Washes and glows are meant to reach past the screen's edge.
	if not c.is_visible_in_tree() or c.name in ["TitleWash", "Vignette"] or c.mouse_filter == Control.MOUSE_FILTER_IGNORE and c is ColorRect:
		return
	var r := c.get_global_rect()
	if r.size.x > 0.0 and (r.end.x > host.size.x + 1.0 or r.position.x < -1.0):
		out.append("%s (%s) sticks out: %s min %s, wide because %s" % [c.name, c.get_class(), r,
			c.get_combined_minimum_size(), _why(c)])


## The widest thing inside a control that is wide: follows the child that
## asks for most room down to the one that asks for it for itself.
func _why(c: Control) -> String:
	var cur := c
	var path := ""
	for _i in 12:
		var best: Control = null
		var most := 0.0
		for ch in cur.get_children():
			if ch is Control and (ch as Control).visible:
				var w := (ch as Control).get_combined_minimum_size().x
				if w > most:
					most = w
					best = ch
		if best == null or most < cur.get_combined_minimum_size().x - 90.0:
			break
		cur = best
		path = "%s>%s%s" % [path, cur.get_class(), (":" + (cur as Button).text.strip_edges()) if cur is Button else (":" + (cur as Label).text.left(14)) if cur is Label else ""]
	return "%s %s" % [path, cur.get_combined_minimum_size()]


## Words broken mid-word because their label was squeezed thinner than its
## longest word (a pill that collapsed to a letter a line), buttons whose
## pictures and words are taller than the button, and controls below the
## bottom of the screen with no scroll to reach them.
func _squeezed_or_cut_off(host: Control, node: Node, out: Array[String], scrolls := false) -> void:
	if node is Control and not (node as Control).is_visible_in_tree():
		return
	if node is Label:
		var l := node as Label
		var font := l.get_theme_font("font")
		var size := l.get_theme_font_size("font_size")
		# A hyphen is a fair place to break.
		for word in l.text.replace("-", "- ").split(" ", false):
			var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if w > l.size.x + 1.0:
				out.append("label '%s' is %d wide, '%s' needs %d" % [l.text.left(30), roundi(l.size.x), word, roundi(w)])
				break
	if node is Button:
		for ch in node.get_children():
			if ch is Container and (ch as Control).visible:
				var need := (ch as Control).get_combined_minimum_size().y
				if need > (node as Button).size.y + 1.0:
					out.append("button '%s' is %d tall, its contents %d" % [
						(node as Button).accessibility_name, roundi((node as Button).size.y), roundi(need)])
	if node is Control and not scrolls and node != host and not node is ScrollContainer:
		var c := node as Control
		var bottom := c.get_global_rect().end.y
		if (c is Label or c is BaseButton or c is XoriaAchievementBadge) and bottom > host.size.y + 1.0:
			out.append("%s ends at %d on a screen %d tall" % [c.get_class(), roundi(bottom), roundi(host.size.y)])
	for ch in node.get_children():
		_squeezed_or_cut_off(host, ch, out, scrolls or node is ScrollContainer)


## Buttons and labels whose words are wider than their box, so they would be cut.
func _cut_words(node: Node, out: Array[String]) -> void:
	if node is Button and (node as Button).is_visible_in_tree():
		var b := node as Button
		var font := b.get_theme_font("font")
		var size := b.get_theme_font_size("font_size")
		if b.text.strip_edges() != "" and font and b.size.x > 0.0:
			var w := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var pad := b.get_theme_stylebox("normal").get_minimum_size().x
			if w + pad > b.size.x + 1.0:
				out.append("button '%s' is %d wide in %d" % [b.text.strip_edges(), roundi(w + pad), roundi(b.size.x)])
	for ch in node.get_children():
		_cut_words(ch, out)


func _check(make: Callable, what: String, setup: Callable = Callable()) -> void:
	for layout in LAYOUTS:
		for scale in TEXT_SCALES:
			var screen: Control = make.call()
			var base: Vector2 = LAYOUTS[layout]
			var portrait: bool = layout in PHONES_UPRIGHT
			var host := _show(screen, base, scale, portrait, layout == "sideways phone")
			if setup.is_valid():
				setup.call(screen)
			await wait_process_frames(3)
			var problems: Array[String] = []
			_poking_out(host, screen, problems)
			_cut_words(screen, problems)
			_squeezed_or_cut_off(host, screen, problems)
			var label := "%s, %s, text x%s" % [what, layout, scale]
			assert_eq(problems, [] as Array[String], label)


func test_new_game_against_two_players() -> void:
	await _check(func() -> Control: return XoriaNewGameScreen.new(), "New game, two players")


func test_new_game_against_the_computer_with_the_longest_name() -> void:
	await _check(func() -> Control: return XoriaNewGameScreen.new(), "New game, computer",
		func(s: XoriaNewGameScreen) -> void:
			s.settings = XoriaSettings.new()
			s.set_level(XoriaComputerLevels.Level.EXPERT)
			s.set_vs_computer(true))


func test_new_game_online() -> void:
	await _check(func() -> Control: return XoriaNewGameScreen.new(), "New game, online",
		func(s: XoriaNewGameScreen) -> void:
			s.settings = XoriaSettings.new()
			s.online = true
			s._show_mode())


func test_every_settings_section() -> void:
	for heading in XoriaSettingsScreen.SECTION_LINES:
		await _check(func() -> Control: return XoriaSettingsScreen.new(), "Settings, " + heading,
			func(s: XoriaSettingsScreen) -> void:
				s.show_settings(XoriaSettings.new())
				s.open(heading))


func test_the_settings_list() -> void:
	await _check(func() -> Control: return XoriaSettingsScreen.new(), "Settings list",
		func(s: XoriaSettingsScreen) -> void: s.show_settings(XoriaSettings.new()))


func test_the_other_screens() -> void:
	var makers := {
		"Paused": func() -> Control: return XoriaMenuScreen.new(),
		"How to play": func() -> Control: return XoriaRulesScreen.new(),
		"About": func() -> Control: return XoriaAboutScreen.new(),
		"Achievements": func() -> Control: return XoriaAchievementsScreen.new(),
		"Game over": func() -> Control: return XoriaGameOverScreen.new(),
		"Name": func() -> Control: return XoriaNameScreen.new(),
		"Play online": func() -> Control: return XoriaNearbyScreen.new(),
		"Can't find them": func() -> Control: return XoriaCantFindScreen.new(),
		"Invite sent": func() -> Control: return XoriaFarSentScreen.new(),
		"Friend away": func() -> Control: return XoriaFriendAwayScreen.new(),
		"Title": func() -> Control: return XoriaTitleScreen.new(),
	}
	for what in makers:
		await _check(makers[what], what)


func test_achievements_with_progress() -> void:
	await _check(func() -> Control: return XoriaAchievementsScreen.new(), "Achievements, some earned",
		func(s: XoriaAchievementsScreen) -> void:
			var board := XoriaBoard.new_game()
			board.winner = XoriaRules.CROSS
			board.moves.resize(40)
			var a := XoriaAchievements.new()
			a.record_game(XoriaScoreboard.computer_key(XoriaComputerLevels.Level.CASUAL), board, XoriaRules.CROSS)
			s.show_achievements(a))


func test_the_quiet_lines_over_the_play_view() -> void:
	await _check(func() -> Control: return XoriaScreens.new(), "Friend's turn line",
		func(s: XoriaScreens) -> void:
			s.show_far_turn("Thunderhead's turn.")
			s.reconnecting.visible = true)


func test_what_a_character_says() -> void:
	await _check(func() -> Control: return XoriaSpeech.new(), "Speech",
		func(s: XoriaSpeech) -> void:
			s.say("Thunderhead", "Your mark sends the other player to the matching land.", "Next", true))


func test_the_invite_banner() -> void:
	await _check(func() -> Control: return XoriaInviteBanner.new(), "Invite banner",
		func(s: XoriaInviteBanner) -> void:
			s.show_invite("g", "A friend with a long name", true))


func test_play_online_with_games() -> void:
	await _check(func() -> Control: return XoriaNearbyScreen.new(), "Play online, games",
		func(s: XoriaNearbyScreen) -> void:
			var row := XoriaNearbyScreen.make_row(XoriaIcon.RING, XoriaPalette.MUTED,
				"Starry Puddle", "Their turn")
			s._add_remind(row, "f", "Starry Puddle")
			row.add_child(XoriaUI.button("Open", true, false, 44))
			s.games_rows.add_child(XoriaNearbyScreen.wrap_row(row)))


func test_an_invite_shows_low_and_only_where_it_covers_nothing() -> void:
	for scale in TEXT_SCALES:
		var screens := XoriaScreens.new()
		_show(screens, LAYOUTS["small phone"], scale, true, false)
		screens.show_screen(screens.title)
		screens.invite.show_invite("g", "Starry Puddle")
		await wait_process_frames(4)
		var banner: Control = screens.invite._panel
		var bottom: Control = screens.title._bottom
		assert_lt(banner.get_global_rect().end.y, bottom.get_global_rect().position.y + 1.0, "above the buttons")
		assert_false(banner.get_global_rect().intersects(screens.title._top.get_global_rect()), "below the name")
		for elsewhere in [screens.new_game, screens.settings, screens.menu, null]:
			screens.show_screen(elsewhere)
			assert_false(screens.invite.visible, "kept off menus and the play view")
		screens.show_screen(screens.nearby)
		assert_true(screens.invite.visible, "on Play online too")
