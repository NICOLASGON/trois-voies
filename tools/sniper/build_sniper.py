"""Tireur embusqué (« Sniper »), héros de « Trois Voies ».

Construit le modèle entièrement par script dans Blender, sur le squelette des personnages KayKit
de taille normale (« Rig_Medium », repris du Rogue avec ses animations) :

    blender -b --python build_sniper.py -- [--out DOSSIER] [--render] [--sheets] [--video] [--no-export]

Le personnage : capuche kaki, visage masqué derrière un filet de camouflage, lunette de vision
nocturne, tenue de feuillage (collerette et jupe de feuilles), gilet à poches, fusil à lunette.
Le style suit les modèles KayKit : volumes trapus, peu de polygones, ombrage lissé, couleurs prises
dans une petite texture de dégradés verticaux.

Fichiers produits dans le dossier de sortie (par défaut : celui du script) :
    Sniper.blend   scène Blender (modèle, squelette, animations KayKit pour l'aperçu)
    Sniper.glb     modèle exporté pour Godot, avec ses animations propres (voir sniper_actions.py) ;
                   le jeu emprunte les autres à KayKit
    renders/       images de contrôle (--render, --sheets, --video)
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

NAME = "Sniper"
FPS = 30
HERE = os.path.dirname(os.path.abspath(__file__))
RIG_SOURCE = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "characters", "Rogue_Hooded.glb"))
RIFLE_SLOT = "2H_Crossbow"  # accessoire KayKit dont le fusil reprend la place dans la main droite
RIFLE_NAME = "SniperRifle"
RIFLE_SCALE = (1.4, 1.12, 1.3)  # épaisseur, longueur, hauteur : armes trapues comme celles de KayKit
TEX_NAME = "sniper_texture"
TEX_SIZE = 256
Z = Vector((0.0, 0.0, 1.0))

# --- Texture : colonnes de dégradés verticaux (clair en haut) ------------------------------------
PALETTE = [
    ("HOOD", (0.62, 0.59, 0.38), (0.39, 0.38, 0.24)),       # toile kaki de la capuche
    ("VEST", (0.47, 0.48, 0.27), (0.29, 0.31, 0.18)),       # gilet olive
    ("LEAF", (0.47, 0.64, 0.29), (0.24, 0.40, 0.19)),       # feuillage clair
    ("LEAF_DARK", (0.31, 0.47, 0.23), (0.16, 0.28, 0.15)),  # feuillage sombre
    ("MASK", (0.27, 0.32, 0.19), (0.14, 0.18, 0.12)),       # cagoule
    ("CLOTH", (0.25, 0.27, 0.26), (0.13, 0.14, 0.14)),      # manches et chemise sombres
    ("SKIN", (0.97, 0.76, 0.60), (0.82, 0.58, 0.44)),
    ("GLOVE", (0.44, 0.43, 0.25), (0.27, 0.28, 0.16)),
    ("PANTS", (0.43, 0.32, 0.25), (0.26, 0.19, 0.15)),
    ("BOOT", (0.42, 0.41, 0.23), (0.25, 0.25, 0.14)),
    ("METAL", (0.58, 0.62, 0.66), (0.34, 0.37, 0.41)),
    ("METAL_DARK", (0.31, 0.33, 0.36), (0.15, 0.16, 0.18)),
    ("WOOD", (0.62, 0.37, 0.23), (0.39, 0.22, 0.14)),
    ("WRAP", (0.96, 0.83, 0.67), (0.76, 0.61, 0.46)),       # bande de toile du fût
    ("NET", (0.45, 0.37, 0.27), (0.29, 0.23, 0.17)),        # filet de camouflage
    ("SOLE", (0.20, 0.19, 0.16), (0.10, 0.10, 0.09)),
]
COL = {name: i for i, (name, _, _) in enumerate(PALETTE)}
TEX_COLS = len(PALETTE)
LENS_GREEN = (0.22, 0.95, 0.18)
LENS_BLUE = (0.30, 0.62, 1.0)


def make_texture(out_dir):
    """Texture de dégradés : une colonne par teinte, claire en haut, sombre en bas."""
    img = bpy.data.images.new(TEX_NAME, TEX_SIZE, TEX_SIZE, alpha=False)
    img.colorspace_settings.name = "sRGB"
    px = [0.0] * (TEX_SIZE * TEX_SIZE * 4)
    col_w = TEX_SIZE // TEX_COLS
    for y in range(TEX_SIZE):
        t = y / (TEX_SIZE - 1)
        t = t * t * (3 - 2 * t)
        for x in range(TEX_SIZE):
            _, top, bottom = PALETTE[min(x // col_w, TEX_COLS - 1)]
            i = (y * TEX_SIZE + x) * 4
            for k in range(3):
                px[i + k] = bottom[k] + (top[k] - bottom[k]) * t
            px[i + 3] = 1.0
    img.pixels.foreach_set(px)
    img.filepath_raw = os.path.join(out_dir, TEX_NAME + ".png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def make_materials(img):
    mats = {}
    for key, name, cull in (("main", "sniper", True), ("net", "sniper_net", False)):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.interpolation = "Linear"
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.85
        bsdf.inputs["Metallic"].default_value = 0.0
        m.use_backface_culling = cull
        mats[key] = m
    for key, name, color, power in (("green", "LensGreen", LENS_GREEN, 0.9), ("blue", "LensBlue", LENS_BLUE, 0.45)):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*color, 1.0)
        b.inputs["Roughness"].default_value = 0.3
        b.inputs["Emission Color"].default_value = (*color, 1.0)
        b.inputs["Emission Strength"].default_value = power
        m.diffuse_color = (*color, 1.0)
        m.use_backface_culling = True
        mats[key] = m
    return mats


# --- Primitives de modélisation ------------------------------------------------------------------

def _sgnpow(v, p):
    return math.copysign(abs(v) ** p, v)


_AXES = {
    "z": lambda a, b, t: Vector((a, b, t)),
    "x": lambda a, b, t: Vector((t, a, b)),
    "y": lambda a, b, t: Vector((a, t, b)),
}


def _ring_points(ring, axis, segs):
    """Section d'un volume de révolution. `ring` : t (position sur l'axe), c (centre dans le plan),
    r (demi-axes : a, b, et b du côté négatif s'il diffère), sq (< 1 : section plus carrée ; sqb : la
    même chose pour le côté b négatif), taper (rétrécit le côté b positif), shear (inclinaison de la
    section), peak (pointe du côté b positif)."""
    ca, cb = ring.get("c", (0.0, 0.0))
    rad = ring["r"]
    ra, rb_pos = rad[0], rad[1]
    rb_neg = rad[2] if len(rad) > 2 else rad[1]
    sq = ring.get("sq", 1.0)
    sqb = ring.get("sqb", sq)
    taper = ring.get("taper", 0.0)
    pts = []
    for k in range(segs):
        ang = 2.0 * math.pi * k / segs
        c, s = math.cos(ang), math.sin(ang)
        if s >= 0:
            pa = ca + ra * (1.0 - taper * s ** 1.5) * _sgnpow(c, sq)
            pb = cb + rb_pos * _sgnpow(s, sq) + ring.get("peak", 0.0) * s ** 6
        else:
            pa = ca + ra * _sgnpow(c, sqb)
            pb = cb + rb_neg * _sgnpow(s, sqb)
        pts.append(_AXES[axis](pa, pb, ring["t"] + ring.get("shear", 0.0) * (pb - cb)))
    return pts


def loft(rings, axis="z", segs=12, cap0=0.0, cap1=0.0, bm=None):
    """Volume tendu sur une suite de sections le long d'un axe. `cap0` / `cap1` : bombé du bouchon de
    chaque bout (0 : plat, None : ouvert)."""
    bm = bm or bmesh.new()
    loops = [[bm.verts.new(p) for p in _ring_points(r, axis, segs)] for r in rings]
    for a, b in zip(loops, loops[1:]):
        for k in range(segs):
            bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
    direction = _AXES[axis](0.0, 0.0, 1.0) * (1.0 if rings[-1]["t"] >= rings[0]["t"] else -1.0)
    for loop, cap, sign in ((loops[0], cap0, -1.0), (loops[-1], cap1, 1.0)):
        if cap is None:
            continue
        center = sum((v.co for v in loop), Vector()) / segs + direction * (sign * cap)
        cv = bm.verts.new(center)
        for k in range(segs):
            bm.faces.new((loop[k], loop[(k + 1) % segs], cv))
    return bm


def box(center, half, rot=(0, 0, 0), bm=None):
    bm = bm or bmesh.new()
    m = (Matrix.Translation(center) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
         @ Matrix.Diagonal((half[0] * 2, half[1] * 2, half[2] * 2, 1.0)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    return bm


def ball(center, radii, bm=None, detail=2, rot=(0, 0, 0)):
    bm = bm or bmesh.new()
    m = (Matrix.Translation(center) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
         @ Matrix.Diagonal((*radii, 1.0)))
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1.0, matrix=m)
    return bm


def tube(p0, p1, r0, r1=None, segs=8, bm=None):
    """Cylindre (ou cône tronqué) entre deux points."""
    bm = bm or bmesh.new()
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    m = (Matrix.Translation(p0) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
         @ Matrix.Translation((0.0, 0.0, d.length * 0.5)))
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r0,
                          radius2=r0 if r1 is None else r1, depth=d.length, matrix=m)
    return bm


# Contour d'une demi-feuille dentelée : (largeur, position le long de la nervure).
_LEAF = [(0.0, 0.0), (0.50, 0.20), (0.32, 0.38), (0.46, 0.56), (0.23, 0.75), (0.0, 1.0)]


def leaf(bm, base, direction, normal, length, width, fold=0.16, curl=0.22):
    """Feuille pliée le long de sa nervure, de `base` vers `direction`, bombée du côté de `normal`."""
    d = direction.normalized()
    u = d.cross(normal).normalized()
    n = u.cross(d).normalized()

    def point(uu, vv, lift):
        return base + u * (uu * width) + d * (vv * length) + n * (lift - curl * vv * vv * length)

    spine = [bm.verts.new(point(0.0, v, fold * width * math.sin(math.pi * min(v + 0.15, 1.0)) if 0 < v < 1 else 0.0))
             for _, v in _LEAF]
    for side in (1.0, -1.0):
        edge = [spine[0]] + [bm.verts.new(point(side * w, v, 0.0)) for w, v in _LEAF[1:-1]] + [spine[-1]]
        for k in range(len(_LEAF) - 1):
            quad = [spine[k], edge[k], edge[k + 1], spine[k + 1]]
            verts = [v for i, v in enumerate(quad) if v not in quad[:i]]
            if side < 0:
                verts.reverse()
            bm.faces.new(verts)


def leaf_ring(bms, rng, count, center, rx, ry, length, width, tilt, arc=(0.0, 360.0), phase=0.0,
              jitter=0.2, tilt_jitter=9.0, twist=14.0, curl=0.22):
    """Couronne de feuilles pendantes autour d'une ellipse horizontale. `tilt` : 0 = feuille qui pend
    à la verticale, 90 = à l'horizontale vers l'extérieur. `bms` : (maillage clair, maillage sombre)."""
    a0, a1 = arc
    span = count if a1 - a0 >= 360.0 else max(count - 1, 1)
    for k in range(count):
        ang = math.radians(a0 + (a1 - a0) * (k + phase + rng.uniform(-0.2, 0.2)) / span)
        out = Vector((math.cos(ang) / rx, math.sin(ang) / ry, 0.0)).normalized()
        base = Vector(center) + Vector((rx * math.cos(ang), ry * math.sin(ang), 0.0))
        t = math.radians(tilt + rng.uniform(-tilt_jitter, tilt_jitter))
        normal = out * math.cos(t) + Z * math.sin(t)
        direction = out * math.sin(t) - Z * math.cos(t)
        direction = Matrix.Rotation(math.radians(rng.uniform(-twist, twist)), 3, normal) @ direction
        leaf(bms[0] if rng.random() < 0.55 else bms[1], base, direction, normal,
             length * (1.0 + rng.uniform(-jitter, jitter)), width * (1.0 + rng.uniform(-jitter, jitter)), curl=curl)


# --- Morceaux du modèle --------------------------------------------------------------------------

CHUNKS = []  # {"obj", "part", "col", "skin", "mat", "mirror", "zr", "sharp"}


def add(name, bm, part, col, skin, mat="main", bevel=0.0, solid=0.0, pair=False, zr=None, sharp=42.0,
        outward_from=None):
    """Enregistre un morceau : `part` (maillage final auquel il sera joint), `col` (teinte), `skin`
    (os, ou fonction position -> {os: poids}), `pair` (ajoute le symétrique : « % » dans `part` vaut
    Left / Right, les os « .l » deviennent « .r »)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if outward_from is not None:
        # Coque ouverte : vérifie que les normales pointent bien vers l'extérieur.
        c = Vector(outward_from)
        if sum((f.calc_center_median() - c).dot(f.normal) for f in bm.faces) < 0.0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if solid > 0.0:
        sd = ob.modifiers.new("Solidify", "SOLIDIFY")
        sd.thickness = solid
        sd.offset = -1.0
    if bevel > 0.0:
        bv = ob.modifiers.new("Bevel", "BEVEL")
        bv.width = bevel
        bv.segments = 2
        bv.limit_method = "ANGLE"
        bv.angle_limit = math.radians(30.0)
    sides = (("Left", False), ("Right", True)) if pair else ((None, False),)
    for side, mirror in sides:
        CHUNKS.append({"obj": ob, "part": part.replace("%", side) if side else part, "col": COL[col] if col else None,
                       "skin": skin, "mat": mat, "mirror": mirror, "zr": zr, "sharp": sharp})


