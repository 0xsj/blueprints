extends TestCase

const DATA_PATH := "res://data/rhythm.json"


static func small() -> Dictionary:
	return {
		"timing": {"lanes": 4, "perfect": 0.05, "good": 0.1, "miss": 0.2},
		"scoring": {"perfect": 100, "good": 50, "combo_step": 2, "most_multiplier": 3},
		"stars": {"three": 0.9, "two": 0.7, "one": 0.5},
		"songs":
		[
			{
				"id": "slow",
				"name": "Slow",
				"bpm": 60,
				"lead_in": 2,
				"bars": ["1...2...", "a.....4."]
			},
			{"id": "quick", "name": "Quick", "bpm": 120, "bars": ["12341234"]},
		],
	}


## One song of held notes at a beat a second, with no lead-in: lane 0
## from 0 s for a second and a half, then lanes 0 and 1 together from
## 3 s for a second, over the bar line. Ten seconds long.
static func held_content() -> RhythmDefinitions:
	var data := small()
	data["songs"] = [
		{"id": "long", "name": "Long", "bpm": 60, "lead_in": 0, "bars": ["1---..a-", "-.....4."]}
	]
	return RhythmDefinitions.from_dictionary(data).value()


static func content() -> RhythmDefinitions:
	return RhythmDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := RhythmDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_songs_load() -> void:
	var loaded := RhythmDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var shipped: RhythmDefinitions = loaded.value()
	check(shipped.songs.size() >= 3)
	var before := 0.0
	var with_holds := 0
	for song in shipped.songs:
		var notes: Array = song["notes"]
		check(notes.size() >= 30, "%s has notes enough to be a song" % song["id"])
		check(float(song["seconds"]) > 20.0)
		if int(song["holds"]) > 0:
			with_holds += 1
			continue
		var rate: float = notes.size() / float(song["seconds"])
		check(rate > before, "%s is busier than the one before" % song["id"])
		before = rate
	check(with_holds >= 1, "a song has notes to hold")
	for song in shipped.songs:
		var notes: Array = song["notes"]
		for index in range(1, notes.size()):
			check(notes[index]["time"] >= notes[index - 1]["time"], "notes are in order of time")


func test_a_chart_becomes_notes_in_time() -> void:
	var read := content()
	var slow := read.songs[0]
	var notes: Array = slow["notes"]
	check_eq(notes.size(), 5, "two, and a chord of two, and one")
	check_near(notes[0]["time"], 2.0, 1e-9, "after two beats of lead-in, a second each")
	check_eq(notes[0]["lane"], 0)
	check_near(notes[1]["time"], 4.0)
	check_eq(notes[1]["lane"], 1)
	check_near(notes[2]["time"], 6.0)
	check_near(notes[3]["time"], 6.0, 1e-9, "a chord is two notes at one time")
	check_eq([notes[2]["lane"], notes[3]["lane"]], [0, 1])
	check_near(notes[4]["time"], 9.0, 1e-9, "the seventh place of the second bar")
	check_eq(notes[4]["lane"], 3)
	check_near(slow["seconds"], 12.0, 1e-9, "lead-in, two bars, and two beats to finish")
	var quick := read.songs[1]
	check_eq(quick["lead_in"], 4, "a bar of lead-in unless said")
	check_near(quick["notes"][1]["time"] - quick["notes"][0]["time"], 0.25, 1e-9, "eighths at 120")
	check_eq(read.song_index(&"quick"), 1)
	check_eq(read.song_index(&"none"), -1)
	check_eq(read.song_ids(), [&"slow", &"quick"] as Array[StringName])


func test_a_dash_holds_the_note_before_it() -> void:
	var song := held_content().songs[0]
	var notes: Array = song["notes"]
	check_eq(notes.size(), 4)
	check_near(notes[0]["length"], 1.5, 1e-9, "three dashes, half a second each")
	check_near(notes[1]["time"], 3.0)
	check_near(notes[1]["length"], 1.0, 1e-9, "held over the bar line")
	check_near(notes[2]["length"], 1.0, 1e-9, "and both of a chord are")
	check_near(notes[3]["length"], 0.0, 1e-9, "a note with no dash is only tapped")
	check_eq(song["holds"], 3)
	check_eq(content().songs[0]["holds"], 0)
	var data := small()
	data["songs"][0]["bars"] = ["-1......", "2.-.....", "3......."]
	var problems := _problems(data)
	check(problems.contains("songs[0].bars[0]: a held place must follow its note"), problems)
	check(problems.contains("songs[0].bars[1]: a held place must follow its note"), problems)


func test_stars_go_by_accuracy() -> void:
	var read := content()
	check_eq(read.stars_for(1.0), 3)
	check_eq(read.stars_for(0.9), 3)
	check_eq(read.stars_for(0.89), 2)
	check_eq(read.stars_for(0.7), 2)
	check_eq(read.stars_for(0.5), 1)
	check_eq(read.stars_for(0.49), 0)


func test_bad_values_are_refused_with_where_they_are() -> void:
	var data := small()
	data["songs"][0]["bars"] = ["1...2..", "1..x....", "5.......", "g......."]
	data["songs"][1]["bpm"] = 5
	data["songs"].append(data["songs"][1].duplicate(true))
	data["timing"]["good"] = 0.01
	data["stars"]["one"] = 0.95
	var problems := _problems(data)
	check(problems.contains("songs[0].bars[0]: a bar is written as 8 letters"), problems)
	check(problems.contains("songs[0].bars[1]: unknown letter 'x'"), problems)
	check(problems.contains("songs[0].bars[2]: '5' names a lane there is not"), problems)
	check(problems.contains("songs[0].bars[3]: unknown letter 'g'"), problems)
	check(problems.contains("songs[1]: bpm"), problems)
	check(problems.contains("songs[2]: duplicate id 'quick'"), problems)
	check(problems.contains("timing: perfect must not be more than good"), problems)
	check(problems.contains("stars: one must not be more than two"), problems)
	data = small()
	data["songs"][0]["bars"] = ["........"]
	check(_problems(data).contains("songs[0]: a song needs at least one note"))
	data = small()
	data["timing"]["lanes"] = 2
	check(_problems(data).contains("names a lane there is not"), "a chord across lanes it lacks")
	check(RhythmDefinitions.from_dictionary([]).is_failure())
	check(RhythmDefinitions.load_file("res://data/none.json").is_failure())
