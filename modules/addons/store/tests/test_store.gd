extends TestCase

const REWARD := {"id": &"double", "title": "Double it", "kind": Offers.Kind.REWARD}
const SACK := {"id": &"sack", "title": "A sack of coins", "kind": Offers.Kind.REPEAT}
const NO_ADVERTS := {"id": &"no_adverts", "title": "No adverts", "kind": Offers.Kind.ONCE}


## A backend a test can steer.
class Scripted:
	extends StoreBackend
	var open := true
	var pays := true
	var watches := true
	var prices := {}
	var before: Array = []
	var bought: Array[StringName] = []
	var adverts := 0

	func ready() -> bool:
		return open

	func price(offer: Dictionary) -> String:
		return prices.get(offer["id"], "")

	func buy(offer: Dictionary, done: Callable) -> void:
		bought.append(offer["id"])
		done.call(pays)

	func show_advert(_offer: Dictionary, done: Callable) -> void:
		adverts += 1
		done.call(watches)

	func purchased(done: Callable) -> void:
		done.call(before)


func _take(provider: StoreProvider, offer: Dictionary) -> Array[bool]:
	var answers: Array[bool] = []
	provider.take(offer, func(got: bool) -> void: answers.append(got))
	return answers


func test_a_reward_is_an_advert_and_a_purchase_is_a_payment() -> void:
	var backend := Scripted.new()
	var provider := StoreProvider.new(backend)
	check_eq(_take(provider, REWARD), [true] as Array[bool])
	check_eq(backend.adverts, 1)
	check(backend.bought.is_empty(), "an advert is not a payment")
	check_eq(_take(provider, SACK), [true] as Array[bool])
	check_eq(backend.bought, [&"sack"] as Array[StringName])
	check_eq(backend.adverts, 1)
	backend.watches = false
	backend.pays = false
	check_eq(_take(provider, REWARD), [false] as Array[bool], "closed before the end")
	check_eq(_take(provider, SACK), [false] as Array[bool], "payment cancelled")


func test_buttons_say_watch_or_the_shops_price() -> void:
	var backend := Scripted.new()
	var provider := StoreProvider.new(backend)
	check_eq(provider.label(REWARD), "Watch")
	check_eq(provider.label(SACK), "Buy", "until the shop has given a price")
	backend.prices[&"sack"] = "£0.99"
	check_eq(provider.label(SACK), "£0.99")


func test_nothing_can_be_taken_while_the_backend_is_not_ready() -> void:
	var backend := Scripted.new()
	var provider := StoreProvider.new(backend)
	check(provider.can_take(SACK))
	backend.open = false
	check(not provider.can_take(SACK))
	check_eq(_take(provider, SACK), [false] as Array[bool])
	check(backend.bought.is_empty(), "the shop was never asked")
	var bare := StoreProvider.new()
	check(not bare.can_take(SACK), "with no backend at all")
	check_eq(_take(bare, REWARD), [false] as Array[bool])
	check_eq(bare.label(SACK), "Buy")


func test_only_what_is_bought_once_and_paid_for_is_owned() -> void:
	var backend := Scripted.new()
	var provider := StoreProvider.new(backend)
	var changes := [0]
	provider.owned_changed.connect(func() -> void: changes[0] += 1)
	_take(provider, SACK)
	check(not provider.owns(&"sack"), "a sack can be bought again")
	backend.pays = false
	_take(provider, NO_ADVERTS)
	check(not provider.owns(&"no_adverts"), "a cancelled payment buys nothing")
	check_eq(changes[0], 0)
	backend.pays = true
	_take(provider, NO_ADVERTS)
	check(provider.owns(&"no_adverts"))
	check_eq(changes[0], 1)


func test_what_is_owned_survives_saving_and_bad_saves() -> void:
	var provider := StoreProvider.new(Scripted.new())
	_take(provider, NO_ADVERTS)
	check_eq(provider.owned_ids(), ["no_adverts"] as Array[String])
	var again := StoreProvider.new(Scripted.new())
	again.restore_owned(JSON.parse_string(JSON.stringify(provider.owned_ids())))
	check(again.owns(&"no_adverts"))
	for bad: Variant in [null, 7, "no_adverts", {"a": 1}, [3, null, "", []]]:
		var fresh := StoreProvider.new(Scripted.new())
		fresh.restore_owned(bad)
		check(fresh.owned_ids().is_empty(), "a bad save owns nothing: %s" % [bad])


func test_restoring_asks_the_shop_what_was_bought_before() -> void:
	var backend := Scripted.new()
	backend.before = [&"no_adverts"]
	var provider := StoreProvider.new(backend)
	var changes := [0]
	var done := [0]
	provider.owned_changed.connect(func() -> void: changes[0] += 1)
	provider.restore(func() -> void: done[0] += 1)
	check(provider.owns(&"no_adverts"))
	check_eq([changes[0], done[0]], [1, 1])
	provider.restore(func() -> void: done[0] += 1)
	check_eq([changes[0], done[0]], [1, 2], "finding nothing new changes nothing")


