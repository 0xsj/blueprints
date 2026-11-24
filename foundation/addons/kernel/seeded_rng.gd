class_name SeededRng
extends RefCounted
## A deterministic random stream: PCG32 (XSH-RR 64/32), implemented here.
##
## Game rules draw from this instead of Godot's global functions so a seed
## reproduces a run exactly, on any device and across engine upgrades. The
## algorithm is owned by this repository so another runtime can reproduce the
## same stream. The contract is contracts/behavior/kernel.md.

const _MULTIPLIER := 6364136223846793005
const _MASK_32 := 0xFFFFFFFF
const _RANGE_32 := 4294967296

var _state: int = 0
var _increment: int = 1


func _init(seed_value: int = 0, stream: int = 0) -> void:
	reseed(seed_value, stream)


## Restarts the stream. Streams with the same seed and different [param stream]
## values are independent sequences.
func reseed(seed_value: int, stream: int = 0) -> void:
	_state = 0
	_increment = (stream << 1) | 1
	next_u32()
	_state += seed_value
	next_u32()


## The next value in 0…4294967295.
func next_u32() -> int:
	var old := _state
	# 64-bit signed multiplication wraps, which is the modular arithmetic PCG needs.
	_state = old * _MULTIPLIER + _increment
	var xorshifted := _shift_right(_shift_right(old, 18) ^ old, 27) & _MASK_32
	var rotation := _shift_right(old, 59)
	var rotated := (xorshifted >> rotation) | (xorshifted << ((32 - rotation) & 31))
	return rotated & _MASK_32


## The next value in 0 (inclusive) to 1 (exclusive).
func next_float() -> float:
	return next_u32() / float(_RANGE_32)


## A uniformly distributed integer from [param low] to [param high], both
## inclusive. Returns [param low] when [param high] is not greater. Spans wider
## than 4294967296 values are narrowed to that many, starting at [param low].
func range_int(low: int, high: int) -> int:
	if high <= low:
		return low
	var span := high - low + 1
	if span <= 0 or span > _RANGE_32:
		span = _RANGE_32
	# Reject the low remainder so every result is equally likely.
	var threshold := (_RANGE_32 - span) % span
	var drawn := next_u32()
	while drawn < threshold:
		drawn = next_u32()
	return low + (drawn % span)


## True with the given probability. Values outside 0…1 and non-finite values
## behave as never (at or below 0, or not finite) or always (at or above 1).
## One value is always drawn, so the stream position does not depend on the
## probability.
func chance(probability: float) -> bool:
	var drawn := next_float()
	if not is_finite(probability):
		return false
	return drawn < probability


## A uniformly chosen element, or [code]null[/code] for an empty array. An
## empty array draws nothing.
func pick(items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[range_int(0, items.size() - 1)]


## Shuffles [param items] in place (Fisher–Yates).
func shuffle(items: Array) -> void:
	for index in range(items.size() - 1, 0, -1):
		var other := range_int(0, index)
		var held: Variant = items[index]
		items[index] = items[other]
		items[other] = held


## The stream position, for saving. Values are decimal strings because JSON
## numbers cannot hold every 64-bit integer.
func snapshot() -> Dictionary:
	return {"state": str(_state), "increment": str(_increment)}


## Resumes from a [method snapshot]. Returns false and leaves the stream
## unchanged when the snapshot is not one this class produced.
func restore(saved: Dictionary) -> bool:
	var state_text: Variant = saved.get("state")
	var increment_text: Variant = saved.get("increment")
	if not (state_text is String and increment_text is String):
		return false
	if not (_is_int64_text(state_text) and _is_int64_text(increment_text)):
		return false
	var state := (state_text as String).to_int()
	var increment := (increment_text as String).to_int()
	if increment & 1 == 0:
		return false
	_state = state
	_increment = increment
	return true


## True for the exact text [method snapshot] writes: an optional minus sign and
## digits, with no leading zeros, inside the 64-bit signed range. Checked as
## text because converting out-of-range text reports an engine error.
static func _is_int64_text(text: String) -> bool:
	var negative := text.begins_with("-")
	var digits := text.substr(1) if negative else text
	if digits.is_empty() or digits.length() > 19:
		return false
	for index in digits.length():
		var character := digits.unicode_at(index)
		if character < 48 or character > 57:
			return false
	if digits.length() > 1 and digits.begins_with("0"):
		return false
	if negative and digits == "0":
		return false
	if digits.length() < 19:
		return true
	# Equal-length digit strings order the same way as the numbers they spell.
	var limit := "9223372036854775808" if negative else "9223372036854775807"
	return digits <= limit


## A logical (zero-filling) right shift; GDScript's >> keeps the sign bit.
static func _shift_right(value: int, bits: int) -> int:
	return (value >> bits) & ((1 << (64 - bits)) - 1)
