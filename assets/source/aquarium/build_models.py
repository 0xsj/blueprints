"""Builds the aquarium's low-poly models and exports them as glTF.

Run with Blender, not plain Python:

    blender --background --factory-startup \
        --python assets/source/aquarium/build_models.py -- OUTPUT_DIR

Creatures are centred on the origin, so they can turn about their middle, and
face Blender's +Y, which is the direction Godot's look_at points a node. Each
is built at the size it is shown grown up, from a 0.3 m guppy to a ray nearly
a metre across. Tank furniture stands on the ground at the origin. Anything
coloured TINT is recoloured by the game with the species' colour. This script
is the source of the art: change it and rerun to change a model.
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from lowpoly import *  # noqa: E402,F403  shapes and colours shared by every model script

# The game looks for this exact colour; see LookModels.TINT.
TINT = "#ff00ff"
INK = "#20262c"
WHITE = "#f7f4ec"
SUN = "#ffd27a"
CORAL = "#ef7f6d"
CORAL_DEEP = "#d9577a"
MOSS = "#2f6b4a"


def hull(points, color):
    """The smallest solid that holds every point."""
    data = bmesh.new()
    corners = [data.verts.new(point) for point in points]
    bmesh.ops.convex_hull(data, input=corners)
    bmesh.ops.recalc_face_normals(data, faces=data.faces)
    return finish(data, "hull", color, (0, 0, 0))


def fin(outline, thickness, color, across=0.0):
    """An upright plate along the body: `outline` is (y, z) points."""
    half = thickness / 2
    points = [(across - half, y, z) for y, z in outline]
    points += [(across + half, y, z) for y, z in outline]
    return hull(points, color)


def flipper(outline, thickness, color, height=0.0):
    """A level plate: `outline` is (x, y) points."""
    half = thickness / 2
    points = [(x, y, height - half) for x, y in outline]
    points += [(x, y, height + half) for x, y in outline]
    return hull(points, color)


def eyes(across, ahead, height, radius=0.016):
    return [
        blob(radius, (across, ahead, height), INK),
        blob(radius, (-across, ahead, height), INK),
    ]


def fish(_accent):
    """Any species without a model of its own."""
    return [
        blob(0.12, (0, 0, 0), TINT, (0.55, 1.25, 0.8)),
        fin([(-0.11, 0), (-0.27, 0.1), (-0.27, -0.1)], 0.02, SUN),
        fin([(0.02, 0.08), (-0.08, 0.15), (-0.09, 0.07)], 0.02, SUN),
    ] + eyes(0.05, 0.09, 0.02)


def guppy(_accent):
    return [
        blob(0.1, (0, 0, 0), TINT, (0.55, 1.2, 0.8)),
        # A wide, showy tail.
        fin([(-0.09, 0), (-0.26, 0.13), (-0.3, 0), (-0.26, -0.13)], 0.018, SUN),
        fin([(0.02, 0.07), (-0.07, 0.13), (-0.08, 0.06)], 0.018, SUN),
    ] + eyes(0.042, 0.075, 0.018, 0.014)


def clownfish(_accent):
    return [
        blob(0.13, (0, 0, 0), TINT, (0.6, 1.25, 0.85)),
        # Three white bands.
        box((0.15, 0.03, 0.2), (0, 0.075, -0.1), WHITE),
        box((0.165, 0.035, 0.225), (0, -0.01, -0.1125), WHITE),
        box((0.12, 0.03, 0.16), (0, -0.1, -0.08), WHITE),
        fin([(-0.13, 0), (-0.26, 0.09), (-0.28, 0), (-0.26, -0.09)], 0.022, TINT),
        fin([(-0.25, 0.1), (-0.29, 0), (-0.25, -0.1), (-0.27, 0)], 0.026, INK),
        fin([(0.05, 0.09), (-0.1, 0.16), (-0.1, 0.08)], 0.02, INK),
        flipper([(0.07, 0.03), (0.16, -0.04), (0.07, -0.05)], 0.015, INK, -0.03),
        flipper([(-0.07, 0.03), (-0.16, -0.04), (-0.07, -0.05)], 0.015, INK, -0.03),
    ] + eyes(0.062, 0.115, 0.03)


def angelfish(_accent):
    return [
        blob(0.15, (0, 0, 0), TINT, (0.32, 0.95, 1.1)),
        # Tall fins swept back above and below.
        fin([(0.02, 0.13), (-0.2, 0.36), (-0.1, 0.1)], 0.018, TINT),
        fin([(0.02, -0.13), (-0.2, -0.36), (-0.1, -0.1)], 0.018, TINT),
        fin([(-0.12, 0), (-0.27, 0.11), (-0.24, 0), (-0.27, -0.11)], 0.018, WHITE),
        box((0.1, 0.022, 0.3), (0, 0.04, -0.15), INK),
        box((0.085, 0.022, 0.27), (0, -0.06, -0.135), INK),
        # Two long feelers.
        fin([(0.05, -0.12), (0.0, -0.36), (0.03, -0.13)], 0.012, WHITE),
    ] + eyes(0.04, 0.1, 0.03)


def seahorse(_accent):
    parts = [
        # Belly, chest, neck and head, bottom to top.
        blob(0.09, (0, 0, -0.02), TINT, (0.75, 0.95, 1.2)),
        blob(0.07, (0, 0.01, 0.1), TINT, (0.75, 0.9, 1.1)),
        blob(0.05, (0, 0.0, 0.18), TINT),
        blob(0.065, (0, 0.03, 0.24), TINT, (0.8, 1.1, 0.9)),
        box((0.035, 0.11, 0.035), (0, 0.12, 0.205), TINT),
        fin([(-0.01, 0.3), (-0.07, 0.3), (-0.03, 0.24)], 0.02, SUN),
        fin([(-0.07, 0.1), (-0.14, 0.05), (-0.07, -0.02)], 0.016, SUN),
    ]
    # The tail curls forward and up.
    curl = [
        (0.0, -0.11, 0.065),
        (0.02, -0.19, 0.05),
        (0.07, -0.24, 0.04),
        (0.12, -0.22, 0.032),
        (0.13, -0.17, 0.026),
        (0.1, -0.15, 0.02),
    ]
    for ahead, height, radius in curl:
        parts.append(blob(radius, (0, ahead, height), TINT))
    return parts + eyes(0.045, 0.05, 0.255, 0.014)


def turtle(_accent):
    return [
        blob(0.27, (0, 0, 0.02), TINT, (0.95, 1.15, 0.42), 2),
        blob(0.22, (0, 0, 0.07), MOSS, (0.8, 1.0, 0.35)),
        blob(0.25, (0, 0, -0.02), CREAM, (0.9, 1.1, 0.25)),
        blob(0.085, (0, 0.36, 0.02), LIGHT_LEAF, (0.9, 1.2, 0.85)),
        # Long front flippers, short back ones.
        flipper([(0.18, 0.2), (0.5, 0.12), (0.46, 0.0), (0.2, 0.1)], 0.03, LIGHT_LEAF),
        flipper([(-0.18, 0.2), (-0.5, 0.12), (-0.46, 0.0), (-0.2, 0.1)], 0.03, LIGHT_LEAF),
        flipper([(0.14, -0.2), (0.3, -0.34), (0.18, -0.36), (0.1, -0.24)], 0.03, LIGHT_LEAF),
        flipper([(-0.14, -0.2), (-0.3, -0.34), (-0.18, -0.36), (-0.1, -0.24)], 0.03, LIGHT_LEAF),
        flipper([(0.03, -0.3), (0.0, -0.4), (-0.03, -0.3)], 0.025, LIGHT_LEAF),
    ] + eyes(0.06, 0.42, 0.045, 0.018)


def ray(_accent):
    body = [
        (0, 0.36, 0),
        (0.47, 0.02, 0),
        (-0.47, 0.02, 0),
        (0, -0.26, 0),
        (0, 0.06, 0.075),
        (0, 0.04, -0.035),
        (0.12, 0.2, 0.04),
        (-0.12, 0.2, 0.04),
    ]
    return [
        hull(body, TINT),
        hull([(0, 0.3, -0.01), (0.36, 0.03, -0.012), (-0.36, 0.03, -0.012), (0, -0.2, -0.01),
              (0, 0.04, -0.05)], WHITE),
        box((0.022, 0.5, 0.022), (0, -0.48, -0.005), TINT),
        fin([(-0.24, 0.02), (-0.34, 0.07), (-0.36, 0.02)], 0.014, TINT),
    ] + eyes(0.085, 0.2, 0.055, 0.02)


def octopus(_accent):
    parts = [
        blob(0.2, (0, -0.03, 0.14), TINT, (0.95, 1.05, 1.15), 2),
        blob(0.15, (0, 0.02, -0.02), TINT, (1.1, 1.1, 0.7)),
        blob(0.034, (0.075, 0.15, 0.06), WHITE),
        blob(0.034, (-0.075, 0.15, 0.06), WHITE),
    ] + eyes(0.08, 0.175, 0.06, 0.018)
    # Eight arms, each three shrinking beads trailing out and down.
    for arm in range(8):
        turn = math.tau * (arm + 0.5) / 8
        reach_x, reach_y = math.sin(turn), math.cos(turn)
        for reach, drop, radius in ((0.17, -0.1, 0.06), (0.27, -0.2, 0.046), (0.33, -0.31, 0.032)):
            parts.append(blob(radius, (reach_x * reach, reach_y * reach, drop), TINT))
    return parts


def plant(_accent):
    blades = [
        (0.0, 0.0, 0.62, 0.05, LEAF),
        (0.09, 0.03, 0.46, -0.08, LIGHT_LEAF),
        (-0.08, -0.02, 0.52, 0.1, LIGHT_LEAF),
        (0.02, -0.08, 0.36, -0.04, LEAF),
        (-0.03, 0.09, 0.3, 0.07, MOSS),
    ]
    parts = [blob(0.09, (0, 0, 0.02), DARK_STONE, (1.2, 1.2, 0.5))]
    for x, y, height, lean, color in blades:
        parts.append(
            hull(
                [
                    (x - 0.035, y, 0),
                    (x + 0.035, y, 0),
                    (x, y - 0.02, 0),
                    (x, y + 0.02, 0),
                    (x + lean - 0.03, y, height * 0.6),
                    (x + lean + 0.03, y, height * 0.6),
                    (x + lean * 1.8, y, height),
                ],
                color,
            )
        )
    return parts


def rock(_accent):
    return [
        blob(0.22, (0, 0, 0.1), STONE, (1.2, 1.0, 0.7)),
        blob(0.15, (0.2, 0.06, 0.07), DARK_STONE, (1.1, 1.0, 0.75)),
        blob(0.1, (-0.2, -0.05, 0.05), STONE, (1.0, 1.1, 0.8)),
        blob(0.07, (0.02, -0.12, 0.2), MOSS, (1.3, 1.0, 0.5)),
    ]


def coral(_accent):
    parts = [blob(0.13, (0, 0, 0.03), STONE, (1.3, 1.1, 0.5))]
    branches = [
        (0.0, 0.0, 0.42, 0.04),
        (0.1, 0.03, 0.3, 0.034),
        (-0.1, -0.02, 0.34, 0.034),
        (0.03, -0.09, 0.24, 0.03),
        (-0.04, 0.09, 0.2, 0.03),
    ]
    for index, (x, y, height, radius) in enumerate(branches):
        color = CORAL if index % 2 == 0 else CORAL_DEEP
        parts.append(cylinder(radius, radius * 0.7, height, (x, y, 0.03), color, 6))
        parts.append(blob(radius * 1.5, (x, y, height + 0.03), color))
    return parts


def arch(_accent):
    return [
        box((0.2, 0.26, 0.5), (-0.3, 0, 0), DARK_STONE),
        box((0.2, 0.26, 0.42), (0.3, 0, 0), DARK_STONE),
        box((0.86, 0.3, 0.16), (0, 0, 0.46), STONE, 0.05),
        blob(0.1, (0.34, 0, 0.64), MOSS, (1.3, 1.2, 0.5)),
        blob(0.12, (-0.44, 0.08, 0.06), STONE, (1.1, 1.0, 0.7)),
    ]


MODELS = [
    ("fish", fish, None, None),
    ("guppy", guppy, None, None),
    ("clownfish", clownfish, None, None),
    ("angelfish", angelfish, None, None),
    ("seahorse", seahorse, None, None),
    ("turtle", turtle, None, None),
    ("ray", ray, None, None),
    ("octopus", octopus, None, None),
    ("plant", plant, None, None),
    ("rock", rock, None, None),
    ("coral", coral, None, None),
    ("arch", arch, None, None),
]

if __name__ == "__main__":
    build_all(MODELS, output_directory(sys.argv))