def _ramp(t, a, b):
    return min(max((t - a) / (b - a), 0.0), 1.0)


def skin_torso(co):
    chest = _ramp(co.z, 0.88, 1.06)
    hips = 1.0 - _ramp(co.z, 0.50, 0.68)
    return {"chest": chest, "hips": hips, "spine": max(0.0, 1.0 - chest - hips)}


def skin_arm(co):
    low = _ramp(co.x, 0.40, 0.505)
    return {"upperarm.l": 1.0 - low, "lowerarm.l": low}


def skin_leg(co):
    low = 1.0 - _ramp(co.z, 0.25, 0.335)
    return {"upperleg.l": 1.0 - low, "lowerleg.l": low}


def skin_foot(co):
    toes = _ramp(-co.y, 0.10, 0.18)
    return {"foot.l": 1.0 - toes, "toes.l": toes}


def build_body():
    rng = random.Random(7)
    B = "Body"
    # Chemise sombre : bassin, ventre, torse, base du cou.
    add("torso", loft([
        {"t": 0.42, "r": (0.27, 0.23)}, {"t": 0.52, "r": (0.33, 0.28)}, {"t": 0.72, "r": (0.345, 0.295)},
        {"t": 0.95, "r": (0.33, 0.285)}, {"t": 1.10, "r": (0.30, 0.26)}, {"t": 1.22, "r": (0.22, 0.20)},
        {"t": 1.28, "r": (0.16, 0.15)}], segs=12), B, "CLOTH", skin_torso)
    # Gilet à poches, un peu plus carré.
    add("vest", loft([
        {"t": 0.66, "r": (0.375, 0.325), "sq": 0.8}, {"t": 0.74, "r": (0.39, 0.34), "sq": 0.8},
        {"t": 0.96, "r": (0.375, 0.33), "sq": 0.8}, {"t": 1.10, "r": (0.34, 0.30), "sq": 0.85},
        {"t": 1.18, "r": (0.28, 0.25), "sq": 0.9}], segs=12), B, "VEST", skin_torso)
    add("belt", loft([{"t": 0.585, "r": (0.365, 0.315), "sq": 0.85}, {"t": 0.665, "r": (0.38, 0.33), "sq": 0.85}],
                     segs=12), B, "SOLE", "hips", bevel=0.012)
    add("pouch_front", box((0.0, -0.345, 0.87), (0.20, 0.05, 0.125)), B, "HOOD", "spine", bevel=0.03)
    add("pouch_flap", box((0.0, -0.375, 0.955), (0.21, 0.035, 0.045)), B, "VEST", "spine", bevel=0.02)
    bm = box((0.305, -0.21, 0.80), (0.075, 0.055, 0.10), rot=(0, 0, -32))
    box((0.335, -0.235, 0.93), (0.018, 0.018, 0.06), rot=(0, 0, -32), bm=bm)
    add("radio", bm, B, "METAL_DARK", "spine", bevel=0.02)
    add("pouch_side", box((-0.30, -0.215, 0.80), (0.07, 0.05, 0.085), rot=(0, 0, 32)), B, "GLOVE", "spine", bevel=0.025)
    # Jupe de feuilles sous le gilet (deux rangs).
    light, dark = bmesh.new(), bmesh.new()
    leaf_ring((light, dark), rng, 13, (0, 0, 0.68), 0.385, 0.335, 0.30, 0.29, 26)
    leaf_ring((light, dark), rng, 11, (0, 0, 0.62), 0.35, 0.30, 0.25, 0.27, 12, phase=0.5)
    add("skirt_light", light, B, "LEAF", "hips", solid=0.022)
    add("skirt_dark", dark, B, "LEAF_DARK", "hips", solid=0.022)
    # Collerette de feuilles sur les épaules (deux rangs), sous la capuche.
    light, dark = bmesh.new(), bmesh.new()
    leaf_ring((light, dark), rng, 12, (0, 0, 1.19), 0.31, 0.275, 0.36, 0.30, 46)
    leaf_ring((light, dark), rng, 9, (0, 0.01, 1.27), 0.22, 0.20, 0.31, 0.27, 62, phase=0.5)
    add("mantle_light", light, B, "LEAF", "chest", solid=0.022)
    add("mantle_dark", dark, B, "LEAF_DARK", "chest", solid=0.022)


