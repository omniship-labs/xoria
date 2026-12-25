@tool
class_name XoriaWaterfall
extends RefCounted
## Turns the flat ribbons a land's build script lays down for its waterfalls
## (every surface whose material is named "fall") into falling water, when the
## land is imported. Each ribbon only says where the water runs and how wide it
## is. From that this makes:
##   - a sheet that is rounded across, so it has a body from the side too, with
##     the time a drop takes to fall to each point worked out along it, so the
##     water really speeds up on the way down (falling_water.gdshader);
##   - a ring of churned foam on the pool where it lands, in the same surface,
##     so a fall is still one draw call and one see-through layer;
##   - a little drifting spray at its foot (spray()).
## frozen() makes the snowy ridge's fall, in solid ice, the same way.

const FALLING := preload("res://assets/art/falling_water.gdshader")
const SPRAY := preload("res://assets/art/fall_spray.gdshader")
const ICE := preload("res://assets/art/fall_ice.gdshader")
const PATTERNS := preload("res://assets/art/water/water_patterns.png")
const WIND_DIR := Vector3(0.928, 0.0, 0.371)  # the same as in wind.gdshaderinc

## The pull on the water, in m/s²: the real 9.8 at the lands' scale, where a
## person stands 1 m tall instead of 1.7. art/island/scripts/falling.py has the same.
const PULL := 5.8
## How fast the water leaves the lip, and how fast it runs along the flat.
const LIP_SPEED := 0.7
## The air holds falling water back harder the faster it goes: at this speed as
## hard as it is pulled, so it never gets faster.
const TOP_SPEED := 5.5
## Landing on a ledge at least this hard, in m/s lost, throws up drops.
const LANDS := 1.2
## Metres between the rows of a sheet, unless that makes more than MOST_ROWS.
const ROW := 0.22
const MOST_ROWS := 36


## A run of water: the points down its left and its right edge, top first.
class Ribbon:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	## Lands in water: a ring of foam lies round its foot.
	var pool := true
	## Ends in the air, thinning away over this many metres.
	var thins_over := 0.0

	func foot() -> Vector3:
		return (left[-1] + right[-1]) * 0.5

	func top() -> Vector3:
		return (left[0] + right[0]) * 0.5

	func width() -> float:
		return left[-1].distance_to(right[-1])


## The index of the mesh's "fall" surface, or -1.
static func surface_of(mesh: Mesh) -> int:
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if m != null and m.resource_name == "fall":
			return i
	return -1


## The ribbons in a "fall" surface, in the order they were built. Their u runs
## across the water, so the lowest and highest u of each joined-up piece are
## its two edges.
static func ribbons(mesh: ArrayMesh, surface: int) -> Array[Ribbon]:
	var arrays := mesh.surface_get_arrays(surface)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Join the triangles that share a corner's place.
	var spot := {}
	var parent := PackedInt32Array()
	var of := PackedInt32Array()
	for p in at:
		var key := Vector3i((p * 1000.0).round())
		if not spot.has(key):
			spot[key] = parent.size()
			parent.append(parent.size())
		of.append(spot[key])
	for t in range(0, index.size(), 3):
		var a := _root(parent, of[index[t]])
		for k in [1, 2]:
			parent[_root(parent, of[index[t + k]])] = a
	var pieces := {}
	for i in at.size():
		var r := _root(parent, of[i])
		if not pieces.has(r):
			pieces[r] = PackedInt32Array()
		pieces[r].append(i)
	var out: Array[Ribbon] = []
	for r in pieces:
		var low := INF
		var high := -INF
		for i: int in pieces[r]:
			low = minf(low, uv[i].x)
			high = maxf(high, uv[i].x)
		var ribbon := Ribbon.new()
		ribbon.left = _edge(pieces[r], at, uv, low)
		ribbon.right = _edge(pieces[r], at, uv, high)
		if ribbon.left.size() == ribbon.right.size() and ribbon.left.size() > 1:
			out.append(ribbon)
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


## The points along one edge, top first, each once.
static func _edge(piece: PackedInt32Array, at: PackedVector3Array, uv: PackedVector2Array, u: float) -> PackedVector3Array:
	var found: Array[Vector3] = []
	for i in piece:
		if absf(uv[i].x - u) < 0.001 and not found.any(func(p: Vector3) -> bool: return p.distance_to(at[i]) < 0.002):
			found.append(at[i])
	found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	return PackedVector3Array(found)


