class_name XoriaAchievementBadge
extends Control
## An achievement's round badge (issue #331, canvas boards "Achievements").
## Once earned it shows the achievement's drawing, the same medal Game Center
## shows (issue #420; `assets/ui/achievements/<id>.png`, cut from
## `art/game_center/achievements/` by `art/game_center/scripts/game_badges.py`).
## Before that, a dim disc with a dashed ring and a soft drawn glyph, the same
## glyph as the medal's seal, so the drawing is the reward. An earned
## achievement with no drawing falls back to a cream disc with a dark glyph.

## Where the drawings are, one PNG per achievement id.
const ART_DIR := "res://assets/ui/achievements/"

## The achievement's id (XoriaAchievements.LIST), or "secret" for a hidden one
## not yet earned.
var id := "":
	set(v):
		id = v
		_load_art()
var earned := false:
	set(v):
		earned = v
		_load_art()

## The drawing on show, loaded when id or earned changes (never while drawing:
## a texture first loaded inside _draw shows as a blank square).
var _art: Texture2D


func _init(p_id: String = "", p_earned: bool = false) -> void:
	id = p_id
	earned = p_earned
	custom_minimum_size = Vector2(40, 40)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The drawings are 192 px and shown from 40 px up: mipmaps keep them clean.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## The path of an achievement's drawing (it may not exist).
static func art_path(achievement_id: String) -> String:
	return ART_DIR + achievement_id + ".png"


## An achievement's drawing, or null when it has none (or for "secret").
static func art(achievement_id: String) -> Texture2D:
	if achievement_id.is_empty() or achievement_id == "secret":
		return null
	var path := art_path(achievement_id)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## The drawing shown now: earned and with a drawing, else null.
func shown_art() -> Texture2D:
	return _art


func _load_art() -> void:
	_art = art(id) if earned else null
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var r := s * 0.5
	var picture := shown_art()
	if picture != null:
		draw_texture_rect(picture, Rect2(c - Vector2.ONE * r, Vector2.ONE * s), false)
		return
	var ink := XoriaPalette.INK if earned else XoriaPalette.MUTED
	if earned:
		XoriaCrisp.circle(self, c, r, Color(XoriaPalette.PRIMARY, 0.35))
		XoriaCrisp.circle(self, c, r * 0.94, XoriaPalette.PRIMARY)
	else:
		XoriaCrisp.circle(self, c, r * 0.96, XoriaPalette.TRACK)
		for i in 16:
			var a := TAU * i / 16.0
			XoriaCrisp.arc(self, c, r * 0.94, a, a + TAU / 32.0, 4, Color(XoriaPalette.MUTED, 0.6), 1.2)
	_glyph(c, r * 0.5, ink, maxf(1.6, s * 0.05))


func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	XoriaCrisp.cap_line(self, a, b, col, w)


func _poly(points: Array, c: Vector2, r: float, col: Color, w: float, closed := true) -> void:
	var p := PackedVector2Array()
	for q in points:
		p.append(c + Vector2(q) * r)
	if closed:
		p.append(p[0])
	XoriaCrisp.polyline(self, p, col, w)


