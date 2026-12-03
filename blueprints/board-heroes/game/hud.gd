class_name BoardHud
extends CanvasLayer
## The on-screen controls: the players and their money, recent happenings,
## the space that was tapped, the turn's buttons, and the hero picker shown
## before a game. It shows what it is given and reports presses through
## signals; it holds no game state.

signal roll_pressed
signal power_pressed
signal accept_pressed
signal decline_pressed
signal space_closed
## The player has picked a hero and how many computer players to face.
signal setup_done(hero: StringName, opponents: int)
## The choice of hero opened or closed. While it is open it covers the
## corner where the pause button is, and has one of its own.
signal setup_shown(open: bool)
signal pause_pressed

const _MARGIN := 20
const _SIDE_WIDTH := 400
const _FEED_LINES := 3
const _HEROES_HEIGHT := 420
const _SWATCH := 30
const _MAX_OPPONENTS := BoardGame.MAX_PLAYERS - 1

var _root: MarginContainer
var _round: Label
var _rows: VBoxContainer
var _feed: Label
var _space_panel: PanelContainer
var _space_title: Label
var _space_text: Label
var _prompt: Label
var _buttons: HBoxContainer
var _first: Button
var _second: Button
var _first_action := &""
var _second_action := &""
var _overlay: UiSheet
var _hero_list: GridContainer
var _hero_buttons: Dictionary = {}
var _opponent_buttons: Array[Button] = []
var _chosen_hero := &""
var _chosen_opponents := 2


func _ready() -> void:
	var theme := UiTheme.build()
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	SafeArea.follow(_root, _MARGIN)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	_root.add_child(column)
	# Everything keeps to a column down the left: the players at the top and
	# the turn's buttons at the bottom, with the board to the right of it.
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = _SIDE_WIDTH
	side.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_theme_constant_override("separation", 10)
	column.add_child(side)
	_build_players(side)
	# With the players and the feed, so it never covers the space it is about.
	_build_space_panel(side)

	_feed = UiParts.outlined_label()
	_feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_feed)

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(gap)
	_build_turn_panel(side)
	_build_setup(theme)
	hide_space()


## Updates the players, the feed and the turn's buttons. While
## [param busy], something is still being shown on the board, so nothing can
## be pressed.
func show_state(game: BoardGame, busy: bool) -> void:
	_round.text = (
		tr("Round %d of %d")
		% [mini(game.round_number, game.definitions.max_rounds), game.definitions.max_rounds]
	)
	_fill_players(game)
	var lines := PackedStringArray()
	for entry in game.feed().slice(-TextSize.feed_lines(self, _FEED_LINES)):
		lines.append(feed_line(game, entry))
	_feed.text = "\n".join(lines)
	_show_turn(game, busy)


## One happening of the feed in the player's language. The rules word each
## in English; what they name is translated and the sentence made again.
func feed_line(game: BoardGame, entry: Dictionary) -> String:
	var who := tr(game.player(entry.get("player", BoardGame.NO_ONE)).get("name", ""))
	var where := tr(game.space(entry.get("space", BoardGame.NO_ONE)).get("name", ""))
	var amount: int = entry.get("amount", 0)
	var line := tr(entry.get("text", ""))
	match entry.get("kind", &""):
		&"power":
			line = tr("%s uses %s.") % [who, tr(entry.get("subject", ""))]
		&"buy":
			line = tr("%s buys %s.") % [who, where]
		&"upgrade":
			line = tr("%s upgrades %s.") % [who, where]
		&"lap":
			line = tr("%s collects %d.") % [who, amount]
		&"pass":
			line = tr("%s cannot afford %s.") % [who, where]
		&"tax":
			line = tr("%s pays %d at %s.") % [who, amount, where]
		&"shield":
			line = tr("%s pays no rent at %s.") % [who, where]
		&"rent":
			var other := tr(game.player(entry.get("other", BoardGame.NO_ONE)).get("name", ""))
			line = tr("%s pays %s %d for %s.") % [who, other, amount, where]
		&"sale":
			line = tr("%s sells %s for %d.") % [who, where, amount]
		&"out":
			line = tr("%s is out of the game.") % who
		&"over":
			line = tr("%s wins.") % who
	return line


## Disables the turn's buttons until the next [method show_state].
func set_busy() -> void:
	_first.disabled = true
	_second.disabled = true


