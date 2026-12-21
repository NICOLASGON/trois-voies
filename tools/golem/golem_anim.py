"""Animations du Golem de pierre : squelette de contrôle, poses clés, cuisson et export.

Les animations sont posées sur un squelette de contrôle (« Rig_Control » : les 23 os du Rig_Large,
plus des cibles de cinématique inverse pour les pieds), puis cuites image par image sur le
squelette exporté (« Rig_Large »), une action et une piste NLA par animation.

Convention des poses (voir `ALIASES` et `_delta`) : les rotations sont données en degrés autour des
axes du squelette au repos (x : gauche du personnage, y : arrière, z : haut), dans le repère porté
par l'os parent, appliquées dans l'ordre z, y, x. Les côtés droits sont obtenus par symétrie.
"""

import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

import build_golem as G
import golem_rocks
from golem_actions import ACTIONS

CTRL_NAME = "Rig_Control"

ALIASES = {
    "root": "root", "hips": "hips", "spine": "spine", "chest": "chest", "head": "head",
    "ua": "upperarm", "la": "lowerarm", "wr": "wrist", "hd": "hand",
    "ul": "upperleg", "ll": "lowerleg", "ft": "foot", "to": "toes",
    "ik": "ik_foot", "pole": "pole_knee",
}
CENTER = ("root", "hips", "spine", "chest", "head")


def _extra_bones():
    by = {b[0]: b for b in G.RIG}
    extra = []
    for s, sx in (("l", 1.0), ("r", -1.0)):
        foot = by[f"foot.{s}"]
        knee = by[f"lowerleg.{s}"][2]
        extra.append([f"ik_foot.{s}", None, list(foot[2]), list(foot[3])])
        extra.append([f"pole_knee.{s}", None, [knee[0], knee[1] - 1.6, knee[2]], [knee[0], knee[1] - 1.9, knee[2]]])
    return extra


def build_control_rig():
    ctrl = G.build_armature(CTRL_NAME, _extra_bones())
    ctrl.show_in_front = True
    for s in ("l", "r"):
        pb = ctrl.pose.bones[f"lowerleg.{s}"]
        ik = pb.constraints.new("IK")
        ik.target = ctrl
        ik.subtarget = f"ik_foot.{s}"
        ik.pole_target = ctrl
        ik.pole_subtarget = f"pole_knee.{s}"
        ik.chain_count = 2
        ik.iterations = 200
        cr = ctrl.pose.bones[f"foot.{s}"].constraints.new("COPY_ROTATION")
        cr.target = ctrl
        cr.subtarget = f"ik_foot.{s}"
        cr.target_space = "WORLD"
        cr.owner_space = "WORLD"
    # Angle du pôle : celui qui laisse la jambe au repos inchangée.
    deps = bpy.context.evaluated_depsgraph_get()
    for s in ("l", "r"):
        ik = ctrl.pose.bones[f"lowerleg.{s}"].constraints["IK"]
        best = (1e9, 0.0)
        for ang in (-180, -90, 0, 90):
            ik.pole_angle = math.radians(ang)
            bpy.context.view_layer.update()
            ev = ctrl.evaluated_get(deps)
            err = 0.0
            for b in (f"upperleg.{s}", f"lowerleg.{s}"):
                m = ev.pose.bones[b].matrix
                r = ctrl.data.bones[b].matrix_local
                err += sum((m.col[k].xyz - r.col[k].xyz).length for k in range(3))
            if err < best[0]:
                best = (err, ang)
        ik.pole_angle = math.radians(best[1])
        print(f"GOLEM pole {s}: {best[1]}° (écart {best[0]:.4f})")
    return ctrl


# --- Poses ---------------------------------------------------------------------------------------

def _expand(pose):
    """{alias: valeur} -> {os: (rotation, translation)}. Un alias sans côté (« ua ») vaut pour les
    deux côtés, le droit par symétrie ; « uaL » / « uaR » visent un seul côté (valeurs données
    comme pour le côté gauche : le droit est toujours retourné)."""
    out = {}
    for key, val in pose.items():
        if val is None:
            continue
        if len(val) == 2 and isinstance(val[0], (tuple, list)):
            r, t = val
        else:
            r, t = val, None
        if key in CENTER:
            out[key] = (r, t)
            continue
        side = None
        base = key
        if key[-1] in "LR" and key[:-1] in ALIASES:
            side = key[-1].lower()
            base = key[:-1]
        bone = ALIASES[base]
        for s in (("l", "r") if side is None else (side,)):
            rr, tt = r, t
            if s == "r":
                rr = None if r is None else (r[0], -r[1], -r[2])
                tt = None if t is None else (-t[0], t[1], t[2])
            out[f"{bone}.{s}"] = (rr, tt)
    return out


