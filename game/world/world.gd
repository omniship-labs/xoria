class_name XoriaWorld
extends Node3D
## The world at real scale (issue #12). One root node; the board is built in
## metres under Board, and nothing in it depends on where the camera is, so a
## headset build only scales Board and puts it on a table.
##
## A land with art (XoriaLandArt) is its scene from the Graphics track, with its
## field_0 to field_8 markers (see docs/import-format.md); the others are grey
## placeholders.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const GROUND_SHADER := preload("res://game/world/ground.gdshader")
const SIGNALS_SHADER := preload("res://game/world/land_signals.gdshader")
const CURTAIN_SHADER := preload("res://game/world/land_curtain.gdshader")
## How tall the wall of light round the land to play in stands, in metres.
const CURTAIN_HEIGHT := 2.0
## How far the rock island under the board reaches down, in metres.
const ISLAND_DEPTH := 14.0
## The island under the board, made in Blender (art/island/scripts/island_edges.py).
const ISLAND_ART := "res://assets/art/island/island.glb"
## The terrain heights worked out ahead of time (tools/world/bake_terrain.gd).
const BAKED_TERRAIN := "res://assets/art/terrain_heights.res"

## Cross a bright sky blue, ring an amber-orange (mockups on MJ's canvas).
const CROSS_COLOUR := Color("55c8ff")
const RING_COLOUR := Color("ffa04d")

## A mark has just landed on a field (issue #203). Anything that wants to
## react (sound, villagers, a land's own script) can listen here.
signal mark_landed(land: int, field: int, mark: Node3D)

## The group a node inside a land joins to be told when a mark lands on that
## land: it gets mark_landed(field, mark, pose) with the field's pose in the
## land's own space. A land's root may have the same method.
const MARK_REACTOR_GROUP := &"xoria_mark_reactor"
## How long plants and the like are pushed aside by a landing mark, in seconds.
const MARK_PUSH_SECONDS := 1.6
## How hard, in metres at the mark's edge: the global shader uniform
## xoria_mark_push carries (world position, strength now) for land shaders.
const MARK_PUSH_STRENGTH := 0.35

@onready var board: Node3D = $Board
@onready var lands: Node3D = $Board/Lands
@onready var marks: Node3D = $Board/Marks
@onready var effects: Node3D = $Board/Effects

var _ground_material: ShaderMaterial
## The play signals over each painted land.
var _overlays: Array[ShaderMaterial] = []
## Fades props that stand in front of the fields of the land in play.
var prop_fade := XoriaPropFade.new()
## How tall the painted lands stand at each point, so the drone flies over them.
var terrain := XoriaTerrainHeights.new()
## The gaps between the lands' things the drone fits through.
var room: XoriaDroneRoom
## And under the pirate cove's water.
var sea: XoriaSeaRoom
## The island's outer ring and cliffs, for Explore's drone.
var rim: XoriaRimShape
## Off to work the heights out from the lands at launch, as the bake tool does.
var use_baked_terrain := true
## Draw the many copies of a small prop in one call (XoriaPropBatch). Off to
## compare with the unbatched lands.
var batch_props := true
## Off to draw every prop of a land at any distance (see XoriaDetailRange).
var detail_range := true
## The sun's shadows. Off in a phone's browser: there every material needs a
## second shadow version that the browser builds before the first frame, which
## held an iPhone on the boot screen about 20 s longer.
var sun_shadows := not XoriaPhoneTier.is_phone_browser()
## Off on a device that can't keep up (ease).
var _shadows_eased := false
## Cheaper sun shadows, for phones (XoriaPhoneTier).
var light_shadows := XoriaPhoneTier.is_phone()
## How dark they are now, from this height (fade_shadows).
var _shadow_strength := 1.0
## With light shadows, one simple shape casts for each land's still props
## (XoriaShadowShapes). Off only while the shapes are baked.
var use_shadow_shapes := true
var _terrain_baked := false
## The soft shade baked into the painted lands (XoriaLandShade). Off for the
## bake tool itself and for before-and-after pictures.
var use_baked_shade := true
var _shade: XoriaBakedShade
var _shadow_shapes: XoriaShadowShapes
## Each land's weather, which runs only while the camera is down at that land.
var weather := XoriaLandWeather.new()
## Which lands draw their small props (XoriaLandDetail): phones only.
var detail := XoriaLandDetail.new()
## How much of each prop is faded now (0 solid, 1 gone), by node.
var _faded := {}
var _fade_tween: Tween
## How long a prop takes to fade out of the way or back.
@export var prop_fade_seconds := 0.35
## The wall of light round each land (shown on the land to play in).
var _curtains: Array[ShaderMaterial] = []
var _land_state: PackedVector4Array
## Where each field really is: read from each painted land's field empties,
## the grid for grey lands (issue #185).
var fields := XoriaFieldLayout.new()
var _reduced_motion := false
## The pirate cove's rafts: each raft_N node with its land, field and rest.
var _rafts: Array[Dictionary] = []
var _push_tween: Tween
var _land_map: ImageTexture


