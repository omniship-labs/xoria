extends GutTest
## The villagers as drawn (issue #54): every land has its own people, light
## enough for a phone, and their poses show what their brains are doing.

const F = preload("res://game/villagers/villager_figure.gd")


func test_every_land_has_six_people_of_its_own_with_the_named_ones_first() -> void:
	var leads := ["ferrel", "brannock", "saska", "wexa", "pell", "rue", "ysolde", "tamsa", "orlo"]
	for l in 9:
		var people := F.people(XoriaLandArt.LANDS[l])
		assert_eq(people.size(), 6, XoriaLandArt.LANDS[l])
		assert_eq(people[0].name, leads[l])
		assert_eq(people[4].name, "child")
		assert_lt(people[4].tall, 0.75, "a child is small")


func test_they_are_light_and_about_a_metre_tall() -> void:
	for l in 9:
		for who in F.people(XoriaLandArt.LANDS[l]):
			var mesh: Mesh = who.mesh
			assert_eq(mesh.get_surface_count(), 1, "one draw: " + who.name)
			@warning_ignore("integer_division")
			assert_lte(mesh.get_faces().size() / 3, 1500, who.name)
			assert_between(who.tall as float, 0.65, 1.1)
			assert_almost_eq(mesh.get_aabb().position.y, 0.0, 0.03, "feet on the ground: " + who.name)


func test_every_corner_says_which_part_it_moves_with() -> void:
	var mesh: Mesh = F.people("pine_wood")[0].mesh
	var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var parts := {}
	for uv in uvs:
		parts[int(uv.x * 8.0)] = true
	assert_eq(parts.size(), 6)


func test_poses_differ_and_ease_in() -> void:
	var fig := F.new()
	add_child_autofree(fig)
	fig.become(F.people("rust_wastes")[1])
	fig.pose(F.Act.STAND, 0.0, 0.0)
	fig.pose(F.Act.WAVE, 0.0, 0.016)
	assert_between(fig.arms.x, 0.05, 1.5, "partway up")
	for i in 60:
		fig.pose(F.Act.WAVE, 0.0, 0.016)
	assert_gt(fig.arms.x, 2.5, "arm up")
	for i in 90:
		fig.pose(F.Act.SIT, 0.0, 0.016)
	assert_gt(fig.sunk, 0.1, "sat down")


func test_full_hands_stay_low() -> void:
	for act in [F.Act.CHEER, F.Act.DANCE, F.Act.CLAP, F.Act.WAVE]:
		assert_lt((F.look_of(act, 0.3, 0.0, true, false)[0] as Vector4).y, 0.8)


func test_reduced_motion_is_gentler() -> void:
	var lively := 0.0
	var calm := 0.0
	for i in 20:
		var t := i * 0.1
		lively = maxf(lively, absf((F.look_of(F.Act.DANCE, t, 0.0, false, false)[0] as Vector4).x - 1.5))
		calm = maxf(calm, absf((F.look_of(F.Act.DANCE, t, 0.0, false, true)[0] as Vector4).x - 1.5))
	assert_lt(calm, lively * 0.6)
