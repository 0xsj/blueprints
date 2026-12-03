class_name RaceDefinitions
extends RefCounted
## The game's content: how a car handles, the rivals, and the tracks, each
## a closed loop written as a few points that a smooth line is drawn
## through, checked on the way in. Lengths are metres, times seconds and
## angles radians. The contract is contracts/behavior/circuit-racer.md.

const MAX_TRACKS := 100
const MAX_POINTS := 60
const MAX_RIVALS := 7
## How far apart the points of a track's smoothed line are, about.
const SPACING := 2.0

## Metres a second flat out, and the metres a second gained each second
## on the throttle and lost on the brake.
var max_speed: float = 32.0
var acceleration: float = 11.0
var braking: float = 28.0
## How fast a car can turn, in radians a second, once it is moving.
var turn_rate: float = 1.6
## Metres a second lost each second at full lock, which is what makes a
## corner cost time.
var corner_drag: float = 5.0
## Off the track a car is slowed to this share of flat out, this quickly.
var grass_speed: float = 0.4
var grass_drag: float = 30.0
var car_radius: float = 1.3
## Seconds the cars wait on the grid before the start.
var countdown: float = 3.0

## Rival ids in file order.
var rival_ids: Array[StringName] = []
## Each track is a dictionary with: id (StringName), name (String), laps
## (int), width (float), time_limit (float, seconds after which a race
## the player has not finished is called off), rivals (an
## Array[StringName]), line (a PackedVector2Array, the smoothed middle of
## the track, closed: after the last point comes the first) and length
## (float, once round).
var tracks: Array[Dictionary] = []

var _rivals: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := RaceDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The rival with this id, or an empty dictionary. A rival has: id
## (StringName), name (String), pace (float, the share of flat out it
## drives at) and color (Color).
func rival(id: StringName) -> Dictionary:
	return _rivals.get(id, {})


## Where the track with this id is in [member tracks], or -1.
func track_index(id: StringName) -> int:
	for index in tracks.size():
		if tracks[index]["id"] == id:
			return index
	return -1


## Every track's id, in the order they are raced.
func track_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for track in tracks:
		ids.append(track["id"])
	return ids


## The point of a track's line at this place along it, whatever the
## number: the line goes round.
static func point(track: Dictionary, index: int) -> Vector2:
	var line: PackedVector2Array = track["line"]
	return line[posmod(index, line.size())]


## Which way the track runs at a point of its line, as an angle.
static func direction(track: Dictionary, index: int) -> float:
	return (point(track, index + 1) - point(track, index - 1)).angle()


## A closed smooth line through these points, in order, with a point
## about every [constant SPACING] metres.
static func smooth(points: PackedVector2Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	var count := points.size()
	for index in count:
		var before := points[posmod(index - 1, count)]
		var from := points[index]
		var to := points[(index + 1) % count]
		var after := points[(index + 2) % count]
		var steps := maxi(ceili(from.distance_to(to) / SPACING), 1)
		for step in steps:
			var along := float(step) / steps
			line.append(from.cubic_interpolate(to, before, after, along))
	return line


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var car := reader.object(data, "car", "definitions", false)
	max_speed = reader.number(car, "max_speed", "car", 1.0, 200.0, max_speed, false)
	acceleration = reader.number(car, "acceleration", "car", 0.1, 200.0, acceleration, false)
	braking = reader.number(car, "braking", "car", 0.1, 500.0, braking, false)
	turn_rate = reader.number(car, "turn_rate", "car", 0.1, 10.0, turn_rate, false)
	corner_drag = reader.number(car, "corner_drag", "car", 0.0, 200.0, corner_drag, false)
	grass_speed = reader.number(car, "grass_speed", "car", 0.05, 1.0, grass_speed, false)
	grass_drag = reader.number(car, "grass_drag", "car", 0.1, 500.0, grass_drag, false)
	car_radius = reader.number(car, "radius", "car", 0.2, 5.0, car_radius, false)
	countdown = reader.number(car, "countdown", "car", 0.0, 10.0, countdown, false)

	var listed := reader.list(data, "rivals", "definitions", false, true)
	for index in listed.size():
		var where := "rivals[%d]" % index
		var source := reader.entry(listed[index], where)
		if source.is_empty():
			continue
		var id := StringName(reader.text(source, "id", where))
		if _rivals.has(id):
			reader.problem(where, "duplicate id '%s'" % id)
			continue
		_rivals[id] = {
			"id": id,
			"name": reader.text(source, "name", where),
			"pace": reader.number(source, "pace", where, 0.2, 1.5, 0.9),
			"color": reader.color(source, "color", where, Color.WHITE),
		}
		rival_ids.append(id)

	listed = reader.list(data, "tracks", "definitions")
	if listed.size() > MAX_TRACKS:
		reader.problem("definitions", "tracks must hold at most %d" % MAX_TRACKS)
		return
	for index in listed.size():
		var where := "tracks[%d]" % index
		_read_track(reader.entry(listed[index], where), where, reader)


func _read_track(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if track_index(id) >= 0:
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var named: Array[StringName] = []
	var entered := reader.list(source, "rivals", where, false, true)
	if entered.size() > MAX_RIVALS:
		reader.problem(where, "a race holds at most %d rivals" % MAX_RIVALS)
		entered = []
	for rival_name: Variant in entered:
		if not (rival_name is String) or not _rivals.has(StringName(rival_name)):
			reader.problem(where, "unknown rival '%s'" % str(rival_name))
			continue
		named.append(StringName(rival_name))
	var points := PackedVector2Array()
	var given := reader.list(source, "points", where)
	if given.size() < 3 or given.size() > MAX_POINTS:
		reader.problem(where, "a track is written with 3 to %d points" % MAX_POINTS)
		return
	for index in given.size():
		var spot := "%s.points[%d]" % [where, index]
		var pair: Variant = given[index]
		if not (pair is Array) or (pair as Array).size() != 2:
			reader.problem(spot, "a point is written as [x, z]")
			return
		var held := {"x": pair[0], "z": pair[1]}
		var at := Vector2(
			reader.number(held, "x", spot, -5000.0, 5000.0, 0.0),
			reader.number(held, "z", spot, -5000.0, 5000.0, 0.0)
		)
		if not points.is_empty() and at.distance_to(points[-1]) < SPACING:
			reader.problem(spot, "is too close to the point before it")
			return
		points.append(at)
	var line := smooth(points)
	var length := 0.0
	for index in line.size():
		length += line[index].distance_to(line[(index + 1) % line.size()])
	(
		tracks
		. append(
			{
				"id": id,
				"name": reader.text(source, "name", where),
				"laps": reader.whole(source, "laps", where, 1, 99, 3, false),
				"width": reader.number(source, "width", where, 3.0, 60.0, 10.0, false),
				"time_limit":
				reader.number(source, "time_limit", where, 10.0, 3600.0, 240.0, false),
				"rivals": named,
				"line": line,
				"length": length,
			}
		)
	)
