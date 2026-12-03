class_name Tally
extends RefCounted
## Counts how many times each kind of thing has happened: what a view has
## shown, what a test wants to see fired. It keeps numbers only and takes
## part in no rule. The contract is contracts/behavior/kernel.md.

var _counts := {}


## Counts one more of a kind and returns how many that makes. An empty kind
## is not counted and returns 0.
func note(kind: StringName) -> int:
	if kind == &"":
		return 0
	_counts[kind] = count(kind) + 1
	return _counts[kind]


## How many of a kind have been counted.
func count(kind: StringName) -> int:
	return _counts.get(kind, 0)


## How many have been counted of every kind together.
func total() -> int:
	var sum := 0
	for kind: StringName in _counts:
		sum += _counts[kind]
	return sum


## The kinds counted so far, in the order each was first counted.
func kinds() -> Array[StringName]:
	var found: Array[StringName] = []
	found.assign(_counts.keys())
	return found


## Forgets everything.
func clear() -> void:
	_counts.clear()
