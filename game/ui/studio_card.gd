class_name XoriaStudioCard
extends Control
## The studio card that opens the game, on the white blanket of cloud before
## it parts: the OmniShip Labs app icon (the sailboat on a navy rounded
## square), the name in Space Grotesk with "Labs" in the studio's orange,
## and "presents" under it. The icon comes from design-beacon
## (omniship-labs/design-beacon, pinned commit, see
## LICENSING.md); ink colours are design-beacon's too.

const MARK := preload("res://assets/ui/studio/omniship-mark.svg")
const FONT := preload("res://assets/ui/fonts/SpaceGrotesk-Variable.ttf")
const INK := Color("0e1726")
const ORANGE := Color("f24e1e")


func _init() -> void:
	name = "StudioCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var mark := TextureRect.new()
	mark.name = "Mark"
	mark.texture = MARK
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(110, 118)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(mark)
	var name_label := RichTextLabel.new()
	name_label.name = "Name"
	name_label.bbcode_enabled = true
	name_label.fit_content = true
	name_label.scroll_active = false
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_override("normal_font", _weight(600))
	name_label.add_theme_font_size_override("normal_font_size", 40)
	name_label.text = "[center][color=#%s]OmniShip[/color][color=#%s] Labs[/color][/center]" % [
		INK.to_html(false), ORANGE.to_html(false)]
	col.add_child(name_label)
	var presents := Label.new()
	presents.name = "Presents"
	presents.text = "presents"
	presents.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	presents.add_theme_font_override("font", _weight(500))
	presents.add_theme_font_size_override("font_size", 20)
	presents.add_theme_color_override("font_color", Color(INK, 0.7))
	col.add_child(presents)


static func _weight(w: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	return f