## The light of the Light theme (morning) and the Dark theme (night), issue
## #21. Both keep the sun low so its light rakes across the board and the
## shadows are long and soft: a fresh early sun from the east, or a cool moon
## from the south-west under a deep blue sky.
const MORNING := {
	"light_rotation": Vector3(-26.0, 62.0, 0.0),
	"light_colour": Color(1.0, 0.91, 0.78),
	"light_energy": 1.0,
	"sky_top": Color(0.42, 0.63, 0.9),
	"sky_horizon": Color(1.0, 0.87, 0.74),
	"ground_horizon": Color(0.8, 0.87, 0.96),
	"ground_bottom": Color(0.55, 0.7, 0.9),
	"ambient": Color(0.8, 0.85, 0.96),
	"ambient_energy": 0.32,
	"fog": Color(0.86, 0.86, 0.88),
	"cloud": Color(0.98, 0.97, 0.95),
	"cloud_shade": Color(0.5, 0.55, 0.68),
	"shade": Color(0.42, 0.56, 0.95, 0.55),
}
const NIGHT := {
	"light_rotation": Vector3(-40.0, -140.0, 0.0),
	"light_colour": Color(0.7, 0.79, 1.0),
	"light_energy": 1.0,
	"sky_top": Color(0.06, 0.09, 0.2),
	"sky_horizon": Color(0.24, 0.29, 0.46),
	"ground_horizon": Color(0.22, 0.27, 0.44),
	"ground_bottom": Color(0.1, 0.13, 0.24),
	"ambient": Color(0.58, 0.66, 0.9),
	"ambient_energy": 0.75,
	"fog": Color(0.17, 0.21, 0.35),
	"cloud": Color(0.5, 0.56, 0.74),
	"cloud_shade": Color(0.14, 0.17, 0.28),
	"shade": Color(0.3, 0.4, 0.85, 0.3),
}

## A low golden sun, for the hour after sunrise and before sunset in the Sky
## theme (the look the world had before themes).
const GOLDEN := {
	"light_colour": Color(1.0, 0.82, 0.6),
	"light_energy": 0.95,
	"sky_top": Color(0.44, 0.6, 0.8),
	"sky_horizon": Color(0.98, 0.82, 0.66),
	"ground_horizon": Color(0.92, 0.84, 0.8),
	"ground_bottom": Color(0.6, 0.68, 0.84),
	"ambient": Color(0.86, 0.8, 0.76),
	"ambient_energy": 0.3,
	"fog": Color(0.8, 0.74, 0.7),
	"cloud": Color(1.0, 0.92, 0.84),
	"cloud_shade": Color(0.55, 0.52, 0.62),
	"shade": Color(0.52, 0.48, 0.92, 0.6),
}
## In each look, "shade" is the colour the shadows lean to, the sky's cool
## light (painted_light.gdshaderinc), with its alpha saying how strongly: a
## blue fill by morning, a violet one in the golden hour, a faint one at night
## when the moon's own light is already blue.

## The web build draws with Godot's Compatibility renderer, which has no
## soft fill from the sky and clips bright light hard: the morning came out
## blown out there, with snow, stone and sand burnt to white. There the sun
## is a little weaker by day and the tone curve keeps more of the highlights,
## so it looks like the desktop and phone builds.
const COMPAT_DAY_SUN := 0.85
const COMPAT_TONEMAP_WHITE := 3.0
## A sun or moon lower than this still lights the board from this height, so
## its shadows stay on the board instead of stretching away for ever.
const MIN_SHADOW_ELEVATION := 12.0

## Night (Dark) or morning (Light). In the Sky theme, whether the sun is down.
var night := true
## Each land's own night lights (XoriaLandNight), or null where it has none.
var _night_lights: Array = [null, null, null, null, null, null, null, null, null]


## A land's own night lights, its lamps among them, or null.
func night_lights(land: int) -> XoriaLandNight:
	return _night_lights[land] if land >= 0 and land < 9 else null
## The haze, the low mist and the shafts of light (atmosphere.gd).
var atmosphere: XoriaAtmosphere


## The villagers' navigation map, this world's own (see _keep_own_nav_map).
var nav_map := RID()


## The lands' lane meshes (named -navmesh in their art, docs/import-format.md)
## join this world's own navigation map rather than the shared default one.
## Two worlds alive at once, as when one test's world is still being freed as
## the next one loads, would otherwise lay the same lanes over each other in
## one map, which the engine reports as overlapping edges.
func _enter_tree() -> void:
	if not nav_map.is_valid():
		nav_map = NavigationServer3D.map_create()
		var shared := get_world_3d().navigation_map
		NavigationServer3D.map_set_cell_size(nav_map, NavigationServer3D.map_get_cell_size(shared))
		NavigationServer3D.map_set_cell_height(nav_map, NavigationServer3D.map_get_cell_height(shared))
		NavigationServer3D.map_set_up(nav_map, NavigationServer3D.map_get_up(shared))
		NavigationServer3D.map_set_edge_connection_margin(nav_map,
			NavigationServer3D.map_get_edge_connection_margin(shared))
		NavigationServer3D.map_set_link_connection_radius(nav_map,
			NavigationServer3D.map_get_link_connection_radius(shared))
		# Left off (a new map starts off) until something walks it: nothing
		# navigates the lanes yet, and an active map would rebuild their edges
		# every frame.
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	_keep_own_nav_map(self)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and nav_map.is_valid():
		NavigationServer3D.free_rid(nav_map)
		nav_map = RID()