## Shows what is known about one space.
func show_space(game: BoardGame, index: int) -> void:
	var space := game.space(index)
	if space.is_empty():
		hide_space()
		return
	_space_title.text = tr(space["name"])
	var lines := PackedStringArray()
	match space["kind"]:
		"property":
			var district := game.definitions.district(space["district"])
			lines.append(tr("%s  ·  costs %d") % [tr(district.get("name", "")), space["price"]])
			var holder: int = space["owner"]
			if holder == BoardGame.NO_ONE:
				lines.append(tr("For sale. Rent %d.") % space["rent_now"])
			else:
				var owned := (
					tr("%s owns it, level %d of %d. Rent %d.")
					% [
						tr(game.player(holder)["name"]),
						space["level"],
						game.definitions.max_level,
						space["rent_now"]
					]
				)
				if space["complete"]:
					owned += "  ·  " + tr("whole district")
				lines.append(owned)
		"tax":
			lines.append(tr("Pay %d to the bank.") % space["amount"])
		"event":
			lines.append(tr("Something happens: money, a move, or a bonus for a few turns."))
		"start":
			lines.append(tr("Collect %d each time you pass.") % game.definitions.lap_bonus)
		_:
			lines.append(tr("Nothing happens here."))
	_space_text.text = "\n".join(lines)
	_space_panel.visible = true
	_feed.visible = false


## The middle of one of the turn's two buttons, for pointing it out, or
## null while it cannot be pressed.
func spot(first: bool) -> Variant:
	return UiParts.centre_of(_first if first else _second)


func hide_space() -> void:
	_space_panel.visible = false
	_feed.visible = true


## Shows the hero picker. The last choices are kept between games.
func show_setup(definitions: BoardDefinitions) -> void:
	for child in _hero_list.get_children():
		child.queue_free()
	_hero_buttons.clear()
	if not definitions.heroes.has(_chosen_hero):
		_chosen_hero = definitions.hero_ids[0] if not definitions.hero_ids.is_empty() else &""
	for id in definitions.hero_ids:
		var hero := definitions.hero(id)
		var power: Dictionary = hero["power"]
		var button := UiTheme.button("")
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(440, 124)
		button.text = (
			"%s  ·  %s\n%s: %s"
			% [
				tr(hero["name"]),
				tr(hero["description"]),
				tr(power["name"]),
				tr(power["description"])
			]
		)
		button.icon = _swatch(hero["color"])
		button.pressed.connect(_choose_hero.bind(id))
		_hero_list.add_child(button)
		_hero_buttons[id] = button
	_choose_hero(_chosen_hero)
	_choose_opponents(_chosen_opponents)
	_overlay.visible = true


func hide_setup() -> void:
	_overlay.visible = false


func setup_open() -> bool:
	return _overlay.visible


func _build_players(parent: Control) -> void:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_round = Label.new()
	_round.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	box.add_child(_round)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	box.add_child(_rows)


func _build_space_panel(parent: Control) -> void:
	_space_panel = PanelContainer.new()
	parent.add_child(_space_panel)
	var box := VBoxContainer.new()
	_space_panel.add_child(box)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	_space_title = Label.new()
	_space_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.make_title(_space_title, 34)
	heading.add_child(_space_title)
	var close := UiTheme.button("Close", 120)
	close.custom_minimum_size.y = 60
	close.pressed.connect(space_closed.emit)
	heading.add_child(close)
	_space_text = Label.new()
	_space_text.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_space_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_space_text)


func _build_turn_panel(parent: Control) -> void:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_prompt)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	box.add_child(_buttons)
	_first = UiTheme.button("")
	_first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A power's name, its wait or a price may be long in another language:
	# it goes onto a second line and is never cut off.
	_first.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_first.add_theme_font_size_override("font_size", 24)
	_first.pressed.connect(_press.bind(true))
	_buttons.add_child(_first)
	_second = UiTheme.button("")
	_second.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_second.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_second.add_theme_font_size_override("font_size", 24)
	_second.pressed.connect(_press.bind(false))
	_buttons.add_child(_second)


func _build_setup(theme: Theme) -> void:
	_overlay = UiSheet.create(theme, 1040, "Choose your hero")
	add_child(_overlay)
	_overlay.add_corner_button("II", "Pause").pressed.connect(pause_pressed.emit)
	_overlay.visibility_changed.connect(func() -> void: setup_shown.emit(_overlay.visible))
	var box := _overlay.content
	_hero_list = GridContainer.new()
	_hero_list.columns = 2
	_hero_list.add_theme_constant_override("h_separation", 8)
	_hero_list.add_theme_constant_override("v_separation", 8)
	_hero_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# All on show as a rule; they scroll when words are long and large.
	_overlay.add_snug_list(_HEROES_HEIGHT).add_child(_hero_list)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var label := Label.new()
	label.text = "Opponents"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	for count in range(1, _MAX_OPPONENTS + 1):
		var button := UiTheme.button(str(count), 96)
		# Shorter than the rest, so the sheet has room at the largest text.
		button.custom_minimum_size.y = 72
		button.toggle_mode = true
		button.pressed.connect(_choose_opponents.bind(count))
		row.add_child(button)
		_opponent_buttons.append(button)
	var start := UiTheme.button("Start")
	start.pressed.connect(_finish_setup)
	box.add_child(start)


