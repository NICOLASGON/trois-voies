"""Druide, héros de « Trois Voies » (forme humaine) : un vieux gardien des bois, coiffé de ramures.

Construit le modèle entièrement par script, sur le squelette des personnages KayKit de taille normale
(« Rig_Medium », repris du Mage) ; le jeu lui prête les animations du Mage :

    blender -b --python build_druid.py -- [--out DOSSIER] [--render] [--no-export]

Fichiers produits (par défaut à côté du script) : Druid.blend, Druid.glb, druid_texture.png, renders/.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from mathutils import Vector

import druid_common as C
from druid_common import D, HERE, leaf, sweep
from build_demon import add, spike
import build_sniper as S
from build_sniper import _ramp, ball, box, loft, skin_arm, skin_foot, skin_leg, skin_torso, tube

PALETTE = [
    ("SKIN", (0.98, 0.78, 0.60), (0.86, 0.60, 0.44)),
    ("ROBE", (0.36, 0.56, 0.30), (0.17, 0.33, 0.21)),        # bure vert mousse
    ("ROBE_DARK", (0.24, 0.40, 0.25), (0.12, 0.24, 0.17)),   # capuche, manches
    ("TRIM", (0.95, 0.78, 0.42), (0.76, 0.52, 0.24)),        # galon doré
    ("FUR", (0.56, 0.38, 0.25), (0.34, 0.21, 0.15)),         # fourrure d'ours sur les épaules
    ("BEARD", (0.97, 0.94, 0.86), (0.78, 0.72, 0.62)),
    ("LEATHER", (0.50, 0.32, 0.20), (0.30, 0.18, 0.12)),
    ("WOOD", (0.62, 0.43, 0.27), (0.38, 0.24, 0.16)),
    ("ANTLER", (0.80, 0.62, 0.42), (0.98, 0.90, 0.72)),      # base sombre, pointe claire
    ("LEAF", (0.62, 0.86, 0.32), (0.34, 0.62, 0.22)),
    ("LEAF_DARK", (0.38, 0.66, 0.28), (0.20, 0.42, 0.20)),
    ("DARK", (0.16, 0.13, 0.12), (0.10, 0.08, 0.08)),
    ("WHITE", (1.00, 1.00, 0.98), (0.92, 0.95, 0.96)),
    ("CRYSTAL", (0.72, 1.00, 0.55), (0.25, 0.85, 0.40)),
]
C.setup("Druid", PALETTE, ("CRYSTAL",))


def skin_robe(co):
    """Bas de la robe : suit surtout le bassin, un peu la jambe du même côté."""
    w = skin_torso(co)
    leg = _ramp(0.50 - co.z, 0.0, 0.30) * 0.60
    side = _ramp(co.x, -0.14, 0.14)
    out = {k: v * (1.0 - leg) for k, v in w.items()}
    out["upperleg.l"] = leg * side
    out["upperleg.r"] = leg * (1.0 - side)
    return out


def build_body():
    B = "Body"
    add(loft([{"t": 0.17, "r": (0.43, 0.38)}, {"t": 0.32, "r": (0.40, 0.355)}, {"t": 0.52, "r": (0.365, 0.32)},
              {"t": 0.74, "r": (0.36, 0.315)}, {"t": 0.96, "r": (0.345, 0.30)}, {"t": 1.12, "r": (0.29, 0.25)},
              {"t": 1.24, "r": (0.19, 0.18)}], segs=18), B, "ROBE", skin_robe)
    add(loft([{"t": 0.15, "r": (0.445, 0.395)}, {"t": 0.225, "r": (0.435, 0.385)}], segs=18), B, "TRIM", skin_robe, bevel=0.012)
    # Étole sur le devant, brodée d'une feuille.
    add(sweep([(0, -0.325, 0.92), (0, -0.345, 0.62), (0, -0.40, 0.26)], [0.12, 0.13, 0.15], n=6, segs=8, flat=0.18),
        B, "ROBE_DARK", skin_robe)
    add(leaf((0, -0.405, 0.28), (0, -0.40, 0.42), (0, -0.375, 0.56), 0.07, 0.35), B, "LEAF", skin_robe)
    # Ceinture de corde, boucle de bois, bourse d'herbes.
    add(loft([{"t": 0.61, "r": (0.385, 0.34)}, {"t": 0.69, "r": (0.385, 0.34)}], segs=18), B, "LEATHER", "hips", bevel=0.02)
    add(tube((0, -0.32, 0.65), (0, -0.385, 0.65), 0.075, segs=10), B, "TRIM", "hips", bevel=0.015)
    add(ball((0.30, -0.24, 0.55), (0.095, 0.075, 0.11)), B, "LEATHER", "hips")
    add(leaf((0.30, -0.26, 0.62), (0.34, -0.32, 0.67), (0.40, -0.34, 0.73), 0.05), B, "LEAF", "hips")
    # Fourrure d'ours sur les épaules : bourrelet, puis mèches qui retombent.
    add(loft([{"t": 1.02, "r": (0.40, 0.345)}, {"t": 1.13, "r": (0.41, 0.36)}, {"t": 1.25, "r": (0.30, 0.28)}], segs=16, cap1=0.03),
        B, "FUR", "chest")
    n = 13
    for k in range(n):
        a = 2 * math.pi * (k + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        drop = 0.30 if s > 0.2 else 0.22
        add(spike((0.33 * c, 0.29 * s, 1.14), (0.49 * c, 0.44 * s, 1.14 - drop), 0.105, (0.05 * c, 0.05 * s, 0.02)), B, "FUR", "chest")
    # Cape de feuilles dans le dos, en trois rangs : lisible depuis la caméra du jeu.
    for row, (z, y, r, w) in enumerate(((0.98, 0.33, 0.30, 0.13), (0.76, 0.37, 0.27, 0.14), (0.54, 0.39, 0.25, 0.14))):
        m = 5 - row % 2
        for k in range(m):
            x = (k - (m - 1) / 2) * 0.155
            yy = y - 0.35 * x * x
            add(leaf((x, yy - 0.03, z + 0.12), (x * 1.1, yy + 0.07, z - 0.05), (x * 1.2, yy + 0.05, z - r), w * 0.72, 0.3),
                B, "LEAF" if (k + row) % 2 else "LEAF_DARK", "chest" if row == 0 else ("spine" if row == 1 else "hips"))
    # Broche de feuille.
    add(ball((0, -0.36, 1.10), (0.07, 0.05, 0.07)), B, "TRIM", "chest")
    add(ball((0, -0.395, 1.10), (0.042, 0.035, 0.042)), B, "CRYSTAL", "chest")


def build_head():
    H = "Head"
    add(ball((0, 0.0, 1.66), (0.42, 0.40, 0.42), detail=3), H, "SKIN", "head")
    add(ball((0, -0.425, 1.62), (0.075, 0.085, 0.07)), H, "SKIN", "head")
    add(ball((0.155, -0.365, 1.71), (0.045, 0.035, 0.068)), H, "DARK", "head", pair=True)
    add(ball((0.168, -0.392, 1.735), (0.014, 0.012, 0.018)), H, "WHITE", "head", pair=True)
    add(sweep([(0.06, -0.405, 1.81), (0.16, -0.405, 1.855), (0.29, -0.33, 1.83)], [0.03, 0.045, 0.012], n=6, segs=6),
        H, "BEARD", "head", pair=True)
    # Barbe en trois pans et moustache.
    add(ball((0, -0.24, 1.44), (0.32, 0.22, 0.20)), H, "BEARD", "head")
    add(sweep([(0, -0.33, 1.50), (0, -0.44, 1.24), (0, -0.42, 0.98), (0, -0.40, 0.80)], [0.15, 0.17, 0.11, 0.0], n=8, segs=10, flat=0.6),
        H, "BEARD", "head")
    add(sweep([(0.16, -0.29, 1.50), (0.20, -0.36, 1.27), (0.15, -0.38, 1.04)], [0.11, 0.105, 0.0], n=7, segs=8, flat=0.65),
        H, "BEARD", "head", pair=True)
    add(sweep([(0.01, -0.435, 1.555), (0.13, -0.44, 1.53), (0.26, -0.37, 1.44)], [0.045, 0.055, 0.0], n=6, segs=8), H, "BEARD", "head", pair=True)
    # Capuche, ouverte sur le visage (même construction que celle du Sniper), bordée d'un galon.
    c = (0.0, 1.66)
    rings = [{"t": 0.56, "c": (0, 1.80), "r": (0.09, 0.10, 0.10)},
             {"t": 0.48, "c": (0, 1.73), "r": (0.30, 0.32, 0.34)},
             {"t": 0.28, "c": (0, 1.69), "r": (0.45, 0.46, 0.44)},
             {"t": 0.02, "c": c, "r": (0.50, 0.53, 0.46)},
             {"t": -0.20, "c": c, "r": (0.495, 0.53, 0.46)}]
    inner = [{"t": -0.20, "c": c, "r": (0.42, 0.45, 0.41)}, {"t": 0.02, "c": c, "r": (0.42, 0.44, 0.41)}]
    add(loft(rings + inner, axis="y", segs=18, cap0=0.03, cap1=None), H, "ROBE_DARK", "head", sharp=60)
    rim = []
    for k in range(15):
        a = math.radians(-32 + 244 * k / 14)
        rim.append((0.46 * math.cos(a), -0.205, 1.66 + (0.495 if math.sin(a) > 0 else 0.43) * math.sin(a)))
    add(sweep(rim, [0.045, 0.05, 0.045], n=30, segs=6), H, "TRIM", "head")
    # Ramures de cerf.
    main = [(0.20, 0.0, 2.08), (0.40, 0.05, 2.34), (0.68, 0.06, 2.50), (0.76, 0.0, 2.88)]
    add(sweep(main, [0.080, 0.068, 0.056, 0.0], n=12, segs=8), H, "ANTLER", "head", pair=True)
    for a, b, r in (((0.36, 0.05, 2.28), (0.32, -0.12, 2.62), 0.055), ((0.52, 0.06, 2.42), (0.50, 0.04, 2.78), 0.052),
                    ((0.68, 0.06, 2.50), (0.96, 0.02, 2.66), 0.050)):
        add(spike(a, b, r, (0.03, 0, -0.02)), H, "ANTLER", "head", pair=True)
    # Couronne de feuilles au pied des ramures.
    for k in range(9):
        a = math.radians(-20 + 220 * k / 8)
        x, z = 0.40 * math.cos(a), 1.70 + 0.44 * math.sin(a)
        out = Vector((math.cos(a), 0, math.sin(a)))
        p = Vector((x, -0.13, z)) + out * 0.02
        add(leaf(p, p + out * 0.11 + Vector((0, 0.05, 0.02)), p + out * 0.22 + Vector((0, 0.15, 0.03)), 0.075, 0.35), H, "LEAF" if k % 2 else "LEAF_DARK", "head")


def build_limbs():
    A, L, az = "Arm%", "Leg%", 1.107
    c = (0.0, az)
    # Manches évasées, bracelets, mains.
    add(loft([{"t": 0.14, "c": c, "r": (0.115, 0.115)}, {"t": 0.26, "c": c, "r": (0.14, 0.14)}, {"t": 0.46, "c": c, "r": (0.135, 0.135)},
              {"t": 0.62, "c": c, "r": (0.165, 0.165)}, {"t": 0.71, "c": c, "r": (0.195, 0.195)}], axis="x", segs=12), A, "ROBE_DARK", skin_arm, pair=True)
    add(loft([{"t": 0.685, "c": c, "r": (0.207, 0.207)}, {"t": 0.73, "c": c, "r": (0.207, 0.207)}], axis="x", segs=12), A, "TRIM", "lowerarm.l", pair=True, bevel=0.012)
    add(loft([{"t": 0.70, "c": c, "r": (0.10, 0.10)}, {"t": 0.80, "c": c, "r": (0.10, 0.10)}], axis="x", segs=10), A, "SKIN", "wrist.l", pair=True)
    bm = box((0.87, 0.0, az - 0.005), (0.11, 0.12, 0.112))
    box((0.83, -0.13, az - 0.01), (0.05, 0.05, 0.05), bm=bm)
    add(bm, A, "SKIN", "hand.l", pair=True, bevel=0.05)
    lc = (0.171, 0.0)
    add(loft([{"t": 0.50, "c": lc, "r": (0.13, 0.15)}, {"t": 0.28, "c": lc, "r": (0.13, 0.148)}, {"t": 0.12, "c": lc, "r": (0.13, 0.145)}], segs=10),
        L, "LEATHER", skin_leg, pair=True)
    add(box((0.171, -0.07, 0.075), (0.135, 0.20, 0.075)), L, "LEATHER", skin_foot, pair=True, bevel=0.05)


def build_staff():
    """Bâton noueux, tenu dans la main droite (au repos : couché vers l'avant), crosse enroulée sur un cristal."""
    A, h = "ArmRight", "hand.r"
    x, z = -0.883, 1.049
    add(sweep([(x, 0.92, z), (x + 0.02, 0.45, z), (x, 0.0, z), (x - 0.02, -0.5, z), (x, -0.98, z)],
              [0.040, 0.050, 0.046, 0.055, 0.075], n=14, segs=8), A, "WOOD", h)
    # Trois racines qui se referment autour du cristal.
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        u = Vector((math.cos(a), 0, math.sin(a)))
        o = Vector((x, 0, z))
        add(sweep([o + Vector((0, -0.92, 0)), o + u * 0.19 + Vector((0, -1.12, 0)), o + u * 0.20 + Vector((0, -1.34, 0)), o + u * 0.05 + Vector((0, -1.56, 0))],
                  [0.055, 0.052, 0.042, 0.0], n=9, segs=6), A, "WOOD", h)
    add(ball((x, -1.23, z), (0.115, 0.17, 0.115), detail=1), A, "CRYSTAL", h, sharp=10)
    for s in (1, -1):
        add(leaf((x, -0.90, z), (x + 0.12 * s, -0.86, z + 0.06), (x + 0.27 * s, -0.76, z + 0.02), 0.075, 0.3), A, "LEAF", h)
    for y in (0.13, -0.13):
        add(tube((x, y, z), (x, y - 0.045, z), 0.062, segs=8), A, "TRIM", h, bevel=0.01)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = os.path.abspath(argv[argv.index("--out") + 1]) if "--out" in argv else HERE
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    S.RIG_SOURCE = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "characters", "Mage.glb"))
    S.RIFLE_SLOT = ""
    rig = S.import_rig()
    mats = C.make_materials(out_dir, "druid")
    build_body()
    build_head()
    build_limbs()
    build_staff()
    meshes = D.finalize(mats, rig)
    print("DRUID sommets :", sum(len(m.data.vertices) for m in meshes))
    if "--render" in argv:
        renders = os.path.join(out_dir, "renders")
        os.makedirs(renders, exist_ok=True)
        cam = S.setup_render((560, 640))
        for name, action, frame, yaw, elev in (("face", None, 0, 0, 0.4), ("idle", "2H_Melee_Idle", 4, -32, 1.0), ("dos", "2H_Melee_Idle", 4, 150, 1.4),
                                               ("jeu", "Running_A", 6, -30, 6.5), ("sort", "Spellcast_Raise", 14, 30, 1.0)):
            S.set_pose(rig, action, frame)
            S.aim_camera(cam, yaw, 8.0, (0, 0, 1.35), elev, 80)
            bpy.context.scene.render.filepath = os.path.join(renders, f"druid_{name}.png")
            bpy.ops.render.render(write_still=True)
    # Le jeu emprunte les animations au Mage : le modèle n'emporte que son squelette au repos.
    S.set_pose(rig)
    rig.animation_data_clear()
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    if "--no-export" not in argv:
        for o in bpy.context.scene.objects:
            o.select_set(o == rig or o in meshes)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "Druid.glb"), export_format="GLB", use_selection=True,
                                  export_animations=False, export_skins=True, export_def_bones=False, export_materials="EXPORT")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "Druid.blend"))


if __name__ == "__main__":
    main()
