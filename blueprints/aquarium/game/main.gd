extends Node3D
## The aquarium scene. It owns time, input, drawing and the HUD, and asks
## AquariumGame for every rule decision.
##
## The aquarium only runs while it is being played. Whenever the player comes
## back, from the pause screen, the menu or another day, the time that passed
## is made up at once with AquariumGame.catch_up.

const DEFINITIONS_PATH := "res://data/aquarium.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const SAVE_SLOT := &"aquarium"
## Simulation ticks per second.
const TICK_RATE := 1
## Time away shorter than this is made up without a word.
const TELL_AFTER_SECONDS := 60
const _SAVE_EVERY_TICKS := 10
## The least time between coins shown rising from the tanks, in ticks.
const _COIN_EVERY_TICKS := 4
const _CAMERA_SMOOTHING := 14.0
const _DEMO_TICKS := 900
const _DEBUG_SEED := 2026
const _NOT_AWAY := -1.0
## What the game would give for an advert watched or a payment. Whether
## either is on offer is up to a store, which this game does not have unless
## it was generated with one; see contracts/behavior/app.md.
const AWAY_DOUBLE := &"away_double"
const COIN_SACK := &"coin_sack"
const SACK_COINS := 500
## Bought once and kept for good: visitors pay a quarter more.
const GOLD_SIGN := &"gold_sign"
const GOLD_SIGN_TEXT := "A gold sign\nVisitors pay a quarter more, for good."
const GOLD_SIGN_MODIFIERS: Array = [{"stat": "income", "op": "multiply", "value": 1.25}]

var _definitions: AquariumDefinitions
var _game: AquariumGame
## True while the aquarium on show is only something to look at behind the
## menu: nobody has chosen it, so it is neither continued nor saved.
var _demo := true
var _clock := SimClock.new(TICK_RATE)
## The tick from which the next takings may be shown as a coin.
var _coin_due := 0
var _selected := AquariumGame.NONE
var _coach := UiCoach.new()
## When the player stopped playing, in seconds since 1970, or _NOT_AWAY.
var _away_since := _NOT_AWAY
## What visitors paid while the player was last away and has not been
## doubled.
var _away_earned := 0
@onready var _rig: OrbitCameraRig = $CameraRig
@onready var _lighting: LightingRig = $Lighting
@onready var _view: AquariumView = $Tanks
@onready var _hud: AquariumHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _app: GameApp = $App


func _ready() -> void:
	_hud.ticks_per_minute = TICK_RATE * 60
	_lighting.apply(LightingRig.DAY)
	_lighting.set_background(Color("#10283a"))
	# The tanks are looked at from the front, nearly level.
	_rig.lowest_pitch = 5.0
	_rig.highest_pitch = 40.0
	_rig.fill = 0.56
	# The creatures keep swimming behind the menu and the pause screen.
	_view.process_mode = Node.PROCESS_MODE_ALWAYS
	_rig.tapped.connect(_on_tapped)
	_hud.feed_pressed.connect(_on_feed_pressed)
	_hud.clean_pressed.connect(_on_clean_pressed)
	_hud.creature_chosen.connect(_on_creature_chosen)
	_hud.sell_pressed.connect(_on_sell_pressed)
	_hud.move_pressed.connect(_on_move_pressed)
	_hud.tank_chosen.connect(_on_tank_chosen)
	_hud.upgrade_pressed.connect(_on_upgrade_pressed)
	_hud.slot_closed.connect(_select.bind(AquariumGame.NONE))
	_hud.sheet_opened.connect(_refresh_hud)
	_hud.sheet_opened.connect(_on_sheet_opened)
	_hud.away_bonus_pressed.connect(_on_away_bonus_pressed)
	_hud.sack_pressed.connect(_on_sack_pressed)
	_hud.sign_pressed.connect(_on_sign_pressed)

	var loaded := AquariumDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		push_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		_shell.visible = false
		_hud.visible = false
		return
	_definitions = loaded.value()
	_define_tips()
	_app.offers.define(AWAY_DOUBLE, "Double what visitors paid", Offers.Kind.REWARD)
	_app.offers.define(COIN_SACK, "A sack of %d coins" % SACK_COINS, Offers.Kind.REPEAT)
	_app.offers.define(GOLD_SIGN, "A gold sign", Offers.Kind.ONCE)
	_app.offers.changed.connect(_show_offers)
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.CALM
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_return_to_play)
	_shell.resumed.connect(_return_to_play)
	_shell.menu_entered.connect(_on_menu_entered)
	_shell.paused.connect(_leave)

	# An aquarium is drawn behind the menu, so there is always one to look at.
	if not _resume():
		_show_demo()
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if _game == null or not _hud.visible:
		return
	var steps := _clock.advance(delta)
	if steps == 0:
		return
	var reported_before := _game.reported
	var coins_before := _game.coins
	for step in steps:
		_game.step()
		if _game.tick % _SAVE_EVERY_TICKS == 0:
			_save()
	_after_change(reported_before)
	if _game.coins > coins_before and _game.tick >= _coin_due:
		_coin_due = _game.tick + _COIN_EVERY_TICKS
		_view.show_takings()


