class_name DungeonLeader
extends RefCounted
## A simple party leader: what it would do next in a run. It is for tests,
## captures and checking balance, and is a fair first opponent for a
## player's own judgement. The contract is contracts/behavior/dungeon-run.md.

## It waits for everyone to be this healthy before starting a fight.
const READY_HEALTH := 0.85
## It heals the party when anyone is below the first share of their health,
## or the party as a whole is below the second.
const HEAL_ONE_BELOW := 0.4
const HEAL_ALL_BELOW := 0.65
## A hero raises their shield below this share of their health.
const SHIELD_BELOW := 0.6


## What to do next, as a dictionary with do: &"focus" (with enemy),
## &"ability" (with hero), &"pull" (with pack) or &"advance". Empty when
## the thing to do is wait. [param pull_size] is how many packs it is
## willing to fight at once.
static func suggest(run: DungeonRun, pull_size: int = 1) -> Dictionary:
	if run.phase != DungeonRun.Phase.PLAYING:
		return {}
	if run.in_combat():
		var fighting := _in_combat(run)
		if not fighting.is_empty():
			return fighting
		if _packs_fighting(run) < pull_size and _lowest_health(run) >= READY_HEALTH:
			return _next_pull(run)
		return {}
	if _lowest_health(run) < READY_HEALTH:
		return {}
	var pulling := _next_pull(run)
	if not pulling.is_empty():
		return pulling
	if run.section < run.section_count() - 1:
		return {"do": &"advance"}
	return {}


## Does what [method suggest] says. Succeeds with nothing done when the
## thing to do is wait.
static func play(run: DungeonRun, pull_size: int = 1) -> Outcome:
	var action := suggest(run, pull_size)
	match action.get("do", &""):
		&"focus":
			return run.set_focus(action["enemy"])
		&"ability":
			return run.use_ability(action["hero"])
		&"pull":
			return run.pull(action["pack"])
		&"advance":
			return run.advance()
	return Outcome.success()


## Plays a run to its end, acting before every tick, and returns its
## result. Gives up after [param most_ticks], so a hopeless run ends.
static func finish(run: DungeonRun, pull_size: int = 1, most_ticks: int = 20000) -> Dictionary:
	for tick in most_ticks:
		if run.phase != DungeonRun.Phase.PLAYING:
			break
		for action in 6:
			if suggest(run, pull_size).is_empty() or play(run, pull_size).is_failure():
				break
		run.step()
	if run.phase == DungeonRun.Phase.PLAYING:
		run.give_up()
	return run.result()


## Stop a cast first, then keep the party alive, then hit harder.
static func _in_combat(run: DungeonRun) -> Dictionary:
	var ready := {}
	for index in run.hero_count():
		var hero := run.hero(index)
		if not hero["dead"] and hero["cooldown"] == 0:
			var kind: String = hero["ability"]["kind"]
			if not ready.has(kind):
				ready[kind] = index
	if ready.has("interrupt"):
		for id in run.engaged():
			var enemy := run.enemy(id)
			if enemy["casting"] > 0 and enemy["interruptible"]:
				if run.focus() != id:
					return {"do": &"focus", "enemy": id}
				return {"do": &"ability", "hero": ready["interrupt"]}
	if ready.has("heal"):
		if _lowest_health(run) < HEAL_ONE_BELOW or _mean_health(run) < HEAL_ALL_BELOW:
			return {"do": &"ability", "hero": ready["heal"]}
	if ready.has("shield"):
		var hero := run.hero(ready["shield"])
		if float(hero["health"]) / hero["max_health"] < SHIELD_BELOW:
			return {"do": &"ability", "hero": ready["shield"]}
	if ready.has("burst"):
		return {"do": &"ability", "hero": ready["burst"]}
	return {}


## The next pack worth fighting here: every pack while the forces are
## short, then only the boss.
static func _next_pull(run: DungeonRun) -> Dictionary:
	var boss := DungeonRun.NONE
	for index in run.pack_count():
		var pack := run.pack(index)
		if pack["section"] != run.section or pack["state"] != &"waiting":
			continue
		if pack["boss"]:
			if boss == DungeonRun.NONE:
				boss = index
		elif run.forces + _forces_fighting(run) < run.required_forces:
			return {"do": &"pull", "pack": index}
	if boss != DungeonRun.NONE:
		return {"do": &"pull", "pack": boss}
	return {}


static func _packs_fighting(run: DungeonRun) -> int:
	var count := 0
	for index in run.pack_count():
		if run.pack(index)["state"] == &"fighting":
			count += 1
	return count


## The forces the packs already in the fight will add when they die.
static func _forces_fighting(run: DungeonRun) -> int:
	var total := 0
	for index in run.pack_count():
		var pack := run.pack(index)
		if pack["state"] == &"fighting":
			total += pack["count"]
	return total


static func _lowest_health(run: DungeonRun) -> float:
	var lowest := 1.0
	for index in run.hero_count():
		var hero := run.hero(index)
		lowest = minf(lowest, float(hero["health"]) / hero["max_health"])
	return lowest


static func _mean_health(run: DungeonRun) -> float:
	var total := 0.0
	for index in run.hero_count():
		var hero := run.hero(index)
		total += float(hero["health"]) / hero["max_health"]
	return total / maxi(run.hero_count(), 1)
