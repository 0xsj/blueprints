extends TestCase

const DATA_PATH := "res://data/dungeon.json"


func _fixture() -> DungeonDefinitions:
	return DungeonDefinitions.from_dictionary(DungeonFixture.data()).value()


func _shipped() -> DungeonDefinitions:
	return DungeonDefinitions.load_file(DATA_PATH).value()


func _result(
	content: DungeonDefinitions,
	dungeon: StringName,
	level: int,
	pull_size: int = 1,
	upgrades: Array = []
) -> Dictionary:
	var run: DungeonRun = (
		DungeonRun.create(content, dungeon, level, content.party, 7, upgrades).value()
	)
	return DungeonLeader.finish(run, pull_size, 2500)


func test_the_leader_pulls_rests_and_moves_on() -> void:
	var run: DungeonRun = DungeonRun.create(_fixture(), &"keep", 1, ["guard"], 1).value()
	check_eq(DungeonLeader.suggest(run), {"do": &"pull", "pack": 0})
	check(DungeonLeader.play(run).is_ok())
	for step in 6:
		run.step()
	check(not run.in_combat())
	check_eq(run.hero(0)["health"], 60)
	check(DungeonLeader.suggest(run).is_empty(), "it waits for the party to recover")
	check(DungeonLeader.play(run).is_ok(), "and waiting is not a failure")
	for step in 3:
		run.step()
	check_eq(DungeonLeader.suggest(run), {"do": &"pull", "pack": 1}, "more forces are needed")


func test_the_leader_stops_a_cast_it_can_stop() -> void:
	var run: DungeonRun = DungeonRun.create(_fixture(), &"keep", 1, ["guard", "striker"], 1).value()
	run.pull(0)
	run.pull(1)
	for step in 3:
		run.step()
	check(run.enemy(2)["casting"] > 0)
	for action in 2:
		DungeonLeader.play(run)
	check_eq(run.enemy(2)["casting"], 0)
	check_eq(run.hero(1)["cooldown"], 5)


func test_the_leader_finishes_the_fixture_dungeon() -> void:
	var content := _fixture()
	var run: DungeonRun = DungeonRun.create(content, &"keep", 1, content.party, 1).value()
	var result := DungeonLeader.finish(run, 1, 400)
	check(result["completed"], "the keep is cleared")
	check_eq(run.bosses_left(), 0)
	check(run.forces >= run.required_forces)
	check_eq(
		run.section, 0, "it is done as soon as the boss and the forces are, without walking on"
	)


func test_the_leader_skips_what_the_run_does_not_need() -> void:
	var content := _fixture()
	var run: DungeonRun = DungeonRun.create(content, &"keep", 1, content.party, 1).value()
	DungeonLeader.finish(run, 1, 400)
	check_eq(run.pack(3)["state"], &"waiting", "packs beyond the forces needed are left alone")


func test_a_hopeless_run_is_given_up() -> void:
	var content := _fixture()
	var run: DungeonRun = DungeonRun.create(content, &"keep", 5, ["mage"], 1).value()
	var result := DungeonLeader.finish(run, 1, 300)
	check_eq(run.phase, DungeonRun.Phase.ABANDONED)
	check(not result["completed"])
	check(result["deaths"] > 0)


func test_the_shipped_dungeons_are_timed_at_the_first_level_without_a_death() -> void:
	var content := _shipped()
	for dungeon in content.dungeon_ids:
		var result := _result(content, dungeon, 1)
		check(result["timed"], "%s is in time at level 1" % dungeon)
		check_eq(result["deaths"], 0, "%s costs nobody at level 1" % dungeon)
		check(result["chests"] < 3, "%s leaves room to do better" % dungeon)


func test_the_shipped_dungeons_get_harder_with_the_key() -> void:
	var content := _shipped()
	for dungeon in content.dungeon_ids:
		var easy := _result(content, dungeon, 1)
		var middling := _result(content, dungeon, 5)
		check(middling["timed"], "%s is still in time at level 5" % dungeon)
		check(middling["elapsed"] > easy["elapsed"], "%s takes longer at level 5" % dungeon)
		var hard := _result(content, dungeon, 9)
		check(not hard["timed"], "%s is out of time at level 9" % dungeon)
		var top := _result(content, dungeon, content.max_level)
		check(not top["completed"], "%s cannot be finished at the top level" % dungeon)


func test_bigger_pulls_are_faster_while_the_party_can_take_them() -> void:
	var content := _shipped()
	for dungeon in content.dungeon_ids:
		var careful := _result(content, dungeon, 1, 1)
		var bold := _result(content, dungeon, 1, 2)
		check(bold["timed"] and bold["deaths"] == 0, "%s: two packs at once is safe" % dungeon)
		check(bold["elapsed"] < careful["elapsed"], "%s: and faster" % dungeon)
		check(bold["chests"] > careful["chests"], "%s: and earns more" % dungeon)


func test_upgrades_make_a_run_faster() -> void:
	var content := _shipped()
	for dungeon in content.dungeon_ids:
		var plain := _result(content, dungeon, 6)
		var geared := _result(content, dungeon, 6, 1, content.upgrade_ids)
		check(geared["completed"], "%s is finished with every upgrade" % dungeon)
		check(geared["elapsed"] < plain["elapsed"], "%s is faster with every upgrade" % dungeon)
