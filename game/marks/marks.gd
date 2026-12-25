class_name XoriaMarks
extends Node3D
## The marks on the board (issue #17 builds on this). Play mode 1 uses grey
## marks made of pieces, with a thin seam of the player's colour between them.
## Every mark has a soft halo of light round it, so it reads at a glance from
## any height.
## A land's own marks from the Land art epic replace the grey pieces where the
## land has art; they keep their natural colour (see docs/import-format.md).
##
## Lives under Board, so positions are board space in metres. A mark is about
## 3 m wide on a 4 m field (Art bible).

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")

## Cross a bright sky blue, ring an amber-orange (mockups on MJ's canvas).
const CROSS_COLOUR := Color("55c8ff")
const RING_COLOUR := Color("ffa04d")
## The halo round every mark is the light of its land (docs/design/09-land-sheets.md),
## the same for both players, so shape alone still tells cross from ring.
## Index = land.
const GLOW_COLOURS: Array[Color] = [
	Color(1.0, 0.7, 0.22), # pine wood: gold shafts through the trees
	Color(1.0, 0.56, 0.3), # snowy ridge: warm ice lanterns
	Color(1.0, 0.95, 0.72), # cliff falls: clear sun through the spray
	Color(1.0, 0.55, 0.2), # rust wastes: embers and dusty sun
	Color(1.0, 0.76, 0.3), # village green: the warmest gold
	Color(0.4, 1.0, 0.86), # pirate cove: glitter on the lagoon
	Color(1.0, 0.55, 0.75), # blossom hills: light through petals
	Color(0.7, 1.0, 0.42), # jungle falls: green light under the canopy
	Color(1.0, 0.5, 0.82), # standing stones: the runes' pink
]
## Lands whose fields are nearly white: blossom hills and standing stones.
const PALE_LANDS: Array[int] = [6, 8]
## A grey mark that belongs to no land.
const PLAIN_GLOW := Color("ffe6b0")
## How strong the halo is: softer on a great mark, whose halo covers most of
## its land.
const GLOW_STRENGTH := 0.4
const GREAT_GLOW_STRENGTH := 0.22
const GLOW_SHADER := preload("res://game/marks/mark_glow.gdshader")
const PALE_GLOW_SHADER := preload("res://game/marks/mark_glow_pale.gdshader")
## Half the side of the quad the halo is drawn on, in metres.
const GLOW_HALF := 2.0
## How high the halo lies over a field's top, clear of grass and pebbles.
const GLOW_HEIGHT := 0.06
const PIECE_GREY := Color(0.8, 0.78, 0.75)
## Placing a mark takes about a second (Game design, Placing a mark).
const RISE_SECONDS := 1.0

var _marks := {}
## Where each field is (the world's layout). Without one, the 4 m grid.
var layout: XoriaFieldLayout
static var _piece_mat: StandardMaterial3D
static var _seam_mats := {}
static var _ghost_mats := {}
static var _glow_mats := {}
static var _glow_quad: PlaneMesh


static func colour_of(player: int) -> Color:
	return CROSS_COLOUR if player == R.CROSS else RING_COLOUR


static func piece_material() -> StandardMaterial3D:
	if _piece_mat == null:
		_piece_mat = StandardMaterial3D.new()
		_piece_mat.albedo_color = PIECE_GREY
		_piece_mat.roughness = 0.9
	return _piece_mat


static func seam_material(player: int) -> StandardMaterial3D:
	if not _seam_mats.has(player):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = colour_of(player)
		_seam_mats[player] = m
	return _seam_mats[player]


static func ghost_material(player: int) -> StandardMaterial3D:
	if not _ghost_mats.has(player):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := colour_of(player)
		c.a = 0.5
		m.albedo_color = c
		m.no_depth_test = false
		_ghost_mats[player] = m
	return _ghost_mats[player]


static func glow_colour(land: int) -> Color:
	return GLOW_COLOURS[land] if land >= 0 and land < GLOW_COLOURS.size() else PLAIN_GLOW


## The halo's material, shared by every mark of a player and size on a land.
static func glow_material(player: int, land: int, great: bool = false) -> ShaderMaterial:
	var key := [player, land, great]
	if not _glow_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PALE_GLOW_SHADER if land in PALE_LANDS else GLOW_SHADER
		m.set_shader_parameter("glow_colour", glow_colour(land))
		m.set_shader_parameter("is_cross", player == R.CROSS)
		m.set_shader_parameter("half_side", GLOW_HALF)
		m.set_shader_parameter("strength", GREAT_GLOW_STRENGTH if great else GLOW_STRENGTH)
		_glow_mats[key] = m
	return _glow_mats[key]


