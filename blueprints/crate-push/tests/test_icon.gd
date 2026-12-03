extends TestCase
## The app icon: three pictures the stores and launchers will take, named
## by the export settings. `make icon` draws them from tools/icon.gd.


func test_the_icon_is_whole() -> void:
	var problems := IconFrame.project_problems()
	check(problems.is_empty(), "the icon has something wrong: %s" % ", ".join(problems))


func test_the_icon_has_a_subject_to_be_drawn_from() -> void:
	check(ResourceLoader.exists("res://tools/icon.gd"), "tools/icon.gd is missing")
	var script := load("res://tools/icon.gd") as GDScript
	var subject := script.call(&"subject") as Node3D
	check(subject != null, "tools/icon.gd gave no subject")
	if subject == null:
		return
	check(IconFrame.bounds_of(subject).size != Vector3.ZERO, "the icon's subject has no mesh")
	subject.free()
