class_name LookEffects
extends RefCounted
## Small particle effects in the low-poly style: drifting smoke and a puff of
## dust. They use processor-side particles, which every phone supports. The
## contract is contracts/behavior/look.md.

## How much a burst's node is scaled for each metre it should reach.
const BURST_SPREAD := 4.0

## Smoke emitters join this group so they can all be stopped together.
const SMOKE_GROUP := &"look_smoke"
const _FLAME_SHADER := "res://addons/look/flame.gdshader"

static var _flame_material: ShaderMaterial


## A thin column of smoke rising from the node's position, for a chimney or a
## campfire. It runs until freed.
static func smoke(color: Color = Color(0.96, 0.96, 0.96, 0.75)) -> CPUParticles3D:
	var particles := _particles(color, 0.05)
	particles.amount = 6
	particles.lifetime = 2.4
	particles.direction = Vector3.UP
	particles.spread = 10.0
	particles.gravity = Vector3(0.05, 0.12, 0.0)
	particles.initial_velocity_min = 0.12
	particles.initial_velocity_max = 0.2
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.5
	particles.scale_amount_curve = _curve(0.5, 1.6)
	particles.add_to_group(SMOKE_GROUP)
	return particles


## One burst of dust spreading along the ground, for something landing. It
## removes itself when it has finished.
static func puff(color: Color = Color(0.93, 0.88, 0.74, 0.9)) -> CPUParticles3D:
	var particles := _particles(color, 0.07)
	particles.amount = 10
	particles.lifetime = 0.6
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector3.UP
	particles.spread = 85.0
	particles.flatness = 0.85
	particles.gravity = Vector3(0.0, -0.4, 0.0)
	particles.initial_velocity_min = 0.7
	particles.initial_velocity_max = 1.1
	particles.damping_min = 2.0
	particles.damping_max = 3.0
	particles.scale_amount_curve = _curve(1.0, 0.2)
	particles.finished.connect(particles.queue_free)
	return particles


## A burst to be seen from far off, for something happening on a board the
## camera looks down on from a distance: [param reach] is roughly how far it
## spreads, in metres, and [param grain] how large each ball is beside a
## puff's. Scaling a puff's node spreads its balls without enlarging them,
## which is why they vanish at a distance; this enlarges them too. It
## removes itself when it has finished.
static func burst(color: Color, reach: float = 1.0, grain: float = 3.0) -> CPUParticles3D:
	var particles := puff(color)
	particles.lifetime = 0.9
	particles.amount = 16
	particles.scale_amount_min = maxf(grain, 0.1) * 0.75
	particles.scale_amount_max = maxf(grain, 0.1) * 1.2
	particles.scale = Vector3.ONE * maxf(reach, 0.01) * BURST_SPREAD
	return particles


## A small fire: a few flickering flames standing on the node's position,
## about half a metre tall and wide at a scale of 1. Scale the node to show
## how fierce the fire is.
static func flames() -> Node3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 5
	cone.rings = 2
	var fire := Node3D.new()
	# Each flame: where it stands, how wide it is and how tall.
	for flame: Array in [
		[Vector2(0.0, 0.0), 0.26, 0.52],
		[Vector2(0.16, 0.06), 0.18, 0.36],
		[Vector2(-0.13, 0.1), 0.2, 0.42],
		[Vector2(0.02, -0.15), 0.16, 0.3],
	]:
		var tongue := MeshInstance3D.new()
		tongue.mesh = cone
		tongue.material_override = flame_material()
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tongue.scale = Vector3(flame[1], flame[2], flame[1])
		tongue.position = Vector3(flame[0].x, flame[2] * 0.5, flame[0].y)
		fire.add_child(tongue)
	return fire


## The one material every flame shares.
static func flame_material() -> ShaderMaterial:
	if _flame_material == null:
		_flame_material = ShaderMaterial.new()
		_flame_material.shader = load(_FLAME_SHADER)
	return _flame_material


## Holds every flame still when [param still] is true, for reduced motion.
static func set_flames_still(still: bool) -> void:
	flame_material().set_shader_parameter("motion", 0.0 if still else 1.0)


## Lets go of the shared flame material. Anything using it keeps it.
static func clear() -> void:
	_flame_material = null


static func _particles(color: Color, radius: float) -> CPUParticles3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 6
	ball.rings = 3
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	ball.material = material
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var particles := CPUParticles3D.new()
	particles.mesh = ball
	particles.color_ramp = fade
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


static func _curve(from: float, to: float) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(maxf(from, to), 1.0)
	curve.add_point(Vector2(0.0, from))
	curve.add_point(Vector2(1.0, to))
	return curve