## A ribbon through these points, top first, as wide as `from` at the top and
## `to` at the foot. `side` points across it.
static func ribbon(points: Array[Vector3], side: Vector3, from: float, to: float) -> Ribbon:
	var r := Ribbon.new()
	for i in points.size():
		var half := side.normalized() * lerpf(from, to, float(i) / (points.size() - 1)) * 0.5
		r.left.append(points[i] - half)
		r.right.append(points[i] + half)
	return r


## Swaps the mesh's flat "fall" surface for falling water along the ribbons.
static func pour(mesh: ArrayMesh, surface: int, runs: Array[Ribbon]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for i in runs.size():
		base = _sheet(st, base, runs[i], float(i) * 3.7)
		if runs[i].pool:
			base = _ring(st, base, runs[i], float(i) * 0.37)
	var look := ShaderMaterial.new()
	look.resource_name = "fall"
	look.shader = FALLING
	look.set_shader_parameter("patterns", PATTERNS)
	mesh.surface_remove(surface)
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, look)
	_drop_shadow_mesh(mesh)


## Points along a run: where its middle is, the half of its width, how far the
## water has dropped there, how long it took and how fast it goes.
static func _flow(run: Ribbon) -> Array[Dictionary]:
	var n := run.left.size()
	var mids := PackedVector3Array()
	for i in n:
		mids.append((run.left[i] + run.right[i]) * 0.5)
	var straight := 0.0
	for i in n - 1:
		straight += mids[i].distance_to(mids[i + 1])
	var gap := maxf(ROW, straight / maxf(MOST_ROWS, straight / 0.4))
	# A smooth line through the ribbon's rows, and the half width along it.
	var places := PackedVector3Array([mids[0]])
	var halves := PackedVector3Array([(run.right[0] - run.left[0]) * 0.5])
	var length := 0.0
	for i in n - 1:
		var parts := maxi(ceili(mids[i].distance_to(mids[i + 1]) / gap), 1)
		for p in range(1, parts + 1):
			var k := float(p) / parts
			places.append(mids[i].cubic_interpolate(mids[i + 1], mids[maxi(i - 1, 0)], mids[mini(i + 2, n - 1)], k))
			halves.append(((run.right[i] - run.left[i]) * 0.5).lerp((run.right[i + 1] - run.left[i + 1]) * 0.5, k))
			length += places[-1].distance_to(places[-2])
	var along := 0.0
	var out: Array[Dictionary] = []
	var speed := LIP_SPEED
	var time := 0.0
	var white := 0.0
	var last := places[0]
	var heading := Vector3.DOWN
	for r in places.size():
		var here := places[r]
		var half := halves[r]
		var step := here.distance_to(last)
		var drop := maxf(last.y - here.y, 0.0)
		var hit := 0.0
		if step > 0.0:
			# What it meets head on it loses: only what goes along the new way is left.
			var way := (here - last) / step
			if r > 1 and way.y > heading.y:
				hit = speed * (1.0 - clampf(heading.dot(way), 0.0, 1.0))
				speed = maxf(speed - hit, LIP_SPEED * 0.6)
				white = minf(white + hit * 0.2, 1.0)
			heading = way
			# Pulled down, held back by the air: v² closes in on its limit with every metre fallen.
			var limit := TOP_SPEED * TOP_SPEED
			speed = sqrt(limit + (speed * speed - limit) * exp(-2.0 * PULL * drop / limit))
		along += step
		if step > 0.0:
			var flat := 1.0 - clampf(drop / step * 2.0, 0.0, 1.0)
			speed = lerpf(speed, LIP_SPEED, 1.0 - exp(-step * flat * 1.5))  # it calms where it runs level
			white = clampf(white + drop * 0.45, 0.0, 1.0) * exp(-step * flat * 0.7)
			time += step / speed
		out.append({"at": here, "half": half, "drop": out[-1].drop + drop if r > 0 else 0.0, "time": time,
			"white": white, "left": length - along, "speed": speed, "hit": hit})
		last = here
	return out


