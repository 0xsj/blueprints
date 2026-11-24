class_name Outcome
extends RefCounted
## The result of an operation that can fail in an expected way.
##
## Expected failures are returned as values with a stable code, so callers
## branch on them instead of parsing log output. Build one with
## [method success] or [method failure]; the contract is
## contracts/behavior/kernel.md.

var _ok: bool
var _value: Variant
var _code: StringName
var _message: String
var _details: Dictionary


func _init(
	ok: bool = true,
	value: Variant = null,
	code: StringName = &"",
	message: String = "",
	details: Dictionary = {}
) -> void:
	_ok = ok
	_value = value
	_code = code
	_message = message
	_details = details.duplicate(true)


static func success(value: Variant = null) -> Outcome:
	return Outcome.new(true, value)


## An empty code is replaced with [code]unknown[/code] so a failure always
## has something to branch on.
static func failure(
	code: StringName, message: String = "", details: Dictionary = {}
) -> Outcome:
	var admitted := code if code != &"" else &"unknown"
	return Outcome.new(false, null, admitted, message, details)


func is_ok() -> bool:
	return _ok


func is_failure() -> bool:
	return not _ok


## The success value, or [code]null[/code] for a failure.
func value() -> Variant:
	return _value


func value_or(fallback: Variant) -> Variant:
	return _value if _ok else fallback


## The failure code, or an empty name for a success.
func code() -> StringName:
	return _code


func message() -> String:
	return _message


## A copy of the failure details; changing it does not change this outcome.
func details() -> Dictionary:
	return _details.duplicate(true)
