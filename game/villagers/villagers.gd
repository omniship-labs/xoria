class_name XoriaVillagers
extends Node3D
## The villagers of all nine lands (issue #50, feature 14), on grey stand-in
## figures until the villager models and rig exist (issue #54). Lives under
## the world's board, so everything is in board space.
##
## Rules, checked every frame:
## - Each land has its own villagers, who stay in it.
## - Nobody stands on a field being chosen or on a field with a mark.
## - Nobody stands just south of a marked field, where the play view's slant
##   would put them in front of the mark.
## - Nobody stands inside a prop (tree, house, rock): the height map says
##   where those are.
## - When a mark lands, a few villagers of that land walk to spots round the
##   field (never south of it) and cheer; when a land is won, all of its
##   villagers cheer.
## - They never hold up play: nothing waits for them.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const BRAIN = preload("res://game/villagers/villager_brain.gd")

## Villagers per land: 4 on phones (36 in all, under the cap of 40), 6
## elsewhere (Technical design, World: Default, to confirm).
const PER_LAND_PHONE := 4
const PER_LAND := 6
## How many go to a new mark.
const GATHERERS := 3
## The stand-in figure's height, in metres: villagers are the world's 1 m
## scale (issue #202).
const HEIGHT := 1.0
## How far north of a villager it can hide a mark in the play view: about its
## height over the tangent of the view's 30 degree drop, plus a little.
const SHADOW := 2.0
## Room kept from a field's edge and from the land's edge, in metres.
const MARGIN := 0.35
## Things standing taller than this (metres) on the height map are in the way.
const OBSTACLE := 0.6

var world: XoriaWorld
var brains: Array = []
var figures: Array[Node3D] = []
## Fields with a mark on them, and the one being chosen (-1 for none).
var _marked := PackedByteArray()
var chosen := -1
var reduced_motion := false:
	set(v):
		reduced_motion = v
		for b in brains:
			b.calm = v

var _body_mesh: Mesh
var _head_mesh: Mesh
var _material: StandardMaterial3D


func _init() -> void:
	name = "Villagers"
	_marked.resize(81)
	_marked.fill(0)


## Makes the villagers: a fixed seed per villager, so the same people live in
## each land every time.
func populate(per_land: int = -1) -> void:
	for f in figures:
		f.queue_free()
	figures.clear()
	brains.clear()
	if per_land < 0:
		per_land = PER_LAND_PHONE if OS.has_feature("mobile") else PER_LAND
	_make_meshes()
	for l in 9:
		for i in per_land:
			var b = BRAIN.new(l, 7919 * (l + 1) + 104729 * i)
			b.calm = reduced_motion
			b.position = random_spot(l, b.rng)
			b.timer = b.rng.randf_range(0.0, 3.0)
			brains.append(b)
			var fig := _figure()
			add_child(fig)
			figures.append(fig)
	_place_figures()


func _make_meshes() -> void:
	if _material:
		return
	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(0.62, 0.62, 0.6)
	_material.roughness = 0.9
	var body := CapsuleMesh.new()
	body.radius = HEIGHT * 0.15
	body.height = HEIGHT * 0.72
	body.radial_segments = 10
	body.rings = 3
	_body_mesh = body
	var head := SphereMesh.new()
	head.radius = HEIGHT * 0.12
	head.height = HEIGHT * 0.24
	head.radial_segments = 10
	head.rings = 5
	_head_mesh = head


func _figure() -> Node3D:
	var fig := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh
	body.material_override = _material
	body.position.y = HEIGHT * 0.36
	fig.add_child(body)
	var head := MeshInstance3D.new()
	head.mesh = _head_mesh
	head.material_override = _material
	head.position.y = HEIGHT - HEIGHT * 0.12
	fig.add_child(head)
	return fig


# --- Where villagers may stand ------------------------------------------------

## Keeps the marks in step with a board, e.g. after a move, an undo or a new
## game; anyone now standing somewhere they may not steps off at once.
func sync(board: XoriaBoard) -> void:
	for mv in 81:
		_marked[mv] = 1 if board != null \
			and board.field_owner(R.land_of(mv), R.field_of(mv)) != R.NONE else 0
	_step_off_all()


func clear_marks() -> void:
	_marked.fill(0)


## The field a player is about to choose (-1 for none). Villagers step off it.
func set_chosen(mv: int) -> void:
	chosen = mv
	if mv >= 0:
		_step_off_all(R.land_of(mv))