def build_head():
    rng = random.Random(21)
    H = "Head"
    # Cagoule sombre : le visage reste dans l'ombre de la capuche.
    add("mask", ball((0, 0.0, 1.66), (0.42, 0.40, 0.43)), H, "MASK", "head")
    # Capuche : volume tendu d'arrière en avant, ouvert sur le visage, bord qui avance en haut.
    c = (0.0, 1.66)
    add("hood", loft([
        {"t": 0.58, "c": (0, 1.86), "r": (0.09, 0.10, 0.10)},
        {"t": 0.52, "c": (0, 1.76), "r": (0.30, 0.33, 0.34), "sq": 0.9, "sqb": 0.7, "taper": 0.15},
        {"t": 0.36, "c": (0, 1.70), "r": (0.48, 0.55, 0.47), "sq": 0.9, "sqb": 0.6, "taper": 0.22, "peak": 0.05},
        {"t": 0.10, "c": c, "r": (0.575, 0.66, 0.50), "sq": 0.9, "sqb": 0.55, "taper": 0.26, "peak": 0.05},
        {"t": -0.18, "c": c, "r": (0.585, 0.67, 0.50), "sq": 0.9, "sqb": 0.55, "taper": 0.27, "peak": 0.03},
        {"t": -0.40, "c": c, "r": (0.555, 0.645, 0.485), "sq": 0.9, "sqb": 0.55, "taper": 0.28, "shear": -0.08},
        {"t": -0.535, "c": c, "r": (0.47, 0.575, 0.43), "sq": 0.9, "sqb": 0.6, "taper": 0.30, "shear": -0.16}],
        axis="y", segs=18, cap0=0.03, cap1=None), H, "HOOD", "head", solid=0.05, outward_from=(0, 0, 1.69))
    # Filet de camouflage tendu devant le visage, qui retombe sur la poitrine.
    add("net", build_net(), H, "NET", "head", mat="net")
    # Franges de feuilles : sous le bord de la capuche et sur son sommet.
    light, dark = bmesh.new(), bmesh.new()
    for k in range(9):
        ang = math.radians(14 + 152 * k / 8 + rng.uniform(-5, 5))
        sn = math.sin(ang)
        base = Vector((0.445 * (1.0 - 0.30 * sn ** 1.5) * math.cos(ang), -0.52 - 0.085 * sn, 1.66 + 0.535 * sn ** 0.9))
        direction = Vector((-0.55 * math.cos(ang) + rng.uniform(-0.2, 0.2), -0.05, -1.0))
        leaf(light if rng.random() < 0.5 else dark, base, direction, Vector((0, -1, 0.25)),
             0.22 * (1 + rng.uniform(-0.2, 0.25)), 0.20, curl=0.05)
    # Feuillage posé sur le sommet et l'arrière de la capuche (lisible depuis la caméra du jeu).
    for k in range(11):
        ang = math.radians(360 * k / 11 + rng.uniform(-12, 12))
        out = Vector((math.cos(ang), math.sin(ang), 0.0))
        back = max(out.y, 0.0)
        base = Vector((0.08 * out.x, -0.02 + 0.08 * out.y, 2.385 - 0.03 * back))
        leaf(light if k % 2 else dark, base, out - Z * (0.10 + 0.30 * back), Z + out * 0.3,
             (0.36 + 0.10 * back) * (1 + rng.uniform(-0.15, 0.2)), 0.31, curl=0.30 + 0.25 * back)
    add("hood_leaves_light", light, H, "LEAF", "head", solid=0.02)
    add("hood_leaves_dark", dark, H, "LEAF_DARK", "head", solid=0.02)
    build_goggles()


