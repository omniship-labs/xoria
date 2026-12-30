extends SceneTree
## Films shots of the real game for the ad and the store videos. build.py runs
## this; the shots are described in shots.toml.
##
##   godot --path <folder> -s res://tools/film/film.gd --write-movie out.avi
##       --fixed-fps 30 -- --shots=shots.json --only=climb,flight [--stills=DIR]
##
## Prints "SHOT <name> <first frame> <frames>" for each shot, so build.py can
## cut the film up. With --stills it saves a few pictures of each shot instead.

const FPS := 30.0
const GRID_COLOUR := Color(1.0, 0.74, 0.28)
const HALF := 18.0
const EDGE := 6.0

var arg := {}
var shots := {}
var tall := false
var main: Node
var grid: Node3D
var hidden_layers: Array[CanvasLayer] = []
var _t := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		arg[kv[0]] = kv[1] if kv.size() > 1 else ""
	shots = JSON.parse_string(FileAccess.get_file_as_string(arg.shots))
	var tag := str(OS.get_process_id())
	var s := XoriaSettings.new()
	s.player_name = "Ari"
	s.rules_seen = true
	s.helped_games = XoriaSettings.HELPED_GAMES
	s.path = "user://film_%s.cfg" % tag
	s.save()
	main = load("res://game/main.tscn").instantiate()
	main.set_script(load("res://tools/film/film_main.gd"))
	main.settings_path = s.path
	main.scoreboard_path = "user://film_score_%s.json" % tag
	main.achievements_path = "user://film_ach_%s.json" % tag
	main.ask_rules = false
	main.ask_name = false
	main.eases = false
	main.paced = false
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	tall = root.size.y > root.size.x
	root.disable_3d = true
	main.finish_opening()
	main.show_title()
	for n in arg.only.split(","):
		await _shoot(n, shots[n])
	quit.call_deferred()


# --- One shot -----------------------------------------------------------------

func _shoot(n: String, shot: Dictionary) -> void:
	var before: Array = shot.get("before", [])
	main.stop_walking()
	main.rig.set_process(true)
	main.session.set_local()
	main.start_game(0)
	for m in before:
		if not main.session.play(int(m)):
			push_error("%s: move %d is not allowed" % [n, m])
		main.play_view.finish_now()
		if main.rig.is_flying():
			main.rig.skip_flight()
		await process_frame
	await _settle()
	var game_camera: bool = shot.camera is String
	var hud: bool = shot.get("hud", false)
	if game_camera:
		await _hand_over(shot)
	else:
		main.rig.set_process(false)
		main.world.clear_prop_fade()
		main.world.weather.set_active(int(shot.land))
		main.world.detail.set_active(int(shot.land))
		if shot.get("clear_props", false):
			main.world.fade_props_for(int(shot.land), main.rig.land_pose(int(shot.land)), true)
	main.screens.toast.clear()
	var play: Array = shot.get("play", [])
	var preview: float = shot.get("preview", 0.0)
	var skip: float = shot.get("skip", 0.0)
	var frames := roundi((float(shot.seconds) + skip) * FPS)
	var first := roundi(skip * FPS)
	var pictures := {}
	var flying := false
	if arg.has("stills"):
		for k in int(arg.get("count", "4")):
			pictures[first + roundi((frames - first - 1) * k / maxf(int(arg.get("count", "4")) - 1.0, 1.0))] = k
	# Two frames for the 3D to come back before the shot starts.
	for i in range(-2, frames):
		_t = i / FPS
		for p in play:
			if preview > 0.0 and i == roundi((p[0] - preview) * FPS):
				main.play_view.set_preview(int(p[1]))
			if i == roundi(p[0] * FPS):
				main.play_view.place(int(p[1]))
		var seen: bool = i >= first - 2 and (not arg.has("stills") or pictures.has(i) or pictures.has(i + 1))
		for d in shot.get("dark", []):
			seen = seen and not (_t > d[0] and _t < d[1])
		root.disable_3d = not seen
		if not hud:
			_hide_help()
		_show_ui(hud)
		if not game_camera:
			_aim(shot, _t - skip)
		elif shot.camera == "walk":
			_steer(shot, _t)
		elif shot.camera == "new_game" and i == roundi(shot.get("friend_at", 99.0) * FPS):
			main.screens.new_game.set_vs_computer(false)
			main.screens.new_game.set_online(true)
		_draw_grid(shot, _t - skip)
		if i == first and not arg.has("stills"):
			print("SHOT ", n, " ", Engine.get_frames_drawn(), " ", frames - first)
		if main.rig.is_flying() != flying:
			flying = not flying
			print("FLIGHT ", n, " ", "starts" if flying else "ends", " at ", snappedf(_t, 0.01), " s")
		if pictures.has(i):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s-%d.png" % [arg.stills, n, pictures[i]])
		await process_frame
	root.disable_3d = true
	await process_frame
	if grid:
		grid.queue_free()
		grid = null
	if shot.camera is String and shot.camera != "play":
		main.show_title()
		main.finish_launch_glide()