## True when a ground point in board space may be stood on by a villager of
## land l.
func is_free(l: int, p: Vector2) -> bool:
	var c := G.land_center(l)
	var half := G.LAND_SIZE * 0.5 - MARGIN
	if absf(p.x - c.x) > half or absf(p.y - c.z) > half:
		return false
	# The height map first: one look-up, and it rules out most spots.
	if world and world.terrain.height_at(p.x, p.y) > OBSTACLE:
		return false
	for field in 9:
		var mv := l * 9 + field
		if _marked[mv] == 0 and mv != chosen:
			continue
		var fc := _field_centre(mv)
		var reach := _field_reach(mv) + MARGIN
		var d := p - Vector2(fc.x, fc.z)
		if absf(d.x) <= reach and absf(d.y) <= reach:
			return false
		# Just south of a marked field, a villager would stand in front of
		# its mark in the play view.
		if _marked[mv] != 0 and absf(d.x) <= reach and d.y > 0.0 and d.y <= reach + SHADOW:
			return false
	return true


func _field_centre(mv: int) -> Vector3:
	# Where it rests: the swell lifts and rocks a field but never moves it across.
	return world.fields.rest_pose(mv).origin if world else G.field_center(mv)


func _field_reach(mv: int) -> float:
	return world.fields.reach(mv) if world else G.FIELD_SIZE * 0.5


## A free spot in land l, picked at random (its centre if none is found).
func random_spot(l: int, rng: RandomNumberGenerator) -> Vector2:
	var c := G.land_center(l)
	var half := G.LAND_SIZE * 0.5 - MARGIN
	for i in 40:
		var p := Vector2(c.x + rng.randf_range(-half, half), c.z + rng.randf_range(-half, half))
		if is_free(l, p):
			return p
	return Vector2(c.x, c.z)


## A free spot round a field, never south of it (in front of it on screen).
func spot_round(mv: int, rng: RandomNumberGenerator) -> Vector2:
	var fc := _field_centre(mv)
	var r := _field_reach(mv) + MARGIN + rng.randf_range(0.2, 0.7)
	for i in 24:
		# From west, round the north, to east.
		var a := rng.randf_range(PI, TAU)
		var p := Vector2(fc.x + cos(a) * r, fc.z + sin(a) * r)
		if is_free(R.land_of(mv), p):
			return p
	return random_spot(R.land_of(mv), rng)


## Whoever stands where they may not steps off: in one land, or in all (-1).
func _step_off_all(l: int = -1) -> void:
	for b in brains:
		if l >= 0 and b.land != l:
			continue
		if not is_free(b.land, b.position):
			b.position = _nearest_free(b.land, b.position)
			b.target = b.position
			b.state = BRAIN.State.PAUSE
			b.timer = b.rng.randf_range(0.5, 1.5)


## The nearest free point, looking out in rings.
func _nearest_free(l: int, p: Vector2) -> Vector2:
	for ring in range(1, 40):
		var r := ring * 0.25
		for k in 16:
			var a := TAU * k / 16.0
			var q := p + Vector2(cos(a), sin(a)) * r
			if is_free(l, q):
				return q
	var c := G.land_center(l)
	return Vector2(c.x, c.z)


# --- Game events --------------------------------------------------------------

## A mark has landed: a few of that land's villagers come round and cheer.
func on_mark(mv: int) -> void:
	_marked[mv] = 1
	var l := R.land_of(mv)
	_step_off_all(l)
	var mine := brains.filter(func(b) -> bool: return b.land == l)
	mine.sort_custom(func(a, b) -> bool:
		var c := _field_centre(mv)
		return a.position.distance_squared_to(Vector2(c.x, c.z)) \
			< b.position.distance_squared_to(Vector2(c.x, c.z)))
	for i in mini(GATHERERS, mine.size()):
		mine[i].gather_at(spot_round(mv, mine[i].rng))


## A land was won: all of its villagers cheer where they stand.
func on_land_won(l: int) -> void:
	for b in brains:
		if b.land == l:
			b.cheer()


# --- Every frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	for b in brains:
		var l: int = b.land
		b.step(delta, func(p: Vector2) -> bool: return is_free(l, p),
			func() -> Vector2: return random_spot(l, b.rng))
	_place_figures()


func _place_figures() -> void:
	for i in figures.size():
		var b = brains[i]
		figures[i].transform = Transform3D(Basis(Vector3.UP, b.heading),
			Vector3(b.position.x, b.hop(), b.position.y))
