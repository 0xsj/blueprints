extends TestCase

const DATA_PATH := "res://data/race.json"


static func small() -> Dictionary:
	return {
		"car": {"max_speed": 20, "acceleration": 10, "braking": 20, "turn_rate": 2, "countdown": 1},
		"rivals":
		[
			{"id": "slow", "name": "Slow", "pace": 0.5, "color": "#ff0000"},
			{"id": "quick", "name": "Quick", "pace": 0.9},
		],
		"tracks":
		[
			{
				"id": "square",
				"name": "Square",
				"laps": 2,
				"width": 10,
				"rivals": ["slow"],
				"points": [[-30, -30], [30, -30], [30, 30], [-30, 30]],
			},
			{
				"id": "long",
				"name": "Long",
				"points": [[-80, 0], [0, -20], [80, 0], [0, 20]],
			},
		],
	}


static func content() -> RaceDefinitions:
	return RaceDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := RaceDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_content_loads() -> void:
	var loaded := RaceDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: RaceDefinitions = loaded.value()
	check(shipped.tracks.size() >= 4, "there are tracks enough to be a game")
	check_eq(shipped.track_ids().size(), shipped.tracks.size())
	for track in shipped.tracks:
		check(float(track["length"]) > 300.0, "%s is a real lap" % track["id"])
		check_eq((track["rivals"] as Array).size(), 3, "%s has three rivals" % track["id"])


func test_a_track_is_a_smooth_closed_line_through_its_points() -> void:
	var read := content()
	var track := read.tracks[0]
	var line: PackedVector2Array = track["line"]
	check(line.size() > 100, "many points for a few: %d" % line.size())
	check(line[0].is_equal_approx(Vector2(-30, -30)), "it begins at the first point")
	check(line.has(Vector2(30, -30)), "and passes through the others")
	var longest := 0.0
	for index in line.size():
		longest = maxf(longest, line[index].distance_to(line[(index + 1) % line.size()]))
	check(longest < 3.5, "with no gap, the last point to the first included: %.2f" % longest)
	check(float(track["length"]) > 240.0 and float(track["length"]) < 280.0, str(track["length"]))
	check_eq(RaceDefinitions.point(track, line.size()), line[0], "the line goes round")
	check_eq(RaceDefinitions.point(track, -1), line[line.size() - 1])
	check_near(RaceDefinitions.direction(track, 15), 0.0, 0.2, "east along the first side")
	check_eq(track["laps"], 2)
	check_eq(read.tracks[1]["laps"], 3, "three laps unless said")
	check_near(read.tracks[1]["width"], 10.0)
	check((read.tracks[1]["rivals"] as Array).is_empty(), "a track may have no rivals")


func test_rivals_and_the_car_are_read() -> void:
	var read := content()
	check_eq(read.rival_ids, [&"slow", &"quick"] as Array[StringName])
	check_near(read.rival(&"slow")["pace"], 0.5)
	check_eq(read.rival(&"slow")["color"], Color.html("#ff0000"))
	check(read.rival(&"none").is_empty())
	check_near(read.max_speed, 20.0)
	check_near(read.corner_drag, 5.0, 1e-9, "left out, so the default")
	check_eq(read.track_index(&"long"), 1)
	check_eq(read.track_index(&"none"), -1)


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["tracks"][0]["rivals"] = ["slow", "ghost"]
	data["tracks"][1]["points"] = [[0, 0], [10, 0]]
	data["rivals"][1]["pace"] = 9
	data["rivals"].append(data["rivals"][0].duplicate())
	data["car"]["turn_rate"] = 0
	var problems := _problems(data)
	check(problems.contains("tracks[0]: unknown rival 'ghost'"), problems)
	check(problems.contains("tracks[1]: a track is written with 3 to 60 points"), problems)
	check(problems.contains("rivals[1]: pace"), problems)
	check(problems.contains("rivals[2]: duplicate id 'slow'"), problems)
	check(problems.contains("car: turn_rate"), problems)
	data = small()
	data["tracks"][0]["points"] = [[0, 0], [1, 0], [30, 30]]
	check(_problems(data).contains("tracks[0].points[1]: is too close"), _problems(data))
	data["tracks"][0]["points"] = [[0, 0], [1], [30, 30]]
	check(_problems(data).contains("tracks[0].points[1]: a point is written as [x, z]"))
	data = small()
	data["tracks"].append(data["tracks"][0].duplicate(true))
	check(_problems(data).contains("tracks[2]: duplicate id 'square'"))
	check(RaceDefinitions.from_dictionary([]).is_failure())
	check(RaceDefinitions.load_file("res://data/none.json").is_failure())
