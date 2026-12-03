class_name RhythmRun
extends RefCounted
## One go at one song: where in the song it has got to, which notes have
## been tapped and how well, and the score. It has no clock: it is told
## what time it is in the song, which the scene takes from the music when
## music is playing. Nothing in it is left to chance. The contract is
## contracts/behavior/beat-lanes.md.

## How a note went, or has not gone yet.
enum Mark { WAITING, PERFECT, GOOD, MISSED }

var content: RhythmDefinitions
var song: Dictionary
var song_index := 0
## Seconds into the song.
var time := 0.0
var score := 0
var combo := 0
var best_combo := 0
var perfects := 0
var goods := 0
var misses := 0
## Taps that were near no note.
var strays := 0
## Held notes kept down to their end, and let go too soon.
var holds_kept := 0
var holds_dropped := 0
var is_over := false
var events := EventLog.new(200)

## How each of the song's notes went, in their order.
var _marks: PackedInt32Array = PackedInt32Array()
## The first note that has not gone by yet.
var _next := 0
## The note being held in each lane that has one: lane to its place.
var _holds := {}
## How late the notes struck were, added up, for the average.
var _lateness := 0.0


## A go at the song at [param index] of the content's songs.
static func create(definitions: RhythmDefinitions, index: int) -> RhythmRun:
	var run := RhythmRun.new()
	run.content = definitions
	run.song_index = clampi(index, 0, maxi(definitions.songs.size() - 1, 0))
	run.song = definitions.songs[run.song_index]
	run._marks.resize((run.song["notes"] as Array).size())
	return run


func note_count() -> int:
	return _marks.size()


## How a note went, by its place in the song.
func mark(index: int) -> Mark:
	return _marks[index] if index >= 0 and index < _marks.size() else Mark.WAITING


## What points are multiplied by now: one more for every so many notes in
## a row, up to the most.
func multiplier() -> int:
	return mini(1 + combo / content.combo_step, content.most_multiplier)


## How well the notes gone by were struck, from 0 to 1: a perfect counts
## whole and a good half. 1 before any has gone by.
func accuracy() -> float:
	var judged := perfects + goods + misses
	return 1.0 if judged == 0 else (perfects + goods * 0.5) / judged


## How late the notes struck so far were on average, in seconds; early
## when less than none, and none before any is struck.
func mean_lateness() -> float:
	var struck := perfects + goods
	return 0.0 if struck == 0 else _lateness / struck


## Whether a note is being held in this lane now.
func is_held(lane: int) -> bool:
	return _holds.has(lane)


## The notes being held now, each with index (int), lane (int) and end
## (float, the time it is held to), for drawing.
func holding() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for lane: int in _holds:
		found.append({"index": _holds[lane], "lane": lane, "end": _end_of(_holds[lane])})
	return found


## How far through the song it is, from 0 to 1.
func progress() -> float:
	return clampf(time / maxf(float(song["seconds"]), 0.001), 0.0, 1.0)


## Stars for the go as it stands: none until the song is over.
func stars() -> int:
	return content.stars_for(accuracy()) if is_over else 0


## The notes still to be struck whose time is from [param from] to
## [param to] seconds into the song, each with index (int, its place),
## time, lane and length, for drawing.
func waiting(from: float, to: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var notes: Array = song["notes"]
	for index in range(_next, notes.size()):
		var note: Dictionary = notes[index]
		if note["time"] > to:
			break
		if note["time"] >= from and _marks[index] == Mark.WAITING:
			(
				found
				. append(
					{
						"index": index,
						"time": note["time"],
						"lane": note["lane"],
						"length": note["length"],
					}
				)
			)
	return found


## Moves the song on to this many seconds in. Time only goes forwards;
## an earlier time, or one that is not a number, changes nothing. Notes
## left too late are missed, and at the song's end the go is over.
func advance_to(seconds: float) -> void:
	if is_over or not is_finite(seconds) or seconds <= time:
		return
	time = seconds
	var notes: Array = song["notes"]
	while _next < notes.size() and float(notes[_next]["time"]) + content.miss_window < time:
		if _marks[_next] == Mark.WAITING:
			_marks[_next] = Mark.MISSED
			misses += 1
			combo = 0
			events.add({"kind": &"missed", "note": _next, "lane": notes[_next]["lane"]})
		_next += 1
	for lane: int in _holds.keys():
		if time >= _end_of(_holds[lane]):
			_end_hold(lane, true)
	if time >= float(song["seconds"]):
		is_over = true
		events.add({"kind": &"over", "score": score, "stars": stars()})


## Taps a lane, counted from 0, at the time the song has got to, or as
## though it had come [param early] seconds sooner, for a player whose
## taps are known to arrive late. The earliest note of that lane still
## waiting and within the good window is struck: perfect or good by how
## near it is. A note with a length is then held. On success the value
## has mark (a Mark), note (int) and offset (float, seconds late, or
## early when less than none). Fails with [code]over[/code],
## [code]bad_lane[/code], or [code]no_note[/code] when nothing is near,
## which breaks the run of notes.
func tap(lane: int, early: float = 0.0) -> Outcome:
	if is_over:
		return Outcome.failure(&"over", "The song is over.")
	if lane < 0 or lane >= content.lanes:
		return Outcome.failure(&"bad_lane", "There is no such lane.")
	# A finger that comes down again had come up.
	release(lane)
	var at := time - (early if is_finite(early) else 0.0)
	var notes: Array = song["notes"]
	for index in range(_next, notes.size()):
		var note: Dictionary = notes[index]
		var offset := at - float(note["time"])
		if offset < -content.good_window:
			break
		if note["lane"] != lane or _marks[index] != Mark.WAITING:
			continue
		if absf(offset) > content.good_window:
			continue
		var struck := Mark.PERFECT if absf(offset) <= content.perfect_window else Mark.GOOD
		_marks[index] = struck
		var points := content.perfect_points if struck == Mark.PERFECT else content.good_points
		score += points * multiplier()
		combo += 1
		best_combo = maxi(best_combo, combo)
		_lateness += offset
		if struck == Mark.PERFECT:
			perfects += 1
		else:
			goods += 1
		if note["length"] > 0.0:
			_holds[lane] = index
		events.add({"kind": &"struck", "note": index, "lane": lane, "mark": struck})
		return Outcome.success({"mark": struck, "note": index, "offset": offset})
	strays += 1
	combo = 0
	events.add({"kind": &"stray", "lane": lane})
	return Outcome.failure(&"no_note", "There is no note there to strike.")


## Lets go of a lane. A note held there is kept if its end is within the
## good window, and dropped if not, which breaks the run of notes.
## Returns whether a note was being held.
func release(lane: int) -> bool:
	if is_over or not _holds.has(lane):
		return false
	_end_hold(lane, time >= _end_of(_holds[lane]) - content.good_window)
	return true


func _end_of(index: int) -> float:
	var note: Dictionary = song["notes"][index]
	return float(note["time"]) + float(note["length"])


func _end_hold(lane: int, kept: bool) -> void:
	var index: int = _holds[lane]
	_holds.erase(lane)
	if kept:
		holds_kept += 1
		score += content.hold_points * multiplier()
		events.add({"kind": &"held", "note": index, "lane": lane})
	else:
		holds_dropped += 1
		combo = 0
		events.add({"kind": &"dropped", "note": index, "lane": lane})
