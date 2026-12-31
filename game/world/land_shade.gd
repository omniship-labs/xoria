class_name XoriaLandShade
extends RefCounted
## Soft shade baked into the painted lands: the ground under trees, round
## houses, rocks and walls and in every dip darkens softly, as it does where
## less of the sky reaches it. The web build can't afford soft shadows from
## the sun, and phones in a browser draw none at all, so without this a
## painted land looks flat there.
##
## How it works: tools/world/bake_shade.gd looks straight down on each land
## and, for every surface that faces up, casts rays over the sky above it and
## counts how many are blocked (ambient occlusion). That gives one picture per
## land and height band (XoriaBakedShade). In the game each picture is a Decal
## over its band, so every surface in that band takes the shade at its spot:
## the land's own ground and props, and also the marks and villagers that come
## to stand there. It needs no change to any material, and works the same in
## the Compatibility, Mobile and Forward+ renderers.
##
## The shade doesn't depend on where the sun is, so it holds in every theme,
## the Sky theme's moving sun included; the sun's own shadows still fall on
## top where a device draws them.
##
## Everything here is in a land's own space (its node's), so a land can move
## and a headset can scale the board without a new bake.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")

## The baked shade, written by tools/world/bake_shade.gd.
const BAKED := "res://assets/art/land_shade.res"

## One texel's side, in metres. The shade is soft, so a coarse grid does.
const TEXEL := 0.2
## How tall one height band is, in metres. A surface takes the shade of the
## band it stands in, so two surfaces one above the other at the same spot
## (the ground and a roof, or the sea floor and a raft) need different bands.
## The bands' boxes meet without overlapping, so no surface takes two shades;
## the ground's band reaches 1.25 m up, over the feet and bodies of whatever
## stands on it.
const BAND := 1.25
## Each band's picture runs this many texels past the surfaces in it, so a
## slope that crosses from one band into the next has no light seam.
const SPREAD := 2
## Surfaces lower than this or higher than this are not shaded (they still
## block the sky for the others). Up high are mountains, cliffs and crowns of
## trees, which the sky reaches anyway. The bands start a little under the
## ground (y = 0), so flat ground never sits on the line between two.
const LOWEST := -2.6
const HIGHEST := 3.65
## At most this many bands per land: the renderers take at most eight decals
## per mesh, and a land's ground can touch every band of its own land and the
## first of its neighbour's.
const MAX_BANDS := 5
## A band is kept only if this share of its texels is shaded at all.
const MIN_COVER := 0.004
## Rays cast over the sky above each surface, and how far they look, in
## metres. Farther things (a mountain behind the land) don't shade it.
const RAYS := 40
const REACH := 4.5
## How deep the shade goes: the share of blocked sky is raised to this and
## scaled, so a half-blocked patch shades about half and an open one not.
const GAIN := 1.8
const CURVE := 1.15
## Leaves and other cut-out cards let some sky through.
const SOFT_BLOCK := 0.55
## A ray from a surface starts this far above it, so it doesn't hit itself.
const LIFT := 0.04

## The render layer for things the shade must leave alone (the land's mist,
## spray and rainbows, the play signals): only that layer, so decals skip it.
const KEEP_OUT_LAYER := 1 << 19
## The mist that guides the eye to the land in play: shade keeps off it too, and
## a camera can leave it out (the flight editor's map).
const MIST_LAYER := 1 << 18
## The shade's colour: a cool blue-violet, as the lands' shadows are painted
## (Art bible), and how strongly it shows at its deepest.
const TINT := Color(0.13, 0.15, 0.27)
const STRENGTH := 0.72


## The part of the board a land's shade covers, as a rectangle of the land's
## own x and z: its own 12 m square, and on a side at the board's edge out to
## the island's rim (XoriaRoundIsland), where its art runs on.
static func land_rect(land: int) -> Rect2:
	var half := G.LAND_SIZE * 0.5
	var out := 29.0 - G.LAND_SIZE * 1.5 + half  # rim minus the land's centre
	var col := land % 3
	var row := land / 3
	var x0 := -out if col == 0 else -half
	var x1 := out if col == 2 else half
	var z0 := -out if row == 0 else -half
	var z1 := out if row == 2 else half
	return Rect2(x0, z0, x1 - x0, z1 - z0)


## A picture's size in texels for a rectangle.
static func image_size(rect: Rect2) -> Vector2i:
	return Vector2i(ceili(rect.size.x / TEXEL), ceili(rect.size.y / TEXEL))


