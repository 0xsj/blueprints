class_name GearBag
extends RefCounted
## What somebody wears and carries: one thing to a slot, and a bag that
## holds only so many. It has no chance in it. The contract is
## contracts/behavior/gear.md.

var table: GearTable
## How many things the bag holds.
var capacity := 12
## Slot to the thing worn there; a slot with nothing has no entry.
var worn: Dictionary = {}
var held: Array[Dictionary] = []


static func create(gear: GearTable, holds: int) -> GearBag:
	var bag := GearBag.new()
	bag.table = gear
	bag.capacity = maxi(holds, 1)
	return bag


## What everything worn adds to a stat.
func total(stat: StringName) -> float:
	var sum := 0.0
	for slot: StringName in worn:
		sum += float((worn[slot]["stats"] as Dictionary).get(stat, 0))
	return sum


func is_full() -> bool:
	return held.size() >= capacity


## Puts a thing in the bag. Returns false when there is no room.
func take(item: Dictionary) -> bool:
	if is_full():
		return false
	held.append(item)
	return true


## How much better or worse a thing in the bag is than what is worn in
## its slot, by GearItems.score.
func compare(index: int) -> float:
	if index < 0 or index >= held.size():
		return 0.0
	var item := held[index]
	var on: Dictionary = worn.get(item["slot"], {})
	return GearItems.score(item) - (GearItems.score(on) if not on.is_empty() else 0.0)


## Wears a thing from the bag; what was worn there goes into the bag in
## its place. Fails with [code]no_item[/code].
func equip(index: int) -> Outcome:
	if index < 0 or index >= held.size():
		return Outcome.failure(&"no_item", "There is nothing there.")
	var item := held[index]
	var slot: StringName = item["slot"]
	if worn.has(slot):
		held[index] = worn[slot]
	else:
		held.remove_at(index)
	worn[slot] = item
	return Outcome.success(item)


## Takes a thing out of the bag to be sold, and returns the gold it is
## worth; whoever owns the bag keeps the gold. Fails with
## [code]no_item[/code].
func sell(index: int) -> Outcome:
	if index < 0 or index >= held.size():
		return Outcome.failure(&"no_item", "There is nothing there.")
	var paid := GearItems.worth(table, held[index])
	held.remove_at(index)
	return Outcome.success(paid)


## What is worn and carried as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var wearing := {}
	for slot: StringName in worn:
		wearing[String(slot)] = GearItems.to_saved(worn[slot])
	return {"worn": wearing, "bag": held.map(GearItems.to_saved)}


## Takes back what [method to_dictionary] gave, from the `worn` and `bag`
## of [param data], noting every problem with the reader it is handed: a
## thing the game does not have, one worn in the wrong slot, or more than
## the bag holds.
func restore(data: Dictionary, reader: DefinitionReader, where: String = "save") -> void:
	worn.clear()
	held.clear()
	var wearing := reader.object(data, "worn", where)
	for key: Variant in wearing:
		var slot := StringName(str(key))
		var spot := "%s.worn.%s" % [where, key]
		var item := GearItems.from_saved(table, wearing[key], spot, reader)
		if item.is_empty():
			continue
		if item["slot"] != slot:
			reader.problem(spot, "is worn in the wrong place")
			continue
		worn[slot] = item
	var carried := reader.list(data, "bag", where, true, true)
	if carried.size() > capacity:
		reader.problem("%s.bag" % where, "holds more than the bag can")
	for index in carried.size():
		var item := GearItems.from_saved(
			table, carried[index], "%s.bag[%d]" % [where, index], reader
		)
		if not item.is_empty():
			held.append(item)
