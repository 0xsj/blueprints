# Look

Status: implemented in `foundation/addons/look`. Materials, lighting, tiers,
terrain building and shore maps are checked by headless tests under Godot
4.7.2 on 2026-11-24. Water, swaying, smoke, model pictures and the sky were
seen in screenshots on macOS and on an Android emulator. The tier guess has
not been checked against any real phone.

The addon holds what gives the games one visual style and lets them run on
weak devices: shared materials, lighting, ground, water, model handling, small
effects and quality tiers. It depends on nothing else. Nothing in it uses a
texture file: colour comes from materials and vertices.

## LookMaterials

- `flat(color)` is a matte lit material; `unshaded(color)` ignores lighting;
  `translucent(color)` is unlit and see-through by the colour's alpha;
  `vertex_colored()` is matte and takes its colour from each vertex or
  instance.
- `swaying(color)` is a flat colour whose upper parts lean back and forth,
  for trees and plants. `set_still(true)` stops every swaying material.
- Materials are shared. The same kind and colour, alpha included, always
  returns the same material, so a returned material must not be modified.
- `clear()` forgets the shared materials; anything using one keeps it. The
  lighting rig calls it when it leaves the tree.

## LightingRig

A node that owns one sun, ambient light, a sky and distance haze.

- It starts on the `day` preset. `apply(name)` switches to `day`, `golden`,
  `overcast` or `dusk`, and returns false, changing nothing, for any other
  name.
- A preset sets the sun's direction, colour and strength, the ambient colour
  and strength, the colour at the horizon and the colour overhead.
- The background is a sky running from the horizon colour up to the top
  colour. No sun disc is drawn.
- Haze fades distant things to the horizon colour. It begins at `haze_start`
  metres from the camera and is complete at `haze_end`, so what is near stays
  clear.
- `set_background(color)` replaces the sky with one flat colour, which the
  haze then fades to, and survives later preset changes.
  `set_background(null)` returns to the preset's sky.
- `shadows_enabled` turns the sun's shadows on or off.
- Shadows are drawn up to `shadow_distance` metres from the camera.

## TerrainMesh

- `build(area, steps, height, color)` returns ground made of flat triangles,
  two for each step, from a function giving the height at any point. Each
  triangle has one normal and one colour, taken from a second function at the
  triangle's middle. Steps are held between 1 and 256 each way.
- `jitter(x, z)` is a repeatable number from 0 to 1 for a pair of whole
  numbers, for small variations without a random stream.

## WaterPlane

- `cover(area, shore_map, margin)` draws water over an area and beyond it by a
  margin, at the node's height.
- The water has low faceted waves, a colour that lightens over shallows, and
  an animated line of foam at the shore. Open water is opaque; shallows show
  the ground beneath.
- The shore comes from a map the game supplies, 0 over deep water rising to 1
  at the waterline. `shore_map_from` makes one from a height function.
  Nothing is read back from the screen.
- `set_still(true)` holds the water still.

## Models

- `LookModels.instantiate(path)` returns a copy of an imported model with its
  materials replaced by the shared flat ones of the same colours, or null when
  there is no model at the path.
- `instantiate_first(paths)` returns a copy of the first model that exists
  among several paths, for something drawn with its own model when it has
  one and a plain one otherwise.
- `LookModels.TINT` is pure magenta. A model's surfaces in that colour are
  meant to be repainted: `repaint(model, color)` gives each of them the
  colour and returns how many there were, leaving the model's other
  surfaces and its own materials alone, so it can be repainted again.
  `has_tint(model)` says whether a model has any, and `is_tint(color)`
  allows for the small change an export and import make.
- `override_materials` draws a whole model in one material, optionally with no
  shadows, for previews.
- `swaying_copy(mesh)` returns a mesh whose surfaces keep their colours but
  sway, for drawing many trees as one batch.
- `Spinner` is a node that turns steadily about one of its own axes.
  `Spinner.still` stops every spinner.
- `ThumbnailStudio.picture(key, model)` draws a model once into a small
  picture with a transparent background and returns it; asking again for the
  same key returns the same picture.

## LookEffects

- `smoke()` is a thin rising column that runs until freed; every one joins the
  `look_smoke` group so they can be stopped together.
- `puff()` is one burst of dust along the ground that removes itself.
- `burst(color, reach, grain)` is a puff to be seen from far off, on a
  board the camera looks down on: it spreads about `reach` metres and its
  balls are `grain` times a puff's, three times unless told otherwise. It
  lasts 0.9 seconds and removes itself. Sizes of nothing or less are raised
  to something that can be drawn.
- Both use processor-side particles.
- `flames()` is a small fire of a few flickering cones, glowing from a hot
  base to a bright tip; scale the node to show how fierce it is. All flames
  share one material, and `set_flames_still(true)` holds them still.

## Quality

Three tiers:

| | Low | Medium | High |
| --- | --- | --- | --- |
| 3D resolution scale | 0.6 | 0.8 | 1.0 |
| Sun shadows | off | on | on |
| Shadow map size | 1024 | 2048 | 4096 |
| Soft shadow edges | no | no | yes |
| Anti-aliased edges | no | no | yes |
| Frame-rate cap | 30 | 60 | 60 |

- `tier_for(adapter, is_mobile, processor_count)` guesses a starting tier. A
  graphics adapter that draws on the processor (SwiftShader, llvmpipe and
  similar) is always low. Otherwise a desktop is high, a phone or tablet with
  four or fewer processor cores is low, and any other phone or tablet is
  medium.
- `detect()` applies that guess to the running device.
- `resolve(choice)` turns `low`, `medium` or `high` into that tier, and `auto`
  or anything else into the detected one.
- `apply(tier, viewport, lighting)` puts a tier into effect and returns the
  values it used.
- `SETTING` describes a Graphics choice of Auto, Low, Medium or High, ready to
  define on a settings store.
- `report()` returns one line with the detected tier, the graphics adapter,
  the renderer, the processor count, the current frame rate and the 3D scale.

The guess is a starting point, which is why the player can override it.

## Not provided

- Textured, glossy or emissive materials.
- More than one light, light probes, clouds, and post-processing such as
  ambient occlusion, bloom or colour grading.
- Tiers chosen from measured frame rate, or changed while playing.
- A list of known devices.
- Level of detail, culling and draw-call batching.
