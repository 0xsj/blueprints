class_name PushSolver
extends RefCounted
## Finds the fewest moves that solve a level, by trying every board that
## can be reached, nearest first. It is what proves a level can be solved
## and what its par is measured against. It uses PushBoard's own
## [method PushBoard.advance], so it plays by the game's rules.

## The most boards looked at before giving up, unless told otherwise.
const MOST_BOARDS := 400000
const _LETTERS: Array[String] = ["U", "D", "L", "R"]


## Solves a level from [param from], or from its start when that is empty.
## On success the value has moves (String, the steps in the letters of
## PushDefinitions.STEPS, as few as can be) and searched (int, how many
## boards were looked at). Fails with [code]unsolvable[/code] when every
## board that can be reached has been tried, and with
## [code]too_many[/code] when more than [param most] would have to be.
static func solve(
	level: Dictionary, from: PackedInt32Array = PackedInt32Array(), most: int = MOST_BOARDS
) -> Outcome:
	var first := PushBoard.start_state(level) if from.is_empty() else from
	if PushBoard.solved(level, first):
		return Outcome.success({"moves": "", "searched": 1})
	var steps: Array[Vector2i] = []
	for letter in _LETTERS:
		steps.append(PushDefinitions.STEPS[letter])
	# Each board seen, by its key, to the key it was reached from and the
	# step that reached it.
	var seen := {PushBoard.key(first): [-1, -1]}
	var waiting: Array[PackedInt32Array] = [first]
	var at := 0
	while at < waiting.size():
		var now := waiting[at]
		at += 1
		var now_key := PushBoard.key(now)
		for step in steps.size():
			var after := PushBoard.advance(level, now, steps[step])
			if after.is_empty():
				continue
			var after_key := PushBoard.key(after)
			if seen.has(after_key):
				continue
			seen[after_key] = [now_key, step]
			if PushBoard.solved(level, after):
				return Outcome.success({"moves": _path(seen, after_key), "searched": seen.size()})
			if seen.size() > most:
				return Outcome.failure(&"too_many", "Too many boards to try.", {"searched": most})
			waiting.append(after)
	return Outcome.failure(&"unsolvable", "No moves solve it.", {"searched": seen.size()})


## Plays written moves on a board until one is refused or they run out,
## and returns how many were taken.
static func play(board: PushBoard, moves: String) -> int:
	var taken := 0
	for letter in moves:
		if not PushDefinitions.STEPS.has(letter):
			break
		if board.move(PushDefinitions.STEPS[letter]).is_failure():
			break
		taken += 1
	return taken


static func _path(seen: Dictionary, last: int) -> String:
	var letters := PackedStringArray()
	var at := last
	while seen[at][1] >= 0:
		letters.append(_LETTERS[seen[at][1]])
		at = seen[at][0]
	letters.reverse()
	return "".join(letters)
