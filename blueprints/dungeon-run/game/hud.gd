class_name DungeonHud
extends CanvasLayer
## The on-screen controls for a wide screen: the clock, forces and bosses at
## the top left; the section and the way on at the top right; a card for
## each hero along the bottom with its ability; health and cast bars over
## the figures; and the screens between runs, where the dungeon, the key
## level and the party are chosen and upgrades are bought. It shows what it
## is given and reports presses through signals; it holds no game state.

signal ability_pressed(hero_index: int)
signal advance_pressed
signal give_up_pressed
## The player chose what to run and pressed Start.
signal setup_done(dungeon: StringName, level: int, party: Array)
## The choice of run opened or closed. While it is open it covers the
## corner where the pause button is, and has one of its own.
signal setup_shown(open: bool)
signal pause_pressed
signal upgrade_pressed(upgrade_id: StringName)

const _MARGIN := 16
const _FEED_LINES := 3
const _HEROES_HEIGHT := 520
const _STATUS_WIDTH := 400
const _SIDE_WIDTH := 280
const _SHEET_WIDTH := 1120
## A hero below this share of its health is in danger.
const _LOW_HEALTH := 0.35
## The clock changes colour for the last of the time.
const _LAST_SECONDS := 30
const _HURRY := Color("#d9822b")
const _GOOD := Color("#3fae6a")
const _HURT := Color("#d9542b")
const _CAST := Color("#f2c14e")
const _CHAMPION := Color("#ffd24a")
const _FIXED_CAST := Color("#aeb6c0")

## Space to leave free at the top right for the shell's pause button.
var top_right_reserve := 0:
	set(value):
		top_right_reserve = value
		if _side_gap != null:
			_side_gap.custom_minimum_size.y = value

## When true nothing on the HUD moves, for reduced motion.
var still := false

## How many ticks pass in a second, so times can be shown in seconds.
var ticks_per_second := 2

var _root: MarginContainer
var _side_gap: Control
var _clock: Label
var _title: Label
var _time_bar: ProgressBar
var _forces: Label
var _forces_bar: ProgressBar
var _notes: Label
var _feed: Label
var _section: Label
var _advance: Button
var _give_up: Button
var _sure := false
var _hint: Label
var _cards: HBoxContainer
var _card_parts: Array[Dictionary] = []
var _bars: Control
var _marks: Array[Dictionary] = []
var _setup: UiSheet
var _dungeon_row: HBoxContainer
var _level_label: Label
var _affix_label: Label
var _hero_grid: GridContainer
var _party_label: Label
var _start: Button
var _valor_button: Button
var _upgrades: UiSheet
var _upgrade_list: VBoxContainer
var _upgrades_shown := ""
var _content: DungeonDefinitions
var _progress: KeystoneProgress
var _chosen_dungeon := &""
var _chosen_level := 1
var _chosen_party: Array[StringName] = []
var _fill := UiTheme.box(UiTheme.GOOD, 9, 0)
var _low_fill := UiTheme.box(UiTheme.BAD, 9, 0)


func _ready() -> void:
	var theme := UiTheme.build()
	_bars = Control.new()
	_bars.theme = theme
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.draw.connect(_draw_bars)
	add_child(_bars)

	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	SafeArea.follow(_root, _MARGIN)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	_build_status(top)
	_feed = UiParts.outlined_label()
	_feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_feed)
	_build_side(top)

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_hint = UiParts.outlined_label()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint)
	_cards = HBoxContainer.new()
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 10)
	column.add_child(_cards)
	get_viewport().size_changed.connect(_fit_cards)

	_build_setup(theme)
	_build_upgrades(theme)


