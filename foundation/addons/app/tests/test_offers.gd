extends TestCase


## A provider a test can steer: it holds on to an offer until told how it
## went.
class Held:
	extends OfferProvider
	var open := true
	var bought := {}
	var waiting: Array[Callable] = []
	var restores := 0
	var hold_restore := false
	var restoring: Array[Callable] = []

	func can_take(_offer: Dictionary) -> bool:
		return open

	func label(offer: Dictionary) -> String:
		return "Watch" if offer["kind"] == Offers.Kind.REWARD else "0.99"

	func owns(id: StringName) -> bool:
		return bought.has(id)

	func take(_offer: Dictionary, done: Callable) -> void:
		waiting.append(done)

	func restore(done: Callable) -> void:
		restores += 1
		if hold_restore:
			restoring.append(done)
			return
		bought[&"no_adverts"] = true
		done.call()


func _offers() -> Offers:
	var offers := Offers.new()
	offers.define(&"double", "Double it", Offers.Kind.REWARD)
	offers.define(&"sack", "A sack of coins", Offers.Kind.REPEAT)
	offers.define(&"no_adverts", "No adverts", Offers.Kind.ONCE)
	return offers


func test_offers_are_defined_once_and_in_order() -> void:
	var offers := _offers()
	check_eq(offers.ids(), [&"double", &"sack", &"no_adverts"] as Array[StringName])
	check_eq(
		offers.describe(&"sack"),
		{"id": &"sack", "title": "A sack of coins", "kind": Offers.Kind.REPEAT}
	)
	check(offers.describe(&"nothing").is_empty())
	check(not offers.define(&"sack", "Again", Offers.Kind.REPEAT), "an id is used once")
	check(not offers.define(&"", "Nameless", Offers.Kind.REPEAT))
	check(not offers.define(&"untitled", "", Offers.Kind.REPEAT))
	for index in Offers.MAX_OFFERS:
		offers.define(StringName("more%d" % index), "More", Offers.Kind.REPEAT)
	check_eq(offers.ids().size(), Offers.MAX_OFFERS)


func test_nothing_is_on_offer_without_a_provider() -> void:
	var offers := _offers()
	var called := [0]
	check(not offers.available(&"double"))
	check_eq(offers.label(&"double"), "")
	check(not offers.owned(&"no_adverts"))
	check(not offers.take(&"double", func(_got: bool) -> void: called[0] += 1))
	check(not offers.restore())
	check_eq(called[0], 0, "an offer that was not taken calls nothing")


func test_a_provider_says_what_can_be_taken_and_what_it_costs() -> void:
	var offers := _offers()
	var changes := [0]
	offers.changed.connect(func() -> void: changes[0] += 1)
	var provider := Held.new()
	offers.provider = provider
	check_eq(changes[0], 1, "a provider arriving is a change")
	check(offers.available(&"double"))
	check_eq(offers.label(&"double"), "Watch")
	check_eq(offers.label(&"sack"), "0.99")
	check(not offers.available(&"nothing"), "an offer nobody defined")
	check_eq(offers.label(&"nothing"), "")
	provider.open = false
	check(not offers.available(&"double"))
	check(not offers.take(&"double"))


func test_what_was_offered_is_owed_only_when_the_provider_says_so() -> void:
	var offers := _offers()
	var provider := Held.new()
	offers.provider = provider
	var answers: Array[bool] = []
	var taken: Array[StringName] = []
	offers.taken.connect(func(id: StringName, _kind: Offers.Kind) -> void: taken.append(id))
	check(offers.take(&"double", func(got: bool) -> void: answers.append(got)))
	check(offers.busy())
	check(answers.is_empty(), "nothing is owed while the advert plays")
	check(not offers.available(&"sack"), "one offer at a time")
	check(not offers.take(&"sack"))
	provider.waiting[0].call(false)
	check_eq(answers, [false] as Array[bool], "an advert closed early gives nothing")
	check(taken.is_empty())
	check(not offers.busy() and offers.available(&"double"))
	offers.take(&"double", func(got: bool) -> void: answers.append(got))
	provider.waiting[1].call(true)
	provider.waiting[1].call(true)
	check_eq(answers, [false, true] as Array[bool], "a provider that answers twice is heard once")
	check_eq(taken, [&"double"] as Array[StringName])
	check(offers.take(&"sack"), "taking needs nobody listening")
	provider.waiting[2].call(true)
	check_eq(taken, [&"double", &"sack"] as Array[StringName])


func test_something_bought_once_is_owned_and_not_offered_again() -> void:
	var offers := _offers()
	var provider := Held.new()
	offers.provider = provider
	check(not offers.owned(&"no_adverts"))
	offers.take(&"no_adverts")
	provider.bought[&"no_adverts"] = true
	provider.waiting[0].call(true)
	check(offers.owned(&"no_adverts"))
	check(not offers.available(&"no_adverts"))
	check(not offers.take(&"no_adverts"))
	provider.bought[&"sack"] = true
	check(not offers.owned(&"sack"), "only what is bought once is owned")
	check(offers.available(&"sack"))


func test_restoring_asks_the_provider_and_says_when_done() -> void:
	var offers := _offers()
	var provider := Held.new()
	offers.provider = provider
	var done := [0]
	var found: Array[int] = []
	check(offers.restore(func(count: int) -> void: found.append(count)))
	check_eq(provider.restores, 1)
	check_eq(found, [1] as Array[int], "one thing was found that was not owned here")
	check(offers.owned(&"no_adverts"))
	check(offers.restore(func(count: int) -> void: found.append(count)))
	check_eq(found, [1, 0] as Array[int], "looking again finds nothing new")


func test_only_a_game_with_a_store_and_something_bought_once_can_restore() -> void:
	var offers := Offers.new()
	offers.define(&"double", "Double it", Offers.Kind.REWARD)
	offers.define(&"sack", "A sack of coins", Offers.Kind.REPEAT)
	check(not offers.restorable(), "nothing to restore with no store")
	offers.provider = Held.new()
	check(not offers.restorable(), "nor when nothing is bought once")
	var changes := [0]
	offers.changed.connect(func() -> void: changes[0] += 1)
	offers.define(&"no_adverts", "No adverts", Offers.Kind.ONCE)
	check_eq(changes[0], 1, "a new offer is a change")
	check(offers.restorable())
	offers.provider = null
	check(not offers.restorable())


func test_one_search_for_purchases_at_a_time() -> void:
	var offers := _offers()
	var provider := Held.new()
	provider.hold_restore = true
	offers.provider = provider
	var found: Array[int] = []
	var note := func(count: int) -> void: found.append(count)
	check(offers.restore(note))
	check(not offers.restore(note), "a second search waits for the first")
	check_eq(provider.restores, 1)
	provider.bought[&"no_adverts"] = true
	provider.restoring[0].call()
	provider.restoring[0].call()
	check_eq(found, [1] as Array[int], "a provider that answers twice is heard once")
	check(offers.take(&"double"))
	check(not offers.restore(note), "and none starts while an offer is being taken")


func test_the_app_reports_an_offer_taken() -> void:
	var app := GameApp.new()
	var seen: Array = []
	app.tracked.connect(
		func(event: StringName, details: Dictionary) -> void: seen.append([event, details])
	)
	var provider := Held.new()
	app.offers.define(&"double", "Double it", Offers.Kind.REWARD)
	app.offers.provider = provider
	app.offers.take(&"double")
	check(seen.is_empty())
	provider.waiting[0].call(true)
	check_eq(seen, [[GameApp.OFFER_TAKEN, {"offer": "double", "kind": "reward"}]])
	app.free()
