extends SceneTree
## Draws the boot splash (assets/ui/studio/boot-splash.png) from the studio
## card itself, so the splash Godot shows while the game loads is the same
## card the opening then shows on the cloud. The splash is the whole
## 1280x720 game screen drawn at twice that size, with the card where the
## opening puts it, so it stays sharp on high-density screens and Godot can
## scale it to fit the window (stretch mode Keep) like the game itself.
## Run with a renderer, e.g.:
##   godot --path . --rendering-method gl_compatibility -s tools/brand/make_boot_splash.gd

const OUT := "res://assets/ui/studio/boot-splash.png"
## A square splash for phones and tablets: whatever the screen's shape, fitting
## a square to it keeps the card centred and a sensible size (the wide one
## shrinks to a speck on a portrait phone). Used on mobile builds only.
const OUT_SQUARE := "res://assets/ui/studio/boot-splash-square.png"
const BASE := Vector2i(1280, 720)
const SCALE := 2
const SQUARE_BASE := Vector2i(440, 440)
const SQUARE_SCALE := 3


func _initialize() -> void:
	var wide := _card_viewport(BASE, SCALE)
	var square := _card_viewport(SQUARE_BASE, SQUARE_SCALE)
	_save.call_deferred([[wide, OUT], [square, OUT_SQUARE]])


func _card_viewport(base: Vector2i, scale: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = base * scale
	vp.size_2d_override = base
	vp.size_2d_override_stretch = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var card := XoriaStudioCard.new()
	vp.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(card.get_child(0) as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return vp


func _save(jobs: Array) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	for job in jobs:
		var img: Image = (job[0] as SubViewport).get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(job[1]))
		print("wrote ", job[1], " ", img.get_size())
	quit()
