# Modules

Optional addons. A game takes one only when it is generated with
`--with <id>`, and only if its blueprint lists the module under `options` in
`blueprints.starters.json`.

A module joins a game without any line of the game's code naming it: it has a
file named `app_plugin.gd` that extends `AppPlugin`, and `GameApp` makes it a
child and hands it the app when the game starts. Removing the module's
directory takes it out again.

| Module | What it adds |
| --- | --- |
| [analytics](addons/analytics) | Notes what happens in a game, only with the player's consent, and hands the notes to a sink. The sink that ships writes a file on the device; there is no vendor code |
| [store](addons/store) | Makes good on what a game offers for an advert watched or a payment. What ships only pretends, and only in debug builds; there is no vendor code |

A game says what it would offer through `GameApp.offers`, in the foundation,
and gives it only when told the player is owed it. So the game names no
module, and with none it offers nothing.

A module may depend on foundation addons. Nothing may depend on a module.
