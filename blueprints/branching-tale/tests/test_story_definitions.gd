extends TestCase

const DATA_PATH := "res://data/story.json"


static func small() -> Dictionary:
	return {
		"title": "Small",
		"start": "door",
		"stats":
		[
			{"id": "coins", "name": "Coins", "start": 1, "least": 0, "most": 3},
			{"id": "luck", "name": "Luck", "shown": false},
		],
		"passages":
		[
			{
				"id": "door",
				"text": "A door.",
				"scene": "hall",
				"mood": "day",
				"cast": ["guard"],
				"choices":
				[
					{
						"text": "Knock.",
						"to": "hall",
						"do": [{"set_flag": "knocked"}, {"stat": "coins", "add": 1}]
					},
					{
						"text": "Pay the guard.",
						"to": "hall",
						"if": [{"stat": "coins", "at_least": 1}],
						"do": [{"stat": "coins", "add": -1}, {"set_flag": "paid"}]
					},
					{"text": "Walk away.", "to": "left"},
				],
			},
			{
				"id": "hall",
				"text": "A hall.",
				"choices":
				[
					{"text": "Go up.", "to": "tower", "if": [{"flag": "paid"}]},
					{
						"text": "Go down.",
						"to": "cellar",
						"if": [{"without": "paid"}, {"stat": "coins", "at_most": 2}]
					},
					{"text": "Go back.", "to": "door", "do": [{"clear_flag": "knocked"}]},
				],
			},
			{"id": "tower", "text": "The top.", "ending": "The view"},
			{"id": "cellar", "text": "The bottom.", "ending": "The dark"},
			{"id": "left", "text": "Gone.", "ending": "Never mind"},
		],
	}


static func content() -> StoryDefinitions:
	return StoryDefinitions.from_dictionary(small()).value()


func _problems(data: Dictionary) -> String:
	var outcome := StoryDefinitions.from_dictionary(data)
	return "\n".join(outcome.details().get("problems", []))


func test_the_shipped_story_loads() -> void:
	var loaded := StoryDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), "\n".join(loaded.details().get("problems", [])))
	var story: StoryDefinitions = loaded.value()
	check(story.passage_ids.size() >= 15, "there is story enough to read")
	check(story.ending_ids.size() >= 4, "with several endings")
	check(not story.title.is_empty())
	for id in story.passage_ids:
		var passage := story.passage(id)
		check((passage["text"] as String).length() > 40, "%s says something" % id)
		check(passage["scene"] != &"" and passage["mood"] != &"", "%s is set somewhere" % id)


func test_passages_choices_and_stats_are_read() -> void:
	var story := content()
	check_eq(story.title, "Small")
	check_eq(story.start, &"door")
	check_eq(story.passage_ids.size(), 5)
	check_eq(story.ending_ids, [&"tower", &"cellar", &"left"] as Array[StringName])
	check(story.is_ending(&"tower") and not story.is_ending(&"door") and not story.is_ending(&"x"))
	var door := story.passage(&"door")
	check_eq(door["cast"], [&"guard"] as Array[StringName])
	check_eq(door["scene"], &"hall")
	var pay: Dictionary = door["choices"][1]
	check_eq(pay["to"], &"hall")
	check_eq(pay["needs"], [{"stat": &"coins", "at_least": 1}])
	check_eq(pay["does"], [{"stat": &"coins", "add": -1}, {"set_flag": &"paid"}])
	check_eq(story.passage(&"tower")["ending"], "The view")
	check(story.passage(&"none").is_empty())
	check_eq(story.stat(&"coins")["start"], 1)
	check(story.stat(&"coins")["shown"] and not story.stat(&"luck")["shown"])
	check_eq(story.stat(&"luck")["most"], 9, "bounds have defaults")
	check_eq(story.flags, [&"knocked", &"paid"] as Array[StringName], "every flag used is listed")


func test_a_story_that_does_not_hold_together_is_refused() -> void:
	var data := small()
	data["passages"][0]["choices"][2]["to"] = "nowhere"
	data["passages"][1]["choices"] = []
	data["passages"][2]["choices"] = [{"text": "On.", "to": "door"}]
	data["passages"][0]["choices"][1]["if"] = [{"stat": "gold", "at_least": 1}]
	data["passages"][0]["choices"][0]["do"] = [{"explode": true}]
	data["start"] = "attic"
	data["passages"].append(data["passages"][4].duplicate(true))
	var problems := _problems(data)
	check(problems.contains("passages[0].choices[2]: leads to no passage: 'nowhere'"), problems)
	check(
		problems.contains("passages[1]: a passage that is not an ending needs a choice"), problems
	)
	check(problems.contains("passages[2]: an ending has no choices"), problems)
	check(problems.contains("passages[0].choices[1].if[0]: unknown stat 'gold'"), problems)
	check(problems.contains("passages[0].choices[0].do[0]: an effect is"), problems)
	check(problems.contains("start names no passage: 'attic'"), problems)
	check(problems.contains("passages[5]: duplicate id 'left'"), problems)


func test_a_story_needs_an_ending() -> void:
	var data := small()
	for index in [4, 3, 2]:
		data["passages"].remove_at(index)
	data["passages"][0]["choices"] = [{"text": "In.", "to": "hall"}]
	data["passages"][1]["choices"] = [{"text": "Out.", "to": "door"}]
	check(_problems(data).contains("a story needs at least one ending"), _problems(data))
	check(StoryDefinitions.from_dictionary([]).is_failure())
	check(StoryDefinitions.load_file("res://data/none.json").is_failure())
