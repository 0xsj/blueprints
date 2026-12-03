class_name TerrainMesh
extends RefCounted
## Builds faceted, low-poly ground from a height function: every triangle is
## flat and has one colour, which gives the cut-paper look without any
## textures. The contract is contracts/behavior/look.md.

const MAX_STEPS := 256


## A mesh covering [param area] (x and z on the ground), divided into
## [param steps] quads each way. [param height] takes (x, z) and returns the
## ground height there. [param color] takes (x, z, height) for the middle of a
## triangle and returns its colour. Use it with
## [method LookMaterials.vertex_colored].
static func build(area: Rect2, steps: Vector2i, height: Callable, color: Callable) -> ArrayMesh:
	var columns := clampi(steps.x, 1, MAX_STEPS)
	var rows := clampi(steps.y, 1, MAX_STEPS)
	# Heights are sampled once per corner and shared by the triangles around it.
	var heights := PackedFloat32Array()
	heights.resize((columns + 1) * (rows + 1))
	for row in rows + 1:
		for column in columns + 1:
			var x := area.position.x + area.size.x * column / columns
			var z := area.position.y + area.size.y * row / rows
			heights[row * (columns + 1) + column] = height.call(x, z)

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var total := columns * rows * 6
	vertices.resize(total)
	normals.resize(total)
	colors.resize(total)
	var next := 0
	for row in rows:
		for column in columns:
			var corners: Array[Vector3] = []
			for offset: Vector2i in [
				Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)
			]:
				var c := column + offset.x
				var r := row + offset.y
				corners.append(
					Vector3(
						area.position.x + area.size.x * c / columns,
						heights[r * (columns + 1) + c],
						area.position.y + area.size.y * r / rows
					)
				)
			# Alternate the diagonal so the facets do not all lean one way.
			var triangles: Array = (
				[[0, 1, 2], [1, 3, 2]] if (row + column) % 2 == 0 else [[0, 1, 3], [0, 3, 2]]
			)
			for triangle: Array in triangles:
				var a := corners[triangle[0]]
				var b := corners[triangle[1]]
				var c := corners[triangle[2]]
				var normal := (c - a).cross(b - a).normalized()
				var middle := (a + b + c) / 3.0
				var shade: Color = color.call(middle.x, middle.z, middle.y)
				for corner: Vector3 in [a, b, c]:
					vertices[next] = corner
					normals[next] = normal
					colors[next] = shade
					next += 1

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A repeatable number from 0 to 1 for a pair of whole numbers, for giving
## each corner or facet its own small variation without a random stream.
static func jitter(x: int, z: int) -> float:
	var mixed := (x * 73856093) ^ (z * 19349663)
	mixed = (mixed ^ (mixed >> 13)) * 1274126177
	mixed = mixed ^ (mixed >> 16)
	return float(mixed & 0xFFFF) / 65535.0