## Puts every navigation region at or under node on this world's own map.
func _keep_own_nav_map(node: Node) -> void:
	if node is NavigationRegion3D:
		(node as NavigationRegion3D).set_navigation_map(nav_map)
	for child in node.get_children():
		_keep_own_nav_map(child)


## A node joined the tree: a navigation region of this world's goes on its map.
func _on_node_added(node: Node) -> void:
	if node is NavigationRegion3D and is_ancestor_of(node):
		(node as NavigationRegion3D).set_navigation_map(nav_map)


func _ready() -> void:
	detail.enabled = XoriaPhoneTier.is_phone()
	XoriaBootLog.mark("world")
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = sun_shadows
		if light_shadows:
			XoriaPhoneTier.lighten_sun(sun)
	set_night(night)
	_land_state.resize(9)
	_land_map = make_land_map()
	_build_ground()
	_terrain_baked = use_baked_terrain and terrain.load_baked(BAKED_TERRAIN)
	if use_baked_shade and ResourceLoader.exists(XoriaLandShade.BAKED):
		_shade = load(XoriaLandShade.BAKED) as XoriaBakedShade
	if light_shadows and use_shadow_shapes and ResourceLoader.exists(XoriaShadowShapes.BAKED):
		_shadow_shapes = load(XoriaShadowShapes.BAKED) as XoriaShadowShapes
	room = XoriaDroneRoom.load_baked()
	sea = XoriaSeaRoom.load_baked()
	terrain.room = room
	_build_placeholder_lands()
	# Now rather than at the first flight, where it would hold up a frame.
	terrain.find_ways()
	if ResourceLoader.exists(XoriaRimShape.BAKED):
		rim = load(XoriaRimShape.BAKED) as XoriaRimShape
	XoriaBootLog.mark("lands built")
	_build_island()
	atmosphere = XoriaAtmosphere.new()
	atmosphere.env = (get_node_or_null("WorldEnvironment") as WorldEnvironment).environment \
		if has_node("WorldEnvironment") else null
	if atmosphere.env and atmosphere.env.sky:
		atmosphere.sky_mat = atmosphere.env.sky.sky_material as ShaderMaterial
	add_child(atmosphere)
	_apply_look(NIGHT if night else MORNING)
	_build_curtains()
	_push_state()
	if not stir_later:
		while stir_next():
			pass


## Whether whoever makes this world calls stir_next() itself, a step a frame
## (the launch does). Set before the world is ready.
var stir_later := false


## Sets the next land's night sparkles moving; false once all of them do.
func stir_next() -> bool:
	for lights: XoriaLandNight in _night_lights:
		if lights and lights.stir_next():
			return true
	return false


## Lights the world for the night (Dark) or the morning (Light).
## The menus ask again whenever any setting changes, a rule switch included,
## so the same light again does nothing (see set_sky()).
func set_night(on: bool) -> void:
	if _lit and night == on and _lit_by.is_empty():
		return
	_lit = true
	night = on
	_lit_by = []
	_apply_look(NIGHT if on else MORNING)


## Lights the world from the real sky (the Sky theme): the sun moves with the
## clock and casts its shadows by day, the moon by night, as bright as its
## phase. Called again as time passes.
## Every change of light makes the engine rebuild the sky's reflections over
## the next several frames, so a sky that has barely moved changes nothing.
func set_sky(sky: XoriaSkyClock) -> void:
	var now := [sky.sun_elevation, sky.sun_azimuth, sky.moon_elevation, sky.moon_azimuth]
	if night == (not sky.is_day()) and _same_sky(now):
		return
	_lit_by = now
	night = not sky.is_day()
	_apply_look(sky_look(sky))


## How far the sun or the moon moves, in degrees, before the light follows:
## about every 24 seconds, a step too small to see.
const SKY_MOVES := 0.1
## Where the sun and moon stood when they last lit the world (empty when the
## light doesn't come from the real sky).
var _lit_by: Array = []
## The light changed.
signal relit
## The world has been lit once.
var _lit := false


func _same_sky(now: Array) -> bool:
	if _lit_by.is_empty():
		return false
	for i in now.size():
		if absf(angle_difference(deg_to_rad(_lit_by[i]), deg_to_rad(now[i]))) >= deg_to_rad(SKY_MOVES):
			return false
	return true


## The light for a moment of the real sky: night blends to the golden hour and
## on to full day as the sun climbs; the light comes from whichever of the sun
## and the moon gives more of it.
static func sky_look(sky: XoriaSkyClock) -> Dictionary:
	var day := blend(GOLDEN, MORNING, smoothstep(4.0, 25.0, sky.sun_elevation))
	var moonlit := NIGHT.duplicate()
	var moon_up := smoothstep(-4.0, 6.0, sky.moon_elevation)
	var glow := sky.moon_light * moon_up
	# Starlight keeps a moonless night playable: the board still reads.
	moonlit.light_energy = 0.35 + 0.65 * glow
	moonlit.ambient_energy = 0.65 + 0.1 * glow
	moonlit.sky_horizon = (NIGHT.sky_horizon as Color).darkened(0.3 * (1.0 - glow))
	var look := blend(moonlit, day, sky.daylight())
	var sun_strength: float = day.light_energy * smoothstep(-4.0, 6.0, sky.sun_elevation)
	if sun_strength >= moonlit.light_energy:
		look.light_energy = sun_strength
		look.light_colour = day.light_colour
		look.light_rotation = light_rotation(sky.sun_elevation, sky.sun_azimuth)
	else:
		look.light_energy = moonlit.light_energy
		look.light_colour = NIGHT.light_colour
		# With the moon down, faint starlight falls from high overhead.
		var el := lerpf(70.0, maxf(sky.moon_elevation, MIN_SHADOW_ELEVATION), moon_up)
		look.light_rotation = light_rotation(el, sky.moon_azimuth)
	return look


