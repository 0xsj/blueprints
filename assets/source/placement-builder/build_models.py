"""Builds the placement builder's low-poly models and exports them as glTF.

Run with Blender, not plain Python:

    blender --background --factory-startup \
        --python assets/source/placement-builder/build_models.py -- OUTPUT_DIR

Every model is made here from simple shapes, so this script is the source of
the art: change it and rerun to change a model. Models stand on the ground at
the origin, fit inside one cell (1 m x 1 m), and face +Y in Blender, which is
toward the camera's default side in the game. Colours are flat; there are no
textures.
"""

import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from lowpoly import *  # noqa: E402,F403  shapes and colours shared by every model script

def house(accent):
    return [
        box((0.5, 0.42, 0.3), (0, 0, 0), CREAM),
        gable(0.6, 0.54, 0.24, (0, 0, 0.3), accent),
        box((0.09, 0.09, 0.26), (0.14, -0.1, 0.34), DARK_STONE),
        box((0.1, 0.02, 0.17), (-0.1, 0.215, 0), DARK_WOOD),
        box((0.1, 0.02, 0.09), (0.1, 0.215, 0.13), GLASS),
        box((0.02, 0.1, 0.09), (0.255, 0.0, 0.13), GLASS),
    ]


def well(accent):
    return [
        cylinder(0.19, 0.19, 0.2, (0, 0, 0), STONE),
        cylinder(0.14, 0.14, 0.02, (0, 0, 0.19), WATER),
        box((0.045, 0.045, 0.38), (-0.17, 0, 0.18), WOOD),
        box((0.045, 0.045, 0.38), (0.17, 0, 0.18), WOOD),
        gable(0.5, 0.34, 0.14, (0, 0, 0.54), accent),
        box((0.34, 0.03, 0.03), (0, 0, 0.44), DARK_WOOD),
    ]


def field(accent):
    parts = [box((0.92, 0.92, 0.05), (0, 0, 0), SOIL)]
    for row in range(5):
        y = -0.36 + row * 0.18
        parts.append(box((0.84, 0.09, 0.07), (0, y, 0.05), accent))
        for tuft in range(4):
            parts.append(box((0.06, 0.05, 0.06), (-0.33 + tuft * 0.22, y, 0.12), LIGHT_LEAF))
    for x, y in ((-0.44, -0.44), (0.44, -0.44), (-0.44, 0.44), (0.44, 0.44)):
        parts.append(box((0.04, 0.04, 0.16), (x, y, 0), DARK_WOOD))
    return parts


def mill(accent):
    return [
        cylinder(0.24, 0.15, 0.72, (0, 0, 0), CREAM),
        cylinder(0.2, 0.0, 0.24, (0, 0, 0.72), accent),
        box((0.1, 0.02, 0.18), (0, 0.235, 0), DARK_WOOD),
        box((0.08, 0.02, 0.08), (0, 0.19, 0.4), GLASS),
        box((0.05, 0.12, 0.05), (0, 0.2, 0.615), DARK_WOOD),
    ]


def mill_blades():
    """The windmill's sails, turning about their own origin. Built upright in
    the X-Z plane so the game can spin them around the axis they face along."""
    parts = []
    for turn in range(4):
        angle = turn * math.pi / 2
        for size, reach, color in (((0.03, 0.02, 0.36), 0.0, DARK_WOOD), ((0.1, 0.012, 0.26), 0.1, CREAM)):
            data = bmesh.new()
            bmesh.ops.create_cube(data, size=1.0)
            bmesh.ops.scale(data, vec=Vector(size), verts=data.verts)
            bmesh.ops.translate(data, vec=Vector((0.035 if reach else 0, 0, size[2] / 2 + reach)), verts=data.verts)
            bmesh.ops.rotate(data, matrix=Matrix.Rotation(angle, 3, "Y"), verts=data.verts)
            parts.append(finish(data, "sail", color, (0, 0, 0)))
    blades = join(parts, "Blades")
    blades.location = (0, 0.275, 0.64)
    return blades


def shed(accent):
    return [
        box((0.62, 0.4, 0.26), (-0.08, 0, 0), WOOD),
        gable(0.72, 0.5, 0.16, (-0.08, 0, 0.26), accent),
        box((0.16, 0.02, 0.18), (-0.08, 0.205, 0), DARK_WOOD),
        log(0.05, 0.4, (0.36, -0.12, 0), DARK_WOOD, math.pi / 2),
        log(0.05, 0.4, (0.36, 0.0, 0), WOOD, math.pi / 2),
        log(0.05, 0.4, (0.36, -0.06, 0.085), DARK_WOOD, math.pi / 2),
        box((0.14, 0.2, 0.1), (0.36, 0.26, 0), STONE),
    ]


