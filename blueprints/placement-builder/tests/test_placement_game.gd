extends TestCase

const DATA_PATH := "res://data/placement.json"

# A hand-made island: forest on the left, a sand strip and water on the right.
const ROWS: Array[String] = [
	"~~~~~~~~~~",
	"~ffgggg.~~",
	"~ffgggg.~~",
	"~ggggggr~~",
	"~gggggg.~~",
	"~gggggg.~~",
	"~~~~~~~~~~",
]


func _definitions(overrides: Dictionary = {}) -> PlacementDefinitions:
	var data := {
		"thresholds": {"first": 10, "growth": 5},
		"starting_pack": "start",
		"buildings":
		[
			{
				"id": "cottage",
				"name": "Cottage",
				"terrains": ["grass", "sand"],
				"base": 2,
				"radius": 2,
				"bonuses":
				[
					{"kind": "building", "target": "cottage", "points": 1},
					{"kind": "building", "target": "well", "points": 3},
				],
			},
			{
				"id": "well",
				"name": "Well",
				"terrains": ["grass"],
				"base": 3,
				"radius": 2,
				"bonuses": [{"kind": "building", "target": "well", "points": -6}],
			},
			{
				"id": "sawmill",
				"name": "Sawmill",
				"terrains": ["grass"],
				"base": 1,
				"radius": 2,
				"bonuses": [{"kind": "terrain", "target": "forest", "points": 1, "limit": 3}],
			},
		],
		"packs":
		[
			{
				"id": "start",
				"name": "Start",
				"offered": false,
				"contents": {"cottage": 3, "well": 2, "sawmill": 1},
			},
			{"id": "more", "name": "More", "contents": {"cottage": 2}},
			{"id": "wells", "name": "Wells", "contents": {"well": 1}},
			{"id": "late", "name": "Late", "min_level": 5, "contents": {"sawmill": 1}},
		],
	}
	data.merge(overrides, true)
	return PlacementDefinitions.from_dictionary(data).value()


func _game(overrides: Dictionary = {}) -> PlacementGame:
	var map: IslandMap = IslandMap.from_rows(PackedStringArray(ROWS)).value()
	return PlacementGame.create_on(_definitions(overrides), map, 1)


func test_starts_with_the_starting_pack() -> void:
	var game := _game()
	check_eq(game.phase, PlacementGame.Phase.PLACING)
	check_eq(game.score, 0)
	check_eq(game.level, 0)
	check_eq(game.hand(), {&"cottage": 3, &"well": 2, &"sawmill": 1})
	check_eq(game.hand_total(), 6)
	check_eq(game.next_threshold(), 10)


func test_base_score_and_building_bonus() -> void:
	var game := _game()
	var first := game.place(&"cottage", Vector2i(4, 3))
	check_eq(first.value()["total"], 2, "a lone cottage scores its base")
	var second := game.preview(&"cottage", Vector2i(5, 3))
	check_eq(second.value()["total"], 3, "a neighbouring cottage adds one")
	var far := game.preview(&"cottage", Vector2i(4, 5))
	check_eq(far.value()["total"], 3, "distance 2 is within radius 2")
	var diagonal := game.preview(&"cottage", Vector2i(6, 5))
	check_eq(diagonal.value()["total"], 2, "distance 2.8 is outside radius 2")


func test_preview_changes_nothing() -> void:
	var game := _game()
	game.preview(&"cottage", Vector2i(4, 3))
	check_eq(game.score, 0)
	check_eq(game.hand_count(&"cottage"), 3)
	check_eq(game.placed().size(), 0)


