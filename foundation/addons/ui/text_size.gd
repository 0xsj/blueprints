class_name TextSize
extends RefCounted
## A setting for players who want larger words. It enlarges the whole
## interface, buttons and all, so that what is easier to read is easier to
## press as well; the 3D picture behind stays as it was. The screen then has
## less room, measured in the interface's own units, and every screen must
## still fit in it. The contract is contracts/behavior/ui.md.

const KEY := &"text_size"
const STANDARD := "standard"
const LARGE := "large"
const LARGEST := "largest"
const CHOICES: Array[String] = ["standard", "large", "largest"]

## A text size setting ready to define on a settings store.
const SETTING := {
	"key": &"text_size",
	"kind": &"choice",
	"label": "Text size",
	"default": "standard",
	"options": ["standard", "large", "largest"],
	"labels": {"standard": "Standard", "large": "Large", "largest": "Largest"},
}

## A screen this much shorter than designed is short of room.
const _SHORT := 60.0
const _FACTORS := {"standard": 1.0, "large": 1.1, "largest": 1.2}


## How many times larger the interface is drawn for a choice. Anything that
## is not a choice is drawn at the standard size.
static func factor(choice: Variant) -> float:
	if choice is String and _FACTORS.has(choice):
		return _FACTORS[choice]
	return 1.0


## Puts a choice into effect on the window a node is in. Returns the factor
## now in use, or 0 when the node is in no window.
static func apply(choice: Variant, node: Node) -> float:
	if node == null or not node.is_inside_tree():
		return 0.0
	var window := node.get_window()
	if window == null:
		return 0.0
	var wanted := factor(choice)
	if not is_equal_approx(window.content_scale_factor, wanted):
		window.content_scale_factor = wanted
	return wanted


## How much less room the interface has, in its own units, than the game
## was designed for: nothing on a phone at the standard size, however wide,
## and a sixth of each side at the largest. A screen that must give
## something up when room is short asks this.
static func lost(node: Node) -> Vector2:
	if node == null or not node.is_inside_tree():
		return Vector2.ZERO
	var designed := Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width", 1280),
		ProjectSettings.get_setting("display/window/size/viewport_height", 720)
	)
	var room := node.get_viewport().get_visible_rect().size
	return (designed - room).max(Vector2.ZERO)


## How many of a feed's [param usual] lines to show: all of them, or only
## the latest when the screen is short, since a feed is the first thing a
## crowded screen can do without.
static func feed_lines(node: Node, usual: int) -> int:
	return 1 if lost(node).y > _SHORT else maxi(usual, 1)
