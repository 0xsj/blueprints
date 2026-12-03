class_name OfferProvider
extends RefCounted
## What can make good on an offer: a shop, an advert network, a test. One is
## given to Offers by an optional module; a game with none offers nothing.
## Each method is handed an offer as Offers.describe returns it. The contract
## is contracts/behavior/app.md.


## Whether the offer could be taken now.
func can_take(_offer: Dictionary) -> bool:
	return false


## What the button for the offer says: a price, or a word such as Watch.
func label(_offer: Dictionary) -> String:
	return ""


## Whether the player already has something that is bought once.
func owns(_id: StringName) -> bool:
	return false


## Starts the purchase or the advert, and calls [param done] once with
## whether the player is now owed what was offered.
func take(_offer: Dictionary, done: Callable) -> void:
	done.call(false)


## Finds again what the player bought once before, on another device or
## before reinstalling, and calls [param done] when it has.
func restore(done: Callable) -> void:
	done.call()
