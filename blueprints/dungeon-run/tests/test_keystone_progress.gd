extends TestCase


func _upgrades() -> Array:
	var change := [{"stat": "hero_damage", "op": "scale", "value": 0.5}]
	return [
		{"id": "might", "name": "Might", "cost": 30, "modifiers": change},
		{"id": "fury", "name": "Fury", "cost": 20, "requires": ["might"], "modifiers": change},
	]


func _content() -> DungeonDefinitions:
	var data := DungeonFixture.data({}, {"upgrades": _upgrades()})
	return DungeonDefinitions.from_dictionary(data).value()


func _result(change: int, valor: int, level: int = 1, elapsed: int = 50) -> Dictionary:
	return {
		"completed": true,
		"timed": change > 0,
		"chests": maxi(change, 0),
		"key_change": change,
		"dungeon": &"keep",
		"level": level,
		"elapsed": elapsed,
		"valor": valor,
	}


func test_new_progress() -> void:
	var progress := KeystoneProgress.create(_content())
	check_eq(progress.key_level, 1)
	check_eq(progress.valor, 0)
	check(progress.upgrades().is_empty())
	check(progress.best(&"keep").is_empty())


func test_a_run_moves_the_key_and_pays_valor() -> void:
	var progress := KeystoneProgress.create(_content())
	var recorded := progress.record(_result(2, 20))
	check_eq(recorded.value(), {"key_level": 3, "valor": 20, "best": true})
	check_eq(progress.key_level, 3)
	progress.record(_result(-1, 10, 3))
	check_eq(progress.key_level, 2, "a run out of time costs a level")
	check_eq(progress.valor, 30, "but still pays")
	progress.record(_result(-1, 0, 2))
	progress.record(_result(-1, 0, 1))
	check_eq(progress.key_level, 1, "never below the first")
	for run in 4:
		progress.record(_result(3, 0))
	check_eq(progress.key_level, 5, "never above the highest")
	check_eq(progress.record({}).code(), &"not_over")


func test_the_best_run_of_a_dungeon_is_kept() -> void:
	var progress := KeystoneProgress.create(_content())
	progress.record(_result(1, 0, 2, 60))
	check_eq(progress.best(&"keep"), {"level": 2, "elapsed": 60})
	check(not progress.record(_result(1, 0, 2, 70)).value()["best"], "slower at the same level")
	check(progress.record(_result(1, 0, 2, 55)).value()["best"], "faster at the same level")
	check(not progress.record(_result(1, 0, 1, 10)).value()["best"], "a lower level, however fast")
	check(not progress.record(_result(-1, 0, 4, 10)).value()["best"], "out of time")
	check(progress.record(_result(1, 0, 3, 90)).value()["best"], "a higher level")
	check_eq(progress.best(&"keep"), {"level": 3, "elapsed": 90})
	check(progress.best(&"open").is_empty())


func test_valor_buys_upgrades() -> void:
	var progress := KeystoneProgress.create(_content())
	check_eq(progress.buy_upgrade(&"gold").code(), &"unknown_upgrade")
	check_eq(progress.buy_upgrade(&"might").code(), &"cannot_afford")
	progress.record(_result(1, 60))
	check_eq(progress.buy_upgrade(&"fury").code(), &"locked")
	check(progress.buy_upgrade(&"might").is_ok())
	check_eq(progress.valor, 30)
	check(progress.owns(&"might"))
	check_eq(progress.buy_upgrade(&"might").code(), &"already_owned")
	check(progress.buy_upgrade(&"fury").is_ok())
	check_eq(progress.upgrades(), [&"might", &"fury"] as Array[StringName])
	var content := progress.definitions
	var run := DungeonRun.create(content, &"keep", 1, ["guard"], 1, progress.upgrades())
	check(run.is_ok(), "a run starts with what is owned")
	check_near(run.value().stat(&"hero_damage"), 2.0, 1e-9)


func test_a_run_played_by_the_leader_is_recorded() -> void:
	var content := _content()
	var progress := KeystoneProgress.create(content)
	var run: DungeonRun = (
		DungeonRun.create(content, &"keep", progress.key_level, content.party, 3).value()
	)
	var result := DungeonLeader.finish(run, 1, 400)
	check(progress.record(result).is_ok())
	check_eq(progress.key_level, 1 + result["key_change"])
	check_eq(progress.valor, result["valor"])
	check_eq(progress.best(&"keep")["elapsed"], result["elapsed"])


func test_saved_progress_comes_back() -> void:
	var content := _content()
	var progress := KeystoneProgress.create(content)
	progress.record(_result(2, 60, 1, 44))
	progress.buy_upgrade(&"might")
	var text := JSON.stringify(progress.to_dictionary())
	var restored := KeystoneProgress.restore(content, JSON.parse_string(text))
	check(restored.is_ok(), "the save loads: %s" % [restored.details()])
	var copy: KeystoneProgress = restored.value()
	check_eq(JSON.stringify(copy.to_dictionary()), text)
	check_eq(copy.key_level, 3)
	check_eq(copy.valor, 30)
	check(copy.owns(&"might"))
	check_eq(copy.best(&"keep"), {"level": 1, "elapsed": 44})


func test_restore_refuses_what_does_not_fit() -> void:
	var content := _content()
	var good := {"key_level": 2, "valor": 5, "upgrades": ["might"], "best": {}}
	check(KeystoneProgress.restore(content, good).is_ok())
	var changes := {
		"a level out of range": func(save: Dictionary) -> void: save["key_level"] = 9,
		"negative valor": func(save: Dictionary) -> void: save["valor"] = -1,
		"an unknown upgrade": func(save: Dictionary) -> void: save["upgrades"] = ["gold"],
		"an upgrade twice": func(save: Dictionary) -> void: save["upgrades"] = ["might", "might"],
		"an unknown dungeon": func(save: Dictionary) -> void: save["best"] = {"cave": {}},
		"a best with no time":
		func(save: Dictionary) -> void: save["best"] = {"keep": {"level": 1}},
		"no best at all": func(save: Dictionary) -> void: save.erase("best"),
	}
	for label: String in changes:
		var save: Dictionary = good.duplicate(true)
		changes[label].call(save)
		var outcome := KeystoneProgress.restore(content, save)
		check_eq(outcome.code(), &"save_incompatible", label)
		check(not outcome.details().get("problems", []).is_empty(), "%s is explained" % label)
