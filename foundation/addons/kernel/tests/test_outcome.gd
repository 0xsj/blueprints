extends TestCase


func test_success_carries_value() -> void:
	var outcome := Outcome.success(7)
	check(outcome.is_ok(), "success is ok")
	check(not outcome.is_failure(), "success is not a failure")
	check_eq(outcome.value(), 7)
	check_eq(outcome.value_or(1), 7)
	check_eq(outcome.code(), &"")


func test_failure_carries_code_and_details() -> void:
	var outcome := Outcome.failure(&"not_enough_coins", "Need 5 more.", {"missing": 5})
	check(outcome.is_failure(), "failure is a failure")
	check_eq(outcome.value(), null)
	check_eq(outcome.value_or(3), 3)
	check_eq(outcome.code(), &"not_enough_coins")
	check_eq(outcome.message(), "Need 5 more.")
	check_eq(outcome.details(), {"missing": 5})


func test_empty_code_becomes_unknown() -> void:
	check_eq(Outcome.failure(&"").code(), &"unknown")


func test_details_are_isolated() -> void:
	var source := {"items": [1, 2]}
	var outcome := Outcome.failure(&"blocked", "", source)
	source["items"].append(3)
	outcome.details()["items"].append(4)
	check_eq(outcome.details(), {"items": [1, 2]})
