class_name RealmRun
extends RefCounted
## The island while it is being walked: the hero, the enemies of the camps
## near enough to matter, shots, what lies on the ground, and what has been
## gathered and will grow back. It is stepped a fixed number of times a
## second and takes its chances from its seed alone. What the hero keeps
## is in the RealmHero it is given. The contract is
## contracts/behavior/realm-walk.md.

const TICKS_PER_SECOND := FightField.TICKS_PER_SECOND
## A camp's enemies are there while the hero is this near, and are put
## away again once the hero is this far and none of them is in a fight.
const NEAR := 46.0
const FAR := 64.0
## An enemy wakes when the hero is this near, and gives up and goes home
## when it is this far beyond its camp's edge.
const WAKE := 12.0
const LEASH := 20.0
const SHOT_RADIUS := FightField.SHOT_RADIUS
## Life comes back only when no enemy has been awake for this long.
const _CALM_SECONDS := 4.0

var content: RealmDefinitions
var hero: RealmHero
var world: RealmWorld
var run_seed := 0
var tick := 0
## The fight itself: the hero's blows and skills, the enemies and their
## shots. It is the fight kit's; what follows are its, by other names.
var field: FightField
var at: Vector2:
	get:
		return field.at
	set(value):
		field.at = value
var facing: Vector2:
	get:
		return field.facing
var life: float:
	get:
		return field.life
	set(value):
		field.life = value
## Each enemy is as the fight kit has it, with camp (int) and danger
## (int) besides.
var enemies: Array[Dictionary]:
	get:
		return field.enemies
var shots: Array[Dictionary]:
	get:
		return field.shots
var is_dead: bool:
	get:
		return field.is_dead
## Each thing on the ground: at (Vector2), gold (int) and item (a thing
## of GearItems, or empty).
var drops: Array[Dictionary] = []
var events := EventLog.new(300)

var _rng: SeededRng
## For each camp: whether its enemies are out, and the tick it may be
## filled again after being cleared.
var _out: Array[bool] = []
var _ready_at: Array[int] = []
## For each node, the tick it will have grown back by.
var _grown_at: Array[int] = []


static func create(definitions: RealmDefinitions, the_hero: RealmHero, seed_value: int) -> RealmRun:
	var run := RealmRun.new()
	run.content = definitions
	run.hero = the_hero
	run.world = definitions.world
	run.run_seed = seed_value
	run._rng = SeededRng.new(seed_value)
	run.field = FightField.create(
		definitions.hero,
		definitions.skills,
		definitions.enemies,
		the_hero,
		definitions.world,
		run._rng,
		run.events
	)
	run.field.at = the_hero.at
	run.field.facing = Vector2.DOWN
	run.field.wake_distance = WAKE
	run.field.fell = run._fell
	run.field.died = run._died
	run.field.strays = run._strays
	run._out.resize(definitions.camps.size())
	run._out.fill(false)
	run._ready_at.resize(definitions.camps.size())
	run._ready_at.fill(0)
	run._grown_at.resize(definitions.nodes.size())
	run._grown_at.fill(0)
	run._find_places()
	return run


func seconds() -> float:
	return float(tick) / TICKS_PER_SECOND


## Whether any enemy is awake, or was a moment ago.
func in_fight() -> bool:
	return field.in_fight(_CALM_SECONDS)


## Whether a node has anything on it to gather now.
func is_grown(node: int) -> bool:
	return node >= 0 and node < _grown_at.size() and tick >= _grown_at[node]


func steer(direction: Vector2) -> void:
	field.steer(direction)


func attack() -> void:
	field.attack()


func hold_attack(held: bool) -> void:
	field.hold_attack(held)


## Uses a skill, by its place in the content's skills. Fails with
## [code]dead[/code], [code]no_skill[/code] or [code]cooling[/code].
func use_skill(index: int) -> Outcome:
	if is_dead:
		return Outcome.failure(&"dead", "The hero has fallen.")
	return field.use_skill(index)


func skill_wait(index: int) -> float:
	return field.skill_wait(index)


## Drinks a potion, which the hero carries. Fails with
## [code]dead[/code], [code]no_potion[/code] or [code]not_hurt[/code].
func drink() -> Outcome:
	if is_dead:
		return Outcome.failure(&"dead", "The hero has fallen.")
	field.potions = hero.potions
	var drunk := field.drink()
	hero.potions = field.potions
	return drunk


