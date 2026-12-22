"""Démon de feu, héros de « Trois Voies » : une brute cornue à la crinière de flammes.

Construit le modèle entièrement par script dans Blender, sur le squelette des grands personnages
KayKit (« Rig_Large » : Chevalier noir, Clanker, Golem) :

    blender -b --python build_demon.py -- [--out DOSSIER] [--render] [--sheets] [--no-export]

Le style suit les modèles KayKit : volumes trapus, peu de polygones, ombrage lissé, couleurs prises
dans une petite texture de dégradés. Les primitives de modélisation viennent de `tools/sniper`, le
squelette et les outils d'animation de `tools/golem`. Les poses sont dans `demon_actions.py`.

Fichiers produits dans le dossier de sortie (par défaut : celui du script) : Demon.blend, Demon.glb,
demon_texture.png, et renders/ (images de contrôle : --render, --sheets).
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
for _d in (os.path.join(HERE, "..", "sniper"), os.path.join(HERE, "..", "golem"), HERE):
    sys.path.insert(0, os.path.normpath(_d))

import build_golem as G
from build_sniper import _ramp, _swap_side, ball, box, loft, tube

NAME = "Demon"
TEX_SIZE = 256

# --- Texture : colonnes de dégradés (nom, couleur du haut, couleur du bas) -----------------------
PALETTE = [
    ("SKIN", (0.90, 0.27, 0.20), (0.60, 0.11, 0.13)),       # peau rouge
    ("SKIN_DARK", (0.66, 0.15, 0.15), (0.38, 0.07, 0.10)),  # arcades, mâchoire, avant-bras
    ("BELLY", (0.99, 0.60, 0.36), (0.83, 0.34, 0.22)),      # plaques claires du ventre
    ("HORN", (0.30, 0.20, 0.22), (0.93, 0.80, 0.60)),       # cornes : pointe sombre, base claire
    ("TOOTH", (1.00, 0.95, 0.83), (0.88, 0.74, 0.55)),
    ("ARMOR", (0.40, 0.36, 0.43), (0.20, 0.17, 0.24)),      # fer noir
    ("GOLD", (1.00, 0.76, 0.32), (0.74, 0.43, 0.16)),
    ("LEATHER", (0.46, 0.27, 0.20), (0.27, 0.15, 0.13)),
    ("CLOTH", (0.36, 0.17, 0.33), (0.19, 0.09, 0.20)),      # pagne et voilure des ailes
    ("FUR", (0.42, 0.13, 0.16), (0.25, 0.08, 0.12)),        # poils des jarrets
    ("HOOF", (0.30, 0.25, 0.28), (0.14, 0.11, 0.14)),
    ("FLAME", (0.90, 0.10, 0.02), (1.00, 0.64, 0.08)),      # pointe rouge, base jaune
    ("EMBER", (1.00, 0.66, 0.10), (1.00, 0.34, 0.04)),      # yeux, gueule, tranchant de l'épée
]
COL = {name: i for i, (name, _, _) in enumerate(PALETTE)}
GLOWING = ("FLAME", "EMBER")
GRAD = "grad"  # attribut de sommet : position dans le dégradé (sinon : hauteur dans le morceau)


def make_materials(out_dir):
    img = bpy.data.images.new("demon_texture", TEX_SIZE, TEX_SIZE, alpha=False)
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
    img.filepath_raw = os.path.join(out_dir, "demon_texture.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    mats = {}
    # « FlammeHeros » : couleur purement émise (ni ombre ni reflet) ; son éclat en jeu est réglé par nom dans scripts/world/demon_fx.gd (GLOW).
    for name, glow in (("demon", False), ("FlammeHeros", True)):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        bsdf.inputs["Roughness"].default_value = 0.85
        if glow:
            bsdf.inputs["Base Color"].default_value = (0.0, 0.0, 0.0, 1.0)
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.0
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        m.use_backface_culling = True
        mats[glow] = m
    return mats


# --- Primitives propres au démon -----------------------------------------------------------------

def smooth_path(pts, n):
    """Courbe de Catmull-Rom passant par `pts` (vecteurs ou nombres), en n points."""
    out = []
    for i in range(n):
        x = i / (n - 1) * (len(pts) - 1)
        k = min(int(x), len(pts) - 2)
        t = x - k
        p0, p1, p2, p3 = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
        out.append((p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * (t * t)
                    + (p1 * 3 - p0 - p2 * 3 + p3) * (t * t * t)) * 0.5)
    return out


def sweep(pts, radii, n=8, segs=8, flat=1.0, bm=None):
    """Volume effilé le long d'une courbe ; `flat` écrase la section. Pose le dégradé base -> pointe."""
    bm = bm or bmesh.new()
    lay = bm.verts.layers.float.get(GRAD) or bm.verts.layers.float.new(GRAD)
    path = smooth_path([Vector(p) for p in pts], n)
    rad = [max(r, 0.0) for r in smooth_path([float(r) for r in radii], n)]
    side = None
    loops = []
    for i, p in enumerate(path):
        d = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        if side is None:
            side = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0)))
        side = (side - d * side.dot(d)).normalized()
        up = side.cross(d)
        tip = i in (0, n - 1) and rad[i] < 0.012
        loop = []
        for k in range(1 if tip else segs):
            a = 2 * math.pi * k / segs
            v = bm.verts.new(p if tip else p + side * (math.cos(a) * rad[i]) + up * (math.sin(a) * rad[i] * flat))
            v[lay] = i / (n - 1)
            loop.append(v)
        loops.append(loop)
    for a, b in zip(loops, loops[1:]):
        for k in range(segs):
            quad = [a[k % len(a)], a[(k + 1) % len(a)], b[(k + 1) % len(b)], b[k % len(b)]]
            face = [v for i, v in enumerate(quad) if v not in quad[:i]]
            if len(face) > 2:
                bm.faces.new(face)
    for loop in (loops[0], loops[-1]):
        if len(loop) > 2:
            bm.faces.new(loop)
    return bm


