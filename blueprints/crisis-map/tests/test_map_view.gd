extends TestCase
## What the map shows of a season, and what it shows happening.

const DATA_PATH := "res://data/crisis.json"


func _season() -> CrisisGame:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	return CrisisGame.create(content, 2026)


func _view_of(game: CrisisGame) -> CrisisMapView:
	var view := CrisisMapView.new()
	SceneHarness.add(view)
	view.show_game(game)
	return view


## Runs the season until somewhere burns, and returns where.
func _first_fire(game: CrisisGame) -> int:
	for tick in 4000:
		for index in game.map.size():
			if game.region(index)["burning"]:
				return index
		game.step()
	return HexMap.NONE


func test_every_terrain_and_the_crew_have_a_model() -> void:
	var game := _season()
	var names: Array[StringName] = [&"burned", &"crew"]
	names.append_array(game.definitions.terrains.keys())
	for id in names:
		var model := LookModels.instantiate(CrisisMapView.MODEL_PATH % id)
		check(model != null, "%s has a model" % id)
		if model != null:
			model.free()


func test_a_board_that_is_laid_out_arrives_without_a_flourish() -> void:
	var game := _season()
	var burning := _first_fire(game)
	check(burning != HexMap.NONE, "a fire starts")
	game.assign_crew(burning)
	var view := _view_of(game)
	for kind: StringName in [&"flare", &"crew", &"sparks", &"alarm"]:
		check_eq(view.shown(kind), 0, "%s is not shown for what was already there" % kind)
	SceneHarness.close(view)


func test_a_new_fire_leaps_up_and_a_crew_drops_in() -> void:
	var game := _season()
	var view := _view_of(game)
	var burning := _first_fire(game)
	view.refresh(game)
	check_eq(view.shown(&"flare"), 1, "the fire leaps up once")
	view.refresh(game)
	check_eq(view.shown(&"flare"), 1, "and not again while it burns")
	game.assign_crew(burning)
	view.refresh(game)
	check_eq(view.shown(&"crew"), 1, "the crew drops in")
	SceneHarness.close(view)


func test_each_kind_of_moment_has_its_own_show() -> void:
	var game := _season()
	var view := _view_of(game)
	view.show_event(&"ignition", 0)
	check_eq([view.shown(&"sparks"), view.shown(&"alarm")], [1, 1])
	view.show_event(&"spread", 1)
	check_eq([view.shown(&"sparks"), view.shown(&"alarm")], [2, 2])
	view.show_event(&"out", 0)
	check_eq(view.shown(&"steam"), 1)
	view.show_event(&"burned", 0)
	view.show_event(&"town_lost", 1)
	check_eq(view.shown(&"ash"), 2)
	view.show_firebreak(2)
	check_eq(view.shown(&"dust"), 1)
	view.show_water_drop(1)
	check_eq(view.shown(&"splash"), 1)
	var before := view.get_child_count()
	view.show_event(&"event", 0)
	view.show_event(&"upgrade", HexMap.NONE)
	view.show_event(&"ignition", HexMap.NONE)
	view.show_event(&"ignition", game.map.size())
	view.show_water_drop(-3)
	view.show_firebreak(game.map.size() + 4)
	check_eq(view.get_child_count(), before, "what has no place on the map shows nothing")
	SceneHarness.close(view)


func test_nothing_moves_with_reduced_motion() -> void:
	var game := _season()
	var view := _view_of(game)
	view.set_still(true)
	var before := view.get_child_count()
	var burning := _first_fire(game)
	game.assign_crew(burning)
	view.refresh(game)
	view.show_event(&"ignition", burning)
	view.show_event(&"town_lost", burning)
	view.show_water_drop(burning)
	view.show_firebreak(0)
	for kind: StringName in [&"flare", &"crew", &"sparks", &"alarm", &"ash", &"splash", &"dust"]:
		check_eq(view.shown(kind), 0, "%s is not shown" % kind)
	check_eq(view.get_child_count(), before, "and nothing was added to the board")
	SceneHarness.close(view)


func test_a_burning_tile_darkens_with_its_heat() -> void:
	var game := _season()
	var view := _view_of(game)
	var burning := _first_fire(game)
	var tiles: Array = SceneHarness.peek(view, &"_tiles")
	var cool: Color = (tiles[burning] as MeshInstance3D).material_override.albedo_color
	for tick in 12:
		game.step()
	view.refresh(game)
	if game.region(burning)["burning"]:
		var hot: Color = (tiles[burning] as MeshInstance3D).material_override.albedo_color
		check(hot.get_luminance() < cool.get_luminance(), "the ground scorches as it heats")
	SceneHarness.close(view)