## What is near enough to speak to or gather, the nearest: kind (&"npc"
## or &"node"), id (a person's id, or a node's number), name and, for a
## node, what (its material); or nothing.
func nearby() -> Dictionary:
	var reach: float = content.hero["interact"]
	var found := {}
	var least := reach
	for id in content.npc_ids:
		var away: float = content.npc(id)["at"].distance_to(at)
		if away <= least:
			least = away
			found = {"kind": &"npc", "id": id, "name": content.npc(id)["name"]}
	for node in content.nodes:
		var away: float = node["at"].distance_to(at)
		if away <= least and is_grown(node["id"]):
			least = away
			var what: Dictionary = content.materials[node["what"]]
			found = {"kind": &"node", "id": node["id"], "name": what["name"], "what": node["what"]}
	return found


## Speaks to the person or gathers the thing that is near. Speaking to
## someone hands in a quest of theirs that is complete, else counts for a
## step that asks for it, else takes the next quest they have to give.
## On success the value has kind and, for a person: npc, says (what they
## say, in English), and finished and gave (quest ids, or none); for a
## thing gathered: what. Fails with [code]dead[/code] or
## [code]nothing_near[/code].
func interact() -> Outcome:
	if is_dead:
		return Outcome.failure(&"dead", "The hero has fallen.")
	var near := nearby()
	if near.is_empty():
		return Outcome.failure(&"nothing_near", "There is nothing near to speak to or gather.")
	if near["kind"] == &"node":
		var node: Dictionary = content.nodes[near["id"]]
		_grown_at[near["id"]] = tick + int(content.regrow * TICKS_PER_SECOND)
		hero.materials[node["what"]] = int(hero.materials.get(node["what"], 0)) + 1
		_noted(hero.journal.note(&"gather", node["what"]))
		events.add({"kind": &"gathered", "what": node["what"], "at": node["at"]})
		return Outcome.success({"kind": &"node", "what": node["what"]})
	return Outcome.success(_speak(near["id"]))


## Wakes a fallen hero where they began, whole, with the island's enemies
## back in their camps. Nothing they carry is lost.
func revive() -> void:
	if not is_dead:
		return
	field.is_dead = false
	field.at = content.place(content.start)["at"]
	field.life = hero.max_life()
	hero.potions = content.hero["potions"]
	field.enemies.clear()
	field.shots.clear()
	field.halt()
	field.settle()
	_out.fill(false)
	hero.at = at
	events.add({"kind": &"revived"})


## What a hero following their quest should do next: text (the quest's
## name), step (what is asked, as kind, target, have and count, or empty
## when it is ready to hand in), at (where to go, or the hero's own place
## when there is nowhere), and quest (its id). With no quest in hand it
## points at the nearest person with one to give; with none of those it
## is empty.
func objective() -> Dictionary:
	var journal := hero.journal
	var id := journal.tracked()
	if id == &"":
		var giver := _nearest_giver()
		if giver == &"":
			return {}
		return {"quest": &"", "text": "", "step": {}, "npc": giver, "at": content.npc(giver)["at"]}
	var quest := content.quest(id)
	var next := journal.next_step(id)
	if next < 0:
		var back: StringName = quest["giver"]
		return {
			"quest": id,
			"text": quest["name"],
			"step": {},
			"npc": back,
			"at": content.npc(back)["at"]
		}
	var step: Dictionary = quest["steps"][next]
	var shown := step.duplicate()
	shown["have"] = journal.progress(id, next)
	return {"quest": id, "text": quest["name"], "step": shown, "npc": &"", "at": _where(step)}


## Moves everything on by one tick.
func step() -> void:
	if is_dead:
		return
	tick += 1
	field.step_hero()
	_tend_camps()
	field.step_enemies()
	_gather()
	_find_places()
	_rest()
	hero.at = at


## Brings out the enemies of camps the hero has come near, and puts away
## those of camps left far behind.
func _tend_camps() -> void:
	for camp in content.camps:
		var index: int = camp["id"]
		var away: float = camp["at"].distance_to(at)
		if not _out[index] and away <= NEAR and tick >= _ready_at[index]:
			_fill(camp)
		elif _out[index] and away >= FAR:
			var busy := enemies.any(
				func(enemy: Dictionary) -> bool:
					return enemy["camp"] == index and enemy["state"] != &"asleep"
			)
			if not busy:
				field.enemies = enemies.filter(
					func(enemy: Dictionary) -> bool: return enemy["camp"] != index
				)
				_out[index] = false


