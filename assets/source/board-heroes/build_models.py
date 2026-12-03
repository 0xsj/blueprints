"""Builds the board game's low-poly models and exports them as glTF.

Run with Blender, not plain Python:

    blender --background --factory-startup \
        --python assets/source/board-heroes/build_models.py -- OUTPUT_DIR

Buildings and space markers fit inside a 0.45 m square, pieces inside a
0.3 m circle, all standing on the ground at the origin. The die is centred
on the origin so it can tumble. Anything coloured TINT is recoloured by the
game: a building's roof takes its owner's colour and a piece's body takes its
player's. This script is the source of the art: change it and rerun to change
a model.
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from lowpoly import *  # noqa: E402,F403  shapes and colours shared by every model script

# The game looks for this exact colour; see LookModels.TINT.
TINT = "#ff00ff"
INK = "#2b2b2b"
IVORY = "#f7f1e3"
GOLD = "#e0b84c"
RED = "#c8553d"
SKIN = "#f0c9a0"


def stake(_accent):
    return [
        cylinder(0.018, 0.018, 0.34, (0, 0, 0), DARK_WOOD, 5),
        box((0.16, 0.02, 0.1), (0.09, 0, 0.23), TINT),
        cylinder(0.05, 0.06, 0.03, (0, 0, 0), STONE, 6),
    ]


def building_1(_accent):
    return [
        box((0.3, 0.26, 0.17), (0, 0, 0), CREAM),
        gable(0.36, 0.32, 0.14, (0, 0, 0.17), TINT),
        box((0.06, 0.02, 0.1), (0, -0.13, 0), DARK_WOOD),
        box((0.05, 0.05, 0.12), (0.09, 0.05, 0.2), DARK_STONE),
    ]


def building_2(_accent):
    return [
        box((0.34, 0.28, 0.3), (0, 0, 0), CREAM),
        gable(0.4, 0.34, 0.16, (0, 0, 0.3), TINT),
        box((0.07, 0.02, 0.11), (-0.07, -0.14, 0), DARK_WOOD),
        box((0.07, 0.02, 0.07), (0.08, -0.14, 0.06), GLASS),
        box((0.07, 0.02, 0.07), (-0.08, -0.14, 0.18), GLASS),
        box((0.07, 0.02, 0.07), (0.08, -0.14, 0.18), GLASS),
        box((0.06, 0.06, 0.14), (0.1, 0.06, 0.34), DARK_STONE),
    ]


def building_3(_accent):
    return [
        box((0.4, 0.3, 0.26), (0, 0, 0), CREAM),
        gable(0.44, 0.36, 0.12, (0, 0, 0.26), TINT),
        box((0.18, 0.18, 0.52), (-0.08, 0.02, 0), IVORY),
        cylinder(0.16, 0.0, 0.2, (-0.08, 0.02, 0.52), TINT, 4),
        box((0.08, 0.02, 0.12), (0.08, -0.15, 0), DARK_WOOD),
        box((0.06, 0.02, 0.07), (-0.08, -0.08, 0.36), GLASS),
        box((0.06, 0.02, 0.07), (0.1, -0.15, 0.15), GLASS),
        cylinder(0.012, 0.012, 0.12, (-0.08, 0.02, 0.7), DARK_WOOD, 4),
    ]


def pawn():
    """The body and head every piece shares."""
    return [
        cylinder(0.12, 0.13, 0.04, (0, 0, 0), INK, 10),
        cylinder(0.11, 0.05, 0.24, (0, 0, 0.04), TINT, 10),
        blob(0.075, (0, 0, 0.33), SKIN),
    ]


def piece(_accent):
    return pawn()


def piece_merchant(_accent):
    # A wide-brimmed hat and a purse.
    return pawn() + [
        cylinder(0.13, 0.13, 0.015, (0, 0, 0.38), DARK_WOOD, 10),
        cylinder(0.07, 0.05, 0.07, (0, 0, 0.395), DARK_WOOD, 8),
        blob(0.045, (0.1, -0.05, 0.13), GOLD),
    ]


def piece_courier(_accent):
    # A cap with a peak and a satchel on the back.
    return pawn() + [
        cylinder(0.078, 0.06, 0.05, (0, 0, 0.375), RED, 8),
        box((0.1, 0.07, 0.015), (0, -0.09, 0.375), RED),
        box((0.12, 0.06, 0.1), (0, 0.09, 0.1), WOOD),
    ]


def piece_landlord(_accent):
    # A top hat.
    return pawn() + [
        cylinder(0.11, 0.11, 0.015, (0, 0, 0.385), INK, 10),
        cylinder(0.07, 0.075, 0.13, (0, 0, 0.4), INK, 10),
        cylinder(0.072, 0.077, 0.025, (0, 0, 0.41), RED, 10),
    ]


def piece_guardian(_accent):
    # A helmet and a shield.
    return pawn() + [
        cylinder(0.082, 0.03, 0.08, (0, 0, 0.36), STONE, 8),
        box((0.02, 0.02, 0.06), (0, 0, 0.43), RED),
        box((0.14, 0.025, 0.17), (0, -0.115, 0.08), DARK_STONE),
        box((0.08, 0.03, 0.1), (0, -0.12, 0.115), GOLD),
    ]


def space_start(_accent):
    # A town gate: two towers and an arch.
    return [
        box((0.1, 0.1, 0.3), (-0.15, 0, 0), STONE),
        box((0.1, 0.1, 0.3), (0.15, 0, 0), STONE),
        cylinder(0.08, 0.0, 0.1, (-0.15, 0, 0.3), RED, 4),
        cylinder(0.08, 0.0, 0.1, (0.15, 0, 0.3), RED, 4),
        box((0.22, 0.08, 0.08), (0, 0, 0.2), DARK_STONE),
    ]


def space_event(_accent):
    # A notice board.
    return [
        box((0.03, 0.03, 0.3), (-0.13, 0, 0), DARK_WOOD),
        box((0.03, 0.03, 0.3), (0.13, 0, 0), DARK_WOOD),
        box((0.3, 0.03, 0.18), (0, 0, 0.1), WOOD),
        box((0.09, 0.035, 0.11), (-0.07, -0.003, 0.14), IVORY),
        box((0.08, 0.035, 0.08), (0.07, -0.003, 0.16), GOLD),
        gable(0.36, 0.1, 0.05, (0, 0, 0.3), DARK_WOOD),
    ]


def space_rest(_accent):
    # A fountain.
    return [
        cylinder(0.2, 0.18, 0.07, (0, 0, 0), STONE, 10),
        cylinder(0.16, 0.16, 0.02, (0, 0, 0.06), WATER, 10),
        cylinder(0.035, 0.03, 0.18, (0, 0, 0.06), DARK_STONE, 6),
        cylinder(0.08, 0.04, 0.03, (0, 0, 0.24), STONE, 8),
        blob(0.035, (0, 0, 0.29), GLASS),
    ]


def space_tax(_accent):
    # A toll booth with a striped barrier.
    return [
        box((0.18, 0.18, 0.22), (-0.12, 0, 0), CREAM),
        cylinder(0.15, 0.0, 0.1, (-0.12, 0, 0.22), DARK_STONE, 4),
        box((0.07, 0.02, 0.08), (-0.12, -0.09, 0.09), GLASS),
        box((0.03, 0.03, 0.14), (0.02, -0.06, 0), DARK_WOOD),
        box((0.1, 0.03, 0.03), (0.07, -0.06, 0.12), RED),
        box((0.1, 0.03, 0.03), (0.17, -0.06, 0.12), IVORY),
    ]


def tree(_accent):
    return [
        cylinder(0.04, 0.03, 0.18, (0, 0, 0), WOOD, 5),
        blob(0.19, (0, 0, 0.32), LEAF, (1.0, 1.0, 0.9)),
        blob(0.13, (0.09, 0.05, 0.44), LIGHT_LEAF),
    ]


PIPS = {
    1: [(0, 0)],
    2: [(-1, -1), (1, 1)],
    3: [(-1, -1), (0, 0), (1, 1)],
    4: [(-1, -1), (-1, 1), (1, -1), (1, 1)],
    5: [(-1, -1), (-1, 1), (0, 0), (1, -1), (1, 1)],
    6: [(-1, -1), (-1, 0), (-1, 1), (1, -1), (1, 0), (1, 1)],
}
# Where each face points. BoardView.DIE_TURNS turns each one upward and must
# agree with this: 1 up, 6 down, 2 and 5 along x, 3 and 4 along y.
FACES = {1: (2, 1), 6: (2, -1), 2: (0, 1), 5: (0, -1), 3: (1, 1), 4: (1, -1)}


def die(_accent):
    half, spread, dot, depth = 0.15, 0.08, 0.055, 0.012
    parts = [box((half * 2, half * 2, half * 2), (0, 0, -half), IVORY)]
    for value, (axis, sign) in FACES.items():
        others = [index for index in range(3) if index != axis]
        for u, v in PIPS[value]:
            centre = [0.0, 0.0, 0.0]
            centre[axis] = sign * half
            centre[others[0]] = u * spread
            centre[others[1]] = v * spread
            size = [dot, dot, dot]
            size[axis] = depth
            # box() stands on its `at`, so step down by half its height.
            parts.append(box(size, (centre[0], centre[1], centre[2] - size[2] / 2), INK))
    return parts


MODELS = [
    ("stake", stake, "", None),
    ("building_1", building_1, "", None),
    ("building_2", building_2, "", None),
    ("building_3", building_3, "", None),
    ("piece", piece, "", None),
    ("piece_merchant", piece_merchant, "", None),
    ("piece_courier", piece_courier, "", None),
    ("piece_landlord", piece_landlord, "", None),
    ("piece_guardian", piece_guardian, "", None),
    ("space_start", space_start, "", None),
    ("space_event", space_event, "", None),
    ("space_rest", space_rest, "", None),
    ("space_tax", space_tax, "", None),
    ("tree", tree, "", None),
    ("die", die, "", None),
]

build_all(MODELS, output_directory(sys.argv))
