class_name EventLog
extends RefCounted
## The most recent things that happened in a game, for a feed on screen and
## for reacting to what has just happened. It keeps a fixed number of
## entries and counts every one it was ever given, so a caller can ask for
## what was added since a moment it noted. The contract is
## contracts/behavior/kernel.md.

const DEFAULT_KEEP := 40
const MAX_KEEP := 1000

## How many entries have ever been added. Note it before doing something,
## then pass it to [method since] to get what that something reported.
var total: int:
	get:
		return _total

var _keep: int
var _entries: Array[Dictionary] = []
var _total := 0


## [param keep] is how many entries are held, from 1 to MAX_KEEP; anything
## else gives DEFAULT_KEEP.
func _init(keep: int = DEFAULT_KEEP) -> void:
	_keep = keep if keep >= 1 and keep <= MAX_KEEP else DEFAULT_KEEP


## Adds an entry, dropping the oldest when there are too many. The entry is
## copied, so changing the dictionary afterwards changes nothing here.
func add(entry: Dictionary) -> void:
	_entries.append(entry.duplicate(true))
	_total += 1
	while _entries.size() > _keep:
		_entries.pop_front()


## The entries held, oldest first. A copy: changing it changes nothing here.
func recent() -> Array[Dictionary]:
	return _entries.duplicate(true)


## The entries added since [member total] was [param total_before], oldest
## first, as far as they are still held. Nothing for a count from the future.
func since(total_before: int) -> Array[Dictionary]:
	var added := clampi(_total - total_before, 0, _entries.size())
	return _entries.slice(_entries.size() - added).duplicate(true)


## Forgets every entry. The count of entries ever added is kept, so a count
## noted earlier still means what it meant.
func clear() -> void:
	_entries.clear()
