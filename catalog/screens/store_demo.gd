extends Control
## Catalog screen for the store module: a reward for an advert, something
## bought again and again, and something bought once, all through the
## stand-in backend. Nothing here is saved.

var _offers := Offers.new()
var _provider := StoreProvider.new()
var _coins := 0
var _status: Label
var _buttons := {}


func _ready() -> void:
	theme = UiTheme.build(20)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 8)
	add_child(column)

	_offers.define(&"double", "Ten coins for an advert", Offers.Kind.REWARD)
	_offers.define(&"sack", "A sack of 100 coins", Offers.Kind.REPEAT)
	_offers.define(&"gold_tank", "The golden tank", Offers.Kind.ONCE)
	_provider.backend = StandInBackend.new(self)
	_offers.provider = _provider
	_offers.changed.connect(_show)

	for id in _offers.ids():
		var button := Button.new()
		button.custom_minimum_size = Vector2(460, 56)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(_take.bind(id))
		column.add_child(button)
		_buttons[id] = button
	var restore := Button.new()
	restore.text = "Restore purchases"
	restore.custom_minimum_size = Vector2(460, 56)
	restore.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	restore.pressed.connect(_restore)
	column.add_child(restore)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(220, 56)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(get_tree().change_scene_to_file.bind("res://main.tscn"))
	column.add_child(back)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color.WHITE)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_show()


func _take(id: StringName) -> void:
	_offers.take(id, _given.bind(id))


func _restore() -> void:
	_offers.restore(
		func(found: int) -> void: _status.text += "\nRestoring found %d new purchase(s)." % found
	)


## Only here, once the store says so, is anything given.
func _given(got: bool, id: StringName) -> void:
	if got and id == &"double":
		_coins += 10
	elif got and id == &"sack":
		_coins += 100
	_show()


func _show() -> void:
	for id: StringName in _buttons:
		var button: Button = _buttons[id]
		var title: String = _offers.describe(id)["title"]
		if _offers.owned(id):
			button.text = "%s  ·  owned" % title
		else:
			button.text = "%s  ·  %s" % [title, _offers.label(id)]
		button.disabled = not _offers.available(id)
	_status.text = "%d coins." % _coins
	if not _offers.available(&"sack") and not _offers.busy():
		_status.text += "\nThe stand-in store is off in release builds, so nothing is on offer."
