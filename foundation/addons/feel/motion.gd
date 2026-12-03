class_name Motion
extends RefCounted
## A few standard animations. Each takes [param reduced]: when true the target
## jumps straight to its final state and nothing moves. The contract is
## contracts/behavior/feel.md.


## A quick swell and settle, for something that just changed. Works on
## controls and 3D nodes. Returns the tween, or null when nothing animates.
static func pop(target: Node, reduced: bool = false, amount: float = 0.2) -> Tween:
	if not (target is Control or target is Node3D):
		return null
	var rest: Variant = Vector2.ONE if target is Control else Vector3.ONE
	if target is Control:
		target.pivot_offset = target.size * 0.5
	target.scale = rest
	if reduced or not target.is_inside_tree():
		return null
	var tween := target.create_tween()
	tween.tween_property(target, "scale", rest * (1.0 + clampf(amount, 0.0, 1.0)), 0.08)
	tween.tween_property(target, "scale", rest, 0.16).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	return tween


## Drops a 3D node into its current position from above, landing with a small
## squash.
static func drop_in(target: Node3D, reduced: bool = false, height: float = 1.4) -> Tween:
	var rest := target.position
	target.scale = Vector3.ONE
	if reduced or not target.is_inside_tree():
		return null
	target.position = rest + Vector3(0.0, maxf(height, 0.0), 0.0)
	var tween := target.create_tween()
	tween.tween_property(target, "position", rest, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(
		Tween.EASE_IN
	)
	tween.tween_property(target, "scale", Vector3(1.18, 0.78, 1.18), 0.06)
	tween.tween_property(target, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	return tween


## Floats a control upward while it fades, then removes it. With
## [param reduced] it stays still, fades, and is removed.
static func rise_and_fade(
	target: Control, reduced: bool = false, distance: float = 70.0, seconds: float = 0.8
) -> Tween:
	if not target.is_inside_tree():
		target.queue_free()
		return null
	var tween := target.create_tween()
	tween.set_parallel(true)
	if not reduced:
		tween.tween_property(target, "position:y", target.position.y - distance, seconds).set_ease(
			Tween.EASE_OUT
		)
	tween.tween_property(target, "modulate:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(target.queue_free)
	return tween