func test_parts_explain_the_score() -> void:
	var game := _game()
	game.place(&"well", Vector2i(4, 3))
	game.place(&"cottage", Vector2i(4, 4))
	var parts: Array = game.preview(&"cottage", Vector2i(5, 3)).value()["parts"]
	check_eq(parts.size(), 3)
	check_eq(parts[0]["label"], "Cottage")
	check_eq(parts[0]["points"], 2)
	check_eq(parts[1]["label"], "Cottage")
	check_eq(parts[1]["points"], 1)
	check_eq(parts[1]["cells"], [Vector2i(4, 4)] as Array[Vector2i])
	check_eq(parts[2]["label"], "Well")
	check_eq(parts[2]["points"], 3)


func test_negative_bonus() -> void:
	var game := _game()
	game.place(&"well", Vector2i(3, 3))
	check_eq(game.preview(&"well", Vector2i(4, 3)).value()["total"], -3)


func test_terrain_bonus_respects_its_limit() -> void:
	var game := _game()
	# (3, 2) has four forest cells within radius 2, but only three count.
	check_eq(game.preview(&"sawmill", Vector2i(3, 2)).value()["total"], 4)
	# (6, 4) has no forest in reach.
	check_eq(game.preview(&"sawmill", Vector2i(6, 4)).value()["total"], 1)


func test_refusals() -> void:
	var game := _game()
	check_eq(game.place(&"castle", Vector2i(4, 3)).code(), &"unknown_building")
	check_eq(game.place(&"cottage", Vector2i(40, 3)).code(), &"out_of_bounds")
	check_eq(game.place(&"cottage", Vector2i(0, 0)).code(), &"wrong_terrain")
	check_eq(game.place(&"well", Vector2i(7, 1)).code(), &"wrong_terrain")
	check_eq(game.place(&"cottage", Vector2i(1, 1)).code(), &"wrong_terrain")
	game.place(&"sawmill", Vector2i(6, 4))
	check_eq(game.place(&"cottage", Vector2i(6, 4)).code(), &"occupied")
	check_eq(game.place(&"sawmill", Vector2i(5, 4)).code(), &"not_in_hand")
	check_eq(game.score, 1, "refused placements score nothing")
	check_eq(game.placed().size(), 1)


func test_reaching_a_threshold_offers_packs() -> void:
	var game := _game()
	game.place(&"well", Vector2i(4, 3))
	game.place(&"cottage", Vector2i(4, 4))
	check_eq(game.score, 8)
	check_eq(game.phase, PlacementGame.Phase.PLACING)
	var result := game.place(&"cottage", Vector2i(5, 3))
	check_eq(result.value()["total"], 6)
	check_eq(result.value()["levels_gained"], 1)
	check_eq(game.score, 14)
	check_eq(game.level, 1)
	check_eq(game.phase, PlacementGame.Phase.CHOOSING)
	var offers := game.offers()
	check_eq(offers.size(), 2)
	var ids := [String(offers[0]["id"]), String(offers[1]["id"])]
	ids.sort()
	check_eq(ids, ["more", "wells"], "only eligible, offered packs appear")
	check_eq(game.place(&"cottage", Vector2i(5, 4)).code(), &"wrong_phase")
	check_eq(game.next_threshold(), 25)


func test_choosing_a_pack_fills_the_hand() -> void:
	var game := _game()
	game.place(&"well", Vector2i(4, 3))
	game.place(&"cottage", Vector2i(4, 4))
	game.place(&"cottage", Vector2i(5, 3))
	check_eq(game.choose_pack(5).code(), &"invalid_choice")
	check_eq(game.choose_pack(-1).code(), &"invalid_choice")
	var before := game.hand_total()
	var chosen := game.choose_pack(0)
	check(chosen.is_ok(), "choice accepted")
	var added := 0
	for id: StringName in chosen.value()["contents"]:
		added += chosen.value()["contents"][id]
	check_eq(game.hand_total(), before + added)
	check_eq(game.phase, PlacementGame.Phase.PLACING)
	check_eq(game.choose_pack(0).code(), &"wrong_phase")


