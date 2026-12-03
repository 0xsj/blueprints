class_name IconFrame
extends RefCounted
## The arithmetic of an app icon: how large its subject may be, what is
## behind it, and whether a finished picture keeps the rules the stores and
## launchers set. make_icon.gd draws with it and a project's tests check
## with it. The contract is contracts/behavior/testing.md.

## The pictures an icon is made of, beside project.godot.
const ICON := "res://icon.png"
const FOREGROUND := "res://icon_foreground.png"
const BACKGROUND := "res://icon_background.png"
const MONOCHROME := "res://icon_monochrome.png"
## Sides, in pixels: what the stores ask for, and what Android asks of each
## layer of an adaptive icon.
const ICON_SIDE := 1024
const LAYER_SIDE := 432
## How much of the side the subject may span. An Android launcher cuts a
## layer to a shape of its own and promises only the middle 66 of 108 parts,
## so a foreground stays inside that; the whole icon is cut less.
const ICON_SHARE := 0.72
const LAYER_SHARE := 0.56
## The promised middle of a layer, as a share of its side.
const SAFE_SHARE := 66.0 / 108.0


## A square picture that runs from one colour at the top to another at the
## bottom, a little lighter in the middle so the subject stands off it.
static func backdrop(side: int, top: Color, bottom: Color) -> Image:
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var half := side / 2.0
	for y in side:
		var row := top.lerp(bottom, float(y) / float(maxi(side - 1, 1)))
		for x in side:
			var away := Vector2(x - half, y - half * 0.92).length() / half
			var glow := clampf(1.0 - away, 0.0, 1.0) * 0.22
			var color := row.lerp(Color.WHITE, glow)
			color.a = 1.0
			image.set_pixel(x, y, color)
	return image


## The height a flat camera must show for a box to span [param share] of
## the picture, seen along [param view] (which points from the camera).
## The box's corners are measured as the camera sees them, so a long thin
## subject is not framed as if it were a ball.
static func camera_size(bounds: AABB, view: Basis, share: float) -> float:
	var centre := bounds.get_center()
	var reach := 0.0
	for corner in 8:
		var offset := bounds.get_endpoint(corner) - centre
		var seen := Vector2(offset.dot(view.x), offset.dot(view.y))
		reach = maxf(reach, seen.length())
	return maxf(reach * 2.0, 0.01) / clampf(share, 0.05, 1.0)


## How to reframe a picture whose subject fills [param used] of a square of
## [param side] pixels, so that it sits in the middle and spans
## [param share] of the side: "move" is how far the camera goes, in pixels
## of the picture, and "scale" what its height is multiplied by. A picture
## with nothing in it is left as it is.
static func fit(used: Rect2i, side: int, share: float) -> Dictionary:
	if used.size.x <= 0 or used.size.y <= 0 or side <= 0:
		return {"move": Vector2.ZERO, "scale": 1.0}
	var centre := Vector2(used.position) + Vector2(used.size) / 2.0
	var span := float(maxi(used.size.x, used.size.y)) / float(side)
	return {
		"move": centre - Vector2(side, side) / 2.0,
		"scale": span / clampf(share, 0.05, 1.0),
	}


## The box that contains every mesh under a node, in that node's space.
static func bounds_of(model: Node3D) -> AABB:
	var found := {"box": AABB(), "any": false}
	_grow(model, Transform3D.IDENTITY, found)
	return found["box"]


## What is wrong with a finished icon, as sentences; empty when nothing is.
## An icon is square, of the stores' size, and has no see-through pixel:
## Apple refuses one that has.
static func icon_problems(image: Image) -> Array[String]:
	var problems: Array[String] = []
	if image == null or image.is_empty():
		return ["there is no icon picture"]
	if image.get_width() != ICON_SIDE or image.get_height() != ICON_SIDE:
		problems.append("the icon is not %d by %d" % [ICON_SIDE, ICON_SIDE])
	if image.detect_alpha() != Image.ALPHA_NONE:
		problems.append("the icon has see-through pixels, which Apple refuses")
	return problems