def _delta(rest3, r):
    rx, ry, rz = (math.radians(a) for a in r)
    d = Matrix.Rotation(rx, 3, "X") @ Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rz, 3, "Z")
    return (rest3.inverted() @ d @ rest3).to_quaternion()


def author_action(ctrl, name, spec):
    """Pose les clés d'une animation sur le squelette de contrôle. `spec` : {"keys": [(image, pose,
    interpolation)], "loop": bool}. Chaque pose complète la précédente : un os non cité garde sa
    dernière valeur (il n'est reposé qu'aux images où il est cité)."""
    act = bpy.data.actions.new("CTRL_" + name)
    act.use_fake_user = True
    ad = ctrl.animation_data_create()
    ad.action = act
    for pb in ctrl.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    last_q = {}
    keyed = {}  # (os, canal) -> [(image, interpolation)]
    keys = [(frame, _expand(pose), ease) for frame, pose, ease in spec["keys"]]
    # Tout canal animé part d'une clé à la première image (valeur de repos s'il n'y est pas cité).
    first = dict(keys[0][1])
    for _, pose, _ in keys[1:]:
        for bone, (r, t) in pose.items():
            r0, t0 = first.get(bone, (None, None))
            first[bone] = (r0 if r0 is not None or r is None else (0, 0, 0),
                           t0 if t0 is not None or t is None else (0, 0, 0))
    keys[0] = (keys[0][0], first, keys[0][2])
    for frame, pose, ease in keys:
        for bone, (r, t) in pose.items():
            pb = ctrl.pose.bones[bone]
            rest3 = ctrl.data.bones[bone].matrix_local.to_3x3()
            if r is not None:
                q = _delta(rest3, r)
                if bone in last_q and last_q[bone].dot(q) < 0.0:
                    q.negate()
                last_q[bone] = q.copy()
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=frame)
                keyed.setdefault((bone, "rotation_quaternion"), []).append((frame, ease))
            if t is not None:
                pb.location = rest3.inverted() @ Vector(t)
                pb.keyframe_insert("location", frame=frame)
                keyed.setdefault((bone, "location"), []).append((frame, ease))
    # Interpolation par clé (« LINEAR », « BEZIER », ou une courbe d'accélération de Blender).
    for fc in _fcurves(act, ad):
        bone = fc.data_path.split('"')[1]
        chan = fc.data_path.rsplit(".", 1)[1]
        eases = dict(keyed.get((bone, chan), []))
        for kp in fc.keyframe_points:
            ease = eases.get(int(round(kp.co.x)), "BEZIER")
            mode = "AUTO"
            if ":" in ease:
                ease, mode = ease.split(":")
            kp.interpolation = ease
            kp.easing = mode
            kp.handle_left_type = kp.handle_right_type = "AUTO_CLAMPED"
        fc.update()
    f0 = spec["keys"][0][0]
    f1 = spec["keys"][-1][0]
    act.frame_start, act.frame_end = f0, f1
    act.use_frame_range = True
    return act, f0, f1


def _fcurves(act, ad):
    try:
        from bpy_extras import anim_utils
        cb = anim_utils.action_get_channelbag_for_slot(act, ad.action_slot)
        return list(cb.fcurves) if cb else []
    except Exception:
        return list(act.fcurves)


# --- Cuisson sur le squelette exporté ------------------------------------------------------------

HEAP = {}  # tas de pierres laissé par la mort : {pierre: matrice}, repris par la réapparition


def _rock_matrices(spec, anat, f0):
    """Matrices monde des pierres pour une animation qui les fait bouger (« rocks » dans sa fiche) :
    une {pierre: matrice repos -> monde} par image, ou None si les pierres restent en place."""
    mode = spec.get("rocks")
    if not mode:
        return None
    follow = []
    for mats in anat:
        follow.append({g: mats[info["bone"]] @ REST[info["bone"]].inverted() for g, info in G.GROUPS.items()})
    if mode[0] == "collapse":
        # ("collapse", image de la rupture) : avant, les pierres suivent le corps ; après, elles tombent.
        brk = mode[1] - f0
        vel = {}
        for g, info in G.GROUPS.items():
            c = info["center"]
            vel[g] = ((follow[brk][g] @ c) - (follow[brk - 1][g] @ c)) * G.FPS * 0.35
        fall = golem_rocks.collapse(G.GROUPS, follow[brk], vel, len(anat) - brk, G.FPS)
        HEAP.clear()
        HEAP.update(fall[-1])
        return follow[:brk] + fall
    if mode[0] == "assemble":
        if not HEAP:
            raise RuntimeError("Spawn part du tas laissé par Death : générer Death avec lui (--only Death,Spawn)")
        return golem_rocks.assemble(G.GROUPS, HEAP, follow)
    if mode[0] == "roll":
        # ("roll", tours, images de course) : le corps entier tourne avec les pierres.
        spins, rocks = golem_rocks.roll(G.GROUPS, follow, mode[1], mode[2])
        for mats, spin in zip(anat, spins):
            for b in mats:
                if b != "root":
                    mats[b] = spin @ mats[b]
        return rocks
    raise ValueError(mode)


