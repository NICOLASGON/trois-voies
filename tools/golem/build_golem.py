"""Golem de pierre — héros de « Trois Voies ».

Construit le modèle, le squelette, les animations et exporte le .glb, entièrement dans Blender :

    blender -b --python build_golem.py -- [--out DOSSIER] [--render] [--sheets] [--no-export]

Le squelette est celui des grands personnages KayKit (« Rig_Large », 23 os, mêmes noms et mêmes
poses de repos que le Clanker) : le jeu le charge comme les autres héros (CharacterModel).
Le style suit les modèles KayKit : volumes trapus à facettes, arêtes biseautées, ombrage lissé,
couleurs prises dans une petite texture de dégradés verticaux.

Fichiers produits dans le dossier de sortie (par défaut : celui du script) :
    StoneGolem.blend   scène Blender (modèle, squelette de contrôle, animations)
    StoneGolem.glb     modèle exporté pour Godot (texture incluse)
    renders/           images de contrôle (--render, --sheets)
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

NAME = "StoneGolem"
FPS = 30
TEX_NAME = "stonegolem_texture"
TEX_COLS = 8
TEX_SIZE = 256

# --- Squelette « Rig_Large » (KayKit) : nom, parent, tête, queue ---------------------------------
RIG = [
    ["root", None, [0.0, 0.0, 0.0], [0.0, 0.0, 1.041327]],
    ["hips", "root", [0.0, 0.0, 1.041327], [0.0, 0.0, 1.425282]],
    ["upperleg.r", "hips", [-0.34189, 0.0, 1.268501], [-0.34189, -0.015779, 0.69962]],
    ["lowerleg.r", "upperleg.r", [-0.34189, -0.015779, 0.69962], [-0.34189, 0.037172, 0.290474]],
    ["foot.r", "lowerleg.r", [-0.34189, 0.037172, 0.290474], [-0.34189, -0.192786, 0.05198]],
    ["toes.r", "foot.r", [-0.34189, -0.192786, 0.05198], [-0.34189, -0.524086, 0.05198]],
    ["spine", "hips", [0.0, 0.0, 1.425282], [0.0, 0.0, 2.175258]],
    ["chest", "spine", [0.0, 0.0, 2.175258], [0.0, 0.0, 3.190022]],
    ["upperarm.l", "chest", [0.884013, 0.0, 2.673521], [1.463614, 0.033263, 2.673521]],
    ["lowerarm.l", "upperarm.l", [1.463614, 0.033263, 2.673521], [2.086832, 0.0, 2.673521]],
    ["wrist.l", "lowerarm.l", [2.086831, 0.0, 2.673521], [2.264014, 0.0, 2.673521]],
    ["hand.l", "wrist.l", [2.264014, 0.0, 2.673521], [2.532838, 0.0, 2.673521]],
    ["handslot.l", "hand.l", [2.494714, 0.0, 2.535521], [2.494714, -0.268825, 2.535521]],
    ["head", "chest", [0.0, 0.0, 3.31573], [0.0, 0.0, 4.330494]],
    ["upperarm.r", "chest", [-0.884013, 0.0, 2.673521], [-1.463614, 0.033263, 2.673521]],
    ["lowerarm.r", "upperarm.r", [-1.463614, 0.033263, 2.673521], [-2.086832, 0.0, 2.673521]],
    ["wrist.r", "lowerarm.r", [-2.086831, 0.0, 2.673521], [-2.264014, 0.0, 2.673521]],
    ["hand.r", "wrist.r", [-2.264014, 0.0, 2.673521], [-2.532838, 0.0, 2.673521]],
    ["handslot.r", "hand.r", [-2.494714, 0.0, 2.535521], [-2.494714, -0.268825, 2.535521]],
    ["upperleg.l", "hips", [0.34189, 0.0, 1.268501], [0.34189, -0.015779, 0.69962]],
    ["lowerleg.l", "upperleg.l", [0.34189, -0.015779, 0.69962], [0.34189, 0.037172, 0.290474]],
    ["foot.l", "lowerleg.l", [0.34189, 0.037172, 0.290474], [0.34189, -0.192786, 0.05198]],
    ["toes.l", "foot.l", [0.34189, -0.192786, 0.05198], [0.34189, -0.524086, 0.05198]],
]
DEFORM_BONES = [b[0] for b in RIG]

# --- Texture : colonnes de dégradés verticaux (clair en haut) ------------------------------------
STONE, STONE_MID, DARK, MOSS, MOSS_DARK, AMBER, LICHEN, SLATE = range(8)
PALETTE = [
    ((0.78, 0.74, 0.66), (0.47, 0.44, 0.40)),  # pierre claire
    ((0.64, 0.60, 0.54), (0.36, 0.34, 0.32)),  # pierre moyenne
    ((0.38, 0.36, 0.34), (0.17, 0.16, 0.16)),  # pierre sombre (cœur, articulations)
    ((0.62, 0.80, 0.30), (0.24, 0.48, 0.20)),  # mousse
    ((0.40, 0.62, 0.24), (0.16, 0.35, 0.17)),  # mousse sombre
    ((1.00, 0.86, 0.42), (1.00, 0.56, 0.14)),  # ambre (runes : matériau lumineux)
    ((0.86, 0.76, 0.50), (0.60, 0.48, 0.30)),  # lichen ocre
    ((0.52, 0.55, 0.58), (0.28, 0.30, 0.34)),  # ardoise
]
GLOW_COLOR = (1.0, 0.62, 0.14)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def make_texture(out_dir):
    """Texture de dégradés : une colonne par teinte, claire en haut, sombre en bas."""
    img = bpy.data.images.new(TEX_NAME, TEX_SIZE, TEX_SIZE, alpha=False)
    img.colorspace_settings.name = "sRGB"
    px = [0.0] * (TEX_SIZE * TEX_SIZE * 4)
    col_w = TEX_SIZE // TEX_COLS
    for y in range(TEX_SIZE):
        t = y / (TEX_SIZE - 1)  # 0 en bas de l'image, 1 en haut
        t = t * t * (3 - 2 * t)
        for x in range(TEX_SIZE):
            top, bottom = PALETTE[min(x // col_w, TEX_COLS - 1)]
            i = (y * TEX_SIZE + x) * 4
            for k in range(3):
                px[i + k] = bottom[k] + (top[k] - bottom[k]) * t
            px[i + 3] = 1.0
    # Les pixels d'une image sRGB 8 bits se donnent tels qu'ils seront enregistrés.
    img.pixels.foreach_set(px)
    path = os.path.join(out_dir, TEX_NAME + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def make_materials(img):
    stone = bpy.data.materials.new("stonegolem")
    stone.use_nodes = True
    nt = stone.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Linear"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    bsdf.inputs["Metallic"].default_value = 0.0
    glow = bpy.data.materials.new("Glow")
    glow.use_nodes = True
    b = next(n for n in glow.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*GLOW_COLOR, 1.0)
    b.inputs["Roughness"].default_value = 0.6
    b.inputs["Emission Color"].default_value = (*GLOW_COLOR, 1.0)
    b.inputs["Emission Strength"].default_value = 2.0
    glow.diffuse_color = (*GLOW_COLOR, 1.0)
    for m in (stone, glow):
        m.use_backface_culling = True
    return stone, glow


# --- Modélisation : blocs de roche ---------------------------------------------------------------

def _rot(deg):
    return Euler([math.radians(a) for a in deg], "XYZ").to_matrix()


def _unit_points(seed, box, jitter, cuts, detail, cut_depth=(0.62, 0.86)):
    """Nuage de points d'un bloc de taille unité : sphère rendue plus ou moins cubique (`box` < 1),
    bosselée, puis tranchée par quelques plans (grandes facettes de pierre taillée)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1.0)
    pts = []
    for v in bm.verts:
        p = v.co.normalized()
        p = Vector([math.copysign(abs(c) ** box, c) for c in p])
        p *= 1.0 + rng.uniform(-jitter, jitter)
        pts.append(p)
    bm.free()
    for _ in range(cuts):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if n.length < 0.2:
            continue
        n.normalize()
        d = rng.uniform(*cut_depth)
        for p in pts:
            s = p.dot(n)
            if s > d:
                p -= n * (s - d)
    return pts


