"""Shapes and colours for building low-poly models in Blender.

Imported by the build_models.py script of each blueprint. Everything is made
from simple solids with one flat colour each; there are no textures. Sizes are
in metres and models stand on the ground at the origin.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

CREAM = "#f2e8d5"
STONE = "#b9bcc2"
DARK_STONE = "#8d9198"
WOOD = "#8a6a4a"
DARK_WOOD = "#6b4f36"
SOIL = "#7a5a3a"
GLASS = "#9ecbe0"
WATER = "#3d7ea6"
LEAF = "#3f7d4e"
LIGHT_LEAF = "#5fa35a"
LAMP = "#ffe08a"


def linear(channel):
    """One sRGB channel (0..1) as the linear value Blender stores."""
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def material(hex_color):
    name = "flat_" + hex_color.lstrip("#")
    found = bpy.data.materials.get(name)
    if found:
        return found
    red, green, blue = (int(hex_color[i : i + 2], 16) / 255 for i in (1, 3, 5))
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (linear(red), linear(green), linear(blue), 1)
    shader.inputs["Roughness"].default_value = 1.0
    shader.inputs["Metallic"].default_value = 0.0
    for socket in ("Specular IOR Level", "Specular"):
        if socket in shader.inputs:
            shader.inputs[socket].default_value = 0.0
    return made


def finish(mesh_data, name, color, location, rotation_z=0.0):
    mesh = bpy.data.meshes.new(name)
    mesh_data.to_mesh(mesh)
    mesh_data.free()
    mesh.materials.append(material(color))
    made = bpy.data.objects.new(name, mesh)
    made.location = location
    made.rotation_euler = (0, 0, rotation_z)
    bpy.context.collection.objects.link(made)
    return made


def box(size, at, color, rotation_z=0.0):
    """A box of the given size whose bottom centre is at `at`."""
    data = bmesh.new()
    bmesh.ops.create_cube(data, size=1.0)
    bmesh.ops.scale(data, vec=Vector(size), verts=data.verts)
    return finish(data, "box", color, (at[0], at[1], at[2] + size[2] / 2), rotation_z)


def cylinder(bottom, top, height, at, color, segments=8):
    """A cylinder or cone standing on `at`; a `top` radius of 0 makes a cone."""
    data = bmesh.new()
    bmesh.ops.create_cone(
        data, cap_ends=True, segments=segments, radius1=bottom, radius2=top, depth=height
    )
    return finish(data, "cylinder", color, (at[0], at[1], at[2] + height / 2))


def log(radius, length, at, color, rotation_z=0.0):
    """A cylinder lying on its side, resting on the height of `at`."""
    data = bmesh.new()
    bmesh.ops.create_cone(
        data, cap_ends=True, segments=6, radius1=radius, radius2=radius, depth=length
    )
    bmesh.ops.rotate(data, matrix=Matrix.Rotation(math.pi / 2, 3, "Y"), verts=data.verts)
    return finish(data, "log", color, (at[0], at[1], at[2] + radius), rotation_z)


def gable(width, depth, height, at, color, rotation_z=0.0):
    """A ridged roof whose base rectangle sits on `at`, ridge along the width."""
    half_w, half_d = width / 2, depth / 2
    data = bmesh.new()
    points = [
        (-half_w, -half_d, 0),
        (half_w, -half_d, 0),
        (half_w, half_d, 0),
        (-half_w, half_d, 0),
        (-half_w, 0, height),
        (half_w, 0, height),
    ]
    corners = [data.verts.new(point) for point in points]
    for face in ((0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4), (3, 2, 1, 0)):
        data.faces.new([corners[index] for index in face])
    bmesh.ops.recalc_face_normals(data, faces=data.faces)
    return finish(data, "roof", color, at, rotation_z)


def blob(radius, at, color, squash=(1.0, 1.0, 1.0), detail=1):
    """A faceted ball resting with its centre at `at`."""
    data = bmesh.new()
    bmesh.ops.create_icosphere(data, subdivisions=detail, radius=radius)
    bmesh.ops.scale(data, vec=Vector(squash), verts=data.verts)
    return finish(data, "blob", color, at)


def join(parts, name):
    """Merges parts into one object named `name`, with its origin on the ground."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return joined


def build_all(models, output):
    """Builds and exports each (name, build, accent, moving) entry as glTF."""
    for name, build, accent, moving in models:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        body = join(build(accent), name)
        if moving:
            moving().parent = body
        bpy.ops.export_scene.gltf(
            filepath=f"{output}/{name}.glb",
            export_format="GLB",
            export_apply=True,
            export_yup=True,
            export_animations=False,
        )
        triangles = sum(len(polygon.vertices) - 2 for polygon in body.data.polygons)
        print(f"built {name}: {triangles} triangles")


def output_directory(arguments):
    """The single OUTPUT_DIR given after "--" on Blender's command line."""
    given = arguments[arguments.index("--") + 1 :] if "--" in arguments else []
    if len(given) != 1:
        raise SystemExit("usage: blender --background --python build_models.py -- OUTPUT_DIR")
    return given[0].rstrip("/")
