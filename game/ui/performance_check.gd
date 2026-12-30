class_name XoriaPerformanceCheck
extends Control
## Finds out what slows this device down (issue #71). It takes one part of the
## picture away at a time (the shadows, the plants, the villagers and so on),
## times the frames with and without it, and shows what each part costs, all
## on one panel to share. It times every land first, then
## flies from land to land placing a mark on each to catch the pauses, then
## takes the picture apart over every land and over the whole board, all by day.
## Then night falls: every land is timed once more, and the slowest taken apart.
## About six minutes in all; stopped early, it shows the views it finished. The report ends
## with the pauses in the play before it (pause_log.gd).
##
## It is for measuring, not for players: its button only shows beside the
## frame meter, in a game on this device. The game waits underneath, and
## everything is put back as it was at the end.
##
## A screen shows at most 60 (or 120) frames a second however little there is
## to draw, so on a fast device a saving would not show. The 3D picture is
## then drawn larger than the screen needs until a frame takes long enough to
## see one, and the panel says so.

## Done, or stopped early: the results are put away.
signal closed
## Share was pressed: send these results on (main.gd opens the share sheet).
signal share_pressed(text: String)

const R = preload("res://core/rules.gd")
## Stands for the whole board where a land's number goes.
const BOARD := -1
## How many views are taken apart: every land and the whole board by day, and
## one land at night.
const VIEWS := 11
## Views side by side in one table.
const ABREAST := 2
## A frame should take this long, in milliseconds, for a saving to show.
const TARGET_MS := 28.0
## Or this many times as long as a frame with nothing drawn, if that is more.
const LOAD_ROOM := 1.3
## How much larger the picture may be drawn, along each side.
const MAX_LOAD := 3.0
## Below this many milliseconds a part's cost is lost in the noise.
const NOISE_MS := 0.3
## What the panel's buttons and edges take of the screen's height.
const ROOM := 150.0
## Longest time a frame that ends early at the screen's own rate may take over it.
const CAP_SLACK := 1.06

## Seconds to let a change settle, and to time after that.
var settle := 0.3
var measure := 0.6
## Seconds a placed mark is watched for, from the tap to its ring of light.
var placing := 1.2
## How long to draw flat out before the first timing. A phone's graphics chip
## runs slowly while there is little to do and takes a moment to speed up, which
## can make the lands timed first look dearer than they are.
var warm_up := 3.0
## Seconds the lands take from their day to their night look and back (the
## slowest are the standing stones, standing_stones_night.gd).
var dusk := 9.5
var running := false
## How long a frame takes with nothing drawn, in milliseconds. Longer than the
## screen's own when the device holds everything back, as a browser does on a
## hot phone or one saving power: then no saving in the game can show.
var idle_ms := 0.0
## The frame rate the game was held to before the check, in words (main.gd).
var held := ""
## One entry per view, the slowest land and the whole board first, then the
## other lands from the slowest: { name, plain_ms, load, base_ms, gpu_ms, script_ms,
## draws, triangles, costs: { part: { ms, capped } } }.
var results: Array[Dictionary] = []
## One entry per land, the slowest first: { land, name, plain_ms, load, base_ms,
## flying_ms, placing_ms, draws, triangles, night_ms }.
var land_results: Array[Dictionary] = []

var stop_button: Button
var done_button: Button
var share_button: Button
## Puts the light back as the game had it (main.gd's theme or real sky).
var relight := Callable()
## The pauses in the play before the test, for the report.
var play: XoriaPauseLog
var progress: Label
var _bar: Control
var _panel_holder: Control
var _world: XoriaWorld
var _rig: XoriaCameraRig
var _living: Array[Node] = []
var _cancelled := false
var _step := 0
var _portrait := false  # as the screens start out
## When this frame's game code began, and how long it has run in all.
var _code_from := 0
var _code_usec := 0