## A DirectionalLight3D's rotation (degrees) for light from a body at an
## elevation and an azimuth (from north towards east), with north along -Z
## and east along +X.
static func light_rotation(elevation: float, azimuth: float) -> Vector3:
	return Vector3(-maxf(elevation, MIN_SHADOW_ELEVATION), 180.0 - azimuth, 0.0)


## Every colour and number of two looks, mixed: 0 is all `a`, 1 all `b`.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key in a:
		if not b.has(key):
			out[key] = a[key]
		elif a[key] is Color:
			out[key] = (a[key] as Color).lerp(b[key], t)
		elif a[key] is float:
			out[key] = lerpf(a[key], b[key], t)
		else:
			out[key] = b[key] if t >= 0.5 else a[key]
	return out


## Whether the world is drawn by the Compatibility renderer (the web build).
static func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _apply_look(look: Dictionary) -> void:
	relit.emit()
	var compat := is_compatibility()
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.rotation_degrees = look.light_rotation
		sun.light_color = look.light_colour
		sun.light_energy = look.light_energy
		if compat and not night:
			sun.light_energy *= COMPAT_DAY_SUN
	if atmosphere:
		var forward := -sun.basis.z if sun else Vector3(0, -1, 0)
		atmosphere.set_light(look.light_colour, sun.light_energy if sun else 1.0, forward, night)
		atmosphere.set_colours(look.fog, look.cloud, look.cloud_shade)
	var shade: Color = look.get("shade", MORNING.shade)
	RenderingServer.global_shader_parameter_set(&"xoria_shade",
		Vector4(shade.r, shade.g, shade.b, shade.a))
	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null or env_node.environment == null:
		return
	var env := env_node.environment
	if compat:
		env.tonemap_white = COMPAT_TONEMAP_WHITE
	env.ambient_light_color = look.ambient
	env.ambient_light_energy = look.ambient_energy
	env.fog_light_color = look.fog
	var sky := env.sky.sky_material as ShaderMaterial if env.sky else null
	if sky:
		sky.set_shader_parameter("sky_top", look.sky_top)
		sky.set_shader_parameter("sky_horizon", look.sky_horizon)
		sky.set_shader_parameter("ground_horizon", look.ground_horizon)
		sky.set_shader_parameter("ground_bottom", look.ground_bottom)
		sky.set_shader_parameter("cloud_lit", look.cloud)
		sky.set_shader_parameter("cloud_shade", look.cloud_shade)


## The land map: one pixel per metre over the board, red = land / 8. The art
## blend, the sound blend and the villagers' land all read it later.
static func make_land_map() -> ImageTexture:
	var size := int(G.BOARD_SIZE)
	var img := Image.create(size, size, false, Image.FORMAT_R8)
	for z in size:
		for x in size:
			var p := Vector3(x + 0.5 - G.HALF_BOARD, 0.0, z + 0.5 - G.HALF_BOARD)
			var land := G.land_at_point(p)
			img.set_pixel(x, z, Color(land / 8.0, 0, 0))
	return ImageTexture.create_from_image(img)


func _build_ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(G.BOARD_SIZE, G.BOARD_SIZE)
	_ground_material = ShaderMaterial.new()
	_ground_material.shader = GROUND_SHADER
	_ground_material.set_shader_parameter("land_map", _land_map)
	_ground_material.set_shader_parameter("cross_colour", CROSS_COLOUR)
	_ground_material.set_shader_parameter("ring_colour", RING_COLOUR)
	var painted := 0
	for land in XoriaLandArt.LANDS:
		painted |= 1 << int(land)
	_ground_material.set_shader_parameter("painted", painted)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = mesh
	ground.material_override = _ground_material
	# Under every land at once: more decals than a mesh takes, and the
	# lands' own ground covers it where it shows.
	ground.layers = XoriaLandShade.KEEP_OUT_LAYER
	board.add_child(ground)
	board.move_child(ground, 0)


