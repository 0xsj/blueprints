extends Node3D
## The realm walk scene. It owns input, the camera behind the hero and the
## HUD, steps the island in time with the clock, keeps the hero, and asks
## RealmRun and RealmHero for every rule decision.

const DEFINITIONS_PATH := "res://data/realm.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. The hero is saved, where they stand and all; what is out on the
## island is not, and is found afresh.
const SAVE_VERSION := 1
const HERO_SLOT := &"hero"
const BEST_LEVEL := &"level"
## The camera sits this far behind the hero and looks at a point this far
## above their feet. It can be tipped between these angles.
const _CAMERA_BACK := 10.5
const _CAMERA_LOOK_UP := 1.6
const _CAMERA_FOV := 62.0
const _PITCH_LEAST := 0.12
const _PITCH_MOST := 1.1
## How far a drag across the whole screen turns the camera, in radians.
const _LOOK_TURN := 3.6
## The camera comes round behind a hero who walks, this fast, unless the
## player has turned it within this many seconds.
const _FOLLOW := 0.9
const _LEFT_ALONE := 2.0
const _SAVE_EVERY := 15.0
const _SOUND_GAP := 0.07
const _START_OVER := "Start again with a new hero? The one you have will be lost."

var _definitions: RealmDefinitions
var _hero: RealmHero
var _run: RealmRun
var _clock := SimClock.new(RealmRun.TICKS_PER_SECOND)
var _coach := UiCoach.new()
var _events_seen := 0
var _since_save := 0.0
var _since_sound := {}
var _has_save := false
var _yaw := 0.0
var _pitch := 0.5
var _since_look := 100.0
## Walks the island by itself when set, for captures.
var _pilot: RealmPilot
## Which finger is on the stick, which is turning the camera, and which
## pad each other finger is on.
var _stick_finger: Variant = null
var _look_finger: Variant = null
var _look_from := Vector2.ZERO
var _fingers := {}
var _touched := false
## What the keys or a test have the hero doing, when no thumb does: as
## the stick would be pushed.
var _heading := Vector2.ZERO

@onready var _camera: Camera3D = $Camera
@onready var _view: RealmView = $Island
@onready var _hud: RealmHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.fov = _CAMERA_FOV

	var loaded := RealmDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_hero = RealmHero.create(_definitions)
	_view.build(_definitions)
	_hud.build_pads(_definitions)
	_hud.equip_pressed.connect(equip)
	_hud.sell_pressed.connect(sell)
	_hud.wake_pressed.connect(wake)
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.bests.define(BEST_LEVEL, "Highest level")
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_hero()
	# The island lies behind the menu, where the hero stands.
	_set_up()
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	for kind: StringName in _since_sound:
		_since_sound[kind] += delta
	_since_look += delta
	if _run != null and _run.is_dead and _hud.visible and not _hud.fallen_open():
		# The hero fell by something other than a step of the island's.
		_after_steps()
	if not _can_play():
		_follow(delta)
		return
	_since_save += delta
	if _since_save >= _SAVE_EVERY:
		_save_hero()
	if _pilot == null:
		var pushed := _hud.stick.direction() if _hud.stick.is_held() else _keys()
		_run.steer(to_world(pushed))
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
		_dragged(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not _touched:
			_finger(&"mouse", event.position, event.pressed)
	elif event is InputEventMouseMotion and not _touched:
		_dragged(&"mouse", event.position)
	elif event is InputEventKey and not event.echo:
		_key(event.keycode, event.pressed)


## Which way on the island a push of the stick is, with the camera where
## it is: up the screen is away from the camera.
func to_world(pushed: Vector2) -> Vector2:
	var forward := Vector2(sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), sin(_yaw))
	return (right * pushed.x - forward * pushed.y).limit_length(1.0)


## Pushes the stick this way until told otherwise, as the keys do; a
## thumb on the stick takes over while it is there.
func steer(pushed: Vector2) -> void:
	_heading = pushed