## The soft halo of light on the ground round a mark, following its shape.
static func build_glow(player: int, land: int) -> MeshInstance3D:
	if _glow_quad == null:
		_glow_quad = PlaneMesh.new()
		_glow_quad.size = Vector2.ONE * GLOW_HALF * 2.0
	var glow := MeshInstance3D.new()
	glow.name = "glow"
	glow.mesh = _glow_quad
	glow.position.y = GLOW_HEIGHT
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.layers = XoriaLandShade.KEEP_OUT_LAYER  # light takes no shade
	glow.material_override = glow_material(player, land)
	return glow


## Builds one mark: pieces named piece_0.. each with its pivot at its base, a
## seam strip named seam, and a glow disc named glow. A ghost is a see-through
## mark in the player's colour, for the preview.
static func build(player: int, ghost: bool = false, land: int = -1, look: int = 0) -> Node3D:
	var art := XoriaLandArt.mark(land, player == R.CROSS, look)
	if art:
		return _dress(art, player, ghost, land)
	var root := Node3D.new()
	root.name = "Cross" if player == R.CROSS else "Ring"
	var mat: Material = ghost_material(player) if ghost else piece_material()
	var pieces: Array[Vector3] = []
	var sizes: Array[Vector3] = []
	var yaw := []
	if player == R.CROSS:
		# A square hub and four long bars along the diagonals, each lined up
		# with its arm, so from above it reads as an X and not as five dots.
		pieces.append(Vector3.ZERO)
		sizes.append(Vector3(0.66, 0.7, 0.66))
		yaw.append(PI / 4)
		for dir in [Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
			var along := (dir as Vector2).normalized() * 0.98
			pieces.append(Vector3(along.x, 0, along.y))
			sizes.append(Vector3(1.04, 0.7, 0.66))
			# A box's x axis turned by yaw points at (cos, -sin) in x, z.
			yaw.append(-atan2(along.y, along.x))
	else:
		for i in 8:
			var a := TAU * i / 8.0
			pieces.append(Vector3(cos(a), 0, sin(a)) * 1.1)
			sizes.append(Vector3(0.62, 0.6, 0.75))
			yaw.append(-a)
	for i in pieces.size():
		var piece := Node3D.new()
		piece.name = "piece_%d" % i
		piece.position = pieces[i]
		piece.rotation.y = yaw[i]
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		var size := sizes[i]
		box.size = size
		mesh.mesh = box
		mesh.position.y = size.y * 0.5
		mesh.material_override = mat
		piece.add_child(mesh)
		root.add_child(piece)
	if not ghost:
		# The seam: a thin strip of the player's colour running between the
		# pieces, a little lower than them so it shows in the gaps.
		if player == R.CROSS:
			var holder := Node3D.new()
			for angle in [PI / 4, -PI / 4]:
				var bar := MeshInstance3D.new()
				var b := BoxMesh.new()
				b.size = Vector3(3.5, 0.5, 0.36)
				bar.mesh = b
				bar.rotation.y = angle
				bar.position.y = 0.25
				bar.material_override = seam_material(player)
				holder.add_child(bar)
			holder.name = "seam"
			root.add_child(holder)
		else:
			var seam := MeshInstance3D.new()
			seam.name = "seam"
			var t := TorusMesh.new()
			t.inner_radius = 1.0
			t.outer_radius = 1.2
			t.rings = 32
			seam.mesh = t
			seam.scale = Vector3(1, 2.2, 1)
			seam.position.y = 0.2
			seam.material_override = seam_material(player)
			root.add_child(seam)
		root.add_child(build_glow(player, land))
	return root


## A land's own mark under the names the rest of the game expects. A ghost is
## the same shape, see-through in the player's colour and without the seam.
static func _dress(art: Node3D, player: int, ghost: bool, land: int) -> Node3D:
	art.name = "Cross" if player == R.CROSS else "Ring"
	if ghost:
		var seam := art.get_node_or_null("seam")
		if seam:
			art.remove_child(seam)
			seam.free()
		for mesh in art.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_override = ghost_material(player)
		if art is MeshInstance3D:
			(art as MeshInstance3D).material_override = ghost_material(player)
	else:
		art.add_child(build_glow(player, land))
	return art


## The middle of a field's top, from the layout or the grid.
func field_center(move: int) -> Vector3:
	return layout.center(move) if layout else G.field_center(move)


## Marks on fields that ride the swell move with them every frame, except
## while something else moves them (a won land's marks sinking: meta "held").
func _process(_delta: float) -> void:
	if layout == null or not layout.has_swell():
		return
	for mv: int in _marks:
		var m: Node3D = _marks[mv]
		if layout.swell(mv) > 0.0 and is_instance_valid(m) and not m.get_meta("held", false):
			m.transform = layout.pose(mv)


## Where a mark on a field stands: on the field's top, tilted with it (a mark
## leans with a sloping field or against a wall, issue #203).
func field_pose(move: int) -> Transform3D:
	return layout.pose(move) if layout else Transform3D(Basis(), G.field_center(move))


## Puts a mark on a field and returns it. Replaces any mark already there.
## With animate, the pieces rise out of the ground one by one, throwing up
## dust, and the mark settles with a soft ring of light (about a second).
func place(move: int, player: int, animate: bool = false) -> Node3D:
	remove(move)
	var mark := build(player, false, R.land_of(move), move)
	mark.transform = field_pose(move)
	mark.set_meta("move", move)
	mark.set_meta("player", player)
	add_child(mark)
	_marks[move] = mark
	if animate:
		rise(mark)
	return mark


## The shared rise animation: every land's marks use it, since their pieces
## are separate objects with the pivot at the base (Art bible, step 7).
func rise(mark: Node3D) -> void:
	var pieces: Array[Node3D] = []
	for c in mark.get_children():
		if c.name.begins_with("piece_"):
			pieces.append(c)
	var seam := mark.get_node_or_null("seam") as Node3D
	var glow := mark.get_node_or_null("glow") as Node3D
	var tween := mark.create_tween()
	tween.set_parallel(true)
	var stagger := 0.35 / maxf(pieces.size() - 1, 1)
	for i in pieces.size():
		var piece := pieces[i]
		var rest := piece.position
		piece.position = rest - Vector3(0, 0.9, 0)
		piece.scale = Vector3(0.6, 0.2, 0.6)
		tween.tween_property(piece, "position", rest, 0.5).set_delay(i * stagger) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(piece, "scale", Vector3.ONE, 0.45).set_delay(i * stagger) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if seam:
		var seam_rest := seam.scale
		seam.scale = Vector3(1, 0.01, 1) * seam_rest
		tween.tween_property(seam, "scale", seam_rest, 0.3).set_delay(0.6)
	if glow:
		glow.scale = Vector3(0.2, 1, 0.2)
		tween.tween_property(glow, "scale", Vector3.ONE, 0.4).set_delay(0.6)
	throw_dust(mark)
	var settle := mark.create_tween()
	settle.tween_interval(RISE_SECONDS * 0.8)
	settle.tween_callback(func() -> void: ring_of_light(mark))


## The dust thrown up round a rising mark.
static func throw_dust(mark: Node3D) -> void:
	var p := CPUParticles3D.new()
	p.name = "dust"
	p.one_shot = true
	p.amount = 40
	p.lifetime = 0.9
	p.explosiveness = 0.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.3
	p.emission_ring_inner_radius = 0.6
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0, -3, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.25)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.75, 0.72, 0.68, 0.6)
	q.material = m
	p.mesh = q
	mark.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## The soft ring of light as a mark settles.
