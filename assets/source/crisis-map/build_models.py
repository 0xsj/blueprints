"""Builds the crisis map's low-poly models and exports them as glTF.

Run with Blender, not plain Python:

    blender --background --factory-startup \
        --python assets/source/crisis-map/build_models.py -- OUTPUT_DIR

Each model decorates one hexagonal region and fits inside a circle of radius
0.75 m around the origin, standing on the ground. This script is the source
of the art: change it and rerun to change a model.
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from lowpoly import *  # noqa: E402,F403  shapes and colours shared by every model script

ROOF_RED = "#c8553d"
ROOF_BLUE = "#4f7fa6"
CROP = "#e0b84c"
BARN = "#a8432f"
CHAR = "#2f2a27"
ASH = "#4a4340"
TRUCK = "#d94f4f"
TYRE = "#2b2b2b"
GRASS = "#7fae52"


def small_house(at, roof, turn=0.0):
    x, y = at
    return [
        box((0.24, 0.2, 0.15), (x, y, 0), CREAM, turn),
        gable(0.3, 0.26, 0.12, (x, y, 0.15), roof, turn),
    ]


def pine(at, size=1.0):
    x, y = at
    return [
        cylinder(0.03 * size, 0.025 * size, 0.12 * size, (x, y, 0), WOOD, 5),
        cylinder(0.15 * size, 0.0, 0.24 * size, (x, y, 0.1 * size), LEAF, 6),
        cylinder(0.11 * size, 0.0, 0.2 * size, (x, y, 0.25 * size), LIGHT_LEAF, 6),
    ]


def town(_accent):
    parts = []
    parts += small_house((-0.3, 0.12), ROOF_RED, 0.3)
    parts += small_house((0.22, 0.28), ROOF_BLUE, -0.4)
    parts += small_house((0.05, -0.3), ROOF_RED, 1.2)
    parts += small_house((0.42, -0.12), ROOF_RED, 0.1)
    # A taller hall in the middle marks it as a town at a glance.
    parts += [
        box((0.2, 0.2, 0.3), (-0.02, 0.02, 0), CREAM),
        cylinder(0.16, 0.0, 0.2, (-0.02, 0.02, 0.3), ROOF_BLUE, 4),
    ]
    parts += pine((-0.45, -0.3), 0.8)
    return parts


def forest(_accent):
    parts = []
    spots = [(-0.35, 0.2, 1.3), (0.1, 0.38, 1.0), (0.4, 0.05, 1.4), (-0.1, -0.1, 1.6),
             (-0.42, -0.3, 1.0), (0.25, -0.38, 1.2), (0.0, 0.1, 0.9)]
    for x, y, size in spots:
        parts += pine((x, y), size)
    return parts


def grassland(_accent):
    parts = []
    for x, y, size in [(-0.3, 0.2, 0.09), (0.25, 0.3, 0.07), (0.1, -0.25, 0.1), (-0.35, -0.3, 0.06), (0.42, -0.1, 0.08)]:
        parts.append(blob(size, (x, y, size * 0.5), GRASS, (1.0, 1.0, 0.7)))
    parts += pine((0.32, 0.02), 0.7)
    return parts


def farmland(_accent):
    parts = []
    for row in range(4):
        parts.append(box((0.5, 0.07, 0.05), (-0.18, -0.3 + row * 0.13, 0), CROP, 0.25))
    parts += [
        box((0.26, 0.2, 0.18), (0.3, 0.25, 0), BARN, -0.3),
        gable(0.32, 0.26, 0.14, (0.3, 0.25, 0.18), DARK_WOOD, -0.3),
        cylinder(0.07, 0.07, 0.3, (0.08, 0.36, 0), STONE, 8),
        cylinder(0.08, 0.0, 0.08, (0.08, 0.36, 0.3), DARK_STONE, 8),
    ]
    return parts


def ridge(_accent):
    return [
        blob(0.3, (-0.1, 0.05, 0.12), STONE, (1.0, 0.85, 0.9)),
        blob(0.22, (0.28, -0.15, 0.08), DARK_STONE, (1.0, 0.9, 0.8)),
        blob(0.16, (0.15, 0.32, 0.05), STONE, (1.0, 1.0, 0.7)),
        blob(0.12, (-0.38, -0.28, 0.04), DARK_STONE, (1.0, 1.0, 0.7)),
    ]


def lake(_accent):
    # Reeds at the water's edge; the water itself is the region's tile.
    parts = []
    for x, y in [(-0.45, 0.2), (-0.4, 0.28), (0.42, -0.25), (0.36, -0.33), (0.1, 0.5)]:
        parts.append(box((0.025, 0.025, 0.16), (x, y, 0), LIGHT_LEAF))
        parts.append(box((0.04, 0.04, 0.05), (x, y, 0.16), DARK_WOOD))
    return parts


def burned(_accent):
    parts = []
    for x, y, height in [(-0.3, 0.2, 0.22), (0.12, 0.36, 0.16), (0.38, 0.02, 0.26), (-0.08, -0.12, 0.3),
                         (-0.4, -0.3, 0.14), (0.24, -0.36, 0.2)]:
        parts.append(cylinder(0.035, 0.02, height, (x, y, 0), CHAR, 5))
    parts.append(blob(0.14, (0.05, 0.05, 0.02), ASH, (1.0, 1.0, 0.3)))
    return parts


def crew(_accent):
    return [
        box((0.3, 0.14, 0.1), (0, 0, 0.04), TRUCK),
        box((0.1, 0.14, 0.08), (0.08, 0, 0.14), TRUCK),
        box((0.03, 0.12, 0.05), (0.14, 0, 0.15), GLASS),
        box((0.16, 0.1, 0.04), (-0.07, 0, 0.14), STONE),
        cylinder(0.04, 0.04, 0.16, (0.09, 0, -0.04), TYRE, 8),
        cylinder(0.04, 0.04, 0.16, (-0.09, 0, -0.04), TYRE, 8),
    ]


MODELS = [
    ("town", town, "", None),
    ("forest", forest, "", None),
    ("grassland", grassland, "", None),
    ("farmland", farmland, "", None),
    ("ridge", ridge, "", None),
    ("lake", lake, "", None),
    ("burned", burned, "", None),
    ("crew", crew, "", None),
]

build_all(MODELS, output_directory(sys.argv))
