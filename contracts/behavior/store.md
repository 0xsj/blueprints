# Store

Status: implemented in `modules/addons/store`, an optional module. Checked
by headless tests under Godot 4.7.2 on 2026-11-25, in the catalog and in a
generated copy of the aquarium made with `--with store`. Only the stand-in
backend exists: no real payment has been taken and no real advert shown.

The store makes good on what a game offers for an advert watched or for a
payment. What is offered, and what each offer gives, is the game's, defined
through `GameApp.offers` (see [app](app.md)). The store decides whether an
offer can be taken, and says when the player is owed it. It contains no
vendor's code. It depends on the app addon.

## Joining a game

The module has an `app_plugin.gd`, so `GameApp` loads it when the game
starts. The game's own code does not mention it.

- It gives the game's offers a `StoreProvider` whose backend is the
  stand-in.
- It reads what was bought once from the save slot `store` and writes it
  there whenever that changes. With saving off it does neither.
- `StorePlugin.backend` can be set to a backend of your own; what is on
  offer is worked out again when it is.

## StoreProvider

- An offer can be taken while there is a backend and it says it is ready.
- A reward's button says Watch. Anything paid for says the backend's price,
  or Buy while there is none.
- Taking a reward plays an advert; taking anything else opens a payment.
  The answer is passed on as it comes. An offer taken while the backend is
  not ready is answered no without the backend being asked.
- Something bought once and paid for is owned from then on, and
  `owned_changed` is emitted. Something that can be bought again is never
  owned, and nor is anything whose payment was cancelled.
- `restore` asks the backend what was bought before and adds it to what is
  owned. The app's Restore purchases button ends up here.
- `owned_ids()` gives what is owned as a sorted list of names, and
  `restore_owned` takes it back. Anything else it is given is ignored.

## StoreBackend

What to extend for a real shop and a real advert network. Each method takes
an offer's description: its id, title and kind.

- `ready()`: whether anything can be bought or watched now.
- `price(offer)`: the price as the shop words it, or nothing.
- `buy(offer, done)`: opens a payment; calls `done` once with whether it was
  paid.
- `show_advert(offer, done)`: plays an advert; calls `done` once with
  whether it was watched to the end.
- `purchased(done)`: calls `done` with the ids bought once before.

The base class is ready for nothing and answers no to everything.

## The stand-in

`StandInBackend` only pretends, so that offers can be built and played
before a service is chosen.

- It works in debug builds only. In a release build it is not ready, so
  nothing is on offer and the game is as if it had no store: a game cannot
  ship giving away what it meant to sell.
- Paying shows a panel that says it is a stand-in and that no money is
  taken, with Pretend to pay and Cancel.
- An advert shows the same panel counting down three seconds. Collect works
  only once the count is over; Close before then earns nothing.
- Each question is answered once. Asking another while one is open answers
  the open one no.
- The panel is drawn above the game and its menus, and goes on while the
  game is paused.
- Asked what was bought before, it gives back what it was paid for once
  since the app started, and nothing in a release build. It has no shop to
  ask, so it cannot show a purchase coming back after a reinstall.

## Not provided

- Any real shop or advert network. Those are plugins from their makers,
  with accounts, product lists and reviews of their own; wrap one in a
  `StoreBackend`.
- Checking a receipt with a server. A backend that says paid is believed.
- Taking back something refunded. A backend can stop saying it was bought,
  but what is saved as owned on the device stays owned.
- Adverts that are not rewards: banners and adverts between games.
- Asking the player's leave to be tracked by an advert network.