static func ring_of_light(mark: Node3D) -> void:
	if not is_instance_valid(mark):
		return
	var ring := MeshInstance3D.new()
	ring.name = "settle_ring"
	var t := TorusMesh.new()
	t.inner_radius = 1.4
	t.outer_radius = 1.55
	t.rings = 32
	ring.mesh = t
	ring.position.y = 0.05
	ring.scale = Vector3(1, 0.05, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var c := colour_of(mark.get_meta("player", R.CROSS))
	m.albedo_color = c
	ring.material_override = m
	mark.add_child(ring)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(1.5, 0.05, 1.5), 0.6)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.6)
	tw.chain().tween_callback(ring.queue_free)


func mark_at(move: int) -> Node3D:
	return _marks.get(move)


func has_mark(move: int) -> bool:
	return _marks.has(move)


func remove(move: int) -> void:
	if _marks.has(move):
		_marks[move].queue_free()
		_marks.erase(move)


func clear() -> void:
	for mv in _marks.keys():
		remove(mv)


func count() -> int:
	return _marks.size()


## Makes the marks match a board exactly (used after undo and on load).
func sync_to(board: XoriaBoard) -> void:
	clear()
	for mv in board.moves:
		place(mv, board.field_owner(R.land_of(mv), R.field_of(mv)))