def flame(base, direction, height, r, bend=(0, 0, 0), bm=None):
    """Langue de feu stylisée : ventrue à la base, pointe recourbée vers `bend`."""
    p, d, b = Vector(base), Vector(direction).normalized(), Vector(bend)
    return sweep([p, p + d * height * 0.33 - b * 0.35, p + d * height * 0.66 + b * 0.1, p + d * height + b],
                 [r * 0.62, r * 1.05, r * 0.55, 0.0], n=8, segs=8, bm=bm)


def spike(base, tip, r, curve=(0, 0, 0), bm=None):
    a, b = Vector(base), Vector(tip)
    return sweep([a, (a + b) * 0.5 + Vector(curve), b], [r, r * 0.62, 0.0], n=5, segs=8, bm=bm)


def plate(points, normal_y, thickness=0.05):
    """Plaque découpée (contour dans l'ordre), légèrement épaisse : voilure des ailes."""
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in points])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    r = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    bmesh.ops.translate(bm, vec=(0, normal_y * thickness, 0),
                        verts=[v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)])
    return bm


# --- Squelette : Rig_Large, plus les os propres au démon -----------------------------------------

EXTRA = []   # [nom, parent, tête, queue]
FLAMES = []  # os des flammes, animés par demon_actions.secondary


def bone(name, parent, head, tail):
    if name not in [b[0] for b in EXTRA]:
        EXTRA.append([name, parent, list(head), list(tail)])
    return name


# --- Morceaux ------------------------------------------------------------------------------------

CHUNKS = []