static func _sheet(st: SurfaceTool, base: int, run: Ribbon, seed: float) -> int:
	var rows := _flow(run)
	var out := run.foot() - run.top()
	out.y = 0.0
	var widest := 0.0
	for row in rows:
		widest = maxf(widest, (row.half as Vector3).length())
	var cols := clampi(ceili(widest * 2.0 / 0.16), 6, 32)
	if cols % 2 == 1:
		cols += 1  # one column runs down the very middle
	for r in rows.size():
		var row := rows[r]
		var half: Vector3 = row.half
		var wide := half.length()
		var across := half / wide
		var way: Vector3 = (rows[mini(r + 1, rows.size() - 1)].at - rows[maxi(r - 1, 0)].at).normalized()
		var face := across.cross(way).normalized()
		if face.dot(out + Vector3.UP * out.length() * 0.2) < 0.0:
			face = -face
		var body := minf(wide * 0.6, 0.2)
		for c in cols + 1:
			var u := 2.0 * c / cols - 1.0
			var edge := (1.0 - absf(u)) * wide
			# Full in the middle, tucked in at both edges.
			var round_ := clampf(edge / minf(wide, 0.35), 0.0, 1.0)
			var rise := sqrt(1.0 - (1.0 - round_) * (1.0 - round_))
			var tilt := (1.0 - round_) * signf(u) * 0.8
			st.set_normal((face + across * tilt).normalized())
			st.set_tangent(Plane(across, 1.0))
			# How white and broken up the water is, how near its end, and whether it's foam on a pool.
			var there := 1.0
			if run.thins_over > 0.0:
				there = clampf(row.left / run.thins_over, 0.0, 1.0)
			st.set_color(Color(row.white, clampf(row.drop / 3.0, 0.0, 1.0), 0.0, there))
			st.set_uv(Vector2(u * wide + seed, row.time))
			st.set_uv2(Vector2(edge, wide))
			st.add_vertex(row.at + half * u + face * (rise - 0.5) * body)
	for r in rows.size() - 1:
		for c in cols:
			var a := base + r * (cols + 1) + c
			_quad(st, a, a + 1, a + cols + 1, a + cols + 2, _faces(rows, r, out))
	return base + rows.size() * (cols + 1)


## Whether the sheet's quads must be turned over to face out from the rock.
static func _faces(rows: Array[Dictionary], r: int, out: Vector3) -> bool:
	var across: Vector3 = rows[r].half
	var way: Vector3 = rows[r + 1].at - rows[r].at
	return across.cross(way).dot(out + Vector3.UP * out.length() * 0.2) < 0.0


static func _quad(st: SurfaceTool, a: int, b: int, c: int, d: int, turned: bool) -> void:
	for i in ([a, b, c, b, d, c] if turned else [a, c, b, b, c, d]):
		st.add_index(i)


## Churned foam lying on the pool round a foot: UV is metres from the foot.
static func _ring(st: SurfaceTool, base: int, run: Ribbon, seed: float) -> int:
	const AROUND := 20
	const OUT := 3
	var half := (run.right[-1] - run.left[-1]) * 0.5
	var wide := half.length()
	var across := Vector3(half.x, 0.0, half.z).normalized()
	var along := Vector3.UP.cross(across)
	var reach := 0.45 + 0.55 * wide
	for r in OUT + 1:
		var k := float(r) / OUT
		for a in AROUND + 1:
			var angle := TAU * a / AROUND
			var spot := across * cos(angle) * (wide * 0.7 + reach) * k + along * sin(angle) * reach * k
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(across, 1.0))
			st.set_color(Color(1.0, 1.0, 1.0, 1.0))
			st.set_uv(Vector2(spot.dot(across), spot.dot(along)))
			st.set_uv2(Vector2(k, seed))
			st.add_vertex(run.foot() + spot + Vector3.UP * 0.03)
	for r in OUT:
		for a in AROUND:
			var i := base + r * (AROUND + 1) + a
			_quad(st, i, i + 1, i + AROUND + 1, i + AROUND + 2, true)
	return base + (OUT + 1) * (AROUND + 1)


