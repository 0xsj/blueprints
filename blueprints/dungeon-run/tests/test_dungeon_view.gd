extends TestCase
## The models, the room layout and the content are made in different
## places; these tests hold them together.

const DATA_PATH := "res://data/dungeon.json"


func _content() -> DungeonDefinitions:
	return DungeonDefinitions.load_file(DATA_PATH).value()


func test_every_hero_and_enemy_has_a_model_to_repaint() -> void:
	var content := _content()
	var names: Array[StringName] = [&"hero", &"enemy"]
	names.append_array(content.hero_ids)
	names.append_array(content.enemy_ids)
	for id in names:
		var model := LookModels.instantiate(DungeonView.MODEL_PATH % id)
		check(model != null, "%s has a model" % id)
		if model == null:
			continue
		check(LookModels.has_tint(model), "%s has a surface in the tint colour" % id)
		model.free()


func test_anything_without_a_model_is_drawn_as_a_plain_figure() -> void:
	for hero: bool in [true, false]:
		var model := DungeonView.figure(&"nobody", Color.RED, hero)
		check(LookModels.first_mesh(model) != null, "something is drawn")
		model.free()


func test_the_scenery_has_models() -> void:
	for scenery: String in ["pillar", "torch", "rubble", "gate"]:
		var model := LookModels.instantiate(DungeonView.MODEL_PATH % scenery)
		check(model != null, "%s has a model" % scenery)
		if model != null:
			model.free()


func test_packs_wait_in_order_along_the_room() -> void:
	var spots := DungeonView.pack_spots([false, false, false, true] as Array[bool])
	check_eq(spots.size(), 4)
	for index in range(1, spots.size()):
		check(spots[index].x > spots[index - 1].x + 2.0, "pack %d is further along" % index)
	check(spots[0].z != spots[1].z, "neighbours stand on opposite sides")
	check_eq(spots[3].z, 0.0, "a boss stands in the middle")
	check(spots[0].x > 3.0, "the first pack leaves room for a fight")


func test_enemies_in_a_fight_do_not_stand_on_each_other() -> void:
	for total: int in [1, 3, 5, 8, 12]:
		var taken: Array[Vector3] = []
		for order in total:
			var spot := DungeonView.fight_spot(order, total)
			check(spot.x > 1.5, "in front of the party")
			check(absf(spot.z) < 4.0, "inside the room")
			for other in taken:
				check(spot.distance_to(other) > 1.2, "%d of %d has room" % [order, total])
			taken.append(spot)


func test_the_view_shows_the_room_the_party_is_in() -> void:
	var content := _content()
	var run: DungeonRun = DungeonRun.create(content, &"crypt", 1, content.party, 5).value()
	var view := DungeonView.new()
	view.show_run(run)
	var here := 0
	for index in run.pack_count():
		if run.pack(index)["section"] == 0:
			here += run.pack(index)["enemies"].size()
	check_eq(view.enemies_shown(), here, "every enemy of the first section")
	check(view.near_end().size.x <= view.bounds().size.x)

	for tick in 2500:
		if run.section > 0 or run.phase != DungeonRun.Phase.PLAYING:
			break
		for action in 6:
			if DungeonLeader.suggest(run).is_empty() or DungeonLeader.play(run).is_failure():
				break
		run.step()
	check_eq(run.section, 1, "the leader reaches the second section")
	view.refresh(run)
	var next := 0
	for index in run.pack_count():
		var pack := run.pack(index)
		if pack["section"] == 1:
			for id: int in pack["enemies"]:
				if run.enemy(id)["alive"]:
					next += 1
	check_eq(view.enemies_shown(), next, "the room is rebuilt for the new section")
	view.free()