REST = {}


def bake_action(ctrl, rig, name, ctrl_act, f0, f1, spec):
    """Échantillonne le squelette de contrôle (IK comprise) et écrit une action à clés denses pour
    les os exportés : les 23 os anatomiques, et les os des pierres (immobiles, sauf si l'animation
    les fait tomber ou se rassembler)."""
    sc = bpy.context.scene
    ctrl.animation_data.action = ctrl_act
    _assign_slot(ctrl.animation_data, ctrl_act)
    rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    REST.update(rest)
    parent = {b[0]: b[1] for b in G.RIG}
    anat = []
    ik_keys = spec.get("ik", [(f0, 1.0)])
    for f in range(f0, f1 + 1):
        # Part de cinématique inverse des jambes à cette image (interpolée entre les repères).
        infl = ik_keys[-1][1]
        for (fa, va), (fb, vb) in zip(ik_keys, ik_keys[1:]):
            if fa <= f <= fb:
                infl = va + (vb - va) * (f - fa) / max(fb - fa, 1)
                break
        if f < ik_keys[0][0]:
            infl = ik_keys[0][1]
        for s in ("l", "r"):
            ctrl.pose.bones[f"lowerleg.{s}"].constraints["IK"].influence = infl
            ctrl.pose.bones[f"foot.{s}"].constraints["Copy Rotation"].influence = infl
        ctrl.update_tag()
        sc.frame_set(f)
        deps = bpy.context.evaluated_depsgraph_get()
        ev = ctrl.evaluated_get(deps)
        anat.append({b: ev.pose.bones[b].matrix.copy() for b in G.DEFORM_BONES})
    rocks = _rock_matrices(spec, anat, f0)
    samples = []
    for i, mats in enumerate(anat):
        frame = {}
        for b in G.DEFORM_BONES:
            p = parent[b]
            if p is None:
                basis = rest[b].inverted() @ mats[b]
            else:
                basis = (rest[p].inverted() @ rest[b]).inverted() @ (mats[p].inverted() @ mats[b])
            loc, rot, _ = basis.decompose()
            frame[b] = (loc, rot, None)
        if rocks is not None:
            for g, info in G.GROUPS.items():
                rb = G.ROCK_PREFIX + g
                p = info["bone"]
                pose = rocks[i][g] @ rest[rb]
                basis = (rest[p].inverted() @ rest[rb]).inverted() @ (mats[p].inverted() @ pose)
                loc, rot, scale = basis.decompose()
                frame[rb] = (loc, rot, scale)
        samples.append(frame)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    ad = rig.animation_data_create()
    ad.action = act
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        pb.scale = Vector((1.0, 1.0, 1.0))
    prev = {}
    # Position et rotation de chaque os à chaque image, même immobiles : une animation ne doit rien
    # laisser de la précédente (la mort déplace toutes les pierres).
    for i, frame in enumerate(samples):
        f = f0 + i
        for b, (loc, rot, scale) in frame.items():
            if b in prev and prev[b].dot(rot) < 0.0:
                rot.negate()
            prev[b] = rot.copy()
            pb = rig.pose.bones[b]
            pb.rotation_quaternion = rot
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.location = loc
            pb.keyframe_insert("location", frame=f)
            if scale is not None:
                pb.scale = scale
                pb.keyframe_insert("scale", frame=f)
    if rocks is None:
        # Pierres en place : une clé au début et une à la fin suffisent.
        for g in G.GROUPS:
            pb = rig.pose.bones[G.ROCK_PREFIX + g]
            for f in (f0, f1):
                pb.keyframe_insert("rotation_quaternion", frame=f)
                pb.keyframe_insert("location", frame=f)
                pb.keyframe_insert("scale", frame=f)
    for fc in _fcurves(act, ad):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    act.frame_start, act.frame_end = f0, f1
    act.use_frame_range = True
    return act


def _assign_slot(ad, act):
    try:
        if ad.action_slot is None and len(act.slots):
            ad.action_slot = act.slots[0]
    except Exception:
        pass


