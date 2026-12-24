class_name XoriaAtmosphere
extends Node3D
## The air round the island (art bible, Look and feel: layered mist, pale
## haze on far land, huge skies, warm light breaking through): the haze, the
## low mist on the island and the shafts of light. The towering clouds are in
## the sky itself (sky_dome.gdshader).
##
## Art bible, Keeping play readable: the full painted haze belongs to the
## flights, the title and the menus; at the play view the fields stay crisp
## and the mist keeps to the land's edges and the distance. So everything
## here follows how steeply the camera looks down: a steep look (the play and
## whole-world views) gets the play look, a shallow one (a drone flight,
## Explore, the title) the scenic one, with a smooth blend between.
##
## All of it is plain geometry and the engine's own depth haze, with no
## full-screen effect, so every renderer draws the same world. The web takes
## fewer steps through the mist, and a phone draws it on a few level sheets
## that never read the picture's depth (ground_mist_sheets.gdshader).

const MIST_SHADER := preload("res://game/world/ground_mist.gdshader")
const SHEETS_SHADER := preload("res://game/world/ground_mist_sheets.gdshader")
const SHAFT_SHADER := preload("res://game/world/light_shafts.gdshader")
const SHAFT_SHADER_PHONE := preload("res://game/world/light_shafts_phone.gdshader")
const G = preload("res://game/world/board_geometry.gd")

## Looking down at least this steeply (degrees below level) is the play look.
## No play view is shallower: the rig's play_pitch is 30 below level (which the
## design docs count as 60 off straight down), and every land and tall screen
## only looks further down from there (XoriaCameraRig.land_pose).
const PLAY_PITCH := 30.0
## Looking down at most this steeply is the full scenic look: a drone flight's
## low stretch and the title's drone shot.
const SCENIC_PITCH := 16.0

## The play look's haze (world.tscn and tests/test_world_haze.gd): it begins
## past the board's far corner from every play view.
const PLAY_HAZE_BEGIN := 115.0
const PLAY_HAZE_END := 300.0
const PLAY_HAZE_DENSITY := 0.7
## The scenic haze: it begins past the lands near the camera and only softens
## the far ones, so the snowy peaks stand back a little and every land keeps
## its own colours (a nearer, thicker haze washed the title out).
const SCENIC_HAZE_BEGIN := 30.0
const SCENIC_HAZE_SPAN := 130.0
const SCENIC_HAZE_DENSITY := 0.5
## How far from the board's centre a camera can stand before the scenic haze
## moves out with it (and stretches by half as much again), so the island
## never goes white from far away.
const SCENIC_HAZE_REACH := 20.0
## How sharply the haze thickens with distance (the Environment's
## fog_depth_curve, as in world.tscn).
const HAZE_CURVE := 1.2
## A camera farther than this from the board's centre pushes the play haze out
## by the extra distance (the old title rule, kept for far play views).
const HAZE_FREE_DISTANCE := 80.0

## The mist's slab over the island, in metres: out to past the rim and from
## below the rim's lip (where it pours over) to above the tallest bank.
const MIST_SIDE := 2.0 * (XoriaRoundIsland.RADIUS + 9.0)
const MIST_BOTTOM := -10.0
const MIST_TOP := 3.5
## How much mist lies at the play view and in the scenic views, before the
## light (night thins it). The scenic views look along the ground, through far
## more of it, so they get less: more greyed the lands.
const MIST_PLAY := 0.35
const MIST_SCENIC := 0.15
## The apps' renderers blend the same mist about twice as thick as the web's,
## so there it is thinned to match.
const MIST_APPS := 0.45
## Steps through the mist.
const MIST_STEPS := 12
const MIST_STEPS_SMALL := 7

## A phone's sheets of mist: how high each lies over the mist's floor (in
## metres), and the top of the layer it stands for. Several faint ones, so no
## single line shows where one meets a slope.
const SHEETS := [[0.45, 0.65], [0.85, 1.05], [1.3, 1.55], [1.85, 2.2], [2.7, INF]]
## How far the board's ground stands over the mist's floor (`floor_at` in
## ground_mist.gdshaderinc): the mist below it is never seen.
const MIST_GROUND := 0.3
## How thick the mist lies (`thickness` in ground_mist.gdshaderinc).
const MIST_THICKNESS := 1.1
## The sheets' squares, in metres: a quarter of a land's half, so their
## corners fall on the seams.
const SHEET_CELL := 1.5