## The middle of a texel, in the land's own x and z.
static func texel_point(rect: Rect2, x: int, z: int) -> Vector2:
	return rect.position + Vector2((x + 0.5) * TEXEL, (z + 0.5) * TEXEL)


## Which band a height falls in (-1 outside the shaded range).
static func band_of(y: float) -> int:
	if y < LOWEST or y >= HIGHEST:
		return -1
	return floori((y - LOWEST) / BAND)


## A band's box from bottom to top, in metres.
static func band_range(band: int) -> Vector2:
	var low := LOWEST + band * BAND
	return Vector2(low, low + BAND)


## Ray directions spread evenly over the sky above +Y, more of them near the
## top as the sky's light falls (cosine-weighted), always the same ones so a
## bake gives the same picture each time.
static func sky_directions(count: int) -> PackedVector3Array:
	var dirs := PackedVector3Array()
	var golden := PI * (3.0 - sqrt(5.0))
	for i in count:
		var u := (i + 0.5) / count
		var r := sqrt(u)
		var turn := golden * i
		dirs.append(Vector3(r * cos(turn), sqrt(1.0 - u), r * sin(turn)))
	return dirs


## The directions turned to face a surface's normal.
static func turned(dirs: PackedVector3Array, normal: Vector3) -> PackedVector3Array:
	var up := normal.normalized()
	var side := Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD
	var t := up.cross(side).normalized()
	var b := t.cross(up)
	var basis := Basis(b, up, t)
	var out := PackedVector3Array()
	out.resize(dirs.size())
	for i in dirs.size():
		out[i] = basis * dirs[i]
	return out


## How much one ray is blocked: fully by something close, less by something
## near the end of its reach, about half by leaves.
static func blocked(distance: float, soft: bool) -> float:
	var near := 1.0 - clampf(distance / REACH, 0.0, 1.0)
	var block := sqrt(near)
	return block * (SOFT_BLOCK if soft else 1.0)


## How deep the shade is (0 none, 1 deepest) for the blocked share of the sky.
static func depth(blocked_share: float) -> float:
	return clampf(pow(clampf(blocked_share, 0.0, 1.0), CURVE) * GAIN, 0.0, 1.0)


## Softens a band's shade with a small blur (in place). Texels with nothing
## to shade (empty) stay empty, and don't lighten the ones beside them.
static func soften(depths: PackedFloat32Array, filled: PackedByteArray, w: int, h: int) -> PackedFloat32Array:
	var out := depths.duplicate()
	for z in h:
		for x in w:
			var i := z * w + x
			if filled[i] == 0:
				continue
			var sum := 0.0
			var weight := 0.0
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var xx := x + dx
					var zz := z + dz
					if xx < 0 or zz < 0 or xx >= w or zz >= h:
						continue
					var j := zz * w + xx
					if filled[j] == 0:
						continue
					var k := 4.0 if dx == 0 and dz == 0 else (2.0 if dx == 0 or dz == 0 else 1.0)
					sum += depths[j] * k
					weight += k
			out[i] = sum / weight
	return out


## Spreads a band's shade into the empty texels beside it, steps texels far
## (in place on filled): each takes the mean of its filled neighbours.
static func spread(depths: PackedFloat32Array, filled: PackedByteArray, w: int, h: int, steps: int) -> PackedFloat32Array:
	var out := depths.duplicate()
	for step in steps:
		var grown := filled.duplicate()
		var next := out.duplicate()
		for z in h:
			for x in w:
				var i := z * w + x
				if filled[i] != 0:
					continue
				var sum := 0.0
				var n := 0
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var xx := x + dx
						var zz := z + dz
						if xx < 0 or zz < 0 or xx >= w or zz >= h:
							continue
						var j := zz * w + xx
						if filled[j] != 0:
							sum += out[j]
							n += 1
				if n > 0:
					next[i] = sum / n
					grown[i] = 1
		out = next
		for i in filled.size():
			filled[i] = grown[i]
	return out


## A band's picture: white, its alpha the shade.
static func to_image(depths: PackedFloat32Array, w: int, h: int) -> Image:
	var data := PackedByteArray()
	data.resize(w * h * 2)
	for i in w * h:
		data[i * 2] = 255
		data[i * 2 + 1] = clampi(roundi(depths[i] * 255.0), 0, 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_LA8, data)


## The share of a band's picture that has any shade.
static func cover(image: Image) -> float:
	var data := image.get_data()
	var shaded := 0
	for i in range(1, data.size(), 2):
		if data[i] > 3:
			shaded += 1
	return float(shaded) / float(maxi(data.size() / 2, 1))


