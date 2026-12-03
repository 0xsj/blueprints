class_name DeckHud
extends CanvasLayer
## The on-screen parts for a wide screen. In a fight: the stage and the
## player's health at the top left, a panel for each enemy along the top
## with what it will do next, the hand of cards along the bottom, and above it
## the energy and the piles on the left and Deck and End turn on the
## right. Between fights a sheet offers cards or a rest, and another
## shows the deck. It shows what it is given and reports presses through
## signals; it holds no game state.

signal card_pressed(hand_index: int)
signal enemy_pressed(index: int)
signal end_turn_pressed
signal deck_pressed
## A card on offer was taken, or none of them for -1.
signal reward_pressed(index: int)
signal rest_pressed
signal forget_pressed
## A card in the deck was picked to be forgotten.
signal forget_card_pressed(deck_index: int)
signal pause_pressed
## A sheet opened or closed. While one is open it may cover the corner
## where the pause button is, and has one of its own.
signal sheet_shown(open: bool)

const _MARGIN := 20
const _SIDE_WIDTH := 300
const _ENEMY_WIDTH := 190
const _ENEMY_HEIGHT := 136
const _BUTTON_HEIGHT := 64
const _HAND_GAP := 8
const _LEAST_CARD := 100
const _HEALTH := Color("#d1495b")
const _AIMED := Color("#f2c230")

var _root: MarginContainer
var _stage: Label
var _health: ProgressBar
var _health_text: Label
var _state: Label
var _enemy_row: HBoxContainer
var _enemy_panels: Array[Button] = []
var _energy: Label
var _piles: Label
var _hand: HBoxContainer
var _cards: Array[CardFace] = []
var _end_turn: Button
var _reward: UiSheet
var _reward_row: HBoxContainer
var _reward_cards: Array[CardFace] = []
var _rest: UiSheet
var _rest_button: Button
var _forget_button: Button
var _deck: UiSheet
var _deck_grid: GridContainer
var _deck_note: Label
var _deck_cards: Array[CardFace] = []
var _overlay: UiSheet
var _overlay_body: Label


func _ready() -> void:
	var theme := UiTheme.build()
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(column)
	_build_top(column)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_build_bottom(column)
	_build_sheets(theme)
	SafeArea.follow(_root, _MARGIN)


## Shows the run and the fight as they are now.
func show_state(run: DeckRun) -> void:
	_stage.text = (
		tr("Stage %d of %d  ·  %s") % [run.stage + 1, run.stage_count(), tr(stage_name(run))]
	)
	var battle := run.battle
	var health := run.health if battle == null else battle.health
	_health.value = float(health) / maxf(run.max_health, 1.0)
	_health_text.text = "%d / %d" % [health, run.max_health]
	var fighting := battle != null and run.state == DeckRun.State.BATTLE
	_enemy_row.visible = fighting
	_hand.visible = fighting
	_end_turn.visible = fighting
	_energy.visible = fighting
	_piles.visible = fighting
	_state.text = _player_state(battle) if fighting else ""
	_state.visible = not _state.text.is_empty()
	if not fighting:
		UiParts.clear(_hand)
		_cards.clear()
		return
	_energy.text = tr("Energy: %d of %d") % [battle.energy, battle.content.player_energy]
	_piles.text = (
		tr("Draw: %d  ·  Discard: %d") % [battle.draw_pile.size(), battle.discard_pile.size()]
	)
	_end_turn.disabled = battle.is_over()
	_show_enemies(battle)
	_show_hand(battle)


## What a stage is called.
static func stage_name(run: DeckRun) -> String:
	match run.stage_kind():
		&"elite":
			return "Hard fight"
		&"rest":
			return "Rest"
		&"boss":
			return "Last fight"
	return "Fight"


