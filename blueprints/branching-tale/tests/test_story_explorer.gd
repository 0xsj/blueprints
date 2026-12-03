extends TestCase
## The explorer, and through it the story: every passage can be come to,
## every ending can be reached, and no reading runs out of choices.

const Small := preload("res://tests/test_story_definitions.gd")
const DATA_PATH := "res://data/story.json"


func test_the_shipped_story_holds_together() -> void:
	var story: StoryDefinitions = StoryDefinitions.load_file(DATA_PATH).value()
	var explored := StoryExplorer.explore(story)
	check(explored.is_ok())
	var found: Dictionary = explored.value()
	check((found["unreached"] as Array).is_empty(), "nothing leads to: %s" % [found["unreached"]])
	check((found["stuck"] as Array).is_empty(), "no choice is open at: %s" % [found["stuck"]])
	check_eq((found["endings"] as Dictionary).size(), story.ending_ids.size(), "every ending")
	for ending: StringName in found["endings"]:
		var choices: int = found["endings"][ending]
		check(choices >= 4, "%s takes some reading to reach: %d" % [ending, choices])


func test_every_passage_can_be_come_to_by_the_path_given() -> void:
	var story: StoryDefinitions = StoryDefinitions.load_file(DATA_PATH).value()
	var found: Dictionary = StoryExplorer.explore(story).value()
	for id in story.passage_ids:
		var run := StoryRun.create(story)
		for index: int in found["paths"][id]:
			check(run.choose(index).is_ok(), "%s: each step of the path is open" % id)
		check_eq(run.at, id)


func test_what_is_wrong_with_a_story_is_found() -> void:
	var data := Small.small()
	data["passages"].append({"id": "attic", "text": "Dust.", "ending": "Unfound"})
	data["passages"][1]["choices"].remove_at(2)
	data["stats"][0]["start"] = 2
	var story: StoryDefinitions = StoryDefinitions.from_dictionary(data).value()
	var found: Dictionary = StoryExplorer.explore(story).value()
	check_eq(
		found["unreached"], [&"cellar", &"attic"] as Array[StringName], "down is now always shut"
	)
	check_eq(
		found["stuck"],
		[&"hall"] as Array[StringName],
		"knocking makes three coins, with nobody paid"
	)
	check(not (found["endings"] as Dictionary).has(&"attic"))
	check_eq(found["endings"][&"left"], 1)
	check_eq(found["endings"][&"tower"], 2)
	check_eq(found["paths"][&"tower"], [1, 0] as Array[int])
	check(found["states"] >= 5)


func test_the_search_gives_up_past_its_limit() -> void:
	var story := Small.content()
	check_eq(StoryExplorer.explore(story, 2).code(), &"too_many")
