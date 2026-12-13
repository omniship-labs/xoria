class_name XoriaMarks
extends Node3D
## The marks on the board (issue #17 builds on this). Play mode 1 uses grey
## marks made of pieces, with a thin seam of the player's colour between them
## and a faint glow under them, so a mark reads at a glance from any height.
## A land's own marks from the Land art epic replace the grey pieces and keep
## the seam (see docs/import-format.md).
##
## Lives under Board, so positions are board space in metres. A mark is about
## 3 m wide on a 4 m field (Art bible).

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")

const CROSS_COLOUR := Color(0.24, 0.52, 0.95)
const RING_COLOUR := Color(1.0, 0.66, 0.2)
const PIECE_GREY := Color(0.78, 0.78, 0.8)

var _marks := {}
static var _piece_mat: StandardMaterial3D
static var _seam_mats := {}
static var _ghost_mats := {}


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


## Builds one mark: pieces named piece_0.. each with its pivot at its base, a
## seam strip named seam, and a glow disc named glow. A ghost is a see-through
## mark in the player's colour, for the preview.
static func build(player: int, ghost: bool = false) -> Node3D:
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
		var seam := MeshInstance3D.new()
		seam.name = "seam"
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
			var t := TorusMesh.new()
			t.inner_radius = 1.0
			t.outer_radius = 1.2
			t.rings = 32
			seam.mesh = t
			seam.scale = Vector3(1, 2.2, 1)
			seam.position.y = 0.2
			seam.material_override = seam_material(player)
			root.add_child(seam)
		# A faint glow on the ground under the mark.
		var glow := MeshInstance3D.new()
		glow.name = "glow"
		var disc := CylinderMesh.new()
		disc.top_radius = 1.7
		disc.bottom_radius = 1.7
		disc.height = 0.01
		disc.radial_segments = 32
		glow.mesh = disc
		glow.position.y = 0.02
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var gc := colour_of(player)
		gc.a = 0.22
		gm.albedo_color = gc
		glow.material_override = gm
		root.add_child(glow)
	return root


## Puts a mark on a field and returns it. Replaces any mark already there.
func place(move: int, player: int) -> Node3D:
	remove(move)
	var mark := build(player)
	mark.position = G.field_center(move)
	mark.set_meta("move", move)
	mark.set_meta("player", player)
	add_child(mark)
	_marks[move] = mark
	return mark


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