## Starts a new, empty aquarium. A negative seed picks one from the clock.
func start_aquarium(seed_value: int) -> void:
	_coin_due = 0
	if _definitions == null:
		return
	_game = AquariumGame.create(_definitions, _app.new_seed(seed_value))
	_demo = false
	_away_since = _NOT_AWAY
	_show_aquarium()
	# The first tank is opened, so a new player sees what can be done with it.
	_select(0)
	_save()
	_app.track(GameApp.GAME_STARTED)


## Shows an aquarium a keeper has run for [param ticks], with its first tank
## selected, for captures.
func debug_keeper(ticks: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_aquarium(_DEBUG_SEED)
	_keep(ticks)
	_shell.start_playing()
	_show_hud(true)
	_show_aquarium()
	_select(0)


## The same aquarium left alone for a while after the keeper stops, so a
## capture shows hungry creatures and dirty water.
func debug_neglected(ticks: int) -> void:
	debug_keeper(ticks)
	for tick in 150:
		_game.step()
	_view.refresh(_game, false)
	_refresh_hud()


## The same aquarium with the shop open, for captures.
func debug_shop(ticks: int) -> void:
	debug_keeper(ticks)
	_hud.open_sheet(AquariumHud.SHOP)


## The same aquarium with the upgrades open, for captures.
func debug_upgrades(ticks: int) -> void:
	debug_keeper(ticks)
	_hud.open_sheet(AquariumHud.UPGRADES)


## The same aquarium come back to after two hours away, for captures.
func debug_away(ticks: int) -> void:
	debug_keeper(ticks)
	_away_since = Time.get_unix_time_from_system() - 7200.0
	_return_to_play()


## The same aquarium with one of every moment shown at once, for captures.
func debug_moments(ticks: int) -> void:
	debug_keeper(ticks)
	var ids := _game.creature_ids()
	if ids.size() > 1:
		_view.show_event({"kind": &"sick", "creature": ids[0]})
		_view.show_event({"kind": &"well", "creature": ids[-1]})
	_game.receive(100000)
	_game.buy_creature(_game.definitions.species_ids[0], 0)
	for kind in _game.definitions.tank_ids:
		if _game.buy_tank(kind).is_ok():
			break
	_view.refresh(_game)
	for coin in _view.slot_count():
		_view.show_takings()
	_refresh_hud()


## A new aquarium as a player first sees it, for captures.
func debug_fresh() -> void:
	_app.stop_saving()
	_feel.enabled = false
	start_aquarium(_DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)


## Runs the aquarium with the suggested keeper looking after it.
func _keep(ticks: int) -> void:
	for tick in ticks:
		for action in 4:
			if _game.play_suggested().is_failure():
				break
		_game.step()


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.set_still(value)
		_rig.smoothing = 0.0 if value else _CAMERA_SMOOTHING


## The menu offers Continue for an aquarium the player started.
func _on_menu_entered() -> void:
	_hud.close_sheet()
	_show_hud(false)
	_leave()
	_shell.set_continue_available(
		not _demo and _game != null, "Start a new aquarium? This one will be lost."
	)


func _on_new_game_requested() -> void:
	start_aquarium(-1)
	_show_hud(true)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown
	if shown:
		_clock.reset_baseline()


## An aquarium nobody has chosen, already busy, to fill the room behind the
## menu.
func _show_demo() -> void:
	_game = AquariumGame.create(_definitions, _app.new_seed(-1))
	_demo = true
	_keep(_DEMO_TICKS)
	_show_aquarium()


## Notes when the player stopped playing, and saves.
func _leave() -> void:
	if _game == null or _demo:
		return
	if _away_since < 0.0:
		_away_since = Time.get_unix_time_from_system()
	_save()


## Shows the HUD and makes up the time since the player left.
func _return_to_play() -> void:
	_show_hud(true)
	if _game == null or _demo or _away_since < 0.0:
		return
	var ticks := TimeAway.ticks(_away_since, Time.get_unix_time_from_system(), TICK_RATE)
	_away_since = _NOT_AWAY
	if ticks <= 0:
		return
	var reported_before := _game.reported
	var result := _game.catch_up(ticks)
	_view.refresh(_game, false)
	_refresh_hud()
	if ticks >= TELL_AFTER_SECONDS * TICK_RATE:
		_away_earned = result.get("earned", 0)
		var bonus := ""
		if _away_earned > 0 and _app.offers.available(AWAY_DOUBLE):
			bonus = tr("Double it  ·  %s") % tr(_app.offers.label(AWAY_DOUBLE))
		_hud.show_away(TimeAway.report(result, TICK_RATE), bonus)
		if _game.reported > reported_before:
			_feel.cue(SoundKit.SELECT)
	_save()


## Continues the saved aquarium, if there is one that can be continued. A
## save that cannot be read or no longer fits the game is left on disk.
func _resume() -> bool:
	var loaded := _app.read_game(SAVE_SLOT)
	if loaded.code() == &"save_missing":
		return false
	var restored := loaded
	var left_at := 0.0
	if loaded.is_ok():
		var data: Dictionary = loaded.value()
		var stamp: Variant = data.get("left_at", 0)
		if stamp is float or stamp is int:
			left_at = stamp
		var saved: Variant = data.get("aquarium")
		restored = AquariumGame.restore(_definitions, saved if saved is Dictionary else {})
	if restored.is_failure():
		push_warning("Saved aquarium not loaded (%s): %s" % [restored.code(), restored.message()])
		return false
	_game = restored.value()
	_demo = false
	# A save with no time on it is continued as if no time had passed.
	_away_since = left_at if left_at > 0.0 else Time.get_unix_time_from_system()
	_show_aquarium()
	return true


## Writes the aquarium to disk with the time the player was last playing.
func _save() -> void:
	if _game == null or _demo:
		return
	var left_at := _away_since if _away_since >= 0.0 else Time.get_unix_time_from_system()
	var outcome := _app.write_game(
		SAVE_SLOT, {"aquarium": _game.to_dictionary(), "left_at": floorf(left_at)}
	)
	if outcome.is_failure():
		push_warning("Aquarium not saved (%s): %s" % [outcome.code(), outcome.message()])


## Draws the current aquarium from scratch and frames it.
func _show_aquarium() -> void:
	_selected = AquariumGame.NONE
	_hang_sign()
	_view.show_game(_game)
	_hud.close_sheet()
	var area := _view.bounds()
	# The HUD's column covers the left of the screen, so the tanks are set a
	# little to the right of the middle.
	var subject := Rect2(area.position - Vector2(area.size.x * 0.1, 0.0), area.size)
	_rig.frame(area, subject, _view.middle_height(), 0.0, 10.0)
	_refresh_hud()


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"tank", "Tap a tank to look after it.")
	tips.define(&"add", "Press Add to welcome your first creature.")
	tips.define(&"feed", "Someone is hungry. Open their tank and press Feed.")
	tips.define(&"clean", "This water is getting dirty. Open the tank and press Clean.")
	tips.define(&"goals", "Goals pay coins and unlock new creatures.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if _game == null or _demo or not _hud.visible or _hud.sheet_open():
		return null
	match id:
		&"tank":
			if _selected == AquariumGame.NONE:
				return _tank_on_screen(0)
		&"add":
			if _game.creature_count() == 0:
				return _hud.spot(&"add")
		&"feed":
			return _point_at_tank(_needy_tank(true), &"feed")
		&"clean":
			return _point_at_tank(_needy_tank(false), &"clean")
		&"goals":
			if _game.creature_count() >= 3:
				return _hud.spot(&"goals")
	return null


## The first tank with someone getting hungry, or with water getting dirty,
## or NONE.
func _needy_tank(hungry: bool) -> int:
	for index in _game.tank_count():
		var tank := _game.tank(index)
		if not hungry:
			if tank["dirt"] >= AquariumGame.DIRTY_FROM * 0.6:
				return index
			continue
		for id: int in tank["creatures"]:
			if _game.creature(id)["hunger"] >= AquariumGame.HUNGRY_FROM * 0.6:
				return index
	return AquariumGame.NONE


## The tank itself until it is open, then the button to press.
func _point_at_tank(index: int, button: StringName) -> Variant:
	if index == AquariumGame.NONE:
		return null
	if index == _selected:
		return _hud.spot(button)
	return _tank_on_screen(index)


func _tank_on_screen(index: int) -> Vector2:
	return _rig.camera.unproject_position(_view.slot_top(index)) + Vector2(0.0, 90.0)


func _on_sheet_opened() -> void:
	if _hud.open_sheet_name() == AquariumHud.GOALS:
		_app.complete_tip(&"goals")


## Shows what is for sale, whenever that may have changed.
func _show_offers() -> void:
	var on_offer := _app.offers.available(COIN_SACK)
	_hud.sack_text = tr("A sack of %d coins") % SACK_COINS if on_offer else ""
	_hud.sack_label = tr(_app.offers.label(COIN_SACK))
	var owned := _app.offers.owned(GOLD_SIGN)
	var shown := owned or _app.offers.available(GOLD_SIGN)
	_hud.sign_text = tr(GOLD_SIGN_TEXT) if shown else ""
	_hud.sign_label = tr(_app.offers.label(GOLD_SIGN))
	_hud.sign_owned = owned
	_hang_sign()
	_refresh_hud()


## Makes the aquarium agree with the store about the gold sign: put up when
## it is owned, however that came about (bought now, bought before and kept,
## or found again by Restore purchases), and taken down when it is not. With
## no store nothing is owned, so a sign in a saved aquarium comes down.
func _hang_sign() -> void:
	if _game == null or _demo:
		return
	var owned := _app.offers.owned(GOLD_SIGN)
	var changed := _game.set_perk(GOLD_SIGN, GOLD_SIGN_MODIFIERS, owned, "A gold sign goes up.")
	if changed.is_ok() and changed.value():
		_save()
		if owned:
			_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)


