class_name XoriaUnderWater
extends Node3D
## What it is like under the pirate cove's water, on the flights that dip under
## it (XoriaFlightDive): blue-green water that swallows the distance, the sky in
## a bright window overhead, shafts of light, the light net on the sea floor,
## bubbles that rush past, a splash on the way in and out, and the sound muffled.
##
## None of it is laid over the whole screen: the distance is the engine's own
## haze, and the rest stands in the bay. It is all hidden but for the dip, so the
## play view pays nothing.

const SPLASH_IN := "res://assets/audio/ui/splash_in.ogg"
const SPLASH_OUT := "res://assets/audio/ui/splash_out.ogg"
## The colour of the water far off, by day and by night.
const DAY := Color(0.05, 0.4, 0.46)
const NIGHT := Color(0.012, 0.075, 0.13)
const DAY_SKY := Color(0.74, 0.93, 0.95)
const NIGHT_SKY := Color(0.16, 0.29, 0.42)
## How far one can see: the haze starts and ends here (metres), and is this thick.
const HAZE_FROM := 0.3
const HAZE_TO := 8.5
const HAZE := 0.97
## The water's height half way through the tide, and how much it rides the swell
## in the bay (sea_water.gdshader).
const LEVEL := XoriaSeaRoom.SURFACE + 0.025
const SWELL := 0.08
## The tide may stand this much higher, so it counts as under that much early.
const EARLY := 0.03
## Past this the water's own colour closes it all off (metres).
const CLOSED := 11.0
## The shafts: how many, and how far down they reach (metres).
const SHAFTS := 90
const SHAFTS_PHONE := 45
const SHAFT_DOWN := 0.95
## Sea grass: how many tufts, and blades in each.
const TUFTS := 420
const TUFTS_PHONE := 200
const BLADES := 9
## The sound under water: nothing higher than this (Hz), and it changes this fast.
const MUFFLED := 620.0
const OPEN := 20000.0
const MUFFLES_IN := 0.12
## Everything is got ready when the drone is this low over the water (metres).
const READY := 2.5

var world: XoriaWorld
var rig: XoriaCameraRig

## Whether the camera is under the water now.
var under := false
var _ceiling: MeshInstance3D
var _far: MeshInstance3D
var _shafts: MeshInstance3D
var _grass: MeshInstance3D
var _bubbles: CPUParticles3D
var _rush: CPUParticles3D
var _drops: CPUParticles3D
var _sound: AudioStreamPlayer
var _muffle: AudioEffectLowPassFilter
var _was_haze := Color.BLACK
var _was_glare := 0.0
var _clock := 0.0
var _last := Vector3.INF


func _init() -> void:
	name = "UnderWater"
	# After the atmosphere has set the haze for the camera's height.
	process_priority = 10
	visible = false


func _ready() -> void:
	_ceiling = MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(60, 60)
	_ceiling.mesh = sheet
	_ceiling.material_override = _look(preload("res://game/world/water_ceiling.gdshader"))
	_far = MeshInstance3D.new()
	var wall := CylinderMesh.new()
	wall.top_radius = CLOSED
	wall.bottom_radius = CLOSED
	wall.height = 12.0
	wall.cap_top = false
	wall.radial_segments = 24
	wall.rings = 0
	_far.mesh = wall
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.cull_mode = BaseMaterial3D.CULL_DISABLED
	_far.material_override = plain
	_shafts = MeshInstance3D.new()
	_shafts.mesh = _shaft_mesh(SHAFTS_PHONE if XoriaPhoneTier.is_phone() else SHAFTS)
	_shafts.material_override = _look(preload("res://game/world/water_shafts.gdshader"))
	_grass = MeshInstance3D.new()
	_grass.material_override = _look(preload("res://game/world/sea_grass.gdshader"))
	_bubbles = _rising(110, 2.2, 0.007)
	_bubbles.emission_box_extents = Vector3(1.6, 0.3, 1.6)
	_rush = _rising(150, 1.1, 0.012)
	_rush.one_shot = true
	_rush.explosiveness = 0.75
	_rush.emission_box_extents = Vector3(0.4, 0.15, 0.4)
	_drops = XoriaDroneTouch._flying(90, 0.7, 0.012)
	_drops.one_shot = true
	_drops.explosiveness = 0.9
	_drops.gravity = Vector3.DOWN * 7.0
	_drops.initial_velocity_min = 1.2
	_drops.initial_velocity_max = 2.8
	_drops.color = Color(0.86, 0.95, 0.97)
	for part: GeometryInstance3D in [_ceiling, _far, _shafts, _grass, _bubbles, _rush, _drops]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.layers = XoriaLandShade.KEEP_OUT_LAYER
		add_child(part)
	_sound = AudioStreamPlayer.new()
	_sound.bus = XoriaAudioLevels.SOUND_BUS
	_sound.playback_type = AudioServer.PLAYBACK_TYPE_STREAM  # the web filters nothing else
	add_child(_sound)


