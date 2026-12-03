extends SceneTree
## Draws a project's app icon from its own 3D models: icon.png for the
## stores and iOS, and the three layers of an Android adaptive icon.
##
## Needs a real window, so run it without --headless, from a project:
##   godot --path . -s res://addons/testing/make_icon.gd
## Options, all after a bare "--":
##   --out=DIRECTORY   write the pictures there and not into the project
## The project says what its icon shows in res://tools/icon.gd: a static
## subject() that returns the models, arranged, and optionally the
## constants TOP and BOTTOM (the colours behind them) and FROM (where the
## camera stands, as a direction from the subject). The contract is
## contracts/behavior/testing.md.

const SUBJECT := "res://tools/icon.gd"
const _TOP := Color("#4aa3c7")
const _BOTTOM := Color("#1f5f86")
const _FROM := Vector3(0.9, 0.75, 1.4)
## Frames to wait for a viewport to draw before its picture is read.
const _DRAW_FRAMES := 4

var _view: SubViewport
var _camera: Camera3D
var _bounds: AABB
var _frame := 0
var _out := "res://"
var _top := _TOP
var _bottom := _BOTTOM
var _whole: Image


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	if not ResourceLoader.exists(SUBJECT, "Script"):
		_fail("%s is missing, so there is nothing to draw." % SUBJECT)
		return
	var script := load(SUBJECT) as GDScript
	if script == null or not script.has_method(&"subject"):
		_fail("%s needs a static subject() that returns a Node3D." % SUBJECT)
		return
	var subject := script.call(&"subject") as Node3D
	if subject == null:
		_fail("%s gave no subject." % SUBJECT)
		return
	var constants := script.get_script_constant_map()
	_top = constants.get("TOP", _TOP)
	_bottom = constants.get("BOTTOM", _BOTTOM)
	var from: Vector3 = constants.get("FROM", _FROM)

	_view = SubViewport.new()
	_view.size = Vector2i(IconFrame.ICON_SIDE, IconFrame.ICON_SIDE)
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_8X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_view.add_child(subject)
	_bounds = IconFrame.bounds_of(subject)
	if _bounds.size == Vector3.ZERO:
		_fail("The subject has no mesh in it.")
		return

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -36.0, 0.0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	_view.add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e6f0ff")
	environment.ambient_light_energy = 0.55
	var world := WorldEnvironment.new()
	world.environment = environment
	_view.add_child(world)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_view.add_child(_camera)
	var centre := _bounds.get_center()
	var distance := _bounds.size.length() * 2.0 + 10.0
	_camera.far = distance * 2.0
	var away := from.normalized() * distance
	_camera.transform = Transform3D(Basis.looking_at(-away), centre + away)
	_frame_subject(IconFrame.ICON_SHARE)


func _process(_delta: float) -> bool:
	if _view == null:
		return true
	_frame += 1
	if _frame == _DRAW_FRAMES:
		# The first drawing only measures: the box round a model is larger
		# than the model, so the subject is framed again by what was drawn.
		_fit(_view.get_texture().get_image(), IconFrame.ICON_SHARE)
	elif _frame == _DRAW_FRAMES * 2:
		_whole = _view.get_texture().get_image()
		_camera.size *= IconFrame.ICON_SHARE / IconFrame.LAYER_SHARE
	elif _frame == _DRAW_FRAMES * 3:
		var layer := _view.get_texture().get_image()
		quit(0 if _write(layer) else 1)
		return true
	return false


func _frame_subject(share: float) -> void:
	_camera.size = IconFrame.camera_size(_bounds, _camera.basis, share)


func _fit(drawn: Image, share: float) -> void:
	var fitted := IconFrame.fit(drawn.get_used_rect(), drawn.get_width(), share)
	var per_pixel := _camera.size / float(drawn.get_width())
	var move: Vector2 = fitted["move"] * per_pixel
	_camera.position += _camera.basis.x * move.x - _camera.basis.y * move.y
	_camera.size *= fitted["scale"]


func _write(layer: Image) -> bool:
	var icon := IconFrame.backdrop(IconFrame.ICON_SIDE, _top, _bottom)
	_whole.convert(Image.FORMAT_RGBA8)
	var all := Rect2i(0, 0, IconFrame.ICON_SIDE, IconFrame.ICON_SIDE)
	icon.blend_rect(_whole, all, Vector2i.ZERO)
	icon.convert(Image.FORMAT_RGB8)
	layer.convert(Image.FORMAT_RGBA8)
	layer.resize(IconFrame.LAYER_SIDE, IconFrame.LAYER_SIDE, Image.INTERPOLATE_LANCZOS)
	var behind := IconFrame.backdrop(IconFrame.LAYER_SIDE, _top, _bottom)
	behind.convert(Image.FORMAT_RGB8)
	var pictures := {
		IconFrame.ICON: icon,
		IconFrame.FOREGROUND: layer,
		IconFrame.BACKGROUND: behind,
		IconFrame.MONOCHROME: IconFrame.monochrome(layer),
	}
	for path: String in pictures:
		var target := ProjectSettings.globalize_path(_out.path_join(path.get_file()))
		if (pictures[path] as Image).save_png(target) != OK:
			push_error("Could not write %s." % target)
			return false
		print("wrote %s" % target)
	return true


func _fail(message: String) -> void:
	push_error(message)
	_view = null
	quit(1)