def _hull(points):
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    res = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    junk = list({g for g in res.get("geom_interior", []) + res.get("geom_unused", [])
                 if isinstance(g, bmesh.types.BMVert)})
    if junk:
        bmesh.ops.delete(bm, geom=junk, context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.004)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(7.0), verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def _half(points, plane_co, plane_no):
    """Moitié d'un bloc convexe du côté opposé à `plane_no` (pour les fissures)."""
    bm = _hull(points)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=0.0005,
                           plane_co=plane_co, plane_no=plane_no, clear_outer=True, clear_inner=False)
    pts = [v.co.copy() for v in bm.verts]
    bm.free()
    return pts


CHUNKS = []  # {"obj", "part", "bone", "col", "glow", "group"}
# Pierres mobiles : chaque bloc (ou groupe de blocs solidaires) a son os, enfant de l'os anatomique,
# immobile sauf quand le golem s'écroule ou se rassemble. nom -> {"bone" (parent), "center",
# "axes" (repère du bloc au repos), "half" (demi-axes), "pts" (sommets au repos)}.
GROUPS = {}
ROCK_PREFIX = "rock."


def rock(name, part, bone, c, r, col=STONE, seed=0, rot=(0, 0, 0), box=1.0, jitter=0.10, cuts=5, detail=2,
         bevel=0.04, split=None, gap=0.05, core=True, glow=False, floor=None, mirror=False, vrange=None,
         cut_depth=(0.62, 0.86), group=None, inner=None):
    """Ajoute un bloc de roche : centre `c`, demi-axes `r`, lié à l'os `bone`.
    `split` : liste de plans (normale, décalage) dans l'espace unité : le bloc est fendu en morceaux
    écartés de `gap`, autour d'un cœur sombre (`core`). `mirror` : symétrique (x -> -x)."""
    pts = _unit_points(seed, box, jitter, cuts, detail, cut_depth)
    pieces = [pts]
    if split:
        for no, off in split:
            no = Vector(no).normalized()
            nxt = []
            for p in pieces:
                a = _half(p, no * (off - 0.5 * gap / max(r)), no)
                b = _half(p, no * (off + 0.5 * gap / max(r)), -no)
                nxt += [q for q in (a, b) if len(q) >= 4]
            pieces = nxt
    R = _rot(rot)
    S = Matrix.Diagonal(Vector(r))
    center = Vector(c)
    made = []
    world_pts = []
    for k, p in enumerate(pieces):
        wp = []
        for q in p:
            w = R @ (S @ q) + center
            if floor is not None and w.z < floor:
                w.z = floor
            if mirror:
                w.x = -w.x
            wp.append(w)
        world_pts.append(wp)
    zs = [w.z for wp in world_pts for w in wp]
    zr = vrange if vrange else (min(zs), max(zs))
    for k, wp in enumerate(world_pts):
        bm = _hull(wp)
        me = bpy.data.meshes.new(f"{name}_{k}")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(f"{name}_{k}", me)
        bpy.context.scene.collection.objects.link(ob)
        for poly in me.polygons:
            poly.use_smooth = True
        if bevel > 0:
            bv = ob.modifiers.new("Bevel", "BEVEL")
            bv.width = bevel
            bv.segments = 2
            bv.limit_method = "ANGLE"
            bv.angle_limit = math.radians(22.0)
            bv.harden_normals = False
        wn = ob.modifiers.new("WN", "WEIGHTED_NORMAL")
        wn.mode = "FACE_AREA"
        wn.weight = 80
        wn.keep_sharp = False
        gname = group or (f"{name}_{k}" if len(world_pts) > 1 else name)
        if gname not in GROUPS:
            # Boîte englobante du bloc dans son propre repère : l'ellipsoïde qui servira à sa chute.
            axes = (Matrix.Diagonal(Vector((-1.0 if mirror else 1.0, 1.0, 1.0))) @ R)
            cw = sum(wp, Vector()) / len(wp)
            loc = [axes.transposed() @ (w - cw) for w in wp]
            lo = Vector([min(q[i] for q in loc) for i in range(3)])
            hi = Vector([max(q[i] for q in loc) for i in range(3)])
            GROUPS[gname] = {"bone": bone, "center": cw + axes @ ((lo + hi) * 0.5), "axes": axes,
                             "half": Vector([max((hi[i] - lo[i]) * 0.5, 0.05) for i in range(3)]),
                             # Masse sombre logée dans le corps : elle rapetisse quand il s'écroule.
                             "inner": (col == DARK and max(r) > 0.3) if inner is None else inner}
        GROUPS[gname].setdefault("pts", []).extend(wp)  # sommets au repos (contact au sol de la Roulade)
        CHUNKS.append({"obj": ob, "part": part, "bone": bone, "col": col, "glow": glow, "zr": zr, "group": gname})
        made.append(ob)
    if split and core:
        # Cœur sombre visible au fond des fissures.
        rock(name + "_core", part, bone, c, [x * 0.86 for x in r], DARK, seed, rot, box, jitter, cuts, detail,
             bevel=0.0, floor=floor, mirror=mirror, cut_depth=cut_depth, inner=True)
    return made