static func _look(shader: Shader) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = shader
	return look


## Little round bubbles on their way up.
static func _rising(amount: int, seconds: float, size: float) -> CPUParticles3D:
	var p := XoriaDroneTouch._flying(amount, seconds, size)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3.UP * 0.35
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.35
	p.scale_amount_min = 0.3
	p.scale_amount_max = 1.3
	p.color = Color(0.8, 0.97, 0.98)
	return p


## The shafts' sheets, scattered over the bay the same way every time.
static func _shaft_mesh(count: int) -> ArrayMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = 24
	var corners := PackedVector3Array()
	var uv := PackedVector2Array()
	var feet := PackedVector2Array()
	var numbers := PackedColorArray()
	var order := PackedInt32Array()
	var area := XoriaSeaRoom.AREA.grow_individual(-1.5, 0, 2.0, 0)
	for i in count:
		var foot := Vector2(chance.randf_range(area.position.x, area.end.x), chance.randf_range(area.position.y, area.end.y))
		for k in 4:
			var at := Vector2(k % 2, k / 2)
			corners.append(Vector3(foot.x, -SHAFT_DOWN * at.y, foot.y))
			uv.append(at)
			feet.append(foot)
			numbers.append(Color((i + 0.5) / count, 0, 0))
		for k: int in [0, 1, 2, 2, 1, 3]:
			order.append(i * 4 + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = feet
	arrays[Mesh.ARRAY_COLOR] = numbers
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Tufts of blades on the sea floor, thicker in some places than others. Where
## the drone may pass they stay well under it, and by the banks they grow tall.
static func _grass_mesh(sea: XoriaSeaRoom, count: int) -> ArrayMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = 57
	var corners := PackedVector3Array()
	var uv := PackedVector2Array()
	var numbers := PackedColorArray()
	var order := PackedInt32Array()
	var area := XoriaSeaRoom.AREA
	for i in count * 6:
		if numbers.size() >= count * BLADES * 3:
			break
		var at := Vector2(chance.randf_range(area.position.x, area.end.x), chance.randf_range(area.position.y, area.end.y))
		if sin(at.x * 1.9 + 1.0) * sin(at.y * 1.6) + chance.randf_range(-0.5, 0.5) < 0.1:
			continue
		var ground := sea.at(at.x, at.y).x - XoriaDroneRoom.APART
		if ground > XoriaSeaRoom.DEPTH - 0.15:
			continue  # no floor there, or none the map knows
		var tall := minf(chance.randf_range(0.12, 0.34), XoriaSeaRoom.DEPTH - 0.1 - ground)
		for k in BLADES:
			var foot := Vector3(at.x + chance.randf_range(-0.07, 0.07), ground - 0.03, at.y + chance.randf_range(-0.07, 0.07))
			var flat := Vector2.from_angle(chance.randf() * TAU)
			var wide := Vector3(flat.x, 0, flat.y) * 0.011
			var tip := foot + Vector3(-flat.y, 0, flat.x) * tall * 0.25 + Vector3.UP * tall * chance.randf_range(0.7, 1.0)
			var number := corners.size()
			corners.append_array([foot - wide, foot + wide, tip])
			uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)])
			var shade := Color(chance.randf(), 0, 0)
			numbers.append_array([shade, shade, shade])
			order.append_array([number, number + 1, number + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = numbers
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	if not corners.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _exit_tree() -> void:
	if under:
		_come_up(Vector3.ZERO, false)
	_unmuffle()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if world == null or rig == null:
		return
	_clock += delta
	var at := world.board.global_transform.affine_inverse() * rig.camera.global_position
	var near := rig.is_dipping() and at.y < XoriaSeaRoom.SURFACE + READY
	if near and _grass.mesh == null and world.sea:
		_grass.mesh = _grass_mesh(world.sea, TUFTS_PHONE if XoriaPhoneTier.is_phone() else TUFTS)
	# What was thrown up falls down again after the drone has gone.
	visible = near or _drops.emitting or under
	var top := LEVEL + XoriaSwell.height(Vector2(at.x, at.z), world.fields.swell_time if world.fields else 0.0) * SWELL
	if near and not under and _last != Vector3.INF and _lowest_seen(at) < top + EARLY:
		_go_under(at)
	elif under and not (rig.is_dipping() and at.y < top + EARLY):
		_come_up(at, near)
	_last = at
	if near or under:
		var board := world.board.global_transform
		_ceiling.visible = under
		_far.visible = under
		_far.position = Vector3(at.x, 0, at.z)
		_shafts.position.y = top - 0.02
		_shafts.visible = under
		_grass.visible = under
		_ceiling.position = Vector3(at.x, top - 0.01, at.z)
		RenderingServer.global_shader_parameter_set(&"xoria_under_water",
			Vector4((board * Vector3(0, top - 0.01, 0)).y, 1.0 if under else 0.0, board.basis.get_scale().x, _clock))
	if under:
		_look_round(at)
	_muffled(delta)


## The lowest point of what the camera sees nearest to it. Once that is under
## water the view cuts through the surface, though the drone is still over it.
func _lowest_seen(at: Vector3) -> float:
	var camera := rig.camera
	var view := world.board.global_transform.basis.inverse() * camera.global_basis
	var corner := Vector2(0, camera.get_viewport().get_visible_rect().size.y)
	var low := camera.project_local_ray_normal(corner)
	low *= camera.near / maxf(-low.z, 0.001)
	return at.y + minf((view * low).y, 0.0)


func _go_under(at: Vector3) -> void:
	under = true
	_show_sheets(false)
	var env := _env()
	if env:
		_was_haze = env.fog_light_color
		_was_glare = env.fog_sun_scatter
	var ahead := _ahead()
	_rush.position = at + ahead * 0.5
	_rush.restart()
	_bubbles.emitting = true
	_throw(at + ahead * 0.35)
	_play(SPLASH_IN)


## seen: up through the surface, not cut short by a fade.
func _come_up(at: Vector3, seen: bool) -> void:
	under = false
	_show_sheets(true)
	_bubbles.emitting = false
	var env := _env()
	if env:
		env.fog_light_color = _was_haze
		env.fog_sun_scatter = _was_glare
	RenderingServer.global_shader_parameter_set(&"xoria_under_water", Vector4(0, 0, 1, 0))
	if seen:
		_throw(at + _ahead() * 0.5)
		_play(SPLASH_OUT)


## The hidden sheets that close the joints to the next lands lie just under the
## water, where the drone would see them.
func _show_sheets(on: bool) -> void:
	if world == null or world.lands == null:
		return
	for mi: MeshInstance3D in world.lands.get_node("Land%d" % XoriaSeaRoom.LAND).find_children("seam*", "MeshInstance3D", true, false):
		mi.visible = on


func _throw(at: Vector3) -> void:
	_drops.position = Vector3(at.x, XoriaSeaRoom.SURFACE + 0.04, at.z)
	_drops.restart()


func _ahead() -> Vector3:
	var ahead := -rig.camera.global_basis.z
	ahead.y = 0.0
	return ahead.normalized()


## The water's own colour and haze, every frame: the atmosphere sets its own.
func _look_round(at: Vector3) -> void:
	var colour := NIGHT if world.night else DAY
	var sky := NIGHT_SKY if world.night else DAY_SKY
	var scale_now := world.board.global_basis.get_scale().x
	var env := _env()
	if env:
		env.fog_light_color = colour
		env.fog_sun_scatter = 0.0
		env.fog_depth_begin = HAZE_FROM * scale_now
		env.fog_depth_end = HAZE_TO * scale_now
		env.fog_density = HAZE
	var ceiling := _ceiling.material_override as ShaderMaterial
	ceiling.set_shader_parameter("sky", sky)
	ceiling.set_shader_parameter("deep", colour)
	(_shafts.material_override as ShaderMaterial).set_shader_parameter("colour", sky)
	(_grass.material_override as ShaderMaterial).set_shader_parameter("light_colour", sky)
	(_far.material_override as StandardMaterial3D).albedo_color = colour
	_bubbles.position = at + _ahead() * 1.1 + Vector3.DOWN * 0.15


func _env() -> Environment:
	return world.atmosphere.env if world and world.atmosphere else null


# --- Sound ----------------------------------------------------------------------

func _play(path: String) -> void:
	if ResourceLoader.exists(path):
		_sound.stream = load(path)
		_sound.play()


## Water lets the low sounds through: a filter over everything that is heard,
## there only while the drone is down.
func _muffled(delta: float) -> void:
	if under and _muffle == null:
		_muffle = AudioEffectLowPassFilter.new()
		_muffle.cutoff_hz = OPEN
		_muffle.resonance = 0.4
		AudioServer.add_bus_effect(0, _muffle, 0)
	if _muffle == null:
		return
	var to := log(MUFFLED if under else OPEN)
	_muffle.cutoff_hz = exp(lerpf(log(_muffle.cutoff_hz), to, 1.0 - exp(-delta / MUFFLES_IN)))
	if not under and _muffle.cutoff_hz > OPEN * 0.9:
		_unmuffle()


func _unmuffle() -> void:
	if _muffle == null:
		return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _muffle:
			AudioServer.remove_bus_effect(0, i)
			break
	_muffle = null
