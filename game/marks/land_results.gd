class_name XoriaLandResults
extends Node3D
## Winning or tying a land (issue #18, feature 5).
##
## A win: the winning line lights up, joined by a streak of light; the land
## takes the winner's tint, its small marks sink, and one great mark rises
## across the land in a column of light. About two and a half seconds.
## A tie: the land keeps its marks and fades to grey.
##
## Lives under Board, so positions are board space in metres.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")

const WIN_SECONDS := 2.5
const TIE_SECONDS := 1.0
## The great mark spans most of the 12 m land.
const GREAT_SCALE := 3.2
## How far the great mark reaches from its middle, in metres (a mark is about
## 3 m across).
const GREAT_REACH := 1.5 * GREAT_SCALE
## The open middle of a great ring, and how much of its lift it beds into the
## tallest fields: a ring is a metre thick, while a cross has thin arms and
## lies on the middle field, so it isn't bedded.
const GREAT_RING_HOLE := 0.8 * GREAT_SCALE
const GREAT_RING_BED := 0.4
## How far a streak runs on past its first and last points, in metres.
const STREAK_OVERRUN := 1.5
## How high a streak floats over the points it joins, in metres.
const STREAK_HEIGHT := 0.9

@export var world: XoriaWorld
@export var marks: XoriaMarks

var _great := {}
## Tweens on this node that point at marks; killed when the board resets.
var _tweens: Array[Tween] = []


## Plays a land's win. Returns how long it takes.
func play_win(land: int, owner: int, line: int) -> float:
	world.set_land_owner(land, owner)
	var fields := R.cells_of(line)
	if fields.size() == 3:
		var points := PackedVector3Array()
		for f in fields:
			points.append(world.fields.center(R.move_of(land, f)))
		_streak(points, XoriaMarks.colour_of(owner), 0.0, 1.4)
		for f in fields:
			var m := marks.mark_at(R.move_of(land, f))
			if m:
				_flash(m, XoriaMarks.colour_of(owner))
	# The small marks sink, then the great mark rises.
	var t := _track(create_tween().set_parallel(true))
	for f in 9:
		var m := marks.mark_at(R.move_of(land, f))
		if m:
			var rest := m.position
			m.set_meta("held", true)
			# Down into its own field, along the field's tilt.
			var down := m.transform.basis.y.normalized() * 1.2
			t.tween_property(m, "position", rest - down, 0.6).set_delay(0.7)
			t.tween_callback(func() -> void:
				if is_instance_valid(m):
					m.visible = false
					m.position = rest
					m.set_meta("held", false)).set_delay(1.3)
	var great := _place_great(land, owner)
	great.visible = false
	var rise := _track(create_tween())
	rise.tween_interval(1.1)
	rise.tween_callback(func() -> void:
		if not is_instance_valid(great):
			return
		great.visible = true
		marks.rise(great)
		_column(G.land_center(land), XoriaMarks.colour_of(owner)))
	return WIN_SECONDS


## Plays a land's tie. Returns how long it takes.
func play_tie(land: int) -> float:
	world.set_land_owner(land, R.TIED)
	return TIE_SECONDS


## The winning three lands of the game, joined by light (used by Game over).
## The light passes through the middle of each great mark, however high its
## land stands, and shows over whatever is in the way (cliffs, peaks, trees).
func play_game_line(winning_lands: int, owner: int) -> void:
	var lands := R.cells_of(winning_lands)
	if lands.size() == 3:
		var points := PackedVector3Array()
		for land in lands:
			points.append(great_pose(land, owner).origin)
		_streak(points, XoriaMarks.colour_of(owner), 0.2, 3.0, 1.2, true)


## Makes the land results match a board exactly, with no animation: after
## undo, a load or a new game.
func sync_to(board: XoriaBoard) -> void:
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	_tweens.clear()
	for land in _great.keys():
		_great[land].queue_free()
	_great.clear()
	for c in get_children():
		c.queue_free()
	for land in 9:
		var owner := board.land_owner[land]
		world.set_land_owner(land, owner)
		if owner == R.CROSS or owner == R.RING:
			for f in 9:
				var m := marks.mark_at(R.move_of(land, f))
				if m:
					m.visible = false
			_place_great(land, owner)


func _track(t: Tween) -> Tween:
	_tweens = _tweens.filter(func(x: Tween) -> bool: return x.is_valid())
	_tweens.append(t)
	return t


func great_mark(land: int) -> Node3D:
	return _great.get(land)


## Where a land's great mark stands, before its scale.
func great_pose(land: int, owner: int) -> Transform3D:
	if owner == R.RING:
		return world.fields.great_pose(land, GREAT_REACH, GREAT_RING_HOLE, GREAT_RING_BED)
	return world.fields.great_pose(land, GREAT_REACH)