func test_the_stand_in_pays_only_when_told_to() -> void:
	var host := Node.new()
	SceneHarness.add(host)
	var backend := StandInBackend.new(host)
	backend.allowed = true
	check(backend.ready())
	check_eq(backend.price(SACK), StandInBackend.PRICE)
	var answers: Array[bool] = []
	var note := func(got: bool) -> void: answers.append(got)
	backend.buy(SACK, note)
	var panel := backend.panel()
	check(panel.is_open() and panel.can_accept())
	check(answers.is_empty(), "nothing is owed until the player answers")
	panel.answer(false)
	check(not panel.is_open())
	backend.buy(SACK, note)
	panel.answer(true)
	panel.answer(true)
	check_eq(answers, [false, true] as Array[bool], "each question is answered once")
	SceneHarness.close(host)


func test_the_stand_in_advert_earns_nothing_until_it_has_run() -> void:
	var host := Node.new()
	SceneHarness.add(host)
	var backend := StandInBackend.new(host)
	backend.allowed = true
	var answers: Array[bool] = []
	var note := func(got: bool) -> void: answers.append(got)
	backend.show_advert(REWARD, note)
	var panel := backend.panel()
	check(panel.is_open() and not panel.can_accept())
	panel.answer(true)
	check_eq(answers, [false] as Array[bool], "collecting before the end earns nothing")
	backend.show_advert(REWARD, note)
	SceneHarness.play([panel], backend.advert_seconds + 0.5)
	check(panel.can_accept())
	panel.answer(true)
	check_eq(answers, [false, true] as Array[bool])
	backend.show_advert(REWARD, note)
	backend.buy(SACK, note)
	check_eq(answers, [false, true, false] as Array[bool], "a new question answers the old one no")
	panel.answer(false)
	SceneHarness.close(host)


func test_the_stand_in_offers_nothing_in_a_release_build() -> void:
	var host := Node.new()
	SceneHarness.add(host)
	var backend := StandInBackend.new(host)
	check_eq(backend.allowed, OS.is_debug_build())
	backend.allowed = false
	check(not backend.ready())
	var provider := StoreProvider.new(backend)
	check(not provider.can_take(SACK))
	check_eq(_take(provider, SACK), [false] as Array[bool])
	check_eq(_take(provider, REWARD), [false] as Array[bool])
	check_eq(host.get_child_count(), 0, "no panel was ever shown")
	check(not StandInBackend.new().ready(), "nor with nowhere to show one")
	SceneHarness.close(host)


func test_the_plugin_joins_a_game_and_makes_good_on_its_offers() -> void:
	check(GameApp.plugin_paths().has("res://addons/store/app_plugin.gd"))
	var scene := Node.new()
	for part: Array in [["Shell", AppShell.new()], ["Feel", Feel.new()], ["App", GameApp.new()]]:
		var node: Node = part[1]
		node.name = part[0]
		scene.add_child(node)
	SceneHarness.add(scene)
	var app: GameApp = scene.get_node("App")
	app.offers.define(&"sack", "A sack of coins", Offers.Kind.REPEAT)
	app.offers.define(&"no_adverts", "No adverts", Offers.Kind.ONCE)
	check(not app.offers.available(&"sack"), "nothing is on offer before the game starts")
	var seen: Array[StringName] = []
	app.tracked.connect(func(event: StringName, _details: Dictionary) -> void: seen.append(event))
	app.start(scene.get_node("Shell"), scene.get_node("Feel"))
	var plugin: StorePlugin = null
	for child in app.get_children():
		if child is StorePlugin:
			plugin = child
	check(plugin != null, "the plugin is a child of the app")
	if plugin == null:
		SceneHarness.close(scene)
		return
	check(plugin.backend is StandInBackend, "the backend that ships only pretends")
	var backend := Scripted.new()
	plugin.backend = backend
	check(app.offers.available(&"sack"))
	var got: Array[bool] = []
	check(app.offers.take(&"no_adverts", func(paid: bool) -> void: got.append(paid)))
	check_eq(got, [true] as Array[bool])
	check(app.offers.owned(&"no_adverts") and not app.offers.available(&"no_adverts"))
	check(seen.has(GameApp.OFFER_TAKEN), "the app reports it, for whatever is listening")
	backend.open = false
	check(not app.offers.available(&"sack"))
	SceneHarness.close(scene)


func test_the_stand_in_gives_back_what_it_sold_once_since_the_app_started() -> void:
	var host := Node.new()
	SceneHarness.add(host)
	var backend := StandInBackend.new(host)
	backend.allowed = true
	var found: Array = []
	var note := func(ids: Array) -> void: found.append(ids.duplicate())
	var once := {"id": &"no_adverts", "title": "No adverts", "kind": Offers.Kind.ONCE}
	backend.purchased(note)
	backend.buy(once, func(_paid: bool) -> void: pass)
	backend.panel().answer(false)
	backend.purchased(note)
	backend.buy(SACK, func(_paid: bool) -> void: pass)
	backend.panel().answer(true)
	backend.buy(once, func(_paid: bool) -> void: pass)
	backend.panel().answer(true)
	backend.purchased(note)
	check_eq(found, [[], [], [&"no_adverts"]], "only what was paid for, and bought once")

	# What a reinstall looks like: a store that has forgotten, and a shop
	# that has not.
	var provider := StoreProvider.new(backend)
	check(not provider.owns(&"no_adverts"))
	provider.restore(func() -> void: pass)
	check(provider.owns(&"no_adverts"), "restoring finds it again")
	backend.allowed = false
	backend.purchased(note)
	check_eq(found[-1], [], "and a release build is told nothing")
	SceneHarness.close(host)
