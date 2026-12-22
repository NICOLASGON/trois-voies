"""Dragon, héros de « Trois Voies » : un jeune dragon émeraude, rond et bienveillant, toujours en vol.

Construit le modèle entièrement par script dans Blender, avec son propre squelette :

    blender -b --python build_dragon.py -- [--out DOSSIER] [--render] [--sheets] [--no-export]

Le style suit les modèles KayKit : grosse tête, volumes trapus, peu de polygones, ombrage lissé,
couleurs prises dans une petite texture de dégradés. Les primitives viennent de `tools/sniper` et de
`tools/demon`, l'export et les rendus de `tools/golem`. Les poses sont dans `dragon_actions.py`.

Fichiers produits dans le dossier de sortie (par défaut : celui du script) : Dragon.blend, Dragon.glb,
dragon_texture.png, et renders/ (images de contrôle : --render, --sheets).
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
for _d in ("sniper", "golem", "demon"):
    sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", _d)))
sys.path.insert(0, HERE)

import build_demon as D
import golem_anim as A
from build_demon import add, bone, smooth_path, spike, sweep
from build_sniper import _ramp, ball, loft

G = D.G
TEX_SIZE = 256

# --- Texture : colonnes de dégradés (nom, couleur du haut, couleur du bas) -----------------------
PALETTE = [
    ("SCALE", (0.25, 0.80, 0.50), (0.07, 0.50, 0.38)),       # écailles émeraude
    ("SCALE_DARK", (0.12, 0.58, 0.43), (0.05, 0.36, 0.32)),  # dessus des ailes, taches du dos
    ("BELLY", (1.00, 0.92, 0.68), (0.95, 0.76, 0.46)),       # ventre crème
    ("HORN", (0.98, 0.72, 0.36), (1.00, 0.93, 0.76)),        # cornes et griffes : base claire
    ("CREST", (1.00, 0.70, 0.24), (0.96, 0.44, 0.16)),       # crête et pointe de la queue
    ("WING", (1.00, 0.66, 0.26), (1.00, 0.82, 0.48)),        # voilure abricot
    ("WHITE", (1.00, 1.00, 0.98), (0.92, 0.95, 0.96)),
    ("PUPIL", (0.10, 0.10, 0.16), (0.24, 0.17, 0.16)),
    ("IRIS", (0.75, 0.36, 0.08), (1.00, 0.72, 0.20)),
    ("CHEEK", (1.00, 0.62, 0.48), (0.96, 0.52, 0.42)),
    ("MOUTH", (0.62, 0.17, 0.20), (0.42, 0.09, 0.14)),
]

D.NAME = "Dragon"
D.PALETTE = PALETTE
D.COL = {name: i for i, (name, _, _) in enumerate(PALETTE)}
D.GLOWING = ()


def make_materials(out_dir):
    img = bpy.data.images.new("dragon_texture", TEX_SIZE, TEX_SIZE, alpha=False)
    img.colorspace_settings.name = "sRGB"
    px = [1.0] * (TEX_SIZE * TEX_SIZE * 4)
    for y in range(TEX_SIZE):
        t = y / (TEX_SIZE - 1)
        t = t * t * (3 - 2 * t)
        for x in range(TEX_SIZE):
            _, top, bottom = PALETTE[min(x * len(PALETTE) // TEX_SIZE, len(PALETTE) - 1)]
            i = (y * TEX_SIZE + x) * 4
            for k in range(3):
                px[i + k] = bottom[k] + (top[k] - bottom[k]) * t
    img.pixels.foreach_set(px)
    img.filepath_raw = os.path.join(out_dir, "dragon_texture.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    m = bpy.data.materials.new("dragon")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    bsdf.inputs["Roughness"].default_value = 0.8
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    m.use_backface_culling = True
    return {False: m, True: m}


# --- Corps ---------------------------------------------------------------------------------------
# Repères : x gauche du dragon, -y devant lui, z haut. Les animations le portent à son altitude de vol (HOVER).

def skin_body(co):
    chest = _ramp(co.z, 1.00, 1.40)
    return {"hips": 1.0 - chest, "chest": chest}


def build_body():
    B = "Body"
    for name, parent, head, tail in (
            ("root", None, (0, 0, 0), (0, 0, 0.3)), ("hips", "root", (0, 0.05, 0.92), (0, 0.05, 1.2)),
            ("chest", "hips", (0, 0.05, 1.22), (0, 0.02, 1.6)), ("head", "chest", (0, -0.02, 1.70), (0, -0.02, 2.2))):
        bone(name, parent, head, tail)
    # Torse en poire, d'une pièce jusqu'au cou.
    add(loft([{"t": 0.60, "c": (0, 0.06), "r": (0.22, 0.20)}, {"t": 0.72, "c": (0, 0.05), "r": (0.43, 0.38)},
              {"t": 0.94, "c": (0, 0.04), "r": (0.53, 0.47)}, {"t": 1.18, "c": (0, 0.03), "r": (0.51, 0.45)},
              {"t": 1.42, "c": (0, 0.03), "r": (0.41, 0.37)}, {"t": 1.64, "c": (0, 0.00), "r": (0.31, 0.29)},
              {"t": 1.80, "c": (0, -0.02), "r": (0.27, 0.26)}], segs=16, cap0=0.05), B, "SCALE", skin_body)
    # Plastron crème, en coussins qui se recouvrent.
    for z, w, h, y in ((0.80, 0.30, 0.17, -0.30), (1.01, 0.37, 0.18, -0.365), (1.23, 0.35, 0.17, -0.355),
                       (1.43, 0.28, 0.15, -0.285), (1.60, 0.20, 0.13, -0.235)):
        add(ball((0, y, z), (w, 0.13, h)), B, "BELLY", skin_body)
    # Crête du dos : plaques arrondies.
    for z, y, s, b in ((1.62, 0.27, 0.20, "chest"), (1.36, 0.37, 0.23, "chest"), (1.08, 0.47, 0.22, "hips")):
        add(spike((0, y, z), (0, y + s * 1.05, z + s * 0.75), s * 0.62, (0, -0.01, 0.05)), B, "CREST", b)
    # Queue : épaisse, relevée en crochet, terminée par une feuille.
    tail = [(0, 0.30, 0.84), (0, 0.80, 0.62), (0, 1.22, 0.64), (0, 1.52, 0.98)]
    for k in range(3):
        bone(f"tail.{k + 1}", "hips" if k == 0 else f"tail.{k}", tail[k], tail[k + 1])

    def skin_tail(co):
        a, b = _ramp(co.y, 0.66, 0.92), _ramp(co.y, 1.10, 1.32)
        return {"tail.1": 1 - a, "tail.2": a - b, "tail.3": b}
    add(sweep(tail, [0.36, 0.25, 0.165, 0.09], n=11, segs=12), B, "SCALE", skin_tail)
    for y, z, s in ((0.62, 0.95, 0.17), (0.93, 0.80, 0.14)):
        add(spike((0, y, z - 0.08), (0, y + s * 0.8, z + s), s * 0.62), B, "CREST", skin_tail)
    add(sweep([(0, 1.47, 0.90), (0, 1.58, 1.08), (0, 1.66, 1.30), (0, 1.62, 1.56)], [0.07, 0.24, 0.20, 0.0],
              n=8, segs=8, flat=0.42), B, "CREST", "tail.3")


def build_wings():
    """Ailes en éventail, rejetées vers l'arrière : la voilure se lit d'en haut, comme la voit le joueur."""
    B = "Wings"
    root, elbow = Vector((0.24, 0.26, 1.50)), Vector((0.86, 0.34, 2.02))
    tips = [Vector((2.02, 0.62, 2.08)), Vector((1.76, 1.08, 1.70)), Vector((1.14, 1.22, 1.36))]
    foot = Vector((0.22, 0.52, 1.16))
    for s, m in (("l", 1), ("r", -1)):
        f = Vector((m, 1, 1))
        bone(f"wing.{s}", "chest", root * f, elbow * f)
        bone(f"wingtip.{s}", f"wing.{s}", elbow * f, tips[1] * f)

    def skin(co):
        out = _ramp(co.x, 0.72, 1.12)
        return {"wing.l": 1 - out, "wingtip.l": out}
    lift = Vector((0, -0.03, 0.12))
    fingers = [[elbow, elbow.lerp(t, 0.5) + lift, t] for t in tips]
    add(sweep([root, root.lerp(elbow, 0.5) + Vector((0.02, 0, 0.07)), elbow], [0.13, 0.10, 0.09], n=6), B, "SCALE", "wing.l", pair=True)
    for f in fingers:
        add(sweep(f, [0.085, 0.06, 0.012], n=7, segs=6), B, "SCALE", skin, pair=True)
    add(spike(elbow, elbow + Vector((0.05, -0.06, 0.26)), 0.075, (0.03, 0, 0)), B, "HORN", "wing.l", pair=True)

    # Voilure : panneaux tendus entre les doigts, festonnés au bord de fuite.
    n, w = 7, 6
    panels = [(smooth_path(fingers[k], n), smooth_path(fingers[k + 1], n)) for k in range(2)]
    inner = smooth_path([elbow, elbow.lerp(root, 0.75), root.lerp(foot, 0.4), foot], n)
    panels.append((smooth_path(fingers[2], n), inner))
    for a, b in panels:
        bm = bmesh.new()
        lay = bm.verts.layers.float.new(D.GRAD)
        grid = []
        for j in range(w):
            u = j / (w - 1)
            reach = 1.0 - 0.20 * math.sin(math.pi * u)
            row = []
            for i in range(1, n):
                s = i / (n - 1) * reach * (n - 1)
                k = min(int(s), n - 2)
                pa, pb = a[k].lerp(a[k + 1], s - k), b[k].lerp(b[k + 1], s - k)
                p = pa.lerp(pb, u) + Vector((0, 0, 0.07 * math.sin(math.pi * u) * i / (n - 1)))
                v = bm.verts.new(p)
                v[lay] = i / (n - 1)
                row.append(v)
            grid.append(row)
        for r0, r1 in zip(grid, grid[1:]):
            for i in range(n - 2):
                bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.035)
        add(bm, B, "WING", skin, pair=True, sharp=60)


def build_head():
    H = "Head"
    bone("jaw", "head", (0, -0.20, 1.86), (0, -0.70, 1.78))
    bone("Sort.Bouche", "head", (0, -0.92, 1.93), (0, -1.2, 1.93))  # d'où partent braises et souffle
    for s in ("l", "r"):
        m = 1 if s == "l" else -1
        bone(f"ear.{s}", "head", (0.46 * m, 0.04, 2.20), (0.9 * m, 0.2, 2.35))
        bone(f"lid.{s}", "head", (0.27 * m, -0.36, 2.24), (0.27 * m, -0.7, 2.24))
    add(ball((0, -0.06, 2.20), (0.58, 0.54, 0.50), detail=3), H, "SCALE", "head")
    # Museau court et rebondi, joues, narines.
    add(ball((0, -0.52, 2.04), (0.36, 0.36, 0.225), detail=3), H, "SCALE", "head")
    add(ball((0.13, -0.80, 2.15), (0.075, 0.075, 0.06)), H, "SCALE", "head", pair=True)
    add(ball((0.135, -0.862, 2.155), (0.030, 0.022, 0.028)), H, "PUPIL", "head", pair=True)
    add(ball((0.40, -0.41, 2.02), (0.12, 0.09, 0.075), rot=(0, 0, 38)), H, "CHEEK", "head", pair=True)
    # Bouche : fond sombre, mâchoire crème, deux petites quenottes.
    add(ball((0, -0.44, 1.93), (0.29, 0.32, 0.085)), H, "MOUTH", "head")
    add(ball((0, -0.44, 1.86), (0.315, 0.345, 0.125)), H, "BELLY", "jaw")
    add(spike((0.17, -0.74, 1.94), (0.17, -0.765, 1.83), 0.038), H, "WHITE", "head", pair=True)
    # Grands yeux ronds, tournés vers l'avant, avec deux éclats.
    add(ball((0.265, -0.455, 2.345), (0.170, 0.115, 0.205), rot=(-12, 0, 24)), H, "WHITE", "head", pair=True)
    add(ball((0.262, -0.525, 2.338), (0.125, 0.060, 0.158), rot=(-12, 0, 22)), H, "IRIS", "head", pair=True)
    add(ball((0.258, -0.556, 2.336), (0.090, 0.042, 0.124), rot=(-12, 0, 20)), H, "PUPIL", "head", pair=True)
    add(ball((0.292, -0.590, 2.395), (0.034, 0.018, 0.040)), H, "WHITE", "head", pair=True)
    add(ball((0.228, -0.594, 2.285), (0.017, 0.012, 0.020)), H, "WHITE", "head", pair=True)
    # Sourcils ronds, relevés vers l'intérieur : un air doux et curieux.
    add(sweep([(0.13, -0.44, 2.655), (0.27, -0.44, 2.655), (0.42, -0.36, 2.565)], [0.025, 0.04, 0.02], n=6, segs=6),
        H, "SCALE_DARK", "head", pair=True)
    # Cornes arrondies, couchées vers l'arrière.
    add(sweep([(0.25, 0.06, 2.60), (0.34, 0.20, 2.86), (0.41, 0.44, 3.02), (0.42, 0.66, 3.02)], [0.125, 0.115, 0.085, 0.045],
              n=9, segs=10), H, "HORN", "head", pair=True)
    # Oreilles en nageoires.
    add(sweep([(0.46, 0.02, 2.16), (0.70, 0.10, 2.27), (0.92, 0.22, 2.42)], [0.09, 0.145, 0.0], n=7, segs=8, flat=0.42),
        H, "SCALE", "ear.l", pair=True)
    add(sweep([(0.53, -0.025, 2.175), (0.70, 0.045, 2.265), (0.84, 0.14, 2.36)], [0.04, 0.095, 0.0], n=6, segs=8, flat=0.35),
        H, "CREST", "ear.l", pair=True)
    # Crête, du front à la nuque.
    for y, z, s in ((-0.22, 2.66, 0.17), (0.06, 2.68, 0.22), (0.32, 2.54, 0.22), (0.44, 2.28, 0.18)):
        d = Vector((0, y + 0.06, z - 2.20)).normalized()
        base = Vector((0, y, z)) - d * 0.09
        add(spike(base, base + (d + Vector((0, 0.45, 0))).normalized() * s * 1.6, s * 0.62), H, "CREST", "head")


def build_limbs():
    for s, m in (("l", 1), ("r", -1)):
        bone(f"arm.{s}", "chest", (0.36 * m, -0.10, 1.42), (0.56 * m, -0.34, 1.16))
        bone(f"hand.{s}", f"arm.{s}", (0.56 * m, -0.34, 1.16), (0.52 * m, -0.60, 1.14))
        bone(f"leg.{s}", "hips", (0.30 * m, 0.0, 0.86), (0.38 * m, -0.10, 0.60))
        bone(f"foot.{s}", f"leg.{s}", (0.38 * m, -0.06, 0.60), (0.38 * m, -0.30, 0.48))
    L = "Limbs"

    def skin_arm(co):
        low = _ramp(-co.y, 0.26, 0.40)
        return {"arm.l": 1 - low, "hand.l": low}
    add(sweep([(0.32, -0.06, 1.44), (0.50, -0.20, 1.29), (0.55, -0.38, 1.17), (0.51, -0.54, 1.17)], [0.15, 0.135, 0.11, 0.10],
              n=8, segs=10), L, "SCALE", skin_arm, pair=True)
    add(ball((0.505, -0.57, 1.17), (0.125, 0.125, 0.11)), L, "SCALE", "hand.l", pair=True)
    for dx in (-0.075, 0.0, 0.075):
        add(spike((0.505 + dx, -0.655, 1.16), (0.505 + dx * 1.2, -0.765, 1.11), 0.036), L, "HORN", "hand.l", pair=True)
    add(ball((0.35, -0.02, 0.80), (0.21, 0.25, 0.24)), L, "SCALE", "leg.l", pair=True)
    add(sweep([(0.38, -0.03, 0.74), (0.40, -0.02, 0.60), (0.40, -0.05, 0.50)], [0.16, 0.13, 0.12], n=5, segs=10), L, "SCALE", "leg.l", pair=True)
    add(ball((0.40, -0.13, 0.48), (0.155, 0.22, 0.105)), L, "SCALE", "foot.l", pair=True)
    for dx in (-0.09, 0.0, 0.09):
        add(spike((0.40 + dx, -0.29, 0.475), (0.40 + dx * 1.15, -0.41, 0.435), 0.045), L, "HORN", "foot.l", pair=True)


# --- Assemblage ----------------------------------------------------------------------------------

def build_armature():
    arm = bpy.data.armatures.new("Rig_Dragon")
    ob = bpy.data.objects.new("Rig_Dragon", arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail in D.EXTRA:
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail, eb.roll = head, tail, 0.0
        if parent:
            eb.parent = arm.edit_bones[parent]
        eb.use_deform = not name.startswith("Sort.")
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return ob


def bake(rig, name, length, pose):
    """Une clé par image et par os. `pose(t)` : os -> (rx, ry, rz[, dx, dy, dz]), en degrés et en
    unités du modèle, autour des axes du modèle ; `t` va de 0 à 1."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create().action = act
    prev = {}
    for f in range(length + 1):
        p = pose(f / length)
        for b in rig.data.bones:
            v = tuple(p.get(b.name, ())) + (0,) * 6
            rest = b.matrix_local.to_3x3()
            rot = A._delta(rest, v[:3])
            if b.name in prev and prev[b.name].dot(rot) < 0.0:
                rot.negate()
            prev[b.name] = rot.copy()
            pb = rig.pose.bones[b.name]
            pb.rotation_quaternion = rot
            pb.location = rest.inverted() @ Vector(v[3:6])
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("location", frame=f)
    act.frame_start, act.frame_end = 0, length
    act.use_frame_range = True
    return (name, act, 0, length)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = os.path.abspath(argv[argv.index("--out") + 1]) if "--out" in argv else HERE
    renders = os.path.join(out_dir, "renders")
    os.makedirs(renders if "--render" in argv or "--sheets" in argv else out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = G.FPS
    sc.unit_settings.system = "METRIC"
    mats = make_materials(out_dir)
    build_body()
    build_wings()
    build_head()
    build_limbs()
    rig = build_armature()
    meshes = D.finalize(mats, rig)
    print("DRAGON sommets :", sum(len(m.data.vertices) for m in meshes), "os :", len(rig.data.bones))
    if "--render" in argv:
        G.render_turnaround(renders, "model", yaws=(-30, 0, 90, 160), dist=10.5, target=(0, 0.2, 1.7))
        G.render_turnaround(renders, "top", yaws=(-35, 145), dist=7.0, target=(0, 0.2, 1.5), elev=9.0)
    from dragon_actions import ACTIONS
    done = []
    for name, (length, pose) in ACTIONS.items():
        done.append(bake(rig, name, length, pose))
        print(f"DRAGON animation {name} : {length / G.FPS:.2f} s")
    A.push_nla(rig, done)
    if "--sheets" in argv:
        only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
        for name, _, f0, f1 in done:
            if only is None or name in only:
                A.render_sheet(rig, name, f0, f1, renders, yaw=-35, cell=(340, 340))
    if "--no-export" not in argv:
        A.export_glb(rig, meshes, os.path.join(out_dir, D.NAME + ".glb"))
    A.preview(rig, "Idle")
    sc.frame_start, sc.frame_end = 0, done[0][3]
    sc.frame_set(0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, D.NAME + ".blend"))


if __name__ == "__main__":
    main()
