class_name StorePlugin
extends AppPlugin
## Joins a game that has the store addon: gives the game's offers something
## that can make good on them, and remembers what was bought once. The
## backend that ships only pretends, and only in debug builds; set
## [member backend] to your own before anything is taken. The contract is
## contracts/behavior/store.md.

const SAVE_SLOT := &"store"

var provider := StoreProvider.new()
## What talks to the shop and the advert network.
var backend: StoreBackend:
	get:
		return provider.backend
	set(value):
		provider.backend = value
		if _app != null:
			_app.offers.refresh()

var _app: GameApp


func attach(app: GameApp) -> void:
	_app = app
	process_mode = Node.PROCESS_MODE_ALWAYS
	provider.backend = StandInBackend.new(self)
	var kept := app.read_game(SAVE_SLOT)
	if kept.is_ok():
		provider.restore_owned((kept.value() as Dictionary).get("owned"))
	provider.owned_changed.connect(_save)
	app.offers.provider = provider


func _save() -> void:
	var outcome := _app.write_game(SAVE_SLOT, {"owned": provider.owned_ids()})
	if outcome.is_failure():
		push_warning("Purchases not saved (%s): %s" % [outcome.code(), outcome.message()])