func _fill(camp: Dictionary) -> void:
	_out[camp["id"]] = true
	var radius: float = camp["radius"]
	for member: Dictionary in camp["pack"]:
		for count: int in member["count"]:
			var spot: Vector2 = camp["at"]
			for attempt in 8:
				var tried: Vector2 = (
					camp["at"]
					+ Vector2.from_angle(_rng.next_float() * TAU) * radius * sqrt(_rng.next_float())
				)
				if world.is_open(tried, 0.8):
					spot = tried
					break
			_add(member["enemy"], spot, camp, false)
	if camp["boss"] != &"":
		_add(camp["boss"], camp["at"], camp, true)


func _add(kind: StringName, where: Vector2, camp: Dictionary, is_boss: bool) -> void:
	var grown := float(int(camp["danger"]) - 1)
	field.add_enemy(
		kind,
		where,
		1.0 + content.life_growth * grown,
		1.0 + content.damage_growth * grown,
		is_boss,
		{"camp": camp["id"], "danger": camp["danger"]}
	)


## Whether an enemy has been led too far from its camp, and goes home.
func _strays(enemy: Dictionary) -> bool:
	var camp: Dictionary = content.camps[enemy["camp"]]
	return enemy["at"].distance_to(camp["at"]) > float(camp["radius"]) + LEASH


func _strike(enemy: Dictionary, times: float) -> int:
	return field.strike(enemy, times)


func _hurt(damage: float) -> void:
	field.hurt(damage)


func _died() -> void:
	hero.deaths += 1
	events.add({"kind": &"died"})


func _fell(enemy: Dictionary) -> void:
	var made := content.enemy(enemy["kind"])
	var danger: int = enemy["danger"]
	hero.kills += 1
	events.add({"kind": &"killed", "enemy": enemy["id"], "what": enemy["kind"], "at": enemy["at"]})
	var gold := _rng.range_int(made["gold_low"], made["gold_high"])
	if gold > 0:
		gold = int(round(gold * (1.0 + content.xp_growth * (danger - 1))))
		drops.append({"at": enemy["at"], "gold": gold, "item": {}})
	if enemy["boss"] or _rng.chance(content.drop_chance):
		var least: StringName = &""
		if enemy["boss"]:
			least = content.gear.rarities[mini(1, content.gear.rarities.size() - 1)]["id"]
		var around := Vector2.from_angle(_rng.next_float() * TAU) * 0.9
		var where: Vector2 = enemy["at"] + around
		if not world.is_open(where, content.hero["radius"]):
			where = enemy["at"]
		var item := GearItems.roll(content.gear, _rng, danger, &"", least)
		drops.append({"at": where, "gold": 0, "item": item})
		events.add({"kind": &"dropped", "at": where, "rarity": item["rarity"]})
	var others := enemies.filter(
		func(other: Dictionary) -> bool:
			return other["camp"] == enemy["camp"] and other["life"] > 0.0
	)
	if others.is_empty():
		var camp: Dictionary = content.camps[enemy["camp"]]
		_out[enemy["camp"]] = false
		_ready_at[enemy["camp"]] = tick + int(float(camp["respawn"]) * TICKS_PER_SECOND)
		events.add({"kind": &"camp_cleared", "camp": enemy["camp"]})
	_reward(int(round(float(made["xp"]) * (1.0 + content.xp_growth * (danger - 1)))))
	_noted(hero.journal.note(&"kill", enemy["kind"]))


## Gives xp, and says so when it is a level.
func _reward(xp: int) -> void:
	if hero.gain_xp(xp) > 0:
		life = hero.max_life()
		events.add({"kind": &"level_up", "level": hero.level})


## Says which quests moved on, and which are now ready to hand in.
func _noted(moved: Array[StringName]) -> void:
	for id in moved:
		var ready := hero.journal.is_complete(id)
		events.add({"kind": &"quest_ready" if ready else &"quest_moved", "quest": id})


func _gather() -> void:
	if is_dead:
		return
	var kept: Array[Dictionary] = []
	for drop in drops:
		if drop["at"].distance_to(at) > float(content.hero["pickup"]):
			drop.erase("told")
			kept.append(drop)
			continue
		if int(drop["gold"]) > 0:
			hero.gold += drop["gold"]
			events.add({"kind": &"gold", "gold": drop["gold"]})
			continue
		if hero.gear.take(drop["item"]):
			events.add({"kind": &"found", "item": drop["item"]})
			continue
		if not drop.has("told"):
			drop["told"] = true
			events.add({"kind": &"bag_full"})
		kept.append(drop)
	drops = kept


