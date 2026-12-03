class_name LightingRig
extends Node3D
## A sun, ambient light, sky and distance haze, set from a named preset.
## Add it to a 3D scene in place of hand-made lights. The contract is
## contracts/behavior/look.md.

const DAY := &"day"
const GOLDEN := &"golden"
const OVERCAST := &"overcast"
const DUSK := &"dusk"

## Sun angles are degrees: pitch below the horizon line, then heading.
## "background" is the colour at the horizon, which the distance haze fades
## to; "sky_top" is the colour overhead.
const PRESETS := {
	DAY:
	{
		"sun_angles": Vector2(-52.0, -38.0),
		"sun_color": Color("#fffaf0"),
		"sun_energy": 0.82,
		"ambient_color": Color("#dfeeff"),
		"ambient_energy": 0.32,
		"background": Color("#cfeaf7"),
		"sky_top": Color("#4f9fe0"),
	},
	GOLDEN:
	{
		"sun_angles": Vector2(-26.0, -58.0),
		"sun_color": Color("#ffd3a1"),
		"sun_energy": 1.0,
		"ambient_color": Color("#ffe3c7"),
		"ambient_energy": 0.36,
		"background": Color("#f6d2a6"),
		"sky_top": Color("#6a8fc9"),
	},
	OVERCAST:
	{
		"sun_angles": Vector2(-68.0, -20.0),
		"sun_color": Color("#e6edf2"),
		"sun_energy": 0.5,
		"ambient_color": Color("#eef2f5"),
		"ambient_energy": 0.7,
		"background": Color("#dfe5e9"),
		"sky_top": Color("#aeb9c2"),
	},
	DUSK:
	{
		"sun_angles": Vector2(-17.0, 42.0),
		"sun_color": Color("#ffab82"),
		"sun_energy": 0.7,
		"ambient_color": Color("#8fa3c8"),
		"ambient_energy": 0.5,
		"background": Color("#e89a80"),
		"sky_top": Color("#2d3561"),
	},
}

## How far from the camera shadows are drawn, in metres.
@export var shadow_distance: float = 90.0
## Distance haze starts at [member haze_start] metres from the camera and is
## complete at [member haze_end].
@export var haze_start: float = 90.0
@export var haze_end: float = 260.0

## The preset in use.
var preset: StringName:
	get:
		return _preset

## Whether the sun casts shadows. Quality settings turn this off on weak
## devices.
var shadows_enabled: bool = true:
	set(value):
		shadows_enabled = value
		if sun != null:
			sun.shadow_enabled = value

var sun: DirectionalLight3D
var world: WorldEnvironment

var _preset: StringName = DAY
var _background_override: Variant = null
var _sky_material: ProceduralSkyMaterial


func _init() -> void:
	sun = DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_enabled = shadows_enabled
	add_child(sun)
	world = WorldEnvironment.new()
	world.environment = Environment.new()
	var environment := world.environment
	_sky_material = ProceduralSkyMaterial.new()
	# The sun is a light, not a picture: no disc is drawn in the sky.
	_sky_material.sun_angle_max = 0.0
	environment.sky = Sky.new()
	environment.sky.sky_material = _sky_material
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Haze only begins beyond the scene, so it softens the far sea into the
	# horizon without washing out what the player is looking at.
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	add_child(world)
	apply(DAY)


func _ready() -> void:
	sun.directional_shadow_max_distance = maxf(shadow_distance, 1.0)
	world.environment.fog_depth_begin = maxf(haze_start, 0.0)
	world.environment.fog_depth_end = maxf(haze_end, haze_start + 1.0)


func _exit_tree() -> void:
	LookMaterials.clear()
	LookEffects.clear()


## Switches to a preset. Returns false, changing nothing, for an unknown name.
func apply(preset_name: StringName) -> bool:
	if not PRESETS.has(preset_name):
		return false
	_preset = preset_name
	var values: Dictionary = PRESETS[preset_name]
	var angles: Vector2 = values["sun_angles"]
	sun.rotation_degrees = Vector3(angles.x, angles.y, 0.0)
	sun.light_color = values["sun_color"]
	sun.light_energy = values["sun_energy"]
	var environment := world.environment
	environment.ambient_light_color = values["ambient_color"]
	environment.ambient_light_energy = values["ambient_energy"]
	_sky_material.sky_top_color = values["sky_top"]
	_show_background()
	return true


## Uses this colour behind the scene whatever the preset says. Pass null to
## go back to the preset's own.
func set_background(color: Variant) -> void:
	_background_override = color if color is Color else null
	_show_background()


func background_color() -> Color:
	if _background_override is Color:
		return _background_override
	return PRESETS[_preset]["background"]


## With an override the background is one flat colour; otherwise it is a sky
## that runs from the preset's horizon colour up to its top colour.
func _show_background() -> void:
	var environment := world.environment
	var horizon := background_color()
	environment.background_color = horizon
	environment.fog_light_color = horizon
	_sky_material.sky_horizon_color = horizon
	_sky_material.ground_horizon_color = horizon
	_sky_material.ground_bottom_color = horizon
	environment.background_mode = (
		Environment.BG_COLOR if _background_override is Color else Environment.BG_SKY
	)
