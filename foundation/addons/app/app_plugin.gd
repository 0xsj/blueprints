class_name AppPlugin
extends Node
## Something optional that joins a game by being in its addons directory. An
## addon that has a file named app_plugin.gd extending this class is made a
## child of GameApp when the game starts and handed the app, with no line of
## the game's own code naming it. The contract is contracts/behavior/app.md.


## Called once, before settings are loaded, so a plugin can define settings
## of its own and listen to [signal GameApp.tracked].
func attach(_app: GameApp) -> void:
	pass
