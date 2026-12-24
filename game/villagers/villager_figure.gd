class_name XoriaVillagerFigure
extends MeshInstance3D
## One villager as drawn (issue #54): one of the people built by
## art/villagers/scripts/, posed by turning their arms, legs and head in the
## shader. What they are doing comes from their brain; this only shows it.

## What a villager can be seen doing.
enum Act { STAND, WALK, CHEER, WAVE, POINT, DANCE, SIT, NAP, WORK, SULK, CLAP, WORRY, PAT, LEAP,
	CLIMB, RUN, FALL, SWIM, TREAD }

const PEOPLE := preload("res://assets/art/villagers/villagers.glb")
const SHADER := preload("res://assets/art/villagers/villager.gdshader")
const FADING := preload("res://assets/art/villagers/villager_fading.gdshader")
## Steps: how far the legs swing and how many strides a metre takes.
const STRIDE := 0.62
const STRIDES_PER_METRE := 1.9
## How quickly one pose turns into the next, per second.
const EASE := 11.0
## How far they sink to sit, for someone 1 m tall.
const SEAT := 0.165

static var _cast: Dictionary = {}
static var _material: ShaderMaterial
static var _fading: ShaderMaterial

## Their height in metres.
var tall := 1.0
## True when their hands are too full to swing as they walk.
var still := false
## Which of their land's people they are, e.g. "ferrel".
var person := ""
## How far they have walked, which drives their steps.
var walked := 0.0
var arms := Vector4.ZERO
var legs_head := Vector4.ZERO
var sunk := 0.0
var lean := 0.0
## How much of them is drawn, 0 to 1: less while they are in the player's view.
var seen := 1.0:
	set(v):
		if v == seen:
			return
		seen = v
		if _fading == null:
			_fading = ShaderMaterial.new()
			_fading.shader = FADING
		material_override = _material if seen >= 1.0 else _fading
		set_instance_shader_parameter(&"seen", seen if seen < 1.0 else null)


## The people of a land, by its folder name: name, mesh, height and so on, the
## named ones first.
static func people(land: String) -> Array:
	if _cast.is_empty():
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		var scene := PEOPLE.instantiate()
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			var parts := String(node.name).split("-")
			var extras: Dictionary = node.get_meta("extras", {})
			var of: Array = _cast.get_or_add(parts[0], [])
			of.append({"name": parts[1], "mesh": (node as MeshInstance3D).mesh,
				"tall": float(extras.get("tall", 1.0)), "still": bool(extras.get("still", false))})
		scene.free()
	return _cast.get(land, [])


func become(who: Dictionary) -> void:
	person = who.name
	mesh = who.mesh
	tall = who.tall
	still = who.still
	material_override = _material
	# Arms reach out of the mesh's own box when they lift.
	extra_cull_margin = 0.5


## Moves the pose on by delta seconds towards what act looks like at a time t
## (seconds, their own clock). calm keeps it gentle (reduced motion).
func pose(act: Act, t: float, delta: float, calm: bool = false) -> void:
	var goal := look_of(act, t, walked, still, calm)
	var k := 1.0 if delta <= 0.0 else 1.0 - exp(-EASE * delta)
	var was_arms := arms
	var was_legs := legs_head
	arms = arms.lerp(goal[0], k)
	legs_head = legs_head.lerp(goal[1], k)
	sunk = lerpf(sunk, goal[2], k)
	lean = lerpf(lean, goal[3], k)
	if not arms.is_equal_approx(was_arms) or delta <= 0.0:
		set_instance_shader_parameter(&"arms", arms)
	if not legs_head.is_equal_approx(was_legs) or delta <= 0.0:
		set_instance_shader_parameter(&"legs_head", legs_head)