func _place_great(land: int, owner: int) -> Node3D:
	var great := XoriaMarks.build(owner, false, land, land)
	great.name = "Great%d" % land
	great.set_meta("player", owner)
	# Resting on the land's field tops and leaning with their slope, so it stays
	# over the middle of the land and raised fields don't swallow it.
	great.transform = great_pose(land, owner).scaled_local(Vector3.ONE * GREAT_SCALE)
	var glow := great.get_node_or_null("glow") as MeshInstance3D
	if glow:
		glow.material_override = XoriaMarks.glow_material(owner, land, true)
	add_child(great)
	_great[land] = great
	return great


static func _unshaded(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = colour
	return m


static func _ribbon_light(colour: Color, on_top: bool) -> StandardMaterial3D:
	var mat := _unshaded(Color(colour.r, colour.g, colour.b, 0.0))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # a flat ribbon, seen from either side
	if on_top:
		mat.no_depth_test = true
		mat.render_priority = 10
	return mat


## The lights of a won land and a won game, standing still and small, to be
## drawn once ahead of time (XoriaMarkRehearsal).
static func rehearse_lights() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var line := PackedVector3Array([Vector3.LEFT, Vector3.ZERO, Vector3.RIGHT])
	for on_top: bool in [false, true]:
		var bar := MeshInstance3D.new()
		bar.mesh = streak_mesh(line, 0.5, Transform3D())
		bar.material_override = _ribbon_light(Color.WHITE, on_top)
		out.append(bar)
	var column := MeshInstance3D.new()
	column.mesh = CylinderMesh.new()
	column.material_override = _ribbon_light(Color.WHITE, false)
	out.append(column)
	return out


## A streak of light through the points, bending at each to follow their
## heights, that grows, holds and fades. On top, it shows over everything.
func _streak(points: PackedVector3Array, colour: Color, delay: float, hold: float,
		width: float = 0.5, on_top: bool = false) -> void:
	var first := points[0]
	var last := points[points.size() - 1]
	var bar := MeshInstance3D.new()
	bar.name = "Streak"
	var mat := _ribbon_light(colour, on_top)
	bar.material_override = mat
	# The bar's own z runs along the line, so growing it is one scale.
	var frame := Transform3D(Basis.looking_at((last - first).normalized(), Vector3.UP),
		(first + last) * 0.5 + Vector3(0, STREAK_HEIGHT, 0))
	bar.mesh = streak_mesh(points, width, frame)
	bar.transform = frame.scaled_local(Vector3(1, 1, 0.01))
	add_child(bar)
	var t := bar.create_tween()
	t.tween_interval(delay)
	t.set_parallel(true)
	t.tween_property(bar, "scale", Vector3.ONE, 0.35)
	t.tween_property(mat, "albedo_color:a", 0.9, 0.35)
	t.chain().tween_interval(hold)
	t.chain().tween_property(mat, "albedo_color:a", 0.0, 0.4)
	t.chain().tween_callback(bar.queue_free)


## A flat ribbon through the points, running on a little past both ends, with
## its points in the frame's own space.
static func streak_mesh(points: PackedVector3Array, width: float, frame: Transform3D) -> ArrayMesh:
	var path := points.duplicate()
	var n := path.size()
	path[0] += (points[0] - points[1]).normalized() * STREAK_OVERRUN
	path[n - 1] += (points[n - 1] - points[n - 2]).normalized() * STREAK_OVERRUN
	var into := frame.affine_inverse()
	var verts := PackedVector3Array()
	for i in n:
		var along := path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]
		var side := along.cross(Vector3.UP).normalized() * width * 0.5
		var at := path[i] + Vector3(0, STREAK_HEIGHT, 0)
		verts.append(into * (at - side))
		verts.append(into * (at + side))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func _flash(mark: Node3D, colour: Color) -> void:
	var halo := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.9
	disc.bottom_radius = 1.9
	disc.height = 0.05
	halo.mesh = disc
	var mat := _unshaded(Color(colour.r, colour.g, colour.b, 0.0))
	halo.material_override = mat
	halo.position = mark.position + Vector3(0, 0.04, 0)
	add_child(halo)
	var t := halo.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.55, 0.2)
	t.tween_interval(0.5)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	t.tween_callback(halo.queue_free)


## A column of light over the land while the great mark rises.
func _column(centre: Vector3, colour: Color) -> void:
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.0
	cyl.bottom_radius = 5.5
	cyl.height = 30.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	col.mesh = cyl
	var mat := _unshaded(Color(colour.r, colour.g, colour.b, 0.0))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	col.material_override = mat
	col.position = centre + Vector3(0, 15, 0)
	add_child(col)
	var t := col.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.18, 0.3)
	t.tween_interval(0.6)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.6)
	t.tween_callback(col.queue_free)
