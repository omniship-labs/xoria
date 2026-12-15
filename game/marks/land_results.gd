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
		var a := world.fields.center(R.move_of(land, fields[0]))
		var b := world.fields.center(R.move_of(land, fields[2]))
		_streak(a, b, XoriaMarks.colour_of(owner), 0.0, 1.4)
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
func play_game_line(winning_lands: int, owner: int) -> void:
	var lands := R.cells_of(winning_lands)
	if lands.size() == 3:
		_streak(G.land_center(lands[0]), G.land_center(lands[2]),
			XoriaMarks.colour_of(owner), 0.2, 3.0, 1.2)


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


func _place_great(land: int, owner: int) -> Node3D:
	var great := XoriaMarks.build(owner, false, land, land)
	great.name = "Great%d" % land
	great.set_meta("player", owner)
	# Over the land's highest field, so raised fields don't swallow it.
	great.position = G.land_center(land) + Vector3(0, maxf(world.fields.land_top(land), 0.0), 0)
	great.scale = Vector3.ONE * GREAT_SCALE
	add_child(great)
	_great[land] = great
	return great


func _unshaded(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = colour
	return m


## A streak of light along the ground from a to b that grows, holds and fades.
func _streak(a: Vector3, b: Vector3, colour: Color, delay: float, hold: float, width: float = 0.5) -> void:
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	var length := a.distance_to(b) + 3.0
	box.size = Vector3(width, 0.25, length)
	bar.mesh = box
	var mat := _unshaded(Color(colour.r, colour.g, colour.b, 0.0))
	bar.material_override = mat
	bar.position = (a + b) * 0.5 + Vector3(0, 0.9, 0)
	var dir := b - a
	# Along the line, sloping with it when the fields stand at different heights.
	if Vector2(dir.x, dir.z).length() > 0.001:
		bar.basis = Basis.looking_at(dir.normalized(), Vector3.UP)
	bar.scale = Vector3(1, 1, 0.01)
	add_child(bar)
	var t := bar.create_tween()
	t.tween_interval(delay)
	t.set_parallel(true)
	t.tween_property(bar, "scale", Vector3.ONE, 0.35)
	t.tween_property(mat, "albedo_color:a", 0.9, 0.35)
	t.chain().tween_interval(hold)
	t.chain().tween_property(mat, "albedo_color:a", 0.0, 0.4)
	t.chain().tween_callback(bar.queue_free)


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