func _init() -> void:
	name = "PerformanceCheck"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # no taps reach the game
	_bar = MarginContainer.new()
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.add_theme_constant_override("margin_bottom", 40)
	add_child(_bar)
	var pill := XoriaUI.glass_panel(28, 8, 18)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.add_child(pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	pill.add_child(row)
	progress = XoriaUI.label("", 14, XoriaPalette.CREAM, 500)
	progress.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(progress)
	stop_button = XoriaUI.button("Stop", true, false, 44)
	stop_button.pressed.connect(stop)
	row.add_child(stop_button)
	_panel_holder = CenterContainer.new()
	_panel_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_holder)


## The two tables stand one above the other upright, side by side otherwise.
func set_portrait(tall: bool) -> void:
	if tall == _portrait:
		return
	_portrait = tall
	if _panel_holder.get_child_count() > 0:
		_show_results()


## Runs the whole test. The world, the camera, the villagers and animals are the
## game's own; the caller has stopped the game from moving on.
func run(world: XoriaWorld, rig: XoriaCameraRig, living: Array[Node]) -> void:
	if running:
		return
	running = true
	_cancelled = false
	_world = world
	_rig = rig
	_living = living
	results = []
	land_results = []
	_step = 0
	_clear_panel()
	_bar.visible = true
	var vp := get_viewport()
	var before := {
		"max_fps": Engine.max_fps,
		"view": rig.view,
		"night": world.night,
		"land": rig.land,
	}
	Engine.max_fps = 0
	get_tree().process_frame.connect(_code_starts)
	RenderingServer.frame_pre_draw.connect(_code_ends)
	vp.size_changed.connect(stop)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	idle_ms = await _time_idle()
	await _turn_night(false)
	await _measure_lands(vp)
	var views := land_results.map(func(l: Dictionary) -> int: return l.land)
	if not views.is_empty():
		views.insert(1, BOARD)
	for view: int in views:
		if not _cancelled:
			await _measure_view(view, vp)
	if not _cancelled:
		await _turn_night(true)
		var slowest := await _measure_nights(vp)
		if not _cancelled:
			await _measure_view(slowest, vp)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), false)
	vp.size_changed.disconnect(stop)
	RenderingServer.frame_pre_draw.disconnect(_code_ends)
	get_tree().process_frame.disconnect(_code_starts)
	XoriaPhoneTier.apply(vp)  # in case the phone was turned meanwhile
	Engine.max_fps = before.max_fps
	if relight.is_valid():
		relight.call()
	else:
		world.set_night(before.night)
	if before.view == XoriaCameraRig.View.PLAY and before.land >= 0:
		rig.view_land(before.land, true)
	else:
		rig.view_world(true)
	rig.settle_mist()
	running = false
	_bar.visible = false
	if results.is_empty():
		closed.emit()
	else:
		_show_results()


## Stops the test before its end and puts everything back.
func stop() -> void:
	_cancelled = true


## Away from the game the frames stand still, so what was timed is worthless.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		stop()


# The game's own code runs from the start of a frame until the drawing.
func _code_starts() -> void:
	_code_from = Time.get_ticks_usec()


func _code_ends() -> void:
	_code_usec += Time.get_ticks_usec() - _code_from


## Takes the parts away one at a time over a land, or over the whole board.
func _measure_view(land: int, vp: Viewport) -> void:
	if land == BOARD:
		_rig.view_world(true)
	else:
		_rig.view_land(land, true)
	var scale := vp.scaling_3d_scale
	var mode := vp.scaling_3d_mode
	var cap := maxf(_shortest_frame(), idle_ms)
	_say("Getting ready")
	var plain := await _time(vp)
	var base := await _load_up(vp, plain)
	var load := vp.scaling_3d_scale / scale
	var view := {
		"name": view_name(land, _world.night), "plain_ms": plain.ms, "load": load, "base_ms": base.ms,
		"gpu_ms": plain.gpu, "script_ms": plain.script, "draws": plain.draws,
		"triangles": plain.triangles, "costs": {},
	}
	var parts := _parts(vp)
	for part: Dictionary in parts:
		if _cancelled:
			break
		_say(part.name + ", " + view.name)
		if part.get("empty", false):
			view.costs[part.name] = {"ms": 0.0, "capped": false}
			continue
		part.off.call()
		var without := await _time(vp)
		part.on.call()
		# Timed again after each part: a phone slows down as it warms up.
		var after := await _time(vp)
		view.costs[part.name] = {
			"ms": cost(base.ms, after.ms, without.ms),
			"capped": without.ms <= cap * CAP_SLACK,
		}
		base = after
	vp.scaling_3d_scale = scale
	vp.scaling_3d_mode = mode
	if not _cancelled:
		results.append(view)


