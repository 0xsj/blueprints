extends TestCase

const DATA_PATH := "res://data/runner.json"


func _minimal() -> Dictionary:
	return {"chunks": [{"id": "plain", "rows": ["...", ".o."]}]}


func _problems(data: Dictionary) -> String:
	var outcome := RunnerDefinitions.from_dictionary(data)
	if outcome.is_ok():
		return ""
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_content_loads() -> void:
	var loaded := RunnerDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), loaded.message())
	var content: RunnerDefinitions = loaded.value()
	check(content.chunks.size() >= 10, "there is a spread of chunks")
	check_eq(content.lanes, 3)
	for chunk in content.chunks:
		for row: Array in chunk["rows"]:
			check_eq(row.size(), content.lanes, "%s: a cell for each lane" % chunk["id"])


func test_the_least_content_gets_the_defaults() -> void:
	var loaded := RunnerDefinitions.from_dictionary(_minimal())
	check(loaded.is_ok(), loaded.message())
	var content: RunnerDefinitions = loaded.value()
	check_eq(content.lanes, 3)
	check_eq(content.chunk(&"plain")["rows"][1][1], RunnerDefinitions.Cell.COIN)
	check_eq(content.chunk(&"plain")["weight"], 1)
	check(content.chunk(&"missing").is_empty())


func test_speed_grows_with_distance_up_to_the_most() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.from_dictionary(_minimal()).value()
	check_near(content.speed_at(0.0), content.start_speed)
	check(content.speed_at(200.0) > content.start_speed)
	check_near(content.speed_at(1000000.0), content.max_speed)
	check_near(content.speed_at(-5.0), content.start_speed, 1e-9, "never slower than the start")


func test_rows_are_checked() -> void:
	var wide := _minimal()
	wide["chunks"][0]["rows"] = ["...."]
	check(_problems(wide).contains("string of 3 letters"))
	var odd := _minimal()
	odd["chunks"][0]["rows"] = [".x."]
	check(_problems(odd).contains("unknown letter 'x'"))
	var shut := _minimal()
	shut["chunks"][0]["rows"] = ["###"]
	check(_problems(shut).contains("not blocked"))
	var number := _minimal()
	number["chunks"][0]["rows"] = [7]
	check(_problems(number).contains("string of 3 letters"))


func test_chunks_are_checked() -> void:
	check(_problems({}).contains("chunks"))
	var twice := _minimal()
	twice["chunks"].append({"id": "plain", "rows": ["..."]})
	check(_problems(twice).contains("duplicate id 'plain'"))
	var late := _minimal()
	late["chunks"][0]["min_distance"] = 50
	check(_problems(late).contains("min_distance 0"), "something must be there from the start")
	check(RunnerDefinitions.from_dictionary([]).is_failure(), "a list is not definitions")


func test_numbers_are_checked() -> void:
	var slow := _minimal()
	slow["runner"] = {"start_speed": 12.0, "max_speed": 8.0}
	check(_problems(slow).contains("max_speed must not be less"))
	var tall := _minimal()
	tall["runner"] = {"jump_height": 1.0, "hurdle_height": 1.0}
	check(_problems(tall).contains("hurdle_height must be less"))
	var lanes := _minimal()
	lanes["track"] = {"lanes": 9}
	check(_problems(lanes).contains("lanes must be a whole number from 2 to 5"))
	var five := {"track": {"lanes": 5}, "chunks": [{"id": "a", "rows": ["..o.."]}]}
	check(RunnerDefinitions.from_dictionary(five).is_ok(), "five lanes take rows of five")