## Takes the near-white lumps that stood in for foam out of a mesh: the ring of
## foam is there now.
static func drop_foam(mesh: ArrayMesh) -> void:
	for s in range(mesh.get_surface_count() - 1, -1, -1):
		var look := mesh.surface_get_material(s)
		if look == null or not look.resource_name.begins_with("plain"):
			continue
		var arrays := mesh.surface_get_arrays(s)
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, index.size(), 3):
			var c := colours[index[t]]
			if minf(c.r, minf(c.g, c.b)) < 0.55:
				kept.append_array(index.slice(t, t + 3))
		if kept.size() == index.size():
			continue
		mesh.surface_remove(s)
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		var st := SurfaceTool.new()
		st.create_from_arrays(arrays)
		st.optimize_indices_for_cache()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, look)
		_drop_shadow_mesh(mesh)


## The importer's shadow mesh still has the surfaces as they were before. It is
## drawn in the depth and shadow passes, where the stale one throws black shapes
## into the sky and hides the stones round the fall.
static func _drop_shadow_mesh(mesh: ArrayMesh) -> void:
	mesh.shadow_mesh = null


## Soft spray rising where a run lands and drifting off downwind. Few, soft
## puffs: every see-through layer costs phones. Water also throws up drops.
static func spray(name: String, at: Vector3, width: float, drop: float, wet := true) -> GPUParticles3D:
	var strength := clampf(drop / 4.0, 0.35, 1.0)
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(maxf(width * 0.5, 0.15), 0.05, 0.15)
	blow.direction = Vector3(0, 1, 0) + WIND_DIR * 0.35
	blow.spread = 40.0
	blow.initial_velocity_min = 0.35 * strength
	blow.initial_velocity_max = 1.1 * strength
	blow.damping_min = 0.3
	blow.damping_max = 0.6
	blow.gravity = WIND_DIR * 0.2 + Vector3(0, -0.06, 0)
	blow.angle_min = -180.0
	blow.angle_max = 180.0
	blow.scale_min = 0.6
	blow.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	var growing := CurveTexture.new()
	growing.curve = grow
	blow.scale_curve = growing
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	blow.color_ramp = ramp
	var look := ShaderMaterial.new()
	look.shader = SPRAY
	look.set_shader_parameter("patterns", PATTERNS)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.5 + 0.6 * strength)
	quad.material = look
	var puffs := GPUParticles3D.new()
	puffs.name = name
	puffs.position = at
	puffs.amount = roundi(8 + 8 * strength)
	puffs.lifetime = 2.2
	puffs.preprocess = 2.2
	puffs.process_material = blow
	puffs.draw_pass_1 = quad
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puffs.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	if wet:
		var limit := TOP_SPEED * TOP_SPEED
		puffs.add_child(drops(Vector3.ZERO, width, sqrt(limit * (1.0 - exp(-2.0 * PULL * drop / limit)))))
	return puffs


## Where a run comes down on something hard on its way: the place, and the
## metres a second it loses there. Hardest first.
static func landings(run: Ribbon) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in _flow(run):
		if row.hit >= LANDS:
			out.append({"at": row.at, "hit": row.hit})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.hit > b.hit)
	return out


## Drops thrown up where a fall lands at `hit` metres a second: each flies its
## own arc under the same pull as the fall. Solid and tiny, so nearly free.
static func drops(at: Vector3, width: float, hit: float) -> GPUParticles3D:
	var fly := ParticleProcessMaterial.new()
	fly.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fly.emission_box_extents = Vector3(maxf(width * 0.45, 0.1), 0.02, maxf(width * 0.2, 0.1))
	fly.direction = Vector3.UP
	fly.spread = 55.0
	fly.initial_velocity_min = hit * 0.2
	fly.initial_velocity_max = hit * 0.55
	fly.gravity = Vector3(0, -PULL, 0)
	fly.particle_flag_align_y = true
	fly.scale_min = 0.5
	fly.scale_max = 1.3
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.9, 0.96, 1.0)
	look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	look.roughness = 0.4
	var drop := SphereMesh.new()
	drop.radius = 0.014
	drop.height = 0.05
	drop.radial_segments = 4
	drop.rings = 1
	drop.material = look
	var out := GPUParticles3D.new()
	out.name = "drops"
	out.position = at
	out.amount = clampi(roundi(hit * width * 14.0), 10, 48)
	# Up and back down again: twice the time the fastest takes to its top.
	out.lifetime = maxf(2.0 * fly.initial_velocity_max / PULL, 0.4)
	out.preprocess = out.lifetime
	out.process_material = fly
	out.draw_pass_1 = drop
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 3, 4))
	out.visibility_range_end = 30.0
	return out