## Draws more pixels until a frame takes long enough for a saving to show,
## and leaves the picture that large. Returns the last timing.
func _load_up(vp: Viewport, plain: Dictionary) -> Dictionary:
	var scale := vp.scaling_3d_scale
	var load := 1.0
	var timed := plain
	var target := maxf(TARGET_MS, idle_ms * LOAD_ROOM)
	while timed.ms < target and load < MAX_LOAD and vp.scaling_3d_scale < 2.0 and not _cancelled:
		load = minf(load * next_load(timed.ms, target), MAX_LOAD)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = minf(scale * load, 2.0)
		timed = await _time(vp)
	return timed


## Times every land as played, and drawn larger, the same for all so that
## they compare even where each keeps up with the screen.
func _measure_lands(vp: Viewport) -> void:
	var scale := vp.scaling_3d_scale
	var mode := vp.scaling_3d_mode
	_rig.view_land(XoriaLandArt.LANDS.keys()[0], true)
	_say("Getting ready")
	await _wait(warm_up)
	await _load_up(vp, await _time(vp))
	var load := vp.scaling_3d_scale / scale
	vp.scaling_3d_scale = scale
	vp.scaling_3d_mode = mode
	# There and back again, each land's faster time kept: a phone that slowed
	# down for a moment would otherwise make the wrong land look slowest.
	var order: Array = XoriaLandArt.LANDS.keys()
	var back := order.duplicate()
	back.reverse()
	var timed := {}
	for land: int in order + back:
		if _cancelled:
			break
		_rig.view_land(land, true)
		_say(land_name(land))
		var plain := await _time(vp)
		var base := plain
		if load > 1.0 and not _cancelled:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = scale * load
			base = await _time(vp)
			vp.scaling_3d_scale = scale
			vp.scaling_3d_mode = mode
		var now := {"land": land, "name": land_name(land), "plain_ms": plain.ms, "load": load,
			"base_ms": base.ms, "draws": plain.draws, "triangles": plain.triangles}
		timed[land] = faster(timed[land], now) if timed.has(land) else now
	_rig.view_land(order[-1], true)
	for land: int in timed:
		if _cancelled:
			break
		_say("Flying to " + land_name(land))
		timed[land].flying_ms = await _time_flying(land)
		_say("Placing a mark, " + land_name(land))
		timed[land].placing_ms = await _time_placing(land)
	if _cancelled:
		return
	land_results.assign(timed.values())
	land_results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.base_ms > b.base_ms)


## Brings the day or the night, and waits until every land has its look for it.
func _turn_night(on: bool) -> void:
	_say("Night falls" if on else "Daylight")
	var turns := _world.night != on
	_world.set_night(on)
	if not turns:
		return
	for land: int in XoriaLandArt.LANDS:
		var lights := _world.night_lights(land)
		if on and lights:
			for lamp in lights.lamp_count():
				lights.light_lamp(lamp)  # nobody walks round to light them
	await _wait(dusk)


## Times every land at night, drawn as large as by day, there and back again.
## Returns the slowest.
func _measure_nights(vp: Viewport) -> int:
	var scale := vp.scaling_3d_scale
	var mode := vp.scaling_3d_mode
	var order := land_results.duplicate()
	var back := order.duplicate()
	back.reverse()
	for land: Dictionary in order + back:
		if _cancelled:
			break
		_rig.view_land(land.land, true)
		_say(land.name + ", at night")
		if land.load > 1.0:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = scale * land.load
		var timed := await _time(vp)
		if not _cancelled:
			land.night_ms = minf(land.get("night_ms", INF), timed.ms)
	vp.scaling_3d_scale = scale
	vp.scaling_3d_mode = mode
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.get("night_ms", 0.0) > b.get("night_ms", 0.0))
	return order[0].land


