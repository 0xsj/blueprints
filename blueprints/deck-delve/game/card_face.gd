class_name CardFace
extends Button
## A card as a button: what it costs in a corner, its name, and what it
## does. Used in the hand, among the cards on offer and in the deck.

const SIZE := Vector2(160, 176)
const _COST := Color("#3a86d9")

var _cost: Label
var _name: Label
var _about: Label


## A face for the card described, as DeckDefinitions describes one.
static func create(described: Dictionary) -> CardFace:
	var face := CardFace.new()
	face.custom_minimum_size = SIZE
	face.focus_mode = Control.FOCUS_NONE
	var inside := VBoxContainer.new()
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 8
	inside.offset_right = -8
	inside.offset_top = 8
	inside.offset_bottom = -8
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 4)
	face.add_child(inside)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	inside.add_child(top)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", UiTheme.box(_COST, 10, 5))
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(badge)
	face._cost = UiParts.small_label(str(described["cost"]))
	face._cost.add_theme_color_override("font_color", Color.WHITE)
	face._cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face._cost.custom_minimum_size.x = 18
	badge.add_child(face._cost)
	face._name = UiParts.small_label(described["name"])
	face._name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face._name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	face._name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face._name.add_theme_font_size_override("font_size", 20)
	top.add_child(face._name)
	face._about = UiParts.small_label(described["description"])
	face._about.size_flags_vertical = Control.SIZE_EXPAND_FILL
	face._about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	face._about.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face._about.add_theme_font_size_override("font_size", 16)
	face._about.modulate.a = 0.85
	inside.add_child(face._about)
	return face


## The card's name as it is shown, for a test to read.
func title() -> String:
	return _name.text
