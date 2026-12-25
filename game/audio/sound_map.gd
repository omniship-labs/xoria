class_name XoriaSoundMap
extends RefCounted
## Which sounds belong where (Audio brief, What plays where): how much of each
## land is heard from a place on the board, and which file and note to play.
## Plain maths on board space in metres, with no nodes, so it runs headless.

const G = preload("res://game/world/board_geometry.gd")
const R = preload("res://core/rules.gd")

const DIR := "res://assets/audio/"
## Each land's folder comes from XoriaLandArt; its files start with this.
const KEYS: Array[String] = ["pine", "snow", "cliff", "rust", "village", "cove", "blossom", "jungle", "stones"]

## Two lands blend over this far on each side of their border.
const BORDER := 2.5
## From high up a land is heard over about this distance.
const WIDE := 14.0

## Every looping piece of music has 16 bars of 3 beats at 84 beats a minute.
const LOOP_SECONDS := 48.0 * 60.0 / 84.0
const BARS := 16
## The main theme's chord in each bar (art/audio/main-theme/sheet/theme.abc).
const CHORDS: Array[String] = ["C", "F", "C", "F", "C", "F", "C", "C", "C", "F", "C", "F", "C", "F", "Dm", "G"]
const CHORD_NOTES := {"C": "ceg", "F": "fac", "Dm": "dfa", "G": "gbd"}

const BIG_ACHIEVEMENTS: Array[String] = ["beat_expert", "beat_mirrow", "all_lands", "top_of_world",
	"round_rim"]


static func land_file(land: int, what: String) -> String:
	return "%s%s/%s_%s.ogg" % [DIR, XoriaLandArt.LANDS[land], KEYS[land], what]


static func music_file(piece: String) -> String:
	return "%smusic/%s.ogg" % [DIR, piece]


static func achievement_file(id: String) -> String:
	var kind := "unlock"
	if id == "humble_pie":
		kind = "humble"
	elif id in BIG_ACHIEVEMENTS:
		kind = "big"
	return "%sui/achievement_%s.ogg" % [DIR, kind]


## The note a mark plays, so that it fits the music's chord at this moment.
## Marks take turns through the chord's three notes.
static func note_at(music_seconds: float, turn: int) -> String:
	var bar := int(fposmod(music_seconds, LOOP_SECONDS) / LOOP_SECONDS * BARS) % BARS
	var notes: String = CHORD_NOTES[CHORDS[bar]]
	return notes[posmod(turn, notes.length())]


static func placing_file(land: int, player: int, note: String) -> String:
	return land_file(land, "place_%s_%s" % ["cross" if player == R.CROSS else "ring", note])


## The ground the camera is listening to: what it looks at, but no further off
## than a little over twice its height, so a low flight hears what it passes.
static func ground_point(eye: Vector3, forward: Vector3) -> Vector3:
	var flat := Vector3(forward.x, 0.0, forward.z)
	var reach := maxf(eye.y, 0.0) * 2.2
	if forward.y < -0.01:
		reach = minf(reach, maxf(eye.y, 0.0) * flat.length() / -forward.y)
	return Vector3(eye.x, 0.0, eye.z) + flat.normalized() * reach


## How much of each land is heard at a ground point: one land alone in its
## middle, a blend across borders. far (0 to 1) widens it from there until, high
## up, the lands all round are heard. The nine always add up to 1.
static func land_weights(p: Vector3, far: float) -> PackedFloat32Array:
	var cols := _along(p.x)
	var rows := _along(p.z)
	var near := PackedFloat32Array()
	var wide := PackedFloat32Array()
	var sum := 0.0
	var on := Vector3(clampf(p.x, -G.HALF_BOARD, G.HALF_BOARD), 0.0, clampf(p.z, -G.HALF_BOARD, G.HALF_BOARD))
	for land in 9:
		near.append(cols[land % 3] * rows[land / 3])
		wide.append(exp(-on.distance_squared_to(G.land_center(land)) / (2.0 * WIDE * WIDE)))
		sum += wide[land]
	for land in 9:
		near[land] = lerpf(near[land], wide[land] / sum, far)
	return near


## The share of each of three columns (or rows) at a place along them.
static func _along(x: float) -> Vector3:
	var a := smoothstep(-G.LAND_SIZE * 0.5 - BORDER, -G.LAND_SIZE * 0.5 + BORDER, x)
	var b := smoothstep(G.LAND_SIZE * 0.5 - BORDER, G.LAND_SIZE * 0.5 + BORDER, x)
	return Vector3(1.0 - a, a - b, b)


## Keeps only the loudest few, so a phone plays fewer layers at once.
static func loudest(weights: PackedFloat32Array, count: int) -> PackedFloat32Array:
	var order := range(weights.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return a < b if weights[a] == weights[b] else weights[a] > weights[b])
	var out := weights.duplicate()
	for i in range(count, order.size()):
		out[order[i]] = 0.0
	return out
