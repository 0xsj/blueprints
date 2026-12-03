class_name TestCase
extends RefCounted
## Base class for a headless test file.
##
## Name the file [code]test_*.gd[/code], put it in a [code]tests[/code]
## directory, extend this class and write methods that start with
## [code]test_[/code]. Each method runs on a fresh instance. The contract is
## contracts/behavior/testing.md.

var _checks: int = 0
var _failures: PackedStringArray = PackedStringArray()


func check(condition: bool, message: String = "condition was false") -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


## Passes when both values have the same type and compare equal.
func check_eq(actual: Variant, expected: Variant, label: String = "") -> void:
	_checks += 1
	if typeof(actual) == typeof(expected) and actual == expected:
		return
	var prefix := "" if label.is_empty() else label + ": "
	var wanted := "%s (%s)" % [var_to_str(expected), type_string(typeof(expected))]
	var got := "%s (%s)" % [var_to_str(actual), type_string(typeof(actual))]
	_failures.append("%sexpected %s, got %s" % [prefix, wanted, got])


func check_near(
	actual: float, expected: float, tolerance: float = 1e-9, label: String = ""
) -> void:
	_checks += 1
	if is_finite(actual) and absf(actual - expected) <= tolerance:
		return
	var prefix := "" if label.is_empty() else label + ": "
	_failures.append("%sexpected %s ± %s, got %s" % [prefix, expected, tolerance, actual])


func check_count() -> int:
	return _checks


func failures() -> PackedStringArray:
	return _failures