## The longest frame on the flight to a land, in milliseconds; 0 when flights
## are off.
func _time_flying(land: int) -> float:
	await _wait(settle)
	_rig.view_land(land)
	var longest := 0.0
	var last := Time.get_ticks_usec()
	while _rig.is_flying() and not _cancelled:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		longest = maxf(longest, (now - last) / 1000.0)
		last = now
	_rig.view_land(land, true)
	return longest


## The longest frame while a mark rises on a land, in milliseconds: a stutter
## there shows here and not in the average. The mark and what the land throws
## up are taken away again.
func _time_placing(land: int) -> float:
	await _wait(settle)
	var marks := XoriaMarks.new()
	marks.layout = _world.fields
	_world.marks.add_child(marks)
	var move := R.move_of(land, 4)
	var longest := 0.0
	var from := Time.get_ticks_usec()
	var last := from
	marks.place(move, R.CROSS, true)
	var thrown := _world.rehearse_reactions(land, _world.field_world_position(move))
	while longest == 0.0 or (Time.get_ticks_usec() - from < placing * 1e6 and not _cancelled):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		longest = maxf(longest, (now - last) / 1000.0)
		last = now
	marks.queue_free()
	for node in thrown:
		if is_instance_valid(node):
			node.queue_free()
	return longest


## Two timings of one land, as one: the shorter of each.
static func faster(first: Dictionary, second: Dictionary) -> Dictionary:
	var out := first.duplicate()
	for what: String in ["plain_ms", "base_ms"]:
		out[what] = minf(first[what], second[what])
	return out


## "Whole board", "Jungle falls" or "Jungle falls, at night".
static func view_name(land: int, at_night: bool) -> String:
	return ("Whole board" if land == BOARD else land_name(land)) + (", at night" if at_night else "")


## "Jungle falls".
static func land_name(land: int) -> String:
	var words := (XoriaLandArt.LANDS[land] as String).replace("_", " ")
	return words[0].to_upper() + words.substr(1)


## How many times larger to draw each side next, after a frame of this long.
## The time goes with the pixels, so with the square of the side.
static func next_load(ms: float, target := TARGET_MS) -> float:
	return clampf(sqrt(target / maxf(ms, 1.0)) * 1.05, 1.15, 1.6)


## What a part costs: the frames with it, timed on both sides, less the
## frames without it.
static func cost(before_ms: float, after_ms: float, without_ms: float) -> float:
	return maxf((before_ms + after_ms) * 0.5 - without_ms, 0.0)


## The shortest a frame can be on this screen, in milliseconds.
static func _shortest_frame() -> float:
	var rate := DisplayServer.screen_get_refresh_rate()
	return 1000.0 / (rate if rate > 1.0 else 60.0)


## The average frame with the drawing switched off, in milliseconds.
func _time_idle() -> float:
	_say("Nothing drawn")
	await _wait(settle)
	RenderingServer.render_loop_enabled = false
	var frames := 0
	var from := Time.get_ticks_usec()
	while not _cancelled and (frames < 3 or Time.get_ticks_usec() - from < measure * 1e6):
		await get_tree().process_frame
		frames += 1
	RenderingServer.render_loop_enabled = true
	return (Time.get_ticks_usec() - from) / 1000.0 / maxi(frames, 1)


