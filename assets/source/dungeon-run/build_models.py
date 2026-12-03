"""Builds the dungeon run's low-poly models and exports them as glTF.

Run with Blender, not plain Python:

    blender --background --factory-startup \
        --python assets/source/dungeon-run/build_models.py -- OUTPUT_DIR

Every figure stands on the ground at the origin and faces Blender's +Y, which
is the direction Godot's look_at points a node. Heroes and ordinary enemies
are about 0.6 m tall and bosses about 1 m; the game draws them larger.
Anything coloured TINT is recoloured by the game with the hero's or enemy's
colour from the content. This script is the source of the art: change it and
rerun to change a model.
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from lowpoly import *  # noqa: E402,F403  shapes and colours shared by every model script

# The game looks for this exact colour; see LookModels.TINT.
TINT = "#ff00ff"
INK = "#20262c"
SKIN = "#f0c9a0"
IVORY = "#ece6d2"
STEEL = "#aeb6c0"
GOLD = "#e0b84c"
RED = "#c8553d"
FLAME = "#ff9a2e"
EMBER = "#ffd15c"
SHADOW = "#3a2f4a"


def hull(points, color):
    """The smallest solid that holds every point."""
    data = bmesh.new()
    corners = [data.verts.new(point) for point in points]
    bmesh.ops.convex_hull(data, input=corners)
    bmesh.ops.recalc_face_normals(data, faces=data.faces)
    return finish(data, "hull", color, (0, 0, 0))


def blade(at, length, color=STEEL, width=0.035):
    """A sword held upright with its grip at `at`."""
    x, y, z = at
    return [
        box((width, 0.012, length), (x, y, z), color),
        box((0.09, 0.02, 0.02), (x, y, z - 0.01), INK),
    ]


def bow(x, y, z):
    """A bow held upright in front, its grip at (x, y, z)."""
    return [
        hull([(x - 0.01, y, z - 0.17), (x + 0.01, y, z - 0.17), (x - 0.01, y + 0.07, z),
              (x + 0.01, y + 0.07, z), (x - 0.01, y, z + 0.17), (x + 0.01, y, z + 0.17),
              (x, y + 0.045, z)], WOOD),
        box((0.006, 0.006, 0.34), (x, y, z - 0.17), IVORY),
    ]


def figure(body=TINT, height=0.6, girth=1.0, head=SKIN, robe=False):
    """Legs, a body, arms and a head: what every two-legged model starts from."""
    h = height
    wide = 0.11 * girth * h / 0.6
    parts = []
    if robe:
        parts.append(cylinder(wide * 1.45, wide * 0.8, h * 0.68, (0, 0, 0), body, 8))
    else:
        parts.append(box((wide * 0.55, wide * 0.7, h * 0.3), (-wide * 0.5, 0, 0), INK))
        parts.append(box((wide * 0.55, wide * 0.7, h * 0.3), (wide * 0.5, 0, 0), INK))
        parts.append(cylinder(wide * 1.05, wide * 1.25, h * 0.4, (0, 0, h * 0.28), body, 8))
    parts.append(blob(h * 0.14, (0, 0.005, h * 0.8), head))
    for side in (-1, 1):
        parts.append(box((wide * 0.42, wide * 0.5, h * 0.3), (side * wide * 1.45, 0, h * 0.36), body))
    return parts


def eyes(height, ahead, apart=0.035, color=INK, size=0.014):
    return [blob(size, (apart, ahead, height), color), blob(size, (-apart, ahead, height), color)]


# Heroes.


def hero(_accent):
    return figure() + eyes(0.49, 0.075)


def warden(_accent):
    # A helmet, a tall shield and a sword.
    return (
        figure()
        + eyes(0.49, 0.075)
        + [
            cylinder(0.095, 0.06, 0.07, (0, 0, 0.52), STEEL, 8),
            box((0.02, 0.1, 0.05), (0, 0, 0.59), RED),
            box((0.2, 0.03, 0.3), (-0.13, 0.12, 0.12), DARK_STONE),
            box((0.1, 0.035, 0.16), (-0.13, 0.125, 0.19), TINT),
        ]
        + blade((0.18, 0.06, 0.26), 0.3)
    )


def templar(_accent):
    # A golden helm with a plume, a cape and a war hammer.
    return (
        figure()
        + eyes(0.49, 0.075)
        + [
            cylinder(0.095, 0.075, 0.08, (0, 0, 0.52), GOLD, 8),
            box((0.025, 0.12, 0.09), (0, -0.01, 0.59), IVORY),
            box((0.22, 0.02, 0.34), (0, -0.09, 0.14), IVORY),
            box((0.025, 0.025, 0.46), (0.18, 0.06, 0.1), WOOD),
            box((0.13, 0.08, 0.08), (0.18, 0.06, 0.52), STEEL),
        ]
    )


def mender(_accent):
    # A hooded robe and a staff topped with a light.
    return (
        figure(robe=True)
        + eyes(0.49, 0.075)
        + [
            blob(0.1, (0, -0.02, 0.5), TINT, (1.0, 1.0, 0.95)),
            box((0.022, 0.022, 0.66), (0.19, 0.05, 0), WOOD),
            blob(0.055, (0.19, 0.05, 0.7), LAMP),
            box((0.06, 0.02, 0.2), (0, 0.105, 0.14), IVORY),
        ]
    )


def blade_hero(_accent):
    # A headband and a sword in each hand.
    return (
        figure()
        + eyes(0.49, 0.075)
        + [box((0.18, 0.18, 0.03), (0, 0.005, 0.5), RED), box((0.03, 0.1, 0.03), (0.02, -0.12, 0.5), RED)]
        + blade((0.18, 0.08, 0.24), 0.26)
        + blade((-0.18, 0.08, 0.24), 0.26)
    )


def pyre(_accent):
    # A pointed hat, a robe and fire held in one hand.
    return (
        figure(robe=True)
        + eyes(0.49, 0.075)
        + [
            cylinder(0.14, 0.14, 0.015, (0, 0, 0.535), SHADOW, 10),
            cylinder(0.085, 0.0, 0.2, (0, 0, 0.55), SHADOW, 8),
            blob(0.06, (0.19, 0.09, 0.36), FLAME),
            blob(0.035, (0.19, 0.09, 0.43), EMBER),
        ]
    )


def ranger(_accent):
    # A hood, a quiver and a bow.
    return (
        figure()
        + eyes(0.49, 0.075)
        + [
            blob(0.1, (0, -0.02, 0.5), LEAF, (1.0, 1.0, 0.95)),
            box((0.07, 0.06, 0.22), (0.06, -0.1, 0.28), WOOD),
            box((0.012, 0.012, 0.08), (0.05, -0.1, 0.5), IVORY),
            box((0.012, 0.012, 0.08), (0.075, -0.1, 0.5), IVORY),
        ]
        + bow(-0.17, 0.1, 0.32)
    )


# Enemies.


def enemy(_accent):
    return figure(head=TINT) + eyes(0.49, 0.075, color=EMBER)


def rat(_accent):
    return [
        blob(0.12, (0, 0, 0.1), TINT, (0.75, 1.3, 0.75)),
        blob(0.07, (0, 0.17, 0.11), TINT, (0.9, 1.2, 0.9)),
        blob(0.03, (0.05, 0.14, 0.17), SKIN),
        blob(0.03, (-0.05, 0.14, 0.17), SKIN),
        box((0.02, 0.22, 0.02), (0, -0.25, 0.06), SKIN),
    ] + eyes(0.13, 0.22, 0.03, RED, 0.012)


def skeleton(_accent):
    return (
        figure(girth=0.7, head=TINT)
        + eyes(0.49, 0.075, 0.035, INK, 0.02)
        + [box((0.2, 0.03, 0.03), (0, 0.06, 0.34), INK), box((0.2, 0.03, 0.03), (0, 0.06, 0.27), INK)]
        + blade((0.14, 0.08, 0.24), 0.24, DARK_STONE)
    )


def archer(_accent):
    return (
        figure(girth=0.7, head=TINT)
        + eyes(0.49, 0.075, 0.035, INK, 0.02)
        + [box((0.2, 0.03, 0.03), (0, 0.06, 0.3), INK), box((0.19, 0.19, 0.025), (0, 0, 0.53), DARK_WOOD)]
        + bow(-0.15, 0.1, 0.32)
    )


def cultist(_accent):
    return figure(robe=True, head=INK) + eyes(0.48, 0.08, 0.03, EMBER) + [
        blob(0.105, (0, -0.02, 0.5), TINT, (1.0, 1.0, 1.0)),
        box((0.11, 0.03, 0.14), (0, 0.13, 0.22), DARK_WOOD),
        box((0.09, 0.035, 0.03), (0, 0.13, 0.28), GOLD),
    ]


def brute(_accent):
    return figure(girth=1.7, height=0.72) + eyes(0.59, 0.09, 0.04, INK, 0.016) + [
        box((0.3, 0.2, 0.05), (0, 0, 0.34), DARK_WOOD),
        box((0.05, 0.05, 0.34), (0.33, 0.08, 0.1), WOOD),
        blob(0.1, (0.33, 0.08, 0.5), DARK_STONE, (1.0, 1.0, 1.2)),
    ]


def imp(_accent):
    return [
        blob(0.12, (0, 0, 0.22), TINT, (0.9, 0.9, 1.1)),
        blob(0.09, (0, 0.03, 0.4), TINT),
        cylinder(0.02, 0.0, 0.08, (0.05, 0.02, 0.46), INK, 5),
        cylinder(0.02, 0.0, 0.08, (-0.05, 0.02, 0.46), INK, 5),
        hull([(0.08, -0.06, 0.3), (0.3, -0.1, 0.42), (0.24, -0.1, 0.2), (0.08, -0.08, 0.22)], SHADOW),
        hull([(-0.08, -0.06, 0.3), (-0.3, -0.1, 0.42), (-0.24, -0.1, 0.2), (-0.08, -0.08, 0.22)], SHADOW),
        box((0.04, 0.05, 0.12), (0.05, 0, 0), TINT),
        box((0.04, 0.05, 0.12), (-0.05, 0, 0), TINT),
    ] + eyes(0.41, 0.11, 0.035, EMBER, 0.018)


def smith(_accent):
    return figure(girth=1.3, body=DARK_WOOD) + eyes(0.49, 0.075) + [
        box((0.2, 0.03, 0.3), (0, 0.105, 0.14), TINT),
        box((0.03, 0.03, 0.3), (0.21, 0.07, 0.16), WOOD),
        box((0.12, 0.07, 0.07), (0.21, 0.07, 0.44), STEEL),
        box((0.19, 0.19, 0.03), (0, 0.005, 0.51), INK),
    ]


def golem(_accent):
    return [
        box((0.14, 0.16, 0.2), (-0.12, 0, 0), TINT),
        box((0.14, 0.16, 0.2), (0.12, 0, 0), TINT),
        box((0.44, 0.3, 0.34), (0, 0, 0.2), TINT, 0.05),
        box((0.2, 0.2, 0.16), (0, 0.02, 0.54), TINT, -0.08),
        box((0.14, 0.18, 0.34), (-0.33, 0, 0.16), DARK_STONE),
        box((0.14, 0.18, 0.34), (0.33, 0, 0.16), DARK_STONE),
        box((0.2, 0.04, 0.1), (0, 0.15, 0.3), FLAME),
    ] + eyes(0.62, 0.125, 0.045, EMBER, 0.022)


# Bosses.


def bone_warden(_accent):
    # A giant skeleton with a horned helm and a slab of a shield.
    return (
        figure(girth=0.9, height=1.0, head=TINT)
        + eyes(0.81, 0.125, 0.055, INK, 0.032)
        + [
            cylinder(0.16, 0.12, 0.1, (0, 0, 0.88), DARK_STONE, 8),
            cylinder(0.035, 0.0, 0.2, (0.15, 0, 0.9), IVORY, 5),
            cylinder(0.035, 0.0, 0.2, (-0.15, 0, 0.9), IVORY, 5),
            box((0.34, 0.04, 0.5), (-0.24, 0.18, 0.2), DARK_STONE),
            box((0.18, 0.05, 0.26), (-0.24, 0.185, 0.32), TINT),
            box((0.3, 0.04, 0.04), (0, 0.1, 0.56), INK),
            box((0.3, 0.04, 0.04), (0, 0.1, 0.46), INK),
        ]
        + blade((0.3, 0.12, 0.4), 0.5, DARK_STONE, 0.06)
    )


def high_cultist(_accent):
    # A tall robe, a crown and a staff with a dark flame.
    return figure(robe=True, height=1.0, head=INK) + eyes(0.8, 0.13, 0.05, EMBER, 0.024) + [
        blob(0.175, (0, -0.03, 0.83), TINT),
        cylinder(0.13, 0.15, 0.06, (0, -0.03, 0.97), GOLD, 6),
        box((0.035, 0.035, 1.1), (0.34, 0.08, 0), DARK_WOOD),
        blob(0.09, (0.34, 0.08, 1.16), "#b04fd0"),
        blob(0.05, (0.34, 0.08, 1.27), EMBER),
        box((0.1, 0.03, 0.5), (0, 0.19, 0.12), GOLD),
    ]


def crypt_lord(_accent):
    # An armoured giant with a crown and a scythe.
    return figure(girth=1.4, height=1.05) + eyes(0.85, 0.135, 0.055, EMBER, 0.026) + [
        blob(0.16, (0, 0.0, 0.84), DARK_STONE, (1.0, 1.0, 1.05)),
        cylinder(0.13, 0.16, 0.08, (0, 0, 0.98), GOLD, 5),
        box((0.6, 0.26, 0.1), (0, 0, 0.66), DARK_STONE),
        box((0.36, 0.03, 0.56), (0, -0.16, 0.18), SHADOW),
        box((0.04, 0.04, 1.2), (0.42, 0.1, 0), DARK_WOOD),
        hull([(0.42, 0.08, 1.2), (0.42, 0.12, 1.2), (0.42, 0.08, 1.08), (0.05, 0.1, 1.02),
              (0.42, 0.12, 1.08)], STEEL),
    ]


def forge_master(_accent):
    # A huge smith in a mask with a hammer as tall as a hero.
    return figure(girth=1.6, height=1.0, body=DARK_WOOD) + eyes(0.81, 0.135, 0.055, EMBER, 0.026) + [
        box((0.22, 0.04, 0.2), (0, 0.125, 0.7), STEEL),
        box((0.36, 0.04, 0.5), (0, 0.19, 0.2), TINT),
        box((0.05, 0.05, 0.8), (0.42, 0.1, 0.1), WOOD),
        box((0.3, 0.18, 0.18), (0.42, 0.1, 0.86), STEEL),
        box((0.3, 0.19, 0.04), (0.42, 0.1, 0.93), FLAME),
    ]


def crucible(_accent):
    # A walking cauldron brimming with molten metal.
    return [
        box((0.16, 0.18, 0.2), (-0.2, 0, 0), DARK_STONE),
        box((0.16, 0.18, 0.2), (0.2, 0, 0), DARK_STONE),
        cylinder(0.3, 0.42, 0.5, (0, 0, 0.18), TINT, 8),
        cylinder(0.44, 0.44, 0.06, (0, 0, 0.66), DARK_STONE, 8),
        cylinder(0.37, 0.37, 0.03, (0, 0, 0.71), FLAME, 8),
        blob(0.1, (0.1, 0.05, 0.74), EMBER, (1.0, 1.0, 0.6)),
        box((0.14, 0.16, 0.4), (-0.52, 0, 0.24), DARK_STONE),
        box((0.14, 0.16, 0.4), (0.52, 0, 0.24), DARK_STONE),
        box((0.12, 0.04, 0.05), (0.13, 0.36, 0.5), EMBER),
        box((0.12, 0.04, 0.05), (-0.13, 0.36, 0.5), EMBER),
        box((0.24, 0.04, 0.04), (0, 0.39, 0.36), FLAME),
    ]


# Scenery.


def pillar(_accent):
    return [
        box((0.5, 0.5, 0.16), (0, 0, 0), DARK_STONE),
        cylinder(0.18, 0.16, 1.5, (0, 0, 0.16), STONE, 8),
        box((0.46, 0.46, 0.14), (0, 0, 1.66), DARK_STONE),
    ]


def torch(_accent):
    return [
        cylinder(0.1, 0.07, 0.08, (0, 0, 0), DARK_STONE, 6),
        cylinder(0.03, 0.03, 0.9, (0, 0, 0.08), DARK_WOOD, 5),
        cylinder(0.06, 0.09, 0.1, (0, 0, 0.98), INK, 6),
        blob(0.09, (0, 0, 1.14), FLAME, (0.9, 0.9, 1.3)),
        blob(0.05, (0, 0, 1.22), EMBER, (0.9, 0.9, 1.3)),
    ]


def rubble(_accent):
    return [
        blob(0.2, (0, 0, 0.08), STONE, (1.2, 1.0, 0.6)),
        blob(0.13, (0.22, 0.08, 0.06), DARK_STONE, (1.0, 1.1, 0.7)),
        blob(0.09, (-0.2, -0.06, 0.05), STONE, (1.1, 1.0, 0.8)),
        box((0.22, 0.14, 0.1), (0.05, -0.2, 0), DARK_STONE, 0.5),
    ]


def gate(_accent):
    # The way on: two posts, a lintel and a dark doorway.
    return [
        box((0.4, 0.4, 2.0), (-0.9, 0, 0), DARK_STONE),
        box((0.4, 0.4, 2.0), (0.9, 0, 0), DARK_STONE),
        box((2.4, 0.5, 0.4), (0, 0, 2.0), STONE),
        box((1.4, 0.1, 2.0), (0, 0.05, 0), INK),
        box((0.3, 0.52, 0.3), (0, 0, 2.05), GOLD),
    ]


MODELS = [
    ("hero", hero, None, None),
    ("warden", warden, None, None),
    ("templar", templar, None, None),
    ("mender", mender, None, None),
    ("blade", blade_hero, None, None),
    ("pyre", pyre, None, None),
    ("ranger", ranger, None, None),
    ("enemy", enemy, None, None),
    ("rat", rat, None, None),
    ("skeleton", skeleton, None, None),
    ("archer", archer, None, None),
    ("cultist", cultist, None, None),
    ("brute", brute, None, None),
    ("imp", imp, None, None),
    ("smith", smith, None, None),
    ("golem", golem, None, None),
    ("bone_warden", bone_warden, None, None),
    ("high_cultist", high_cultist, None, None),
    ("crypt_lord", crypt_lord, None, None),
    ("forge_master", forge_master, None, None),
    ("crucible", crucible, None, None),
    ("pillar", pillar, None, None),
    ("torch", torch, None, None),
    ("rubble", rubble, None, None),
    ("gate", gate, None, None),
]

if __name__ == "__main__":
    build_all(MODELS, output_directory(sys.argv))
