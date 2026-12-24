extends GutTest
## On the web particles drift without the engine's turbulence, whose shader took
## a phone's browser seconds to prepare (issue #71).


func _swirl() -> GPUParticles3D:
	var effect := GPUParticles3D.new()
	var air := ParticleProcessMaterial.new()
	air.turbulence_enabled = true
	air.turbulence_noise_strength = 2.0
	effect.process_material = air
	return effect


func test_the_swirl_becomes_a_bend() -> void:
	var root := Node3D.new()
	autofree(root)
	var effect := _swirl()
	root.add_child(effect)
	XoriaPlainParticles.apply(root, true)
	var air: ParticleProcessMaterial = effect.process_material
	assert_false(air.turbulence_enabled)
	assert_almost_eq(air.tangential_accel_max, 2.0 * XoriaPlainParticles.BEND, 0.001)
	assert_almost_eq(air.tangential_accel_min, -2.0 * XoriaPlainParticles.BEND, 0.001)


func test_the_apps_keep_the_swirl() -> void:
	var effect := _swirl()
	autofree(effect)
	XoriaPlainParticles.apply(effect, false)
	assert_true((effect.process_material as ParticleProcessMaterial).turbulence_enabled)


## No swirl is left in any land, nor in what a landing mark throws up there.
func test_no_land_swirls_on_the_web() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	add_child_autofree(world)
	await wait_process_frames(2)
	for land in 9:
		world.rehearse_reactions(land, Vector3.ZERO)
	XoriaPlainParticles.apply(world, true)
	var effects := world.find_children("*", "GPUParticles3D", true, false)
	assert_gt(effects.size(), 0)
	for effect: GPUParticles3D in effects:
		var air := effect.process_material as ParticleProcessMaterial
		assert_true(air == null or not air.turbulence_enabled, String(effect.name))
