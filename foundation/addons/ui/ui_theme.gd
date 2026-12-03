class_name UiTheme
extends RefCounted
## The shared look for on-screen controls: light rounded panels, large touch
## targets and one accent colour. The contract is contracts/behavior/ui.md.

const INK := Color("#1f2a33")
const ACCENT := Color("#2f6fed")
const GOOD := Color("#2e7d4f")
const BAD := Color("#b3402e")
const PANEL := Color(1, 1, 1, 0.93)
## A panel nothing shows through, for a sheet laid over other controls.
const SOLID := Color("#f4f6f8")
const CONTROL := Color("#e9eef2")
const TRACK := Color("#dde4ea")

const FONT_SIZE := 30
const SMALL_FONT_SIZE := 24
const TITLE_FONT_SIZE := 44
## The smallest height a tappable control should have, in viewport units for
## a layout whose shorter side is 720.
const TOUCH_HEIGHT := 96
## The typeface, a variable font, and the weights used from it.
const FONT_PATH := "res://addons/ui/fonts/Fredoka.ttf"
const BODY_WEIGHT := 500
const TITLE_WEIGHT := 600
## Where a game keeps fonts for letters the typeface lacks. It has Western
## European letters and Hebrew, and no more.
const GAME_FONTS := "res://fonts"

static var _fonts: Dictionary = {}
static var _fallbacks: Array[Font] = []
static var _fallbacks_found := false


## A theme sized for a layout whose shorter side is 720 units, such as 1280
## by 720 for a wide screen. Pass another
## [param font_size] for a different base layout.
static func build(font_size: int = FONT_SIZE) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = maxi(font_size, 8)
	var body := font(BODY_WEIGHT)
	if body != null:
		theme.default_font = body
	theme.set_color("font_color", "Label", INK)

	theme.set_stylebox("panel", "PanelContainer", box(PANEL, 22, 18))

	var plain := box(CONTROL, 16, 16)
	var chosen := box(ACCENT, 16, 16)
	for state: String in ["normal", "hover"]:
		theme.set_stylebox(state, "Button", plain)
	for state: String in ["pressed", "hover_pressed"]:
		theme.set_stylebox(state, "Button", chosen)
	theme.set_stylebox("disabled", "Button", box(Color(CONTROL, 0.5), 16, 16))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(state, "Button", INK)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(INK, 0.4))

	# A switch is a button that keeps its plain background; the switch
	# graphic itself shows whether it is on.
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, "CheckButton", plain)
	theme.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	for state: String in [
		"font_color",
		"font_hover_color",
		"font_focus_color",
		"font_pressed_color",
		"font_hover_pressed_color"
	]:
		theme.set_color(state, "CheckButton", INK)

	theme.set_stylebox("background", "ProgressBar", box(TRACK, 9, 0))
	theme.set_stylebox("fill", "ProgressBar", box(GOOD, 9, 0))

	theme.set_stylebox("slider", "HSlider", box(TRACK, 6, 6))
	theme.set_stylebox("grabber_area", "HSlider", box(ACCENT, 6, 6))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, 6, 6))
	return theme


## The typeface at a weight from 300 (light) to 700 (bold), or null when the
## font file is missing, in which case the engine's own font is used.
static func font(weight: int = BODY_WEIGHT) -> Font:
	var admitted := clampi(weight, 300, 700)
	if _fonts.has(admitted):
		return _fonts[admitted]
	if not ResourceLoader.exists(FONT_PATH):
		return null
	var variation := FontVariation.new()
	variation.base_font = load(FONT_PATH)
	var weight_tag := TextServerManager.get_primary_interface().name_to_tag("wght")
	variation.variation_opentype = {weight_tag: admitted}
	variation.fallbacks = fallbacks()
	_fonts[admitted] = variation
	return variation


## The fonts a letter is looked for in when the typeface lacks it: the
## game's own, from [constant GAME_FONTS], in the order of their names.
## With none, each device draws such a letter from whatever font it has.
## A fallback also sets how tall a line of text is, so adding one can move
## a layout; the engine's own font is left out for that reason.
static func fallbacks() -> Array[Font]:
	if not _fallbacks_found:
		_fallbacks_found = true
		_fallbacks = fonts_in(GAME_FONTS)
	return _fallbacks


## The font files in a directory, in the order of their names.
static func fonts_in(directory: String) -> Array[Font]:
	var found: Array[Font] = []
	if not DirAccess.dir_exists_absolute(directory):
		return found
	var names: Array[String] = []
	for file in DirAccess.get_files_at(directory):
		# An exported game lists a font by the name of its import file.
		var plain := file.trim_suffix(".import").trim_suffix(".remap")
		if plain.get_extension().to_lower() in ["ttf", "otf", "woff", "woff2"]:
			if not names.has(plain):
				names.append(plain)
	names.sort()
	for file in names:
		var font := load("%s/%s" % [directory, file]) as Font
		if font != null:
			found.append(font)
	return found


## The characters of [param text] that neither the typeface nor its
## fallbacks, nor any of [param more], can draw, each once, in the order
## met. A device may still draw them from a font of its own, in a face of
## its own choosing.
static func lacks(text: String, more: Array[Font] = []) -> String:
	var fonts: Array[Font] = []
	var typeface := font()
	if typeface != null:
		fonts.append(typeface)
	fonts.append_array(more)
	var missing := ""
	for index in text.length():
		var character := text[index]
		if character.strip_edges().is_empty() or missing.contains(character):
			continue
		var code := text.unicode_at(index)
		var drawn := false
		for candidate in fonts:
			if candidate.has_char(code):
				drawn = true
				break
		if not drawn:
			missing += character
	return missing


## Gives a label the heavier weight and larger size used for headings.
static func make_title(label: Label, size: int = TITLE_FONT_SIZE) -> void:
	label.add_theme_font_size_override("font_size", size)
	var heavy := font(TITLE_WEIGHT)
	if heavy != null:
		label.add_theme_font_override("font", heavy)


## A filled, rounded rectangle with equal padding on every side.
static func box(color: Color, corner: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(corner)
	style.set_content_margin_all(padding)
	return style


## A button tall enough to tap comfortably.
static func button(text: String, min_width: int = 0) -> Button:
	var control := Button.new()
	control.text = text
	control.custom_minimum_size = Vector2(min_width, TOUCH_HEIGHT)
	return control
