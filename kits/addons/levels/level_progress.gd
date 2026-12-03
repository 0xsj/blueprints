class_name LevelProgress
extends RefCounted
## What a player keeps between the levels of a game that has them: the
## most stars won on each. A level is open once the one before it has been
## cleared, and the first always is. The contract is
## contracts/behavior/levels.md.

const MOST_STARS := 3

## Level ids in the order they are played.
var _ids: Array[StringName] = []
## Level id to the most stars won on it, for levels cleared at least once.
var _stars: Dictionary = {}


## Progress through the levels with these ids, none of them cleared.
static func create(ids: Array[StringName]) -> LevelProgress:
	var progress := LevelProgress.new()
	progress._ids = ids.duplicate()
	return progress


func level_count() -> int:
	return _ids.size()


## The most stars won on a level, 0 for one never cleared.
func stars(level_id: StringName) -> int:
	return _stars.get(level_id, 0)


func total_stars() -> int:
	var total := 0
	for id: StringName in _stars:
		total += _stars[id]
	return total


## The most stars there are to win.
func most_stars() -> int:
	return _ids.size() * MOST_STARS


## How many levels have been cleared.
func cleared() -> int:
	return _stars.size()


## Whether the level at [param index] can be played.
func is_open(index: int) -> bool:
	if index < 0 or index >= _ids.size():
		return false
	return index == 0 or stars(_ids[index - 1]) > 0


## The first level not yet cleared, or the last level when all are: where
## Continue goes.
func next_index() -> int:
	for index in _ids.size():
		if stars(_ids[index]) == 0:
			return index
	return maxi(_ids.size() - 1, 0)


## Notes a level cleared with this many stars. Returns true when that is
## more than it had. Fewer stars than before change nothing.
func record(level_id: StringName, won: int) -> bool:
	if not _ids.has(level_id) or won < 1:
		return false
	var better := mini(won, MOST_STARS) > stars(level_id)
	if better:
		_stars[level_id] = mini(won, MOST_STARS)
	return better


## The progress as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved := {}
	for id: StringName in _stars:
		saved[String(id)] = _stars[id]
	return {"stars": saved}


## Rebuilds progress from [method to_dictionary] output. Stars for a level
## the game no longer has are dropped, since levels come and go between
## versions. Anything else that does not fit is refused with
## [code]save_incompatible[/code] and every problem listed.
static func restore(ids: Array[StringName], data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var progress := LevelProgress.create(ids)
	var saved := reader.object(data, "stars", "save")
	for key: Variant in saved:
		var id := StringName(str(key))
		var won := reader.whole(saved, str(key), "save.stars", 1, MOST_STARS, 1)
		if ids.has(id):
			progress._stars[id] = won
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved progress cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(progress)
