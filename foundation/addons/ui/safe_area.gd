class_name SafeArea
extends RefCounted
## Keeps controls clear of notches, camera cutouts and rounded corners.
## The contract is contracts/behavior/ui.md.

const SIDES: Array[String] = ["left", "top", "right", "bottom"]


## How far content must stay from each edge, in viewport units, given the
## window size and safe rectangle in window pixels and the viewport size the
## layout uses. Every inset is zero or more; unusable input gives zeros.
static func insets(window_size: Vector2, safe_rect: Rect2, view_size: Vector2) -> Dictionary:
	var result := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	var usable := window_size.is_finite() and safe_rect.is_finite() and view_size.is_finite()
	if not usable or window_size.x <= 0.0 or window_size.y <= 0.0:
		return result
	var ratio := view_size / window_size
	result["left"] = maxf(safe_rect.position.x, 0.0) * ratio.x
	result["top"] = maxf(safe_rect.position.y, 0.0) * ratio.y
	result["right"] = maxf(window_size.x - safe_rect.end.x, 0.0) * ratio.x
	result["bottom"] = maxf(window_size.y - safe_rect.end.y, 0.0) * ratio.y
	return result


## The insets for the screen the game is running on. Desktop platforms report
## the safe area in screen coordinates, not window coordinates, so only phones
## and tablets get non-zero insets.
static func current(viewport: Viewport) -> Dictionary:
	if not OS.has_feature("mobile"):
		return insets(Vector2.ZERO, Rect2(), Vector2.ZERO)
	return insets(
		Vector2(DisplayServer.window_get_size()),
		Rect2(DisplayServer.get_display_safe_area()),
		viewport.get_visible_rect().size
	)


## Sets a MarginContainer's margins to the current insets plus [param extra]
## on every side.
static func apply(container: MarginContainer, extra: int = 0) -> void:
	var measured := current(container.get_viewport())
	for side in SIDES:
		container.add_theme_constant_override("margin_" + side, int(ceil(measured[side])) + extra)


## Keeps [param container] inside the safe area as the window changes.
static func follow(container: MarginContainer, extra: int = 0) -> void:
	# One closure per container: a signal accepts a given function only once,
	# however it is bound.
	var update := func() -> void:
		if is_instance_valid(container) and container.is_inside_tree():
			apply(container, extra)
	var viewport := container.get_viewport()
	viewport.size_changed.connect(update)
	# A container that has left the tree is not told of later changes; told,
	# the engine would report the freed container each time.
	var forget := func() -> void:
		if viewport.size_changed.is_connected(update):
			viewport.size_changed.disconnect(update)
	container.tree_exited.connect(forget, CONNECT_ONE_SHOT)
	apply(container, extra)