def _net_y(x, z):
    """Surface du filet : bombée devant le visage, puis qui pend vers l'avant sous le menton."""
    y = -0.465 + 0.16 * (x / 0.45) ** 2
    if z < 1.30:
        y -= 0.20 * (1.30 - z) + 0.08 * (x / 0.45) ** 2 * _ramp(1.30 - z, 0.0, 0.15)
    return y


def _net_inside(x, z):
    if (x / 0.445) ** 2 + ((z - 1.72) / 0.52) ** 2 < 1.0:
        return True
    bottom = 1.10 + 0.05 * math.sin(x * 31.0) + 0.04 * math.sin(x * 13.0 + 1.0) + 0.10 * (x / 0.4) ** 2
    return abs(x) < 0.33 and bottom < z < 1.45


def build_net(step=0.088, width=0.013):
    """Filet à mailles en losange : rubans plats tendus entre les nœuds d'un quadrillage diagonal."""
    bm = bmesh.new()

    def node(i, j):
        x = (i + j) * step * 0.5
        z = 1.66 + (i - j) * step * 0.5
        return x, z

    n = 16
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            x0, z0 = node(i, j)
            if not _net_inside(x0, z0):
                continue
            for di, dj in ((1, 0), (0, 1)):
                x1, z1 = node(i + di, j + dj)
                if not _net_inside(x1, z1):
                    continue
                d = Vector((x1 - x0, z1 - z0)).normalized()
                side = Vector((-d.y, d.x)) * (width * 0.5)
                quad = []
                for (px, pz), s in (((x0, z0), 1), ((x0, z0), -1), ((x1, z1), -1), ((x1, z1), 1)):
                    qx, qz = px + side.x * s, pz + side.y * s
                    quad.append(bm.verts.new((qx, _net_y(px, pz), qz)))
                bm.faces.new(quad)
    return bm


