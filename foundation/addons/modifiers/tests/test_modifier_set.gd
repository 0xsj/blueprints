extends TestCase

const ADD := ModifierSet.Op.ADD
const SCALE := ModifierSet.Op.SCALE
const MULTIPLY := ModifierSet.Op.MULTIPLY


func test_no_modifiers_leaves_the_base() -> void:
	var mods := ModifierSet.new()
	check_near(mods.value_of(&"speed", 4.0), 4.0)
	check_eq(mods.count(), 0)


func test_operations_combine_in_a_fixed_order() -> void:
	var mods := ModifierSet.new()
	mods.add(&"boots", &"speed", ADD, 2.0)
	mods.add(&"training", &"speed", SCALE, 0.5)
	mods.add(&"potion", &"speed", MULTIPLY, 2.0)
	# (4 + 2) × (1 + 0.5) × 2
	check_near(mods.value_of(&"speed", 4.0), 18.0)
	check_near(mods.value_of(&"armour", 4.0), 4.0, 1e-9, "other stats are untouched")


func test_order_added_does_not_matter() -> void:
	var first := ModifierSet.new()
	first.add(&"a", &"x", MULTIPLY, 3.0)
	first.add(&"b", &"x", ADD, 1.0)
	first.add(&"c", &"x", SCALE, 0.25)
	var second := ModifierSet.new()
	second.add(&"c", &"x", SCALE, 0.25)
	second.add(&"b", &"x", ADD, 1.0)
	second.add(&"a", &"x", MULTIPLY, 3.0)
	check_near(first.value_of(&"x", 2.0), second.value_of(&"x", 2.0))


func test_scales_add_up_and_multipliers_compound() -> void:
	var mods := ModifierSet.new()
	mods.add(&"a", &"x", SCALE, 0.2)
	mods.add(&"b", &"x", SCALE, 0.3)
	check_near(mods.value_of(&"x", 10.0), 15.0, 1e-9, "20% and 30% make 50%")
	mods.add(&"c", &"x", MULTIPLY, 2.0)
	mods.add(&"d", &"x", MULTIPLY, 2.0)
	check_near(mods.value_of(&"x", 10.0), 60.0, 1e-9, "two doublings make four times")


func test_scale_cannot_turn_a_value_negative() -> void:
	var mods := ModifierSet.new()
	mods.add(&"curse", &"x", SCALE, -3.0)
	check_near(mods.value_of(&"x", 10.0), 0.0)


func test_unusable_modifiers_are_refused() -> void:
	var mods := ModifierSet.new()
	check(not mods.add(&"", &"x", ADD, 1.0), "empty source")
	check(not mods.add(&"a", &"", ADD, 1.0), "empty stat")
	check(not mods.add(&"a", &"x", ADD, NAN), "non-finite value")
	check(not mods.add(&"a", &"x", ADD, INF), "infinite value")
	check(not mods.add(&"a", &"x", MULTIPLY, -1.0), "negative multiplier")
	check(not mods.add(&"a", &"x", ADD, 1.0, -5), "negative duration")
	check_eq(mods.count(), 0)
	check(mods.add(&"a", &"x", MULTIPLY, 0.0), "a zero multiplier is allowed")


func test_removing_a_source_removes_all_its_changes() -> void:
	var mods := ModifierSet.new()
	mods.add(&"upgrade", &"x", ADD, 5.0)
	mods.add(&"upgrade", &"y", ADD, 1.0)
	mods.add(&"other", &"x", ADD, 2.0)
	check(mods.has_source(&"upgrade"), "the source is present")
	check_eq(mods.sources(), [&"upgrade", &"other"] as Array[StringName])
	check_eq(mods.remove_source(&"upgrade"), 2)
	check(not mods.has_source(&"upgrade"), "and then gone")
	check_near(mods.value_of(&"x", 0.0), 2.0)
	check_eq(mods.remove_source(&"upgrade"), 0, "removing it again removes nothing")


func test_limits_hold_the_total() -> void:
	var mods := ModifierSet.new()
	mods.set_limit(&"chance", 1.0, 0.0)
	mods.add(&"a", &"chance", ADD, 5.0)
	check_near(mods.value_of(&"chance", 0.5), 1.0, 1e-9, "bounds given backwards still work")
	mods.add(&"b", &"chance", MULTIPLY, 0.0)
	mods.add(&"c", &"chance", ADD, -100.0)
	check_near(mods.value_of(&"chance", 0.5), 0.0)
	mods.set_limit(&"chance", NAN, 1.0)
	check_near(mods.value_of(&"chance", 0.5), 0.0, 1e-9, "a non-finite limit is ignored")


func test_non_finite_base_is_returned_unchanged() -> void:
	var mods := ModifierSet.new()
	mods.add(&"a", &"x", ADD, 1.0)
	check(is_nan(mods.value_of(&"x", NAN)), "a non-finite base stays as it is")


