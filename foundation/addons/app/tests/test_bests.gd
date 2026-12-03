extends TestCase

const DIRECTORY := "user://_test_bests"


func _bests() -> Bests:
	var bests := Bests.new()
	bests.define(&"score", "Score")
	bests.define(&"time", "Fastest run", false)
	return bests


func test_kinds_are_defined_once_and_in_order() -> void:
	var bests := _bests()
	check_eq(bests.ids(), [&"score", &"time"] as Array[StringName])
	check_eq(bests.describe(&"time"), {"id": &"time", "title": "Fastest run", "higher": false})
	check(bests.describe(&"nothing").is_empty())
	check(not bests.define(&"score", "Again"), "an id is used once")
	check(not bests.define(&"", "Nameless"))
	check(not bests.define(&"untitled", ""))
	for index in Bests.MAX_KINDS + 4:
		bests.define(StringName("more%d" % index), "More")
	check_eq(bests.ids().size(), Bests.MAX_KINDS)


func test_the_first_result_is_the_best_and_only_a_better_one_replaces_it() -> void:
	var bests := _bests()
	var beaten: Array = []
	bests.beaten.connect(func(id: StringName, value: int) -> void: beaten.append([id, value]))
	check(not bests.has(&"score"))
	check_eq(bests.best(&"score", -1), -1)
	var first := bests.submit(&"score", 40)
	check(first["new_best"] and first["first"], "the first result is a best")
	check_eq(first["previous"], 40)
	var worse := bests.submit(&"score", 30)
	check(not worse["new_best"] and not worse["first"])
	check_eq(worse["previous"], 40)
	var same := bests.submit(&"score", 40)
	check(not same["new_best"], "equalling the best is not beating it")
	var better := bests.submit(&"score", 55)
	check(better["new_best"] and not better["first"])
	check_eq([better["previous"], bests.best(&"score")], [40, 55])
	check_eq(beaten, [[&"score", 40], [&"score", 55]], "each new best is announced once")


func test_lower_is_better_where_the_game_says_so() -> void:
	var bests := _bests()
	bests.submit(&"time", 90)
	check(not bests.submit(&"time", 120)["new_best"])
	check(bests.submit(&"time", 75)["new_best"], "a faster time beats a slower one")
	check_eq(bests.best(&"time"), 75)


func test_what_nobody_defined_is_not_kept() -> void:
	var bests := _bests()
	check_eq(bests.submit(&"mystery", 5), {"known": false})
	check(not bests.has(&"mystery"))
	var huge := bests.submit(&"score", Bests.MAX_VALUE * 5)
	check_eq(huge["value"], Bests.MAX_VALUE, "a result is kept within bounds")


func test_a_results_screen_gets_a_line_only_when_there_is_something_to_compare() -> void:
	var bests := _bests()
	check_eq(Bests.line(bests.submit(&"score", 40)), "", "nothing to say about a first result")
	check_eq(Bests.line(bests.submit(&"score", 25)), "Your best is 40")
	check_eq(Bests.line(bests.submit(&"score", 60)), "New best! It was 40")
	check_eq(Bests.line(bests.submit(&"mystery", 60)), "")
	check_eq(Bests.line({}), "")


func test_bests_survive_a_save_and_bad_saves_are_ignored() -> void:
	var bests := _bests()
	bests.submit(&"score", 55)
	bests.submit(&"time", 75)
	var again := _bests()
	again.restore(JSON.parse_string(JSON.stringify(bests.to_dictionary())))
	check_eq([again.best(&"score"), again.best(&"time")], [55, 75])
	check(not again.submit(&"score", 50)["new_best"], "and still have to be beaten")
	for bad: Variant in [null, 7, "score", [1, 2], {"score": "high"}, {"score": 1.5}]:
		var fresh := _bests()
		fresh.restore(bad)
		check(not fresh.has(&"score"), "a bad save holds nothing: %s" % [bad])
	var partial := _bests()
	partial.restore({"score": 12.0, "gone": 99, "time": NAN})
	check_eq(partial.best(&"score"), 12)
	check(not partial.has(&"gone") and not partial.has(&"time"))
	partial.clear()
	check(not partial.has(&"score") and partial.ids().size() == 2, "clearing keeps the kinds")


func _clear() -> void:
	var directory := DirAccess.open(DIRECTORY)
	if directory == null:
		return
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(DIRECTORY)


func _app() -> GameApp:
	var app := GameApp.new()
	app.saves = SaveStore.new(1, DIRECTORY)
	app.bests.define(&"score", "Score")
	return app


func test_the_app_keeps_bests_from_one_session_to_the_next() -> void:
	_clear()
	var app := _app()
	var seen: Array = []
	app.tracked.connect(
		func(event: StringName, details: Dictionary) -> void: seen.append([event, details])
	)
	check(app.record(&"score", 40)["new_best"])
	check(seen.is_empty(), "a first result is not news")
	check(not app.record(&"score", 30)["new_best"])
	check(app.record(&"score", 70)["new_best"])
	check_eq(seen, [[GameApp.NEW_BEST, {"best": "score", "value": 70}]])
	check_eq(app.record(&"mystery", 5), {"known": false})
	app.free()

	var later := _app()
	check(not later.bests.has(&"score"), "nothing is known until it is loaded")
	later.load_bests()
	check_eq(later.bests.best(&"score"), 70, "the best is there next time")
	check_eq(Bests.line(later.record(&"score", 50)), "Your best is 70")
	later.free()

	var unsaved := _app()
	unsaved.stop_saving()
	unsaved.load_bests()
	check(not unsaved.bests.has(&"score"), "with saving off nothing is loaded")
	unsaved.record(&"score", 999)
	unsaved.free()
	var after := _app()
	after.load_bests()
	check_eq(after.bests.best(&"score"), 70, "and nothing is written")
	after.free()
	_clear()
