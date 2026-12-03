class_name UiParts
extends RefCounted
## Small controls every game's HUD ends up making: text that reads over the
## game itself, small print, a thin meter, and words that float up from where
## something happened. The contract is contracts/behavior/ui.md.

const _OUTLINE := Color(0, 0, 0, 0.7)
const _FLOAT_FONT_SIZE := 40


## White text with a dark outline, for words drawn straight over the game
## with no panel behind them: a feed of happenings, a hint. Touches pass
## through it.
static func outlined_label(font_size: int = UiTheme.SMALL_FONT_SIZE) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", _OUTLINE)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## A label in the small size, for the second line of a panel.
static func small_label(text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	return label


## A thin bar that shows how far along something is, with no number on it.
static func meter(height: int = 12) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	return bar


## Heavy white words outlined in the good or the bad colour, to float up
## from where something happened: a gain, a loss, "Stopped!". It carries its
## own theme, so it can be added to any layer. Add it, put it in place with
## [method centre_on], then hand it to Feel.rise_and_fade.
static func floating_label(text: String, good: bool, font_size: int = _FLOAT_FONT_SIZE) -> Label:
	var label := Label.new()
	label.text = text
	label.theme = UiTheme.build()
	UiTheme.make_title(label, font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", UiTheme.GOOD if good else UiTheme.BAD)
	label.add_theme_constant_override("outline_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# It drifts wherever its subject is, so a test of what fits leaves it be.
	label.set_meta(&"fit_free", true)
	return label


## The middle of a control on the screen, for pointing it out, or null
## while it is hidden or, being a button, cannot be pressed.
static func centre_of(control: Control) -> Variant:
	if control == null or not control.is_visible_in_tree():
		return null
	if control is BaseButton and control.disabled:
		return null
	return control.global_position + control.size * 0.5


## Moves a control so that its middle is at [param point], whatever its
## text makes its size.
static func centre_on(control: Control, point: Vector2) -> void:
	control.position = point - control.get_combined_minimum_size() * 0.5


## Takes every child out of a container and frees it when it is safe to.
## A list of buttons is often built again because one of them was
## pressed, and a button cannot be freed while its own press is still
## being answered; taken out of the tree at once and freed afterwards, it
## is gone from the screen all the same.
static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
