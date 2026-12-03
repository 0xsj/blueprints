extends TestCase
## The die model and the turns that show its faces are made in different
## places; these tests hold them together.

const DIE_PATH := "res://art/models/die.glb"
const _TOP := 0.153
const _PIPS_ON_A_DIE := 21
const _MOMENTS: Array[StringName] = [
	&"land",
	&"claim",
	&"raise",
	&"charge",
	&"coins",
	&"event",
	&"shield",
	&"power",
	&"sale",
	&"out",
	&"win",
	&"confetti"
]


## The corners of every pip, which are the model's dark surface.
func _pip_corners() -> PackedVector3Array:
	var corners := PackedVector3Array()
	var model := LookModels.instantiate(DIE_PATH)
	check(model != null, "the die model loads")
	if model == null:
		return corners
	var mesh := LookModels.first_mesh(model)
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as BaseMaterial3D
		if material != null and material.albedo_color.get_luminance() < 0.2:
			corners.append_array(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	model.free()
	return corners


func test_each_face_comes_up_when_asked_for() -> void:
	var corners := _pip_corners()
	var outer := 0
	for corner in corners:
		if maxf(absf(corner.x), maxf(absf(corner.y), absf(corner.z))) > _TOP:
			outer += 1
	check(outer > 0 and outer % _PIPS_ON_A_DIE == 0, "the model has 21 pips alike")
	var per_pip := outer / _PIPS_ON_A_DIE
	for face in range(1, 7):
		for index in 2:
			var turned := BoardView.die_basis(face, index)
			var on_top := 0
			for corner in corners:
				if (turned * corner).y > _TOP:
					on_top += 1
			check_eq(on_top, face * per_pip, "face %d shows %d pips" % [face, face])


func test_pieces_and_buildings_have_something_to_repaint() -> void:
	for model_name: String in ["piece", "stake", "building_1", "building_2", "building_3"]:
		var model := LookModels.instantiate(BoardView.MODEL_PATH % model_name)
		check(model != null, "%s loads" % model_name)
		if model == null:
			continue
		check(LookModels.has_tint(model), "%s has a surface in the tint colour" % model_name)
		model.free()


func test_every_hero_and_space_kind_has_a_model() -> void:
	var loaded := BoardDefinitions.load_file("res://data/board.json")
	check(loaded.is_ok(), "the shipped board loads")
	if loaded.is_failure():
		return
	var definitions: BoardDefinitions = loaded.value()
	for id in definitions.hero_ids:
		check(ResourceLoader.exists(BoardView.MODEL_PATH % ("piece_%s" % id)), "piece for %s" % id)
	for kind in BoardDefinitions.SPACE_KINDS:
		if kind != "property":
			check(
				ResourceLoader.exists(BoardView.MODEL_PATH % ("space_%s" % kind)),
				"marker for %s" % kind
			)


## The shipped board with four seats, the first two owning a property each.
func _table() -> BoardGame:
	var definitions: BoardDefinitions = BoardDefinitions.load_file("res://data/board.json").value()
	var seats := []
	for index in 4:
		var hero: StringName = definitions.hero_ids[index % definitions.hero_ids.size()]
		seats.append({"hero": hero, "name": "Seat %d" % index, "bot": true})
	var game: BoardGame = BoardGame.create(definitions, 7, seats).value()
	for action in 60:
		game.play_suggested()
	return game


func _view_of(game: BoardGame) -> BoardView:
	var view := BoardView.new()
	SceneHarness.add(view)
	view.show_game(game)
	return view


func _owned_space(game: BoardGame) -> int:
	for index in game.definitions.spaces.size():
		if game.space(index).get("owner", BoardGame.NO_ONE) != BoardGame.NO_ONE:
			return index
	return BoardGame.NO_ONE


func test_a_board_that_is_laid_out_arrives_without_a_flourish() -> void:
	var game := _table()
	check(_owned_space(game) != BoardGame.NO_ONE, "somebody owns something by now")
	var view := _view_of(game)
	for kind in _MOMENTS:
		check_eq(view.shown(kind), 0, "%s is not shown for what was already there" % kind)
	SceneHarness.close(view)


func test_each_kind_of_report_has_its_own_show() -> void:
	var game := _table()
	var view := _view_of(game)
	var owned := _owned_space(game)
	var entry := func(kind: StringName, who: int, at: int) -> Dictionary:
		return {"kind": kind, "player": who, "space": at}
	view.show_event(game, entry.call(&"buy", 0, owned))
	check_eq(view.shown(&"claim"), 1, "buying raises dust in the buyer's colour")
	view.show_event(game, entry.call(&"upgrade", 0, owned))
	check_eq(view.shown(&"raise"), 1, "upgrading sparkles")
	view.show_event(game, entry.call(&"rent", 1, owned))
	check_eq([view.shown(&"charge"), view.shown(&"coins")], [1, 1], "rent is paid in coins")
	view.show_event(game, entry.call(&"tax", 1, 0))
	view.show_event(game, entry.call(&"lap", 2, 0))
	check_eq(view.shown(&"coins"), 3, "tax and lap money fly too")
	view.show_event(game, entry.call(&"event", 2, 0))
	check_eq(view.shown(&"event"), 1)
	view.show_event(game, entry.call(&"shield", 3, owned))
	check_eq(view.shown(&"shield"), 1)
	view.show_event(game, entry.call(&"power", 3, BoardGame.NO_ONE))
	check_eq(view.shown(&"power"), 1)
	view.show_event(game, entry.call(&"sale", 0, owned))
	check_eq(view.shown(&"sale"), 1)
	view.show_event(game, entry.call(&"out", 0, BoardGame.NO_ONE))
	check_eq(view.shown(&"out"), 1)
	view.show_event(game, entry.call(&"over", game.standings()[0], BoardGame.NO_ONE))
	check_eq([view.shown(&"win"), view.shown(&"confetti")], [1, 3], "the winner gets confetti")

	var before := view.get_child_count()
	view.show_event(game, entry.call(&"pass", 0, owned))
	view.show_event(game, entry.call(&"buy", 0, BoardGame.NO_ONE))
	view.show_event(game, entry.call(&"rent", 9, owned))
	view.show_event(game, entry.call(&"tax", BoardGame.NO_ONE, 0))
	view.show_event(game, entry.call(&"sale", 0, game.definitions.spaces.size()))
	view.show_event(game, {})
	check_eq(view.get_child_count(), before, "what has no place on the board shows nothing")
	SceneHarness.close(view)


func test_a_piece_raises_dust_where_it_lands() -> void:
	var game := _table()
	var view := _view_of(game)
	view.show_landing(0)
	check_eq(view.shown(&"land"), 1, "dust where it comes down")
	view.show_landing(-1)
	view.show_landing(9)
	check_eq(view.shown(&"land"), 1, "and none for a piece that is not there")
	SceneHarness.close(view)


func test_nothing_moves_with_reduced_motion() -> void:
	var game := _table()
	var view := _view_of(game)
	view.set_still(true)
	var before := view.get_child_count()
	var owned := _owned_space(game)
	for kind: StringName in [&"buy", &"upgrade", &"rent", &"tax", &"lap", &"event"]:
		view.show_event(game, {"kind": kind, "player": 0, "space": owned})
	for kind: StringName in [&"shield", &"power", &"sale", &"out", &"over"]:
		view.show_event(game, {"kind": kind, "player": 0, "space": owned})
	var stops: Array[int] = [1, 2]
	view.move_piece(1, stops)
	view.show_landing(1)
	for kind in _MOMENTS:
		check_eq(view.shown(kind), 0, "%s is not shown" % kind)
	check_eq(view.get_child_count(), before, "and nothing was added to the board")
	SceneHarness.close(view)
