extends TestCase


func test_same_colour_gives_the_same_material() -> void:
	var first := LookMaterials.flat(Color("#aa5533"))
	check(first == LookMaterials.flat(Color("#aa5533")), "flat materials are shared")
	check(first != LookMaterials.flat(Color("#aa5534")), "another colour is another material")
	check(first != LookMaterials.unshaded(Color("#aa5533")), "another kind is another material")
	check_eq(first.albedo_color, Color("#aa5533"))
	check_near(first.roughness, 1.0)


func test_material_kinds() -> void:
	var lit := LookMaterials.flat(Color.RED)
	check_eq(lit.shading_mode, BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	check_eq(lit.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED)
	var unlit := LookMaterials.unshaded(Color.RED)
	check_eq(unlit.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED)
	var glass := LookMaterials.translucent(Color(1, 0, 0, 0.5))
	check_eq(glass.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
	check_near(glass.albedo_color.a, 0.5)
	check(glass != LookMaterials.translucent(Color(1, 0, 0, 0.6)), "alpha is part of the colour")
	var painted := LookMaterials.vertex_colored()
	check(painted.vertex_color_use_as_albedo, "takes its colour from vertices")
	check(painted == LookMaterials.vertex_colored(), "there is one vertex-coloured material")


func test_tiers_get_more_demanding() -> void:
	var low := Quality.settings_for(Quality.Tier.LOW)
	var medium := Quality.settings_for(Quality.Tier.MEDIUM)
	var high := Quality.settings_for(Quality.Tier.HIGH)
	check(low["scale"] < medium["scale"] and medium["scale"] < high["scale"], "resolution rises")
	check(low["shadow_size"] < medium["shadow_size"], "shadow detail rises")
	check(medium["shadow_size"] < high["shadow_size"], "shadow detail rises again")
	check(not low["shadows"] and medium["shadows"] and high["shadows"], "low has no shadows")
	check(low["max_fps"] <= medium["max_fps"], "low caps the frame rate lower")
	for tier: Quality.Tier in Quality.Tier.values():
		var chosen := Quality.settings_for(tier)
		check(chosen["scale"] > 0.25 and chosen["scale"] <= 1.0, "scale is sane")
		check_eq(chosen.size(), 6, "every tier sets the same six things")


func test_starting_tier_follows_the_device() -> void:
	check_eq(Quality.tier_for("Apple M3 Max", false, 16), Quality.Tier.HIGH, "desktop")
	check_eq(Quality.tier_for("Adreno (TM) 740", true, 8), Quality.Tier.MEDIUM, "recent phone")
	check_eq(Quality.tier_for("Mali-G52", true, 4), Quality.Tier.LOW, "phone with few cores")
	check_eq(
		Quality.tier_for("Goldfish GFXStream (SwiftShader Device (LLVM 10.0.0))", true, 8),
		Quality.Tier.LOW,
		"software renderer on a phone"
	)
	check_eq(
		Quality.tier_for("llvmpipe (LLVM 15)", false, 32), Quality.Tier.LOW, "software desktop"
	)
	check_eq(Quality.tier_for("", true, 8), Quality.Tier.MEDIUM, "unknown adapter on a phone")


func test_choices_resolve_to_tiers() -> void:
	check_eq(Quality.resolve("low"), Quality.Tier.LOW)
	check_eq(Quality.resolve("medium"), Quality.Tier.MEDIUM)
	check_eq(Quality.resolve("high"), Quality.Tier.HIGH)
	check_eq(Quality.resolve("auto"), Quality.detect())
	check_eq(Quality.resolve("ultra"), Quality.detect(), "an unknown choice means auto")
	check_eq(Quality.tier_name(Quality.Tier.MEDIUM), "medium")
	check_eq(Quality.SETTING["options"], Array(Quality.CHOICES))
	check(Quality.CHOICES.has(Quality.SETTING["default"]), "the default is one of the choices")


func test_presets_are_complete() -> void:
	for preset_name: StringName in LightingRig.PRESETS:
		var values: Dictionary = LightingRig.PRESETS[preset_name]
		check_eq(values.size(), 7, "%s sets seven things" % preset_name)
		check(values["sun_energy"] > 0.0 and values["sun_energy"] <= 2.0, "sun energy is sane")
		check(values["ambient_energy"] > 0.0 and values["ambient_energy"] <= 1.0, "ambient is sane")
		check(values["sun_angles"].x < 0.0, "%s has the sun above the horizon" % preset_name)


func test_rig_applies_presets() -> void:
	var rig := LightingRig.new()
	check_eq(rig.preset, LightingRig.DAY, "day is the starting preset")
	check(rig.apply(LightingRig.DUSK), "a known preset applies")
	check_eq(rig.preset, LightingRig.DUSK)
	check_eq(rig.sun.light_color, LightingRig.PRESETS[LightingRig.DUSK]["sun_color"])
	check_near(rig.sun.light_energy, 0.7, 1e-5)
	check_eq(rig.world.environment.background_color, Color("#e89a80"))
	check_eq(rig.world.environment.fog_light_color, Color("#e89a80"), "haze fades to the horizon")
	check_eq(rig.world.environment.background_mode, Environment.BG_SKY)
	check(not rig.apply(&"midnight"), "an unknown preset is refused")
	check_eq(rig.preset, LightingRig.DUSK, "and changes nothing")
	rig.free()


func test_rig_background_override() -> void:
	var rig := LightingRig.new()
	rig.set_background(Color("#123456"))
	check_eq(rig.world.environment.background_color, Color("#123456"))
	check_eq(
		rig.world.environment.background_mode,
		Environment.BG_COLOR,
		"a flat colour replaces the sky"
	)
	rig.apply(LightingRig.GOLDEN)
	check_eq(rig.background_color(), Color("#123456"), "the override survives a preset change")
	rig.set_background(null)
	check_eq(rig.world.environment.background_color, Color("#f6d2a6"))
	check_eq(rig.world.environment.background_mode, Environment.BG_SKY, "the sky returns")
	rig.free()


func test_rig_shadows_switch() -> void:
	var rig := LightingRig.new()
	check(rig.sun.shadow_enabled, "shadows start on")
	rig.shadows_enabled = false
	check(not rig.sun.shadow_enabled, "and can be turned off")
	rig.free()


func test_terrain_mesh_is_faceted() -> void:
	var flat := func(_x: float, _z: float) -> float: return 2.0
	var green := func(_x: float, _z: float, _h: float) -> Color: return Color.GREEN
	var mesh := TerrainMesh.build(Rect2(0, 0, 4, 2), Vector2i(4, 2), flat, green)
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	check_eq(vertices.size(), 4 * 2 * 6, "two triangles for each of the eight quads")
	check_eq(colors.size(), vertices.size())
	for index in vertices.size():
		check_near(vertices[index].y, 2.0, 1e-5, "height comes from the function")
		check_near(normals[index].dot(Vector3.UP), 1.0, 1e-5, "flat ground faces up")
	check_eq(colors[0], Color.GREEN)
	var box := mesh.get_aabb()
	check_near(box.size.x, 4.0, 1e-5)
	check_near(box.size.z, 2.0, 1e-5)


func test_terrain_triangles_each_have_one_normal() -> void:
	var slope := func(x: float, z: float) -> float: return sin(x * 1.7) + cos(z * 1.3)
	var plain := func(_x: float, _z: float, _h: float) -> Color: return Color.WHITE
	var mesh := TerrainMesh.build(Rect2(0, 0, 3, 3), Vector2i(6, 6), slope, plain)
	var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	for triangle in normals.size() / 3:
		check_eq(normals[triangle * 3], normals[triangle * 3 + 1], "triangle %d" % triangle)
		check_eq(normals[triangle * 3], normals[triangle * 3 + 2], "triangle %d" % triangle)
		check(normals[triangle * 3].y > 0.0, "every facet faces upward")


func test_terrain_steps_are_bounded() -> void:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var plain := func(_x: float, _z: float, _h: float) -> Color: return Color.WHITE
	var tiny := TerrainMesh.build(Rect2(0, 0, 1, 1), Vector2i(0, -3), flat, plain)
	check_eq((tiny.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 6)


func test_jitter_is_repeatable_and_spread_out() -> void:
	check_near(TerrainMesh.jitter(3, 7), TerrainMesh.jitter(3, 7))
	var seen := {}
	for x in 20:
		for z in 20:
			var value := TerrainMesh.jitter(x, z)
			check(value >= 0.0 and value <= 1.0, "in range")
			seen[snappedf(value, 0.1)] = true
	check(seen.size() >= 8, "values cover the range")


func test_shore_map_follows_the_ground() -> void:
	# Ground that rises from 1 below the sea at x = 0 to 1 above it at x = 4.
	var ramp := func(x: float, _z: float) -> float: return x * 0.5 - 1.0
	var texture := WaterPlane.shore_map_from(Rect2(0, 0, 4, 4), Vector2i(8, 8), ramp, 0.0, 0.5)
	var image := texture.get_image()
	check_eq(image.get_size(), Vector2i(8, 8))
	check_near(image.get_pixel(0, 4).r, 0.0, 0.02, "deep water is 0")
	check_near(image.get_pixel(7, 4).r, 1.0, 0.02, "land is 1")
	check(image.get_pixel(3, 4).r > 0.3 and image.get_pixel(3, 4).r < 1.0, "shallows are between")


## A box whose one surface is the given colour, as a model would arrive.
func _box(color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


func test_only_tinted_surfaces_are_repainted() -> void:
	var model := Node3D.new()
	var tinted := _box(LookModels.TINT)
	var plain := _box(Color.GRAY)
	model.add_child(tinted)
	model.add_child(plain)
	check(LookModels.has_tint(model))
	check(not LookModels.has_tint(plain))
	check_eq(LookModels.repaint(model, Color.RED), 1)
	var painted := tinted.get_surface_override_material(0) as BaseMaterial3D
	check(painted != null and painted.albedo_color.is_equal_approx(Color.RED))
	check(plain.get_surface_override_material(0) == null, "other surfaces are left alone")
	check_eq(LookModels.repaint(model, Color.BLUE), 1, "and it can be repainted")
	painted = tinted.get_surface_override_material(0) as BaseMaterial3D
	check(painted.albedo_color.is_equal_approx(Color.BLUE))
	model.free()


func test_the_tint_survives_a_little_rounding() -> void:
	check(LookModels.is_tint(Color(0.99, 0.01, 0.99)))
	check(not LookModels.is_tint(Color(1.0, 0.0, 0.9)))
	check(not LookModels.is_tint(Color.WHITE))


func test_the_first_model_that_exists_is_used() -> void:
	check(LookModels.instantiate_first([]) == null)
	check(LookModels.instantiate_first(["res://none.glb", "res://nor_this.glb"]) == null)


func test_a_burst_grows_its_balls_as_well_as_its_spread() -> void:
	var near := LookEffects.puff()
	var far := LookEffects.burst(Color.RED, 1.5, 3.0)
	check(far.one_shot, "it fires once")
	check(far.finished.is_connected(far.queue_free), "and removes itself")
	check_near(far.scale.x, 1.5 * LookEffects.BURST_SPREAD, 1e-5, "it reaches as far as asked")
	check(far.scale_amount_min > near.scale_amount_max * 2.0, "with balls large enough to see")
	check(far.scale_amount_max > far.scale_amount_min)
	check(far.lifetime > near.lifetime, "and lasts long enough to notice")
	var guarded := LookEffects.burst(Color.RED, -4.0, 0.0)
	check(guarded.scale.x > 0.0 and guarded.scale_amount_min > 0.0, "nonsense sizes are refused")
	for particles: CPUParticles3D in [near, far, guarded]:
		particles.free()
