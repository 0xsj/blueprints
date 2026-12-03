class_name RaceRun
extends RefCounted
## One race: the player's car and the rivals', round a track for a number
## of laps. It is stepped a fixed number of times a second and nothing in
## it is left to chance, so the same steering on the same ticks drives the
## same race. The contract is contracts/behavior/circuit-racer.md.

const TICKS_PER_SECOND := 60
## Seconds the player is waited for after the last rival has finished.
const WAIT_SECONDS := 12
## How far along the line a car's place on it is looked for each tick,
## either way. A car that leaves the track further than this from where
## it was has to come back to go on.
const _SEARCH := 8
## How far apart cars stand on the grid, along the track and across it.
const _GRID_GAP := 7.0
const _GRID_ACROSS := 2.4
## A car this slow cannot steer at all; it turns fully from here up.
const _STEERING_SPEED := 6.0

var content: RaceDefinitions
var track: Dictionary
var track_index := 0
var tick := 0
## Each car is a dictionary with: id (StringName, &"player" for the
## player's), name (String), color (Color), pace (float), at (Vector2),
## heading and speed (float), nearest (int, the point of the track's line
## it is nearest), lap (int, laps completed, -1 until the start line is
## first crossed), lap_began (int, the tick its lap began), best_lap
## (float, seconds, 0 for none yet), finished (int, the tick it finished
## at, -1 until then) and on_track (bool).
var cars: Array[Dictionary] = []
var is_over := false
var events := EventLog.new()

var _steer := 0.0
var _brake := false
## While set, the player's car drives itself, for the pilot.
var _self_driven := false


## A race on the track at [param index] of the content's tracks, with the
## cars on the grid and the countdown to run.
static func create(definitions: RaceDefinitions, index: int) -> RaceRun:
	var run := RaceRun.new()
	run.content = definitions
	run.track_index = clampi(index, 0, maxi(definitions.tracks.size() - 1, 0))
	run.track = definitions.tracks[run.track_index]
	var entered: Array[StringName] = run.track["rivals"]
	for place in entered.size():
		var described := definitions.rival(entered[place])
		run._add_car(described["id"], described["name"], described["color"], described["pace"])
	run._add_car(&"player", "You", Color.WHITE, 1.0)
	return run


## The player's car.
func player() -> Dictionary:
	return cars[-1]


func seconds() -> float:
	return maxf(float(tick) / TICKS_PER_SECOND - content.countdown, 0.0)


## Seconds until the start, 0 once the race is on.
func countdown_left() -> float:
	return maxf(content.countdown - float(tick) / TICKS_PER_SECOND, 0.0)


func laps() -> int:
	return track["laps"]


## Which lap a car is on, counted from 1 and never more than there are.
func lap_of(car: Dictionary) -> int:
	return clampi(int(car["lap"]) + 1, 1, laps())


## A car's place in the race, 1 for the leader: those that have finished
## in the order they did, then the rest by how far round they are.
func place_of(car: Dictionary) -> int:
	var place := 1
	for other in cars:
		if other["id"] != car["id"] and _ahead(other, car):
			place += 1
	return place


## Stars for the race as it stands: none until it is over, then three for
## first, two for second, one for third and none below that or for a
## race not finished.
func stars() -> int:
	if not is_over or player()["finished"] < 0:
		return 0
	return maxi(4 - place_of(player()), 0)


## Steers the player's car: -1 hard left to 1 hard right, held to that.
## Anything not a number is straight ahead.
func steer(amount: float) -> void:
	_steer = clampf(amount, -1.0, 1.0) if is_finite(amount) else 0.0


## Puts the player's brake on or takes it off.
func brake(on: bool) -> void:
	_brake = on


## Hands the player's car to the driver the rivals have, or takes it back.
func drive_itself(on: bool) -> void:
	_self_driven = on


## Moves the race on by one tick.
func step() -> void:
	if is_over:
		return
	tick += 1
	var start := int(round(content.countdown * TICKS_PER_SECOND))
	if tick < start:
		return
	if tick == start:
		for car in cars:
			car["lap_began"] = tick
		events.add({"kind": &"go"})
	for car in cars:
		var steering := _steer
		var braking := _brake
		if car["id"] != &"player" or _self_driven:
			var wants := RaceDriver.drive(content, track, car, cars)
			steering = wants["steer"]
			braking = wants["brake"]
		if car["finished"] >= 0:
			braking = true
		_move(car, steering, braking)
		_follow(car)
	_bump()
	var driver := player()
	if driver["finished"] >= 0:
		is_over = true
		events.add({"kind": &"over", "place": place_of(driver), "seconds": seconds()})
	elif seconds() >= float(track["time_limit"]) or _left_behind():
		is_over = true
		events.add({"kind": &"over", "place": place_of(driver), "seconds": seconds()})


