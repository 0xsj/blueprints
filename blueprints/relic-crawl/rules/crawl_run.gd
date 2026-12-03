class_name CrawlRun
extends RefCounted
## One attempt at one floor: the hero, the enemies in their rooms, the
## shots in the air and what lies on the ground. It is stepped a fixed
## number of times a second and takes its chances from its seed alone, so
## the same seed played the same way goes the same. What the hero keeps is
## in the CrawlHero it is given. The contract is
## contracts/behavior/relic-crawl.md.

const TICKS_PER_SECOND := FightField.TICKS_PER_SECOND
## An enemy wakes when the hero is this near and in plain sight, or in
## its room.
const WAKE := 7.5
const STAIRS_REACH := 1.4
const SHOT_RADIUS := FightField.SHOT_RADIUS

var content: CrawlDefinitions
var hero: CrawlHero
var layout: CrawlFloor
## The floor as the content describes it, and how dangerous it is.
var described: Dictionary
var danger := 1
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
var potions: int:
	get:
		return field.potions
	set(value):
		field.potions = value
## Each enemy is as the fight kit has it, with room (int) besides.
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
## of CrawlItems, or empty).
var drops: Array[Dictionary] = []
## The way down, once the floor's boss is dead.
var stairs := Vector2.ZERO
var stairs_open := false
var is_done := false
var kills := 0
var gold_found := 0
var items_found := 0
var events := EventLog.new(300)

var _rng: SeededRng


## An attempt at the floor the hero is on.
static func create(definitions: CrawlDefinitions, the_hero: CrawlHero, seed_value: int) -> CrawlRun:
	var run := CrawlRun.new()
	run.content = definitions
	run.hero = the_hero
	run.run_seed = seed_value
	run._rng = SeededRng.new(seed_value)
	run.described = definitions.floors[the_hero.floor_index]
	run.danger = the_hero.danger()
	run.layout = CrawlFloor.build(run.described["rooms"], run._rng)
	run.field = FightField.create(
		definitions.hero,
		definitions.skills,
		definitions.enemies,
		the_hero,
		run.layout,
		run._rng,
		run.events
	)
	run.field.at = run.layout.middle(0)
	run.field.potions = definitions.hero["potions"]
	run.field.fell = run._fell
	run.field.died = run._died
	run.field.wakes = run._wakes
	run._fill()
	return run


func is_over() -> bool:
	return is_done or is_dead


func seconds() -> float:
	return float(tick) / TICKS_PER_SECOND


func boss() -> Dictionary:
	for enemy in enemies:
		if enemy["boss"]:
			return enemy
	return {}


## Says which way the hero is to walk, until told otherwise.
func steer(direction: Vector2) -> void:
	field.steer(direction)


## Strikes once, as soon as the last blow allows.
func attack() -> void:
	field.attack()


## Goes on striking for as long as [param held].
func hold_attack(held: bool) -> void:
	field.hold_attack(held)


## Uses a skill, by its place in the content's skills. Fails with
## [code]over[/code], [code]no_skill[/code] or [code]cooling[/code].
func use_skill(index: int) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The floor is over.")
	return field.use_skill(index)


## How much of a skill's wait is left, from 1 just used to 0 ready.
func skill_wait(index: int) -> float:
	return field.skill_wait(index)


## Drinks a potion. Fails with [code]over[/code], [code]no_potion[/code]
## or [code]not_hurt[/code].
func drink() -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The floor is over.")
	return field.drink()


## Moves everything on by one tick.
func step() -> void:
	if is_over():
		return
	tick += 1
	field.step_hero()
	field.step_enemies()
	_gather()
	if stairs_open and not is_dead and at.distance_to(stairs) <= STAIRS_REACH:
		is_done = true
		events.add({"kind": &"done", "seconds": seconds()})


