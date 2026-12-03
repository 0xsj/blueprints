extends TestCase


func _tips() -> Tips:
	var tips := Tips.new()
	tips.define(&"pull", "Tap a pack.")
	tips.define(&"ability", "Use an ability.")
	tips.define(&"advance", "Move on.")
	return tips


func test_tips_are_pending_in_the_order_they_were_defined() -> void:
	var tips := _tips()
	check_eq(tips.pending(), [&"pull", &"ability", &"advance"] as Array[StringName])
	check_eq(tips.text(&"ability"), "Use an ability.")
	check_eq(tips.text(&"nothing"), "")
	check(tips.has(&"pull") and not tips.has(&"nothing"))


func test_a_tip_that_is_done_is_not_shown_again() -> void:
	var tips := _tips()
	check(tips.complete(&"ability"), "done out of order")
	check(tips.done(&"ability"))
	check_eq(tips.pending(), [&"pull", &"advance"] as Array[StringName])
	check(not tips.complete(&"ability"), "twice changes nothing")
	check(not tips.complete(&"nothing"), "nor does an unknown tip")
	tips.complete(&"pull")
	tips.complete(&"advance")
	check(tips.pending().is_empty())
	tips.reset()
	check_eq(tips.pending().size(), 3, "they can all be shown again")


func test_unusable_tips_are_refused() -> void:
	var tips := _tips()
	check(not tips.define(&"", "text"))
	check(not tips.define(&"empty", ""))
	check(not tips.define(&"pull", "again"), "an id already used")
	check_eq(tips.text(&"pull"), "Tap a pack.")
	var many := Tips.new()
	for index in Tips.MAX_TIPS:
		check(many.define(StringName("tip%d" % index), "text"))
	check(not many.define(&"one_more", "text"), "the list is full")


func test_what_is_done_can_be_saved() -> void:
	var tips := _tips()
	tips.complete(&"advance")
	tips.complete(&"pull")
	var saved: Variant = JSON.parse_string(JSON.stringify(tips.to_array()))
	check_eq(saved, ["pull", "advance"], "in the order they were defined")
	var again := _tips()
	again.restore(saved)
	check_eq(again.pending(), [&"ability"] as Array[StringName])


func test_a_save_from_another_version_does_no_harm() -> void:
	var tips := _tips()
	tips.restore(["pull", "retired_tip", 7, null])
	check_eq(tips.pending(), [&"ability", &"advance"] as Array[StringName])
	tips.restore("nonsense")
	check_eq(tips.pending().size(), 3, "anything but a list means nothing is done")
	tips.restore(null)
	check_eq(tips.pending().size(), 3)