func test_several_levels_at_once_give_several_choices() -> void:
	var game := _game({"thresholds": {"first": 1, "growth": 0}})
	var result := game.place(&"well", Vector2i(4, 3))
	check_eq(result.value()["levels_gained"], 3)
	for round_index in 3:
		check_eq(game.phase, PlacementGame.Phase.CHOOSING, "choice %d" % round_index)
		game.choose_pack(0)
	check_eq(game.phase, PlacementGame.Phase.PLACING)


func test_an_empty_hand_ends_the_run() -> void:
	var game := _game({"thresholds": {"first": 500, "growth": 0}})
	var cells: Array[Vector2i] = [
		Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(3, 4), Vector2i(4, 4)
	]
	var order: Array[StringName] = [&"cottage", &"cottage", &"cottage", &"well", &"well"]
	for index in cells.size():
		check(game.place(order[index], cells[index]).is_ok(), "placement %d" % index)
		check_eq(game.phase, PlacementGame.Phase.PLACING)
	check(game.place(&"sawmill", Vector2i(5, 4)).is_ok(), "last placement")
	check_eq(game.phase, PlacementGame.Phase.OVER)
	check_eq(game.place(&"cottage", Vector2i(6, 4)).code(), &"wrong_phase")
	check_eq(game.best_placement(), {})


func test_no_room_ends_the_run() -> void:
	var map: IslandMap = IslandMap.from_rows(PackedStringArray(["~~~", "~g~", "~~~"])).value()
	var game := PlacementGame.create_on(_definitions({"thresholds": {"first": 500}}), map, 1)
	check_eq(game.phase, PlacementGame.Phase.PLACING)
	game.place(&"cottage", Vector2i(1, 1))
	check_eq(game.phase, PlacementGame.Phase.OVER, "cells are full although the hand is not")
	check(game.hand_total() > 0, "buildings remain in hand")


func test_best_placement_is_the_highest_preview() -> void:
	var game := _game()
	game.place(&"well", Vector2i(4, 3))
	var best := game.best_placement()
	check_eq(best["id"], &"cottage")
	check_eq(best["total"], 5)
	check_eq(game.preview(best["id"], best["cell"]).value()["total"], 5)


func test_same_seed_gives_the_same_run() -> void:
	var content: PlacementDefinitions = PlacementDefinitions.load_file(DATA_PATH).value()
	var first := _autoplay(PlacementGame.create(content, 2026))
	var second := _autoplay(PlacementGame.create(content, 2026))
	check_eq(first, second)
	check(first["moves"] > 7, "the run went beyond the starting hand")


func test_autoplay_finishes_on_many_seeds() -> void:
	var content: PlacementDefinitions = PlacementDefinitions.load_file(DATA_PATH).value()
	for seed_value in range(1, 9):
		var summary := _autoplay(PlacementGame.create(content, seed_value))
		check(summary["finished"], "seed %d reaches the end" % seed_value)
		check(summary["score"] > 0, "seed %d scores" % seed_value)


## Plays greedily, always taking the first pack, and reports what happened.
func _autoplay(game: PlacementGame) -> Dictionary:
	var moves := 0
	while game.phase != PlacementGame.Phase.OVER and moves < 2000:
		if game.phase == PlacementGame.Phase.CHOOSING:
			game.choose_pack(0)
			continue
		var best := game.best_placement()
		if best.is_empty() or game.place(best["id"], best["cell"]).is_failure():
			break
		moves += 1
	return {
		"finished": game.phase == PlacementGame.Phase.OVER,
		"moves": moves,
		"score": game.score,
		"level": game.level,
		"rows": game.map.to_rows(),
	}


## What a save file holds: the dictionary after a trip through JSON text.
func _through_json(game: PlacementGame) -> Dictionary:
	return JSON.parse_string(JSON.stringify(game.to_dictionary()))


