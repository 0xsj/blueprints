class_name UiArrow
extends Control
## An arrow drawn in the text colour, pointing any way. Typefaces rarely
## have arrows, and a device that lends one of its own lends a different
## one each; this looks the same everywhere. The contract is
## contracts/behavior/ui.md.

## Which way it points, in degrees: 0 is to the right, 90 is up.
var degrees := 0.0:
	set(value):
		degrees = value
		queue_redraw()

var color := UiTheme.INK:
	set(value):
		color = value
		queue_redraw()


## An arrow in a square [param side] units across.
static func create(side: float = 30.0) -> UiArrow:
	var arrow := UiArrow.new()
	arrow.custom_minimum_size = Vector2(side, side)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return arrow


## The arrow's outline around the middle of a square [param side] across,
## for drawing and for tests.
static func outline(side: float, degrees_turned: float) -> PackedVector2Array:
	var half := side * 0.5
	var shaft := side * 0.09
	var head := side * 0.3
	var points := PackedVector2Array(
		[
			Vector2(-half * 0.85, -shaft),
			Vector2(half * 0.2, -shaft),
			Vector2(half * 0.2, -head),
			Vector2(half * 0.9, 0.0),
			Vector2(half * 0.2, head),
			Vector2(half * 0.2, shaft),
			Vector2(-half * 0.85, shaft)
		]
	)
	# The screen's y runs downwards, so turning up is turning the other way.
	var turn := Transform2D(-deg_to_rad(degrees_turned), Vector2(half, half))
	return turn * points


func _draw() -> void:
	draw_colored_polygon(outline(minf(size.x, size.y), degrees), color)
