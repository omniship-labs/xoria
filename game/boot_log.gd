class_name XoriaBootLog
extends RefCounted
## Milestones of the launch, printed on the web build only, so a phone with
## the page opened at ?log shows how far loading got and how long each step
## took (the console is out of reach there).


static func mark(what: String) -> void:
	if OS.has_feature("web"):
		print("[boot] %s at %.1f s" % [what, Time.get_ticks_msec() / 1000.0])


## Marks the first frame the engine draws (the end of the boot screen).
static func mark_first_frame() -> void:
	if OS.has_feature("web"):
		RenderingServer.frame_post_draw.connect(func() -> void: mark("first frame drawn"),
			CONNECT_ONE_SHOT)