## Turns the camera by this much of a screen's width and height dragged.
func look(dragged: Vector2) -> void:
	_yaw = wrapf(_yaw + dragged.x * _LOOK_TURN, -PI, PI)
	_pitch = clampf(_pitch + dragged.y * _LOOK_TURN * 0.5, _PITCH_LEAST, _PITCH_MOST)
	_since_look = 0.0
	if dragged != Vector2.ZERO:
		_app.complete_tip(&"look")


## Presses or lets go of a pad, by its id, as a thumb on it does.
func press(id: StringName, pressed: bool = true) -> void:
	if not _can_play():
		return
	_hud.hold(id, pressed)
	if id == RealmHud.ATTACK:
		_run.hold_attack(pressed)
		if pressed:
			_run.attack()
			_app.complete_tip(&"attack")
		return
	if not pressed:
		return
	match id:
		RealmHud.POTION:
			if _run.drink().is_failure():
				_sound(SoundKit.ERROR)
		RealmHud.BAG:
			open_bag()
		RealmHud.JOURNAL:
			_let_go_of_everything()
			_hud.open_journal(_run)
		RealmHud.ACT:
			interact()
		_:
			for index in _definitions.skills.size():
				if id == RealmHud.skill_id(index) and _run.use_skill(index).is_failure():
					_sound(SoundKit.ERROR)
	_after_steps()


## Speaks to whoever is near, or gathers what is.
func interact() -> void:
	var done := _run.interact()
	if done.is_failure():
		return
	var came: Dictionary = done.value()
	_app.complete_tip(&"talk")
	if came["kind"] == &"node":
		_feel.cue(SoundKit.PLACE, Haptics.Kind.LIGHT)
		_after_steps()
		return
	_let_go_of_everything()
	var said := tr(came["says"])
	if came["finished"] != &"":
		var quest := _definitions.quest(came["finished"])
		var won := PackedStringArray([tr("%d xp") % quest["xp"]])
		if int(quest["gold"]) > 0:
			won.append(tr("%d gold") % quest["gold"])
		if not (came.get("item", {}) as Dictionary).is_empty():
			won.append(tr("something for the bag"))
		said += "\n\n" + tr("You are given: %s.") % ", ".join(won)
	elif came["gave"] != &"":
		said += "\n\n" + tr("New quest: %s") % tr(_definitions.quest(came["gave"])["name"])
	_hud.open_talk(_definitions.npc(came["npc"])["name"], said)
	_save_hero()
	_after_steps()


func open_bag() -> void:
	if _hero == null or _run == null:
		return
	_let_go_of_everything()
	_hud.open_bag(_hero)


func equip(index: int) -> void:
	if _hero.gear.equip(index).is_failure():
		return
	_feel.cue(SoundKit.PLACE, Haptics.Kind.LIGHT)
	_changed_bag()


func sell(index: int) -> void:
	if _hero.sell(index).is_failure():
		return
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	_changed_bag()


## Wakes a fallen hero where they began.
func wake() -> void:
	if _run == null or not _run.is_dead:
		return
	_run.revive()
	_hud.close_sheets()
	_save_hero()
	_snap_camera()
	_after_steps()


## A new hero in the village, tips and all, for captures.
func debug_fresh() -> void:
	_debug_start()
	_app.settings.set_value(GameApp.TIPS, true)


## The island walked by itself for this many tens of seconds from the
## start of the story, and going on, for captures.
func debug_walk(tens: int) -> void:
	_debug_start()
	_pilot = RealmPilot.new()
	for tick in RealmRun.TICKS_PER_SECOND * 10 * clampi(tens, 0, 120):
		_pilot.act(_run)
		_run.step()
	# What was said on the way is long past.
	_events_seen = _run.events.total
	_after_steps()
	_snap_camera()


## The journal part of the way through the story, for captures.
func debug_journal() -> void:
	debug_walk(14)
	_pilot = null
	_hud.open_journal(_run)


