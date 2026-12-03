class_name BuildingVisuals
extends RefCounted
## Makes the model for a building. Models are glTF files in art/models, named
## after the building's "shape" in the content file and built by
## assets/source/placement-builder/build_models.py in the blueprints
## repository. They stand on y = 0 and fit inside one cell.

const MODEL_PATH := "res://art/models/%s.glb"
const _GHOST_ALPHA := 0.62
## Where smoke rises from, in each model's own space.
const _CHIMNEYS := {&"house": Vector3(0.14, 0.62, 0.1)}


## A model for [param definition]. With [param ghost_tint] set, the whole
## model is drawn in that translucent colour and casts no shadow, for previews.
## With [param lively] false, nothing on it moves: no turning sails and no
## smoke. Used for the pictures in the hand bar.
static func build(
	definition: BuildingDefinition, ghost_tint: Variant = null, lively: bool = true
) -> Node3D:
	var holder := Node3D.new()
	var model := LookModels.instantiate(MODEL_PATH % definition.shape)
	if model == null:
		model = _stand_in(definition)
	else:
		# Models are built facing away from the game's starting camera.
		model.rotation.y = PI
		var moves := lively and not (ghost_tint is Color)
		var blades := model.find_child("Blades", true, false)
		if blades != null and moves:
			blades.set_script(Spinner)
		if moves and _CHIMNEYS.has(definition.shape):
			var smoke := LookEffects.smoke()
			smoke.position = _CHIMNEYS[definition.shape]
			smoke.emitting = not Spinner.still
			model.add_child(smoke)
	holder.add_child(model)
	if ghost_tint is Color:
		var tint := Color(ghost_tint.r, ghost_tint.g, ghost_tint.b, _GHOST_ALPHA)
		LookModels.override_materials(holder, LookMaterials.translucent(tint), false)
	return holder


## A plain block in the building's colour, shown when its model is missing so
## that the gap is obvious but the game still works.
static func _stand_in(definition: BuildingDefinition) -> Node3D:
	push_warning("No model for shape '%s'; showing a block." % definition.shape)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.5, 0.4, 0.5)
	var block := MeshInstance3D.new()
	block.mesh = mesh
	block.material_override = LookMaterials.flat(definition.color)
	block.position.y = 0.2
	return block