## Lets the marks, the people and the pictures of the lands come to rest.
func _settle() -> void:
	var wall := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall < 5000 or main.rig.is_flying() or main.play_view.locked:
		if main.rig.is_flying():
			main.rig.skip_flight()
		await process_frame
	await create_timer(3.0).timeout


## Shots seen through the game's own camera: play, New game, or Explore's walk.
func _hand_over(shot: Dictionary) -> void:
	match shot.camera:
		"new_game":
			main.show_title()
			main.finish_launch_glide()
			main.screens.show_screen(main.screens.new_game)
			main.screens.new_game.set_vs_computer(true)
			await create_timer(1.0).timeout
		"walk":
			main.open_explore()
			while not main.rig.is_free():
				if main.rig.is_flying():
					main.rig.skip_flight()
				await process_frame
			main.start_walking()
			main.rig.skip_flight()
			var walk: XoriaExploreWalk = main.walk
			walk.controls = null
			var at := Vector3(shot.from[0], 0.0, shot.from[1])
			var way := Vector2(shot.to[0] - shot.from[0], shot.to[1] - shot.from[1])
			walk.ground.need(at, 6.0)
			for i in 200:
				walk.ground.build_some(at, 50.0)
			at.y = main.world.terrain.height_at(at.x, at.z) + 0.3
			var water: float = walk.ground.water_at(Vector2(at.x, at.z))
			print("walk from ", at, " water ", water)
			if water > at.y:
				at.y = water - 0.3
			walk.walker.place(at, atan2(-way.x, -way.y))
			walk.yaw = walk.walker.heading + deg_to_rad(shot.get("turn", 0.0))
			walk.pitch = deg_to_rad(shot.get("pitch", -14.0))
			walk.far = shot.get("far", 2.6)
			walk._arm = walk.far
			walk._eye = walk.walker.position + Vector3.UP * walk.eye_height()
			# Under way before the shot starts.
			for i in 45:
				_steer(shot, 0.0)
				await process_frame


func _steer(shot: Dictionary, _at: float) -> void:
	var walk: XoriaExploreWalk = main.walk
	walk.walker.wish = Vector2(shot.to[0] - shot.from[0], shot.to[1] - shot.from[1]).normalized()
	walk.walker.running = shot.get("run", false)
	# The view stays where the shot put it, not swinging round behind them.
	walk._since_look = 0.0
	if shot.has("swing"):
		walk.yaw += deg_to_rad(shot.swing) / FPS


# --- The film's own camera ------------------------------------------------------

