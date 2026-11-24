extends SceneTree
## Headless test runner.
##
## Run from a project directory with:
##   godot --headless --path . -s res://addons/testing/run_tests.gd
## Exits 0 only when at least one test ran and every test passed. The
## contract is contracts/behavior/testing.md.

const ROOTS: Array[String] = ["res://addons", "res://tests"]


func _init() -> void:
	var files := PackedStringArray()
	for root in ROOTS:
		_collect(root, root.get_file() == "tests", files)
	files.sort()

	var ran := 0
	var failed := 0
	for path in files:
		var script := load(path) as GDScript
		if script == null or not (script.new() is TestCase):
			print("FAIL  %s: not a loadable TestCase script" % path)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			ran += 1
			var instance: TestCase = script.new()
			instance.call(method_name)
			var problems := instance.failures()
			if instance.check_count() == 0:
				problems.append("made no checks")
			if problems.is_empty():
				print("ok    %s::%s" % [path, method_name])
				continue
			failed += 1
			print("FAIL  %s::%s" % [path, method_name])
			for problem in problems:
				print("        %s" % problem)

	print("")
	if ran == 0:
		print("No tests found under %s." % ", ".join(ROOTS))
	print("%d tests in %d files, %d failed" % [ran, files.size(), failed])
	quit(1 if failed > 0 or ran == 0 else 0)


## Adds every test_*.gd found in a directory named "tests" below [param path].
func _collect(path: String, inside_tests: bool, found: PackedStringArray) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry := directory.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var child := path.path_join(entry)
			if directory.current_is_dir():
				_collect(child, inside_tests or entry == "tests", found)
			elif inside_tests and entry.begins_with("test_") and entry.ends_with(".gd"):
				found.append(child)
		entry = directory.get_next()
	directory.list_dir_end()