## Updates the clock, the forces, the section, the feed and the hero cards.
func show_run(run: DungeonRun) -> void:
	var over := run.phase != DungeonRun.Phase.PLAYING
	var left := run.time_limit - run.elapsed()
	_clock.text = _time(absi(left))
	if left < 0:
		_clock.text = "+" + _clock.text
	var hurried := left < _LAST_SECONDS * ticks_per_second
	_clock.add_theme_color_override(
		"font_color", UiTheme.BAD if left < 0 else (_HURRY if hurried else UiTheme.INK)
	)
	var dungeon_name: String = run.definitions.dungeon(run.dungeon_id)["name"]
	_title.text = tr("%s  ·  key %d") % [tr(dungeon_name), run.level]
	_time_bar.max_value = run.time_limit
	_time_bar.value = mini(run.elapsed(), run.time_limit)
	_forces.text = (
		tr("Forces %d of %d") % [mini(run.forces, run.required_forces), run.required_forces]
	)
	_forces_bar.max_value = maxi(run.required_forces, 1)
	_forces_bar.value = mini(run.forces, run.required_forces)
	var bosses := tr("%d boss left") if run.bosses_left() == 1 else tr("%d bosses left")
	var notes := PackedStringArray([bosses % run.bosses_left()])
	if run.deaths > 0:
		var deaths := tr("%d death, +%s") if run.deaths == 1 else tr("%d deaths, +%s")
		notes.append(deaths % [run.deaths, _time(run.penalty)])
	for id in run.affixes():
		notes.append(tr(run.definitions.affix(id)["name"]))
	_notes.text = "  ·  ".join(notes)

	var lines := PackedStringArray()
	for entry in run.feed().slice(-TextSize.feed_lines(self, _FEED_LINES)):
		lines.append(feed_line(entry))
	_feed.text = "\n".join(lines)

	_section.text = (
		"%s\n%s"
		% [
			tr(run.section_name(run.section)),
			tr("%d of %d") % [run.section + 1, run.section_count()]
		]
	)
	var last := run.section >= run.section_count() - 1
	_advance.visible = not last
	_advance.disabled = over or run.in_combat() or not _way_is_clear(run)
	_give_up.disabled = over
	if over or run.in_combat():
		_hint.text = ""
	else:
		_hint.text = tr("Tap a pack to pull it.")
	_show_cards(run, over)


## One happening of the feed in the player's language. The rules word each
## in English; what they name is translated and the sentence made again.
func feed_line(entry: Dictionary) -> String:
	var subject := tr(entry.get("subject", ""))
	var detail := tr(entry.get("detail", ""))
	var line := tr(entry.get("text", ""))
	match entry.get("kind", &""):
		&"pull":
			line = tr("%s joins the fight.") % subject
		&"pull_champion":
			line = tr("%s joins the fight, with a champion.") % subject
		&"interrupt":
			line = tr("%s stops %s.") % [subject, detail]
		&"advance":
			line = tr("The party reaches %s.") % subject
		&"pack_down", &"boss_down":
			line = tr("%s is defeated.") % subject
		&"cast":
			line = tr("%s begins %s.") % [subject, detail]
		&"cast_lands":
			line = tr("%s lands %s.") % [subject, detail]
		&"death":
			line = tr("%s falls.") % subject
	return line


## The marks from DungeonView.marks, drawn as bars on the next frame.
func show_marks(marks: Array[Dictionary]) -> void:
	_marks = marks
	_bars.queue_redraw()


## Shows the screen where a run is chosen, with what the player has.
func open_setup(
	content: DungeonDefinitions, progress: KeystoneProgress, dungeon: StringName, party: Array
) -> void:
	_content = content
	_progress = progress
	_chosen_dungeon = dungeon if content.dungeons.has(dungeon) else content.dungeon_ids[0]
	_chosen_level = progress.key_level
	_chosen_party.clear()
	for member: Variant in party:
		var id := StringName(str(member))
		if content.heroes.has(id) and not _chosen_party.has(id):
			_chosen_party.append(id)
	_chosen_party.resize(mini(_chosen_party.size(), content.party_size))
	_fill_setup()
	_setup.visible = true
	_upgrades.visible = false


func close_setup() -> void:
	_setup.visible = false
	_upgrades.visible = false


## True while the setup screen or the upgrades are open.
func setup_open() -> bool:
	return _setup.visible or _upgrades.visible


## Refreshes the setup screen and the upgrades after something was bought.
func show_progress() -> void:
	if _setup.visible:
		_fill_setup()
	if _upgrades.visible:
		_fill_upgrades()


