class_name XoriaLogo
extends Control
## The title wordmark (canvas board "Title screen", logo as in the Art bible): XORIA
## with the X and O drawn as the game's cross and ring in the player colours, RIA in
## cream Almendra Bold, ULTIMATE TIC TAC TOE in Inter Bold spaced under it as on
## the website, and a wide soft warm shadow. The art is art/brand/make_logo.py's title-wordmark.svg, drawn at the size it shows
## so it stays sharp. `size_px` is the height of the letters, 140 on the mockup.

const ART := "res://assets/ui/logo/title-wordmark.svg"
## The mockup's letter height, which the SVG's units are drawn at.
const MOCKUP_SIZE := 140.0
## The mockup's text shadow: 4 px down, 30 px blur, warm brown at 45%.
const SHADOW := Color(0.157, 0.078, 0.0, 0.45)
const SHADOW_DROP := 4.0
const SHADOW_BLUR := 30.0
## A tight, darker halo as well, so the thin spaced line under XORIA reads
## over bright or busy ground (the waterfall, the snowy peaks).
const HALO := Color(0.098, 0.047, 0.0, 0.8)
const HALO_BLUR := 6.0
## A soft dark band behind the line under XORIA (the art's units: x 62 to 479,
## y 174 to 218), so the thin letters stay readable over a waterfall, snow or
## bright fields at any zoom.
const BAND := Rect2(62, 174, 417, 44)
const BAND_TINT := Color(0.098, 0.047, 0.0, 0.45)
const BAND_BLUR := 20.0


func _init(size_px: int = 140) -> void:
	name = "Logo"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# The wordmark sits on the world, not on glass: same colours in both looks.
	set_meta(XoriaThemeSwitch.FIXED, true)
	var scale := size_px / MOCKUP_SIZE
	var img := Image.new()
	img.load_svg_from_string(FileAccess.get_file_as_string(ART), scale)
	var box := Vector2(img.get_width(), img.get_height())
	custom_minimum_size = box
	var shadow := TextureRect.new()
	shadow.name = "Shadow"
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.texture = ImageTexture.create_from_image(_blurred(img, SHADOW_BLUR * scale))
	shadow.position = Vector2(0, SHADOW_DROP * scale)
	shadow.size = box
	add_child(shadow)
	var band_img := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	band_img.fill_rect(Rect2i(BAND.position * scale, BAND.size * scale), Color.WHITE)
	var band := TextureRect.new()
	band.name = "Band"
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.texture = ImageTexture.create_from_image(_blurred(band_img, BAND_BLUR * scale, BAND_TINT))
	band.size = box
	add_child(band)
	var halo := TextureRect.new()
	halo.name = "Halo"
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.texture = ImageTexture.create_from_image(_blurred(img, HALO_BLUR * scale, HALO))
	halo.position = Vector2(0, 1.5 * scale)
	halo.size = box
	add_child(halo)

	var word := TextureRect.new()
	word.name = "Wordmark"
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	word.texture = ImageTexture.create_from_image(img)
	word.size = box
	word.tooltip_text = "Xoria, Ultimate Tic Tac Toe"
	add_child(word)


## The wordmark's shape in the shadow colour, blurred about `radius` pixels: a
## box blur at a fraction of the size, three passes, then grown back.
static func _blurred(img: Image, radius: float, tint: Color = SHADOW) -> Image:
	var step := maxi(1, int(radius / 6.0))
	var small := img.duplicate() as Image
	small.resize(maxi(1, img.get_width() / step), maxi(1, img.get_height() / step),
		Image.INTERPOLATE_BILINEAR)
	var w := small.get_width()
	var h := small.get_height()
	var a := PackedFloat32Array()
	a.resize(w * h)
	for y in h:
		for x in w:
			a[y * w + x] = small.get_pixel(x, y).a
	var r := maxi(1, int(radius / step / 2.0))
	for _pass in 3:
		a = _box(a, w, h, r, true)
		a = _box(a, w, h, r, false)
	for y in h:
		for x in w:
			small.set_pixel(x, y, Color(tint, tint.a * a[y * w + x]))
	small.resize(img.get_width(), img.get_height(), Image.INTERPOLATE_BILINEAR)
	return small


static func _box(src: PackedFloat32Array, w: int, h: int, r: int, across: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	var n := w if across else h
	var lines := h if across else w
	for l in lines:
		var sum := 0.0
		for i in range(-r, r + 1):
			sum += src[_at(clampi(i, 0, n - 1), l, w, across)]
		for i in n:
			out[_at(i, l, w, across)] = sum / (2 * r + 1)
			sum += src[_at(mini(i + r + 1, n - 1), l, w, across)]
			sum -= src[_at(maxi(i - r, 0), l, w, across)]
	return out


static func _at(i: int, l: int, w: int, across: bool) -> int:
	return l * w + i if across else i * w + l