## What the first person says, for captures.
func debug_talk() -> void:
	_debug_start()
	_run.at = _definitions.npc(_definitions.npc_ids[0])["at"] + Vector2(1.2, 0.6)
	_run.step()
	_snap_camera()
	interact()


## The bag with things in it to choose between, for captures.
func debug_bag() -> void:
	_debug_start()
	var rng := SeededRng.new(8)
	for slot in GearTable.SLOTS:
		_hero.gear.take(GearItems.roll(_definitions.gear, rng, 2, slot, &""))
		_hero.gear.equip(_hero.gear.held.size() - 1)
	for count in 6:
		_hero.gear.take(GearItems.roll(_definitions.gear, rng, 3))
	_hero.gold = 240
	_hud.show_state(_run)
	open_bag()


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_hero = RealmHero.create(_definitions)
	_shell.start_playing()
	_begin()


## Puts the hero on the island where they stand.
func _set_up() -> void:
	_run = RealmRun.create(_definitions, _hero, _hero.kills * 7919 + _hero.deaths * 104729 + 23)
	_events_seen = _run.events.total
	_pilot = null
	_heading = Vector2.ZERO
	_since_save = 0.0
	_clock = SimClock.new(RealmRun.TICKS_PER_SECOND)
	_let_go_of_everything()
	_view.refresh(_run)
	_snap_camera()
	_hud.show_state(_run)


func _begin() -> void:
	_set_up()
	_hud.close_sheets()
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED, {"level": _hero.level})


func _can_play() -> bool:
	return _run != null and _hud.visible and not _hud.sheet_open() and not _run.is_dead


## Takes a finger going down or coming up: on a pad it is that pad's, on
## the left it is the stick's, and anywhere else it turns the camera.
func _finger(finger: Variant, at: Vector2, pressed: bool) -> void:
	if pressed:
		var id := _hud.pad_at(at)
		if id != &"":
			_fingers[finger] = id
			press(id, true)
		elif _stick_finger == null and _hud.is_stick_side(at):
			_stick_finger = finger
			_hud.stick.pressed(at)
		elif _look_finger == null:
			_look_finger = finger
			_look_from = at
		return
	if _stick_finger == finger:
		_stick_finger = null
		_hud.stick.released()
	elif _look_finger == finger:
		_look_finger = null
	elif _fingers.has(finger):
		var id: StringName = _fingers[finger]
		_fingers.erase(finger)
		if not _fingers.values().has(id):
			press(id, false)


func _dragged(finger: Variant, at: Vector2) -> void:
	if _stick_finger == finger:
		_hud.stick.moved(at)
	elif _look_finger == finger:
		var size := get_viewport().get_visible_rect().size
		look((at - _look_from) / size)
		_look_from = at


func _key(code: Key, pressed: bool) -> void:
	match code:
		KEY_SPACE, KEY_J:
			press(RealmHud.ATTACK, pressed)
		KEY_K:
			press(RealmHud.skill_id(0), pressed)
		KEY_L:
			press(RealmHud.skill_id(1), pressed)
		KEY_Q:
			press(RealmHud.POTION, pressed)
		KEY_E:
			press(RealmHud.ACT, pressed)
		KEY_B, KEY_I:
			press(RealmHud.BAG, pressed)
		KEY_TAB:
			press(RealmHud.JOURNAL, pressed)


func _keys() -> Vector2:
	var keys := Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
	return keys if keys != Vector2.ZERO else _heading


func _let_go_of_everything() -> void:
	_stick_finger = null
	_look_finger = null
	_fingers.clear()
	if _hud != null and _hud.stick != null:
		_hud.stick.released()
		_hud.hold(RealmHud.ATTACK, false)
	if _run != null:
		_run.hold_attack(false)
		_run.steer(Vector2.ZERO)