func open_upgrades() -> void:
	_upgrades_shown = ""
	_fill_upgrades()
	_upgrades.visible = true


## The middle of something on the HUD, for pointing it out: &"forces",
## &"advance", or a hero's ability button by its index.
func spot(what: Variant) -> Vector2:
	var control: Control = _forces_bar
	if what is int:
		if what < 0 or what >= _card_parts.size():
			return Vector2.ZERO
		control = _card_parts[what]["button"]
	elif what == &"advance":
		control = _advance
	return control.global_position + control.size * 0.5


## The setup screen and the upgrades are worded again when the language
## changes; the scene shows the run again itself.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _setup != null and _content != null:
		_upgrades_shown = ""
		show_progress()


## Whether the Move on button can be pressed now.
func can_advance() -> bool:
	return _advance.visible and not _advance.disabled


## A number of ticks as minutes and seconds.
func _time(ticks: int) -> String:
	var seconds := ceili(float(maxi(ticks, 0)) / maxi(ticks_per_second, 1))
	return "%d:%02d" % [seconds / 60, seconds % 60]


## Whether the rules would let the party walk on, fight aside: no boss is
## alive here and enough forces are left ahead.
func _way_is_clear(run: DungeonRun) -> bool:
	var ahead := 0
	for index in run.pack_count():
		var pack := run.pack(index)
		if pack["section"] == run.section and pack["boss"] and pack["state"] != &"cleared":
			return false
		if pack["section"] > run.section:
			ahead += pack["count"]
	return run.forces + ahead >= run.required_forces


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _STATUS_WIDTH
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_clock = Label.new()
	UiTheme.make_title(_clock, 44)
	row.add_child(_clock)
	_title = UiParts.small_label()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# A long name goes onto a second line; it is never cut off.
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_title)
	_time_bar = UiParts.meter()
	box.add_child(_time_bar)
	_forces = UiParts.small_label()
	box.add_child(_forces)
	_forces_bar = UiParts.meter()
	box.add_child(_forces_bar)
	_notes = UiParts.small_label()
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notes)


func _build_side(parent: Control) -> void:
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = _SIDE_WIDTH
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_theme_constant_override("separation", 8)
	parent.add_child(side)
	_side_gap = Control.new()
	_side_gap.custom_minimum_size.y = top_right_reserve
	_side_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(_side_gap)
	_section = UiParts.outlined_label()
	_section.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(_section)
	_advance = UiTheme.button("Move on")
	_advance.custom_minimum_size.y = 76
	_advance.pressed.connect(advance_pressed.emit)
	side.add_child(_advance)
	_give_up = UiTheme.button("Give up")
	_give_up.custom_minimum_size.y = 60
	_give_up.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_give_up.pressed.connect(_on_give_up_pressed)
	side.add_child(_give_up)


## Giving up takes two presses, so a slip of the thumb does not end a run.
func _on_give_up_pressed() -> void:
	if not _sure:
		_sure = true
		_give_up.text = "Really give up?"
		get_tree().create_timer(3.0).timeout.connect(_forget_give_up)
		return
	_forget_give_up()
	give_up_pressed.emit()


func _forget_give_up() -> void:
	_sure = false
	_give_up.text = "Give up"