## What is wrong with an adaptive icon's foreground: it is of the size
## Android asks, see-through round its subject, and the subject stays in the
## middle that every launcher shows.
static func foreground_problems(image: Image) -> Array[String]:
	var problems: Array[String] = []
	if image == null or image.is_empty():
		return ["there is no foreground picture"]
	if image.get_width() != LAYER_SIDE or image.get_height() != LAYER_SIDE:
		problems.append("the foreground is not %d by %d" % [LAYER_SIDE, LAYER_SIDE])
		return problems
	var used := image.get_used_rect()
	if used.size == Vector2i.ZERO:
		problems.append("the foreground is empty")
		return problems
	var edge := int(round(LAYER_SIDE * (1.0 - SAFE_SHARE) / 2.0))
	var safe := Rect2i(edge, edge, LAYER_SIDE - edge * 2, LAYER_SIDE - edge * 2)
	if not safe.encloses(used):
		problems.append("the foreground's subject leaves the middle a launcher keeps")
	return problems


## The single-colour layer of a foreground: its subject's outline in white,
## which a launcher tints to the owner's theme.
static func monochrome(foreground: Image) -> Image:
	var side := foreground.get_width()
	var image := Image.create(side, foreground.get_height(), false, Image.FORMAT_RGBA8)
	for y in foreground.get_height():
		for x in side:
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, foreground.get_pixel(x, y).a))
	return image


## What is wrong with the single-colour layer: all that a foreground must
## be, and one colour besides, since a launcher keeps only its outline.
static func monochrome_problems(image: Image) -> Array[String]:
	var problems := foreground_problems(image)
	if not problems.is_empty():
		for index in problems.size():
			problems[index] = problems[index].replace("foreground", "single-colour layer")
		return problems
	var first := Color(0, 0, 0, 0)
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var pixel := image.get_pixel(x, y)
			if pixel.a < 0.9:
				continue
			pixel.a = 1.0
			if first.a == 0.0:
				first = pixel
			elif not pixel.is_equal_approx(first):
				return ["the single-colour layer has more than one colour"]
	return problems


## What is wrong with an adaptive icon's background: the size, and no
## see-through pixel, since nothing is behind it.
static func background_problems(image: Image) -> Array[String]:
	var problems: Array[String] = []
	if image == null or image.is_empty():
		return ["there is no background picture"]
	if image.get_width() != LAYER_SIDE or image.get_height() != LAYER_SIDE:
		problems.append("the background is not %d by %d" % [LAYER_SIDE, LAYER_SIDE])
	if image.detect_alpha() != Image.ALPHA_NONE:
		problems.append("the background has see-through pixels")
	return problems


## Everything wrong with the three pictures of the project being run, and
## with how its export settings name them. Empty when the icon is whole.
static func project_problems() -> Array[String]:
	var problems: Array[String] = []
	problems.append_array(icon_problems(_picture(ICON)))
	problems.append_array(foreground_problems(_picture(FOREGROUND)))
	problems.append_array(background_problems(_picture(BACKGROUND)))
	problems.append_array(monochrome_problems(_picture(MONOCHROME)))
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	for line: String in preset_lines():
		if not presets.contains(line):
			problems.append("export_presets.cfg lacks %s" % line)
	return problems


## The lines an Android export needs for a launcher to use the two layers.
static func preset_lines() -> Array[String]:
	return [
		'launcher_icons/adaptive_foreground_432x432="%s"' % FOREGROUND,
		'launcher_icons/adaptive_background_432x432="%s"' % BACKGROUND,
		'launcher_icons/adaptive_monochrome_432x432="%s"' % MONOCHROME,
	]


static func _picture(path: String) -> Image:
	var absolute := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(absolute):
		return null
	return Image.load_from_file(absolute)


static func _grow(node: Node, parent: Transform3D, found: Dictionary) -> void:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	if node is MeshInstance3D and node.mesh != null:
		var box: AABB = here * node.mesh.get_aabb()
		found["box"] = (found["box"] as AABB).merge(box) if found["any"] else box
		found["any"] = true
	for child in node.get_children():
		_grow(child, here, found)
