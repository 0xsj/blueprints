class_name RealmJournal
extends RefCounted
## Which quests a hero has taken, how far along each is, and which are
## done. A quest is taken from its giver, each of its steps is counted as
## the world reports what the hero did, and it is handed in to its giver
## when every step is complete. It has no chance in it.

var content: RealmDefinitions
## Quest id to how far each of its steps has got, in the steps' order.
var active: Dictionary = {}
## Quest id to true, for those handed in.
var done: Dictionary = {}


static func create(definitions: RealmDefinitions) -> RealmJournal:
	var journal := RealmJournal.new()
	journal.content = definitions
	return journal


## The quests in hand, in the order the content has them.
func active_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in content.quest_ids:
		if active.has(id):
			ids.append(id)
	return ids


## The quest a hero is following: the first in hand.
func tracked() -> StringName:
	var ids := active_ids()
	return ids[0] if not ids.is_empty() else &""


func is_done(id: StringName) -> bool:
	return done.has(id)


func all_done() -> bool:
	return done.size() >= content.quest_ids.size()


## Whether a quest can be taken now: not taken or done, and what it needs
## done.
func is_open(id: StringName) -> bool:
	var quest := content.quest(id)
	if quest.is_empty() or active.has(id) or done.has(id):
		return false
	return quest["needs"] == &"" or done.has(quest["needs"])


## The first quest this person has to give now, or none.
func offered_by(npc: StringName) -> StringName:
	for id in content.quest_ids:
		if content.quest(id)["giver"] == npc and is_open(id):
			return id
	return &""


## Takes a quest. Returns false when it cannot be taken.
func take(id: StringName) -> bool:
	if not is_open(id):
		return false
	var progress: Array[int] = []
	progress.resize((content.quest(id)["steps"] as Array).size())
	progress.fill(0)
	active[id] = progress
	return true


## How far a step of a quest in hand has got.
func progress(id: StringName, step: int) -> int:
	var held: Array = active.get(id, [])
	return held[step] if step >= 0 and step < held.size() else 0


## The first step of a quest in hand that is not complete, or -1 when all
## are, or the quest is not in hand.
func next_step(id: StringName) -> int:
	if not active.has(id):
		return -1
	var steps: Array = content.quest(id)["steps"]
	for index in steps.size():
		if int(active[id][index]) < int(steps[index]["count"]):
			return index
	return -1


func is_complete(id: StringName) -> bool:
	return active.has(id) and next_step(id) < 0


## The first quest in hand that is complete and was given by this person.
func ready_for(npc: StringName) -> StringName:
	for id in active_ids():
		if content.quest(id)["giver"] == npc and is_complete(id):
			return id
	return &""


## Counts something the hero did towards every step in hand that it
## answers: a kill of an enemy, a material gathered, a person spoken to
## or a place come to. Returns the quests that moved on.
func note(kind: StringName, target: StringName, amount: int = 1) -> Array[StringName]:
	var moved: Array[StringName] = []
	for id in active_ids():
		var steps: Array = content.quest(id)["steps"]
		for index in steps.size():
			var step: Dictionary = steps[index]
			if step["kind"] != kind or step["target"] != target:
				continue
			var before: int = active[id][index]
			active[id][index] = mini(before + maxi(amount, 0), step["count"])
			if active[id][index] != before and not moved.has(id):
				moved.append(id)
	return moved


## Hands a complete quest in. Returns false when it is not complete.
func hand_in(id: StringName) -> bool:
	if not is_complete(id):
		return false
	active.erase(id)
	done[id] = true
	return true


## The journal as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var in_hand := {}
	for id in active_ids():
		in_hand[String(id)] = (active[id] as Array).duplicate()
	var finished: Array = []
	for id in content.quest_ids:
		if done.has(id):
			finished.append(String(id))
	return {"active": in_hand, "done": finished}


## Takes back what [method to_dictionary] gave, noting problems with the
## reader. A quest the game no longer has is dropped; progress that does
## not fit its quest is a problem.
func restore(data: Dictionary, reader: DefinitionReader, where: String = "save") -> void:
	active.clear()
	done.clear()
	for named: Variant in reader.list(data, "done", where, true, true):
		if named is String and content.quests.has(StringName(named)):
			done[StringName(named)] = true
	var in_hand := reader.object(data, "active", where)
	for key: Variant in in_hand:
		var id := StringName(str(key))
		if not content.quests.has(id) or done.has(id):
			continue
		var steps: Array = content.quest(id)["steps"]
		var held: Variant = in_hand[key]
		if not (held is Array) or (held as Array).size() != steps.size():
			reader.problem("%s.active.%s" % [where, key], "does not fit its quest")
			continue
		var progress: Array[int] = []
		for index in steps.size():
			var got: Variant = held[index]
			var whole: bool = (got is float or got is int) and got >= 0 and got == floorf(got)
			if not whole:
				reader.problem("%s.active.%s" % [where, key], "does not fit its quest")
				progress.clear()
				break
			progress.append(mini(int(got), steps[index]["count"]))
		if progress.size() == steps.size():
			active[id] = progress