## Where the shafts of light fall, in board space: into the pine wood, the
## cliff falls and the jungle falls, on the village green, and two out by
## the rim. Each with its width at the ground.
const SHAFTS := [
	[Vector3(-13.5, 0.0, -11.0), 1.3],
	[Vector3(11.0, 0.0, -13.0), 1.0],
	[Vector3(2.5, 0.0, 13.5), 1.2],
	[Vector3(-1.5, 0.0, 1.0), 0.9],
	[Vector3(-24.0, 0.0, 9.0), 1.5],
	[Vector3(23.0, 0.0, 10.0), 1.4],
]
## How long a shaft is, from the ground up towards the light.
const SHAFT_LENGTH := 28.0
## A shaft never leans further than this from straight up (degrees): with
## the sun low its light still falls in steep beams, not along the ground.
const SHAFT_MAX_LEAN := 48.0
## The shafts' brightness by day; at night they are moonlight, much fainter.
const SHAFT_DAY := 0.45
const SHAFT_NIGHT := 0.12
## Even at the play view the shafts keep this much (none falls on a field
## brightly enough to change how it reads).
const SHAFT_PLAY := 0.0

## The environment whose haze this sets (the world's).
var env: Environment
## The sky's material (sky_dome.gdshader), whose clouds drift.
var sky_mat: ShaderMaterial
## How fast the towering clouds drift round the horizon, in turns a second
## (one turn in 40 minutes). Kept in a global shader uniform: setting it on
## the sky's material made the engine rebuild the sky's reflections each time,
## which slowed the next seven frames.
const SKY_DRIFT := 1.0 / 2400.0
var _drift := 0.0
## 0 the play look, 1 the scenic look (from the camera, each frame).
var scenic := 0.0
## Hold the mist and the shafts still (reduced motion).
var still := false
## The light now: how bright, its colour, and whether it is night.
var _light_energy := 1.0
var _light_colour := Color(1, 0.9, 0.75)
var _night := false
var _clock := 0.0
## Draw the mist on sheets (set before it enters the tree).
var phone := XoriaPhoneTier.is_phone()
## The mist: the raymarched slab, or on a phone the sheets along the seams and
## round the rim, which show at every view.
var mist: MeshInstance3D
## A phone's sheets over the lands themselves, for the scenic views only.
var land_mist: MeshInstance3D
var mist_mat := ShaderMaterial.new()
var shafts: Array[MeshInstance3D] = []
var _shaft_mats: Array[ShaderMaterial] = []


## How scenic a camera looking down pitch_deg (negative is down) is: 0 for
## the play view, 1 for a level drone flight, smooth between.
static func scenic_for_pitch(pitch_deg: float) -> float:
	return 1.0 - smoothstep(SCENIC_PITCH, PLAY_PITCH, -pitch_deg)


## How far the play haze moves out for a camera this far from the board's
## centre.
static func haze_push(camera_distance: float) -> float:
	return maxf(0.0, camera_distance - HAZE_FREE_DISTANCE)


## The haze for a camera this far from the board's centre, as scenic as
## given: {begin, end, density}, the Environment's depth fog.
static func haze_for(camera_distance: float, how_scenic: float) -> Dictionary:
	var push := haze_push(camera_distance)
	var play := {"begin": PLAY_HAZE_BEGIN + push, "end": PLAY_HAZE_END + push,
		"density": PLAY_HAZE_DENSITY}
	var out := maxf(0.0, camera_distance - SCENIC_HAZE_REACH)
	var near := {"begin": SCENIC_HAZE_BEGIN + out,
		"end": SCENIC_HAZE_BEGIN + out + SCENIC_HAZE_SPAN + out * 0.5, "density": SCENIC_HAZE_DENSITY}
	var t := clampf(how_scenic, 0.0, 1.0)
	return {"begin": lerpf(play.begin, near.begin, t), "end": lerpf(play.end, near.end, t),
		"density": lerpf(play.density, near.density, t)}


## How much haze a point at this distance gets, 0 to 1: the engine's own
## depth fog sum (a smooth step from begin to end, to HAZE_CURVE, times the
## density).
static func haze_at(haze: Dictionary, distance: float) -> float:
	var k := smoothstep(haze.begin, haze.end, distance)
	return pow(k, HAZE_CURVE) * haze.density


## Where mist may lie, 0 to 1, at a point of the board (x, z): the same sum
## as mask() in ground_mist.gdshader. Past the board out to the rim, along
## the seams between lands, and in the scenic views thin over the lands too.
static func mist_mask(xz: Vector2, how_scenic: float) -> float:
	var r := xz.length()
	var outside := maxf(absf(xz.x), absf(xz.y)) - G.HALF_BOARD
	var rim := smoothstep(-1.0, 3.0, outside) \
		* (1.0 - smoothstep(XoriaRoundIsland.RADIUS + 2.0, XoriaRoundIsland.RADIUS + 8.0, r))
	var q := Vector2(absf(fposmod(xz.x + G.HALF_BOARD, G.LAND_SIZE) - G.LAND_SIZE * 0.5),
		absf(fposmod(xz.y + G.HALF_BOARD, G.LAND_SIZE) - G.LAND_SIZE * 0.5))
	var seam_d := G.LAND_SIZE * 0.5 - maxf(q.x, q.y)
	var seam := (1.0 - smoothstep(0.4, 1.6, seam_d)) * 0.7
	var play := maxf(rim, seam)
	return maxf(play, how_scenic * 0.55
		* (1.0 - smoothstep(XoriaRoundIsland.RADIUS, XoriaRoundIsland.RADIUS + 8.0, r)))


