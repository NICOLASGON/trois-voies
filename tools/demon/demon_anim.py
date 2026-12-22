"""Animations du Démon de feu : cuisson des poses et export.

Les poses clés (demon_actions.py) sont posées sur le squelette de contrôle du Golem (mêmes 23 os,
jambes en cinématique inverse ; conventions décrites dans tools/golem/golem_anim.py), puis cuites
image par image sur le squelette du démon. Ses os propres (flammes, ailes, queue, mâchoire, pagne)
sont animés par la fonction `demon_actions.secondary`.
"""

import os

import bpy
import golem_anim as A
from mathutils import Quaternion, Vector

import build_demon as D
from demon_actions import ACTIONS, secondary

G = D.G


def _ik(spec, f):
    keys = spec.get("ik", [(0, 1.0)])
    for (fa, va), (fb, vb) in zip(keys, keys[1:]):
        if fa <= f <= fb:
            return va + (vb - va) * (f - fa) / max(fb - fa, 1)
    return keys[0][1] if f < keys[0][0] else keys[-1][1]


def bake(ctrl, rig, name, ctrl_act, f0, f1, spec):
    """Une clé par image et par os, même immobile : une animation ne laisse rien de la précédente."""
    sc = bpy.context.scene
    ctrl.animation_data.action = ctrl_act
    A._assign_slot(ctrl.animation_data, ctrl_act)
    rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    parent = {b[0]: b[1] for b in G.RIG}
    samples = []
    for f in range(f0, f1 + 1):
        for s in ("l", "r"):
            ctrl.pose.bones[f"lowerleg.{s}"].constraints["IK"].influence = _ik(spec, f)
            ctrl.pose.bones[f"foot.{s}"].constraints["Copy Rotation"].influence = _ik(spec, f)
        ctrl.update_tag()
        sc.frame_set(f)
        ev = ctrl.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mats = {b: ev.pose.bones[b].matrix.copy() for b in G.DEFORM_BONES}
        frame = {}
        for b, p in parent.items():
            m = rest[b].inverted() @ mats[b] if p is None else (rest[p].inverted() @ rest[b]).inverted() @ (mats[p].inverted() @ mats[b])
            loc, rot, _ = m.decompose()
            frame[b] = (loc, rot, (1, 1, 1))
        extra = secondary(name, f, f1 - f0, spec)
        for b, *_ in D.EXTRA:
            r, scale = extra.get(b, ((0, 0, 0), 1.0))
            frame[b] = (Vector(), A._delta(rest[b].to_3x3(), r), (scale,) * 3)
        samples.append(frame)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create().action = act
    prev = {}
    for i, frame in enumerate(samples):
        for b, (loc, rot, scale) in frame.items():
            if b in prev and prev[b].dot(rot) < 0.0:
                rot.negate()
            prev[b] = rot.copy()
            pb = rig.pose.bones[b]
            pb.rotation_quaternion, pb.location, pb.scale = rot, loc, scale
            for ch in ("rotation_quaternion", "location", "scale"):
                pb.keyframe_insert(ch, frame=f0 + i)
    act.frame_start, act.frame_end = f0, f1
    act.use_frame_range = True
    return act


def build(rig, meshes, out_dir, argv):
    sc = bpy.context.scene
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    ctrl = A.build_control_rig()
    done = []
    for name, spec in ACTIONS.items():
        if only and name not in only:
            continue
        ctrl_act, f0, f1 = A.author_action(ctrl, name, spec)
        done.append((name, bake(ctrl, rig, name, ctrl_act, f0, f1, spec), f0, f1))
        print(f"DEMON animation {name} : {(f1 - f0) / G.FPS:.2f} s")
    A.push_nla(rig, done)
    if "--sheets" in argv:
        renders = os.path.join(out_dir, "renders")
        os.makedirs(renders, exist_ok=True)
        ctrl.hide_render = True
        yaws = argv[argv.index("--sheet-yaws") + 1].split(",") if "--sheet-yaws" in argv else ["-35"]
        for name, act, f0, f1 in done:
            for yaw in yaws:
                A.render_sheet(rig, name, f0, f1, renders, yaw=int(yaw), high="--sheet-top" in argv, cell=(380, 380))
    if "--no-export" not in argv:
        for pb in rig.pose.bones:
            pb.scale = (1, 1, 1)
        A.export_glb(rig, meshes, os.path.join(out_dir, D.NAME + ".glb"))
    # Scène laissée prête à consulter : seul le modèle, au repos.
    bpy.data.objects.remove(ctrl)
    for act in [a for a in bpy.data.actions if a.name.startswith("CTRL_")]:
        bpy.data.actions.remove(act)
    A.preview(rig, done[0][0])
    sc.frame_start, sc.frame_end = done[0][2], done[0][3]
    sc.frame_set(0)