## A grey placeholder per land: a Node3D at the land's centre with field_0 to
## field_8 markers, the same shape a land scene from Blender has.
func _build_placeholder_lands() -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.34, 0.32, 0.3)
	for land in 9:
		if XoriaLandArt.has(land):
			_add_painted_land(land)
			continue
		var node := Node3D.new()
		node.name = "Land%d" % land
		node.position = G.land_center(land)
		lands.add_child(node)
		for field in 9:
			var marker := Marker3D.new()
			marker.name = "field_%d" % field
			marker.position = G.field_center(R.move_of(land, field)) - node.position
			node.add_child(marker)
	# Low walls along the land borders and the board edge, so the 3 by 3 of
	# lands reads from high up. A painted land has none: its own edge shows.
	for i in 4:
		for part in 3:
			for horizontal in [true, false]:
				var beside: Array[int] = []
				for side in [i - 1, i]:
					if side >= 0 and side < 3:
						beside.append(side * 3 + part if horizontal else part * 3 + side)
				if beside.any(XoriaLandArt.has):
					continue
				var wall := MeshInstance3D.new()
				var box := BoxMesh.new()
				var long := G.LAND_SIZE + 0.4
				box.size = Vector3(long, 0.35, 0.4) if horizontal else Vector3(0.4, 0.35, long)
				wall.mesh = box
				wall.material_override = wall_mat
				var across := -G.HALF_BOARD + i * G.LAND_SIZE
				var along := (part - 1) * G.LAND_SIZE
				wall.position = Vector3(along, 0.175, across) if horizontal else Vector3(across, 0.175, along)
				wall.name = "Wall%s%d_%d" % ["H" if horizontal else "V", i, part]
				lands.add_child(wall)


func _add_painted_land(land: int) -> void:
	XoriaBootLog.mark("land " + XoriaLandArt.LANDS[land])
	var node := XoriaLandArt.scene(land).instantiate() as Node3D
	node.name = "Land%d" % land
	node.position = G.land_center(land)
	XoriaPaintedMaterial.apply(node)
	lands.add_child(node)
	XoriaRoundIsland.shape(land, node)
	var lights := XoriaLandNight.make(XoriaLandArt.LANDS[land])
	if lights:
		XoriaPaintedMaterial.apply(lights)
		node.add_child(lights)
		_night_lights[land] = lights
	XoriaLandShade.keep_out(node)
	if _shade:
		XoriaLandShade.add_decals(node, _shade, land)
	fields.read_land(land, node, lands.transform * node.transform)
	_find_rafts(land, node)
	prop_fade.add_land(node, board.global_transform.affine_inverse())
	if not _terrain_baked:
		terrain.add_node(node, board.global_transform.affine_inverse())
	weather.add_land(land, node)
	XoriaPlainParticles.apply(node)
	if batch_props:
		XoriaPropBatch.batch(node)
	if detail_range:
		XoriaDetailRange.apply(node)
	if light_shadows:
		XoriaPhoneTier.trim_shadows(node)
		if _shadow_shapes:
			_shadow_shapes.apply(land, node)
	detail.add_land(land, node)
	var overlay := MeshInstance3D.new()
	overlay.name = "Signals%d" % land
	var plane := PlaneMesh.new()
	plane.size = Vector2(G.LAND_SIZE, G.LAND_SIZE)
	overlay.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = SIGNALS_SHADER
	mat.set_shader_parameter("land", land)
	mat.set_shader_parameter("cross_colour", CROSS_COLOUR)
	mat.set_shader_parameter("ring_colour", RING_COLOUR)
	# Drawn after the land's own see-through parts (snow, needles, mist), so
	# those never cover the signals.
	mat.render_priority = 1
	overlay.material_override = mat
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overlay.layers = XoriaLandShade.KEEP_OUT_LAYER
	overlay.position = G.land_center(land) + Vector3(0, 0.07, 0)  # above its paths
	lands.add_child(overlay)
	_overlays.append(mat)


## Works out where the drone has room from the art as it stands, for
## tools/world/bake_terrain.gd to save. Needs the props unbatched. Slow: never
## in the game.
func work_out_room() -> XoriaDroneRoom:
	var found := XoriaDroneRoom.new()
	found.begin()
	var board_inverse := board.global_transform.affine_inverse()
	for land in lands.get_children():
		if land is Node3D and land.name.begins_with("Land"):
			found.add_node(land, board_inverse)
	found.finish()
	return found


## The board floats in the sky (key art, issue #26): no ground round it, just
## a rock island under the nine lands, its cliffs narrowing as they fall away
## into the open sky.
## Works the outer ring and the cliffs out from the art as it stands, for
## tools/world/bake_terrain.gd to save. Slow: never in the game.
func work_out_rim() -> XoriaRimShape:
	var shape := XoriaRimShape.new()
	var board_inverse := board.global_transform.affine_inverse()
	for land in lands.get_children():
		if land is Node3D and land.name.begins_with("Land"):
			shape.add_node(land, board_inverse)
	shape.add_node(get_node("Island") as Node3D, board_inverse)
	shape.finish()
	return shape


func _build_island() -> void:
	# The painted island (issue #197): each land's own edge down the side over
	# one shared rock. Until it's there, a plain four-sided rock.
	if ResourceLoader.exists(ISLAND_ART):
		var island := (load(ISLAND_ART) as PackedScene).instantiate() as Node3D
		island.name = "Island"
		for m: GeometryInstance3D in island.find_children("*", "GeometryInstance3D", true, false):
			# It only throws shadow down into the clouds, where nothing shows it.
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		XoriaPaintedMaterial.apply(island)
		add_child(island)
		add_child(XoriaIslandSides.on(island))
		if rim:
			add_child(XoriaBehindRim.on(self))
		return
	var rock := MeshInstance3D.new()
	rock.name = "Island"
	var c := CylinderMesh.new()
	# Four sides, turned square to the board: the top is the board's outline.
	c.radial_segments = 4
	c.rings = 1
	c.top_radius = G.HALF_BOARD * sqrt(2.0) + 0.3
	c.bottom_radius = G.HALF_BOARD * 0.7
	c.height = ISLAND_DEPTH
	rock.mesh = c
	rock.rotation.y = PI * 0.25
	rock.position.y = -ISLAND_DEPTH * 0.5 - 0.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.4, 0.3)
	mat.roughness = 1.0
	rock.material_override = mat
	add_child(rock)


