extends TestCase

const DATA_PATH := "res://data/runner.json"


func _content() -> RunnerDefinitions:
	return RunnerDefinitions.load_file(DATA_PATH).value()


func test_coins_are_banked() -> void:
	var progress := RunnerProgress.create(_content())
	check_eq(progress.bank, 0)
	check_eq(progress.deposit(30), 30)
	check_eq(progress.deposit(-5), 0, "nothing is taken out by a deposit")
	check_eq(progress.bank, 30)
	progress.deposit(RunnerProgress.MAX_BANK)
	check_eq(progress.bank, RunnerProgress.MAX_BANK, "the bank has a ceiling")


func test_an_upgrade_is_bought_a_level_at_a_time() -> void:
	var content := _content()
	var progress := RunnerProgress.create(content)
	var id := content.upgrade_ids[0]
	var costs: Array = content.upgrade(id)["costs"]
	check_eq(progress.most(id), costs.size())
	check_eq(progress.next_cost(id), costs[0])
	check_eq(progress.buy(id).code(), &"cannot_afford")
	progress.deposit(costs[0] + costs[1] - 1)
	check(progress.buy(id).is_ok())
	check_eq(progress.level(id), 1)
	check_eq(progress.next_cost(id), costs[1], "the next level costs more")
	check_eq(progress.buy(id).code(), &"cannot_afford")
	check_eq(progress.bank, costs[1] - 1, "a refusal takes nothing")
	progress.deposit(100000)
	while progress.buy(id).is_ok():
		pass
	check_eq(progress.level(id), costs.size())
	check_eq(progress.next_cost(id), -1)
	check_eq(progress.buy(id).code(), &"full")
	check_eq(progress.buy(&"nothing").code(), &"unknown_upgrade")
	check_eq(progress.level(&"nothing"), 0)
	check_eq(progress.most(&"nothing"), 0)


func test_upgrades_change_the_runs_that_follow() -> void:
	var content := _content()
	var progress := RunnerProgress.create(content)
	check_eq(progress.boosts(), {}, "nothing owned, nothing added")
	progress.deposit(100000)
	progress.buy(&"long_shield")
	progress.buy(&"long_shield")
	progress.buy(&"rich_coins")
	progress.buy(&"head_start")
	check_eq(progress.boosts(), {"shield_seconds": 4.0, "coin_points": 1.0, "head_start": 3.0})
	var plain := RunnerRun.create(content, 1)
	var boosted := RunnerRun.create(content, 1, progress.boosts())
	check_near(plain.shield_length(), content.shield_seconds)
	check_near(boosted.shield_length(), content.shield_seconds + 4.0)
	check_near(boosted.magnet_length(), content.magnet_seconds, 1e-9, "the magnet was not bought")
	check_near(plain.shield_seconds(), 0.0)
	check_near(boosted.shield_seconds(), 3.0, 1e-6, "the run begins shielded")
	check_eq(boosted.rows(), plain.rows(), "the track is the same")
	var twin := boosted.copy()
	check_near(twin.shield_length(), boosted.shield_length(), 1e-9, "a copy keeps the boosts")


func test_a_richer_coin_scores_more() -> void:
	var data := {"chunks": [{"id": "coins", "rows": ["ooo"]}], "runner": {"speed_gain": 0.0}}
	var content: RunnerDefinitions = RunnerDefinitions.from_dictionary(data).value()
	var plain := RunnerRun.create(content, 1)
	var rich := RunnerRun.create(content, 1, {"coin_points": 2.0})
	for tick in 60 * 6:
		plain.step()
		rich.step()
	check(plain.coins > 0)
	check_eq(rich.coins, plain.coins)
	check_eq(rich.score() - plain.score(), plain.coins * 2)


func test_boosts_that_make_no_sense_are_ignored() -> void:
	var content := _content()
	var odd := {"shield_seconds": -5, "magnet_seconds": "long", "coin_points": NAN, "fly": 9.0}
	var run := RunnerRun.create(content, 1, odd)
	check_near(run.shield_length(), content.shield_seconds)
	check_near(run.magnet_length(), content.magnet_seconds)
	check_eq(run.score(), 0)


func test_progress_is_saved_and_restored() -> void:
	var content := _content()
	var progress := RunnerProgress.create(content)
	progress.deposit(500)
	progress.buy(&"long_magnet")
	progress.buy(&"long_magnet")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(progress.to_dictionary()))
	var restored := RunnerProgress.restore(content, saved)
	check(restored.is_ok(), restored.message())
	var again: RunnerProgress = restored.value()
	check_eq(again.bank, progress.bank)
	check_eq(again.level(&"long_magnet"), 2)
	check_eq(again.boosts(), progress.boosts())


func test_a_save_that_does_not_fit_is_refused() -> void:
	var content := _content()
	var cases := [
		{"bank": -1, "levels": {}},
		{"bank": 10, "levels": {"jetpack": 1}},
		{"bank": 10, "levels": {"long_shield": 99}},
		{"bank": 10, "levels": {"long_shield": 0}},
		{"bank": "plenty", "levels": {}},
		{"bank": 10},
	]
	for saved: Dictionary in cases:
		var restored := RunnerProgress.restore(content, saved)
		check_eq(restored.code(), &"save_incompatible", str(saved))


func test_upgrades_in_the_content_are_checked() -> void:
	var base := {"chunks": [{"id": "plain", "rows": ["..."]}]}
	var good := base.duplicate(true)
	good["upgrades"] = [
		{"id": "a", "name": "A", "description": "More.", "effect": "magnet_seconds", "costs": [5]}
	]
	check(RunnerDefinitions.from_dictionary(good).is_ok())
	check(RunnerDefinitions.from_dictionary(base).is_ok(), "a game need not sell anything")
	var bad := base.duplicate(true)
	bad["upgrades"] = [
		{"id": "a", "name": "A", "description": "More.", "effect": "wings", "costs": [5]},
		{"id": "b", "name": "B", "description": "More.", "effect": "head_start", "costs": []},
		{"id": "b", "name": "B", "description": "More.", "effect": "head_start", "costs": [0]},
	]
	var outcome := RunnerDefinitions.from_dictionary(bad)
	var problems := "\n".join(outcome.details().get("problems", []))
	check(problems.contains("effect must be one of"), problems)
	check(problems.contains("costs must not be empty"), problems)
