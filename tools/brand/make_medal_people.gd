extends SceneTree
## Draws the island's people for the achievement medals about walking in
## Explore: each in a pose from the walk, on nothing, as the pictures that
## art/game_center/scripts/ach_walking.py puts in the medals. Run again after
## the people change (it needs a screen to draw on):
##   godot --rendering-driver opengl3 -s tools/brand/make_medal_people.gd

const OUT := "res://art/game_center/people/"
const SIZE := 1536
const Act = XoriaVillagerFigure.Act
## Each picture: whose land, who, doing what, at which moment of it (seconds,
## or metres walked), how far they are turned from facing us, in degrees, and
## the arms, where they are held another way than in the game (as in
## XoriaVillagerFigure.arms), to be seen past the head.
const PICTURES := {
	"first_steps": ["village_green", "child", Act.WALK, 0.14, 34.0],
	"wanderer": ["pine_wood", "ferrel", Act.WALK, 0.13, 30.0],
	"top_of_world": ["snowy_ridge", "child", Act.CHEER, 0.1, 8.0, Vector4(0.0, 0.0, 1.85, 1.85)],
	"old_pine": ["pine_wood", "pip", Act.WAVE, 0.15, -16.0, Vector4(0.0, 0.0, 1.95, 0.6)],
	"every_tree": ["pine_wood", "child", Act.CLIMB, 0.1, 58.0],
	"swim_lands": ["pirate_cove", "rue", Act.CHEER, 0.4, 10.0, Vector4(-0.5, -0.9, 1.95, 1.2)],
	"round_rim": ["cliff_falls", "fenn", Act.RUN, 0.2, 42.0],
}


func _initialize() -> void:
	_draw_all()


func _draw_all() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for id: String in PICTURES:
		var p: Array = PICTURES[id]
		var view := SubViewport.new()
		view.size = Vector2i(SIZE, SIZE)
		view.transparent_bg = true
		view.own_world_3d = true
		view.msaa_3d = Viewport.MSAA_8X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		_light(view)
		var who := XoriaVillagerFigure.new()
		view.add_child(who)
		for one: Dictionary in XoriaVillagerFigure.people(p[0]):
			if one.name == p[1]:
				who.become(one)
		who.walked = p[3]
		who.pose(p[2], p[3], 0.0)
		if p.size() > 5:
			who.set_instance_shader_parameter(&"arms", p[5])
		who.stand(Vector3.ZERO, PI + deg_to_rad(p[4]))
		var camera := Camera3D.new()
		view.add_child(camera)
		camera.fov = 20.0
		camera.look_at_from_position(Vector3(0, 0.75, 4.3) * who.tall, Vector3(0, 0.6, 0) * who.tall)
		camera.current = true
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png(OUT + id + ".png")
		view.queue_free()
	quit()


func _light(view: SubViewport) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
	sun.light_energy = 1.25
	view.add_child(sun)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.93, 0.95, 1.0)
	air.environment.ambient_light_energy = 1.15
	view.add_child(air)
