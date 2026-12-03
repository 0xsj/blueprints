class_name AnalyticsLog
extends RefCounted
## What has happened in a game, held until it is sent somewhere, and only
## while the player has agreed to share it. It keeps a fixed number of
## records and makes each one small and plain: no nested values, no long
## text. The contract is contracts/behavior/analytics.md.

const MAX_RECORDS := 200
const MAX_DETAILS := 12
const MAX_TEXT := 64

## Nothing is recorded while this is false, and turning it off forgets what
## was waiting.
var consent := false:
	set(value):
		consent = value
		if not value:
			_records.clear()

var _records: Array[Dictionary] = []
var _dropped := 0


## Notes an event at [param seconds] into the session. Returns false, noting
## nothing, without consent or for an empty event name.
func record(event: StringName, details: Dictionary, seconds: float) -> bool:
	if not consent or event == &"":
		return false
	_records.append(
		{
			"event": String(event).left(MAX_TEXT),
			"at": snappedf(maxf(seconds, 0.0), 0.1),
			"details": tidy(details)
		}
	)
	while _records.size() > MAX_RECORDS:
		_records.pop_front()
		_dropped += 1
	return true


## How many records are waiting to be sent.
func pending() -> int:
	return _records.size()


## How many records were thrown away, oldest first, because nothing took
## them in time.
func dropped() -> int:
	return _dropped


## Hands over up to [param most] records, oldest first, and forgets them.
func take(most: int = MAX_RECORDS) -> Array[Dictionary]:
	var count := clampi(most, 0, _records.size())
	var batch := _records.slice(0, count)
	_records = _records.slice(count)
	return batch


## Details made safe to send: at most MAX_DETAILS of them, keys as text,
## values that are true or false, numbers, or text cut to MAX_TEXT. Anything
## else, such as a list or an object, is left out.
static func tidy(details: Dictionary) -> Dictionary:
	var kept := {}
	for key: Variant in details:
		if kept.size() >= MAX_DETAILS:
			break
		var value: Variant = details[key]
		var name := str(key).left(MAX_TEXT)
		if value is bool or value is int:
			kept[name] = value
		elif value is float:
			if is_finite(value):
				kept[name] = value
		elif value is String or value is StringName:
			kept[name] = String(value).left(MAX_TEXT)
	return kept