## A fall frozen where it hung: fluted columns of ice down the run, spreading
## into a mound at its foot, with icicles off the brows.
static func frozen(run: Ribbon, seed: int) -> ArrayMesh:
	const COLS := 42
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# Columns of uneven width across it; each hangs forward by its own amount.
	var walls := PackedFloat32Array([0.0])
	while walls[-1] < 1.0:
		walls.append(walls[-1] + rng.randf_range(0.07, 0.17))
	var fat := PackedFloat32Array()
	var stops := PackedFloat32Array()
	for i in walls.size():
		fat.append(rng.randf_range(0.45, 1.0))
		stops.append(rng.randf_range(0.35, 1.3))  # how far down it stands proud of its neighbours
	var rows := _flow(run)
	var out := run.foot() - run.top()
	out.y = 0.0
	out = out.normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brows: Array[Vector3] = []
	for r in rows.size():
		var row := rows[r]
		var half: Vector3 = row.half
		var down := float(r) / (rows.size() - 1)
		for c in COLS + 1:
			var part := float(c) / COLS + 0.012 * sin(down * 9.0 + c * 0.2)
			var k := 0
			while k < walls.size() - 2 and part > walls[k + 1]:
				k += 1
			var d := clampf(inverse_lerp(walls[k], walls[k + 1], part), 0.0, 1.0) * 2.0 - 1.0
			var bulge := sqrt(maxf(1.0 - d * d, 0.0))
			var proud := fat[k] * (1.0 - 0.55 * smoothstep(stops[k] - 0.05, stops[k] + 0.05, down))
			var u := part * 2.0 - 1.0
			var edge := sqrt(maxf(1.0 - pow(absf(u), 4.0), 0.0))
			var deep := (0.06 + 0.2 * proud * bulge) * edge * (0.7 + 0.5 * half.length()) - 0.2 * (1.0 - edge)
			deep += 0.18 * smoothstep(0.82, 1.0, down) * edge * (0.6 + 0.4 * sin(part * 31.0))
			var at: Vector3 = row.at + half * 1.1 * u + out * deep
			at.y += 0.04 * sin(part * 23.0) * (1.0 - down)
			st.set_smooth_group(0)
			st.set_color(Color(bulge * edge * proud, down, 0.0))
			st.set_uv(Vector2(u * half.length(), row.drop))
			st.add_vertex(at)
			if c % 4 == 2 and bulge > 0.75 and down > 0.12 and down < 0.8 and rng.randf() < 0.22:
				brows.append(at + out * 0.02)
	for r in rows.size() - 1:
		for c in COLS:
			var a := r * (COLS + 1) + c
			_quad(st, a, a + 1, a + COLS + 1, a + COLS + 2, _faces(rows, r, out))
	var base := rows.size() * (COLS + 1)
	for at in brows:
		base = _icicle(st, base, at, rng.randf_range(0.25, 0.7), rng.randf_range(0.03, 0.065))
	st.generate_normals()
	var mesh := st.commit()
	var look := ShaderMaterial.new()
	look.resource_name = "ice"
	look.shader = ICE
	look.set_shader_parameter("patterns", PATTERNS)
	mesh.surface_set_material(0, look)
	return mesh


static func _icicle(st: SurfaceTool, base: int, at: Vector3, long: float, thick: float) -> int:
	const SIDES := 6
	for r in 3:
		for s in SIDES:
			var angle := TAU * s / SIDES
			var wide: float = thick * [1.0, 0.7, 0.06][r]
			st.set_color(Color(0.75, 0.5, 0.0))
			st.set_uv(Vector2(float(s) / SIDES * 0.2, long * r * 0.5))
			st.add_vertex(at + Vector3(cos(angle) * wide, 0.06 - long * [0.0, 0.45, 1.0][r], sin(angle) * wide))
	for r in 2:
		for s in SIDES:
			var n := (s + 1) % SIDES
			_quad(st, base + r * SIDES + s, base + r * SIDES + n, base + (r + 1) * SIDES + s, base + (r + 1) * SIDES + n, false)
	return base + 3 * SIDES