## Notes each place the hero has come to for the first time, and fills
## their potions in a safe one.
func _find_places() -> void:
	for id in content.place_ids:
		var place := content.place(id)
		if place["at"].distance_to(at) > float(place["radius"]):
			continue
		if place["safe"] and hero.potions < int(content.hero["potions"]):
			hero.potions = content.hero["potions"]
			events.add({"kind": &"restocked"})
		if hero.found.has(id):
			continue
		hero.found[id] = true
		events.add({"kind": &"discovered", "place": id})
		_reward(place["xp"])
		_noted(hero.journal.note(&"visit", id))


## Out of a fight, life comes slowly back.
func _rest() -> void:
	if in_fight() or life >= hero.max_life():
		return
	var back := hero.max_life() * float(content.hero["regen"]) / TICKS_PER_SECOND
	life = minf(life + back, hero.max_life())


## What a person says, and what speaking to them did.
func _speak(npc: StringName) -> Dictionary:
	var journal := hero.journal
	var said := {"kind": &"npc", "npc": npc, "says": "", "finished": &"", "gave": &""}
	var ready := journal.ready_for(npc)
	if ready != &"":
		var quest := content.quest(ready)
		journal.hand_in(ready)
		hero.gold += quest["gold"]
		said["finished"] = ready
		said["says"] = quest["thanks"]
		said["item"] = {}
		if quest["slot"] != &"" or quest["least"] != &"":
			var level := maxi(hero.level, 1)
			var item := GearItems.roll(content.gear, _rng, level, quest["slot"], quest["least"])
			if hero.gear.take(item):
				said["item"] = item
			else:
				drops.append({"at": at, "gold": 0, "item": item, "told": true})
		events.add({"kind": &"quest_done", "quest": ready, "gold": quest["gold"]})
		_reward(quest["xp"])
		return said
	var moved := journal.note(&"talk", npc)
	_noted(moved)
	var offered := journal.offered_by(npc)
	if offered != &"":
		journal.take(offered)
		said["gave"] = offered
		said["says"] = content.quest(offered)["offer"]
		events.add({"kind": &"quest_taken", "quest": offered})
		# A quest may ask for a place already found, or this very person.
		for step: Dictionary in content.quest(offered)["steps"]:
			if step["kind"] == &"visit" and hero.found.has(step["target"]):
				_noted(journal.note(&"visit", step["target"]))
		return said
	said["says"] = content.npc(npc)["says"]
	if not moved.is_empty():
		events.add({"kind": &"spoke", "npc": npc})
	return said


func _nearest_giver() -> StringName:
	var found := &""
	var least := INF
	for id in content.npc_ids:
		if hero.journal.offered_by(id) == &"":
			continue
		var away: float = content.npc(id)["at"].distance_squared_to(at)
		if away < least:
			least = away
			found = id
	return found


## Where a step of a quest is to be done: the nearest camp with that
## enemy, the nearest thing of that kind grown, the person or the place.
func _where(step: Dictionary) -> Vector2:
	var target: StringName = step["target"]
	match step["kind"]:
		&"talk":
			return content.npc(target)["at"]
		&"visit":
			return content.place(target)["at"]
	var best := at
	var least := INF
	if step["kind"] == &"gather":
		for node in content.nodes:
			if node["what"] != target:
				continue
			# One that has been gathered counts as further off, not as gone.
			var away: float = node["at"].distance_to(at) + (0.0 if is_grown(node["id"]) else 500.0)
			if away < least:
				least = away
				best = node["at"]
		return best
	# One that is out and in sight of the world is where to go.
	for enemy in enemies:
		var away: float = enemy["at"].distance_to(at)
		if enemy["kind"] == target and away < least:
			least = away
			best = enemy["at"]
	if least < INF:
		return best
	for camp in content.camps:
		var has: bool = camp["boss"] == target
		for member: Dictionary in camp["pack"]:
			has = has or member["enemy"] == target
		if not has:
			continue
		var away: float = camp["at"].distance_to(at)
		if not _out[camp["id"]] and tick < _ready_at[camp["id"]]:
			away += 500.0
		if away < least:
			least = away
			best = camp["at"]
	return best
