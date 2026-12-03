class_name StoreProvider
extends OfferProvider
## Makes good on a game's offers through a StoreBackend, and remembers what
## was bought once. The contract is contracts/behavior/store.md.

## Something bought once was added to what the player owns.
signal owned_changed

const WATCH := "Watch"
const BUY := "Buy"

var backend: StoreBackend

var _owned := {}


func _init(store_backend: StoreBackend = null) -> void:
	backend = store_backend


func can_take(_offer: Dictionary) -> bool:
	return backend != null and backend.ready()


func label(offer: Dictionary) -> String:
	if offer.get("kind") == Offers.Kind.REWARD:
		return WATCH
	var price := backend.price(offer) if backend != null else ""
	return price if not price.is_empty() else BUY


func owns(id: StringName) -> bool:
	return _owned.has(id)


func take(offer: Dictionary, done: Callable) -> void:
	if not can_take(offer):
		done.call(false)
	elif offer.get("kind") == Offers.Kind.REWARD:
		backend.show_advert(offer, done)
	else:
		backend.buy(offer, _bought.bind(offer, done))


func restore(done: Callable) -> void:
	if backend == null:
		done.call()
		return
	backend.purchased(_found.bind(done))


## The ids of everything bought once, sorted, for saving.
func owned_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: StringName in _owned:
		ids.append(String(id))
	ids.sort()
	return ids


## Takes back what [method owned_ids] gave. Anything that is not a list of
## names is ignored.
func restore_owned(saved: Variant) -> void:
	if not saved is Array:
		return
	for id: Variant in saved:
		if (id is String or id is StringName) and not String(id).is_empty():
			_owned[StringName(id)] = true


func _bought(paid: bool, offer: Dictionary, done: Callable) -> void:
	if paid and offer.get("kind") == Offers.Kind.ONCE:
		_owned[offer["id"]] = true
		owned_changed.emit()
	done.call(paid)


func _found(ids: Variant, done: Callable) -> void:
	var before := _owned.size()
	restore_owned(ids)
	if _owned.size() != before:
		owned_changed.emit()
	done.call()