def build_goggles():
    """Lunette de vision nocturne : boîtier, grand objectif vert, deux petits tubes."""
    H = "Head"
    zc = 1.72
    add("nvg_case", box((0.02, -0.50, zc + 0.01), (0.20, 0.065, 0.105)), H, "METAL_DARK", "head", bevel=0.035)
    bm = tube((-0.035, -0.50, zc), (-0.035, -0.70, zc), 0.118, segs=12)
    tube((-0.035, -0.69, zc), (-0.035, -0.72, zc), 0.128, segs=12, bm=bm)
    tube((-0.14, -0.50, zc + 0.115), (-0.14, -0.60, zc + 0.115), 0.042, bm=bm)
    add("nvg_tubes", bm, H, "METAL", "head", bevel=0.008)
    bm = tube((0.155, -0.50, zc + 0.05), (0.155, -0.645, zc + 0.05), 0.055)
    tube((0.175, -0.50, zc - 0.065), (0.175, -0.62, zc - 0.065), 0.047, bm=bm)
    tube((-0.035, -0.715, zc), (-0.035, -0.728, zc), 0.098, segs=12, bm=bm)
    add("nvg_dark", bm, H, "METAL_DARK", "head", bevel=0.008)
    add("nvg_lens", tube((-0.035, -0.72, zc), (-0.035, -0.736, zc), 0.074, segs=12), H, None, "head", mat="green")


def build_limbs():
    A, L = "Arm%", "Leg%"
    az = 1.107
    c = (0.0, az)
    # Bras (pose en T, le long de x) : manche sombre retroussée, avant-bras nu, gant.
    add("sleeve", loft([
        {"t": 0.16, "c": c, "r": (0.115, 0.115)}, {"t": 0.24, "c": c, "r": (0.13, 0.13)},
        {"t": 0.45, "c": c, "r": (0.13, 0.13)}, {"t": 0.51, "c": c, "r": (0.13, 0.13)},
        {"t": 0.515, "c": c, "r": (0.148, 0.148)}, {"t": 0.60, "c": c, "r": (0.148, 0.148)}],
        axis="x", segs=10), A, "CLOTH", skin_arm, pair=True)
    add("forearm", loft([{"t": 0.58, "c": c, "r": (0.106, 0.106)}, {"t": 0.72, "c": c, "r": (0.106, 0.106)}],
                        axis="x", segs=10), A, "SKIN", "lowerarm.l", pair=True)
    add("cuff", loft([{"t": 0.69, "c": c, "r": (0.137, 0.137)}, {"t": 0.775, "c": c, "r": (0.137, 0.137)}],
                     axis="x", segs=10), A, "BOOT", "wrist.l", pair=True, bevel=0.012)
    bm = box((0.87, 0.0, az - 0.005), (0.115, 0.125, 0.118))
    box((0.83, -0.135, az - 0.01), (0.055, 0.05, 0.055), bm=bm)
    add("glove", bm, A, "GLOVE", "hand.l", pair=True, bevel=0.05)
    # Jambes : pantalon brun, bottes.
    lc = (0.171, 0.0)
    add("pants", loft([
        {"t": 0.60, "c": lc, "r": (0.13, 0.15)}, {"t": 0.42, "c": lc, "r": (0.135, 0.155)},
        {"t": 0.30, "c": lc, "r": (0.13, 0.148)}, {"t": 0.20, "c": lc, "r": (0.125, 0.14)}],
        segs=10), L, "PANTS", skin_leg, pair=True)
    bm = loft([{"t": 0.115, "c": lc, "r": (0.14, 0.158)}, {"t": 0.265, "c": lc, "r": (0.14, 0.158)},
               {"t": 0.27, "c": lc, "r": (0.153, 0.17)}, {"t": 0.305, "c": lc, "r": (0.153, 0.17)}], segs=10)
    add("boot_shaft", bm, L, "BOOT", "lowerleg.l", pair=True)
    add("boot", box((0.171, -0.07, 0.085), (0.135, 0.20, 0.07)), L, "BOOT", skin_foot, pair=True, bevel=0.05)
    add("sole", box((0.171, -0.07, 0.02), (0.142, 0.207, 0.02)), L, "SOLE", skin_foot, pair=True, bevel=0.012)