## How bright the shafts are for a light and a look.
static func shaft_strength(light_energy: float, night: bool, how_scenic: float) -> float:
	var full := (SHAFT_NIGHT if night else SHAFT_DAY) * clampf(light_energy, 0.0, 1.0)
	return full * lerpf(SHAFT_PLAY, 1.0, clampf(how_scenic, 0.0, 1.0))


## The direction a shaft runs up from the ground towards a light shining
## along light_forward (a DirectionalLight3D's -Z), leaning no more than
## SHAFT_MAX_LEAN from straight up.
static func shaft_axis(light_forward: Vector3) -> Vector3:
	var to_light := -light_forward.normalized()
	if to_light.y <= 0.01:
		to_light.y = 0.01
	var flat := Vector2(to_light.x, to_light.z)
	var lean := minf(atan2(flat.length(), to_light.y), deg_to_rad(SHAFT_MAX_LEAN))
	if flat.length() < 0.0001:
		return Vector3.UP
	flat = flat.normalized() * sin(lean)
	return Vector3(flat.x, cos(lean), flat.y).normalized()


func _init() -> void:
	name = "Atmosphere"


func _ready() -> void:
	_build_mist()
	_build_shafts()
	_push_light()


func _build_mist() -> void:
	mist_mat.set_shader_parameter("half_board", G.HALF_BOARD)
	mist_mat.set_shader_parameter("land_size", G.LAND_SIZE)
	mist_mat.set_shader_parameter("island_radius", XoriaRoundIsland.RADIUS)
	# After everything solid.
	mist_mat.render_priority = 125
	if phone:
		mist_mat.shader = SHEETS_SHADER
		mist = _sheets("GroundMist", sheet_mesh(false))
		land_mist = _sheets("LandMist", sheet_mesh(true))
		return
	mist = MeshInstance3D.new()
	mist.name = "GroundMist"
	mist.mesh = BoxMesh.new()
	mist.scale = Vector3(MIST_SIDE, MIST_TOP - MIST_BOTTOM, MIST_SIDE)
	mist.position = Vector3(0, (MIST_TOP + MIST_BOTTOM) * 0.5, 0)
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.layers = XoriaLandShade.KEEP_OUT_LAYER
	mist_mat.shader = MIST_SHADER
	var small := XoriaPhoneTier.is_phone() or OS.has_feature("web")
	mist_mat.set_shader_parameter("steps", MIST_STEPS_SMALL if small else MIST_STEPS)
	mist.material_override = mist_mat
	add_child(mist)


func _sheets(called: String, mesh: ArrayMesh) -> MeshInstance3D:
	var sheets := MeshInstance3D.new()
	sheets.name = called
	sheets.mesh = mesh
	# The shader pours them over the rim, below where the mesh lies.
	sheets.custom_aabb = AABB(Vector3(-MIST_SIDE * 0.5, MIST_BOTTOM, -MIST_SIDE * 0.5),
		Vector3(MIST_SIDE, MIST_TOP - MIST_BOTTOM, MIST_SIDE))
	sheets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Each layer of mist would work out the shade of every land under it, which
	# cost more than the mist itself.
	sheets.layers = XoriaLandShade.KEEP_OUT_LAYER
	sheets.material_override = mist_mat
	add_child(sheets)
	return sheets


## The mist between two heights over its floor, in metres of full mist: it
## thins upward as exp(-height / MIST_THICKNESS).
static func mist_between(low: float, high: float) -> float:
	return MIST_THICKNESS * (exp(-low / MIST_THICKNESS) - exp(-high / MIST_THICKNESS))