def pair(name, part, bone, c, r, col=STONE, seed=0, rot=(0, 0, 0), **kw):
    """Bloc et son symétrique (os « .l » à gauche, x > 0 ; « .r » à droite)."""
    group = kw.pop("group", None)
    rock(name + "_L", part.replace("%", "Left"), bone.replace("%", "l"), c, r, col, seed, rot,
         group=group.replace("%", "L") if group else None, **kw)
    rock(name + "_R", part.replace("%", "Right"), bone.replace("%", "r"), c, r, col, seed, rot, mirror=True,
         group=group.replace("%", "R") if group else None, **kw)


def rock_bones():
    """Os des pierres : [(nom, parent, tête, queue)], au centre de chaque bloc."""
    return [[ROCK_PREFIX + g, info["bone"], list(info["center"]), list(info["center"] + Vector((0, 0, 0.2)))]
            for g, info in GROUPS.items()]


def build_chunks():
    B, H = "Body", "Head"
    # --- Bassin ---
    rock("pelvis", B, "hips", (0, 0.02, 1.24), (0.50, 0.42, 0.33), DARK, 11, box=0.8, bevel=0.03)
    rock("loin", B, "hips", (0, -0.33, 1.20), (0.32, 0.17, 0.32), STONE_MID, 12, box=0.65, rot=(8, 0, 0))
    rock("tail", B, "hips", (0, 0.35, 1.26), (0.36, 0.16, 0.28), STONE_MID, 13, box=0.7)
    pair("hipstone", B, "hips", (0.44, 0.02, 1.38), (0.26, 0.40, 0.25), STONE, 14, box=0.7)
    # --- Ventre ---
    rock("belly", B, "spine", (0, 0.02, 1.86), (0.56, 0.46, 0.50), DARK, 21, box=0.85, bevel=0.03)
    rock("abs", B, "spine", (0, -0.36, 1.86), (0.46, 0.22, 0.40), STONE_MID, 22, box=0.6,
         split=[((1, 0.1, 0.15), 0.0), ((0.1, 0, 1), -0.05)], gap=0.06, core=False)
    pair("flank", B, "spine", (0.48, 0.02, 1.86), (0.25, 0.40, 0.38), STONE, 23, box=0.7)
    rock("lowback", B, "spine", (0, 0.38, 1.86), (0.44, 0.20, 0.38), STONE_MID, 24, box=0.7)
    # --- Torse ---
    rock("chest", B, "chest", (0, 0.04, 2.64), (0.88, 0.58, 0.62), DARK, 31, box=0.8, bevel=0.03)
    pair("pec", B, "chest", (0.46, -0.45, 2.78), (0.50, 0.26, 0.46), STONE, 32, rot=(-8, 0, -6), box=0.6,
         jitter=0.07, cuts=4)
    rock("sternum", B, "chest", (0, -0.50, 2.28), (0.34, 0.17, 0.20), STONE_MID, 33, box=0.7, rot=(12, 0, 0))
    pair("lat", B, "chest", (0.80, 0.10, 2.44), (0.22, 0.42, 0.38), STONE_MID, 34, box=0.75)
    pair("trap", B, "chest", (0.47, 0.06, 3.14), (0.45, 0.46, 0.22), STONE_MID, 35, box=0.75, rot=(0, -10, 0))
    rock("backslab", B, "chest", (0, 0.52, 2.74), (0.82, 0.30, 0.58), STONE, 36, box=0.6, jitter=0.07,
         split=[((1, 0.0, 0.35), -0.08), ((0.2, 0, 1), 0.22)], gap=0.06, core=False)
    # Cœur de rune dans le creux du torse.
    rock("core", B, "chest", (0, -0.66, 2.50), (0.19, 0.13, 0.27), AMBER, 37, glow=True, jitter=0.0, cuts=0,
         detail=1, bevel=0.012)
    # Pierres dressées sur le dos, mousse.
    rock("menhir1", B, "chest", (0.34, 0.60, 3.32), (0.21, 0.20, 0.55), STONE, 41, rot=(-22, 8, 0), box=0.7, cuts=6)
    rock("menhir2", B, "chest", (-0.22, 0.68, 3.16), (0.17, 0.16, 0.42), STONE_MID, 42, rot=(-30, -10, 0), box=0.7, cuts=6)
    rock("menhir3", B, "chest", (-0.62, 0.52, 3.10), (0.14, 0.14, 0.32), STONE, 43, rot=(-18, -24, 0), box=0.7, cuts=6)
    rock("moss_back", B, "chest", (0.0, 0.40, 3.30), (0.50, 0.30, 0.11), MOSS, 44, jitter=0.16, cuts=2, bevel=0.05)
    rock("moss_back2", B, "chest", (-0.42, 0.20, 3.36), (0.26, 0.24, 0.09), MOSS_DARK, 45, jitter=0.16, cuts=2, bevel=0.04)
    # --- Tête ---
    rock("skull", H, "head", (0, -0.10, 3.60), (0.45, 0.45, 0.33), STONE, 51, box=0.6, jitter=0.07)
    rock("jaw", H, "head", (0, -0.21, 3.27), (0.43, 0.44, 0.19), STONE_MID, 52, box=0.6, jitter=0.07)
    rock("socket", H, "head", (0, -0.40, 3.54), (0.40, 0.14, 0.10), DARK, 53, box=0.6, bevel=0.02, jitter=0.03, cuts=0,
         group="skull")
    rock("brow", H, "head", (0, -0.48, 3.70), (0.47, 0.17, 0.11), STONE_MID, 54, box=0.6, rot=(16, 0, 0), jitter=0.06)
    pair("eye", H, "head", (0.19, -0.535, 3.545), (0.115, 0.05, 0.062), AMBER, 55, glow=True, jitter=0.0, cuts=0,
         detail=1, bevel=0.01, rot=(0, -16, 0), group="skull")
    rock("tooth_L", H, "head", (0.27, -0.58, 3.44), (0.075, 0.065, 0.10), STONE, 57, box=0.7, bevel=0.02, cuts=2, group="jaw")
    rock("tooth_R", H, "head", (0.27, -0.58, 3.44), (0.075, 0.065, 0.10), STONE, 57, box=0.7, bevel=0.02, cuts=2, group="jaw",
         mirror=True)
    rock("moss_head", H, "head", (-0.06, 0.02, 3.92), (0.32, 0.32, 0.08), MOSS, 56, jitter=0.16, cuts=2, bevel=0.04,
         group="skull")
    # --- Bras (pose en T, le long de x) ---
    A = "Arm%"
    pair("shoulder", A, "upperarm.%", (1.04, 0.02, 2.80), (0.56, 0.54, 0.52), STONE, 61, box=0.8,
         split=[((0.5, 0.25, 1), 0.12)], gap=0.06)
    pair("upperarm", A, "upperarm.%", (1.28, 0.0, 2.64), (0.26, 0.24, 0.24), STONE_MID, 62, box=0.85)
    pair("elbow", A, "lowerarm.%", (1.47, 0.03, 2.67), (0.21, 0.21, 0.21), DARK, 63, jitter=0.04, cuts=0, bevel=0.0)
    pair("forearm", A, "lowerarm.%", (1.90, 0.0, 2.67), (0.46, 0.42, 0.42), STONE, 64, box=0.65, jitter=0.07,
         split=[((1, 0.3, 0.1), 0.05)], gap=0.06)
    pair("rune_arm", A, "lowerarm.%", (1.90, 0.0, 3.085), (0.13, 0.13, 0.04), AMBER, 65, glow=True, jitter=0.0,
         cuts=0, detail=1, bevel=0.01, rot=(0, 0, 45), group="forearm_%_0")
    pair("wrist", A, "wrist.%", (2.22, 0.0, 2.67), (0.21, 0.21, 0.21), DARK, 66, jitter=0.04, cuts=0, bevel=0.0)
    pair("fist", A, "hand.%", (2.60, 0.0, 2.65), (0.45, 0.45, 0.43), STONE_MID, 67, box=0.6, jitter=0.07)
    for k, y in enumerate((-0.30, -0.10, 0.10, 0.30)):
        pair(f"knuckle{k}", A, "hand.%", (3.00, y, 2.71), (0.14, 0.095, 0.17), STONE, 70 + k, box=0.65, bevel=0.025,
             group="fist_%")
    pair("thumb", A, "hand.%", (2.62, -0.45, 2.56), (0.24, 0.13, 0.14), STONE, 75, box=0.7, bevel=0.03, group="fist_%")
    # Mousse sur l'épaule gauche, lichen et petite pierre dressée sur la droite. Les bras pendent
    # (environ 60° sous la pose en T) : ces pièces sont posées vers le cou, pour se retrouver sur le
    # dessus de l'épaule une fois le bras baissé.
    rock("moss_shoulder", "ArmLeft", "upperarm.l", (0.77, 0.06, 3.185), (0.40, 0.38, 0.11), MOSS, 76, jitter=0.16,
         cuts=2, bevel=0.05, rot=(0, -35, 0), group="shoulder_L_0")
    rock("moss_shoulder2", "ArmLeft", "upperarm.l", (0.96, -0.24, 3.25), (0.20, 0.20, 0.08), MOSS_DARK, 77,
         jitter=0.16, cuts=2, bevel=0.04, rot=(14, -10, 0), group="shoulder_L_0")
    rock("spur", "ArmRight", "upperarm.r", (-0.75, 0.12, 3.42), (0.16, 0.16, 0.36), STONE_MID, 78, rot=(-10, 22, 0),
         box=0.7, cuts=6)
    rock("lichen", "ArmRight", "upperarm.r", (-0.80, -0.22, 3.215), (0.22, 0.2, 0.07), LICHEN, 79, jitter=0.16,
         cuts=2, bevel=0.04, rot=(0, 30, 0), group="shoulder_R_0")
    # --- Jambes ---
    L = "Leg%"
    pair("hipjoint", L, "upperleg.%", (0.35, 0.0, 1.25), (0.22, 0.22, 0.22), DARK, 81, jitter=0.04, cuts=0, bevel=0.0)
    pair("thigh", L, "upperleg.%", (0.38, 0.0, 0.98), (0.33, 0.34, 0.35), STONE_MID, 82, box=0.7)
    pair("shin", L, "lowerleg.%", (0.38, 0.03, 0.49), (0.33, 0.33, 0.27), STONE, 84, box=0.65)
    pair("knee", L, "lowerleg.%", (0.38, -0.25, 0.71), (0.18, 0.13, 0.18), STONE, 83, box=0.7, bevel=0.03, group="shin_%")
    pair("foot", L, "foot.%", (0.39, -0.10, 0.17), (0.37, 0.46, 0.18), STONE_MID, 86, box=0.65, floor=0.0)
    pair("ankle", L, "foot.%", (0.36, 0.04, 0.28), (0.19, 0.19, 0.17), DARK, 85, jitter=0.04, cuts=0, bevel=0.0, group="foot_%")
    pair("toe_in", L, "toes.%", (0.23, -0.62, 0.12), (0.16, 0.18, 0.12), STONE, 87, box=0.7, floor=0.0, bevel=0.03)
    pair("toe_out", L, "toes.%", (0.55, -0.60, 0.12), (0.16, 0.18, 0.12), STONE, 88, box=0.7, floor=0.0, bevel=0.03,
         group="toe_in_%")