## Opens the sheet that offers cards after a fight won.
func open_reward(run: DeckRun) -> void:
	UiParts.clear(_reward_row)
	_reward_cards.clear()
	for index in run.offers.size():
		var face := CardFace.create(run.content.card(run.offers[index]))
		face.pressed.connect(reward_pressed.emit.bind(index))
		_reward_row.add_child(face)
		_reward_cards.append(face)
	_open(_reward)


## Opens the sheet for a rest: health back, or a card forgotten.
func open_rest(run: DeckRun) -> void:
	_rest_button.text = tr("Rest  ·  %d health back") % run.rest_amount()
	_forget_button.disabled = not run.can_forget()
	_open(_rest)


## Opens the deck: every card in it, by name. With [param forgetting] a
## card can be pressed, to be forgotten.
func open_deck(run: DeckRun, forgetting: bool) -> void:
	UiParts.clear(_deck_grid)
	_deck_cards.clear()
	_deck.set_title("Forget a card" if forgetting else "Your deck")
	_deck_note.text = tr("%d cards") % run.deck.size()
	for index in run.deck.size():
		var face := CardFace.create(run.content.card(run.deck[index]))
		if forgetting:
			face.pressed.connect(forget_card_pressed.emit.bind(index))
		else:
			face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_deck_grid.add_child(face)
		_deck_cards.append(face)
	_open(_deck)


## Closes every sheet.
func close_sheets() -> void:
	var was_open := sheet_open()
	_reward.visible = false
	_rest.visible = false
	_deck.visible = false
	if was_open:
		sheet_shown.emit(false)


func sheet_open() -> bool:
	return _reward.visible or _rest.visible or _deck.visible


func reward_open() -> bool:
	return _reward.visible


func rest_open() -> bool:
	return _rest.visible


func deck_open() -> bool:
	return _deck.visible


## The card at this place in the hand, for a test to look at, or null.
func hand_card(index: int) -> CardFace:
	return _cards[index] if index >= 0 and index < _cards.size() else null


func hand_count() -> int:
	return _cards.size()


func reward_card(index: int) -> CardFace:
	return _reward_cards[index] if index >= 0 and index < _reward_cards.size() else null


func deck_card(index: int) -> CardFace:
	return _deck_cards[index] if index >= 0 and index < _deck_cards.size() else null


func enemy_panel(index: int) -> Button:
	return _enemy_panels[index] if index >= 0 and index < _enemy_panels.size() else null


## What an enemy's panel says, line by line, for a test to read.
func enemy_lines(index: int) -> Array:
	var panel := enemy_panel(index)
	if panel == null:
		return []
	return panel.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)


func end_turn_button() -> Button:
	return _end_turn


func rest_button() -> Button:
	return _rest_button


func forget_button() -> Button:
	return _forget_button


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where the hand is, for a tip to point at, or null while there is none.
func hand_spot() -> Variant:
	return UiParts.centre_of(_cards[0]) if not _cards.is_empty() and _hand.visible else null


func enemy_spot() -> Variant:
	if _enemy_panels.is_empty() or not _enemy_row.visible:
		return null
	return UiParts.centre_of(_enemy_panels[0])


func end_turn_spot() -> Variant:
	return UiParts.centre_of(_end_turn) if _end_turn.visible else null


## What an enemy will do, in words.
func intent_text(coming: Dictionary) -> String:
	if coming.is_empty():
		return ""
	match coming["do"]:
		&"attack":
			if int(coming["times"]) > 1:
				return tr("Attacks: %d, %d times") % [coming["amount"], coming["times"]]
			return tr("Attacks: %d") % coming["amount"]
		&"block":
			return tr("Blocks: %d") % coming["amount"]
		&"weaken":
			return tr("Weakens you")
		&"expose":
			return tr("Exposes you")
	return ""


func _open(sheet: UiSheet) -> void:
	var was_open := sheet_open()
	_reward.visible = false
	_rest.visible = false
	_deck.visible = false
	sheet.open()
	if not was_open:
		sheet_shown.emit(true)


