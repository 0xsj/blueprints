class_name RhythmDefinitions
extends RefCounted
## The game's content: how close a tap has to be, what it scores, and the
## songs, each a tempo and a chart of notes written a bar at a time,
## checked on the way in. Times are seconds unless said to be beats. The
## contract is contracts/behavior/beat-lanes.md.

const MAX_SONGS := 100
const MAX_BARS := 400
const MAX_LANES := 6
## How many places a bar is written with: eighth notes in four-four time.
const SLOTS := 8
const BEATS_A_BAR := 4
const SCALES: Array[String] = ["major", "minor"]
## What a place in a bar holds when its note, or notes, are still held.
const HELD := "-"
## The letters a place in a bar can hold besides a lane's own number, a
## dot for nothing and a dash for a note held on: two lanes struck
## together, counted from 1.
const CHORDS := {"a": [1, 2], "b": [3, 4], "c": [1, 4], "d": [2, 3], "e": [1, 3], "f": [2, 4]}

var lanes: int = 4
## A tap this near a note, either side, is perfect; this near, good. A
## note this late and still not tapped is missed.
var perfect_window: float = 0.05
var good_window: float = 0.11
var miss_window: float = 0.16
var perfect_points: int = 100
var good_points: int = 50
## What a note held to its end adds, before the multiplier.
var hold_points: int = 50
## Every this many notes in a row adds one to what points are multiplied
## by, up to the most.
var combo_step: int = 10
var most_multiplier: int = 4
## The accuracy, from 0 to 1, that three stars take, and two, and one.
var three_stars: float = 0.9
var two_stars: float = 0.75
var one_star: float = 0.5
## Each song is a dictionary with: id (StringName), name (String), bpm
## (float), root (float, hertz) and scale (StringName), for the tune that
## is made from its chart, lead_in (int, beats before the first bar),
## notes (an Array of dictionaries with time (float), lane (int, from 0),
## beat (float) and length (float, seconds it is held for, none for a
## tap), in order of time), holds (int, how many are held) and seconds (float, how long the
## song runs).
var songs: Array[Dictionary] = []


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := RhythmDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## Where the song with this id is in [member songs], or -1.
func song_index(id: StringName) -> int:
	for index in songs.size():
		if songs[index]["id"] == id:
			return index
	return -1


## Every song's id, in the order they are played.
func song_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for song in songs:
		ids.append(song["id"])
	return ids


## Stars for an accuracy from 0 to 1.
func stars_for(accuracy: float) -> int:
	if accuracy >= three_stars:
		return 3
	if accuracy >= two_stars:
		return 2
	return 1 if accuracy >= one_star else 0


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var timing := reader.object(data, "timing", "definitions", false)
	lanes = reader.whole(timing, "lanes", "timing", 2, MAX_LANES, lanes, false)
	perfect_window = reader.number(timing, "perfect", "timing", 0.005, 1.0, perfect_window, false)
	good_window = reader.number(timing, "good", "timing", 0.005, 1.0, good_window, false)
	miss_window = reader.number(timing, "miss", "timing", 0.005, 2.0, miss_window, false)
	if not (perfect_window <= good_window and good_window <= miss_window):
		reader.problem("timing", "perfect must not be more than good, nor good more than miss")
	var scoring := reader.object(data, "scoring", "definitions", false)
	perfect_points = reader.whole(scoring, "perfect", "scoring", 0, 100000, perfect_points, false)
	good_points = reader.whole(scoring, "good", "scoring", 0, 100000, good_points, false)
	hold_points = reader.whole(scoring, "hold", "scoring", 0, 100000, hold_points, false)
	combo_step = reader.whole(scoring, "combo_step", "scoring", 1, 1000, combo_step, false)
	most_multiplier = reader.whole(scoring, "most_multiplier", "scoring", 1, 99, 4, false)
	var stars := reader.object(data, "stars", "definitions", false)
	three_stars = reader.number(stars, "three", "stars", 0.0, 1.0, three_stars, false)
	two_stars = reader.number(stars, "two", "stars", 0.0, 1.0, two_stars, false)
	one_star = reader.number(stars, "one", "stars", 0.0, 1.0, one_star, false)
	if not (one_star <= two_stars and two_stars <= three_stars):
		reader.problem("stars", "one must not be more than two, nor two more than three")
	var listed := reader.list(data, "songs", "definitions")
	if listed.size() > MAX_SONGS:
		reader.problem("definitions", "songs must hold at most %d" % MAX_SONGS)
		return
	for index in listed.size():
		var where := "songs[%d]" % index
		_read_song(reader.entry(listed[index], where), where, reader)


func _read_song(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if song_index(id) >= 0:
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var bpm := reader.number(source, "bpm", where, 30.0, 300.0, 120.0)
	var lead_in := reader.whole(source, "lead_in", where, 0, 64, BEATS_A_BAR, false)
	var bars := reader.list(source, "bars", where)
	if bars.size() > MAX_BARS:
		reader.problem(where, "bars must hold at most %d" % MAX_BARS)
		return
	var beat := 60.0 / bpm
	var notes: Array[Dictionary] = []
	# The notes of the place before, while they can still be held on.
	var open: Array[Dictionary] = []
	var eighth := beat * BEATS_A_BAR / SLOTS
	for bar in bars.size():
		var spot := "%s.bars[%d]" % [where, bar]
		var written: Variant = bars[bar]
		if not (written is String) or (written as String).length() != SLOTS:
			reader.problem(spot, "a bar is written as %d letters" % SLOTS)
			open = []
			continue
		for slot in SLOTS:
			var letter: String = written[slot]
			if letter == HELD:
				if open.is_empty():
					reader.problem(spot, "a held place must follow its note")
				for note in open:
					note["length"] += eighth
				continue
			open = []
			var at := lead_in + bar * BEATS_A_BAR + slot * float(BEATS_A_BAR) / SLOTS
			for lane in _lanes_of(letter, spot, reader):
				var note := {"time": at * beat, "lane": lane, "beat": at, "length": 0.0}
				notes.append(note)
				open.append(note)
	if notes.is_empty() and not bars.is_empty():
		reader.problem(where, "a song needs at least one note")
	songs.append(
		{
			"id": id,
			"name": reader.text(source, "name", where),
			"bpm": bpm,
			"root": reader.number(source, "root", where, 40.0, 2000.0, 220.0, false),
			"scale": StringName(reader.choice(source, "scale", where, SCALES, "major", false)),
			"lead_in": lead_in,
			"notes": notes,
			"holds":
			notes.filter(func(note: Dictionary) -> bool: return note["length"] > 0.0).size(),
			"seconds": (lead_in + bars.size() * BEATS_A_BAR + 2) * beat,
		}
	)


## The lanes, from 0, that a letter of a bar strikes: none for a dot.
func _lanes_of(letter: String, where: String, reader: DefinitionReader) -> Array[int]:
	var struck: Array[int] = []
	if letter == ".":
		return struck
	var numbered: Array = CHORDS.get(letter, [])
	if numbered.is_empty() and letter.is_valid_int():
		numbered = [letter.to_int()]
	if numbered.is_empty():
		reader.problem(where, "unknown letter '%s'" % letter)
		return struck
	for number: int in numbered:
		if number < 1 or number > lanes:
			reader.problem(where, "'%s' names a lane there is not" % letter)
			return [] as Array[int]
		struck.append(number - 1)
	return struck
