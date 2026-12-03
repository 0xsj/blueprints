class_name RealmPilot
extends RefCounted
## Walks the island by itself, for tests, captures and `make balance`: it
## goes where its quest sends it, fights what wakes, speaks to who it is
## sent to, gathers what it is asked for, and wears whatever is better.
## It goes home for potions before a fight when it has none, and gets up
## again when it falls. It has no chance in it.

const _DRINK_BELOW := 0.4
const _HEAVY := 0.6
## Below this share of its life, with nothing to drink, it backs off.
const _FLEE_BELOW := 0.25


## Plays until every quest is done, or for this many seconds of the
## island's time. Returns whether every quest was done.
func play(run: RealmRun, most_seconds: float = 2400.0) -> bool:
	for count in int(most_seconds * RealmRun.TICKS_PER_SECOND):
		if run.hero.journal.all_done():
			return true
		act(run)
		run.step()
	return run.hero.journal.all_done()


## Decides what to do this tick, and tells the run.
func act(run: RealmRun) -> void:
	if run.is_dead:
		run.revive()
		return
	manage(run.hero)
	var content := run.content
	if run.life < run.hero.max_life() * _DRINK_BELOW:
		run.drink()
	var target := _nearest_awake(run)
	var threat := _threat(run)
	if not threat.is_empty():
		run.hold_attack(false)
		run.steer((run.at - threat["at"]).normalized())
		return
	if not target.is_empty():
		if run.life < run.hero.max_life() * _FLEE_BELOW and run.hero.potions <= 0:
			run.hold_attack(false)
			var home: Vector2 = content.place(content.start)["at"]
			run.steer((home - run.at).normalized())
			return
		var reach: float = content.hero["reach"]
		var away: float = target["at"].distance_to(run.at)
		var near := away <= reach * 0.85 + float(content.enemy(target["kind"])["radius"])
		run.hold_attack(away <= reach + 2.0)
		_use_skills(run, target, away)
		run.steer(Vector2.ZERO if near else (target["at"] - run.at).normalized())
		return
	run.hold_attack(false)
	if run.life < run.hero.max_life() * 0.7 and run.in_fight() == false and _near_trouble(run):
		# Catch its breath before walking into the next camp.
		run.steer(Vector2.ZERO)
		return
	var goal := _goal(run)
	if run.hero.potions <= 0 and (goal.get("step", {}) as Dictionary).get("kind", &"") == &"kill":
		# Nothing to drink and a fight ahead: home first, where potions are.
		goal = {"at": content.place(content.start)["at"], "step": {}, "npc": &""}
	if goal.is_empty():
		run.steer(Vector2.ZERO)
		return
	var near := run.nearby()
	if not near.is_empty() and _wants(goal, near):
		run.steer(Vector2.ZERO)
		run.interact()
		return
	var way: Vector2 = goal["at"] - run.at
	run.steer(way.normalized() if way.length() > 0.6 else Vector2.ZERO)


## Wears what is better than what is worn, and sells everything else.
func manage(hero: RealmHero) -> void:
	var index := 0
	while index < hero.gear.held.size():
		if hero.gear.compare(index) > 0.0:
			hero.gear.equip(index)
			index = 0
		else:
			index += 1
	while not hero.gear.held.is_empty():
		hero.sell(0)


func _nearest_awake(run: RealmRun) -> Dictionary:
	var found := {}
	var least := INF
	for enemy in run.enemies:
		if enemy["state"] == &"asleep" or enemy["state"] == &"going_home":
			continue
		var away: float = enemy["at"].distance_squared_to(run.at)
		if away < least:
			least = away
			found = enemy
	return found


func _threat(run: RealmRun) -> Dictionary:
	for enemy in run.enemies:
		if enemy["state"] != &"winding" or enemy["shoots"]:
			continue
		var made := run.content.enemy(enemy["kind"])
		if float(made["windup"]) < _HEAVY:
			continue
		var near: float = float(made["reach"]) + float(run.content.hero["radius"]) + 0.6
		if enemy["at"].distance_to(run.at) <= near:
			return enemy
	return {}


func _near_trouble(run: RealmRun) -> bool:
	for enemy in run.enemies:
		if enemy["at"].distance_to(run.at) < 22.0:
			return true
	return false


func _use_skills(run: RealmRun, target: Dictionary, away: float) -> void:
	for index in run.content.skills.size():
		if run.skill_wait(index) > 0.0:
			continue
		var skill := run.content.skills[index]
		if skill["kind"] == &"around":
			var within := 0
			for enemy in run.enemies:
				if enemy["at"].distance_to(run.at) <= float(skill["reach"]):
					within += 2 if enemy["boss"] else 1
			if within >= 2:
				run.use_skill(index)
		elif away > 4.0 and away <= float(skill["distance"]) + 1.0:
			var way: Vector2 = (target["at"] - run.at).normalized()
			if run.facing.dot(way) > 0.95:
				run.use_skill(index)


## Where to go: a thing on the ground, else where the quest sends it.
func _goal(run: RealmRun) -> Dictionary:
	for drop in run.drops:
		if drop["at"].distance_to(run.at) < 12.0:
			if int(drop["gold"]) > 0 or not run.hero.gear.is_full():
				return {"at": drop["at"], "step": {}, "npc": &""}
	return run.objective()


## Whether what is near is what the goal asks to be spoken to or gathered.
func _wants(goal: Dictionary, near: Dictionary) -> bool:
	var step: Dictionary = goal.get("step", {})
	if near["kind"] == &"npc":
		if goal.get("npc", &"") == near["id"]:
			return true
		return step.get("kind", &"") == &"talk" and step["target"] == near["id"]
	return step.get("kind", &"") == &"gather" and step["target"] == near["what"]
