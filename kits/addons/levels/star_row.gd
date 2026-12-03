class_name StarRow
extends Control
## A row of stars drawn as shapes, so that none depends on a font having
## one: the first [member won] are gold and the rest are hollow.

const _GOLD := Color("#f2c230")
const _HOLLOW := Color(1.0, 1.0, 1.0, 0.28)
const _POINTS := 5

var won := 0:
	set(value):
		won = value
		queue_redraw()
var most := 3
var star_size := 30.0:
	set(value):
		star_size = value
		update_minimum_size()
		queue_redraw()


static func create(stars: int, size: float = 30.0) -> StarRow:
	var row := StarRow.new()
	row.won = stars
	row.star_size = size
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return row


func _get_minimum_size() -> Vector2:
	return Vector2(star_size * most + star_size * 0.2 * (most - 1), star_size)


func _draw() -> void:
	var needed := _get_minimum_size()
	var left := (size.x - needed.x) / 2.0
	for index in most:
		var centre := Vector2(left + star_size * (0.5 + index * 1.2), size.y / 2.0)
		draw_colored_polygon(_star(centre, star_size / 2.0), _GOLD if index < won else _HOLLOW)


static func _star(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in _POINTS * 2:
		var reach := radius if index % 2 == 0 else radius * 0.45
		var angle := -PI / 2.0 + index * PI / _POINTS
		points.append(centre + Vector2(cos(angle), sin(angle)) * reach)
	return points