def build_rifle():
    """Fusil à lunette, dans le repère de l'accessoire tenu en main : canon vers -y, dessus vers +z,
    poignée à l'origine."""
    R = "Rifle"
    rng = random.Random(3)
    # Monture en bois : crosse, poignée, fût.
    add("stock", loft([
        {"t": 0.42, "c": (0, -0.07), "r": (0.036, 0.105), "sq": 0.6},
        {"t": 0.37, "c": (0, -0.065), "r": (0.042, 0.115), "sq": 0.6},
        {"t": 0.22, "c": (0, -0.035), "r": (0.042, 0.078), "sq": 0.6},
        {"t": 0.09, "c": (0, -0.005), "r": (0.038, 0.052), "sq": 0.6},
        {"t": -0.06, "c": (0, 0.005), "r": (0.046, 0.06), "sq": 0.6},
        {"t": -0.70, "c": (0, 0.012), "r": (0.043, 0.05), "sq": 0.6},
        {"t": -0.76, "c": (0, 0.02), "r": (0.034, 0.038), "sq": 0.6}],
        axis="y", segs=8), R, "WOOD", None)
    add("butt_pad", box((0, 0.435, -0.07), (0.038, 0.02, 0.108)), R, "METAL_DARK", None, bevel=0.012)
    # Boîtier de culasse, canon, frein de bouche.
    bm = box((0, -0.14, 0.075), (0.043, 0.22, 0.036))
    tube((0, -0.30, 0.075), (0, -1.28, 0.075), 0.028, segs=10, bm=bm)
    add("action", bm, R, "METAL", None, bevel=0.01)
    bm = tube((0, -1.27, 0.075), (0, -1.40, 0.075), 0.043, segs=10)
    box((0, -0.20, -0.075), (0.03, 0.065, 0.055), bm=bm)                      # chargeur
    tube((-0.04, -0.03, 0.075), (-0.115, -0.03, 0.055), 0.014, bm=bm)         # levier de culasse
    ball((-0.125, -0.03, 0.052), (0.03, 0.03, 0.03), bm=bm, detail=1)
    box((0, -0.03, -0.062), (0.012, 0.055, 0.012), bm=bm)                     # pontet
    add("dark_parts", bm, R, "METAL_DARK", None, bevel=0.008)
    # Lunette : tube, oculaire, objectif évasé, tourelles, colliers, bouchon relevé.
    sz = 0.18
    sc = (0, sz)
    bm = loft([
        {"t": 0.24, "c": sc, "r": (0.062, 0.062)}, {"t": 0.12, "c": sc, "r": (0.062, 0.062)},
        {"t": 0.10, "c": sc, "r": (0.045, 0.045)}, {"t": -0.40, "c": sc, "r": (0.045, 0.045)},
        {"t": -0.50, "c": sc, "r": (0.088, 0.088)}, {"t": -0.68, "c": sc, "r": (0.088, 0.088)}],
        axis="y", segs=12)
    tube((0, -0.15, sz), (0, -0.15, sz + 0.085), 0.03, bm=bm)
    tube((0, -0.15, sz), (-0.085, -0.15, sz), 0.03, bm=bm)
    tube((0, -0.685, sz + 0.19), (0, -0.70, sz + 0.19), 0.092, segs=12, bm=bm)  # bouchon relevé
    box((0, -0.69, sz + 0.095), (0.02, 0.012, 0.018), bm=bm)
    add("scope", bm, R, "METAL_DARK", None, bevel=0.006)
    bm = box((0, 0.02, 0.125), (0.022, 0.03, 0.03))
    box((0, -0.28, 0.125), (0.022, 0.03, 0.03), bm=bm)
    add("scope_rings", bm, R, "METAL", None, bevel=0.008)
    bm = tube((0, -0.675, sz), (0, -0.688, sz), 0.074, segs=12)
    tube((0, 0.238, sz), (0, 0.246, sz), 0.046, segs=12, bm=bm)
    add("scope_lens", bm, R, None, None, mat="blue")
    # Bande de toile autour du fût.
    bm = bmesh.new()
    for k, y in enumerate((-0.40, -0.47, -0.54)):
        loft([{"t": y + 0.036, "c": (0, 0.012), "r": (0.05, 0.057), "sq": 0.7},
              {"t": y + 0.02, "c": (0, 0.012), "r": (0.058, 0.066), "sq": 0.7},
              {"t": y - 0.02, "c": (0, 0.012), "r": (0.058, 0.066), "sq": 0.7},
              {"t": y - 0.036, "c": (0, 0.012), "r": (0.05, 0.057), "sq": 0.7}], axis="y", segs=8, bm=bm)
    add("wrap", bm, R, "WRAP", None)
    # Bipied replié vers l'avant sous le canon.
    bm = box((0, -0.80, 0.03), (0.035, 0.03, 0.022))
    for sx in (1.0, -1.0):
        tube((sx * 0.03, -0.80, 0.02), (sx * 0.075, -1.14, -0.03), 0.013, bm=bm, segs=6)
        box((sx * 0.078, -1.16, -0.033), (0.02, 0.03, 0.02), bm=bm)
    add("bipod", bm, R, "METAL_DARK", None, bevel=0.005)
    # Quelques feuilles nouées sur l'arme.
    light, dark = bmesh.new(), bmesh.new()
    spots = [((0.0, -0.20, sz + 0.05), (0.5, 0.4, -0.3), (0.3, 0, 1)), ((0.0, -0.33, sz + 0.05), (-0.6, -0.3, -0.2), (-0.3, 0, 1)),
             ((0.0, -0.47, 0.07), (0.6, -0.2, -0.5), (0.6, 0, 0.8)), ((0.0, -0.52, 0.07), (-0.5, 0.3, -0.6), (-0.6, 0, 0.8)),
             ((0.0, -0.95, 0.10), (0.4, -0.5, -0.3), (0.2, 0, 1)), ((0.0, 0.22, 0.03), (-0.5, 0.4, -0.3), (-0.4, 0, 1))]
    for k, (base, direction, normal) in enumerate(spots):
        leaf(light if k % 2 else dark, Vector(base), Vector(direction), Vector(normal), 0.20 * (1 + rng.uniform(-0.15, 0.2)),
             0.17, curl=0.25)
    add("rifle_leaves_light", light, R, "LEAF", None, solid=0.016)
    add("rifle_leaves_dark", dark, R, "LEAF_DARK", None, solid=0.016)