func _on_away_bonus_pressed() -> void:
	if _away_earned > 0:
		_app.offers.take(AWAY_DOUBLE, _on_away_doubled.bind(_away_earned))


## Called by the store when the advert is over. Nothing is given unless it
## was watched to the end, and the same takings are never doubled twice.
func _on_away_doubled(watched: bool, amount: int) -> void:
	if not watched or _game == null or _demo or amount <= 0 or _away_earned != amount:
		return
	_away_earned = 0
	if _hud.open_sheet_name() == AquariumHud.AWAY:
		_hud.close_sheet()
	_give(amount, "Visitors' takings are doubled.")


func _on_sack_pressed() -> void:
	_app.offers.take(COIN_SACK, _on_sack_bought)


## Nothing is given here: the store now owns the sign, which changes what is
## on offer, and [method _hang_sign] puts it up.
func _on_sign_pressed() -> void:
	_app.offers.take(GOLD_SIGN)


func _on_sack_bought(paid: bool) -> void:
	if paid and _game != null and not _demo:
		_give(SACK_COINS, "A sack of coins arrives.")


## Hands over coins that were watched or paid for, and saves at once.
func _give(amount: int, text: String) -> void:
	var outcome := _game.receive(amount, text)
	if outcome.is_failure():
		return
	_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	_float("+%d" % outcome.value(), _hud.coins_position() + Vector2(0.0, 70.0), true)
	_save()
	_view.refresh(_game)
	_refresh_hud()


