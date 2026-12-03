extends TestCase
## The models, the tank layout and the content are made in different places;
## these tests hold them together.

const DATA_PATH := "res://data/aquarium.json"
const _MOMENTS: Array[StringName] = [
	&"splash",
	&"gone",
	&"grown",
	&"badge",
	&"tank",
	&"rebuilt",
	&"well",
	&"sick",
	&"cheer",
	&"upgrade",
	&"coin"
]


func _content() -> AquariumDefinitions:
	return AquariumDefinitions.load_file(DATA_PATH).value()


func test_every_species_has_a_model_to_repaint() -> void:
	var names: Array[StringName] = [&"fish"]
	names.append_array(_content().species_ids)
	for id in names:
		var model := LookModels.instantiate(AquariumView.MODEL_PATH % id)
		check(model != null, "%s has a model" % id)
		if model == null:
			continue
		check(LookModels.has_tint(model), "%s has a surface in the tint colour" % id)
		model.free()


func test_a_species_without_a_model_is_drawn_as_the_plain_fish() -> void:
	var model := AquariumView.creature_model(&"no_such_species", Color.RED)
	check(LookModels.first_mesh(model) != null, "something is drawn")
	model.free()


func test_every_piece_of_tank_furniture_has_a_model() -> void:
	var looks: Array = AquariumView.LOOKS.values()
	looks.append(AquariumView.DEFAULT_LOOK)
	for described: Dictionary in looks:
		for furniture: String in described["decor"]:
			var model := LookModels.instantiate(AquariumView.MODEL_PATH % furniture)
			check(model != null, "%s has a model" % furniture)
			if model != null:
				model.free()


func test_every_species_has_room_to_swim_in_every_tank() -> void:
	var content := _content()
	for tank_id in content.tank_ids:
		for species_id in content.species_ids:
			var room := AquariumView.swim_room(tank_id, species_id, 1.0)
			var least := minf(room.x, minf(room.y, room.z))
			check(least >= 0.05, "a grown %s can move in a %s tank" % [species_id, tank_id])
			var water: Vector3 = AquariumView.look(tank_id)["size"]
			check(room.x < water.x * 0.5 and room.z < water.z * 0.5, "and stays inside the glass")


func test_each_row_of_tanks_shows_above_the_one_in_front() -> void:
	var content := _content()
	var tallest := 0.0
	for tank_id in content.tank_ids:
		tallest = maxf(tallest, AquariumView.tank_height(tank_id))
	var columns := AquariumView.COLUMNS
	for index in range(columns, content.max_tanks):
		var front := AquariumView.plinth_height(index - columns) + tallest
		check(AquariumView.plinth_height(index) >= front, "slot %d clears the row in front" % index)
		check(
			AquariumView.slot_position(index).z < AquariumView.slot_position(index - columns).z,
			"slot %d stands behind it" % index
		)
	check(
		AquariumView.slot_position(0).x < AquariumView.slot_position(1).x, "slots run left to right"
	)


func test_a_creature_is_drawn_larger_as_it_grows() -> void:
	var young := AquariumView.drawn_size(0, 100)
	check(young > 0.3 and young < 1.0, "a newborn is drawn small")
	check(AquariumView.drawn_size(50, 100) > young)
	check_near(AquariumView.drawn_size(100, 100), 1.0, 1e-6)
	check_near(AquariumView.drawn_size(900, 100), 1.0, 1e-6, "and no larger than full size")
	check_near(AquariumView.drawn_size(5, 0), 1.0, 1e-6, "a species that never grows is full size")


func test_the_view_shows_every_creature_in_its_tank() -> void:
	var game := AquariumGame.create(_content(), 3)
	for step in 1500:
		for action in 4:
			if game.play_suggested().is_failure():
				break
		game.step()
	check(game.tank_count() >= 2, "the keeper has more than one tank to show")
	var view := AquariumView.new()
	view.show_game(game)
	check_eq(view.slot_count(), game.definitions.max_tanks, "a slot for every tank there could be")
	for index in game.tank_count():
		var living: Array = game.tank(index)["creatures"]
		check_eq(view.shown_in(index), living.size(), "tank %d shows who lives there" % index)

	var first: Array = game.tank(0)["creatures"]
	var before := view.shown_in(0)
	game.sell_creature(first[0])
	view.refresh(game)
	check_eq(view.shown_in(0), before - 1, "a creature that is sold is taken out")

	# Rebuilding a tank keeps who lives in it.
	var kinds := game.definitions.tank_ids
	var other: StringName = kinds[-1] if game.tank(0)["kind"] != kinds[-1] else kinds[-2]
	if game.replace_tank(0, other).is_ok():
		view.refresh(game)
		check_eq(view.shown_in(0), before - 1, "a rebuilt tank keeps its creatures")
	view.free()