func test_breakdown_explains_the_total() -> void:
	var mods := ModifierSet.new()
	mods.add(&"boots", &"speed", ADD, 2.0)
	mods.add(&"training", &"speed", SCALE, 0.5)
	mods.add(&"shield", &"armour", ADD, 9.0)
	var result := mods.breakdown(&"speed", 4.0)
	check_near(result["base"], 4.0)
	check_near(result["added"], 2.0)
	check_near(result["scale"], 0.5)
	check_near(result["multiplier"], 1.0)
	check_near(result["total"], 9.0)
	check_eq(result["parts"].size(), 2, "only changes to this stat are listed")
	check_eq(result["parts"][0]["source"], &"boots")
	result["parts"][0]["value"] = 100.0
	check_near(mods.value_of(&"speed", 4.0), 9.0, 1e-9, "the breakdown is a copy")


func test_timed_modifiers_expire() -> void:
	var mods := ModifierSet.new()
	mods.add(&"heatwave", &"spread", MULTIPLY, 2.0, 3)
	mods.add(&"upgrade", &"spread", ADD, 1.0)
	check_eq(mods.advance(2), [] as Array[StringName], "nothing has run out yet")
	check_near(mods.value_of(&"spread", 1.0), 4.0)
	check_eq(mods.advance(1), [&"heatwave"] as Array[StringName])
	check_near(mods.value_of(&"spread", 1.0), 2.0, 1e-9, "the permanent change remains")
	check_eq(mods.advance(100), [] as Array[StringName], "permanent changes never expire")
	check_eq(mods.advance(0), [] as Array[StringName])
	check_eq(mods.advance(-4), [] as Array[StringName])


func test_a_source_ends_only_when_all_its_changes_have() -> void:
	var mods := ModifierSet.new()
	mods.add(&"storm", &"spread", MULTIPLY, 0.5, 2)
	mods.add(&"storm", &"income", ADD, -1.0, 5)
	check_eq(mods.advance(2), [] as Array[StringName], "one of its changes is still running")
	check_near(mods.value_of(&"spread", 1.0), 1.0)
	check_eq(mods.advance(3), [&"storm"] as Array[StringName])


func test_add_all_is_all_or_nothing() -> void:
	var mods := ModifierSet.new()
	var good := (
		mods
		. add_all(
			&"upgrade",
			[
				{"stat": "crew_power", "op": "scale", "value": 0.25},
				{"stat": "income", "op": "add", "value": 2, "ticks": 4.0},
			]
		)
	)
	check(good.is_ok(), "valid descriptions are added")
	check_eq(good.value(), 2)
	check_near(mods.value_of(&"crew_power", 4.0), 5.0)

	for bad: Variant in [
		{"stat": "x", "op": "divide", "value": 1},
		{"stat": "", "op": "add", "value": 1},
		{"stat": "x", "op": "add", "value": "lots"},
		{"stat": "x", "op": "add", "value": 1, "ticks": 1.5},
		{"stat": "x", "op": "add", "value": 1, "ticks": -1},
		{"stat": "x", "op": "multiply", "value": -2},
		{"op": "add", "value": 1},
		"not an object",
	]:
		var outcome := mods.add_all(&"broken", [{"stat": "ok", "op": "add", "value": 1}, bad])
		check_eq(outcome.code(), ModifierSet.INVALID, "refused: %s" % [bad])
		check_eq(outcome.details(), {"index": 1})
	check(not mods.has_source(&"broken"), "nothing from a failed call is kept")
	check_eq(mods.count(), 2)
	check_eq(
		mods.add_all(&"", [{"stat": "x", "op": "add", "value": 1}]).code(), ModifierSet.INVALID
	)


func test_save_and_restore() -> void:
	var mods := ModifierSet.new()
	mods.add(&"upgrade", &"income", ADD, 2.0)
	mods.add(&"heatwave", &"spread", MULTIPLY, 1.5, 7)
	mods.advance(2)
	var text := JSON.stringify(mods.to_array())
	var copy := ModifierSet.new()
	check(copy.restore(JSON.parse_string(text)), "a saved set restores")
	check_near(copy.value_of(&"income", 1.0), 3.0)
	check_near(copy.value_of(&"spread", 2.0), 3.0)
	check_eq(copy.advance(5), [&"heatwave"] as Array[StringName], "remaining time is kept")

	check(not copy.restore([{"source": "a", "stat": "x", "op": "nope", "value": 1}]), "bad op")
	check(not copy.restore([{"stat": "x", "op": "add", "value": 1}]), "missing source")
	check(not copy.restore(["text"]), "not an object")
	check_near(copy.value_of(&"income", 1.0), 3.0, 1e-9, "a failed restore changes nothing")
	check(copy.restore([]), "an empty save clears the set")
	check_eq(copy.count(), 0)


func test_the_set_has_a_size_limit() -> void:
	var mods := ModifierSet.new()
	for index in ModifierSet.MAX_MODIFIERS:
		mods.add(&"many", &"x", ADD, 1.0)
	check(not mods.add(&"one_more", &"x", ADD, 1.0), "a full set refuses more")
	check_eq(
		mods.add_all(&"more", [{"stat": "x", "op": "add", "value": 1}]).code(), ModifierSet.INVALID
	)
	check_near(mods.value_of(&"x", 0.0), float(ModifierSet.MAX_MODIFIERS))