## One card for each hero: name, health and the ability's button.
func _show_cards(run: DungeonRun, over: bool) -> void:
	if _card_parts.size() != run.hero_count():
		for child in _cards.get_children():
			_cards.remove_child(child)
			child.queue_free()
		_card_parts.clear()
		for index in run.hero_count():
			_card_parts.append(_add_card(index, run.hero_count()))
	var target := run.enemy(run.focus())
	var castable: bool = target.get("casting", 0) > 0 and target.get("interruptible", false)
	for index in run.hero_count():
		var hero := run.hero(index)
		var parts := _card_parts[index]
		var ability: Dictionary = hero["ability"]
		var name_label: Label = parts["name"]
		name_label.text = tr(hero["name"])
		name_label.add_theme_color_override("font_color", hero["color"].darkened(0.25))
		var health: ProgressBar = parts["health"]
		health.max_value = hero["max_health"]
		health.value = hero["health"]
		# A hero in danger shows it on its card.
		var low: bool = hero["health"] < hero["max_health"] * _LOW_HEALTH and not hero["dead"]
		health.add_theme_stylebox_override("fill", _low_fill if low else _fill)
		var number: Label = parts["number"]
		number.text = tr("fallen") if hero["dead"] else str(hero["health"])
		var button: Button = parts["button"]
		button.text = tr(ability["name"])
		if hero["cooldown"] > 0:
			button.text = "%s  %s" % [tr(ability["name"]), _time(hero["cooldown"])]
		var useless: bool = ability["kind"] == "interrupt" and not castable
		button.disabled = over or hero["dead"] or hero["cooldown"] > 0 or useless
		# An ability that has just come back says so.
		if parts["cooling"] and hero["cooldown"] == 0 and not hero["dead"] and not over:
			Motion.pop(button, still)
		parts["cooling"] = hero["cooldown"] > 0
		# An interrupt that would land now is worth a look.
		var urgent: bool = ability["kind"] == "interrupt" and castable and not button.disabled
		button.modulate = Color(1.0, 0.86, 0.5) if urgent else Color.WHITE
		var panel: Control = parts["panel"]
		panel.modulate.a = 0.6 if hero["dead"] else 1.0


## How wide a hero's card is when there are [param count] of them: as wide
## as the screen lets them all be, between a least and a most.
func _card_width(count: int) -> int:
	var room := minf(get_viewport().get_visible_rect().size.x - 2.0 * _MARGIN - 28.0, 1200.0)
	return clampi(int(room) / maxi(count, 1) - 10, 190, 300)


## Gives the cards the width the screen now has for them.
func _fit_cards() -> void:
	for child in _cards.get_children():
		if child is Control and not child.is_queued_for_deletion():
			(child as Control).custom_minimum_size.x = _card_width(_cards.get_child_count())


func _add_card(index: int, count: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _card_width(count)
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 18, 10))
	_cards.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var name_label := Label.new()
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_override("font", UiTheme.font(UiTheme.TITLE_WEIGHT))
	name_label.add_theme_font_size_override("font_size", 26)
	row.add_child(name_label)
	var number := UiParts.small_label()
	row.add_child(number)
	var health := UiParts.meter()
	box.add_child(health)
	var button := UiTheme.button("")
	button.custom_minimum_size.y = 72
	# A translated name can be longer than the card; it wraps onto a second line.
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(ability_pressed.emit.bind(index))
	box.add_child(button)
	return {
		"cooling": false,
		"panel": panel,
		"name": name_label,
		"number": number,
		"health": health,
		"button": button
	}


## Health over every figure, and a cast bar with its name over a caster.
func _draw_bars() -> void:
	var font := UiTheme.font(UiTheme.TITLE_WEIGHT)
	if font == null:
		font = ThemeDB.fallback_font
	for mark in _marks:
		var at: Vector2 = mark["screen"]
		var width := 150.0 if mark["boss"] else 64.0
		var height := 12.0 if mark["boss"] else 9.0
		if mark.get("champion", false):
			width = 96.0
			height = 11.0
		var frame := Rect2(at.x - width * 0.5, at.y - height, width, height)
		if mark["focus"]:
			_bars.draw_rect(frame.grow(4.0), Color(1.0, 0.88, 0.54))
		_bars.draw_rect(frame.grow(2.0), Color(0.08, 0.1, 0.12, 0.85))
		var fill := frame
		fill.size.x = width * clampf(mark["health"], 0.0, 1.0)
		_bars.draw_rect(fill, _GOOD if mark["hero"] else _HURT)
		if mark.get("champion", false):
			# A champion wears a gold diamond at the end of its bar.
			var tip := frame.position + Vector2(-12.0, height * 0.5)
			var reach := height * 0.5 + 5.0
			(
				_bars
				. draw_colored_polygon(
					PackedVector2Array(
						[
							tip + Vector2(0.0, -reach),
							tip + Vector2(reach, 0.0),
							tip + Vector2(0.0, reach),
							tip + Vector2(-reach, 0.0),
						]
					),
					_CHAMPION
				)
			)
		if mark["cast"] < 0.0:
			continue
		var cast := Rect2(frame.position - Vector2(0.0, height + 8.0), Vector2(width, height))
		_bars.draw_rect(cast.grow(2.0), Color(0.08, 0.1, 0.12, 0.85))
		var done := cast
		done.size.x = width * clampf(mark["cast"], 0.0, 1.0)
		_bars.draw_rect(done, _CAST if mark["stoppable"] else _FIXED_CAST)
		var text := tr(mark["cast_name"])
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		var where := Vector2(at.x - size.x * 0.5, cast.position.y - 8.0)
		_bars.draw_string_outline(
			font, where, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.8)
		)
		_bars.draw_string(font, where, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)