func _on_tapped(screen_position: Vector2) -> void:
	if _game == null or _hud.sheet_open():
		return
	var index := _view.slot_at(_rig.camera, screen_position)
	_select(index)
	if not _game.tank(index).is_empty():
		_app.complete_tip(&"tank")
	if index != AquariumGame.NONE:
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)


func _select(index: int) -> void:
	_selected = index
	_view.select(index)
	_refresh_hud()


func _on_feed_pressed() -> void:
	var outcome := _act(_game.feed_tank.bind(_selected), SoundKit.PLACE)
	if outcome.is_ok():
		_app.complete_tip(&"feed")
		_view.show_feeding(_selected)
		_float_over_slot("-%d" % outcome.value()["cost"], false)


func _on_clean_pressed() -> void:
	var outcome := _act(_game.clean_tank.bind(_selected), SoundKit.SUCCESS)
	if outcome.is_ok():
		_app.complete_tip(&"clean")
		_view.show_cleaning(_selected)
		_float_over_slot("-%d" % outcome.value(), false)


func _on_creature_chosen(species: StringName) -> void:
	if _act(_game.buy_creature.bind(species, _selected), SoundKit.PLACE).is_ok():
		_app.complete_tip(&"add")


func _on_sell_pressed(creature_id: int) -> void:
	_act(_game.sell_creature.bind(creature_id), SoundKit.SELECT)