## An aquarium a keeper has run for a while, with coins to spare.
func _kept(ticks: int = 200) -> AquariumGame:
	var game := AquariumGame.create(_content(), 3)
	for step in ticks:
		for action in 4:
			if game.play_suggested().is_failure():
				break
		game.step()
	game.receive(100000)
	return game


func _view_of(game: AquariumGame) -> AquariumView:
	var view := AquariumView.new()
	SceneHarness.add(view)
	view.show_game(game)
	return view


func test_a_room_that_is_laid_out_arrives_without_a_flourish() -> void:
	var game := _kept()
	check(game.creature_count() > 0, "the keeper has bought something")
	var view := _view_of(game)
	game.buy_creature(game.definitions.species_ids[0], 0)
	view.refresh(game, false)
	for kind in _MOMENTS:
		check_eq(view.shown(kind), 0, "%s is not shown for what was already there" % kind)
	SceneHarness.close(view)


func test_what_changes_in_the_room_is_shown_changing() -> void:
	var game := AquariumGame.create(_content(), 3)
	game.receive(100000)
	var view := _view_of(game)
	var species: StringName = game.definitions.species_ids[0]
	var bought := game.buy_creature(species, 0)
	check(bought.is_ok(), "a creature is bought")
	view.refresh(game)
	check_eq(view.shown(&"splash"), 1, "an arrival splashes in")
	view.refresh(game)
	check_eq(view.shown(&"splash"), 1, "once")

	var kinds := game.definitions.tank_ids
	check(game.buy_tank(kinds[0]).is_ok(), "a tank is bought")
	view.refresh(game)
	check_eq(view.shown(&"tank"), 1, "a new tank drops onto its plinth")
	if game.replace_tank(1, kinds[-1]).is_ok():
		view.refresh(game)
		check_eq([view.shown(&"tank"), view.shown(&"rebuilt")], [1, 1], "a rebuilt one swells")

	var id: int = bought.value()
	for tick in 4000:
		if game.creature(id).is_empty() or game.creature(id)["adult"]:
			break
		game.feed_tank(0)
		game.clean_tank(0)
		game.step()
	if not game.creature(id).is_empty() and game.creature(id)["adult"]:
		view.refresh(game)
		check_eq(view.shown(&"grown"), 1, "a creature that has grown up sparkles")
		view.refresh(game)
		check_eq(view.shown(&"grown"), 1, "once")

	for tick in 4000:
		if view.shown(&"badge") > 0:
			break
		game.step()
		view.refresh(game)
	check(view.shown(&"badge") > 0, "a tank's badge swells when it starts to ask for something")

	if not game.creature(id).is_empty():
		game.sell_creature(id)
		view.refresh(game)
		check_eq(view.shown(&"gone"), 1, "a creature that goes leaves bubbles")
	SceneHarness.close(view)


func test_each_kind_of_report_has_its_own_show() -> void:
	var game := _kept()
	var view := _view_of(game)
	var id := game.creature_ids()[0]
	view.show_event({"kind": &"sick", "creature": id})
	check_eq(view.shown(&"sick"), 1, "illness clouds the water")
	view.show_event({"kind": &"well", "creature": id})
	check_eq(view.shown(&"well"), 1, "recovery brightens it")
	view.show_event({"kind": &"goal"})
	check_eq(view.shown(&"cheer"), 1, "a goal sends bubbles through every tank")
	view.show_event({"kind": &"upgrade"})
	check_eq(view.shown(&"upgrade"), 1, "an upgrade makes every tank swell")
	view.show_takings()
	check_eq(view.shown(&"coin"), 1, "takings lift a coin out of a tank")

	view.show_event({"kind": &"sick", "creature": -4})
	view.show_event({"kind": &"well"})
	view.show_event({"kind": &"event"})
	view.show_event({})
	check_eq([view.shown(&"sick"), view.shown(&"well")], [1, 1], "nothing for nobody")
	SceneHarness.close(view)


func test_takings_are_not_shown_over_empty_tanks() -> void:
	var game := AquariumGame.create(_content(), 3)
	var view := _view_of(game)
	view.show_takings()
	check_eq(view.shown(&"coin"), 0, "no coin where nothing lives")
	SceneHarness.close(view)


func test_nothing_is_shown_happening_with_reduced_motion() -> void:
	var game := _kept()
	var view := _view_of(game)
	view.set_still(true)
	game.buy_creature(game.definitions.species_ids[0], 0)
	game.buy_tank(game.definitions.tank_ids[0])
	game.sell_creature(game.creature_ids()[0])
	view.refresh(game)
	for kind: StringName in [&"sick", &"well", &"goal", &"upgrade"]:
		view.show_event({"kind": kind, "creature": game.creature_ids()[0]})
	view.show_takings()
	for tick in 600:
		game.step()
	view.refresh(game)
	for kind in _MOMENTS:
		check_eq(view.shown(kind), 0, "%s is not shown" % kind)
	SceneHarness.close(view)
