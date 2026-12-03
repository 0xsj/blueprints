class_name Spinner
extends Node3D
## Turns steadily about one of its own axes: windmill sails, a lighthouse
## lamp, a fan. Set [member still] to stop every spinner at once, for reduced
## motion. The contract is contracts/behavior/look.md.

## When true, no spinner turns.
static var still := false

## The axis to turn about, in this node's own space.
@export var axis := Vector3.BACK
## Turns per second; negative turns the other way.
@export var turns_per_second := 0.12


func _process(delta: float) -> void:
	if still or axis.is_zero_approx():
		return
	rotate_object_local(axis.normalized(), turns_per_second * TAU * delta)