## After a move the list of who lives in the tank is shown again.
func _on_move_pressed(creature_id: int, tank_index: int) -> void:
	_hud.open_sheet(AquariumHud.RESIDENTS)
	_act(_game.move_creature.bind(creature_id, tank_index), SoundKit.PLACE)


## A tank for the empty spot that was tapped, or the tapped tank rebuilt.
func _on_tank_chosen(kind: StringName) -> void:
	var empty := _game.tank(_selected).is_empty()
	var action := _game.buy_tank.bind(kind) if empty else _game.replace_tank.bind(_selected, kind)
	var outcome := _act(action, SoundKit.LEVEL_UP)
	if outcome.is_failure():
		return
	_hud.close_sheet()
	if empty:
		# Tanks fill the spots in order, wherever the tap was.
		_select(outcome.value())


func _on_upgrade_pressed(upgrade_id: StringName) -> void:
	_act(_game.buy_upgrade.bind(upgrade_id), SoundKit.LEVEL_UP)


## Does one thing the player asked for, plays its cue, saves, and shows what
## changed.
func _act(action: Callable, sound: StringName) -> Outcome:
	var reported_before := _game.reported
	var outcome: Outcome = action.call()
	if outcome.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	else:
		_feel.cue(sound, Haptics.Kind.MEDIUM)
		_save()
	_after_change(reported_before)
	return outcome


## Redraws after time has passed and reacts to what happened.
func _after_change(reported_before: int) -> void:
	_view.refresh(_game)
	_react(reported_before)
	_refresh_hud()


## Plays a cue for the most telling thing reported since
## [param reported_before].
func _react(reported_before: int) -> void:
	var kinds := {}
	for entry in _game.feed_since(reported_before):
		kinds[entry["kind"]] = true
		_view.show_event(entry)
	if kinds.has(&"goal"):
		# An aquarium has no end, so goals are what mark progress.
		_app.track(&"goal_met", {"earned": _game.earned, "creatures": _game.creature_count()})
		_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
		_float(tr("Goal met!"), _hud.coins_position() + Vector2(0.0, 70.0), true)
	elif kinds.has(&"left") or kinds.has(&"sick"):
		_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY)
	elif kinds.has(&"well"):
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
	elif kinds.has(&"event"):
		_feel.cue(SoundKit.SELECT)


func _float_over_slot(text: String, good: bool) -> void:
	_float(text, _rig.camera.unproject_position(_view.slot_top(_selected)), good)


## Floats a word or an amount up from a point on the screen.
func _float(text: String, at: Vector2, good: bool) -> void:
	var label := UiParts.floating_label(text, good)
	_hud.add_child(label)
	UiParts.centre_on(label, at)
	_feel.rise_and_fade(label)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready():
		return
	# What is for sale is worded when the store arrives, which may be before
	# the language is known, so it is worded again whether or not a game is on.
	_show_offers()
	if _game != null:
		_view.refresh(_game, false)


func _refresh_hud() -> void:
	if _game != null:
		_hud.show_state(_game, _selected)