def push_nla(rig, actions):
    """Une piste NLA par animation (l'export glTF en fait une animation par piste)."""
    ad = rig.animation_data
    ad.action = None
    for name, act, f0, f1 in actions:
        tr = ad.nla_tracks.new()
        tr.name = name
        st = tr.strips.new(name, int(f0), act)
        st.name = name
        try:
            if st.action_slot is None and len(act.slots):
                st.action_slot = act.slots[0]
        except Exception:
            pass
        tr.mute = True


def preview(rig, name):
    """Met l'animation `name` en lecture sur le squelette exporté (aperçu dans Blender, rendus)."""
    ad = rig.animation_data
    act = bpy.data.actions[name]
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        pb.scale = Vector((1.0, 1.0, 1.0))
    ad.action = act
    _assign_slot(ad, act)


# --- Export --------------------------------------------------------------------------------------

def export_glb(rig, meshes, path):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in [rig] + meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    for tr in rig.animation_data.nla_tracks:
        tr.mute = False
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
        export_skins=True, export_def_bones=False, export_animations=True,
        export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_frame_step=1,
        export_optimize_animation_size=True, export_reset_pose_bones=True, export_tangents=False,
        export_materials="EXPORT", export_image_format="AUTO", export_morph=False,
        export_cameras=False, export_lights=False,
    )
    for tr in rig.animation_data.nla_tracks:
        tr.mute = True


# --- Planches de contrôle ------------------------------------------------------------------------

def render_sheet(rig, name, f0, f1, out_dir, cols=6, yaw=-35, cell=(420, 420), high=False):
    import numpy as np
    sc = bpy.context.scene
    cam = G.setup_render(cell)
    if high:  # vue plongeante, proche de la caméra du jeu
        G.aim_camera(cam, yaw, dist=9.0, target=(0, -0.2, 1.0), elev=10.0)
    else:
        G.aim_camera(cam, yaw, dist=9.5, target=(0, -0.3, 1.75), elev=3.0)
    cam.data.lens = 50
    preview(rig, name)
    frames = [round(f0 + (f1 - f0) * k / (cols - 1)) for k in range(cols)]
    tiles = []
    tmp = os.path.join(out_dir, "_tile.png")
    for f in frames:
        sc.frame_set(f)
        sc.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(tmp)
        w, h = im.size
        a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
        tiles.append(a)
        bpy.data.images.remove(im)
    sheet = np.concatenate(tiles, axis=1)
    h, w, _ = sheet.shape
    out = bpy.data.images.new("sheet", w, h, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = os.path.join(out_dir, f"anim_{name}_{yaw:+04d}{'_top' if high else ''}.png")
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    if os.path.exists(tmp):
        os.remove(tmp)
    rig.animation_data.action = None


# --- Programme -----------------------------------------------------------------------------------

def build(rig, meshes, out_dir, argv):
    sc = bpy.context.scene
    ctrl = build_control_rig()
    only = None
    if "--only" in argv:
        only = argv[argv.index("--only") + 1].split(",")
    done = []
    for name, spec in ACTIONS.items():
        if only and name not in only:
            continue
        ctrl_act, f0, f1 = author_action(ctrl, name, spec)
        act = bake_action(ctrl, rig, name, ctrl_act, f0, f1, spec)
        done.append((name, act, f0, f1))
        print(f"GOLEM animation {name}: images {f0}-{f1} ({(f1 - f0) / G.FPS:.2f} s)")
    ctrl.animation_data.action = None
    for pb in ctrl.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        for c in pb.constraints:
            c.influence = 1.0
    push_nla(rig, done)
    renders = os.path.join(out_dir, "renders")
    if "--sheets" in argv:
        os.makedirs(renders, exist_ok=True)
        ctrl.hide_render = True
        yaws = [-35]
        if "--sheet-yaws" in argv:
            yaws = [int(v) for v in argv[argv.index("--sheet-yaws") + 1].split(",")]
        for name, act, f0, f1 in done:
            for yaw in yaws:
                render_sheet(rig, name, f0, f1, renders, yaw=yaw, high="--sheet-top" in argv)
    if "--no-export" not in argv:
        export_glb(rig, meshes, os.path.join(out_dir, G.NAME + ".glb"))
    # Scène laissée prête à consulter : repos affiché, squelette de contrôle rangé à part.
    coll = bpy.data.collections.new("Controle")
    sc.collection.children.link(coll)
    sc.collection.objects.unlink(ctrl)
    coll.objects.link(ctrl)
    ctrl.hide_viewport = True
    if done:
        preview(rig, "Idle" if "Idle" in bpy.data.actions else done[0][0])
        sc.frame_start, sc.frame_end = done[0][2], done[0][3]
    sc.frame_set(0)
