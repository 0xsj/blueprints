class_name ModifierSet
extends RefCounted
## Changes to named numbers, each remembered with where it came from: an
## upgrade, a hero's power, a passing event, a difficulty setting.
##
## A game keeps its base numbers in data and asks this set what a number is
## worth right now. Removing a source takes all of its changes away again.
## The contract is contracts/behavior/modifiers.md.

## ADD adds a flat amount. SCALE adds a fraction of the total, so 0.2 means
## "20% more"; several SCALE changes add up before being applied. MULTIPLY
## multiplies the result, so each one compounds.
enum Op { ADD, SCALE, MULTIPLY }

const OP_NAMES: Array[String] = ["add", "scale", "multiply"]
const MAX_MODIFIERS := 512
const INVALID := &"invalid_modifier"

var _entries: Array[Dictionary] = []
var _limits: Dictionary = {}


## Adds one change. With [param ticks] above zero it expires after that many
## calls to [method advance]; zero means it stays until its source is removed.
## Returns false, adding nothing, for an empty source or stat, a non-finite
## value, a negative multiplier, negative ticks, or a full set.
func add(source: StringName, stat: StringName, op: Op, value: float, ticks: int = 0) -> bool:
	if source == &"" or stat == &"" or not is_finite(value) or ticks < 0:
		return false
	if op < 0 or op >= OP_NAMES.size() or (op == Op.MULTIPLY and value < 0.0):
		return false
	if _entries.size() >= MAX_MODIFIERS:
		return false
	_entries.append({"source": source, "stat": stat, "op": op, "value": value, "ticks": ticks})
	return true


## Adds several changes described as data, each a dictionary with stat, op
## ("add", "scale" or "multiply"), value and optionally ticks. Either all are
## added or none: one bad description fails the whole call.
func add_all(source: StringName, descriptions: Array) -> Outcome:
	var checked: Array[Dictionary] = []
	for index in descriptions.size():
		var entry: Variant = _admit(source, descriptions[index])
		if entry == null:
			return Outcome.failure(
				INVALID, "Modifier %d for '%s' cannot be used." % [index, source], {"index": index}
			)
		checked.append(entry)
	if _entries.size() + checked.size() > MAX_MODIFIERS:
		return Outcome.failure(INVALID, "Too many modifiers.")
	_entries.append_array(checked)
	return Outcome.success(checked.size())


## Removes every change from a source and returns how many there were.
func remove_source(source: StringName) -> int:
	var before := _entries.size()
	_entries = _entries.filter(func(entry: Dictionary) -> bool: return entry["source"] != source)
	return before - _entries.size()


func has_source(source: StringName) -> bool:
	return _entries.any(func(entry: Dictionary) -> bool: return entry["source"] == source)


## Every source with at least one change, in the order first added.
func sources() -> Array[StringName]:
	var found: Array[StringName] = []
	for entry in _entries:
		if not found.has(entry["source"]):
			found.append(entry["source"])
	return found


func count() -> int:
	return _entries.size()


## Keeps a stat's final value between two bounds, whatever is applied to it.
## Bounds in the wrong order are swapped; non-finite bounds are ignored.
func set_limit(stat: StringName, lowest: float, highest: float) -> void:
	if is_finite(lowest) and is_finite(highest):
		_limits[stat] = Vector2(minf(lowest, highest), maxf(lowest, highest))


## What a stat is worth now: (base + adds) × (1 + scales) × multipliers, then
## held inside its limit if it has one. The scale factor never goes below
## zero. The order changes were added in makes no difference. A non-finite
## base is returned unchanged.
func value_of(stat: StringName, base: float) -> float:
	return breakdown(stat, base)["total"]


## How [method value_of] reached its answer, for showing to a player: base,
## added, scale, multiplier, total, and parts, the changes that applied.
func breakdown(stat: StringName, base: float) -> Dictionary:
	var added := 0.0
	var scale := 0.0
	var multiplier := 1.0
	var parts: Array[Dictionary] = []
	for entry in _entries:
		if entry["stat"] != stat:
			continue
		parts.append(entry.duplicate())
		match entry["op"]:
			Op.ADD:
				added += entry["value"]
			Op.SCALE:
				scale += entry["value"]
			Op.MULTIPLY:
				multiplier *= entry["value"]
	var total := base
	if is_finite(base):
		total = (base + added) * maxf(1.0 + scale, 0.0) * multiplier
		if _limits.has(stat):
			var limit: Vector2 = _limits[stat]
			total = clampf(total, limit.x, limit.y)
	return {
		"base": base,
		"added": added,
		"scale": scale,
		"multiplier": multiplier,
		"total": total,
		"parts": parts,
	}


## Moves time on by [param ticks]. Timed changes that run out are removed.
## Returns the sources that have nothing left because of it.
func advance(ticks: int = 1) -> Array[StringName]:
	var ended: Array[StringName] = []
	if ticks <= 0:
		return ended
	var touched: Array[StringName] = []
	var kept: Array[Dictionary] = []
	for entry in _entries:
		if entry["ticks"] == 0:
			kept.append(entry)
			continue
		entry["ticks"] -= ticks
		if entry["ticks"] > 0:
			kept.append(entry)
		elif not touched.has(entry["source"]):
			touched.append(entry["source"])
	_entries = kept
	for source in touched:
		if not has_source(source):
			ended.append(source)
	return ended


## Every change as JSON values, for saving. Limits are not included; they
## belong to the game's setup, not to its progress.
func to_array() -> Array:
	var saved := []
	for entry in _entries:
		(
			saved
			. append(
				{
					"source": String(entry["source"]),
					"stat": String(entry["stat"]),
					"op": OP_NAMES[entry["op"]],
					"value": entry["value"],
					"ticks": entry["ticks"],
				}
			)
		)
	return saved


## Replaces every change with saved ones. Returns false, changing nothing,
## when any saved change cannot be used.
func restore(saved: Array) -> bool:
	if saved.size() > MAX_MODIFIERS:
		return false
	var checked: Array[Dictionary] = []
	for item: Variant in saved:
		var source: Variant = item.get("source") if item is Dictionary else null
		var entry: Variant = _admit(StringName(source), item) if source is String else null
		if entry == null:
			return false
		checked.append(entry)
	_entries = checked
	return true


## A stored entry for a described change, or null when it cannot be used.
func _admit(source: StringName, description: Variant) -> Variant:
	if source == &"" or not (description is Dictionary):
		return null
	var stat: Variant = description.get("stat")
	var op := OP_NAMES.find(description.get("op", ""))
	var value: Variant = description.get("value")
	var ticks: Variant = description.get("ticks", 0)
	var value_ok: bool = (value is float or value is int) and is_finite(value)
	var ticks_ok: bool = (
		(ticks is int or (ticks is float and is_finite(ticks) and ticks == floorf(ticks)))
		and ticks >= 0
	)
	if not (stat is String or stat is StringName) or String(stat).is_empty():
		return null
	if op < 0 or not value_ok or not ticks_ok or (op == Op.MULTIPLY and value < 0.0):
		return null
	return {
		"source": source,
		"stat": StringName(stat),
		"op": op,
		"value": float(value),
		"ticks": int(ticks),
	}
