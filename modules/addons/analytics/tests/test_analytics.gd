extends TestCase


func _agreed() -> AnalyticsLog:
	var log := AnalyticsLog.new()
	log.consent = true
	return log


func test_nothing_is_noted_without_consent() -> void:
	var log := AnalyticsLog.new()
	check(not log.consent, "consent starts off")
	check(not log.record(&"game_started", {}, 1.0))
	check_eq(log.pending(), 0)
	log.consent = true
	check(log.record(&"game_started", {}, 1.0))
	check_eq(log.pending(), 1)


func test_withdrawing_consent_forgets_what_was_waiting() -> void:
	var log := _agreed()
	log.record(&"game_started", {}, 1.0)
	log.record(&"game_finished", {}, 9.0)
	log.consent = false
	check_eq(log.pending(), 0)
	check(log.take().is_empty())


func test_records_are_handed_over_oldest_first_and_once() -> void:
	var log := _agreed()
	for index in 5:
		log.record(StringName("event%d" % index), {"n": index}, index * 1.04)
	var first := log.take(2)
	check_eq(first.size(), 2)
	check_eq(first[0], {"event": "event0", "at": 0.0, "details": {"n": 0}})
	check_eq(first[1]["event"], "event1")
	check_near(first[1]["at"], 1.0, 1e-9, "time is kept to a tenth of a second")
	check_eq(log.pending(), 3)
	check_eq(log.take().size(), 3)
	check_eq(log.pending(), 0)
	check(not log.record(&"", {}, 1.0), "an event needs a name")


func test_only_so_many_are_kept() -> void:
	var log := _agreed()
	for index in AnalyticsLog.MAX_RECORDS + 7:
		log.record(&"tick", {"n": index}, 0.0)
	check_eq(log.pending(), AnalyticsLog.MAX_RECORDS)
	check_eq(log.dropped(), 7)
	check_eq(log.take(1)[0]["details"]["n"], 7, "the oldest were dropped")


func test_details_are_made_small_and_plain() -> void:
	var long := "x".repeat(200)
	var tidy := (
		AnalyticsLog
		. tidy(
			{
				"level": 3,
				"timed": true,
				"share": 0.5,
				"hero": &"warden",
				"note": long,
				"party": ["a", "b"],
				"nested": {"a": 1},
				"nothing": null,
				"bad": NAN,
				7: "a key that is a number",
			}
		)
	)
	check_eq(tidy["level"], 3)
	check_eq(tidy["timed"], true)
	check_eq(tidy["share"], 0.5)
	check_eq(tidy["hero"], "warden")
	check_eq(tidy["note"].length(), AnalyticsLog.MAX_TEXT, "long text is cut")
	check(not tidy.has("party") and not tidy.has("nested"), "lists and objects are left out")
	check(not tidy.has("nothing") and not tidy.has("bad"))
	check_eq(tidy["7"], "a key that is a number")
	var many := {}
	for index in 40:
		many["k%d" % index] = index
	check_eq(AnalyticsLog.tidy(many).size(), AnalyticsLog.MAX_DETAILS)


## A game's worth of nodes round a GameApp, with saving off.
func _app_scene() -> Node:
	var scene := Node.new()
	for part: Array in [["Shell", AppShell.new()], ["Feel", Feel.new()], ["App", GameApp.new()]]:
		var node: Node = part[1]
		node.name = part[0]
		scene.add_child(node)
	SceneHarness.add(scene)
	var app: GameApp = scene.get_node("App")
	app.start(scene.get_node("Shell"), scene.get_node("Feel"))
	return scene


func test_the_plugin_joins_a_game_by_being_there() -> void:
	check(GameApp.plugin_paths().has("res://addons/analytics/app_plugin.gd"))
	var scene := _app_scene()
	var app: GameApp = scene.get_node("App")
	var plugin: AnalyticsPlugin = null
	for child in app.get_children():
		if child is AnalyticsPlugin:
			plugin = child
	check(plugin != null, "the app made it a child")
	check(app.settings.keys().has(AnalyticsPlugin.SETTING), "its setting is offered")
	check_eq(app.settings.value(AnalyticsPlugin.SETTING), false, "and starts off")
	SceneHarness.close(scene)


func test_tracked_events_reach_the_sink_only_with_consent() -> void:
	var scene := _app_scene()
	var app: GameApp = scene.get_node("App")
	var plugin: AnalyticsPlugin = null
	for child in app.get_children():
		if child is AnalyticsPlugin:
			plugin = child
	var sent: Array[Dictionary] = []
	plugin.sink = func(batch: Array[Dictionary]) -> void: sent.append_array(batch)

	app.track(GameApp.GAME_STARTED, {"level": 1})
	plugin.flush()
	check(sent.is_empty(), "nothing is noted before the player agrees")

	app.settings.set_value(AnalyticsPlugin.SETTING, true)
	app.track(GameApp.GAME_STARTED, {"level": 2})
	app.track(GameApp.GAME_FINISHED, {"won": true})
	check(sent.is_empty(), "notes wait to be sent together")
	plugin.flush()
	check_eq(sent.size(), 2)
	check_eq(sent[0]["event"], "game_started")
	check_eq(sent[0]["details"], {"level": 2})
	for index in AnalyticsPlugin.BATCH:
		app.track(&"tick")
	check_eq(sent.size(), 2 + AnalyticsPlugin.BATCH, "a full batch is sent without being asked")

	app.track(&"tick")
	app.settings.set_value(AnalyticsPlugin.SETTING, false)
	plugin.flush()
	check_eq(sent.size(), 2 + AnalyticsPlugin.BATCH, "withdrawing consent sends nothing more")
	SceneHarness.close(scene)


func test_the_shipped_sink_writes_nothing_when_saving_is_off() -> void:
	var scene := _app_scene()
	var app: GameApp = scene.get_node("App")
	app.settings.set_value(AnalyticsPlugin.SETTING, true)
	app.track(GameApp.GAME_STARTED)
	for child in app.get_children():
		if child is AnalyticsPlugin:
			child.flush()
			check_eq(child.log.pending(), 0, "the notes were handed over")
	check(not app.options.saving)
	SceneHarness.close(scene)
