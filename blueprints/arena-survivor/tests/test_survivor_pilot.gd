extends TestCase
## The pilot, and through it the numbers: a run can be survived by keeping
## moving, and cannot by standing still.

const DATA_PATH := "res://data/survivor.json"
const TPS := SurvivorRun.TICKS_PER_SECOND


func _content() -> SurvivorDefinitions:
	return SurvivorDefinitions.load_file(DATA_PATH).value()


func test_the_pilot_lasts_most_of_a_run_on_every_seed_tried() -> void:
	var content := _content()
	var won := 0
	for seed_value in [1, 2, 3]:
		var run := SurvivorRun.create(content, seed_value)
		SurvivorPilot.new().play(run, TPS * 400)
		check(
			run.seconds() >= content.run_seconds * 0.6, "seed %d: %ds" % [seed_value, run.seconds()]
		)
		check(run.level >= 5 and run.kills >= 50, "seed %d grew" % seed_value)
		won += 1 if run.is_won else 0
	check(won >= 1, "and sees at least one of them out")


func test_standing_still_does_not_last() -> void:
	var content := _content()
	var run := SurvivorRun.create(content, 1)
	var idle := SurvivorPilot.new()
	idle.moves = false
	idle.play(run, TPS * 400)
	check(run.is_lost)
	check(run.seconds() < content.run_seconds * 0.5, "it fell at %ds" % run.seconds())
	check(run.seconds() >= 10.0, "but not in the first moments")


func test_the_pilot_backs_away_from_what_is_near() -> void:
	var run := SurvivorRun.create(_content(), 1)
	run.enemies.append(
		{
			"id": 1,
			"kind": &"crawler",
			"at": Vector2(2.0, 0.0),
			"health": 10.0,
			"full": 10.0,
			"speed": 0.0,
			"wait": 0
		}
	)
	check(SurvivorPilot.new().heading(run).x < -0.9)
	run.enemies.clear()
	run.gems.append({"at": Vector2(0.0, 3.0), "xp": 1})
	check(SurvivorPilot.new().heading(run).y > 0.9, "and goes to a gem when nothing is")
	run.gems.clear()
	run.position = Vector2(19.0, 0.0)
	check(SurvivorPilot.new().heading(run).x < 0.0, "and comes in from the fence")


func test_the_pilot_takes_a_weapon_unless_it_is_hurt() -> void:
	var run := SurvivorRun.create(_content(), 1)
	run.offers = [
		{"kind": &"passive", "id": &"swift", "level": 1, "name": "x", "description": "x"},
		{"kind": &"passive", "id": &"mend", "level": 1, "name": "x", "description": "x"},
		{"kind": &"weapon", "id": &"blades", "level": 1, "name": "x", "description": "x"},
	]
	var pilot := SurvivorPilot.new()
	check_eq(pilot.pick(run), 2)
	run.health = 10.0
	check_eq(pilot.pick(run), 1, "health back when it is low")