## Keys are [seconds, eye x, y, z, looks at x, y, z, field of view], in metres
## from the middle of the board. A tall picture may have its own.
func _aim(shot: Dictionary, t: float) -> void:
	var keys: Array = shot.tall if tall and shot.has("tall") else shot.camera
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var now := []
	for k in range(1, 8):
		now.append(_between(keys, i, k, t))
	var b: Transform3D = main.world.board.global_transform
	var cam: Camera3D = main.rig.camera
	cam.fov = now[6]
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	cam.global_transform = Transform3D(Basis.IDENTITY, b * Vector3(now[0], now[1], now[2])) \
		.looking_at(b * Vector3(now[3], now[4], now[5]), Vector3.UP)


## A smooth curve through the keys, at rest at both ends of a long shot.
func _between(keys: Array, i: int, k: int, t: float) -> float:
	var a: float = keys[i][0]
	var z: float = keys[i + 1][0]
	var s := clampf((t - a) / (z - a), 0.0, 1.0)
	var m := func(j: int) -> float:
		if j == 0 or j == keys.size() - 1:
			return (keys[i + 1][k] - keys[i][k]) / (z - a) * 0.4
		var left: float = (keys[j][k] - keys[j - 1][k]) / (keys[j][0] - keys[j - 1][0])
		var right: float = (keys[j + 1][k] - keys[j][k]) / (keys[j + 1][0] - keys[j][0])
		# No overshoot: flat where the curve turns, else the gentler slope.
		return 0.0 if left * right <= 0.0 else 2.0 * left * right / (left + right)
	var h := z - a
	return (2 * s ** 3 - 3 * s ** 2 + 1) * keys[i][k] + (s ** 3 - 2 * s ** 2 + s) * h * m.call(i) \
		+ (-2 * s ** 3 + 3 * s ** 2) * keys[i + 1][k] + (s ** 3 - s ** 2) * h * m.call(i + 1)


## A golden grid of light round the nine lands, drawn from the middle outwards.
func _draw_grid(shot: Dictionary, t: float) -> void:
	if not shot.has("grid_at") or t < shot.grid_at:
		return
	if grid == null:
		grid = Node3D.new()
		main.world.board.add_child(grid)
		for along_x in [true, false]:
			for line in [-HALF, -EDGE, EDGE, HALF]:
				for wide in [0.95, 0.3]:
					var bar := MeshInstance3D.new()
					var box := BoxMesh.new()
					box.size = Vector3(HALF * 2 + 0.3, 0.02, wide) if along_x \
						else Vector3(wide, 0.02, HALF * 2 + 0.3)
					bar.mesh = box
					var mat := StandardMaterial3D.new()
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.no_depth_test = true
					mat.disable_fog = true
					mat.albedo_color = Color(GRID_COLOUR, 0.3) if wide > 0.5 else Color(1.0, 0.9, 0.6, 0.95)
					mat.render_priority = 10 if wide > 0.5 else 11
					bar.material_override = mat
					bar.position = Vector3(0, 1.2, line) if along_x else Vector3(line, 1.2, 0)
					bar.set_meta("along_x", along_x)
					bar.set_meta("wait", 0.0 if absf(line) < 10.0 else 0.45)
					grid.add_child(bar)
	for bar in grid.get_children():
		var s := smoothstep(0.0, 0.7, t - shot.grid_at - bar.get_meta("wait"))
		bar.visible = s > 0.0
		bar.scale = Vector3(maxf(s, 0.001), 1, 1) if bar.get_meta("along_x") else Vector3(1, 1, maxf(s, 0.001))


# --- What the picture leaves out --------------------------------------------------

func _show_ui(on: bool) -> void:
	if on:
		for layer in hidden_layers:
			layer.visible = true
		hidden_layers.clear()
		return
	for n in main.find_children("*", "CanvasLayer", true, false):
		if n.visible:
			n.visible = false
			hidden_layers.append(n)


## The play-here signals, and the column of light a won land gets, which cuts
## through the picture when the camera isn't the game's own.
func _hide_help() -> void:
	for n in main.world.board.find_children("Signals*", "", true, false):
		n.visible = false
	for c in main.play_view.land_results.get_children():
		if c is MeshInstance3D and c.mesh is CylinderMesh and c.mesh.top_radius == 5.0:
			c.visible = false