# --- Mist placed by hand -------------------------------------------------------

var mist_spots: XoriaMistSpots


## The banks of mist to show (XoriaMistSpots), made when first asked for.
func show_mist(spots: PackedVector4Array, instant: bool = false) -> void:
	if mist_spots == null:
		if spots.is_empty():
			return
		mist_spots = XoriaMistSpots.new()
		mist_spots.world = self
		effects.add_child(mist_spots)
	mist_spots.show_spots(spots, instant)


var mist_around: XoriaMistAround


## Mists everything round a land (XoriaMistAround), made when first asked for.
func show_mist_around(land: int, thickness: float, radius: float,
		instant: bool = false) -> void:
	if mist_around == null:
		if land < 0 or thickness <= 0.0:
			return
		mist_around = XoriaMistAround.new()
		mist_around.world = self
		effects.add_child(mist_around)
	mist_around.show_around(land, thickness, radius, instant)


## The colour of the air in this light.
func haze_colour() -> Color:
	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	return env_node.environment.fog_light_color if env_node else Color(0.86, 0.86, 0.88)


# --- Land signals ------------------------------------------------------------

## A wall of light round every land's edge, one mesh per land, lit only on the
## land to play in. Four open sides, UV.y running from the foot (0) to the top.
func _build_curtains() -> void:
	var half := G.LAND_SIZE * 0.5
	var corners := [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half),
		Vector3(-half, 0, half)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var up := Vector3(0, CURTAIN_HEIGHT, 0)
		var quad := [[a, Vector2(0, 0)], [b, Vector2(1, 0)], [b + up, Vector2(1, 1)],
			[a, Vector2(0, 0)], [b + up, Vector2(1, 1)], [a + up, Vector2(0, 1)]]
		for v in quad:
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var mesh := st.commit()
	for land in 9:
		var mat := ShaderMaterial.new()
		mat.shader = CURTAIN_SHADER
		mat.set_shader_parameter("land", land)
		mat.render_priority = 1
		var curtain := MeshInstance3D.new()
		curtain.name = "Curtain%d" % land
		curtain.mesh = mesh
		curtain.material_override = mat
		curtain.layers = XoriaLandShade.KEEP_OUT_LAYER
		curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		curtain.position = G.land_center(land)
		effects.add_child(curtain)
		_curtains.append(mat)


## Every material that shows the play signals.
func _signal_materials() -> Array[ShaderMaterial]:
	var all: Array[ShaderMaterial] = []
	if _ground_material:
		all.append(_ground_material)
	all.append_array(_overlays)
	all.append_array(_curtains)
	return all


func _push_state() -> void:
	for mat in _signal_materials():
		mat.set_shader_parameter("land_state", _land_state)


## The player whose colour the glow shows.
var _glow_player := R.CROSS


func _push_glow_colour() -> void:
	var colour := CROSS_COLOUR if _glow_player == R.CROSS else RING_COLOUR
	for mat in _signal_materials():
		mat.set_shader_parameter("glow_colour", colour)


## How long the land glow takes to fade from one turn to the next.
@export var glow_fade_seconds := 0.2
var _glow_tween: Tween


