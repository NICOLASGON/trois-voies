"""Ours, seconde forme du Druide de « Trois Voies » : un grand ours brun couvert de mousse et de feuilles.

Construit le modèle entièrement par script, avec son propre squelette (« Rig_Bear ») :

    blender -b --python build_bear.py -- [--out DOSSIER] [--render] [--sheets] [--only Idle,Run] [--no-export]

Les poses sont dans `bear_actions.py`. Fichiers produits (par défaut à côté du script) : Bear.blend,
Bear.glb, bear_texture.png, renders/.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from mathutils import Vector

import druid_common as C
from druid_common import D, HERE, leaf, sweep
import golem_anim as A
from build_demon import add, bone, spike
from build_sniper import _ramp, ball, loft

sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "dragon")))
from build_dragon import bake

G = D.G
PALETTE = [
    ("FUR", (0.60, 0.39, 0.24), (0.36, 0.21, 0.14)),
    ("FUR_DARK", (0.42, 0.26, 0.17), (0.25, 0.15, 0.11)),    # pattes, crinière
    ("MUZZLE", (0.88, 0.70, 0.48), (0.72, 0.52, 0.34)),
    ("NOSE", (0.20, 0.15, 0.15), (0.11, 0.08, 0.09)),
    ("CLAW", (0.62, 0.52, 0.40), (0.97, 0.92, 0.78)),        # pointe claire
    ("MOUTH", (0.66, 0.22, 0.22), (0.42, 0.11, 0.14)),
    ("TOOTH", (1.00, 0.97, 0.88), (0.92, 0.84, 0.68)),
    ("LEAF", (0.62, 0.86, 0.32), (0.34, 0.62, 0.22)),
    ("LEAF_DARK", (0.38, 0.66, 0.28), (0.20, 0.42, 0.20)),
    ("MOSS", (0.46, 0.66, 0.30), (0.28, 0.46, 0.22)),
    ("ANTLER", (0.62, 0.43, 0.27), (0.95, 0.86, 0.66)),
    ("SPIRIT", (0.80, 1.00, 0.55), (0.30, 0.88, 0.40)),      # runes, lumineuses
]
C.setup("Bear", PALETTE, ("SPIRIT",))

# --- Corps ---------------------------------------------------------------------------------------
# Repères : x gauche de l'ours, -y devant lui, z haut.


def skin_body(co):
    chest = _ramp(-co.y, -0.35, 0.25)
    return {"hips": 1.0 - chest, "chest": chest}


def build_body():
    B = "Body"
    for name, parent, head, tail in (
            ("root", None, (0, 0, 0), (0, 0, 0.3)), ("hips", "root", (0, 0.72, 1.05), (0, 0.2, 1.1)),
            ("chest", "hips", (0, 0.05, 1.12), (0, -0.7, 1.25)), ("head", "chest", (0, -1.02, 1.46), (0, -1.5, 1.5)),
            ("tail", "hips", (0, 1.16, 1.28), (0, 1.4, 1.2))):
        bone(name, parent, head, tail)
    add(loft([{"t": 1.20, "c": (0, 1.10), "r": (0.34, 0.34)}, {"t": 1.04, "c": (0, 1.10), "r": (0.58, 0.53)},
              {"t": 0.66, "c": (0, 1.12), "r": (0.73, 0.64)}, {"t": 0.15, "c": (0, 1.12), "r": (0.74, 0.62)},
              {"t": -0.32, "c": (0, 1.22), "r": (0.80, 0.74)}, {"t": -0.70, "c": (0, 1.32), "r": (0.70, 0.66)},
              {"t": -1.00, "c": (0, 1.42), "r": (0.50, 0.50)}, {"t": -1.24, "c": (0, 1.48), "r": (0.32, 0.32)}], axis="y", segs=18, cap0=0.08, cap1=0.05), B, "FUR", skin_body)
    add(ball((0, -0.40, 1.72), (0.52, 0.52, 0.36)), B, "FUR", "chest")  # bosse des épaules
    add(ball((0, 1.22, 1.26), (0.14, 0.15, 0.13)), B, "FUR_DARK", "tail")
    # Crinière sombre : mèches autour du cou.
    for row, (y, z, r, ln) in enumerate(((-0.86, 1.42, 0.58, 0.34), (-0.62, 1.36, 0.68, 0.36))):
        n = 13
        for k in range(n):
            a = 2 * math.pi * (k + 0.5 * row) / n
            u = Vector((math.cos(a), 0, math.sin(a)))
            p = Vector((0, y, z)) + u * (r - 0.10)
            add(spike(p, p + u * ln * 0.55 + Vector((0, ln, 0)), 0.15, u * 0.05), B, "FUR_DARK", "chest")
    # Manteau de mousse et de feuilles sur l'échine : la forme se lit d'en haut, comme la voit le joueur.
    add(ball((0, 0.28, 1.66), (0.44, 0.62, 0.13), rot=(-6, 0, 0)), B, "MOSS", skin_body)
    for row in range(5):
        y = -0.34 + row * 0.30
        top = 2.06 - 0.10 * row - (0.0 if row < 1 else 0.05)
        m = 4 + row % 2
        for k in range(m):
            f = (k - (m - 1) / 2) / 2.0
            x = 0.50 * f
            z = top - 0.22 * f * f
            u = Vector((0.55 * f, 0.62, 0.0))
            p = Vector((x, y, z))
            add(leaf(p, p + u * 0.24 + Vector((0, 0, 0.05)), p + u * 0.50 + Vector((0, 0, -0.10 - 0.14 * abs(f))), 0.135, 0.3), B,
                "LEAF" if (k + row) % 2 else "LEAF_DARK", skin_body)
    # Runes lumineuses sur les flancs : l'esprit du druide.
    for y, z, s in ((-0.22, 1.36, 0.16), (0.12, 1.28, 0.12), (0.42, 1.24, 0.09)):
        x = 0.755
        add(sweep([(x, y - s * 0.6, z + s), (x + 0.045, y + s * 0.5, z), (x, y - s * 0.6, z - s)], [0.012, 0.045, 0.012], n=8, segs=6), B, "SPIRIT",
            skin_body, pair=True)


def build_head():
    H = "Head"
    bone("jaw", "head", (0, -1.52, 1.34), (0, -1.95, 1.26))
    for s, m in (("l", 1), ("r", -1)):
        bone(f"ear.{s}", "head", (0.33 * m, -1.28, 1.84), (0.42 * m, -1.26, 2.05))
    add(ball((0, -1.40, 1.54), (0.50, 0.47, 0.45), detail=3), H, "FUR", "head")
    add(ball((0.30, -1.42, 1.38), (0.24, 0.26, 0.22)), H, "FUR", "head", pair=True)
    add(ball((0, -1.80, 1.45), (0.255, 0.30, 0.185), detail=3), H, "MUZZLE", "head")
    add(ball((0, -2.07, 1.545), (0.115, 0.075, 0.08)), H, "NOSE", "head")
    add(ball((0, -1.72, 1.325), (0.21, 0.29, 0.06)), H, "MOUTH", "head")
    add(ball((0, -1.72, 1.255), (0.215, 0.30, 0.095)), H, "MUZZLE", "jaw")
    add(spike((0.13, -1.98, 1.37), (0.135, -2.00, 1.22), 0.036), H, "TOOTH", "head", pair=True)
    add(spike((0.10, -1.92, 1.30), (0.10, -1.95, 1.42), 0.030), H, "TOOTH", "jaw", pair=True)
    # Yeux noirs, un reflet, sous des arcades lourdes.
    add(ball((0.205, -1.80, 1.665), (0.068, 0.045, 0.070)), H, "NOSE", "head", pair=True)
    add(ball((0.222, -1.838, 1.695), (0.017, 0.013, 0.019)), H, "TOOTH", "head", pair=True)
    add(sweep([(0.07, -1.80, 1.725), (0.21, -1.82, 1.775), (0.36, -1.70, 1.80)], [0.04, 0.06, 0.03], n=6, segs=6), H, "FUR_DARK", "head", pair=True)
    add(ball((0.36, -1.27, 1.94), (0.175, 0.095, 0.185)), H, "FUR_DARK", "ear.l", pair=True)
    add(ball((0.36, -1.335, 1.94), (0.105, 0.055, 0.115)), H, "MUZZLE", "ear.l", pair=True)
    # Petites ramures, souvenir de la coiffe du druide.
    main = [(0.17, -1.36, 1.92), (0.27, -1.28, 2.18), (0.50, -1.22, 2.32), (0.56, -1.28, 2.62)]
    add(sweep(main, [0.072, 0.062, 0.050, 0.0], n=11, segs=8), H, "ANTLER", "head", pair=True)
    for a, b in (((0.27, -1.28, 2.17), (0.22, -1.42, 2.46)), ((0.48, -1.22, 2.31), (0.75, -1.24, 2.44))):
        add(spike(a, b, 0.048, (0.02, 0, -0.02)), H, "ANTLER", "head", pair=True)
    for k, x in enumerate((-0.20, 0.0, 0.20)):
        p = Vector((x, -1.44, 1.97 - abs(x) * 0.25))
        add(leaf(p, p + Vector((x * 0.4, 0.14, 0.08)), p + Vector((x * 0.9, 0.36, 0.02)), 0.10, 0.3), H, "LEAF" if k % 2 else "LEAF_DARK", "head")


def build_legs():
    L = "Legs"
    for s, m in (("l", 1), ("r", -1)):
        bone(f"fleg.{s}", "chest", (0.50 * m, -0.46, 1.16), (0.54 * m, -0.50, 0.64))
        bone(f"ffoot.{s}", f"fleg.{s}", (0.54 * m, -0.50, 0.62), (0.54 * m, -0.56, 0.10))
        bone(f"hleg.{s}", "root", (0.46 * m, 0.74, 1.00), (0.52 * m, 0.64, 0.58))
        bone(f"hfoot.{s}", f"hleg.{s}", (0.52 * m, 0.66, 0.56), (0.52 * m, 0.74, 0.10))

    def skin(a, b):
        def f(co):
            low = 1.0 - _ramp(co.z, 0.50, 0.74)
            return {a: 1.0 - low, b: low}
        return f
    front, back = skin("fleg.l", "ffoot.l"), skin("hleg.l", "hfoot.l")
    add(ball((0.52, -0.46, 1.12), (0.34, 0.38, 0.42)), L, "FUR", "fleg.l", pair=True)
    add(sweep([(0.53, -0.47, 1.10), (0.55, -0.50, 0.70), (0.55, -0.55, 0.36), (0.55, -0.56, 0.10)], [0.33, 0.27, 0.235, 0.23], n=9, segs=12),
        L, "FUR_DARK", front, pair=True)
    add(ball((0.55, -0.68, 0.15), (0.255, 0.31, 0.155)), L, "FUR_DARK", "ffoot.l", pair=True)
    add(ball((0.48, 0.72, 0.98), (0.36, 0.44, 0.46)), L, "FUR", "hleg.l", pair=True)
    add(sweep([(0.50, 0.72, 0.94), (0.53, 0.66, 0.60), (0.53, 0.76, 0.32), (0.53, 0.74, 0.10)], [0.34, 0.26, 0.205, 0.21], n=9, segs=12),
        L, "FUR_DARK", back, pair=True)
    add(ball((0.53, 0.60, 0.135), (0.225, 0.31, 0.135)), L, "FUR_DARK", "hfoot.l", pair=True)
    for x, y, b, ln in ((0.55, -0.93, "ffoot.l", 0.24), (0.53, 0.33, "hfoot.l", 0.17)):
        for dx in (-0.15, -0.05, 0.05, 0.15):
            add(spike((x + dx, y + abs(dx) * 0.4, 0.17), (x + dx * 1.15, y - ln + abs(dx) * 0.4, 0.03), 0.052, (0, 0, 0.05)), L, "CLAW", b, pair=True)
    # Bracelets de feuilles aux pattes avant.
    for k in range(8):
        a = 2 * math.pi * k / 8
        u = Vector((math.cos(a), math.sin(a), 0))
        p = Vector((0.55, -0.52, 0.60)) + u * 0.22
        add(leaf(p, p + u * 0.09 + Vector((0, 0, -0.10)), p + u * 0.11 + Vector((0, 0, -0.26)), 0.085, 0.3), L, "LEAF" if k % 2 else "LEAF_DARK", "ffoot.l", pair=True)


# --- Assemblage ----------------------------------------------------------------------------------

def build_armature():
    arm = bpy.data.armatures.new("Rig_Bear")
    ob = bpy.data.objects.new("Rig_Bear", arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail in D.EXTRA:
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail, eb.roll = head, tail, 0.0
        if parent:
            eb.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return ob


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = os.path.abspath(argv[argv.index("--out") + 1]) if "--out" in argv else HERE
    renders = os.path.join(out_dir, "renders")
    os.makedirs(renders if "--render" in argv or "--sheets" in argv else out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = G.FPS
    sc.unit_settings.system = "METRIC"
    # `build_dragon` règle les primitives pour le Dragon à son import : on repose les teintes de l'ours.
    C.setup("Bear", PALETTE, ("SPIRIT",))
    mats = C.make_materials(out_dir, "bear")
    build_body()
    build_head()
    build_legs()
    rig = build_armature()
    meshes = D.finalize(mats, rig)
    print("BEAR sommets :", sum(len(m.data.vertices) for m in meshes), "os :", len(rig.data.bones))
    if "--render" in argv:
        G.render_turnaround(renders, "bear", yaws=(-35, 0, 90, 150), dist=9.5, target=(0, -0.2, 1.2), elev=1.5)
        G.render_turnaround(renders, "bear_top", yaws=(-35,), dist=7.0, target=(0, -0.2, 1.1), elev=8.0)
    from bear_actions import ACTIONS
    done = [bake(rig, name, length, pose) for name, (length, pose) in ACTIONS.items()]
    A.push_nla(rig, done)
    if "--sheets" in argv:
        only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
        for name, _, f0, f1 in done:
            if only is None or name in only:
                A.render_sheet(rig, name, f0, f1, renders, yaw=-50, cell=(340, 300))
    if "--no-export" not in argv:
        A.export_glb(rig, meshes, os.path.join(out_dir, "Bear.glb"))
    A.preview(rig, "Idle")
    sc.frame_start, sc.frame_end = 0, done[0][3]
    sc.frame_set(0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "Bear.blend"))


if __name__ == "__main__":
    main()