## Puts the floor's enemies in its rooms: nothing in the first, a pack in
## each of the others, and the boss with its guard in the last.
func _fill() -> void:
	var last := layout.rooms.size() - 1
	var packs: Array = described["packs"]
	for room in range(1, last):
		if packs.is_empty():
			break
		var pack: Array = packs[_rng.range_int(0, packs.size() - 1)]
		for member: Dictionary in pack:
			for count: int in member["count"]:
				_add(member["enemy"], layout.spot_in(room, _rng), room, false)
	_add(described["boss"], layout.middle(last), last, true)
	for member: Dictionary in described["guard"]:
		for count: int in member["count"]:
			_add(member["enemy"], layout.spot_in(last, _rng), last, false)
	stairs = layout.middle(last)


func _add(kind: StringName, where: Vector2, room: int, is_boss: bool) -> void:
	var grown := float(danger - 1)
	field.add_enemy(
		kind,
		where,
		1.0 + content.life_growth * grown,
		1.0 + content.damage_growth * grown,
		is_boss,
		{"room": room}
	)


## Whether an enemy asleep wakes: the hero near and in plain sight, or in
## its room.
func _wakes(enemy: Dictionary, away: float) -> bool:
	var seen := away <= WAKE and layout.is_clear(enemy["at"], at)
	return seen or layout.rooms[enemy["room"]].has_point(at)


func _strike(enemy: Dictionary, times: float) -> int:
	return field.strike(enemy, times)


func _hurt(damage: float) -> void:
	field.hurt(damage)


func _died() -> void:
	hero.deaths += 1
	events.add({"kind": &"died", "seconds": seconds()})


func _fell(enemy: Dictionary) -> void:
	var made := content.enemy(enemy["kind"])
	kills += 1
	hero.kills += 1
	events.add({"kind": &"killed", "enemy": enemy["id"], "what": enemy["kind"], "at": enemy["at"]})
	var gold := _rng.range_int(made["gold_low"], made["gold_high"])
	if gold > 0:
		gold = int(round(gold * (1.0 + content.xp_growth * (danger - 1))))
		drops.append({"at": _ground(enemy["at"]), "gold": gold, "item": {}})
	if enemy["boss"]:
		var least: StringName = (
			content.gear.rarities[mini(1, content.gear.rarities.size() - 1)]["id"]
		)
		for count in content.boss_drops:
			_leave(enemy["at"], GearItems.roll(content.gear, _rng, danger, &"", least))
		stairs_open = true
		events.add({"kind": &"boss_down", "at": enemy["at"]})
	elif _rng.chance(content.drop_chance):
		_leave(enemy["at"], GearItems.roll(content.gear, _rng, danger))
	var xp := int(round(float(made["xp"]) * (1.0 + content.xp_growth * (danger - 1))))
	var gained := hero.gain_xp(xp)
	if gained > 0:
		life = hero.max_life()
		events.add({"kind": &"level_up", "level": hero.level})


## Leaves a thing on the ground near a place, where it can be reached.
func _leave(near: Vector2, item: Dictionary) -> void:
	var around := Vector2.from_angle(_rng.next_float() * TAU) * (0.8 + _rng.next_float() * 0.6)
	var where := _ground(near + around)
	drops.append({"at": where, "gold": 0, "item": item})
	events.add({"kind": &"dropped", "at": where, "rarity": item["rarity"]})


## The nearest place to a point that the hero can stand on, so that what
## lies there can be walked over.
func _ground(point: Vector2) -> Vector2:
	return layout.nearest_open(point, float(content.hero["radius"]) + 0.05)


## Picks up what the hero is standing near: gold always, a thing when
## the bag has room.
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
			gold_found += drop["gold"]
			events.add({"kind": &"gold", "gold": drop["gold"]})
			continue
		if hero.take(drop["item"]):
			items_found += 1
			events.add({"kind": &"found", "item": drop["item"]})
			continue
		if not drop.has("told"):
			drop["told"] = true
			events.add({"kind": &"bag_full"})
		kept.append(drop)
	drops = kept
