extends SceneTree
## Renders a scene for a few frames and saves what the window shows as a PNG.
##
## Needs a real window, so run it without --headless:
##   godot --path . -s res://addons/testing/capture.gd -- --out=/abs/shot.png
## Options, all after the bare "--":
##   --out=PATH        where to write the PNG (required, absolute path)
##   --scene=RES_PATH  scene to show; defaults to the project's main scene
##   --frames=N        frames to render before capturing (default 30)
##   --call=METHOD     method to call on the scene root after 5 frames
##   --arg=INT         one integer argument for that method
##   --tap=X,Y         touch and release at a viewport point; repeatable, the
##                     taps are sent in order, a few frames apart, from frame 10
## Exits 0 when the image was written. The contract is
## contracts/behavior/testing.md.

const _CALL_FRAME := 5
const _FIRST_TAP_FRAME := 10
const _TAP_SPACING := 6
## A window manager may resize the window after it opens. The image is taken
## only once the size has held for this many frames, so it is never a blank
## frame from before the first draw at the new size.
const _SETTLED_FRAMES := 4

var _out := ""
var _frames := 30
var _method := ""
var _argument: Variant = null
var _scene: Node
var _frame := 0
var _taps: Array[Vector2] = []
var _last_size := Vector2i.ZERO
var _frames_at_size := 0


func _initialize() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--scene="):
			scene_path = argument.trim_prefix("--scene=")
		elif argument.begins_with("--frames="):
			_frames = maxi(argument.trim_prefix("--frames=").to_int(), _CALL_FRAME + 2)
		elif argument.begins_with("--call="):
			_method = argument.trim_prefix("--call=")
		elif argument.begins_with("--arg="):
			_argument = argument.trim_prefix("--arg=").to_int()
		elif argument.begins_with("--tap="):
			var parts := argument.trim_prefix("--tap=").split(",")
			if parts.size() == 2:
				_taps.append(Vector2(parts[0].to_float(), parts[1].to_float()))
	_frames = maxi(_frames, _FIRST_TAP_FRAME + _taps.size() * _TAP_SPACING + 4)
	if _out.is_empty() or not _out.is_absolute_path():
		_fail("capture needs --out=/absolute/path.png")
		return
	var packed := load(scene_path) as PackedScene
	if packed == null:
		_fail("capture could not load scene '%s'" % scene_path)
		return
	# A fixed-size window keeps tiling window managers from resizing it, which
	# would move everything the taps are aimed at.
	root.unresizable = true
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene


func _process(_delta: float) -> bool:
	if _scene == null:
		return true
	_frame += 1
	if _frame == _CALL_FRAME and not _method.is_empty():
		if not _scene.has_method(_method):
			_fail("scene has no method '%s'" % _method)
			return true
		if _argument == null:
			_scene.call(_method)
		else:
			_scene.call(_method, _argument)
	var since_first := _frame - _FIRST_TAP_FRAME
	if since_first >= 0 and since_first / _TAP_SPACING < _taps.size():
		var step := since_first % _TAP_SPACING
		if step == 0 or step == 2:
			var touch := InputEventScreenTouch.new()
			touch.index = 0
			touch.position = _taps[since_first / _TAP_SPACING]
			touch.pressed = step == 0
			Input.parse_input_event(touch)
	var size := root.size
	_frames_at_size = _frames_at_size + 1 if size == _last_size else 0
	_last_size = size
	if _frame < _frames or _frames_at_size < _SETTLED_FRAMES:
		return false
	var image := root.get_texture().get_image()
	var error := image.save_png(_out) if image != null else ERR_UNAVAILABLE
	if error != OK:
		_fail("capture could not write '%s' (error %d)" % [_out, error])
		return true
	print("captured %s (%dx%d)" % [_out, image.get_width(), image.get_height()])
	quit(0)
	return true


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
