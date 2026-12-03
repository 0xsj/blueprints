extends TestCase


class Scene:
	extends Node
	var calls: Array = []

	func debug_menu() -> void:
		calls.append("menu")

	func debug_fight(ticks: int) -> void:
		calls.append(ticks)


func _app(arguments: Array) -> GameApp:
	var app := GameApp.new()
	app.options = LaunchOptions.parse(PackedStringArray(arguments))
	return app


func test_the_state_asked_for_is_shown() -> void:
	var scene := Scene.new()
	var plain := _app(["--show=debug_menu"])
	check(plain.show_requested(scene))
	var counted := _app(["--show=debug_fight:40"])
	check(counted.show_requested(scene))
	check_eq(scene.calls, ["menu", 40])
	plain.free()
	counted.free()
	scene.free()


func test_nothing_is_shown_unless_asked_and_possible() -> void:
	var scene := Scene.new()
	var quiet := _app([])
	check(not quiet.show_requested(scene), "nothing was asked for")
	var unknown := _app(["--show=debug_nothing"])
	check(not unknown.show_requested(scene), "the scene has no such method")
	var known := _app(["--show=debug_menu"])
	check(not known.show_requested(null), "there is no scene")
	check_eq(scene.calls, [])
	quiet.free()
	unknown.free()
	known.free()
	scene.free()