# --- Materials ---------------------------------------------------------------

## The materials a mesh is drawn with, one per surface.
static func materials_of(mi: GeometryInstance3D) -> Array[Material]:
	var found: Array[Material] = []
	if mi.material_override:
		found.append(mi.material_override)
		return found
	var m := mi as MeshInstance3D
	if m == null or m.mesh == null:
		return found
	for i in m.mesh.get_surface_count():
		var mat := m.get_active_material(i)
		if mat:
			found.append(mat)
	return found


## The materials of the shapes a particle effect throws.
static func _particle_materials(particles: GPUParticles3D) -> Array[Material]:
	var found: Array[Material] = []
	for i in particles.draw_passes:
		var mesh := particles.get_draw_pass_mesh(i)
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			if mesh.surface_get_material(s):
				found.append(mesh.surface_get_material(s))
	return found


## Drawn without light (mist, spray, rainbows, signals): neither shaded nor
## in the way of the sky.
static func is_unlit(mat: Material) -> bool:
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	if mat is ShaderMaterial:
		var shader := (mat as ShaderMaterial).shader
		if shader == null:
			return false
		var code := shader.code
		var mode := code.find("render_mode")
		if mode < 0:
			return false
		var line := code.substr(mode, code.find(";", mode) - mode)
		return line.contains("unshaded")
	return false


## Cut out (leaves, needle cards, ferns) or see-through: lets some sky by.
static func is_soft(mat: Material) -> bool:
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	if mat is ShaderMaterial:
		var cut: Variant = (mat as ShaderMaterial).get_shader_parameter("cut")
		return cut != null and float(cut) > 0.0
	return false


## Puts the unlit parts under a node on the keep-out layer, so the shade
## leaves them alone.
static func keep_out(node: Node) -> void:
	for found in node.find_children("*", "GeometryInstance3D", true, false):
		var gi := found as GeometryInstance3D
		var mats := materials_of(gi)
		if gi is GPUParticles3D and mats.is_empty():
			mats = _particle_materials(gi as GPUParticles3D)
		if not mats.is_empty() and mats.all(is_unlit):
			gi.layers = KEEP_OUT_LAYER


# --- The land's shape ---------------------------------------------------------

## A short summary of a land's meshes and where they stand, to tell when its
## art has changed since the bake.
static func fingerprint(node: Node3D) -> String:
	var lines := PackedStringArray()
	var inv := node.global_transform.affine_inverse()
	for found in node.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := inv * mi.global_transform
		var box := xf * mi.mesh.get_aabb()
		lines.append("%s %d %s %s" % [_steady_path(node, mi), mi.mesh.get_faces().size(),
			_round(box.position), _round(box.size)])
	lines.sort()
	return "\n".join(lines).md5_text()


## A node's path under the land, with the names Godot makes up for unnamed
## nodes (@MeshInstance3D@24, numbered in the order made) left out.
static func _steady_path(node: Node, mi: Node) -> String:
	var parts := PackedStringArray()
	for part in String(node.get_path_to(mi)).split("/"):
		parts.append("@" if part.begins_with("@") else part)
	return "/".join(parts)


static func _round(v: Vector3) -> String:
	return "%.2f,%.2f,%.2f" % [v.x, v.y, v.z]


# --- In the game -------------------------------------------------------------

## Lays a land's baked shade over it: one Decal per band, children of the
## land's node. Returns how many it added.
static func add_decals(node: Node3D, baked: XoriaBakedShade, land: int) -> int:
	var added := 0
	for i in baked.bands_of(land):
		var rect: Rect2 = baked.rects[i]
		var low := baked.lows[i]
		var high := baked.highs[i]
		var decal := Decal.new()
		decal.name = "Shade%d" % added
		decal.size = Vector3(rect.size.x, high - low, rect.size.y)
		var middle := rect.get_center()
		decal.position = Vector3(middle.x, (low + high) * 0.5, middle.y)
		decal.texture_albedo = ImageTexture.create_from_image(baked.images[i])
		decal.modulate = Color(TINT, STRENGTH)
		decal.albedo_mix = 1.0
		# Only on surfaces that face up: walls and the sides of things keep
		# their own light, as a shade cast from overhead would leave them.
		decal.normal_fade = 0.45
		# The bands' boxes meet edge to edge: no fading at their tops and feet.
		decal.upper_fade = 0.0
		decal.lower_fade = 0.0
		decal.cull_mask = 0xFFFFF & ~(KEEP_OUT_LAYER | MIST_LAYER)
		node.add_child(decal)
		added += 1
	return added
