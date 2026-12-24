class_name XoriaPlainParticles
extends RefCounted
## Particles without swirling air, for the web. The engine's turbulence is a
## large shader, and a browser took seconds to prepare it as the first mark
## landed in Jungle falls (issue #71). There each particle bends off its line to
## one side or the other instead, which costs nothing and looks much the same
## on a few butterflies or petals. The apps keep the swirl.

## How hard a particle bends, for each unit of the turbulence it replaces.
const BEND := 0.7


## Straightens the air of every particle effect at or under a node.
static func apply(root: Node, on := XoriaWorld.is_compatibility()) -> void:
	if not on:
		return
	var effects := root.find_children("*", "GPUParticles3D", true, false)
	if root is GPUParticles3D:
		effects.append(root)
	for effect: GPUParticles3D in effects:
		var air := effect.process_material as ParticleProcessMaterial
		if air == null or not air.turbulence_enabled:
			continue
		air.turbulence_enabled = false
		air.tangential_accel_min = -BEND * air.turbulence_noise_strength
		air.tangential_accel_max = BEND * air.turbulence_noise_strength
