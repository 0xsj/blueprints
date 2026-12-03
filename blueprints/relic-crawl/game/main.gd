extends Node3D
## The relic crawl scene. It owns input, the camera and the HUD, steps the
## floor in time with the clock, keeps the hero between floors, and asks
## CrawlRun and CrawlHero for every rule decision.

const DEFINITIONS_PATH := "res://data/crawl.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. The hero is saved; a floor half fought is not, and is begun
## again.
const SAVE_VERSION := 1
const HERO_SLOT := &"hero"
const BEST_FLOOR := &"deepest"
const _CAMERA_OFFSET := Vector3(0.0, 17.0, 11.5)
const _CAMERA_FOV := 40.0
const _CAMERA_FOLLOW := 6.0
## Seconds the floor is looked at before a sheet says how it went.
const _ENDING_SECONDS := 1.0
## The hero is saved this often while a floor is played, for the gold and
## the things picked up on it.
const _SAVE_EVERY := 15.0
## A sound of one kind is not made again for this long.
const _SOUND_GAP := 0.07
## What lies beyond the floor.
const _DARK := Color("#14121b")
const _START_OVER := "Start again with a new hero? The one you have will be lost."

var _definitions: CrawlDefinitions
var _hero: CrawlHero
var _run: CrawlRun
var _clock := SimClock.new(CrawlRun.TICKS_PER_SECOND)
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false
var _since_save := 0.0
var _since_sound := {}
var _has_save := false
## Whether the floor just cleared was the dungeon's last.
var _was_last := false
## Plays the floor by itself when set, for captures.
var _pilot: CrawlPilot
## Which finger is on the stick, and which pad each other finger is on.
var _stick_finger: Variant = null
var _fingers := {}
## Once a real touch has been seen, the pretend mouse that follows the
## first finger is ignored.
var _touched := false
## What the keys or a test have the hero doing, when no thumb does.
var _heading := Vector2.ZERO

