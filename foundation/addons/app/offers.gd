class_name Offers
extends RefCounted
## What a game would give a player for watching an advert or for paying. The
## game defines its offers and says what each gives; whether any can be taken
## is up to a provider, which an optional module supplies. With no provider
## nothing is on offer and the game is whole without it. The contract is
## contracts/behavior/app.md.

## What can be taken, or what is owned, may have changed.
signal changed
## The player was given what an offer promised.
signal taken(id: StringName, kind: Kind)

enum Kind {
	## Given for watching an advert, as often as the game offers it.
	REWARD,
	## Paid for, and can be paid for again.
	REPEAT,
	## Paid for once and kept for good.
	ONCE,
}

const MAX_OFFERS := 32
const KIND_NAMES: Array[String] = ["reward", "repeat", "once"]

## What makes good on the offers, or null.
var provider: OfferProvider:
	set(value):
		provider = value
		changed.emit()

var _offers := {}
var _order: Array[StringName] = []
var _taking := &""
var _restoring := false


## Adds an offer. An empty id or title, an id already used, or one more than
## [constant MAX_OFFERS] is refused.
func define(id: StringName, title: String, kind: Kind) -> bool:
	if id == &"" or title.is_empty() or _offers.has(id) or _order.size() >= MAX_OFFERS:
		return false
	_offers[id] = {"id": id, "title": title, "kind": kind}
	_order.append(id)
	changed.emit()
	return true


## The offers' ids, in the order they were defined.
func ids() -> Array[StringName]:
	return _order.duplicate()


## An offer's id, title and kind, or an empty dictionary.
func describe(id: StringName) -> Dictionary:
	return (_offers[id] as Dictionary).duplicate() if _offers.has(id) else {}


## Whether the offer can be taken now. Never, with no provider, while
## another offer is being taken, or for something bought once and owned.
func available(id: StringName) -> bool:
	if provider == null or _taking != &"" or not _offers.has(id) or owned(id):
		return false
	return provider.can_take(describe(id))


## What a button for the offer should say, or nothing with no provider.
func label(id: StringName) -> String:
	if provider == null or not _offers.has(id):
		return ""
	return provider.label(describe(id))


## Whether the player has something that is bought once.
func owned(id: StringName) -> bool:
	if provider == null or not _offers.has(id) or _offers[id]["kind"] != Kind.ONCE:
		return false
	return provider.owns(id)


## Whether an offer is being taken: an advert is playing, a payment is open.
func busy() -> bool:
	return _taking != &""


## Takes an offer. Returns false, and calls nothing, when it is not
## available. Otherwise [param done] is called once with whether the player
## is owed what was offered; give it then, and only then.
func take(id: StringName, done: Callable = Callable()) -> bool:
	if not available(id):
		return false
	_taking = id
	changed.emit()
	provider.take(describe(id), _finish.bind(id, done))
	return true


## Whether there is anything a player could get back: a provider, and
## something that is bought once. A game with neither needs no Restore
## purchases button.
func restorable() -> bool:
	if provider == null:
		return false
	for id in _order:
		if _offers[id]["kind"] == Kind.ONCE:
			return true
	return false


## Asks the provider to find what was bought before. Returns false, and
## calls nothing, with no provider, while an offer is being taken or while
## an earlier search is still going. Otherwise [param done] is called once
## with how many things were found that the player did not have here.
func restore(done: Callable = Callable()) -> bool:
	if provider == null or _taking != &"" or _restoring:
		return false
	_restoring = true
	provider.restore(_restored.bind(_owned_count(), done))
	return true


## For a provider to call when prices arrive or what it can do changes.
func refresh() -> void:
	changed.emit()


func _finish(got: bool, id: StringName, done: Callable) -> void:
	# A provider that answers twice is heard once.
	if _taking != id:
		return
	_taking = &""
	if got:
		taken.emit(id, _offers[id]["kind"])
	changed.emit()
	if done.is_valid():
		done.call(got)


func _owned_count() -> int:
	var count := 0
	for id in _order:
		if owned(id):
			count += 1
	return count


func _restored(before: int, done: Callable) -> void:
	# A provider that answers twice is heard once.
	if not _restoring:
		return
	_restoring = false
	changed.emit()
	if done.is_valid():
		done.call(maxi(_owned_count() - before, 0))
