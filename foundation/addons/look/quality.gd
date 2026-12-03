class_name Quality
extends RefCounted
## Three graphics tiers, a guess at which one suits the device, and the code
## that puts a tier into effect. The contract is contracts/behavior/look.md.

enum Tier { LOW, MEDIUM, HIGH }

const AUTO := "auto"
const CHOICES: Array[String] = ["auto", "low", "medium", "high"]

## A graphics setting ready to define on a settings store.
const SETTING := {
	"key": &"graphics",
	"kind": &"choice",
	"label": "Graphics",
	"default": "auto",
	"options": ["auto", "low", "medium", "high"],
	"labels": {"auto": "Auto", "low": "Low", "medium": "Medium", "high": "High"},
}

## Graphics adapters that draw on the processor. They are far slower than a
## graphics chip, so they always get the lowest tier.
const _SOFTWARE_ADAPTERS: Array[String] = ["swiftshader", "llvmpipe", "softpipe", "software"]
const _WEAK_PROCESSOR_COUNT := 4


## What a tier means: 3D resolution scale, whether the sun casts shadows, the
## shadow map size, whether shadow edges are softened, whether edges are
## anti-aliased, and the frame-rate cap (0 for none).
static func settings_for(tier: Tier) -> Dictionary:
	match tier:
		Tier.LOW:
			return {
				"scale": 0.6,
				"shadows": false,
				"shadow_size": 1024,
				"soft_shadows": false,
				"antialiasing": false,
				"max_fps": 30,
			}
		Tier.HIGH:
			return {
				"scale": 1.0,
				"shadows": true,
				"shadow_size": 4096,
				"soft_shadows": true,
				"antialiasing": true,
				"max_fps": 60,
			}
	return {
		"scale": 0.8,
		"shadows": true,
		"shadow_size": 2048,
		"soft_shadows": false,
		"antialiasing": false,
		"max_fps": 60,
	}


## The tier to start a device on, from what it reports about itself.
static func tier_for(adapter_name: String, is_mobile: bool, processor_count: int) -> Tier:
	var adapter := adapter_name.to_lower()
	for software in _SOFTWARE_ADAPTERS:
		if adapter.contains(software):
			return Tier.LOW
	if not is_mobile:
		return Tier.HIGH
	if processor_count <= _WEAK_PROCESSOR_COUNT:
		return Tier.LOW
	return Tier.MEDIUM


## The tier for the device the game is running on.
static func detect() -> Tier:
	return tier_for(
		RenderingServer.get_video_adapter_name(), OS.has_feature("mobile"), OS.get_processor_count()
	)


## Turns a graphics choice ("auto", "low", "medium", "high") into a tier.
## "auto" and anything unrecognised use [method detect].
static func resolve(choice: String) -> Tier:
	match choice:
		"low":
			return Tier.LOW
		"medium":
			return Tier.MEDIUM
		"high":
			return Tier.HIGH
	return detect()


## One line saying what the device is, which tier it would start on and how
## fast it is drawing right now. For logs taken during a device check.
static func report() -> String:
	return (
		"%s tier on %s (%s), %d cores, %.0f fps, 3D scale %.2f"
		% [
			tier_name(detect()),
			RenderingServer.get_video_adapter_name(),
			RenderingServer.get_current_rendering_method(),
			OS.get_processor_count(),
			Performance.get_monitor(Performance.TIME_FPS),
			(
				Engine.get_main_loop().root.scaling_3d_scale
				if Engine.get_main_loop() is SceneTree
				else 1.0
			),
		]
	)


static func tier_name(tier: Tier) -> String:
	return (Tier.keys()[tier] as String).to_lower()


## Puts a tier into effect for a viewport and, when given, a lighting rig.
## Returns the settings that were applied.
static func apply(tier: Tier, viewport: Viewport, lighting: LightingRig = null) -> Dictionary:
	var chosen := settings_for(tier)
	viewport.scaling_3d_scale = chosen["scale"]
	viewport.msaa_3d = Viewport.MSAA_2X if chosen["antialiasing"] else Viewport.MSAA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(chosen["shadow_size"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW
			if chosen["soft_shadows"]
			else RenderingServer.SHADOW_QUALITY_HARD
		)
	)
	Engine.max_fps = chosen["max_fps"]
	if lighting != null:
		lighting.shadows_enabled = chosen["shadows"]
	return chosen