func _glyph(c: Vector2, r: float, col: Color, w: float) -> void:
	match id:
		"first_win":
			# A cup on a stem.
			_poly([Vector2(-0.7, -0.8), Vector2(0.7, -0.8), Vector2(0.55, -0.1), Vector2(0, 0.2),
				Vector2(-0.55, -0.1)], c, r, col, w)
			_line(c + Vector2(0, 0.2) * r, c + Vector2(0, 0.7) * r, col, w)
			_line(c + Vector2(-0.45, 0.85) * r, c + Vector2(0.45, 0.85) * r, col, w)
		"win_online":
			# A globe.
			XoriaCrisp.arc(self, c, r * 0.9, 0.0, TAU, 32, col, w)
			_line(c - Vector2(r * 0.9, 0), c + Vector2(r * 0.9, 0), col, w)
			XoriaCrisp.arc(self, c, r * 0.9, -PI * 0.5, PI * 0.5, 16, col, w)
			_poly([Vector2(0, -0.9), Vector2(-0.4, -0.45), Vector2(-0.45, 0), Vector2(-0.4, 0.45),
				Vector2(0, 0.9)], c, r, col, w, false)
		"every_land":
			# The nine lands.
			var side := r * 1.6
			var box := Rect2(c - Vector2.ONE * side * 0.5, Vector2.ONE * side)
			draw_rect(box, col, false, w)
			for i: int in [1, 2]:
				var t := box.position + Vector2.ONE * side * i / 3.0
				_line(Vector2(t.x, box.position.y), Vector2(t.x, box.end.y), col, w * 0.8)
				_line(Vector2(box.position.x, t.y), Vector2(box.end.x, t.y), col, w * 0.8)
		"beat_beginner":
			# One small hill.
			_poly([Vector2(-0.9, 0.6), Vector2(0, -0.2), Vector2(0.9, 0.6)], c, r, col, w, false)
		"beat_casual":
			# Two hills.
			_poly([Vector2(-0.9, 0.6), Vector2(-0.35, -0.2), Vector2(0.1, 0.3), Vector2(0.45, -0.05),
				Vector2(0.9, 0.6)], c, r, col, w, false)
		"beat_strong":
			# A mountain.
			_poly([Vector2(-0.95, 0.7), Vector2(-0.1, -0.75), Vector2(0.3, -0.05), Vector2(0.5, -0.3),
				Vector2(0.95, 0.7)], c, r, col, w, false)
		"beat_expert":
			# A star.
			var pts := []
			for i in 10:
				var a := -PI * 0.5 + TAU * i / 10.0
				pts.append(Vector2(cos(a), sin(a)) * (0.95 if i % 2 == 0 else 0.42))
			_poly(pts, c, r, col, w)
		"beat_mirrow":
			# A cloud.
			XoriaCrisp.arc(self, c + Vector2(-0.4, 0.1) * r, r * 0.42, PI * 0.5, PI * 1.6, 12, col, w)
			XoriaCrisp.arc(self, c + Vector2(0.05, -0.15) * r, r * 0.5, PI * 1.05, PI * 1.95, 14, col, w)
			XoriaCrisp.arc(self, c + Vector2(0.5, 0.15) * r, r * 0.38, -PI * 0.55, PI * 0.5, 12, col, w)
			_line(c + Vector2(-0.4, 0.52) * r, c + Vector2(0.5, 0.52) * r, col, w)
		"clean_sweep":
			# A shield with a tick.
			_poly([Vector2(0, -0.9), Vector2(0.75, -0.6), Vector2(0.65, 0.2), Vector2(0, 0.9),
				Vector2(-0.65, 0.2), Vector2(-0.75, -0.6)], c, r, col, w)
			_poly([Vector2(-0.32, 0.0), Vector2(-0.05, 0.28), Vector2(0.38, -0.25)], c, r, col, w, false)
		"all_lands":
			# A globe: circle, equator and a meridian.
			XoriaCrisp.arc(self, c, r * 0.8, 0.0, TAU, 28, col, w)
			_line(c + Vector2(-0.8, 0) * r, c + Vector2(0.8, 0) * r, col, w)
			XoriaCrisp.arc(self, c, r * 0.8, PI * 0.5, PI * 1.5, 14, col, w)
			_line(c + Vector2(0, -0.8) * r, c + Vector2(0, 0.8) * r, col, w)
		"no_land":
			# An empty hand: a dashed circle.
			for i in 8:
				XoriaCrisp.arc(self, c, r * 0.75, TAU * i / 8.0, TAU * (i + 0.55) / 8.0, 6, col, w)
		"ten_friends":
			# Two heads and shoulders.
			XoriaCrisp.arc(self, c + Vector2(-0.35, -0.35) * r, r * 0.3, 0.0, TAU, 16, col, w)
			XoriaCrisp.arc(self, c + Vector2(-0.35, 0.75) * r, r * 0.55, PI * 1.05, PI * 1.95, 14, col, w)
			XoriaCrisp.arc(self, c + Vector2(0.45, -0.2) * r, r * 0.24, 0.0, TAU, 16, col, w)
			XoriaCrisp.arc(self, c + Vector2(0.5, 0.75) * r, r * 0.45, PI * 1.15, PI * 1.9, 12, col, w)
		"full_tie":
			# Equals.
			_line(c + Vector2(-0.7, -0.3) * r, c + Vector2(0.7, -0.3) * r, col, w * 1.2)
			_line(c + Vector2(-0.7, 0.3) * r, c + Vector2(0.7, 0.3) * r, col, w * 1.2)
		"tie_expert":
			# Equals under a storm cloud.
			_line(c + Vector2(-0.7, 0.2) * r, c + Vector2(0.7, 0.2) * r, col, w * 1.2)
			_line(c + Vector2(-0.7, 0.7) * r, c + Vector2(0.7, 0.7) * r, col, w * 1.2)
			XoriaCrisp.arc(self, c + Vector2(-0.3, -0.35) * r, r * 0.35, PI * 0.5, PI * 1.6, 12, col, w)
			XoriaCrisp.arc(self, c + Vector2(0.2, -0.55) * r, r * 0.42, PI * 1.05, PI * 1.95, 14, col, w)
			XoriaCrisp.arc(self, c + Vector2(0.55, -0.3) * r, r * 0.3, -PI * 0.55, PI * 0.5, 12, col, w)
		"humble_pie":
			# A pie.
			_poly([Vector2(-0.9, 0.15), Vector2(0.9, 0.15), Vector2(0.7, 0.7), Vector2(-0.7, 0.7)], c, r, col, w)
			XoriaCrisp.arc(self, c + Vector2(0, 0.15) * r, r * 0.85, PI, TAU, 16, col, w)
			_line(c + Vector2(-0.2, -0.35) * r, c + Vector2(-0.05, -0.15) * r, col, w)
			_line(c + Vector2(0.25, -0.45) * r, c + Vector2(0.4, -0.25) * r, col, w)
		"first_steps":
			# A boot.
			_poly([Vector2(-0.55, -0.8), Vector2(0.05, -0.8), Vector2(0.1, 0.05), Vector2(0.75, 0.35),
				Vector2(0.75, 0.8), Vector2(-0.55, 0.8)], c, r, col, w)
			_line(c + Vector2(-0.55, 0.45) * r, c + Vector2(0.75, 0.45) * r, col, w * 0.8)
		"wanderer":
			# A compass.
			XoriaCrisp.arc(self, c, r * 0.9, 0.0, TAU, 32, col, w)
			_poly([Vector2(0.42, -0.42), Vector2(0.16, 0.16), Vector2(-0.42, 0.42), Vector2(-0.16, -0.16)], c, r, col, w)
		"top_of_world":
			# A flag on a peak.
			_poly([Vector2(-0.95, 0.8), Vector2(0, -0.15), Vector2(0.95, 0.8)], c, r, col, w, false)
			_line(c + Vector2(0, -0.15) * r, c + Vector2(0, -0.95) * r, col, w)
			_poly([Vector2(0, -0.95), Vector2(0.55, -0.72), Vector2(0, -0.5)], c, r, col, w)
		"old_pine":
			# A tall pine.
			_poly([Vector2(0, -0.95), Vector2(0.45, -0.3), Vector2(0.22, -0.3), Vector2(0.7, 0.4),
				Vector2(-0.7, 0.4), Vector2(-0.22, -0.3), Vector2(-0.45, -0.3)], c, r, col, w)
			_line(c + Vector2(0, 0.4) * r, c + Vector2(0, 0.9) * r, col, w)
		"every_tree":
			# A round tree and a pointed one.
			XoriaCrisp.arc(self, c + Vector2(-0.42, -0.35) * r, r * 0.45, 0.0, TAU, 20, col, w)
			_line(c + Vector2(-0.42, 0.1) * r, c + Vector2(-0.42, 0.85) * r, col, w)
			_poly([Vector2(0.5, -0.45), Vector2(0.9, 0.4), Vector2(0.1, 0.4)], c, r, col, w)
			_line(c + Vector2(0.5, 0.4) * r, c + Vector2(0.5, 0.85) * r, col, w)
		"swim_lands":
			# Waves.
			for y: float in [-0.5, 0.05, 0.6]:
				_poly([Vector2(-0.9, y), Vector2(-0.6, y - 0.2), Vector2(-0.3, y), Vector2(0, y + 0.2),
					Vector2(0.3, y), Vector2(0.6, y - 0.2), Vector2(0.9, y)], c, r, col, w, false)
		"round_rim":
			# All the way round.
			XoriaCrisp.arc(self, c, r * 0.8, -PI * 0.3, PI * 1.4, 28, col, w)
			_poly([Vector2(-0.62, -0.95), Vector2(-0.18, -0.77), Vector2(-0.4, -0.35)], c, r, col, w, false)
		_:
			# A secret: a question mark.
			XoriaCrisp.arc(self, c + Vector2(0, -0.3) * r, r * 0.38, PI * 1.0, PI * 2.3, 14, col, w)
			_line(c + Vector2(0.05, 0.0) * r, c + Vector2(0, 0.3) * r, col, w)
			XoriaCrisp.circle(self, c + Vector2(0, 0.68) * r, w * 0.8, col)