func _build_setup(theme: Theme) -> void:
	_setup = UiSheet.create(theme, _SHEET_WIDTH)
	add_child(_setup)
	_setup.visibility_changed.connect(func() -> void: setup_shown.emit(_setup.visible))
	var box := _setup.content
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 20)
	box.add_child(halves)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 440
	left.add_theme_constant_override("separation", 10)
	halves.add_child(left)
	var heading := Label.new()
	heading.text = "Choose a run"
	UiTheme.make_title(heading, 36)
	left.add_child(heading)
	_dungeon_row = HBoxContainer.new()
	_dungeon_row.add_theme_constant_override("separation", 8)
	left.add_child(_dungeon_row)
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 8)
	left.add_child(level_row)
	var lower := UiTheme.button("−", 84)
	lower.custom_minimum_size.y = 76
	lower.pressed.connect(_change_level.bind(-1))
	level_row.add_child(lower)
	_level_label = Label.new()
	_level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.make_title(_level_label, 32)
	level_row.add_child(_level_label)
	var higher := UiTheme.button("+", 84)
	higher.custom_minimum_size.y = 76
	higher.pressed.connect(_change_level.bind(1))
	level_row.add_child(higher)
	_affix_label = UiParts.small_label()
	_affix_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_affix_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_affix_label)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	halves.add_child(right)
	var party_row := HBoxContainer.new()
	right.add_child(party_row)
	_party_label = Label.new()
	_party_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.make_title(_party_label, 36)
	party_row.add_child(_party_label)
	var pause := UiSheet.corner_button("II", "Pause")
	pause.pressed.connect(pause_pressed.emit)
	party_row.add_child(pause)
	_hero_grid = GridContainer.new()
	_hero_grid.columns = 2
	_hero_grid.add_theme_constant_override("h_separation", 8)
	_hero_grid.add_theme_constant_override("v_separation", 8)
	_hero_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# All on show as a rule; they scroll when words are long and large.
	_setup.add_snug_list(_HEROES_HEIGHT, right).add_child(_hero_grid)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	_valor_button = UiTheme.button("", 440)
	_valor_button.custom_minimum_size.y = 84
	_valor_button.pressed.connect(open_upgrades)
	buttons.add_child(_valor_button)
	_start = UiTheme.button("Start")
	_start.custom_minimum_size.y = 84
	_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start.pressed.connect(_on_start_pressed)
	buttons.add_child(_start)


func _build_upgrades(theme: Theme) -> void:
	_upgrades = UiSheet.create(theme, 760)
	add_child(_upgrades)
	_upgrade_list = _upgrades.add_list(440)
	var close := UiTheme.button("Back")
	close.custom_minimum_size.y = 84
	close.pressed.connect(_close_upgrades)
	_upgrades.content.add_child(close)


func _close_upgrades() -> void:
	_upgrades.visible = false
	_fill_setup()


