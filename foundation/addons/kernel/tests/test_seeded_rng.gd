extends TestCase

const VECTORS_PATH := "res://addons/kernel/tests/fixtures/pcg32_vectors.json"


func test_matches_reference_vectors() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VECTORS_PATH))
	check(parsed is Dictionary, "fixture file parses")
	if not (parsed is Dictionary):
		return
	var cases: Array = parsed["cases"]
	check(not cases.is_empty(), "fixture has cases")
	for entry: Dictionary in cases:
		var rng := SeededRng.new(int(entry["seed"]), int(entry["stream"]))
		var outputs: Array = entry["outputs"]
		for index in outputs.size():
			check_eq(rng.next_u32(), int(outputs[index]), "%s output %d" % [entry["name"], index])


func test_same_seed_repeats() -> void:
	var first := SeededRng.new(1234, 5)
	var second := SeededRng.new(1234, 5)
	for index in 50:
		check_eq(first.next_u32(), second.next_u32(), "draw %d" % index)


func test_streams_differ() -> void:
	var first := SeededRng.new(1234, 1)
	var second := SeededRng.new(1234, 2)
	var same := 0
	for index in 20:
		if first.next_u32() == second.next_u32():
			same += 1
	check(same < 20, "different streams give different sequences")


func test_outputs_stay_in_range() -> void:
	var rng := SeededRng.new(99)
	for index in 500:
		var whole := rng.next_u32()
		check(whole >= 0 and whole <= 4294967295, "u32 in range")
		var unit := rng.next_float()
		check(unit >= 0.0 and unit < 1.0, "float in range")
		var bounded := rng.range_int(-3, 3)
		check(bounded >= -3 and bounded <= 3, "range_int in range")


func test_range_int_reaches_every_value() -> void:
	var rng := SeededRng.new(7)
	var seen := {}
	for index in 400:
		seen[rng.range_int(1, 6)] = true
	check_eq(seen.size(), 6, "all six faces appear")


func test_range_int_degenerate_bounds() -> void:
	var rng := SeededRng.new(7)
	check_eq(rng.range_int(4, 4), 4)
	check_eq(rng.range_int(9, 2), 9)


func test_chance_bounds() -> void:
	var rng := SeededRng.new(11)
	for index in 50:
		check(not rng.chance(0.0), "zero never happens")
		check(rng.chance(1.0), "one always happens")
		check(not rng.chance(NAN), "non-finite never happens")


func test_chance_always_draws_once() -> void:
	var first := SeededRng.new(21)
	var second := SeededRng.new(21)
	first.chance(0.0)
	second.chance(1.0)
	check_eq(first.next_u32(), second.next_u32(), "position is independent of probability")


func test_pick() -> void:
	var rng := SeededRng.new(3)
	check_eq(rng.pick([]), null)
	var options := ["a", "b", "c"]
	for index in 30:
		check(options.has(rng.pick(options)), "pick returns an element")


func test_shuffle_is_a_repeatable_permutation() -> void:
	var first := [1, 2, 3, 4, 5, 6, 7, 8]
	var second := first.duplicate()
	SeededRng.new(42).shuffle(first)
	SeededRng.new(42).shuffle(second)
	check_eq(first, second, "same seed, same order")
	var sorted := first.duplicate()
	sorted.sort()
	check_eq(sorted, [1, 2, 3, 4, 5, 6, 7, 8], "no element lost or repeated")


func test_snapshot_survives_json_and_resumes() -> void:
	var original := SeededRng.new(2026, 9)
	for index in 10:
		original.next_u32()
	var text := JSON.stringify(original.snapshot())
	var resumed := SeededRng.new()
	check(resumed.restore(JSON.parse_string(text)), "snapshot restores")
	for index in 20:
		check_eq(resumed.next_u32(), original.next_u32(), "resumed draw %d" % index)


func test_restore_refuses_bad_snapshots() -> void:
	var rng := SeededRng.new(5)
	var before := rng.snapshot()
	check(not rng.restore({}), "empty")
	check(not rng.restore({"state": 1, "increment": 3}), "numbers, not strings")
	check(not rng.restore({"state": "abc", "increment": "3"}), "not an integer")
	check(not rng.restore({"state": "1", "increment": "4"}), "even increment")
	check(
		not rng.restore({"state": "99999999999999999999999", "increment": "3"}),
		"out of 64-bit range"
	)
	check(
		not rng.restore({"state": "9223372036854775808", "increment": "3"}),
		"one above the 64-bit maximum"
	)
	check(not rng.restore({"state": "007", "increment": "3"}), "leading zeros")
	check_eq(rng.snapshot(), before, "stream unchanged after refusals")


func test_restore_accepts_64_bit_extremes() -> void:
	var rng := SeededRng.new(5)
	check(rng.restore({"state": "9223372036854775807", "increment": "1"}), "maximum")
	check_eq(rng.snapshot()["state"], "9223372036854775807")
	check(rng.restore({"state": "-9223372036854775808", "increment": "-1"}), "minimum")
	check_eq(rng.snapshot()["state"], "-9223372036854775808")
