extends TestCase

const DIRECTORY := "user://_test_settings"

var _events: Array = []


func _settings() -> SettingsStore:
	var settings := SettingsStore.new()
	settings.define_toggle(&"reduced_motion", "Reduce motion", false)
	settings.define_slider(&"music", "Music", 0.8)
	settings.define_slider(&"zoom_speed", "Zoom speed", 1.0, 0.5, 2.0)
	settings.changed.connect(
		func(key: StringName, value: Variant) -> void: _events.append([key, value])
	)
	return settings


func _clear() -> void:
	var directory := DirAccess.open(DIRECTORY)
	if directory == null:
		return
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(DIRECTORY)


func test_defaults_and_definitions() -> void:
	var settings := _settings()
	check_eq(settings.keys(), [&"reduced_motion", &"music", &"zoom_speed"] as Array[StringName])
	check_eq(settings.value(&"reduced_motion"), false)
	check_near(settings.value(&"music"), 0.8)
	check_eq(settings.definition(&"zoom_speed")["min"], 0.5)
	check_eq(settings.definition(&"zoom_speed")["label"], "Zoom speed")
	check_eq(settings.value(&"nope"), null)
	check_eq(settings.definition(&"nope"), {})


func test_default_and_limits_are_admitted() -> void:
	var settings := SettingsStore.new()
	settings.define_slider(&"a", "A", 5.0, 0.0, 1.0)
	check_near(settings.value(&"a"), 1.0, 1e-9, "default is clamped")
	settings.define_slider(&"b", "B", 0.5, 2.0, 1.0)
	check_near(settings.definition(&"b")["min"], 1.0, 1e-9, "limits are swapped")
	check_near(settings.value(&"b"), 1.0)


func test_set_value_admits_and_reports() -> void:
	var settings := _settings()
	check(settings.set_value(&"reduced_motion", true), "toggle accepts a boolean")
	check(settings.set_value(&"music", 0.25), "slider accepts a number")
	check(settings.set_value(&"zoom_speed", 99), "out-of-range numbers are clamped")
	check_near(settings.value(&"zoom_speed"), 2.0)
	check_eq(_events.size(), 3)
	check_eq(_events[0], [&"reduced_motion", true])

	check(settings.set_value(&"music", 0.25), "setting the same value succeeds")
	check_eq(_events.size(), 3, "but reports nothing")

	check(not settings.set_value(&"reduced_motion", 1), "a toggle refuses a number")
	check(not settings.set_value(&"music", "loud"), "a slider refuses text")
	check(not settings.set_value(&"music", NAN), "a slider refuses a non-finite number")
	check(not settings.set_value(&"music", true), "a slider refuses a boolean")
	check(not settings.set_value(&"nope", true), "unknown key")
	check_eq(_events.size(), 3, "refusals report nothing")
	check_eq(settings.value(&"reduced_motion"), true)


func test_reset_restores_defaults() -> void:
	var settings := _settings()
	settings.set_value(&"reduced_motion", true)
	settings.set_value(&"music", 0.1)
	settings.reset()
	check_eq(settings.value(&"reduced_motion"), false)
	check_near(settings.value(&"music"), 0.8)


func test_settings_survive_a_save_and_load() -> void:
	_clear()
	var store := SaveStore.new(SettingsStore.SAVE_VERSION, DIRECTORY)
	var first := _settings()
	first.set_value(&"reduced_motion", true)
	first.set_value(&"zoom_speed", 1.5)
	check(first.save_to(store).is_ok(), "saved")

	var second := _settings()
	check(second.load_from(store).is_ok(), "loaded")
	check_eq(second.value(&"reduced_motion"), true)
	check_near(second.value(&"zoom_speed"), 1.5)
	check_near(second.value(&"music"), 0.8)
	_clear()


func test_a_missing_file_is_not_a_failure() -> void:
	_clear()
	var settings := _settings()
	check(settings.load_from(SaveStore.new(1, DIRECTORY)).is_ok(), "nothing saved yet is fine")
	check_eq(settings.value(&"reduced_motion"), false)
	_clear()


func test_unusable_saved_values_are_ignored() -> void:
	_clear()
	var store := SaveStore.new(1, DIRECTORY)
	store.write(
		SettingsStore.DEFAULT_SLOT,
		{"reduced_motion": "yes", "music": 7, "removed_setting": true, "zoom_speed": 0.75}
	)
	var settings := _settings()
	check(settings.load_from(store).is_ok(), "the file loads")
	check_eq(settings.value(&"reduced_motion"), false, "wrong kind keeps the default")
	check_near(settings.value(&"music"), 1.0, 1e-9, "out of range is clamped")
	check_near(settings.value(&"zoom_speed"), 0.75)
	check_eq(settings.value(&"removed_setting"), null, "unknown keys are not adopted")
	_clear()


