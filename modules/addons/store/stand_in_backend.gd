class_name StandInBackend
extends StoreBackend
## A store that only pretends, so that a game's offers can be built and
## played before any real service is wired in. Paying is a button that takes
## no money; an advert is a few seconds of waiting. It works in debug builds
## only: in a release build it offers nothing, so that a game can never ship
## giving away what it meant to sell.

const PRICE := "Free (test)"

## Whether the stand-in may be used. Off in release builds.
var allowed := OS.is_debug_build()
## How long the pretend advert lasts.
var advert_seconds := 3.0

var _host: Node
var _panel: StandInPanel
## What has been paid for once since the app started. The stand-in has no
## shop to ask, so this is all it can give back.
var _sold: Array[StringName] = []


## [param host] is the node the stand-in's panel is put under when needed.
func _init(host: Node = null) -> void:
	_host = host


func ready() -> bool:
	return allowed and _host != null and is_instance_valid(_host)


func price(_offer: Dictionary) -> String:
	return PRICE


func buy(offer: Dictionary, done: Callable) -> void:
	if not ready():
		done.call(false)
		return
	panel().ask_payment(offer.get("title", ""), _paid.bind(offer, done))


func show_advert(offer: Dictionary, done: Callable) -> void:
	if not ready():
		done.call(false)
		return
	panel().play_advert(offer.get("title", ""), advert_seconds, done)


## Gives back what was paid for once since the app started, which is enough
## to see a Restore purchases button work and no more.
func purchased(done: Callable) -> void:
	done.call(_sold.duplicate() if ready() else [])


func _paid(paid: bool, offer: Dictionary, done: Callable) -> void:
	var id: StringName = offer.get("id", &"")
	if paid and offer.get("kind") == Offers.Kind.ONCE and not _sold.has(id):
		_sold.append(id)
	done.call(paid)


## The panel the stand-in shows, made the first time it is needed.
func panel() -> StandInPanel:
	if _panel == null or not is_instance_valid(_panel):
		_panel = StandInPanel.new()
		_host.add_child(_panel)
	return _panel