## A phone's sheets, lowest first: the squares where mist can lie at the play
## view, or (over_lands) the rest, which only the scenic views fill.
static func sheet_mesh(over_lands: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := ceili(MIST_SIDE * 0.5 / SHEET_CELL)
	var low := MIST_GROUND
	for sheet: Array in SHEETS:
		var top := clampf((sheet[0] - MIST_GROUND) * 0.6 + 0.6, 0.0, 1.0)
		st.set_color(Color(mist_between(low, sheet[1]), top, 0.0))
		low = sheet[1]
		for i in range(-half, half):
			for j in range(-half, half):
				var a := Vector2(i, j) * SHEET_CELL
				if _has_mist(a, 0.0) == over_lands or (over_lands and not _has_mist(a, 1.0)):
					continue
				var corners: Array[Vector3] = []
				for c: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
					var at := a + c * SHEET_CELL
					corners.append(Vector3(at.x, sheet[0], at.y))
				for k in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(corners[k])
	st.index()
	return st.commit()


## Whether any mist can lie on the sheets' square from this corner.
static func _has_mist(corner: Vector2, how_scenic: float) -> bool:
	for i in 4:
		for j in 4:
			if mist_mask(corner + Vector2(i, j) * SHEET_CELL / 3.0, how_scenic) > 0.01:
				return true
	return false


func _build_shafts() -> void:
	for i in SHAFTS.size():
		var spot: Vector3 = SHAFTS[i][0]
		var width: float = SHAFTS[i][1]
		var cone := CylinderMesh.new()
		cone.bottom_radius = width
		cone.top_radius = width * 1.5
		cone.height = SHAFT_LENGTH
		cone.radial_segments = 16
		cone.rings = 1
		cone.cap_top = false
		cone.cap_bottom = false
		var mat := ShaderMaterial.new()
		mat.shader = SHAFT_SHADER_PHONE if phone else SHAFT_SHADER
		mat.set_shader_parameter("seed", float(i) * 1.37)
		# After the mist, so they light what is in front.
		mat.render_priority = 127
		var shaft := MeshInstance3D.new()
		shaft.name = "LightShaft%d" % i
		shaft.mesh = cone
		shaft.material_override = mat
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.layers = XoriaLandShade.KEEP_OUT_LAYER
		shaft.set_meta(&"spot", spot)
		add_child(shaft)
		shafts.append(shaft)
		_shaft_mats.append(mat)


## The light now (from the world's look): its colour, how bright, which way
## it shines, and whether it is night.
func set_light(colour: Color, energy: float, forward: Vector3, night: bool) -> void:
	_light_colour = colour
	_light_energy = energy
	_night = night
	var axis := shaft_axis(forward)
	for shaft in shafts:
		var spot: Vector3 = shaft.get_meta(&"spot")
		# The cone's own axis is Y; its foot sits on the spot.
		var basis := Basis(Quaternion(Vector3.UP, axis))
		shaft.transform = Transform3D(basis, spot + axis * SHAFT_LENGTH * 0.5)
	_push_light()


## The mist's colours, from the world's look (its haze and its clouds).
func set_colours(haze: Color, cloud: Color, cloud_shade: Color) -> void:
	mist_mat.set_shader_parameter("lit_colour", haze.lerp(cloud, 0.5))
	mist_mat.set_shader_parameter("shade_colour", haze.lerp(cloud_shade, 0.35))


## How much of the mist this renderer draws, so that it looks the same on all.
static func mist_share(compatibility: bool) -> float:
	return 1.0 if compatibility else MIST_APPS


func _push_light() -> void:
	var mist_amount := lerpf(MIST_PLAY, MIST_SCENIC, scenic) * (0.75 if _night else 1.0) \
		* mist_share(XoriaWorld.is_compatibility())
	mist_mat.set_shader_parameter("amount", mist_amount)
	mist_mat.set_shader_parameter("scenic", scenic)
	if land_mist:
		land_mist.visible = scenic > 0.01
	var strength := shaft_strength(_light_energy, _night, scenic)
	for i in shafts.size():
		_shaft_mats[i].set_shader_parameter("colour", _light_colour)
		_shaft_mats[i].set_shader_parameter("strength", strength)
		shafts[i].visible = strength > 0.001


## Follows the camera: how steeply it looks down sets the look, and how far
## it stands from the board sets where the haze begins.
func follow_camera(cam: Camera3D) -> void:
	if cam == null:
		return
	var local := global_transform.affine_inverse() * cam.global_transform
	var forward := -local.basis.z.normalized()
	var pitch := rad_to_deg(asin(clampf(forward.y, -1.0, 1.0)))
	var was := scenic
	scenic = scenic_for_pitch(pitch)
	if env:
		var haze := haze_for(local.origin.length(), scenic)
		env.fog_depth_begin = haze.begin
		env.fog_depth_end = haze.end
		env.fog_density = haze.density
	if absf(was - scenic) > 0.001:
		_push_light()


func _process(delta: float) -> void:
	if not still:
		_clock += delta
		_drift = fmod(_drift + delta * SKY_DRIFT, 1.0)
		RenderingServer.global_shader_parameter_set(&"xoria_sky_drift", _drift)
	mist_mat.set_shader_parameter("clock", _clock)
	for mat in _shaft_mats:
		mat.set_shader_parameter("clock", _clock)
	if is_inside_tree():
		follow_camera(get_viewport().get_camera_3d())