## What each act looks like: [arms, legs and head, how far sunk, lean].
static func look_of(act: Act, t: float, distance: float, holding: bool, calm: bool) -> Array:
	var small := 0.4 if calm else 1.0
	match act:
		Act.WALK:
			var s := sin(distance * STRIDES_PER_METRE * TAU) * STRIDE
			var swing := 0.0 if holding else 0.6
			return [Vector4(-s * 0.8, s * swing, 0.0, 0.0), Vector4(s, -s, 0.0, 0.0), 0.0, 0.04]
		Act.CHEER:
			var b := sin(t * 9.0) * 0.25 * small
			return [Vector4(2.8 + b, 0.55 if holding else 2.8 - b, 0.75, 0.2 if holding else 0.75), Vector4(0, 0, 0.25, 0), 0.0, 0.0]
		Act.WAVE:
			return [Vector4(2.8, 0, 0.7 + sin(t * 8.0) * 0.35 * small, 0), Vector4(0, 0, 0.1, 0), 0.0, 0.0]
		Act.POINT:
			return [Vector4(1.6, 0, -0.15, 0), Vector4(0, 0, 0.08, 0), 0.0, 0.05]
		Act.DANCE:
			var d := sin(t * 5.5) * small
			return [Vector4(1.5 + d * 0.9, 0.4 if holding else 1.5 - d * 0.9, 0.6, 0.2 if holding else 0.6), Vector4(d * 0.35, -d * 0.35, 0.1, d * 0.3), 0.0, 0.0]
		Act.SIT:
			return [Vector4(0.45, 0.35, 0, 0), Vector4(1.42, 1.42, 0.08, sin(t * 0.6) * 0.4), SEAT, 0.0]
		Act.NAP:
			return [Vector4(0.3, 0.3, 0, 0), Vector4(1.42, 1.42, -0.42 + sin(t * 1.3) * 0.04, 0.2), SEAT, 0.1]
		Act.WORK:
			var w := sin(t * 4.2) * small
			return [Vector4(0.75, 0.7 + w * 0.45, -0.2, -0.1), Vector4(0.12, -0.12, -0.22, 0), 0.0, 0.1]
		Act.SULK:
			return [Vector4(0.7, 0.55, -0.55, -0.4), Vector4(0, 0, -0.35, 0), 0.0, 0.06]
		Act.CLAP:
			var c := absf(sin(t * 6.0)) * 0.3
			return [Vector4(1.25, 0.3 if holding else 1.1, -0.35 - c, 0.0 if holding else -0.35 - c), Vector4(0, 0, 0.12, 0), 0.0, 0.0]
		Act.WORRY:
			var h := sin(t * 5.0) * 0.12 * small
			return [Vector4(2.2, 0.55 if holding else 2.2, -0.3, 0.0 if holding else -0.3), Vector4(0, 0, -0.12, h), 0.0, 0.06]
		Act.PAT:
			# Bends down and strokes whoever is in front of them.
			var p := sin(t * 5.0) * 0.16 * small
			return [Vector4(0.85 + p, 0.1, -0.1, 0.0), Vector4(0.1, -0.1, -0.2, 0), 0.03, 0.3]
		Act.LEAP:
			# Arms thrown up, one leg ahead of the other.
			return [Vector4(2.3, 0.55 if holding else 2.1, 0.45, 0.2 if holding else 0.45), Vector4(0.75, -0.6, 0.12, 0), 0.0, 0.12]
		Act.CLIMB:
			# Hand over hand, the legs following.
			var u := sin(distance * STRIDES_PER_METRE * TAU * 1.5)
			return [Vector4(2.3 + u * 0.55, 2.3 - u * 0.55, -0.1, -0.1), Vector4(0.55 - u * 0.45, 0.55 + u * 0.45, 0.2, 0), 0.0, 0.0]
		Act.RUN:
			# Longer strides than a walk, elbows pumping, leaning into it.
			var r := sin(distance * STRIDES_PER_METRE * 0.62 * TAU) * STRIDE * 1.45
			var pump := 0.0 if holding else 1.0
			return [Vector4(0.35 - r * 0.9, 0.35 + r * 0.9 * pump, 0.12, 0.12), Vector4(r, -r, 0.05, 0.0), 0.0, 0.17]
		Act.FALL:
			# Arms out for balance, legs a little apart.
			var f := sin(t * 12.0) * 0.12 * small
			return [Vector4(1.5 + f, 1.5 - f, 1.0, 1.0), Vector4(0.35, -0.3, -0.08, 0), 0.0, 0.03]
		Act.SWIM:
			# Lying forward in the water: arm over arm, legs kicking, head up.
			var a := distance * 1.15 * TAU
			var k := sin(distance * 3.4 * TAU) * 0.32
			return [Vector4(1.55 + sin(a) * 1.35, 1.55 - sin(a) * 1.35, 0.25 + 0.2 * cos(a), 0.25 - 0.2 * cos(a)),
				Vector4(k - 0.1, -k - 0.1, 0.95, 0), 0.0, 1.22]
		Act.TREAD:
			# Upright in the water: arms sculling, legs cycling.
			var q := sin(t * 3.2) * small
			return [Vector4(0.7 + q * 0.2, 0.7 - q * 0.2, 0.9 + q * 0.3, 0.9 + q * 0.3), Vector4(q * 0.5, -q * 0.5, 0.12, 0), 0.0, 0.12]
	return [Vector4(sin(t * 1.4) * 0.05, 0, 0, 0), Vector4(0, 0, 0, sin(t * 0.5) * 0.35), 0.0, 0.0]


## Stands them at a point on the ground, facing a heading.
func stand(at: Vector3, heading: float) -> void:
	var turn := Basis(Vector3.UP, heading)
	if absf(lean) > 0.001:
		turn = turn * Basis(Vector3.RIGHT, -lean)
	transform = Transform3D(turn.scaled_local(Vector3.ONE * tall), at + Vector3.DOWN * sunk * tall)
