extends TestCase


func test_a_pad_covers_a_thumb_on_it_and_a_little_beyond() -> void:
	var holder := Control.new()
	SceneHarness.add(holder)
	var pad := ThumbPad.new(&"jump", "Jump", 50.0)
	holder.add_child(pad)
	pad.centre_at(Vector2(300, 200))
	check_eq(pad.id, &"jump")
	check_eq(pad.text(), "Jump")
	check(pad.centre().is_equal_approx(Vector2(300, 200)))
	check(pad.covers(Vector2(300, 200)))
	check(pad.covers(Vector2(355, 200)), "a little past its edge still counts")
	check(not pad.covers(Vector2(365, 200)))
	pad.set_text("Leap")
	check_eq(pad.text(), "Leap")
	pad.visible = false
	check(not pad.covers(Vector2(300, 200)), "a pad that is not shown covers nothing")
	pad.visible = true
	pad.held = true
	pad.share = 0.5
	check(pad.held and is_equal_approx(pad.share, 0.5))
	holder.free()
