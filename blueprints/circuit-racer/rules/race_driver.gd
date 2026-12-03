class_name RaceDriver
extends RefCounted
## How a car drives itself round a track: it steers at a point of the line
## some way ahead, further the faster it goes, and brakes when the track
## bends more ahead than it could turn at the speed it is doing. The
## rivals are driven by this, and so is the pilot that plays for tests
## and captures. It goes round a car close ahead of it.

## Metres ahead it steers at, standing still, and how many more for each
## metre a second.
const _LOOK := 6.0
const _LOOK_A_SPEED := 0.45
## Seconds ahead it looks for a bend to brake for.
const _FORESIGHT := 1.1
const _STEER_GAIN := 2.6
## It brakes when it is going faster than this share of the fastest it
## could take the bend ahead.
const _NERVE := 1.05
## A car this close ahead, in metres, and this nearly in line, is gone
## round by aiming this far to one side of it.
const _CLOSE := 10.0
const _IN_LINE := 2.8
const _ROUND := 3.4


## What a car should do now: steer (float, -1 hard left to 1 hard right)
## and brake (bool). [param car] is a car of a RaceRun.
static func drive(
	content: RaceDefinitions, track: Dictionary, car: Dictionary, others: Array[Dictionary] = []
) -> Dictionary:
	var spacing := RaceDefinitions.SPACING
	var speed: float = car["speed"]
	var at: int = car["nearest"]
	var ahead := at + ceili((_LOOK + speed * _LOOK_A_SPEED) / spacing)
	var target := RaceDefinitions.point(track, ahead)
	target += _dodge(track, car, others, ahead)
	var wanted := (target - (car["at"] as Vector2)).angle()
	var steer := clampf(wrapf(wanted - float(car["heading"]), -PI, PI) * _STEER_GAIN, -1.0, 1.0)
	# The sharpest the track bends over the stretch it will cover shortly.
	var reach := maxi(ceili(speed * _FORESIGHT / spacing), 3)
	var sharpest := 0.0
	for step in range(1, reach + 1, 2):
		var here := RaceDefinitions.direction(track, at + step)
		var there := RaceDefinitions.direction(track, at + step + 3)
		sharpest = maxf(sharpest, absf(wrapf(there - here, -PI, PI)) / (spacing * 3.0))
	var fastest := content.turn_rate / maxf(sharpest, 0.0001)
	# A slower driver is slower through the bends too, not only flat out.
	var nerve: float = _NERVE * float(car["pace"])
	return {"steer": steer, "brake": speed > fastest * nerve}


## How far to one side of the line to aim, to go round a car close ahead.
static func _dodge(
	track: Dictionary, car: Dictionary, others: Array[Dictionary], ahead: int
) -> Vector2:
	var forward := Vector2.from_angle(car["heading"])
	var across := Vector2.from_angle(RaceDefinitions.direction(track, ahead) + PI / 2.0)
	for other in others:
		if other["id"] == car["id"]:
			continue
		var between: Vector2 = (other["at"] as Vector2) - (car["at"] as Vector2)
		var along := between.dot(forward)
		var beside := forward.cross(between)
		if along > 0.0 and along < _CLOSE and absf(beside) < _IN_LINE:
			return across * (-_ROUND if beside >= 0.0 else _ROUND)
	return Vector2.ZERO
