"""Outils communs aux deux formes du Druide : texture, matériaux, export."""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for _d in ("sniper", "golem", "demon"):
    sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", _d)))
sys.path.insert(0, HERE)

import bpy

import build_demon as D
from build_demon import sweep

TEX_SIZE = 256


def setup(name, palette, glowing=()):
    """Règle les primitives de `tools/demon` pour ce modèle (nom, teintes, teintes lumineuses)."""
    D.NAME = name
    D.PALETTE = palette
    D.COL = {n: i for i, (n, _, _) in enumerate(palette)}
    D.GLOWING = glowing


def make_materials(out_dir, tag):
    """Texture de dégradés (une colonne par teinte) ; renvoie {lumineux: matériau}."""
    img = bpy.data.images.new(tag + "_texture", TEX_SIZE, TEX_SIZE, alpha=False)
    img.colorspace_settings.name = "sRGB"
    px = [1.0] * (TEX_SIZE * TEX_SIZE * 4)
    n = len(D.PALETTE)
    for y in range(TEX_SIZE):
        t = y / (TEX_SIZE - 1)
        t = t * t * (3 - 2 * t)
        for x in range(TEX_SIZE):
            _, top, bottom = D.PALETTE[min(x * n // TEX_SIZE, n - 1)]
            i = (y * TEX_SIZE + x) * 4
            for k in range(3):
                px[i + k] = bottom[k] + (top[k] - bottom[k]) * t
    img.pixels.foreach_set(px)
    img.filepath_raw = os.path.join(out_dir, tag + "_texture.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    mats = {}
    for name, glow in ((tag, False), (tag + "_lueur", True)):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        bsdf.inputs["Roughness"].default_value = 0.85
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if glow:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 0.7
        m.use_backface_culling = True
        mats[glow] = m
    return mats


def leaf(base, mid, tip, w, flat=0.3):
    """Grande feuille charnue, ventrue au milieu, pointue au bout."""
    return sweep([base, mid, tip], [w * 0.45, w, 0.0], n=6, segs=8, flat=flat)
