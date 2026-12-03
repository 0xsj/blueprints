class_name TimeAway
extends RefCounted
## Turns the time the player spent away into ticks to catch up on, and says
## what happened in words. The scene reads the clock; this only does the sums.

## Nobody is credited with more than this many seconds away at once, however
## the device's clock has been set.
const LONGEST_SECONDS := 60 * 60 * 24 * 30


## How many ticks passed between leaving and now. Nothing when either time
## is missing or the clock has gone backwards.
static func ticks(left_at: float, now: float, tick_rate: int) -> int:
	if left_at <= 0.0 or tick_rate <= 0 or not is_finite(left_at) or not is_finite(now):
		return 0
	var seconds := clampf(now - left_at, 0.0, LONGEST_SECONDS)
	return int(seconds * tick_rate)


## A length of time in words: hours and minutes, never seconds.
static func describe(seconds: int) -> String:
	var minutes := maxi(seconds, 0) / 60
	if minutes < 1:
		return TranslationServer.translate("under a minute")
	var hours := minutes / 60
	if hours < 1:
		return TranslationServer.translate("%d min") % minutes
	if hours >= 48:
		return TranslationServer.translate("%d days") % (hours / 24)
	if minutes % 60 == 0:
		return "%d h" % hours
	return TranslationServer.translate("%d h %d min") % [hours, minutes % 60]


## What to tell the player, from the result of AquariumGame.catch_up.
static func report(result: Dictionary, tick_rate: int) -> String:
	var rate := maxi(tick_rate, 1)
	var asked: int = result.get("asked", 0)
	var run: int = result.get("ticks", 0)
	var lines := PackedStringArray(
		[TranslationServer.translate("You were away for %s.") % describe(asked / rate)]
	)
	if run < asked:
		lines.append(
			(
				TranslationServer.translate("The aquarium kept going for the first %s.")
				% describe(run / rate)
			)
		)
	lines.append(TranslationServer.translate("Visitors paid %d coins.") % result.get("earned", 0))
	return "\n".join(lines)