## Glow on the lands the player may play in, in that player's colour; the
## others dim. Pass an empty list to clear.
func set_playable(lands_open: Array[int], player: int) -> void:
	_glow_player = player
	_push_glow_colour()
	# The glow and the dimming fade in over glow_fade_seconds, never pop.
	var start: Array[Vector2] = []
	var goal: Array[Vector2] = []
	for land in 9:
		var v := _land_state[land]
		var on := lands_open.has(land)
		start.append(Vector2(v.x, v.w))
		goal.append(Vector2(1.0 if on else 0.0, 0.0 if on or lands_open.is_empty() else 1.0))
	if _glow_tween and _glow_tween.is_valid():
		_glow_tween.kill()
	var blend := func(k: float) -> void:
		for land in 9:
			var g: Vector2 = start[land].lerp(goal[land], k)
			_land_state[land].x = g.x
			_land_state[land].w = g.y
		_push_state()
	if glow_fade_seconds <= 0.0 or not is_inside_tree():
		blend.call(1.0)
		return
	blend.call(0.0)
	_glow_tween = create_tween()
	_glow_tween.tween_method(blend, 0.0, 1.0, glow_fade_seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Lights the land a previewed move would send the other player to, or every
## open land when it would free them (-1 clears, R.ANY_LAND marks all).
func set_send_preview(land: int, open_lands: Array[int] = []) -> void:
	for l in 9:
		var v := _land_state[l]
		if land == R.ANY_LAND:
			v.y = 1.0 if open_lands.has(l) else 0.0
		else:
			v.y = 1.0 if l == land else 0.0
		_land_state[l] = v
	_push_state()


func clear_send_preview() -> void:
	set_send_preview(-2)


## Owner of a land for its tint: R.NONE, R.CROSS, R.RING or R.TIED.
func set_land_owner(land: int, owner: int) -> void:
	var v := _land_state[land]
	v.z = float(owner)
	_land_state[land] = v
	_push_state()


func get_land_state(land: int) -> Vector4:
	return _land_state[land]


func reset_lands() -> void:
	for l in 9:
		_land_state[l] = Vector4.ZERO
	_push_state()
	clear_prop_fade(true)


## True when every land has its painted art, which is what the villagers' walk
## map (XoriaWalkMap) is made from.
func walkable() -> bool:
	for land in 9:
		if not XoriaLandArt.has(land):
			return false
	return true


# --- Props in the way ---------------------------------------------------------

## The centres of a land's fields in board space, as the land places them,
## so a field raised above the ground is tested where it is.
func field_centres(land: int) -> Array[Vector3]:
	return fields.centres(land)


## The height of a land's highest field top, in board space (for framing).
func land_field_top(land: int) -> float:
	return fields.land_top(land)


## Fades whatever hides a field of this land from this camera pose (a rig
## pose: target, distance, pitch), and brings back what no longer does.
func fade_props_for(land: int, pose: Dictionary, instant: bool = false) -> void:
	var goal := {}
	for node in prop_fade.in_the_way(field_centres(land), pose):
		goal[node] = 1.0 - XoriaPropFade.FADED
	_fade_props_to(goal, instant)


## Brings every faded prop back.
func clear_prop_fade(instant: bool = false) -> void:
	_fade_props_to({}, instant)


## The props faded now.
func faded_props() -> Array:
	return _faded.keys().filter(func(n: Node) -> bool: return _faded[n] > 0.0)


func _fade_props_to(goal: Dictionary, instant: bool) -> void:
	var start := _faded.duplicate()
	var nodes := {}
	for n in start:
		nodes[n] = true
	for n in goal:
		nodes[n] = true
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	var blend := func(k: float) -> void:
		for n: GeometryInstance3D in nodes:
			if not is_instance_valid(n):
				continue
			var v: float = lerpf(start.get(n, 0.0), goal.get(n, 0.0), k)
			_set_fade(n, v)
	if instant or prop_fade_seconds <= 0.0 or not is_inside_tree():
		blend.call(1.0)
		return
	_fade_tween = create_tween()
	_fade_tween.tween_method(blend, 0.0, 1.0, prop_fade_seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Fades one prop: swaying plants dither out in their own shader (the fade
## uniform in land_sway.gdshader), plain materials through the engine's own
## transparency. A shader that fades gets a copy of its material for this prop
## while it is faded, and the shared one back once it is solid again.
func _set_fade(n: GeometryInstance3D, v: float) -> void:
	if v <= 0.0:
		_faded.erase(n)
	else:
		_faded[n] = v
	var mi := n as MeshInstance3D
	if mi and mi.mesh:
		for i in mi.mesh.get_surface_count():
			var own := mi.get_surface_override_material(i) as ShaderMaterial
			if own and own.has_meta(&"xoria_fade_copy"):
				if v <= 0.0:
					mi.set_surface_override_material(i, null)
				else:
					own.set_shader_parameter("fade", v)
			elif v > 0.0 and own == null:
				var shared := mi.get_active_material(i) as ShaderMaterial
				if shared and _shader_fades(shared.shader):
					var copy := shared.duplicate() as ShaderMaterial
					copy.set_meta(&"xoria_fade_copy", true)
					copy.set_shader_parameter("fade", v)
					mi.set_surface_override_material(i, copy)
	n.transparency = v


static func _shader_fades(shader: Shader) -> bool:
	if shader == null:
		return false
	for u in shader.get_shader_uniform_list():
		if u["name"] == "fade":
			return true
	return false


func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on
	if atmosphere:
		atmosphere.still = on
	for mat in _signal_materials():
		mat.set_shader_parameter("time_scale", 0.0 if on else 1.0)


## A field's centre in world space (follows Board's scale and placement).
func field_world_position(move: int) -> Vector3:
	return board.global_transform * fields.center(move)


func land_world_position(land: int) -> Vector3:
	return board.global_transform * G.land_center(land)


# --- A mark lands ---------------------------------------------------------------

## Tells the world a mark has just landed (after its rise starts): the signal,
## the land's own reactors, and a push that land shaders can use to part
## plants, ripple water or lift dust round the mark, then let it settle.
func notify_mark_landed(move: int, mark: Node3D) -> void:
	var land := R.land_of(move)
	var field := R.field_of(move)
	mark_landed.emit(land, field, mark)
	var node := lands.get_node_or_null("Land%d" % land) as Node3D
	if node:
		_react(node, field, mark, (lands.transform * node.transform).affine_inverse() * fields.pose(move))
	_push_at(board.global_transform * fields.center(move))


## Hands a landed mark to a land's own reactors. pose is in the land's space.
func _react(node: Node3D, field: int, mark: Node3D, pose: Transform3D) -> void:
	for r in _reactors(node):
		if r.has_method("mark_landed"):
			r.call("mark_landed", field, mark, pose)
			XoriaPlainParticles.apply(r)


static func _reactors(node: Node3D) -> Array[Node]:
	var out: Array[Node] = [node]
	out.append_array(node.find_children("*", "", true, false).filter(
		func(n: Node) -> bool: return n.is_in_group(MARK_REACTOR_GROUP)))
	return out


## Has a land throw up what it does when a mark lands, at a spot in the world,
## and returns what it added (XoriaMarkRehearsal).
func rehearse_reactions(land: int, at: Vector3) -> Array[Node]:
	var out: Array[Node] = []
	var node := lands.get_node_or_null("Land%d" % land) as Node3D
	if node == null:
		return out
	for r in _reactors(node):
		if not r.has_method("mark_landed"):
			continue
		var before := r.get_children()
		r.call("mark_landed", 0, null, Transform3D(Basis(), (r as Node3D).to_local(at)))
		XoriaPlainParticles.apply(r)
		for child in r.get_children():
			if child not in before:
				out.append(child)
	return out


## The landing push as a damped wobble: out, back past rest, and still.
static func push_strength(k: float) -> float:
	if k <= 0.0 or k >= 1.0:
		return 0.0
	return sin(k * PI * 3.0 + PI * 0.5) * exp(-4.0 * k) * smoothstep(0.0, 0.04, k)


## Something landed on the board here, hard enough to shake what is near.
signal pushed(at: Vector3)


func _push_at(at: Vector3) -> void:
	pushed.emit(at)
	if _push_tween and _push_tween.is_valid():
		_push_tween.kill()
	if _reduced_motion or not is_inside_tree():
		return
	_push_tween = create_tween()
	_push_tween.tween_method(func(k: float) -> void:
		RenderingServer.global_shader_parameter_set(&"xoria_mark_push",
			Vector4(at.x, at.y, at.z, push_strength(k) * MARK_PUSH_STRENGTH)),
		0.0, 1.0, MARK_PUSH_SECONDS)


# --- The swell ------------------------------------------------------------------

## The rafts of a land (docs/import-format.md, Pirate cove rafts), to move
## with their fields on the swell.
func _find_rafts(land: int, node: Node3D) -> void:
	for field in 9:
		var raft := node.find_child("raft_%d" % field, true, false) as Node3D
		if raft == null:
			continue
		var parent := raft.get_parent() as Node3D
		var to_board := lands.transform * node.transform * XoriaFieldLayout.relative_transform(parent, node)
		_rafts.append({"node": raft, "move": R.move_of(land, field), "rest": raft.transform,
			"to_board": to_board})


## The haze at the play view starts this far from the camera (world.tscn),
## so the board is clear from every play and world view
## (tests/test_world_haze.gd). Flights, Explore and the title bring it nearer
## (atmosphere.gd).
const HAZE_BEGIN := XoriaAtmosphere.PLAY_HAZE_BEGIN
const HAZE_END := XoriaAtmosphere.PLAY_HAZE_END
## A camera farther than this from the board's centre pushes the play haze
## out by the extra distance.
const HAZE_FREE_DISTANCE := XoriaAtmosphere.HAZE_FREE_DISTANCE


## How far the play haze moves out for a camera this far from the board's centre.
static func haze_push(camera_distance: float) -> float:
	return XoriaAtmosphere.haze_push(camera_distance)


func _process(delta: float) -> void:
	if light_shadows and sun_shadows:
		var camera := get_viewport().get_camera_3d()
		if camera:
			fade_shadows(XoriaPhoneTier.shadow_strength(camera.global_position.y))
	if not fields.has_swell():
		return
	if not _reduced_motion:
		fields.swell_time = fmod(fields.swell_time + delta, 3600.0)
	RenderingServer.global_shader_parameter_set(&"xoria_swell_time", fields.swell_time)
	_move_rafts()


## Makes the sun's shadows this dark, and stops drawing them at 0. Only a
## change touches the sun, so what else switches them off is left alone.
func fade_shadows(strength: float) -> void:
	if is_equal_approx(strength, _shadow_strength):
		return
	_shadow_strength = strength
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.shadow_opacity = strength
		sun.shadow_enabled = strength > 0.0 and not _shadows_eased


## Leaves out what a device that can't keep up does without (XoriaEase.look).
func ease(look: Dictionary) -> void:
	atmosphere.visible = look.mist
	for shade in lands.find_children("*", "Decal", true, false):
		(shade as Decal).visible = look.shade
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun and _shadows_eased == look.shadows:
		_shadows_eased = not look.shadows
		sun.shadow_enabled = sun_shadows and look.shadows and _shadow_strength > 0.0


## Puts each raft where its field is now on the swell.
func _move_rafts() -> void:
	for r in _rafts:
		var raft: Node3D = r["node"]
		if not is_instance_valid(raft):
			continue
		var mv: int = r["move"]
		var to_board: Transform3D = r["to_board"]
		var motion := fields.pose(mv) * fields.rest_pose(mv).affine_inverse()
		raft.transform = to_board.affine_inverse() * motion * to_board * (r["rest"] as Transform3D)