## One row for each player: colour, name, what they hold and their cash.
func _fill_players(game: BoardGame) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for index in game.player_count():
		var player := game.player(index)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_rows.add_child(row)
		var swatch := TextureRect.new()
		swatch.texture = _swatch(BoardView.player_color(game, index))
		swatch.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(swatch)

		var turn := index == game.current and game.phase != BoardGame.Phase.OVER
		var title := tr(player["name"])
		if not player["bot"]:
			title = tr("%s (you)") % title
		var name_label := Label.new()
		name_label.text = title
		# When the row is tight the name is shortened, never the note beside
		# it: the colour still says who it is, and nothing else says what
		# they hold. A test of what fits is told this is meant.
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.set_meta(&"fit_free", true)
		if turn:
			name_label.add_theme_font_override("font", UiTheme.font(UiTheme.TITLE_WEIGHT))
			name_label.add_theme_color_override("font_color", UiTheme.ACCENT)
		row.add_child(name_label)

		var notes := PackedStringArray()
		var held: Array = player["properties"]
		if player["out"]:
			notes.append(tr("out"))
		else:
			notes.append("×%d" % held.size())
			if player["shield"]:
				notes.append(tr("safe"))
		var note_label := Label.new()
		note_label.text = " · ".join(notes)
		note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		note_label.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		row.add_child(note_label)

		var cash := Label.new()
		cash.text = str(player["cash"])
		cash.custom_minimum_size.x = 64
		cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cash.add_theme_font_override("font", UiTheme.font(UiTheme.TITLE_WEIGHT))
		row.add_child(cash)
		row.modulate.a = 0.45 if player["out"] else 1.0


func _show_turn(game: BoardGame, busy: bool) -> void:
	_first_action = &""
	_second_action = &""
	if game.phase == BoardGame.Phase.OVER:
		_prompt.text = "The game is over."
		_buttons.visible = false
		return
	var player := game.player(game.current)
	if player["bot"]:
		_prompt.text = tr("%s is playing…") % tr(player["name"])
		_buttons.visible = false
		return
	_buttons.visible = true
	if game.phase == BoardGame.Phase.DECIDE:
		var offer := game.pending()
		var space := game.space(offer["space"])
		if offer["kind"] == &"buy":
			_prompt.text = tr("Buy %s? Rent %d.") % [tr(space["name"]), space["rent_now"]]
			_first.text = tr("Buy  %d") % offer["cost"]
		else:
			var step := roundi(space["rent"] * game.definitions.upgrade_rent_step)
			_prompt.text = (
				tr("Upgrade %s? Its base rent goes up by %d.") % [tr(space["name"]), step]
			)
			_first.text = tr("Upgrade  %d") % offer["cost"]
		_second.text = "Pass"
		_first_action = &"accept"
		_second_action = &"decline"
		_first.disabled = busy
		_second.disabled = busy
		return
	var power: Dictionary = game.definitions.hero(player["hero"])["power"]
	_prompt.text = (
		tr("Your turn, %s. %s: %s")
		% [tr(player["name"]), tr(power["name"]), tr(power["description"])]
	)
	_first.text = tr(power["name"])
	if player["cooldown"] > 0:
		_first.text = tr("%s in %d") % [tr(power["name"]), player["cooldown"]]
	_second.text = "Roll"
	_first_action = &"power"
	_second_action = &"roll"
	_first.disabled = busy or not game.power_ready()
	_second.disabled = busy


func _press(first: bool) -> void:
	match _first_action if first else _second_action:
		&"power":
			power_pressed.emit()
		&"roll":
			roll_pressed.emit()
		&"accept":
			accept_pressed.emit()
		&"decline":
			decline_pressed.emit()


func _choose_hero(id: StringName) -> void:
	_chosen_hero = id
	for key: StringName in _hero_buttons:
		var button: Button = _hero_buttons[key]
		button.set_pressed_no_signal(key == id)


func _choose_opponents(count: int) -> void:
	_chosen_opponents = clampi(count, 1, _MAX_OPPONENTS)
	for index in _opponent_buttons.size():
		_opponent_buttons[index].set_pressed_no_signal(index + 1 == _chosen_opponents)


func _finish_setup() -> void:
	if _chosen_hero == &"":
		return
	hide_setup()
	setup_done.emit(_chosen_hero, _chosen_opponents)


## A small square of one colour.
func _swatch(color: Color) -> Texture2D:
	var image := Image.create(_SWATCH, _SWATCH, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