func test_a_saved_run_continues_exactly() -> void:
	var content: PlacementDefinitions = PlacementDefinitions.load_file(DATA_PATH).value()
	for stop_after: int in [0, 3, 9, 20]:
		var original := PlacementGame.create(content, 77)
		var moves := 0
		while moves < stop_after and original.phase == PlacementGame.Phase.PLACING:
			var best := original.best_placement()
			original.place(best["id"], best["cell"])
			moves += 1
		var outcome := PlacementGame.restore(content, _through_json(original))
		check(outcome.is_ok(), "restore after %d moves: %s" % [stop_after, outcome.message()])
		if outcome.is_failure():
			continue
		var restored: PlacementGame = outcome.value()
		check_eq(restored.phase, original.phase, "phase after %d moves" % stop_after)
		check_eq(restored.score, original.score)
		check_eq(restored.hand(), original.hand())
		check_eq(restored.offers(), original.offers())
		check_eq(restored.placed(), original.placed())
		check_eq(restored.run_seed, 77)
		check_eq(_autoplay(restored), _autoplay(original), "the rest of the run is identical")


func test_a_finished_run_restores_as_finished() -> void:
	var content: PlacementDefinitions = PlacementDefinitions.load_file(DATA_PATH).value()
	var game := PlacementGame.create(content, 5)
	_autoplay(game)
	var restored: PlacementGame = PlacementGame.restore(content, _through_json(game)).value()
	check_eq(restored.phase, PlacementGame.Phase.OVER)
	check_eq(restored.score, game.score)


func test_damaged_saves_are_refused() -> void:
	var game := _game()
	game.place(&"well", Vector2i(4, 3))
	game.place(&"cottage", Vector2i(4, 4))
	var good := _through_json(game)
	check(PlacementGame.restore(game.definitions, good).is_ok(), "the undamaged save restores")
	var damage := {
		"no rows": func(d: Dictionary) -> void: d.erase("rows"),
		"ragged rows": func(d: Dictionary) -> void: d["rows"][1] = "~",
		"seed as number": func(d: Dictionary) -> void: d["seed"] = 1,
		"bad rng": func(d: Dictionary) -> void: d["rng"] = {"state": "x", "increment": "1"},
		"fractional score": func(d: Dictionary) -> void: d["score"] = 1.5,
		"negative level": func(d: Dictionary) -> void: d["level"] = -1,
		"unknown phase": func(d: Dictionary) -> void: d["phase"] = "paused",
		"unknown building in hand": func(d: Dictionary) -> void: d["hand"]["castle"] = 1,
		"zero count in hand": func(d: Dictionary) -> void: d["hand"]["cottage"] = 0,
		"offer while placing": func(d: Dictionary) -> void: d["offers"] = ["more"],
		"choosing without offers": func(d: Dictionary) -> void: d["phase"] = "choosing",
		"placed off the map": func(d: Dictionary) -> void: d["placed"][0]["x"] = 99,
		"placed on water": func(d: Dictionary) -> void: d["placed"][0]["x"] = 0,
		"two on one cell": func(d: Dictionary) -> void: d["placed"][1] = d["placed"][0].duplicate(),
		"unknown placed building": func(d: Dictionary) -> void: d["placed"][0]["id"] = "castle",
	}
	for label: String in damage:
		var copy := good.duplicate(true)
		(damage[label] as Callable).call(copy)
		var outcome := PlacementGame.restore(game.definitions, copy)
		check_eq(outcome.code(), &"save_incompatible", label)


func test_a_save_from_other_content_is_refused() -> void:
	var game := _game()
	game.place(&"sawmill", Vector2i(3, 2))
	var saved := _through_json(game)
	var without_sawmill := _definitions()
	check(PlacementGame.restore(without_sawmill, saved).is_ok(), "same content restores")
	var shipped: PlacementDefinitions = PlacementDefinitions.load_file(DATA_PATH).value()
	saved["hand"]["hut"] = 1
	check_eq(PlacementGame.restore(shipped, saved).code(), &"save_incompatible")