# --- Assemblage ----------------------------------------------------------------------------------

def _swap_side(bone):
    if bone.endswith(".l"):
        return bone[:-2] + ".r"
    if bone.endswith(".r"):
        return bone[:-2] + ".l"
    return bone


def finalize(mats, rig):
    """Applique les modificateurs, pose les UV (colonne de teinte, hauteur dans le dégradé) et les
    poids, crée les symétriques, puis joint les morceaux par partie à la manière des modèles KayKit."""
    deps = bpy.context.evaluated_depsgraph_get()
    baked = {}
    parts = {}
    for ch in CHUNKS:
        src = ch["obj"]
        if src.name not in baked:
            me = bpy.data.meshes.new_from_object(src.evaluated_get(deps), preserve_all_data_layers=True, depsgraph=deps)
            bm = bmesh.new()
            bm.from_mesh(me)
            limit = math.radians(ch["sharp"])
            for e in bm.edges:
                if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > limit:
                    e.smooth = False
            bm.to_mesh(me)
            bm.free()
            baked[src.name] = me
        me = baked[src.name].copy()
        ob = bpy.data.objects.new(src.name + ("_R" if ch["mirror"] else ""), me)
        bpy.context.scene.collection.objects.link(ob)
        uv = me.uv_layers.new(name="UVMap")
        zs = [v.co.z for v in me.vertices]
        z0, z1 = ch["zr"] if ch["zr"] else (min(zs), max(zs))
        u = ((ch["col"] if ch["col"] is not None else 0) + 0.5) / TEX_COLS
        for loop in me.loops:
            z = me.vertices[loop.vertex_index].co.z
            t = 0.5 if z1 - z0 < 1e-5 else min(max((z - z0) / (z1 - z0), 0.0), 1.0)
            uv.data[loop.index].uv = (u, 0.08 + 0.84 * t)
        me.materials.append(mats[ch["mat"]])
        skin = ch["skin"]
        if skin is not None:
            groups = {}
            for v in me.vertices:
                weights = skin(v.co) if callable(skin) else {skin: 1.0}
                total = sum(w for w in weights.values() if w > 1e-3)
                for bone, w in weights.items():
                    if w <= 1e-3:
                        continue
                    name = _swap_side(bone) if ch["mirror"] else bone
                    if name not in groups:
                        groups[name] = ob.vertex_groups.new(name=name)
                    groups[name].add([v.index], w / total, "REPLACE")
        if ch["mirror"]:
            me.transform(Matrix.Scale(-1.0, 4, (1.0, 0.0, 0.0)))
            me.flip_normals()
        parts.setdefault(ch["part"], []).append(ob)
    for src in {ch["obj"].name: ch["obj"] for ch in CHUNKS}.values():
        bpy.data.objects.remove(src)
    for me in baked.values():
        bpy.data.meshes.remove(me)
    CHUNKS.clear()
    out = {}
    for part, objs in parts.items():
        objs.sort(key=lambda o: o.data.materials[0].name != mats["main"].name)
        with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs,
                                       object=objs[0]):
            bpy.ops.object.join()
        ob = objs[0]
        ob.name = f"{NAME}_{part}"
        ob.data.name = ob.name
        out[part] = ob
    # Le fusil prend la place de l'arbalète à deux mains du Rogue (même point d'accroche).
    rifle = out.pop("Rifle")
    rifle.data.transform(Matrix.Diagonal((RIFLE_SCALE[0], RIFLE_SCALE[1], RIFLE_SCALE[2], 1.0)))
    slot = bpy.data.objects[RIFLE_SLOT]
    slot.data = rifle.data
    slot.name = RIFLE_NAME
    slot.data.name = RIFLE_NAME
    bpy.data.objects.remove(rifle)
    for ob in out.values():
        ob.parent = rig
        md = ob.modifiers.new("Armature", "ARMATURE")
        md.object = rig
    return list(out.values()), slot


def import_rig():
    """Importe le Rogue de KayKit pour son squelette (Rig_Medium) et ses animations, sans ses maillages."""
    bpy.ops.import_scene.gltf(filepath=RIG_SOURCE, bone_heuristic="BLENDER")
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and ob.name != RIFLE_SLOT:
            bpy.data.objects.remove(ob)
    for pb in rig.pose.bones:
        pb.custom_shape = None
    for act in bpy.data.actions:
        act.use_fake_user = True
    return rig


def set_pose(rig, action=None, frame=0):
    """Met le squelette dans la pose d'une animation KayKit (None : pose de repos, en T)."""
    ad = rig.animation_data or rig.animation_data_create()
    ad.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = Vector()
        pb.scale = Vector((1.0, 1.0, 1.0))
    if action:
        act = bpy.data.actions[action]
        ad.action = act
        try:
            if ad.action_slot is None and len(act.slots):
                ad.action_slot = act.slots[0]
        except Exception:
            pass
    bpy.context.scene.frame_set(frame)


# --- Rendus de contrôle --------------------------------------------------------------------------

