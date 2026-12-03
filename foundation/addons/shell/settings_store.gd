class_name SettingsStore
extends RefCounted
## Player settings: named switches, sliders and choices with defaults, kept
## inside their limits and saved through a SaveStore.
##
## The game defines only the settings it actually acts on, then listens to
## [signal changed]. The contract is contracts/behavior/shell.md.

signal changed(key: StringName, value: Variant)

const SAVE_VERSION := 1
const DEFAULT_SLOT := &"settings"
const TOGGLE := &"toggle"
## How a slider's value is written for the player.
const PERCENT := &"percent"
const MILLISECONDS := &"milliseconds"
const SHOWN: Array[StringName] = [PERCENT, MILLISECONDS]
const SLIDER := &"slider"
const CHOICE := &"choice"

var _definitions: Dictionary = {}
var _order: Array[StringName] = []
var _values: Dictionary = {}


## Defines an on/off setting. Defining a key again replaces it.
func define_toggle(key: StringName, label: String, default_value: bool) -> void:
	_define(key, {"kind": TOGGLE, "label": label, "default": default_value})


## Defines a setting from [param lowest] to [param highest]. A default outside
## that range is clamped into it; limits in the wrong order are swapped.
## [param shown] says how its value is written beside its label: PERCENT,
## as a share of the way from lowest to highest, or MILLISECONDS, for a
## value in seconds, with its sign.
func define_slider(
	key: StringName,
	label: String,
	default_value: float,
	lowest: float = 0.0,
	highest: float = 1.0,
	shown: StringName = PERCENT
) -> void:
	var low := minf(lowest, highest)
	var high := maxf(lowest, highest)
	_define(
		key,
		{
			"kind": SLIDER,
			"label": label,
			"default": clampf(default_value, low, high),
			"min": low,
			"max": high,
			"shown": shown if SHOWN.has(shown) else PERCENT,
		}
	)


## Defines a setting that is one of a fixed list of text options. An empty
## list is ignored; a default that is not in the list becomes the first option.
## [param labels] says how an option is shown where its own text will not
## do; an option without one is shown capitalised.
func define_choice(
	key: StringName, label: String, default_value: String, options: Array, labels: Dictionary = {}
) -> void:
	var listed: Array[String] = []
	for option: Variant in options:
		if option is String and not listed.has(option):
			listed.append(option)
	if listed.is_empty():
		return
	var chosen := default_value if listed.has(default_value) else listed[0]
	var shown := {}
	for option in listed:
		if labels.get(option) is String and not (labels[option] as String).is_empty():
			shown[option] = labels[option]
	_define(
		key, {"kind": CHOICE, "label": label, "default": chosen, "options": listed, "labels": shown}
	)


## A slider's value as the player reads it: "60%", or "+30 ms". Empty for
## a setting that is not a slider.
func shown_value(key: StringName) -> String:
	var entry: Dictionary = _definitions.get(key, {})
	if entry.get("kind") != SLIDER:
		return ""
	var now: float = _values[key]
	if entry["shown"] == MILLISECONDS:
		var thousandths := int(round(now * 1000.0))
		return "0 ms" if thousandths == 0 else "%+d ms" % thousandths
	var span: float = entry["max"] - entry["min"]
	return "%d%%" % int(round((now - entry["min"]) / span * 100.0)) if span > 0.0 else "0%"


## How an option of a choice is shown to the player.
func option_label(key: StringName, option: String) -> String:
	var labels: Dictionary = (_definitions.get(key, {}) as Dictionary).get("labels", {})
	return labels.get(option, option.capitalize())


## Defines a setting from a description: a dictionary with key, kind, label
## and default, plus min and max for a slider or options for a choice. This is
## how addons hand a game the settings they understand. Returns false for a
## description that cannot be used.
func define(entry: Dictionary) -> bool:
	var key: Variant = entry.get("key")
	var label: Variant = entry.get("label")
	var default_value: Variant = entry.get("default")
	if not (key is StringName and label is String):
		return false
	match entry.get("kind"):
		TOGGLE:
			if default_value is bool:
				define_toggle(key, label, default_value)
				return true
		SLIDER:
			if default_value is float or default_value is int:
				var shown: Variant = entry.get("shown", PERCENT)
				define_slider(
					key,
					label,
					default_value,
					entry.get("min", 0.0),
					entry.get("max", 1.0),
					shown if shown is StringName else PERCENT
				)
				return true
		CHOICE:
			if default_value is String and entry.get("options") is Array:
				var labels: Variant = entry.get("labels")
				define_choice(
					key,
					label,
					default_value,
					entry["options"],
					labels if labels is Dictionary else {}
				)
				return _definitions.has(key)
	return false


## Setting keys in the order they were defined.
func keys() -> Array[StringName]:
	return _order.duplicate()


## A copy of a setting's definition: kind, label, default, and min and max
## for a slider or options for a choice. Empty for an unknown key.
func definition(key: StringName) -> Dictionary:
	return (_definitions.get(key, {}) as Dictionary).duplicate()


## The current value, or null for an unknown key.
func value(key: StringName) -> Variant:
	return _values.get(key)


## Changes a setting. Returns false, changing nothing, for an unknown key or a
## value of the wrong kind. Slider values are clamped. [signal changed] is
## emitted only when the stored value actually changes.
func set_value(key: StringName, new_value: Variant) -> bool:
	var admitted: Variant = _admit(key, new_value)
	if admitted == null:
		return false
	if _values[key] != admitted:
		_values[key] = admitted
		changed.emit(key, admitted)
	return true


func reset() -> void:
	for key in _order:
		set_value(key, _definitions[key]["default"])


## Reads saved settings. Unknown keys and unusable values in the file are
## ignored, leaving those settings as they were. A missing file is not a
## failure; anything else that stops the read is returned.
func load_from(store: SaveStore, slot: StringName = DEFAULT_SLOT) -> Outcome:
	var loaded := store.read(slot)
	if loaded.is_failure():
		return Outcome.success() if loaded.code() == &"save_missing" else loaded
	var saved: Dictionary = loaded.value()["data"]
	for key in _order:
		if saved.has(String(key)):
			set_value(key, saved[String(key)])
	return Outcome.success()


func save_to(store: SaveStore, slot: StringName = DEFAULT_SLOT) -> Outcome:
	var data := {}
	for key in _order:
		data[String(key)] = _values[key]
	return store.write(slot, data)


func _define(key: StringName, entry: Dictionary) -> void:
	if not _definitions.has(key):
		_order.append(key)
	_definitions[key] = entry
	_values[key] = entry["default"]


## The value as it would be stored, or null when it cannot be used.
func _admit(key: StringName, new_value: Variant) -> Variant:
	if not _definitions.has(key):
		return null
	var entry: Dictionary = _definitions[key]
	if entry["kind"] == TOGGLE:
		return new_value if new_value is bool else null
	if entry["kind"] == CHOICE:
		var known: bool = new_value is String and (entry["options"] as Array).has(new_value)
		return new_value if known else null
	var is_number: bool = new_value is float or new_value is int
	if not is_number or not is_finite(new_value):
		return null
	return clampf(new_value, entry["min"], entry["max"])