func _fill_setup() -> void:
	for child in _dungeon_row.get_children():
		_dungeon_row.remove_child(child)
		child.queue_free()
	for id in _content.dungeon_ids:
		var described := _content.dungeon(id)
		var best := _progress.best(id)
		var note := tr("not yet timed")
		if not best.is_empty():
			note = tr("best: key %d in %s") % [best["level"], _time(best["elapsed"])]
		var button := UiTheme.button("%s\n%s" % [tr(described["name"]), note])
		button.toggle_mode = true
		button.button_pressed = id == _chosen_dungeon
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 110
		# A long name wraps, so this half leaves the heroes their room.
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		button.pressed.connect(_choose_dungeon.bind(id))
		_dungeon_row.add_child(button)

	_chosen_level = clampi(_chosen_level, 1, _progress.key_level)
	_level_label.text = tr("Key level %d") % _chosen_level
	var limit: int = _content.dungeon(_chosen_dungeon)["time_limit"]
	var lines := PackedStringArray(
		[tr("Time limit %s. Your key is level %d.") % [_time(limit), _progress.key_level]]
	)
	for id in _content.affixes_at(_chosen_level):
		var affix := _content.affix(id)
		lines.append("%s: %s" % [tr(affix["name"]), tr(affix["description"])])
	_affix_label.text = "\n".join(lines)

	for child in _hero_grid.get_children():
		_hero_grid.remove_child(child)
		child.queue_free()
	for id in _content.hero_ids:
		var hero := _content.hero(id)
		var ability: Dictionary = hero["ability"]
		var button := UiTheme.button(
			(
				"%s  ·  %s\n%s: %s"
				% [
					tr(hero["name"]),
					tr(hero["role"]),
					tr(ability["name"]),
					tr(ability["description"])
				]
			)
		)
		button.toggle_mode = true
		button.button_pressed = _chosen_party.has(id)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(220, 110)
		button.add_theme_font_size_override("font_size", 22)
		button.pressed.connect(_toggle_hero.bind(id))
		_hero_grid.add_child(button)
	_party_label.text = tr("Party  %d of %d") % [_chosen_party.size(), _content.party_size]
	_start.disabled = _chosen_party.is_empty()
	_start.text = "Start" if not _chosen_party.is_empty() else "Choose a hero"
	_valor_button.text = tr("Upgrades  ·  %d valor") % _progress.valor


func _choose_dungeon(id: StringName) -> void:
	_chosen_dungeon = id
	_fill_setup()


func _change_level(by: int) -> void:
	_chosen_level = clampi(_chosen_level + by, 1, _progress.key_level)
	_fill_setup()


## Adds a hero to the party or takes one out. A full party stays as it is.
func _toggle_hero(id: StringName) -> void:
	if _chosen_party.has(id):
		_chosen_party.erase(id)
	elif _chosen_party.size() < _content.party_size:
		_chosen_party.append(id)
	_fill_setup()


func _on_start_pressed() -> void:
	if _chosen_party.is_empty():
		return
	setup_done.emit(_chosen_dungeon, _chosen_level, _chosen_party.duplicate())


## Rebuilds the upgrade list, but only when what it says has changed, so a
## button is never replaced under a finger.
func _fill_upgrades() -> void:
	_upgrades.set_title(tr("Upgrades  ·  %d valor") % _progress.valor)
	var rows: Array[Dictionary] = []
	for id in _content.upgrade_ids:
		var upgrade := _content.upgrade(id)
		var note := tr("%d valor") % upgrade["cost"]
		var available: bool = _progress.valor >= upgrade["cost"]
		if _progress.owns(id):
			note = tr("owned")
			available = false
		else:
			for needed: StringName in upgrade["requires"]:
				if not _progress.owns(needed):
					note = tr("needs %s") % tr(_content.upgrade(needed)["name"])
					available = false
		var text := "%s  ·  %s\n%s" % [tr(upgrade["name"]), note, tr(upgrade["description"])]
		rows.append({"id": id, "text": text, "disabled": not available})
	var shown := str(rows)
	if shown == _upgrades_shown:
		return
	_upgrades_shown = shown
	for child in _upgrade_list.get_children():
		_upgrade_list.remove_child(child)
		child.queue_free()
	for row in rows:
		var button := UiTheme.button(row["text"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 100
		button.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		button.disabled = row["disabled"]
		button.pressed.connect(upgrade_pressed.emit.bind(row["id"]))
		_upgrade_list.add_child(button)