def setup_render(size):
    sc = bpy.context.scene
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = engine
            break
        except TypeError:
            continue
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.view_settings.view_transform = "Standard"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("World")
        sc.world.use_nodes = True
        bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
        bg.inputs["Color"].default_value = (0.16, 0.17, 0.19, 1.0)
        bg.inputs["Strength"].default_value = 1.0
        sc.render.film_transparent = False
    if bpy.data.objects.get("ReviewSun") is None:
        for name, energy, color, rot in (("ReviewSun", 3.0, (1.0, 0.96, 0.9), (50, 0, -35)),
                                         ("ReviewFill", 1.3, (0.8, 0.88, 1.0), (60, 0, 140))):
            sun = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
            sun.data.energy = energy
            sun.data.color = color
            sun.rotation_euler = [math.radians(a) for a in rot]
            sc.collection.objects.link(sun)
        floor = bpy.data.meshes.new("ReviewFloor")
        floor.from_pydata([(-400, -400, 0), (400, -400, 0), (400, 400, 0), (-400, 400, 0)], [], [(0, 1, 2, 3)])
        fo = bpy.data.objects.new("ReviewFloor", floor)
        fm = bpy.data.materials.new("ReviewFloor")
        fm.use_nodes = True
        fb = next(n for n in fm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        fb.inputs["Base Color"].default_value = (0.11, 0.115, 0.125, 1.0)
        fb.inputs["Roughness"].default_value = 1.0
        floor.materials.append(fm)
        sc.collection.objects.link(fo)
    cam = bpy.data.objects.get("ReviewCam")
    if cam is None:
        cam = bpy.data.objects.new("ReviewCam", bpy.data.cameras.new("ReviewCam"))
        sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def aim_camera(cam, yaw_deg, dist, target, elev, lens=60):
    a = math.radians(yaw_deg)
    tgt = Vector(target)
    cam.location = tgt + Vector((math.sin(a) * dist, -math.cos(a) * dist, elev))
    cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens


# (nom, animation KayKit, image, angle, distance, cible, hauteur de la caméra)
SHOTS = [
    ("01_face", None, 0, 0, 7.6, (0, 0, 1.15), 0.5, 62),
    ("02_trois_quarts", "Idle", 4, -32, 7.0, (0, -0.1, 1.15), 1.2, 85),
    ("03_visee", "2H_Ranged_Aiming", 10, -38, 7.4, (-0.1, -0.35, 1.15), 1.2, 80),
    ("04_visee_profil", "2H_Ranged_Aiming", 10, 80, 7.6, (0, -0.45, 1.15), 0.6, 72),
    ("05_dos", "Idle", 4, 150, 7.0, (0, 0, 1.15), 1.4, 85),
    ("06_course_vue_jeu", "Running_A", 6, -30, 7.5, (0, -0.2, 0.9), 7.5, 85),
    ("07_visage", None, 0, -14, 5.0, (0, -0.1, 1.62), 0.5, 85),
    ("08_tir", "2H_Ranged_Shoot", 6, 32, 7.2, (0, -0.4, 1.15), 1.4, 80),
]


def render_shots(rig, out_dir, size=(640, 720), only=None):
    import numpy as np
    cam = setup_render(size)
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    tiles = []
    for name, action, frame, yaw, dist, target, elev, lens in SHOTS:
        if only and not any(name.startswith(o) for o in only):
            continue
        set_pose(rig, action, frame)
        aim_camera(cam, yaw, dist, target, elev, lens)
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(sc.render.filepath)
        w, h = im.size
        tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    cols = 4
    while len(tiles) % cols:
        tiles.append(np.zeros_like(tiles[0]))
    rows = [np.concatenate(tiles[i:i + cols], axis=1) for i in range(0, len(tiles), cols)]
    sheet = np.concatenate(rows[::-1], axis=0)  # les lignes d'une image Blender vont de bas en haut
    h, w, _ = sheet.shape
    out = bpy.data.images.new("sheet", w, h, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = os.path.join(out_dir, "planche.png")
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    set_pose(rig)


# --- Programme -----------------------------------------------------------------------------------

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = HERE
    if "--out" in argv:
        out_dir = os.path.abspath(argv[argv.index("--out") + 1])
    os.makedirs(out_dir, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.render.fps = FPS

    rig = import_rig()
    mats = make_materials(make_texture(out_dir))
    build_body()
    build_head()
    build_limbs()
    build_rifle()
    meshes, rifle = finalize(mats, rig)
    stats = [(m.name, len(m.data.vertices), sum(len(p.vertices) - 2 for p in m.data.polygons)) for m in meshes + [rifle]]
    print("SNIPER maillages (sommets, triangles):", stats, "total", sum(s[2] for s in stats), "triangles")

    if "--render" in argv:
        only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
        render_shots(rig, os.path.join(out_dir, "renders"), only=only)
    import sniper_anim
    done = sniper_anim.build(rig, meshes, rifle, out_dir, argv)
    if done:
        sniper_anim.preview(rig, done[0][0])
        sc.frame_start, sc.frame_end = int(done[0][2]), int(done[0][3])
        sc.frame_set(0)
    # Scène laissée prête à consulter : décor des rendus rangé à part, vue 3D en couleurs.
    review = [o for o in sc.collection.objects if o.name.startswith("Review")]
    if review:
        coll = bpy.data.collections.new("Rendu")
        sc.collection.children.link(coll)
        for o in review:
            sc.collection.objects.unlink(o)
            coll.objects.link(o)
        coll.hide_viewport = True
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type == "VIEW_3D":
                    space.shading.type = "SOLID"
                    space.shading.color_type = "TEXTURE"
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, NAME + ".blend"))


if __name__ == "__main__":
    # Le script est aussi le module « build_sniper » que sniper_anim importe : une seule instance.
    sys.path.insert(0, HERE)
    sys.modules["build_sniper"] = sys.modules["__main__"]
    main()