@onready var _camera: Camera3D = $Camera
@onready var _view: CrawlView = $Dungeon
@onready var _hud: CrawlHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.OVERCAST)
	_lighting.set_background(_DARK)
	_camera.fov = _CAMERA_FOV

	var loaded := CrawlDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_hero = CrawlHero.create(_definitions)
	_hud.build_pads(_definitions)
	_hud.equip_pressed.connect(equip)
	_hud.sell_pressed.connect(sell)
	_hud.go_on_pressed.connect(_on_go_on_pressed)
	_hud.bag_pressed.connect(open_bag)
	_hud.sheet_shown.connect(_on_sheet_shown)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.bests.define(BEST_FLOOR, "Deepest floor")
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_hero()
	# The floor the hero is on lies behind the menu.
	_set_up()
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	for kind: StringName in _since_sound:
		_since_sound[kind] += delta
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()
	if _run != null and _run.is_over() and not _finished and _ending < 0.0 and _hud.visible:
		# The floor ended by something other than a step of its own.
		_after_steps()
	if not _can_play():
		_follow(delta)
		return
	_since_save += delta
	if _since_save >= _SAVE_EVERY:
		_save_hero()
	if _pilot == null:
		var thumb := _hud.stick.direction()
		var pushed := thumb if _hud.stick.is_held() else _keys()
		_run.steer(pushed)
		if pushed != Vector2.ZERO:
			_app.complete_tip(&"move")
	var steps := _clock.advance(delta)
	for step in steps:
		if _pilot != null:
			_pilot.act(_run)
		_run.step()
	if steps > 0:
		_after_steps()
	_follow(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_play() or _pilot != null:
		_let_go_of_everything()
		return
	if event is InputEventScreenTouch:
		_touched = true
		_finger(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		if _stick_finger == event.index:
			_hud.stick.moved(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not _touched:
			_finger(&"mouse", event.position, event.pressed)
	elif event is InputEventMouseMotion and _stick_finger == &"mouse":
		_hud.stick.moved(event.position)
	elif event is InputEventKey and not event.echo:
		_key(event.keycode, event.pressed)


## Walks the hero this way until told otherwise, as the keys do; a thumb
## on the stick takes over while it is there.
func steer(direction: Vector2) -> void:
	_heading = direction


## Presses or lets go of a pad, by its id, as a thumb on it does.
func press(id: StringName, pressed: bool = true) -> void:
	if not _can_play():
		return
	_hud.hold(id, pressed)
	if id == CrawlHud.ATTACK:
		_run.hold_attack(pressed)
		if pressed:
			_run.attack()
			_app.complete_tip(&"attack")
		return
	if not pressed:
		return
	if id == CrawlHud.POTION:
		if _run.drink().is_failure():
			_sound(SoundKit.ERROR)
	elif id == CrawlHud.BAG:
		open_bag()
	else:
		for index in _definitions.skills.size():
			if id == CrawlHud.skill_id(index) and _run.use_skill(index).is_failure():
				_sound(SoundKit.ERROR)
	_after_steps()


func open_bag() -> void:
	if _hero == null or _run == null:
		return
	_let_go_of_everything()
	_app.complete_tip(&"bag")
	_hud.open_bag(_hero)


## Wears the thing at this place in the bag.
func equip(index: int) -> void:
	if _hero.equip(index).is_failure():
		return
	_feel.cue(SoundKit.PLACE, Haptics.Kind.LIGHT)
	_changed_bag()


## Sells the thing at this place in the bag.
func sell(index: int) -> void:
	if _hero.sell(index).is_failure():
		return
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	_changed_bag()


## A new hero on the first floor, tips and all, for captures.
func debug_fresh() -> void:
	_debug_start(0, 1)
	_app.settings.set_value(GameApp.TIPS, true)


## The floor at [param index] with a hero fit for it, fought by itself for
## a while and going on, for captures.
func debug_fight(index: int) -> void:
	_debug_start(index, 2 + index * 2)
	_pilot = CrawlPilot.new()
	for tick in CrawlRun.TICKS_PER_SECOND * 14:
		if _run.is_over():
			break
		_pilot.act(_run)
		_run.step()
	_after_steps()
	_follow(1000.0)


## The bag with things in it to choose between, for captures.
func debug_bag() -> void:
	_debug_start(1, 4)
	var rng := SeededRng.new(8)
	for slot in GearTable.SLOTS:
		_hero.take(GearItems.roll(_definitions.gear, rng, 2, slot, &""))
		_hero.equip(_hero.bag.size() - 1)
	for count in 6:
		_hero.take(GearItems.roll(_definitions.gear, rng, 3))
	_hero.gold = 240
	_hud.show_state(_run)
	open_bag()


## The floor at [param index] cleared, for captures of its sheet.
func debug_cleared(index: int) -> void:
	_debug_start(index, 30)
	CrawlPilot.new().play(_run)
	_after_steps()
	_follow(1000.0)
	_finish()


## The hero fallen on the last floor, for captures of that sheet.
func debug_fell() -> void:
	_debug_start(_definitions.floors.size() - 1, 1)
	CrawlPilot.new().play(_run)
	_after_steps()
	_follow(1000.0)
	_finish()


func _debug_start(index: int, level: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_hero = CrawlHero.create(_definitions)
	_hero.floor_index = clampi(index, 0, _definitions.floors.size() - 1)
	_hero.level = clampi(level, 1, _definitions.hero["most_level"])
	_shell.start_playing()
	_begin_floor()


## Lays the floor the hero is on and puts them at its start.
func _set_up() -> void:
	var seed_value := _hero.floors_down() * 7919 + _hero.deaths * 104729 + 17
	_run = CrawlRun.create(_definitions, _hero, seed_value)
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_was_last = false
	_pilot = null
	_heading = Vector2.ZERO
	_since_save = 0.0
	_clock = SimClock.new(CrawlRun.TICKS_PER_SECOND)
	_let_go_of_everything()
	_view.build(_run)
	_follow(1000.0)
	_hud.show_state(_run)


## Begins the floor the hero is on, in play.
func _begin_floor() -> void:
	_set_up()
	_hud.close_sheets()
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED, {"floor": String(_run.described["id"]), "depth": _hero.depth})


func _can_play() -> bool:
	return (
		_run != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and not _run.is_over()
	)


## Takes a finger going down or coming up: on the left it is the stick's,
## on a pad it is that pad's until it lifts.
func _finger(finger: Variant, at: Vector2, pressed: bool) -> void:
	if pressed:
		var id := _hud.pad_at(at)
		if id != &"":
			_fingers[finger] = id
			press(id, true)
		elif _stick_finger == null and _hud.is_stick_side(at):
			_stick_finger = finger
			_hud.stick.pressed(at)
		return
	if _stick_finger == finger:
		_stick_finger = null
		_hud.stick.released()
	elif _fingers.has(finger):
		var id: StringName = _fingers[finger]
		_fingers.erase(finger)
		if not _fingers.values().has(id):
			press(id, false)


func _key(code: Key, pressed: bool) -> void:
	match code:
		KEY_SPACE, KEY_J:
			press(CrawlHud.ATTACK, pressed)
		KEY_K:
			press(CrawlHud.skill_id(0), pressed)
		KEY_L:
			press(CrawlHud.skill_id(1), pressed)
		KEY_Q:
			press(CrawlHud.POTION, pressed)
		KEY_B, KEY_I:
			press(CrawlHud.BAG, pressed)


## Which way the keys point, or what was last asked for.
func _keys() -> Vector2:
	var keys := Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
	return keys if keys != Vector2.ZERO else _heading


func _let_go_of_everything() -> void:
	_stick_finger = null
	_fingers.clear()
	if _hud != null and _hud.stick != null:
		_hud.stick.released()
		for id: StringName in [CrawlHud.ATTACK, CrawlHud.POTION, CrawlHud.BAG]:
			_hud.hold(id, false)
	if _run != null:
		_run.hold_attack(false)
		_run.steer(Vector2.ZERO)


## Keeps the camera over the hero, coming after them.
func _follow(delta: float) -> void:
	if _run == null:
		return
	var wanted := CrawlView.spot(_run.at) + _CAMERA_OFFSET
	var weight := clampf(delta * _CAMERA_FOLLOW, 0.0, 1.0)
	if _app.reduced_motion():
		weight = 1.0
	_camera.position = _camera.position.lerp(wanted, weight)
	_camera.look_at(_camera.position - _CAMERA_OFFSET)


## Reads the saved hero. A save that cannot be read or no longer fits the
## game is left on disk and reported.
func _load_hero() -> void:
	var loaded := _app.read_game(HERO_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = CrawlHero.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Hero not loaded (%s): %s" % [restored.code(), restored.message()])
		return
	_hero = restored.value()
	_has_save = true


func _save_hero() -> void:
	_since_save = 0.0
	var outcome := _app.write_game(HERO_SLOT, _hero.to_dictionary())
	if outcome.is_failure():
		push_warning("Hero not saved (%s): %s" % [outcome.code(), outcome.message()])
		return
	_has_save = _app.options.saving


func _changed_bag() -> void:
	_save_hero()
	_hud.open_bag(_hero)
	_hud.show_state(_run)


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION and value is bool:
		_view.still = value


func _on_sheet_shown(open: bool) -> void:
	_shell.pause_button_shown = not open
	if not open and _run != null and _run.is_over() and not _hud.sheet_open():
		# The bag was closed over the end of a floor: back to its sheet.
		_show_end()


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	if _hero != null and _run != null and _run.tick > 0:
		_save_hero()
		_set_up()
	elif _hero != null and _has_save:
		_save_hero()
	_shell.set_continue_available(_has_save, _START_OVER)


func _on_new_game_requested() -> void:
	_hero = CrawlHero.create(_definitions)
	_save_hero()
	_begin_floor()


func _on_continue_requested() -> void:
	_begin_floor()


## Goes on from the sheet at the end of a floor: down, or at it again.
func _on_go_on_pressed() -> void:
	_begin_floor()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"move", "Drag on the left of the screen to walk.")
	tips.define(&"attack", "Hold Attack to strike what is near. The other pads are skills.")
	tips.define(&"bag", "You found something. Open the bag to wear it.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _can_play() or _pilot != null:
		return null
	var size := get_viewport().get_visible_rect().size
	match id:
		&"move":
			return Vector2(size.x * 0.2, size.y * 0.7)
		&"attack":
			return _hud.pad_of(CrawlHud.ATTACK).centre()
		&"bag":
			return _hud.pad_of(CrawlHud.BAG).centre() if not _hero.bag.is_empty() else null
	return null


## Shows what the steps just taken did, and ends the floor when it is over.
func _after_steps() -> void:
	for entry in _run.events.since(_events_seen):
		_react(entry)
	_events_seen = _run.events.total
	_view.refresh(_run)
	_hud.show_state(_run)
	if _run.is_over() and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"swing":
			_view.sweep(_run, _definitions.hero["reach"], false)
			_sound(SoundKit.TAP)
		&"skill":
			var skill := _definitions.skills.filter(
				func(made: Dictionary) -> bool: return made["id"] == entry["skill"]
			)
			if not skill.is_empty() and skill[0]["kind"] == &"around":
				_view.sweep(_run, skill[0]["reach"], true)
			_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM)
		&"hit":
			_view.burst(entry["at"], Color.WHITE if not entry["crit"] else Color("#ffd24a"), 0.4)
		&"killed":
			_view.burst(entry["at"], _definitions.enemy(entry["what"])["color"], 0.8)
			_sound(SoundKit.SELECT)
		&"hurt":
			_sound(SoundKit.ERROR, Haptics.Kind.HEAVY)
			_feel.jolt(_camera, 0.1)
		&"gold":
			_sound(SoundKit.TAP)
		&"found":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
		&"bag_full":
			_hud.say("The bag is full")
		&"level_up":
			_hud.say(tr("Level %d") % entry["level"], true)
			_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.SUCCESS)
		&"boss_down":
			_hud.say("The way down is open")
			_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
		&"drank":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)


## Makes a sound, unless one of its kind was made a moment ago: a blow
## that lands on six enemies is heard once.
func _sound(kind: StringName, haptic: int = -1) -> void:
	if float(_since_sound.get(kind, 1.0)) < _SOUND_GAP:
		return
	_since_sound[kind] = 0.0
	_feel.cue(kind, haptic)


## Settles what the floor's end means for the hero, once, and says so.
func _finish() -> void:
	if _finished or _run == null:
		return
	_finished = true
	_ending = -1.0
	var floor_id := String(_run.described["id"])
	(
		_app
		. track(
			GameApp.GAME_FINISHED,
			{
				"floor": floor_id,
				"depth": _hero.depth,
				"cleared": _run.is_done,
				"seconds": int(_run.seconds()),
				"level": _hero.level,
			}
		)
	)
	if _run.is_done:
		_app.record(BEST_FLOOR, _hero.floors_down())
		_was_last = _hero.descend()
	_save_hero()
	_show_end()


## The sheet for the floor just ended.
func _show_end() -> void:
	if _run.is_dead:
		var fell := tr("The floor will be as you first found it. Everything you carry is kept.")
		_hud.open_end("You fell", fell, "Try again")
		return
	var lines := PackedStringArray(
		[
			tr("Time %d:%02d") % [int(_run.seconds()) / 60, int(_run.seconds()) % 60],
			tr("Felled: %d  ·  Gold found: %d") % [_run.kills, _run.gold_found],
			tr("Things found: %d") % _run.items_found,
		]
	)
	if _was_last:
		lines.append(tr("That was the last floor. The dungeon begins again, deeper."))
	_hud.open_end(
		"The dungeon is cleared" if _was_last else "Floor cleared", "\n".join(lines), "Go down"
	)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
