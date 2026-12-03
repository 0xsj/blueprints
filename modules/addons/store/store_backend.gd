class_name StoreBackend
extends RefCounted
## The part of the store that talks to a shop and an advert network. Extend
## it for the services you use and give it to StorePlugin; the one that
## ships is StandInBackend, which only pretends. Each method is handed an
## offer as Offers.describe returns it. The contract is
## contracts/behavior/store.md.


## Whether anything can be bought or watched at all on this device, now.
func ready() -> bool:
	return false


## The price of something paid for, as the shop words it, or nothing while
## it is not known.
func price(_offer: Dictionary) -> String:
	return ""


## Opens a payment and calls [param done] once with whether it was paid.
func buy(_offer: Dictionary, done: Callable) -> void:
	done.call(false)


## Plays an advert and calls [param done] once with whether it was watched
## to the end.
func show_advert(_offer: Dictionary, done: Callable) -> void:
	done.call(false)


## Asks the shop what this player has bought once before, and calls
## [param done] with their ids as an Array of StringName.
func purchased(done: Callable) -> void:
	done.call([])