## The player's block and what ails them, in a line; empty for nothing.
func _player_state(battle: DeckBattle) -> String:
	var parts := PackedStringArray()
	if battle.block > 0:
		parts.append(tr("Block %d") % battle.block)
	if battle.weak > 0:
		parts.append(tr("Weak %d") % battle.weak)
	if battle.exposed > 0:
		parts.append(tr("Exposed %d") % battle.exposed)
	return "  ·  ".join(parts)


func _show_enemies(battle: DeckBattle) -> void:
	if _enemy_panels.size() != battle.enemies.size():
		UiParts.clear(_enemy_row)
		_enemy_panels.clear()
		for index in battle.enemies.size():
			_enemy_panels.append(_add_enemy(index))
	for index in battle.enemies.size():
		var enemy := battle.enemies[index]
		var panel := _enemy_panels[index]
		var standing: bool = enemy["health"] > 0
		panel.disabled = not standing
		panel.modulate.a = 1.0 if standing else 0.35
		var aimed := standing and index == battle.target
		(panel.get_meta(&"mark") as Control).modulate.a = 1.0 if aimed else 0.0
		(panel.get_meta(&"name") as Label).text = battle.content.enemy(enemy["kind"])["name"]
		(panel.get_meta(&"bar") as ProgressBar).value = float(enemy["health"]) / enemy["full"]
		var state := "%d / %d" % [enemy["health"], enemy["full"]]
		if enemy["block"] > 0:
			state += "  ·  " + tr("Block %d") % enemy["block"]
		(panel.get_meta(&"state") as Label).text = state
		var ails := PackedStringArray()
		if enemy["weak"] > 0:
			ails.append(tr("Weak %d") % enemy["weak"])
		if enemy["exposed"] > 0:
			ails.append(tr("Exposed %d") % enemy["exposed"])
		(panel.get_meta(&"ails") as Label).text = "  ·  ".join(ails)
		(panel.get_meta(&"intent") as Label).text = intent_text(battle.intent(index))


func _add_enemy(index: int) -> Button:
	var panel := UiTheme.button("", _ENEMY_WIDTH)
	panel.custom_minimum_size = Vector2(_ENEMY_WIDTH, _ENEMY_HEIGHT)
	panel.focus_mode = Control.FOCUS_NONE
	panel.pressed.connect(enemy_pressed.emit.bind(index))
	_enemy_row.add_child(panel)
	var mark := ColorRect.new()
	mark.color = _AIMED
	mark.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	mark.offset_top = -6
	mark.offset_left = 14
	mark.offset_right = -14
	mark.offset_bottom = -2
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(mark)
	panel.set_meta(&"mark", mark)
	var inside := VBoxContainer.new()
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 10
	inside.offset_right = -10
	inside.offset_top = 4
	inside.offset_bottom = -10
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 0)
	panel.add_child(inside)
	for key: StringName in [&"name", &"bar", &"state", &"intent", &"ails"]:
		var part: Control
		if key == &"bar":
			part = _bar()
		else:
			var label := UiParts.small_label()
			if key != &"name":
				label.add_theme_font_size_override("font_size", 17)
			part = label
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_child(part)
		panel.set_meta(key, part)
	return panel


func _show_hand(battle: DeckBattle) -> void:
	UiParts.clear(_hand)
	_cards.clear()
	# Cards narrow as the hand grows, so that it always fits across.
	var count := maxi(battle.hand.size(), 1)
	var room := _root.get_viewport_rect().size.x - _MARGIN * 3.0 - _HAND_GAP * (count - 1)
	var width := clampf(floorf(room / count), _LEAST_CARD, CardFace.SIZE.x)
	for index in battle.hand.size():
		var face := CardFace.create(battle.content.card(battle.hand[index]))
		face.custom_minimum_size.x = width
		face.disabled = not battle.can_play(index)
		face.pressed.connect(card_pressed.emit.bind(index))
		_hand.add_child(face)
		_cards.append(face)