## Keeps the camera behind the hero. Left alone while the hero walks, it
## comes round to look the way they are going.
func _follow(delta: float) -> void:
	if _run == null:
		return
	var walking := _run.facing
	var forward := Vector2(sin(_yaw), -cos(_yaw))
	var moving := _pilot != null or _hud.stick.is_held() or _keys() != Vector2.ZERO
	var may_turn := _since_look > _LEFT_ALONE and not _app.reduced_motion()
	if moving and may_turn and walking.dot(forward) > -0.3:
		var wanted := atan2(walking.x, -walking.y)
		_yaw = lerp_angle(_yaw, wanted, clampf(delta * _FOLLOW, 0.0, 1.0))
	_aim()


func _snap_camera() -> void:
	if _run != null:
		_yaw = atan2(_run.facing.x, -_run.facing.y)
	_aim()


## Puts the camera where its angles say, and never under the ground.
func _aim() -> void:
	if _run == null:
		return
	var forward := Vector2(sin(_yaw), -cos(_yaw))
	var feet := _view.spot(_run.at)
	var back := _CAMERA_BACK * cos(_pitch)
	var eye := (
		feet
		+ Vector3(
			-forward.x * back, _CAMERA_BACK * sin(_pitch) + _CAMERA_LOOK_UP, -forward.y * back
		)
	)
	var ground := _view.spot(Vector2(eye.x, eye.z)).y + 0.8
	eye.y = maxf(eye.y, ground)
	_camera.position = eye
	_camera.look_at(feet + Vector3(0.0, _CAMERA_LOOK_UP, 0.0))


func _load_hero() -> void:
	var loaded := _app.read_game(HERO_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = RealmHero.restore(_definitions, loaded.value())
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


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	if _hero != null and _run != null and (_run.tick > 0 or _has_save):
		if _run.is_dead:
			_run.revive()
		_save_hero()
		_set_up()
	_shell.set_continue_available(_has_save, _START_OVER)


func _on_new_game_requested() -> void:
	_hero = RealmHero.create(_definitions)
	_save_hero()
	_begin()


func _on_continue_requested() -> void:
	_begin()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"move", "Drag on the left of the screen to walk.")
	tips.define(&"look", "Drag anywhere else to look around.")
	tips.define(&"talk", "Someone with a ! has work for you. Go up to them and press Talk.")
	tips.define(&"attack", "Hold Attack to strike what is near. The other pads are skills.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


func _tip_target(id: StringName) -> Variant:
	if not _can_play() or _pilot != null:
		return null
	var size := get_viewport().get_visible_rect().size
	match id:
		&"move":
			return Vector2(size.x * 0.2, size.y * 0.72)
		&"look":
			return Vector2(size.x * 0.6, size.y * 0.4)
		&"talk":
			var act := _hud.pad_of(RealmHud.ACT)
			return act.centre() if act.visible else Vector2(size.x * 0.5, size.y * 0.3)
		&"attack":
			return _hud.pad_of(RealmHud.ATTACK).centre() if _run.in_fight() else null
	return null


func _after_steps() -> void:
	for entry in _run.events.since(_events_seen):
		_react(entry)
	_events_seen = _run.events.total
	_view.refresh(_run)
	_hud.show_state(_run)
	if _run.is_dead and not _hud.fallen_open():
		_let_go_of_everything()
		_app.track(GameApp.GAME_FINISHED, {"level": _hero.level, "fell": true})
		_hud.open_fallen(_definitions.place(_definitions.start)["name"])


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
			_app.record(BEST_LEVEL, entry["level"])
		&"discovered":
			_hud.say(tr("Found: %s") % tr(_definitions.place(entry["place"])["name"]), true)
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
		&"quest_ready":
			_hud.say("Quest ready to hand in")
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
		&"quest_done":
			_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
			_save_hero()
			if _hero.journal.all_done():
				_app.track(GameApp.GAME_FINISHED, {"level": _hero.level, "fell": false})
		&"drank":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)


func _sound(kind: StringName, haptic: int = -1) -> void:
	if float(_since_sound.get(kind, 1.0)) < _SOUND_GAP:
		return
	_since_sound[kind] = 0.0
	_feel.cue(kind, haptic)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
