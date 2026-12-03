class_name Haptics
extends RefCounted
## Short vibrations for touch feedback. Does nothing on devices without a
## vibration motor. The contract is contracts/behavior/feel.md.

enum Kind { LIGHT, MEDIUM, HEAVY, SUCCESS, ERROR }

## When false, [method pulse] does nothing.
var enabled := true


## How long and how strongly a kind of pulse vibrates. Unknown kinds get the
## light pulse.
static func pattern(kind: Kind) -> Dictionary:
	match kind:
		Kind.MEDIUM:
			return {"milliseconds": 22, "amplitude": 0.6}
		Kind.HEAVY:
			return {"milliseconds": 38, "amplitude": 1.0}
		Kind.SUCCESS:
			return {"milliseconds": 45, "amplitude": 0.7}
		Kind.ERROR:
			return {"milliseconds": 70, "amplitude": 0.9}
	return {"milliseconds": 12, "amplitude": 0.35}


## Vibrates once. Returns whether a vibration was requested.
func pulse(kind: Kind) -> bool:
	if not enabled:
		return false
	var chosen := pattern(kind)
	Input.vibrate_handheld(chosen["milliseconds"], chosen["amplitude"])
	return true
