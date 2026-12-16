extends SceneTree
## Draws the boot splash (assets/ui/studio/boot-splash.png) from the studio
## card itself, so the splash Godot shows while the game loads is the same
## card the opening then shows on the cloud. Run with a renderer, e.g.:
##   godot --path . --rendering-method gl_compatibility -s tools/brand/make_boot_splash.gd

const OUT := "res://assets/ui/studio/boot-splash.png"
const SIZE := Vector2i(560, 300)


func _initialize() -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var card := XoriaStudioCard.new()
	vp.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(card.get_child(0) as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_save.call_deferred(vp)


func _save(vp: SubViewport) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("wrote ", OUT, " ", img.get_size())
	quit()