def finalize_meshes(stone_mat, glow_mat, arm_obj):
    """Applique les biseaux, pose les UV (colonne de teinte, hauteur dans le dégradé), lie chaque bloc
    à son os (liaison rigide) et réunit les blocs par partie, à la manière des modèles KayKit."""
    deps = bpy.context.evaluated_depsgraph_get()
    parts = {}
    for ch in CHUNKS:
        ob = ch["obj"]
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(deps), preserve_all_data_layers=True, depsgraph=deps)
        old = ob.data
        ob.modifiers.clear()
        ob.data = me
        bpy.data.meshes.remove(old)
        uv = me.uv_layers.new(name="UVMap")
        z0, z1 = ch["zr"]
        u = (ch["col"] + 0.5) / TEX_COLS
        for loop in me.loops:
            z = me.vertices[loop.vertex_index].co.z
            t = 0.5 if z1 - z0 < 1e-5 else min(max((z - z0) / (z1 - z0), 0.0), 1.0)
            uv.data[loop.index].uv = (u, 0.08 + 0.84 * t)
        me.materials.append(glow_mat if ch["glow"] else stone_mat)
        vg = ob.vertex_groups.new(name=ROCK_PREFIX + ch["group"])
        vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
        parts.setdefault(ch["part"], []).append(ob)
    out = []
    for part, objs in parts.items():
        # Les blocs de pierre d'abord : le matériau de pierre garde l'indice 0.
        objs.sort(key=lambda o: o.data.materials[0].name != stone_mat.name)
        with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs,
                                       object=objs[0]):
            bpy.ops.object.join()
        ob = objs[0]
        ob.name = f"{NAME}_{part}"
        ob.data.name = ob.name
        # Chaque os du squelette a son groupe (comme les modèles KayKit).
        for b in DEFORM_BONES:
            if b not in ob.vertex_groups:
                ob.vertex_groups.new(name=b)
        ob["golem_part"] = part
        ob.parent = arm_obj
        md = ob.modifiers.new("Armature", "ARMATURE")
        md.object = arm_obj
        out.append(ob)
    CHUNKS.clear()
    return out


