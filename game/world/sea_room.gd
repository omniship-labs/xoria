class_name XoriaSeaRoom
extends Resource
## Where the drone has room under the water of the pirate cove's bay: the sea
## floor and whatever hangs down into the water over each spot. XoriaDroneRoom
## counts the water itself as solid, so the drone never goes under by accident;
## this is only for the dip a flight between lands takes (XoriaFlightPath).
##
## Worked out ahead of time by tools/world/bake_terrain.gd from the land's own
## triangles, with the drone's own size kept free already. In board space, metres.

const BAKED := "res://assets/art/sea_room.res"
const LAND := 5
## The bay: the cove's own square. East of it there is no floor.
const AREA := Rect2(6.0, -6.0, 12.0, 12.0)
const CELL := 0.25
const COUNT := 48
## The height of the water at rest, and how far it can rise and sink with the
## swell and the tide; the rafts ride it.
const SURFACE := 0.06
const SWAYS := 0.1
## How deep the middle of the drone goes.
const DEPTH := -0.58
const SKY := XoriaDroneRoom.SKY
## Nothing of the sea floor lies lower than this; lower is under the island's ground.
const DEEPEST := -1.5
## The sea floor lies under the lowest level XoriaDroneRoom knows: it is worked
## out this much higher up.
const RAISED := 2.0
## What the water is made of, drawn on it or laid just under it: not in the way.
const WATER: Array[String] = ["sea_water", "still_water", "surf", "ripple", "falling_water"]
## Sheets that only close the joint between two lands.
const SHEETS: Array[String] = ["seam", "fill"]
## Ways through the bay run between places this far apart (metres), this long.
const PLACES := 0.25
const SHORTEST := 3.4
const LONGEST := 6.0
## The water is open this far round where the drone goes in and comes out.
const MOUTH := 0.3

## The lowest and the highest the middle of the drone can be, by cell: SKY
## where there is only water over it, and nothing (floor over roof) where it
## can't be at DEPTH.
@export var floors := PackedFloat32Array()
@export var roofs := PackedFloat32Array()
## The ways through: where each goes in and comes out (or the other way round).
@export var lanes := PackedVector2Array()


static func load_baked() -> XoriaSeaRoom:
	if not ResourceLoader.exists(BAKED):
		return null
	var sea := load(BAKED) as XoriaSeaRoom
	return sea if sea and sea.floors.size() == COUNT * COUNT else null


static func _cell(x: float, z: float) -> int:
	if not AREA.has_point(Vector2(x, z)):
		return -1
	return floori((z - AREA.position.y) / CELL) * COUNT + floori((x - AREA.position.x) / CELL)


## The lowest and highest the middle of the drone can be under water at a spot;
## x over y if it can't be there.
func at(x: float, z: float) -> Vector2:
	var cell := _cell(x, z)
	return Vector2(floors[cell], roofs[cell]) if cell >= 0 else XoriaDroneRoom.SHUT


## Whether the drone can go through the surface here.
func is_open(x: float, z: float) -> bool:
	var here := at(x, z)
	return here.x <= DEPTH and here.y >= SKY


# --- Working it out -------------------------------------------------------------

func work_out(world: XoriaWorld) -> void:
	var room := XoriaDroneRoom.new()
	room.begin()
	var up := Transform3D(Basis(), Vector3.UP * RAISED) * world.board.global_transform.affine_inverse()
	for mi: MeshInstance3D in world.lands.get_node("Land%d" % LAND).find_children("*", "MeshInstance3D", true, false):
		if mi.visible and mi.mesh and not _is_sheet(mi):
			for s in mi.mesh.get_surface_count():
				if not _is_water(mi.get_active_material(s)):
					room.add_surface(mi, s, up)
	room.finish()
	floors.resize(COUNT * COUNT)
	roofs.resize(COUNT * COUNT)
	var half := XoriaDroneRoom.CELL * 0.5
	for cell in COUNT * COUNT:
		var x := AREA.position.x + (cell % COUNT + 0.5) * CELL
		var z := AREA.position.y + (floori(float(cell) / COUNT) + 0.5) * CELL
		var low := -INF
		var high := SKY
		for off: Vector2 in [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]:
			var here := room.at(x + off.x, z + off.y, DEPTH + RAISED)
			low = maxf(low, here.x - RAISED)
			high = minf(high, here.y if here.y >= SKY else here.y - RAISED - SWAYS)
		var fits := low > DEEPEST and low <= DEPTH and high >= DEPTH
		floors[cell] = low if fits else XoriaDroneRoom.SHUT.x
		roofs[cell] = high if fits else XoriaDroneRoom.SHUT.y
	_find_lanes()


static func _is_sheet(mi: MeshInstance3D) -> bool:
	for sheet in SHEETS:
		if String(mi.name).begins_with(sheet):
			return true
	return false


static func _is_water(look: Material) -> bool:
	var mat := look as ShaderMaterial
	return mat != null and mat.shader != null and mat.shader.resource_path.get_file().get_basename() in WATER


func _find_lanes() -> void:
	lanes.clear()
	var mouths := PackedVector2Array()
	var z := AREA.position.y + PLACES
	while z < AREA.end.y:
		var x := AREA.position.x + PLACES
		while x < AREA.end.x:
			if _is_mouth(Vector2(x, z)):
				mouths.append(Vector2(x, z))
			x += PLACES
		z += PLACES
	for i in mouths.size():
		for k in range(i + 1, mouths.size()):
			var far := mouths[i].distance_to(mouths[k])
			if far >= SHORTEST and far <= LONGEST and _is_clear(mouths[i], mouths[k]):
				lanes.append(mouths[i])
				lanes.append(mouths[k])


func _is_mouth(p: Vector2) -> bool:
	if not is_open(p.x, p.y):
		return false
	for i in 8:
		var to := p + Vector2.from_angle(TAU * i / 8.0) * MOUTH
		if not is_open(to.x, to.y):
			return false
	return true


func _is_clear(a: Vector2, b: Vector2) -> bool:
	var steps := ceili(a.distance_to(b) / (CELL * 0.5))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		var here := at(p.x, p.y)
		if here.x > here.y:
			return false
	return true
