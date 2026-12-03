class_name DungeonFixture
extends RefCounted
## Small, exact content for the dungeon tests. At level 1 every number is as
## written; each level above multiplies enemy health and damage by 1.5.
##
## "keep" has a first section with two grunts (pack 0, enemies 0 and 1), a
## caster (pack 1, enemy 2) and an ogre boss (pack 2, enemy 3), and a second
## with a grunt (pack 3, enemy 4) and a grunt with a sniper (pack 4, enemies
## 5 and 6). "open" has no boss: two grunts, then one.


static func data(
	rules: Dictionary = {}, extra: Dictionary = {}, open_limit: int = 100
) -> Dictionary:
	var base_rules := {
		"max_level": 5,
		"death_penalty": 5,
		"wipe_penalty": 7,
		"travel_ticks": 3,
		"regen": 0.1,
		"revive_health": 0.5,
		"level_health_step": 0.5,
		"level_damage_step": 0.5,
		"two_chest": 0.8,
		"three_chest": 0.6,
		"valor_per_level": 10,
	}
	base_rules.merge(rules, true)
	var shield := {"name": "Wall", "kind": "shield", "value": 0.4, "ticks": 3, "cooldown": 10}
	var heal := {"name": "Mend", "kind": "heal", "value": 0.5, "cooldown": 10}
	var kick := {"name": "Kick", "kind": "interrupt", "cooldown": 5}
	var burst := {"name": "Blaze", "kind": "burst", "value": 3.0, "ticks": 2, "cooldown": 8}
	var bolt := {"name": "Bolt", "ticks": 2, "every": 3, "damage": 20, "target": "party"}
	var shot := {"name": "Shot", "ticks": 1, "every": 2, "damage": 10, "target": "random"}
	var smash := {
		"name": "Smash",
		"ticks": 2,
		"every": 4,
		"damage": 40,
		"target": "tank",
		"interruptible": false
	}
	var content := {
		"rules": base_rules,
		"party": ["guard", "cleric", "striker", "mage"],
		"heroes":
		[
			{
				"id": "guard",
				"name": "Guard",
				"role": "tank",
				"health": 100,
				"damage": 10,
				"armor": 0.5,
				"cleave": 0.5,
				"ability": shield
			},
			{
				"id": "cleric",
				"name": "Cleric",
				"role": "healer",
				"health": 60,
				"damage": 0,
				"healing": 8,
				"ability": heal
			},
			{
				"id": "striker",
				"name": "Striker",
				"role": "damage",
				"health": 60,
				"damage": 20,
				"ability": kick
			},
			{
				"id": "mage",
				"name": "Mage",
				"role": "damage",
				"health": 50,
				"damage": 10,
				"cleave": 1.0,
				"ability": burst
			},
		],
		"enemies":
		[
			{"id": "grunt", "name": "Grunt", "health": 40, "damage": 10, "count": 2},
			{
				"id": "caster",
				"name": "Caster",
				"health": 300,
				"damage": 0,
				"count": 3,
				"cast": bolt
			},
			{
				"id": "sniper",
				"name": "Sniper",
				"health": 300,
				"damage": 0,
				"count": 1,
				"cast": shot
			},
			{"id": "ogre", "name": "Ogre", "health": 200, "damage": 20, "cast": smash},
		],
		"dungeons":
		[
			{
				"id": "keep",
				"name": "Keep",
				"time_limit": 100,
				"required_forces": 6,
				"sections":
				[
					{
						"name": "Gate",
						"packs":
						[
							{"name": "Guards", "enemies": ["grunt", "grunt"]},
							{"name": "Seer", "enemies": ["caster"]},
							{"name": "Ogre", "boss": true, "enemies": ["ogre"]},
						]
					},
					{
						"name": "Hall",
						"packs":
						[
							{"name": "Straggler", "enemies": ["grunt"]},
							{"name": "Watch", "enemies": ["grunt", "sniper"]},
						]
					},
				]
			},
			{
				"id": "open",
				"name": "Open Ground",
				"time_limit": open_limit,
				"required_forces": 5,
				"sections":
				[
					{"name": "Yard", "packs": [{"name": "Pair", "enemies": ["grunt", "grunt"]}]},
					{"name": "Field", "packs": [{"name": "One", "enemies": ["grunt"]}]},
				]
			},
		],
	}
	content.merge(extra, true)
	return content
