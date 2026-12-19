class_name XoriaBootLog
extends RefCounted
## Milestones of the launch, with how long each took. On the web a phone with
## the page opened at ?log shows them (the console is out of reach there); in
## the iPhone and Android apps they go to the device log (Console on a Mac,
## or logcat) and to the game's log file, user://logs/godot.log, so a launch
## that hangs or is closed shows how far it got.


static func mark(what: String) -> void:
	if enabled():
		print(line(what, Time.get_ticks_msec()))


## The line for one milestone, at this many milliseconds since launch.
static func line(what: String, msec: int) -> String:
	return "[boot] %s at %.1f s" % [what, msec / 1000.0]


## Everywhere but a headless run (the tests), which draws nothing to time.
static func enabled() -> bool:
	return DisplayServer.get_name() != "headless"


## Marks the first frame the engine draws (the end of the boot screen).
static func mark_first_frame() -> void:
	if enabled():
		RenderingServer.frame_post_draw.connect(func() -> void:
			mark("first frame drawn")
			_report_fps(), CONNECT_ONE_SHOT)


## Every 5 s after the first frame, how many frames a second it draws.
static func _report_fps() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in 12:
		await tree.create_timer(5.0).timeout
		print("[boot] %d fps at %.1f s" % [Engine.get_frames_per_second(), Time.get_ticks_msec() / 1000.0])


## Whether the page address carries a switch, like ?log&noclouds (web only),
## to try the launch without one part and find what holds it up on a phone.
static func flag(name: String) -> bool:
	if not OS.has_feature("web"):
		return false
	var search := str(JavaScriptBridge.eval("location.search", true))
	return search.substr(1).split("&").has(name)


## Turns off what the address asks: noclouds, noshadows, nolights (land night
## lights), nolands, noworld. Prints what it turned off.
static func apply_switches(world: Node3D) -> void:
	if not OS.has_feature("web"):
		return
	if flag("noclouds"):
		world.get("clouds").visible = false
		mark("switch: clouds off")
	if flag("noshadows"):
		(world.get_node("Sun") as DirectionalLight3D).shadow_enabled = false
		mark("switch: shadows off")
	if flag("nolights"):
		for l: Light3D in world.find_children("*", "OmniLight3D", true, false):
			l.visible = false
		mark("switch: land lights off")
	if flag("nolands"):
		world.get_node("Board").visible = false
		mark("switch: lands off")
	if flag("noworld"):
		world.visible = false
		mark("switch: world off")