def hut(accent):
    parts = []
    for x, y in ((-0.17, -0.17), (0.17, -0.17), (-0.17, 0.17), (0.17, 0.17)):
        parts.append(box((0.045, 0.045, 0.2), (x, y, 0), DARK_WOOD))
    parts += [
        box((0.5, 0.5, 0.04), (0, 0, 0.2), WOOD),
        box((0.38, 0.36, 0.24), (0, -0.04, 0.24), CREAM),
        gable(0.48, 0.48, 0.18, (0, -0.04, 0.48), accent),
        box((0.09, 0.02, 0.16), (0, 0.145, 0.24), DARK_WOOD),
        box((0.14, 0.34, 0.03), (0, 0.4, 0.2), WOOD),
        box((0.035, 0.035, 0.2), (-0.05, 0.54, 0), DARK_WOOD),
        box((0.035, 0.035, 0.2), (0.05, 0.54, 0), DARK_WOOD),
    ]
    return parts


def market(accent):
    parts = [box((0.86, 0.62, 0.05), (0, 0, 0), STONE)]
    for x, y in ((-0.38, -0.26), (0.38, -0.26), (-0.38, 0.26), (0.38, 0.26)):
        parts.append(box((0.04, 0.04, 0.34), (x, y, 0.05), DARK_WOOD))
    for stripe in range(6):
        color = accent if stripe % 2 == 0 else CREAM
        parts.append(box((0.145, 0.7, 0.05), (-0.3625 + stripe * 0.145, 0, 0.39), color))
    parts += [
        box((0.6, 0.16, 0.16), (0, -0.14, 0.05), WOOD),
        box((0.14, 0.14, 0.12), (-0.2, 0.14, 0.05), DARK_WOOD),
        box((0.12, 0.12, 0.1), (0.02, 0.16, 0.05), WOOD),
        box((0.1, 0.1, 0.06), (-0.18, -0.14, 0.21), accent),
        box((0.1, 0.1, 0.06), (0.14, -0.14, 0.21), LIGHT_LEAF),
    ]
    return parts


def tower(accent):
    return [
        cylinder(0.26, 0.24, 0.1, (0, 0, 0), DARK_STONE),
        cylinder(0.21, 0.14, 1.0, (0, 0, 0.1), CREAM),
        cylinder(0.2, 0.185, 0.16, (0, 0, 0.3), accent),
        cylinder(0.168, 0.153, 0.16, (0, 0, 0.72), accent),
        cylinder(0.2, 0.2, 0.04, (0, 0, 1.1), DARK_STONE),
        cylinder(0.1, 0.1, 0.14, (0, 0, 1.14), LAMP, 6),
        cylinder(0.15, 0.0, 0.16, (0, 0, 1.28), accent),
        box((0.09, 0.02, 0.16), (0, 0.205, 0.1), DARK_WOOD),
    ]


def tree_pine(_accent):
    return [
        cylinder(0.05, 0.04, 0.2, (0, 0, 0), WOOD, 5),
        cylinder(0.26, 0.0, 0.36, (0, 0, 0.16), LEAF, 6),
        cylinder(0.2, 0.0, 0.32, (0, 0, 0.38), LEAF, 6),
        cylinder(0.13, 0.0, 0.26, (0, 0, 0.58), LIGHT_LEAF, 6),
    ]


def tree_round(_accent):
    return [
        cylinder(0.05, 0.04, 0.26, (0, 0, 0), WOOD, 5),
        blob(0.22, (0, 0, 0.44), LIGHT_LEAF, (1.0, 1.0, 0.9)),
        blob(0.15, (0.11, 0.05, 0.6), LEAF),
    ]


def rock(_accent):
    return [
        blob(0.24, (0, 0, 0.1), STONE, (1.0, 0.85, 0.7)),
        blob(0.14, (0.2, 0.12, 0.05), DARK_STONE, (1.0, 0.9, 0.75)),
    ]


# Model file name, the function that builds it, its accent colour, and any
# separately moving parts. Buildings are named after the "shape" in the
# game's content file, and their accent matches the "color" there.
MODELS = [
    ("house", house, "#c8553d", None),
    ("well", well, "#6c8ea4", None),
    ("field", field, "#e0b84c", None),
    ("mill", mill, "#b5651d", mill_blades),
    ("shed", shed, "#8a5a3c", None),
    ("hut", hut, "#3d7ea6", None),
    ("market", market, "#d98c2b", None),
    ("tower", tower, "#d94f4f", None),
    ("tree_pine", tree_pine, "", None),
    ("tree_round", tree_round, "", None),
    ("rock", rock, "", None),
]


build_all(MODELS, output_directory(sys.argv))