## The average frame, once the last change has settled.
func _time(vp: Viewport) -> Dictionary:
	await _wait(settle)
	var rid := vp.get_viewport_rid()
	var frames := 0
	var gpu := 0.0
	_code_usec = 0
	var from := Time.get_ticks_usec()
	while frames < 3 or (Time.get_ticks_usec() - from) < measure * 1e6:
		await get_tree().process_frame
		frames += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if _cancelled:
			break
	var info := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var shadow := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	return {
		"ms": (Time.get_ticks_usec() - from) / 1000.0 / frames,
		"gpu": gpu / frames,
		"script": _code_usec / 1000.0 / frames,
		"draws": RenderingServer.viewport_get_render_info(rid, info,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"triangles": RenderingServer.viewport_get_render_info(rid, info,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			+ RenderingServer.viewport_get_render_info(rid, shadow,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
	}


func _wait(seconds: float) -> void:
	var from := Time.get_ticks_usec()
	var frames := 0
	while frames < 2 or (Time.get_ticks_usec() - from) < seconds * 1e6:
		await get_tree().process_frame
		frames += 1
		if _cancelled:
			return


func _say(what: String) -> void:
	_step += 1
	var steps := VIEWS * (PART_NAMES.size() + 1) + 6 * XoriaLandArt.LANDS.size() + 4
	progress.text = "Test %d of %d: %s" % [_step, steps, what.to_lower()]


# --- The parts ------------------------------------------------------------------

const PART_NAMES: Array[String] = ["Shadows", "Leaf shadows", "Plants", "Lands", "Villagers",
	"Moving effects", "Mist and light", "Baked shade", "Night lights", "Glow", "Half the pixels", "Everything 3D"]


## Each part: its name, and how to take it away and put it back.
func _parts(vp: Viewport) -> Array[Dictionary]:
	var sun := _world.get_node_or_null("Sun") as DirectionalLight3D
	var env := _world.atmosphere.env
	var plants: Array[Node] = []
	var leaves: Array[Node] = []
	var moving: Array[Node] = []
	for g: GeometryInstance3D in _world.lands.find_children("*", "GeometryInstance3D", true, false):
		if g is GPUParticles3D or g is CPUParticles3D:
			moving.append(g)
		elif _is_plant(g):
			plants.append(g)
			if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				leaves.append(g)
	var misty: Array[Node] = [_world.atmosphere]
	var lamps: Array[Node] = []
	for land: int in XoriaLandArt.LANDS:
		if _world.night and _world.night_lights(land):
			lamps.append(_world.night_lights(land))
	var scale := vp.scaling_3d_scale
	var shadows := sun != null and sun.shadow_enabled
	var glow := env != null and env.glow_enabled
	return [
		{"name": PART_NAMES[0], "off": func() -> void: _set_shadows(sun, false),
			"on": func() -> void: _set_shadows(sun, shadows)},
		{"name": PART_NAMES[1], "off": func() -> void: _cast(leaves, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
			"on": func() -> void: _cast(leaves, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)},
		_hiding(PART_NAMES[2], plants),
		_hiding(PART_NAMES[3], [_world.lands]),
		_hiding(PART_NAMES[4], _living, true),
		_hiding(PART_NAMES[5], moving),
		_hiding(PART_NAMES[6], misty),
		_hiding(PART_NAMES[7], _world.lands.find_children("*", "Decal", true, false)),
		_hiding(PART_NAMES[8], lamps),
		{"name": PART_NAMES[9], "off": func() -> void: _set_glow(env, false),
			"on": func() -> void: _set_glow(env, glow)},
		{"name": PART_NAMES[10], "off": func() -> void: vp.scaling_3d_scale = scale * sqrt(0.5),
			"on": func() -> void: vp.scaling_3d_scale = scale},
		{"name": PART_NAMES[11], "off": func() -> void: vp.disable_3d = true,
			"on": func() -> void: vp.disable_3d = false},
	]


## A part that goes by hiding these nodes, and with asleep by stopping their
## code too. Only what shows now is hidden, so nothing comes back that the
## game itself had put away.
static func _hiding(part: String, nodes: Array[Node], asleep: bool = false) -> Dictionary:
	var shown: Array[Node] = nodes.filter(func(n: Node) -> bool: return n is Node3D and (n as Node3D).visible)
	var modes := shown.map(func(n: Node) -> int: return n.process_mode)
	return {
		"name": part,
		"empty": shown.is_empty(),
		"off": func() -> void:
			for n: Node3D in shown:
				n.visible = false
				if asleep:
					n.process_mode = Node.PROCESS_MODE_DISABLED,
		"on": func() -> void:
			for i in shown.size():
				(shown[i] as Node3D).visible = true
				shown[i].process_mode = modes[i],
	}


static func _set_shadows(sun: DirectionalLight3D, on: bool) -> void:
	if sun:
		sun.shadow_enabled = on


static func _set_glow(env: Environment, on: bool) -> void:
	if env:
		env.glow_enabled = on


static func _cast(nodes: Array[Node], how: int) -> void:
	for n: GeometryInstance3D in nodes:
		n.cast_shadow = how


## Whether a prop is a plant: anything drawn with a shader that sways.
static func _is_plant(g: GeometryInstance3D) -> bool:
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return false
	for s in mesh.get_surface_count():
		var mat := (g as MeshInstance3D).get_active_material(s) if g is MeshInstance3D else mesh.surface_get_material(s)
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader \
				and (mat as ShaderMaterial).shader.resource_path.contains("_sway"):
			return true
	return false


# --- The results ----------------------------------------------------------------

func _clear_panel() -> void:
	for c in _panel_holder.get_children():
		_panel_holder.remove_child(c)
		c.queue_free()


func _show_results() -> void:
	_clear_panel()
	var panel := XoriaUI.glass_panel(24, 12, 16)
	_panel_holder.add_child(panel)
	var halves := BoxContainer.new()
	halves.vertical = _portrait
	halves.add_theme_constant_override("separation", 6 if _portrait else 28)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 10)
	panel.add_child(all)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	all.add_child(scroll)
	scroll.add_child(halves)
	halves.add_child(table(rows(results.slice(0, ABREAST))))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	halves.add_child(col)
	col.add_child(table(land_rows(land_results)))
	col.add_child(XoriaUI.label(play_title(), 12, XoriaPalette.CREAM, 600))
	if not play.spent.is_empty():
		col.add_child(table(XoriaPauseLog.spent_rows(play.spent)))
	col.add_child(table(XoriaPauseLog.pause_rows(play.pauses)))
	for i in range(ABREAST, results.size(), ABREAST):
		col.add_child(table(rows(results.slice(i, i + ABREAST))))
	var about := XoriaUI.label(device_line() + "\n" + idle_line(), 11, XoriaPalette.MUTED)
	about.custom_minimum_size.x = 280
	col.add_child(about)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	share_button = XoriaUI.button("Share", true, false, 44)
	share_button.pressed.connect(func() -> void: share_pressed.emit(report()))
	done_button = XoriaUI.button("Done", true, true, 44)
	done_button.pressed.connect(func() -> void:
		_clear_panel()
		play.clear()  # the next report is about the play from here on
		closed.emit())
	for b: Button in [share_button, done_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(b)
	all.add_child(buttons)
	# As tall as it is, or as the screen allows: then the tables scroll.
	scroll.custom_minimum_size.y = minf(halves.get_combined_minimum_size().y, size.y - ROOM)


## Your play before the test, and for how long it was watched.
func play_title() -> String:
	return "Your play before the test, %s" % play.watched()


## The results as text, to share.
func report() -> String:
	var out: Array[String] = ["Xoria performance check", device_line(), idle_line(), as_text(land_rows(land_results)),
		play_title(), as_text(XoriaPauseLog.spent_rows(play.spent)), as_text(XoriaPauseLog.pause_rows(play.pauses))]
	for i in range(0, results.size(), ABREAST):
		out.append(as_text(rows(results.slice(i, i + ABREAST))))
	return "\n\n".join(out)


## A table as text: a line for each row, its cells set apart by a bar. Columns
## of spaces would come apart in a chat's lettering.
static func as_text(cells: Array[Array]) -> String:
	return "\n".join(cells.map(func(row: Array) -> String:
		return " | ".join(row.filter(func(cell: String) -> bool: return not cell.is_empty()))))


## A table: the first row and the first column are its headings.
static func table(cells: Array[Array]) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = cells[0].size()
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	for row: Array in cells:
		for i in row.size():
			var l := XoriaUI.label(row[i], 12, XoriaPalette.CREAM if i > 0 else XoriaPalette.MUTED, 500)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			if i > 0:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			else:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(l)
	return grid


## Every land, the slowest first: a frame as played, and drawn larger, by day
## and at night, and the longest frame on the flight there and while a mark is placed.
static func land_rows(lands: Array[Dictionary]) -> Array[Array]:
	var load: float = lands[0].load
	var out: Array[Array] = [["Each land, ms", "Played", "×%.1f" % load, "Night", "Flying", "Placing"]]
	for land in lands:
		out.append([land.name, "%.1f" % land.plain_ms, "%.1f" % land.base_ms,
			"%.1f" % land.night_ms if land.has("night_ms") else "–", longest_text(land.flying_ms), longest_text(land.placing_ms)])
	return out


static func longest_text(ms: float) -> String:
	return "%.0f" % ms if ms > 0.0 else "–"


## The table, one row at a time: how the game runs as it is, then what each
## part costs in milliseconds a frame, the dearest first.
static func rows(views: Array[Dictionary]) -> Array[Array]:
	var out: Array[Array] = []
	var line := func(title: String, value: Callable) -> void:
		out.append([title] + views.map(value))
	line.call("Performance check", func(v: Dictionary) -> String: return v.name)
	line.call("Frame as played", func(v: Dictionary) -> String: return "%.1f ms" % v.plain_ms)
	line.call("Frames a second", func(v: Dictionary) -> String: return "%d" % roundi(1000.0 / maxf(v.plain_ms, 0.1)))
	# Not every graphics chip can time itself; then it reads 0.
	line.call("Graphics chip", func(v: Dictionary) -> String: return "%.1f ms" % v.gpu_ms if v.gpu_ms > 0.0 else "–")
	line.call("Game code", func(v: Dictionary) -> String: return "%.1f ms" % v.script_ms)
	line.call("Draws", func(v: Dictionary) -> String: return str(int(v.draws)))
	line.call("Triangles", func(v: Dictionary) -> String: return "%dk" % roundi(v.triangles / 1000.0))
	line.call("Tested at", func(v: Dictionary) -> String: return "%.1f ms, ×%.1f" % [v.base_ms, v.load])
	line.call("What each part costs", func(_v: Dictionary) -> String: return "")
	var parts := PART_NAMES.duplicate()
	var total := func(part: String) -> float:
		return views.reduce(func(sum: float, v: Dictionary) -> float: return sum + v.costs[part].ms, 0.0)
	parts.sort_custom(func(a: String, b: String) -> bool: return total.call(a) > total.call(b))
	for part: String in parts:
		line.call(part, func(v: Dictionary) -> String: return cost_text(v.costs[part].ms, v.costs[part].capped))
	return out


## "4.2 ms"; "4.2+ ms" when the frames without the part ran into the screen's
## own limit, so the part costs at least that.
static func cost_text(ms: float, capped: bool) -> String:
	if ms < NOISE_MS:
		return "under %.1f ms" % NOISE_MS
	return "%.1f%s ms" % [ms, "+" if capped else ""]


## How fast the device lets anything run, to read the rest against.
func idle_line() -> String:
	return "Nothing drawn: %.1f ms a frame%s" % [idle_ms, " · " + held if not held.is_empty() else ""]


## What was measured: the device, its screen, the graphics and the version.
static func device_line() -> String:
	var screen := DisplayServer.window_get_size()
	return "%s · %s %s · %d×%d at %d Hz · %s · %s" % [OS.get_model_name(), OS.get_name(),
		OS.get_version(), screen.x, screen.y, roundi(1000.0 / _shortest_frame()),
		RenderingServer.get_current_rendering_method(),
		XoriaAboutScreen.version_text()]