# --- Squelette -----------------------------------------------------------------------------------

def build_armature(name, extra=None):
    """Squelette Rig_Large. `extra` : os de contrôle supplémentaires [(nom, parent, tête, queue)]."""
    arm = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    for bname, parent, head, tail in RIG + (extra or []):
        eb = arm.edit_bones.new(bname)
        eb.head = head
        eb.tail = tail
        eb.roll = 0.0
        eb.use_connect = False
        if parent:
            eb.parent = arm.edit_bones[parent]
        eb.use_deform = bname in DEFORM_BONES or bname.startswith(ROCK_PREFIX)
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    ob.rotation_mode = "QUATERNION"
    return ob


# --- Rendus de contrôle --------------------------------------------------------------------------

def setup_render(size=(720, 720)):
    """Rendu de contrôle EEVEE : soleil chaud et ciel clair, proche de l'éclairage du jeu."""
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
        bg.inputs["Color"].default_value = (0.55, 0.6, 0.7, 1.0)
        bg.inputs["Strength"].default_value = 0.55
    if bpy.data.objects.get("ReviewSun") is None:
        sun = bpy.data.objects.new("ReviewSun", bpy.data.lights.new("ReviewSun", "SUN"))
        sun.data.energy = 3.2
        sun.data.color = (1.0, 0.95, 0.88)
        sun.rotation_euler = (math.radians(48), 0, math.radians(-35))
        sc.collection.objects.link(sun)
        floor = bpy.data.meshes.new("ReviewFloor")
        floor.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
        fo = bpy.data.objects.new("ReviewFloor", floor)
        fm = bpy.data.materials.new("ReviewFloor")
        fm.use_nodes = True
        fb = next(n for n in fm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        fb.inputs["Base Color"].default_value = (0.2, 0.26, 0.2, 1.0)
        fb.inputs["Roughness"].default_value = 1.0
        floor.materials.append(fm)
        sc.collection.objects.link(fo)
    cam = bpy.data.objects.get("ReviewCam")
    if cam is None:
        cam = bpy.data.objects.new("ReviewCam", bpy.data.cameras.new("ReviewCam"))
        sc.collection.objects.link(cam)
        cam.data.lens = 60
    sc.camera = cam
    return cam


def aim_camera(cam, yaw_deg, dist=13.0, target=(0, 0, 1.9), elev=2.0):
    a = math.radians(yaw_deg)
    tgt = Vector(target)
    cam.location = tgt + Vector((math.sin(a) * dist, -math.cos(a) * dist, elev))
    cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()


def render_turnaround(out_dir, tag, yaws=(-30, 35, 150, 180), **kw):
    cam = setup_render()
    os.makedirs(out_dir, exist_ok=True)
    for yaw in yaws:
        aim_camera(cam, yaw, **kw)
        bpy.context.scene.render.filepath = os.path.join(out_dir, f"{tag}_{yaw:+04d}.png")
        bpy.ops.render.render(write_still=True)


# --- Programme -----------------------------------------------------------------------------------

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    here = os.path.dirname(os.path.abspath(__file__))
    out_dir = here
    if "--out" in argv:
        out_dir = os.path.abspath(argv[argv.index("--out") + 1])
    os.makedirs(out_dir, exist_ok=True)
    renders = os.path.join(out_dir, "renders")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.unit_settings.system = "METRIC"

    img = make_texture(out_dir)
    stone_mat, glow_mat = make_materials(img)
    build_chunks()
    rig = build_armature("Rig_Large", rock_bones())
    print(f"GOLEM os : {len(DEFORM_BONES)} anatomiques + {len(GROUPS)} pierres")
    meshes = finalize_meshes(stone_mat, glow_mat, rig)
    print("GOLEM meshes:", [(m.name, len(m.data.vertices), len(m.data.polygons)) for m in meshes])

    if "--render" in argv:
        render_turnaround(renders, "model")

    import golem_anim
    golem_anim.build(rig, meshes, out_dir, argv)

    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, NAME + ".blend"))


if __name__ == "__main__":
    # Le script est aussi le module « build_golem » que golem_anim importe : une seule instance.
    sys.modules["build_golem"] = sys.modules["__main__"]
    main()
