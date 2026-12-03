extends TestCase

const DIRECTORY := "user://_test_data"


func _write(file_name: String, content: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var path := DIRECTORY.path_join(file_name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()
	return path


func _clear() -> void:
	var directory := DirAccess.open(DIRECTORY)
	if directory == null:
		return
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(DIRECTORY)


func test_load_json() -> void:
	var loaded := DefinitionReader.load_json(_write("good.json", '{"name": "Island", "size": 3}'))
	check(loaded.is_ok(), "an object loads")
	check_eq(loaded.value()["name"], "Island")

	check_eq(
		DefinitionReader.load_json(DIRECTORY.path_join("none.json")).code(),
		DefinitionReader.MISSING
	)
	var broken := DefinitionReader.load_json(_write("broken.json", '{\n  "name": \n}'))
	check_eq(broken.code(), DefinitionReader.INVALID)
	check(broken.message().contains("line"), "a syntax error names its line: %s" % broken.message())
	check_eq(
		DefinitionReader.load_json(_write("list.json", "[1, 2]")).code(),
		DefinitionReader.INVALID,
		"the top level must be an object"
	)
	_clear()


func test_good_values_are_returned() -> void:
	var reader := DefinitionReader.new()
	var source := {
		"name": "Cottage",
		"base": 2.0,
		"speed": 1.5,
		"offered": false,
		"color": "#c8553d",
		"kind": "terrain",
		"tags": ["a"],
		"map": {"width": 8},
	}
	check_eq(reader.text(source, "name", "b"), "Cottage")
	check_eq(reader.whole(source, "base", "b", 0, 10, 0), 2)
	check_near(reader.number(source, "speed", "b", 0.0, 5.0, 1.0), 1.5)
	check_eq(reader.flag(source, "offered", "b", true), false)
	check_eq(reader.color(source, "color", "b", Color.WHITE), Color.html("#c8553d"))
	check_eq(reader.choice(source, "kind", "b", ["terrain", "building"], "building"), "terrain")
	check_eq(reader.list(source, "tags", "b"), ["a"])
	check_eq(reader.object(source, "map", "b"), {"width": 8})
	check_eq(reader.entry({"x": 1}, "b"), {"x": 1})
	check(not reader.has_problems(), "nothing is wrong: %s" % [reader.problems()])
	check_eq(reader.outcome("built").value(), "built")


func test_bad_values_fall_back_and_are_all_reported() -> void:
	var reader := DefinitionReader.new()
	var source := {
		"name": "",
		"base": 2.5,
		"big": 99,
		"speed": "fast",
		"offered": "yes",
		"color": "reddish",
		"kind": "weather",
		"tags": "a",
		"none": [],
		"map": [],
	}
	check_eq(reader.text(source, "name", "b[0]", "unnamed"), "unnamed")
	check_eq(reader.whole(source, "base", "b[0]", 0, 10, 1), 1)
	check_eq(reader.whole(source, "big", "b[0]", 0, 10, 1), 1)
	check_near(reader.number(source, "speed", "b[0]", 0.0, 5.0, 1.0), 1.0)
	check_eq(reader.flag(source, "offered", "b[0]", true), true)
	check_eq(reader.color(source, "color", "b[0]", Color.WHITE), Color.WHITE)
	check_eq(reader.choice(source, "kind", "b[0]", ["terrain", "building"], "building"), "building")
	check_eq(reader.list(source, "tags", "b[0]"), [])
	check_eq(reader.list(source, "none", "b[0]"), [])
	check_eq(reader.object(source, "map", "b[0]"), {})
	check_eq(reader.entry("text", "b[1]"), {})
	check_eq(reader.problems().size(), 11, "one problem per bad value")
	var text := "\n".join(reader.problems())
	for expected: String in [
		"b[0]: name must be a non-empty string",
		"b[0]: base must be a whole number from 0 to 10",
		"b[0]: big must be a whole number from 0 to 10",
		"b[0]: speed must be a number from 0.0 to 5.0",
		"b[0]: offered must be true or false",
		"b[0]: color must be a hex colour",
		"b[0]: kind must be one of: terrain, building",
		"b[0]: tags must be a list",
		"b[0]: none must not be empty",
		"b[0]: map must be an object",
		"b[1]: must be an object",
	]:
		check(text.contains(expected), "reports: %s" % expected)

	var result := reader.outcome("ignored")
	check_eq(result.code(), DefinitionReader.INVALID)
	check_eq(result.details()["problems"].size(), 11)
	check(result.message().contains("11 problem"), "the message counts the problems")


func test_missing_keys() -> void:
	var reader := DefinitionReader.new()
	check_eq(reader.text({}, "name", "x", "none"), "none")
	check_eq(reader.whole({}, "count", "x", 0, 5, 3), 3)
	check_eq(reader.list({}, "items", "x"), [])
	check_eq(reader.object({}, "map", "x"), {})
	check_eq(reader.problems().size(), 4, "required keys are reported when missing")
	check("\n".join(reader.problems()).contains("x: name is required"), "with their location")

	var lenient := DefinitionReader.new()
	check_eq(lenient.text({}, "name", "x", "none", false), "none")
	check_eq(lenient.whole({}, "count", "x", 0, 5, 3, false), 3)
	check_eq(lenient.flag({}, "offered", "x", true), true, "flags are optional by default")
	check_eq(lenient.color({}, "color", "x", Color.RED), Color.RED, "so are colours")
	check_eq(lenient.list({}, "items", "x", false), [])
	check_eq(lenient.object({}, "map", "x", false), {})
	check(not lenient.has_problems(), "optional keys may be absent")


func test_whole_numbers_at_their_limits() -> void:
	var reader := DefinitionReader.new()
	check_eq(reader.whole({"n": 0}, "n", "x", 0, 5, 9), 0)
	check_eq(reader.whole({"n": 5}, "n", "x", 0, 5, 9), 5)
	check_eq(reader.whole({"n": -1}, "n", "x", 0, 5, 9), 9)
	check_eq(reader.whole({"n": 6}, "n", "x", 0, 5, 9), 9)
	check_eq(reader.whole({"n": INF}, "n", "x", 0, 5, 9), 9)
	check_eq(reader.whole({"n": "3"}, "n", "x", 0, 5, 9), 9)
	check_eq(reader.whole({"n": true}, "n", "x", 0, 5, 9), 9)
	check_eq(reader.problems().size(), 5)


func test_empty_lists_can_be_allowed() -> void:
	var reader := DefinitionReader.new()
	check_eq(reader.list({"items": []}, "items", "x", true, true), [])
	check(not reader.has_problems(), "an empty list is fine when allowed")


func test_callers_can_add_their_own_problems() -> void:
	var reader := DefinitionReader.new()
	reader.problem("packs[1]", "unknown building 'castle'")
	check_eq(Array(reader.problems()), ["packs[1]: unknown building 'castle'"])
	check(reader.outcome(null).is_failure(), "and they fail the result")