## Whether every rival finished long enough ago that the player is not
## waited for any longer.
func _left_behind() -> bool:
	if cars.size() < 2:
		return false
	var last := -1
	for car in cars:
		if car["id"] == &"player":
			continue
		if car["finished"] < 0:
			return false
		last = maxi(last, car["finished"])
	return tick - last >= WAIT_SECONDS * TICKS_PER_SECOND


func _add_car(id: StringName, car_name: String, color: Color, pace: float) -> void:
	var place := cars.size()
	var spacing := RaceDefinitions.SPACING
	# The grid is behind the line, the first car nearest it.
	var back := -ceili((place + 1) * _GRID_GAP / spacing)
	var heading := RaceDefinitions.direction(track, back)
	var across := (
		Vector2.from_angle(heading + PI / 2.0) * (_GRID_ACROSS if place % 2 == 0 else -_GRID_ACROSS)
	)
	(
		cars
		. append(
			{
				"id": id,
				"name": car_name,
				"color": color,
				"pace": pace,
				"at": RaceDefinitions.point(track, back) + across,
				"heading": heading,
				"speed": 0.0,
				"nearest": posmod(back, (track["line"] as PackedVector2Array).size()),
				"lap": -1,
				"lap_began": 0,
				"best_lap": 0.0,
				"finished": -1,
				"on_track": true,
			}
		)
	)


## Whether one car is ahead of another in the race.
func _ahead(one: Dictionary, other: Dictionary) -> bool:
	var one_done: int = one["finished"]
	var other_done: int = other["finished"]
	if one_done >= 0 or other_done >= 0:
		return one_done >= 0 and (other_done < 0 or one_done < other_done)
	return _progress(one) > _progress(other)


func _progress(car: Dictionary) -> int:
	return int(car["lap"]) * (track["line"] as PackedVector2Array).size() + int(car["nearest"])


func _move(car: Dictionary, steering: float, braking: bool) -> void:
	var step_seconds := 1.0 / TICKS_PER_SECOND
	var speed: float = car["speed"]
	var top: float = content.max_speed * car["pace"]
	if braking:
		speed -= content.braking * step_seconds
	elif speed < top:
		speed = minf(speed + content.acceleration * step_seconds, top)
	speed -= absf(steering) * content.corner_drag * step_seconds
	if not car["on_track"]:
		var slowed := content.max_speed * content.grass_speed
		if speed > slowed:
			speed = maxf(speed - content.grass_drag * step_seconds, slowed)
	speed = maxf(speed, 0.0)
	var grip := minf(speed / _STEERING_SPEED, 1.0)
	car["heading"] = wrapf(
		float(car["heading"]) + steering * content.turn_rate * grip * step_seconds, -PI, PI
	)
	car["speed"] = speed
	car["at"] += Vector2.from_angle(car["heading"]) * speed * step_seconds


## Finds where on the track's line a car now is, counts a lap when it
## crosses the start, and notes whether it is on the track.
func _follow(car: Dictionary) -> void:
	var count := (track["line"] as PackedVector2Array).size()
	var at: Vector2 = car["at"]
	var was: int = car["nearest"]
	var best := was
	var least := INF
	for offset in range(-_SEARCH, _SEARCH + 1):
		var distance := at.distance_squared_to(RaceDefinitions.point(track, was + offset))
		if distance < least:
			least = distance
			best = was + offset
	car["on_track"] = sqrt(least) <= float(track["width"]) / 2.0
	car["nearest"] = posmod(best, count)
	if best >= count:
		_cross_line(car)
	elif best < 0:
		car["lap"] -= 1


func _cross_line(car: Dictionary) -> void:
	car["lap"] += 1
	var lap: int = car["lap"]
	if car["finished"] >= 0:
		return
	if lap <= 0:
		# The run from the grid to the line is not a lap.
		car["lap_began"] = tick
		return
	var took := float(tick - int(car["lap_began"])) / TICKS_PER_SECOND
	car["lap_began"] = tick
	if car["best_lap"] <= 0.0 or took < car["best_lap"]:
		car["best_lap"] = took
	events.add({"kind": &"lap", "car": car["id"], "lap": lap, "seconds": took})
	if lap >= laps():
		car["finished"] = tick
		events.add({"kind": &"finished", "car": car["id"], "place": place_of(car)})


## Pushes apart any two cars that overlap, and takes a little speed off
## the one behind.
func _bump() -> void:
	var reach := content.car_radius * 2.0
	for first in cars.size():
		for second in range(first + 1, cars.size()):
			var one := cars[first]
			var other := cars[second]
			var between: Vector2 = other["at"] - one["at"]
			var distance := between.length()
			if distance >= reach or distance < 0.001:
				continue
			var push := between / distance * (reach - distance) / 2.0
			one["at"] -= push
			other["at"] += push
			# The one behind is the one that loses by it.
			var behind := one if between.dot(Vector2.from_angle(one["heading"])) > 0.0 else other
			behind["speed"] *= 0.985
			if one["id"] == &"player" or other["id"] == &"player":
				events.add({"kind": &"bumped"})