def add(bm, part, col, skin, pair=False, bevel=0.0, sharp=48.0):
    """Enregistre un morceau. `part` : maillage final (« % » : Left / Right) ; `skin` : os, ou
    fonction position -> {os: poids} ; `pair` : ajoute le symétrique (côté droit)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(col)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    ob = bpy.data.objects.new(f"{part}_{col}", me)
    bpy.context.scene.collection.objects.link(ob)
    if bevel > 0.0:
        bv = ob.modifiers.new("Bevel", "BEVEL")
        bv.width = bevel
        bv.segments = 2
        bv.limit_method = "ANGLE"
        bv.angle_limit = math.radians(30.0)
    CHUNKS.append({"obj": ob, "part": part, "col": col, "skin": skin, "pair": pair, "sharp": sharp})


def add_flame(name, parent, part, base, direction, height, r, bend=(0, 0, 0), pair=False):
    p = Vector(base)
    b = bone(name, parent, p, p + Vector(direction).normalized() * 0.3)
    FLAMES.append(b)
    if pair:
        m = Vector((-1, 1, 1))
        d = Vector(direction).normalized() * 0.3
        FLAMES.append(bone(_swap_side(name), _swap_side(parent), p * m, (p + d) * m))
    add(flame(base, direction, height, r, bend), part, "FLAME", b, pair=pair)


def skin_torso(co):
    chest = _ramp(co.z, 1.95, 2.35)
    hips = 1.0 - _ramp(co.z, 1.30, 1.65)
    return {"chest": chest, "hips": hips, "spine": max(0.0, 1.0 - chest - hips)}


def skin_arm(co):
    low = _ramp(co.x, 1.36, 1.56)
    return {"upperarm.l": 1.0 - low, "lowerarm.l": low}


def skin_leg(co):
    low = 1.0 - _ramp(co.z, 0.60, 0.80)
    return {"upperleg.l": 1.0 - low, "lowerleg.l": low}


def build_body():
    B = "Body"
    add(loft([{"t": 1.02, "r": (0.46, 0.40)}, {"t": 1.25, "r": (0.64, 0.52)}, {"t": 1.60, "r": (0.66, 0.52)},
              {"t": 2.00, "r": (0.84, 0.58)}, {"t": 2.40, "r": (1.04, 0.70)}, {"t": 2.78, "r": (1.02, 0.72)},
              {"t": 3.08, "r": (0.78, 0.62)}, {"t": 3.26, "r": (0.46, 0.42)}], segs=18, cap1=0.05), B, "SKIN", skin_torso)
    add(ball((0.44, -0.50, 2.56), (0.48, 0.30, 0.36), rot=(0, 8, 0)), B, "SKIN", "chest", pair=True)
    for z, w, y in ((2.11, 0.46, -0.47), (1.83, 0.43, -0.44), (1.56, 0.39, -0.43)):
        add(ball((0, y, z), (w, 0.19, 0.185)), B, "BELLY", skin_torso)
    # Cœur de braise entre les pectoraux.
    add(box((0, -0.80, 2.58), (0.13, 0.05, 0.13), rot=(0, 45, 0)), B, "EMBER", "chest", bevel=0.03)
    add(box((0, -0.765, 2.58), (0.185, 0.05, 0.185), rot=(0, 45, 0)), B, "GOLD", "chest", bevel=0.03)
    # Baudrier de cuir, de l'épaule à la taille.
    for s in (1, -1):
        add(sweep([(0.80 * s, 0.10, 3.12), (0.62 * s, -0.55, 2.95), (0.20 * s, -0.80, 2.66)], [0.10, 0.11, 0.09],
                  n=8, segs=8, flat=0.55), B, "LEATHER", "chest")
    # Ceinture, boucle, pagne.
    add(loft([{"t": 1.20, "r": (0.70, 0.58), "sq": 0.9}, {"t": 1.44, "r": (0.73, 0.60), "sq": 0.9}], segs=18),
        B, "LEATHER", "hips", bevel=0.03)
    add(tube((0, -0.55, 1.32), (0, -0.70, 1.32), 0.25, segs=14), B, "GOLD", "hips", bevel=0.03)
    add(tube((0, -0.66, 1.32), (0, -0.74, 1.32), 0.13, segs=12), B, "EMBER", "hips", bevel=0.02)
    for sy, name in ((-1, "cloth.f"), (1, "cloth.b")):
        bone(name, "hips", (0, 0.56 * sy, 1.28), (0, 0.60 * sy, 0.9))
        y = 0.58 * sy
        add(loft([{"t": 1.30, "c": (0, y), "r": (0.40, 0.05), "sq": 0.5}, {"t": 0.95, "c": (0, y * 1.06), "r": (0.38, 0.05), "sq": 0.5},
                  {"t": 0.62, "c": (0, y * 1.10), "r": (0.32, 0.05), "sq": 0.5}, {"t": 0.42, "c": (0, y * 1.10), "r": (0.03, 0.04)}],
                 segs=12), B, "CLOTH", name)
    # Queue, terminée par une flamme.
    tail = [(0, 0.42, 1.34), (0, 0.98, 1.02), (0, 1.48, 0.92), (0, 1.88, 1.22)]
    for k in range(3):
        bone(f"tail.{k + 1}", "hips" if k == 0 else f"tail.{k}", tail[k], tail[k + 1])

    def skin_tail(co):
        a, b = _ramp(co.y, 0.85, 1.12), _ramp(co.y, 1.35, 1.60)
        return {"tail.1": 1 - a, "tail.2": a - b, "tail.3": b}
    add(sweep(tail, [0.24, 0.17, 0.12, 0.08], n=10), B, "SKIN", skin_tail)
    add_flame("flame.tail", "tail.3", B, (0, 1.84, 1.14), (0, 0.35, 1), 0.72, 0.21, (0, 0.10, 0))
    build_wings()


def build_wings():
    B = "Body"
    root, elbow = Vector((0.34, 0.58, 2.72)), Vector((0.98, 0.98, 3.50))
    tips = [Vector((1.98, 1.02, 3.22)), Vector((1.72, 1.04, 2.46)), Vector((1.14, 0.96, 1.98))]
    for s, m in (("l", 1), ("r", -1)):
        f = Vector((m, 1, 1))
        bone(f"wing.{s}", "chest", root * f, elbow * f)
        bone(f"wingtip.{s}", f"wing.{s}", elbow * f, tips[1] * f)

    def skin(co):
        out = _ramp((co - root).dot((tips[0] - root).normalized()), 0.55, 1.05)
        return {"wing.l": 1 - out, "wingtip.l": out}
    add(sweep([root, root.lerp(elbow, 0.5) + Vector((-0.06, 0.05, 0.06)), elbow], [0.15, 0.11, 0.10], n=6), B, "SKIN_DARK", "wing.l", pair=True)
    for t in tips:
        mid = elbow.lerp(t, 0.5) + Vector((0.08, 0.03, 0.10))
        add(sweep([elbow, mid, t], [0.09, 0.065, 0.0], n=6, segs=6), B, "SKIN_DARK", skin, pair=True)
    add(spike(elbow, elbow + Vector((0.04, 0.02, 0.36)), 0.09, (0.05, 0, 0)), B, "TOOTH", "wing.l", pair=True)

    def notch(a, b, k):
        return a.lerp(b, 0.5).lerp(elbow, k)
    outline = [root + Vector((0, 0, -0.06)), elbow, elbow.lerp(tips[0], 0.5) + Vector((0.06, 0.02, 0.07)), tips[0], notch(tips[0], tips[1], 0.28),
               tips[1], notch(tips[1], tips[2], 0.28), tips[2], tips[2].lerp(root, 0.5).lerp(elbow, 0.22)]
    add(plate(outline, 1.0), B, "CLOTH", skin, pair=True, sharp=30)


def build_head():
    H = "Head"
    bone("jaw", "head", (0, -0.12, 3.36), (0, -0.70, 3.24))
    bone("Sort.Bouche", "head", (0, -0.86, 3.36), (0, -1.16, 3.36))  # d'où part le Souffle infernal
    add(ball((0, -0.24, 3.66), (0.53, 0.55, 0.48)), H, "SKIN", "head")
    add(ball((0.30, -0.46, 3.46), (0.25, 0.28, 0.19)), H, "SKIN", "head", pair=True)
    add(box((0, -0.77, 3.52), (0.135, 0.09, 0.09)), H, "SKIN", "head", bevel=0.05)
    # Arcades en V au-dessus des yeux de braise.
    add(box((0.235, -0.70, 3.83), (0.27, 0.13, 0.085), rot=(0, -20, 14)), H, "SKIN_DARK", "head", pair=True, bevel=0.05)
    add(ball((0.235, -0.715, 3.68), (0.135, 0.06, 0.085), rot=(0, -16, 14)), H, "EMBER", "head", pair=True)
    # Gueule : braises au fond, mâchoire lourde en avant, deux défenses.
    add(ball((0, -0.42, 3.36), (0.40, 0.38, 0.10)), H, "EMBER", "head")
    add(ball((0, -0.44, 3.20), (0.50, 0.47, 0.19)), H, "SKIN_DARK", "jaw")
    add(box((0, -0.88, 3.14), (0.17, 0.07, 0.10)), H, "SKIN_DARK", "jaw", bevel=0.06)
    add(spike((0.30, -0.80, 3.24), (0.35, -0.90, 3.64), 0.095, (0.05, -0.03, 0)), H, "TOOTH", "jaw", pair=True)
    add(spike((0.11, -0.87, 3.26), (0.11, -0.90, 3.42), 0.055), H, "TOOTH", "jaw", pair=True)
    add(spike((0.46, -0.14, 3.62), (0.92, 0.10, 3.74), 0.14, (0, 0, 0.05)), H, "SKIN", "head", pair=True)
    # Cornes de taureau, cerclées d'or.
    horn = [(0.34, -0.22, 3.92), (0.80, -0.22, 4.08), (1.12, -0.30, 4.42), (1.02, -0.46, 4.92)]
    add(sweep(horn, [0.215, 0.20, 0.14, 0.0], n=11, segs=10), H, "HORN", "head", pair=True)
    add(tube((0.52, -0.22, 3.99), (0.64, -0.22, 4.03), 0.235, segs=12), H, "GOLD", "head", pair=True, bevel=0.03)
    # Crinière de flammes : du front à la nuque, puis le haut du dos.
    add_flame("flame.top", "head", H, (0, -0.18, 3.98), (0, 0.18, 1), 1.12, 0.32, (0, 0.18, 0))
    add_flame("flame.side.l", "head", H, (0.24, -0.02, 3.95), (0.22, 0.30, 1), 0.80, 0.25, (0.06, 0.14, 0), pair=True)
    add_flame("flame.back", "head", H, (0, 0.22, 3.86), (0, 0.70, 1), 0.92, 0.30, (0, 0.06, 0.16))
    add_flame("flame.nape", "head", H, (0, 0.32, 3.52), (0, 1, 0.62), 0.74, 0.25, (0, 0, 0.18))
    add_flame("flame.spine", "chest", "Body", (0, 0.56, 3.06), (0, 1, 0.75), 0.58, 0.21, (0, 0, 0.14))


def build_limbs():
    A, L, z = "Arm%", "Leg%", 2.66
    c = (0.0, z)
    add(ball((1.06, 0.0, 2.70), (0.43, 0.43, 0.42)), A, "SKIN", "upperarm.l", pair=True)
    add(loft([{"t": 0.95, "c": c, "r": (0.33, 0.33)}, {"t": 1.25, "c": c, "r": (0.35, 0.35)}, {"t": 1.48, "c": c, "r": (0.27, 0.27)},
              {"t": 1.72, "c": c, "r": (0.36, 0.36)}, {"t": 2.20, "c": c, "r": (0.27, 0.27)}], axis="x", segs=12), A, "SKIN", skin_arm, pair=True)
    # Brassard de fer noir bordé d'or.
    add(loft([{"t": 1.70, "c": c, "r": (0.43, 0.43)}, {"t": 2.14, "c": c, "r": (0.355, 0.355)}], axis="x", segs=12),
        A, "ARMOR", "lowerarm.l", pair=True, bevel=0.03)
    for t, r in ((1.70, 0.465), (2.14, 0.39)):
        add(loft([{"t": t - 0.05, "c": c, "r": (r, r)}, {"t": t + 0.05, "c": c, "r": (r, r)}], axis="x", segs=12),
            A, "GOLD", "lowerarm.l", pair=True, bevel=0.025)
    add(spike((1.92, 0.30, z + 0.10), (1.86, 0.78, z + 0.16), 0.12), A, "TOOTH", "lowerarm.l", pair=True)
    # Poing : paume, quatre doigts repliés, pouce, griffes.
    add(box((2.46, 0.0, z - 0.02), (0.25, 0.31, 0.22)), A, "SKIN_DARK", "hand.l", pair=True, bevel=0.10)
    for y in (-0.24, -0.08, 0.08, 0.24):
        add(box((2.72, y, z - 0.03), (0.13, 0.078, 0.20)), A, "SKIN_DARK", "hand.l", pair=True, bevel=0.055)
        add(spike((2.72, y, z - 0.19), (2.52, y, z - 0.33), 0.06), A, "HORN", "hand.l", pair=True)
    add(box((2.50, -0.34, z - 0.12), (0.18, 0.09, 0.10), rot=(0, 20, 0)), A, "SKIN_DARK", "hand.l", pair=True, bevel=0.055)
    # Épaulières : posées vers le cou, elles coiffent l'épaule une fois le bras baissé.
    dome = Matrix.Translation((1.02, 0.0, 2.76)) @ Matrix.Rotation(math.radians(-14), 4, "Y")

    def on_dome(bm):
        bmesh.ops.transform(bm, matrix=dome, verts=bm.verts[:])
        return bm
    add(on_dome(loft([{"t": 0.02, "r": (0.58, 0.60)}, {"t": 0.24, "r": (0.54, 0.56)}, {"t": 0.42, "r": (0.38, 0.40)},
                      {"t": 0.51, "r": (0.16, 0.17)}], segs=14, cap1=0.03)), A, "ARMOR", "upperarm.l", pair=True)
    add(on_dome(loft([{"t": -0.05, "r": (0.625, 0.645)}, {"t": 0.07, "r": (0.625, 0.645)}], segs=14)), A, "GOLD", "upperarm.l", pair=True, bevel=0.03)
    add(on_dome(spike((0, 0, 0.44), (0.10, 0, 1.00), 0.17, (-0.05, 0, 0))), A, "TOOTH", "upperarm.l", pair=True)
    for y in (0.30, -0.30):
        add(on_dome(spike((0.16, y, 0.32), (0.34, y * 1.7, 0.72), 0.125)), A, "TOOTH", "upperarm.l", pair=True)
    # Jambes : cuisses épaisses, jarrets poilus, sabots, flammèches aux chevilles.
    x = 0.40
    add(loft([{"t": 1.32, "c": (x * 0.9, 0), "r": (0.36, 0.40)}, {"t": 1.02, "c": (x, 0), "r": (0.41, 0.44)},
              {"t": 0.72, "c": (x, -0.02), "r": (0.32, 0.34)}, {"t": 0.45, "c": (x, 0.03), "r": (0.27, 0.29)}], segs=12), L, "SKIN", skin_leg, pair=True)
    add(loft([{"t": 0.66, "c": (x, 0.02), "r": (0.31, 0.33)}, {"t": 0.42, "c": (x, 0.03), "r": (0.36, 0.38)},
              {"t": 0.22, "c": (x, 0.02), "r": (0.41, 0.43)}, {"t": 0.17, "c": (x, 0.02), "r": (0.30, 0.32)}], segs=10), L, "FUR", "lowerleg.l", pair=True)
    add(loft([{"t": 0.0, "c": (x, -0.10), "r": (0.35, 0.34, 0.44), "sq": 0.8}, {"t": 0.12, "c": (x, -0.09), "r": (0.34, 0.33, 0.42), "sq": 0.8},
              {"t": 0.30, "c": (x, -0.03), "r": (0.27, 0.27, 0.30), "sq": 0.9}], segs=12), L, "HOOF", "foot.l", pair=True, bevel=0.03)
    add_flame("flame.hoof.l", "lowerleg.l", L, (x + 0.24, 0.24, 0.30), (0.45, 0.75, 1), 0.52, 0.15, (0.02, 0.06, 0.04), pair=True)


def build_sword():
    """Large lame d'obsidienne au tranchant chauffé à blanc, tenue dans le poing droit, pointe vers l'avant."""
    A, h = "ArmRight", "hand.r"
    x, z = -2.60, 2.62
    c = (x, z)
    add(tube((x, 0.42, z), (x, -0.46, z), 0.085, segs=10), A, "LEATHER", h)
    add(ball((x, 0.50, z), (0.15, 0.15, 0.15)), A, "GOLD", h)
    add(box((x, -0.50, z), (0.40, 0.10, 0.13)), A, "ARMOR", h, bevel=0.05)
    for s in (1, -1):
        add(spike((x + 0.34 * s, -0.50, z), (x + 0.66 * s, -0.78, z), 0.12, (0.06 * s, 0.04, 0)), A, "GOLD", h)
    edge = [(-0.56, 0.27), (-1.20, 0.33), (-2.05, 0.43), (-2.35, 0.40), (-2.95, 0.02)]
    add(loft([{"t": y, "c": c, "r": (w, 0.055 if w > 0.1 else 0.01)} for y, w in edge], axis="y", segs=4), A, "EMBER", h, sharp=20)
    add(loft([{"t": y, "c": c, "r": (max(w - 0.10, 0.02), 0.115 if w > 0.1 else 0.02)} for y, w in edge[:-1] + [(-2.72, 0.12)]],
             axis="y", segs=4), A, "ARMOR", h, sharp=20)
    for k, (y, ht) in enumerate(((-1.05, 0.50), (-1.65, 0.66), (-2.25, 0.56))):
        add_flame(f"flame.sword{k + 1}", h, A, (x + 0.26 + 0.04 * k, y, z), (1, 0.75, 0), ht, 0.15, (0.04, 0.12, 0))
    bone("Sort.Lame", h, (x, -2.95, z), (x, -3.25, z))


# --- Assemblage ----------------------------------------------------------------------------------

def finalize(mats, rig):
    """Applique les biseaux, pose les UV (teinte, dégradé) et les poids, crée les symétriques, puis
    joint les morceaux par partie, à la manière des modèles KayKit."""
    deps = bpy.context.evaluated_depsgraph_get()
    parts = {}
    for ch in CHUNKS:
        glow = ch["col"] in GLOWING
        for mirror in ((False, True) if ch["pair"] else (False,)):
            me = bpy.data.meshes.new_from_object(ch["obj"].evaluated_get(deps), preserve_all_data_layers=True, depsgraph=deps)
            bm = bmesh.new()
            bm.from_mesh(me)
            for e in bm.edges:
                if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(ch["sharp"]):
                    e.smooth = False
            bm.to_mesh(me)
            bm.free()
            grad = me.attributes.get(GRAD)
            zs = [v.co.z for v in me.vertices]
            z0, dz = min(zs), max(max(zs) - min(zs), 1e-5)
            ts = [a.value for a in grad.data] if grad else [(z - z0) / dz for z in zs]
            if grad:
                me.attributes.remove(me.attributes[GRAD])
            uv = me.uv_layers.new(name="UVMap")
            u = (COL[ch["col"]] + 0.5) / len(PALETTE)
            for loop in me.loops:
                uv.data[loop.index].uv = (u, 0.05 + 0.90 * min(max(ts[loop.vertex_index], 0.0), 1.0))
            me.materials.append(mats[glow])
            ob = bpy.data.objects.new(ch["obj"].name, me)
            bpy.context.scene.collection.objects.link(ob)
            for v in me.vertices:
                weights = ch["skin"](v.co) if callable(ch["skin"]) else {ch["skin"]: 1.0}
                total = sum(weights.values())
                for b, w in weights.items():
                    if w > 1e-3:
                        b = _swap_side(b) if mirror else b
                        (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)).add([v.index], w / total, "REPLACE")
            if mirror:
                me.transform(Matrix.Scale(-1.0, 4, (1.0, 0.0, 0.0)))
                me.flip_normals()
            parts.setdefault(ch["part"].replace("%", "Right" if mirror else "Left"), []).append(ob)
    for ch in CHUNKS:
        bpy.data.objects.remove(ch["obj"])
    out = []
    for part, objs in parts.items():
        objs.sort(key=lambda o: o.data.materials[0].name != mats[False].name)
        with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs, object=objs[0]):
            bpy.ops.object.join()
        ob = objs[0]
        ob.name = ob.data.name = f"{NAME}_{part}"
        ob.parent = rig
        ob.modifiers.new("Armature", "ARMATURE").object = rig
        out.append(ob)
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = os.path.abspath(argv[argv.index("--out") + 1]) if "--out" in argv else HERE
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = G.FPS
    sc.unit_settings.system = "METRIC"
    mats = make_materials(out_dir)
    build_body()
    build_head()
    build_limbs()
    build_sword()
    rig = G.build_armature("Rig_Large", EXTRA)
    for b in rig.data.bones:
        b.use_deform = not b.name.startswith("Sort.")
    meshes = finalize(mats, rig)
    print("DEMON sommets :", sum(len(m.data.vertices) for m in meshes), "os :", len(rig.data.bones))
    if "--render" in argv:
        G.render_turnaround(os.path.join(out_dir, "renders"), "model", yaws=(-30, 0, 90, 160), dist=15.0, target=(0, 0, 2.3))
    import demon_anim
    demon_anim.build(rig, meshes, out_dir, argv)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, NAME + ".blend"))


if __name__ == "__main__":
    # Le script est aussi le module « build_demon » que demon_anim importe : une seule instance.
    sys.modules["build_demon"] = sys.modules["__main__"]
    main()
