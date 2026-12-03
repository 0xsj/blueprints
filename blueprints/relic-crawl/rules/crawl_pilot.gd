class_name CrawlPilot
extends RefCounted
## Plays a floor by itself, for tests, captures and `make balance`: it
## goes for the nearest enemy, strikes, uses its skills when they are
## worth it, steps back from a heavy blow it can see coming, drinks when
## it is low, picks up what falls and takes the way down. Between floors
## it wears whatever is better and sells the rest. It is not a good
## player, only a steady one; it has no chance in it.

## It drinks below this share of its life.
const _DRINK_BELOW := 0.4
## A blow shown for at least this long is one it steps back from.
const _HEAVY := 0.6
const _MOST_TICKS := CrawlRun.TICKS_PER_SECOND * 60 * 12


## Plays [param run] until it is over, or for twelve minutes of its time.
func play(run: CrawlRun) -> void:
	for count in _MOST_TICKS:
		if run.is_over():
			return
		act(run)
		run.step()


## Decides what to do this tick, and tells the run.
func act(run: CrawlRun) -> void:
	var content := run.content
	if run.life < run.hero.max_life() * _DRINK_BELOW:
		run.drink()
	var target := _nearest(run, true)
	var threat := _threat(run)
	if not threat.is_empty():
		run.hold_attack(false)
		run.steer((run.at - threat["at"]).normalized())
		return
	var reach: float = content.hero["reach"]
	if not target.is_empty():
		var away: float = target["at"].distance_to(run.at)
		var near := away <= reach * 0.85 + float(content.enemy(target["kind"])["radius"])
		run.hold_attack(away <= reach + 2.0)
		_use_skills(run, target, away)
		var to := run.layout.toward(run.at, target["at"], content.hero["radius"])
		run.steer(Vector2.ZERO if near else (to - run.at).normalized())
		return
	run.hold_attack(false)
	var goal := _goal(run)
	var way := run.layout.toward(run.at, goal, content.hero["radius"]) - run.at
	run.steer(way.normalized() if way.length() > 0.2 else Vector2.ZERO)


## Between floors: wears what is better than what is worn, and sells
## everything else in the bag.
func manage(hero: CrawlHero) -> void:
	var index := 0
	while index < hero.bag.size():
		if hero.compare(index) > 0.0:
			hero.equip(index)
			index = 0
		else:
			index += 1
	while not hero.bag.is_empty():
		hero.sell(0)


func _nearest(run: CrawlRun, awake: bool) -> Dictionary:
	var found := {}
	var least := INF
	for enemy in run.enemies:
		if (enemy["state"] != &"asleep") != awake:
			continue
		var away: float = enemy["at"].distance_squared_to(run.at)
		if away < least:
			least = away
			found = enemy
	return found


## An enemy winding up a heavy blow that would land where the hero is.
func _threat(run: CrawlRun) -> Dictionary:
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


func _use_skills(run: CrawlRun, target: Dictionary, away: float) -> void:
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
			if run.facing.dot(way) > 0.95 and run.layout.is_clear(run.at, target["at"]):
				run.use_skill(index)


## Where to go when nothing is awake: a thing on the ground worth having,
## the next enemy asleep, or the way down.
func _goal(run: CrawlRun) -> Vector2:
	var least := INF
	var goal := run.at
	for drop in run.drops:
		if int(drop["gold"]) == 0 and run.hero.bag_is_full():
			continue
		var away: float = drop["at"].distance_squared_to(run.at)
		if away < least:
			least = away
			goal = drop["at"]
	if least < INF:
		return goal
	var asleep := _nearest(run, false)
	if not asleep.is_empty():
		return asleep["at"]
	return run.stairs if run.stairs_open else run.at