func _build_top(parent: Control) -> void:
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 14)
	parent.add_child(top)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_stage = UiParts.small_label()
	box.add_child(_stage)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_health = _bar()
	_health.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_health)
	_health_text = UiParts.small_label()
	row.add_child(_health_text)
	_state = UiParts.small_label()
	box.add_child(_state)
	_enemy_row = HBoxContainer.new()
	_enemy_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_enemy_row.alignment = BoxContainer.ALIGNMENT_END
	_enemy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_row.add_theme_constant_override("separation", 10)
	top.add_child(_enemy_row)
	# Room for the shell's pause button in the corner.
	var corner := Control.new()
	corner.custom_minimum_size.x = 104
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(corner)


func _build_bottom(parent: Control) -> void:
	var controls := HBoxContainer.new()
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_theme_constant_override("separation", 12)
	parent.add_child(controls)
	var counts := VBoxContainer.new()
	counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counts.size_flags_vertical = Control.SIZE_SHRINK_END
	counts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counts.add_theme_constant_override("separation", 2)
	controls.add_child(counts)
	_energy = UiParts.outlined_label(UiTheme.SMALL_FONT_SIZE)
	counts.add_child(_energy)
	_piles = UiParts.outlined_label(18)
	counts.add_child(_piles)
	var deck := UiTheme.button("Deck", 110)
	deck.custom_minimum_size.y = _BUTTON_HEIGHT
	deck.pressed.connect(deck_pressed.emit)
	controls.add_child(deck)
	_end_turn = UiTheme.button("End turn", 150)
	_end_turn.custom_minimum_size.y = _BUTTON_HEIGHT
	_end_turn.pressed.connect(end_turn_pressed.emit)
	controls.add_child(_end_turn)
	_hand = HBoxContainer.new()
	_hand.alignment = BoxContainer.ALIGNMENT_CENTER
	_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand.add_theme_constant_override("separation", _HAND_GAP)
	parent.add_child(_hand)


func _build_sheets(theme: Theme) -> void:
	_reward = UiSheet.create(theme, 620, "Take a card")
	add_child(_reward)
	_reward.add_corner_button("II", "Pause").pressed.connect(pause_pressed.emit)
	_reward_row = HBoxContainer.new()
	_reward_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_reward_row.add_theme_constant_override("separation", 12)
	_reward.content.add_child(_reward_row)
	var skip := UiTheme.button("Take none")
	skip.pressed.connect(reward_pressed.emit.bind(-1))
	_reward.content.add_child(skip)

	_rest = UiSheet.create(theme, 620, "A place to rest")
	add_child(_rest)
	_rest.add_corner_button("II", "Pause").pressed.connect(pause_pressed.emit)
	_rest_button = UiTheme.button("Rest")
	_rest_button.pressed.connect(rest_pressed.emit)
	_rest.content.add_child(_rest_button)
	_forget_button = UiTheme.button("Forget a card")
	_forget_button.pressed.connect(forget_pressed.emit)
	_rest.content.add_child(_forget_button)

	_deck = UiSheet.create(theme, 900, "Your deck")
	add_child(_deck)
	_deck_note = Label.new()
	_deck_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_deck.content.add_child(_deck_note)
	var list := _deck.add_list(400)
	_deck_grid = GridContainer.new()
	_deck_grid.columns = 5
	_deck_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_deck_grid.add_theme_constant_override("h_separation", 8)
	_deck_grid.add_theme_constant_override("v_separation", 8)
	list.add_child(_deck_grid)
	_deck.add_close_button().pressed.connect(func() -> void: sheet_shown.emit(false))

	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)


static func _bar() -> ProgressBar:
	var bar := UiParts.meter(12)
	bar.max_value = 1.0
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", UiTheme.box(_HEALTH, 6, 0))
	return bar
