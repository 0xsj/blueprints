class_name ToppleAim
extends RefCounted
## The arithmetic of a throw: what a drag of the thumb asks for, the
## velocity that gives a ball, and the path the ball takes until it meets
## something. An aim is a turn, from -1 for as far left as a ball can be
## thrown to 1 for as far right, and a power from 0 to 1.

## A pull shorter than this share of a full one is a touch, not a throw.
const LEAST_PULL := 0.12


## The aim a drag asks for, as a sling is pulled: back, which on a screen
## is down, for power, and to one side to throw to the other. [param drag]
## is from where the thumb went down to where it is, and [param reach] is
## how long a full pull is, both in the same units. The answer has turn,
## power and thrown, which is false while the pull is too short to count.
static func from_drag(drag: Vector2, reach: float) -> Dictionary:
	if reach <= 0.0 or not drag.is_finite():
		return {"turn": 0.0, "power": 0.0, "thrown": false}
	var pull := clampf(drag.y / reach, 0.0, 1.0)
	return {
		"turn": clampf(-drag.x / reach, -1.0, 1.0),
		"power": pull,
		"thrown": pull >= LEAST_PULL,
	}


## The velocity of a ball thrown with this aim, in metres a second, with
## the table away towards negative z.
static func velocity(content: ToppleDefinitions, turn: float, power: float) -> Vector3:
	var speed := lerpf(content.least_speed, content.most_speed, clampf(power, 0.0, 1.0))
	var across := deg_to_rad(content.most_turn_degrees) * clampf(turn, -1.0, 1.0)
	var lift := deg_to_rad(content.lift_degrees)
	var level := cos(lift) * speed
	return Vector3(sin(across) * level, sin(lift) * speed, -cos(across) * level)


## Where a ball is at [param count] moments, [param step] seconds apart,
## after it leaves [param from] at [param speed], falling at
## [param gravity] metres a second squared and meeting nothing.
static func path(
	from: Vector3, speed: Vector3, gravity: float, step: float, count: int
) -> PackedVector3Array:
	var points := PackedVector3Array()
	for index in range(1, count + 1):
		var time := step * index
		points.append(from + speed * time + Vector3(0.0, -0.5 * gravity * time * time, 0.0))
	return points