func test_an_unreadable_file_is_reported() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file := FileAccess.open(DIRECTORY.path_join("settings.json"), FileAccess.WRITE)
	file.store_string("garbage")
	file.close()
	var settings := _settings()
	check_eq(settings.load_from(SaveStore.new(1, DIRECTORY)).code(), &"save_unreadable")
	check_eq(settings.value(&"reduced_motion"), false, "settings stay at their defaults")
	_clear()


func test_choices() -> void:
	var settings := _settings()
	settings.define_choice(&"graphics", "Graphics", "auto", ["auto", "low", "high", "low", 7])
	check_eq(settings.definition(&"graphics")["options"], ["auto", "low", "high"] as Array[String])
	check_eq(settings.value(&"graphics"), "auto")
	check(settings.set_value(&"graphics", "high"), "a listed option is accepted")
	check_eq(_events[_events.size() - 1], [&"graphics", "high"])
	check(not settings.set_value(&"graphics", "ultra"), "an unlisted option is refused")
	check(not settings.set_value(&"graphics", 2), "a number is refused")
	check_eq(settings.value(&"graphics"), "high")

	settings.define_choice(&"mode", "Mode", "missing", ["a", "b"])
	check_eq(settings.value(&"mode"), "a", "an unlisted default becomes the first option")
	settings.define_choice(&"empty", "Empty", "x", [])
	check_eq(settings.value(&"empty"), null, "a choice with no options is not defined")


func test_choices_survive_a_save_and_ignore_stale_values() -> void:
	_clear()
	var store := SaveStore.new(SettingsStore.SAVE_VERSION, DIRECTORY)
	var first := _settings()
	first.define_choice(&"graphics", "Graphics", "auto", ["auto", "low", "high"])
	first.set_value(&"graphics", "low")
	first.save_to(store)
	var second := _settings()
	second.define_choice(&"graphics", "Graphics", "auto", ["auto", "low", "high"])
	second.load_from(store)
	check_eq(second.value(&"graphics"), "low")
	var third := _settings()
	third.define_choice(&"graphics", "Graphics", "auto", ["auto", "high"])
	third.load_from(store)
	check_eq(third.value(&"graphics"), "auto", "an option that no longer exists is ignored")
	_clear()


func test_define_from_a_description() -> void:
	var settings := SettingsStore.new()
	check(
		settings.define({"key": &"a", "kind": &"toggle", "label": "A", "default": true}), "toggle"
	)
	check(settings.define({"key": &"b", "kind": &"slider", "label": "B", "default": 0.4}), "slider")
	check(
		settings.define(
			{"key": &"c", "kind": &"slider", "label": "C", "default": 3, "min": 1, "max": 5}
		),
		"slider with limits"
	)
	check(
		settings.define(
			{"key": &"d", "kind": &"choice", "label": "D", "default": "x", "options": ["x", "y"]}
		),
		"choice"
	)
	check_eq(settings.keys(), [&"a", &"b", &"c", &"d"] as Array[StringName])
	check_near(settings.definition(&"c")["max"], 5.0)
	check_eq(settings.value(&"d"), "x")
	for bad: Dictionary in [
		{},
		{"key": "text", "kind": &"toggle", "label": "A", "default": true},
		{"key": &"e", "kind": &"toggle", "label": "E", "default": 1},
		{"key": &"e", "kind": &"slider", "label": "E", "default": "loud"},
		{"key": &"e", "kind": &"choice", "label": "E", "default": "x"},
		{"key": &"e", "kind": &"choice", "label": "E", "default": "x", "options": []},
		{"key": &"e", "kind": &"dial", "label": "E", "default": 1},
	]:
		check(not settings.define(bad), "refused: %s" % [bad])
	check_eq(settings.value(&"e"), null)


func test_a_slider_says_its_value_as_a_player_reads_it() -> void:
	var settings := _settings()
	check_eq(settings.shown_value(&"music"), "80%")
	settings.set_value(&"music", 0.0)
	check_eq(settings.shown_value(&"music"), "0%")
	check_eq(settings.shown_value(&"zoom_speed"), "33%", "a share of the way along its range")
	check_eq(settings.shown_value(&"reduced_motion"), "", "a switch has nothing to say")
	check_eq(settings.shown_value(&"none"), "")
	settings.define_slider(&"lag", "Lag", 0.0, -0.15, 0.15, SettingsStore.MILLISECONDS)
	check_eq(settings.shown_value(&"lag"), "0 ms")
	settings.set_value(&"lag", 0.045)
	check_eq(settings.shown_value(&"lag"), "+45 ms")
	settings.set_value(&"lag", -0.03)
	check_eq(settings.shown_value(&"lag"), "-30 ms")
	var described := {
		"key": &"wait",
		"kind": &"slider",
		"label": "Wait",
		"default": 0.2,
		"shown": SettingsStore.MILLISECONDS,
	}
	check(settings.define(described))
	check_eq(settings.shown_value(&"wait"), "+200 ms")
	settings.define_slider(&"odd", "Odd", 0.5, 0.0, 1.0, &"furlongs")
	check_eq(settings.shown_value(&"odd"), "50%", "an unknown way of showing is the usual one")
