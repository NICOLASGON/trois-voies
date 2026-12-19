"""Animations du Sniper : squelette de contrôle, évaluation des poses, cuisson et export.

Chaque animation part d'une animation KayKit (jambes, bassin, balancement du corps) à laquelle on
ajoute des écarts de pose, et remplace les bras : le fusil est posé dans l'espace (prise en main,
direction du canon), la main droite le suit par cinématique inverse, la main gauche vient se poser
dessus ou va ailleurs. Le résultat est cuit image par image sur le squelette exporté, une action et
une piste NLA par animation.

Convention des poses (voir sniper_actions.py) : x = gauche du personnage, y = arrière, z = haut ;
les rotations sont données en degrés autour de ces axes, dans le repère porté par l'os parent.
"""

import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

import build_sniper as S
from sniper_actions import ACTIONS

CTRL_NAME = "Rig_Control"
SIDES = ("l", "r")
ARM = ("upperarm", "lowerarm", "wrist", "hand", "handslot")
LEG = ("upperleg", "lowerleg", "foot", "toes")
CENTER = ("root", "hips", "spine", "chest", "head")
DEFORM = list(CENTER) + [f"{b}.{s}" for s in SIDES for b in ARM + LEG]
ALIASES = {"ua": "upperarm", "la": "lowerarm", "wr": "wrist", "hd": "hand",
           "ul": "upperleg", "ll": "lowerleg", "ft": "foot", "to": "toes"}
PALM_X = 0.87  # centre de la main, le long du bras au repos
ELBOW_POLES = {"l": (0.75, 0.15, 0.55), "r": (-0.75, 0.35, 0.55)}  # coudes vers le bas et l'extérieur

RIG = {}  # repères mesurés au repos : "R0" (fusil), "K" (poignet droit dans le repère du fusil), "C0" (torse)


# --- Squelette de contrôle -----------------------------------------------------------------------

def build_control_rig(rig, rifle):
    """Copie du squelette, avec des cibles de cinématique inverse pour les bras : le poignet droit
    suit le fusil (position et orientation), la paume gauche atteint un point, les coudes visent
    des pôles."""
    S.set_pose(rig)
    bpy.context.view_layer.update()
    loc, rot, _ = rifle.matrix_world.decompose()
    RIG["R0"] = Matrix.Translation(loc) @ rot.to_matrix().to_4x4()
    RIG["K"] = RIG["R0"].inverted() @ rig.data.bones["wrist.r"].matrix_local
    RIG["C0"] = rig.data.bones["chest"].matrix_local.copy()

    ctrl = rig.copy()
    ctrl.data = rig.data.copy()
    ctrl.name = ctrl.data.name = CTRL_NAME
    bpy.context.scene.collection.objects.link(ctrl)
    ctrl.animation_data_clear()
    ctrl.show_in_front = True
    bpy.context.view_layer.objects.active = ctrl
    bpy.ops.object.mode_set(mode="EDIT")
    eb = ctrl.data.edit_bones
    for s, sx in (("l", 1.0), ("r", -1.0)):
        wrist, lower = eb[f"wrist.{s}"], eb[f"lowerarm.{s}"]
        palm = eb.new(f"palm.{s}")
        palm.head = wrist.head
        palm.tail = (sx * PALM_X, wrist.head.y, wrist.head.z)
        palm.parent = lower
        tp = eb.new(f"tgt_palm.{s}")
        tp.head = palm.tail
        tp.tail = palm.tail + Vector((0, 0, 0.1))
        tw = eb.new(f"tgt_wrist.{s}")
        tw.head, tw.tail = wrist.head, wrist.tail
        tw.matrix = wrist.matrix.copy()
        pole = eb.new(f"pole_elbow.{s}")
        pole.head = lower.head + Vector((0, 0.6, 0))
        pole.tail = pole.head + Vector((0, 0.1, 0))
        for b in (palm, tp, tw, pole):
            b.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ctrl.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for s in SIDES:
        # Poignet : atteint la cible et prend son orientation.
        ik = ctrl.pose.bones[f"lowerarm.{s}"].constraints.new("IK")
        ik.name = "IK_wrist"
        ik.target, ik.subtarget = ctrl, f"tgt_wrist.{s}"
        ik.pole_target, ik.pole_subtarget = ctrl, f"pole_elbow.{s}"
        ik.chain_count = 2
        ik.iterations = 200
        cr = ctrl.pose.bones[f"wrist.{s}"].constraints.new("COPY_ROTATION")
        cr.name = "Rot_wrist"
        cr.target, cr.subtarget = ctrl, f"tgt_wrist.{s}"
        cr.target_space = cr.owner_space = "WORLD"
        # Paume : le bras se plie pour que le centre de la main atteigne la cible, poignet droit.
        palm = ctrl.pose.bones[f"palm.{s}"]
        palm.lock_ik_x = palm.lock_ik_y = palm.lock_ik_z = True
        ik = palm.constraints.new("IK")
        ik.name = "IK_palm"
        ik.target, ik.subtarget = ctrl, f"tgt_palm.{s}"
        ik.pole_target, ik.pole_subtarget = ctrl, f"pole_elbow.{s}"
        ik.chain_count = 3
        ik.iterations = 200
    # Angle des pôles : celui qui laisse les bras au repos inchangés.
    deps = bpy.context.evaluated_depsgraph_get()
    for s in SIDES:
        for owner, cname, other in ((f"lowerarm.{s}", "IK_wrist", f"palm.{s}"), (f"palm.{s}", "IK_palm", f"lowerarm.{s}")):
            ik = ctrl.pose.bones[owner].constraints[cname]
            mute = [c for c in list(ctrl.pose.bones[other].constraints) + list(ctrl.pose.bones[f"wrist.{s}"].constraints)
                    if c != ik]
            for c in mute:
                c.influence = 0.0
            best = (1e9, 0.0)
            for ang in (-180, -90, 0, 90):
                ik.pole_angle = math.radians(ang)
                bpy.context.view_layer.update()
                ev = ctrl.evaluated_get(deps)
                err = 0.0
                for b in (f"upperarm.{s}", f"lowerarm.{s}"):
                    m, r = ev.pose.bones[b].matrix, ctrl.data.bones[b].matrix_local
                    err += sum((m.col[k].xyz - r.col[k].xyz).length for k in range(3))
                if err < best[0]:
                    best = (err, ang)
            ik.pole_angle = math.radians(best[1])
            print(f"SNIPER pôle {owner}: {best[1]}° (écart {best[0]:.4f})")
            for c in mute:
                c.influence = 1.0
    return ctrl


def _arm_mode(ctrl, side, mode):
    """Mode d'un bras : "wrist" (poignet sur sa cible, orientation comprise), "palm" (paume sur sa
    cible), None (bras laissé à l'animation de base)."""
    pb = ctrl.pose.bones
    pb[f"lowerarm.{side}"].constraints["IK_wrist"].influence = 1.0 if mode == "wrist" else 0.0
    pb[f"wrist.{side}"].constraints["Rot_wrist"].influence = 1.0 if mode == "wrist" else 0.0
    pb[f"palm.{side}"].constraints["IK_palm"].influence = 1.0 if mode == "palm" else 0.0


def _place(ctrl, bone, matrix):
    """Pose un os de contrôle sans parent à une matrice donnée (repère du squelette)."""
    loc, rot, _ = (ctrl.data.bones[bone].matrix_local.inverted() @ matrix).decompose()
    pb = ctrl.pose.bones[bone]
    pb.location = loc
    pb.rotation_quaternion = rot


# --- Pistes --------------------------------------------------------------------------------------

def _ease(kind, t):
    if kind == "linear":
        return t
    if kind == "in":
        return t * t
    if kind == "out":
        return 1.0 - (1.0 - t) ** 2
    return t * t * (3.0 - 2.0 * t)


def _expand_body(body):
    """{alias: valeur} -> {os: (rotation, translation)}. Un alias sans côté (« ul ») vaut pour les
    deux côtés, le droit par symétrie ; « ulL » / « ulR » visent un seul côté (valeurs données comme
    pour le côté gauche)."""
    out = {}
    for key, val in body.items():
        if len(val) == 2 and isinstance(val[0], (tuple, list)):
            r, t = val
        else:
            r, t = val, (0.0, 0.0, 0.0)
        if key in CENTER:
            out[key] = (tuple(r), tuple(t))
            continue
        side = None
        base = key
        if key[-1] in "LR" and key[:-1] in ALIASES:
            side, base = key[-1].lower(), key[:-1]
        for s in (SIDES if side is None else (side,)):
            rr, tt = tuple(r), tuple(t)
            if s == "r":
                rr, tt = (r[0], -r[1], -r[2]), (-t[0], t[1], t[2])
            out[f"{ALIASES[base]}.{s}"] = (rr, tt)
    return out


def build_tracks(keys):
    """[(image, {champ: valeur}, interpolation)] -> {champ: [(image, valeur, interpolation)]}.
    Un champ absent d'une clé garde sa dernière valeur ; « body » est éclaté par os."""
    tracks = {}
    for key in keys:
        frame, fields = key[0], key[1]
        ease = key[2] if len(key) > 2 else "smooth"
        for name, value in fields.items():
            if name == "body":
                for bone, v in _expand_body(value).items():
                    tracks.setdefault("body." + bone, []).append((frame, v, ease))
            else:
                tracks.setdefault(name, []).append((frame, value, ease))
    return tracks


def sample(track, f):
    """Valeurs de part et d'autre de l'image `f` et position entre les deux : (a, b, t)."""
    if f <= track[0][0]:
        return track[0][1], track[0][1], 0.0
    for (fa, va, _), (fb, vb, ease) in zip(track, track[1:]):
        if fa <= f <= fb:
            return va, vb, _ease(ease, (f - fa) / max(fb - fa, 1e-6))
    return track[-1][1], track[-1][1], 0.0


def _lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def _delta(rest3, r):
    rx, ry, rz = (math.radians(a) for a in r)
    d = Matrix.Rotation(rx, 3, "X") @ Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rz, 3, "Z")
    return (rest3.inverted() @ d @ rest3).to_quaternion()


def _gun_matrix(g, chest_xf):
    """Repère du fusil (poignée à l'origine, canon vers -y, dessus vers +z) pour une pose donnée :
    pos (poignée), aim (direction du canon), up (dessus), space ("chest" : suit le torse, ou "world")."""
    aim = Vector(g["aim"]).normalized()
    y = -aim
    x = y.cross(Vector(g.get("up", (0, 0, 1)))).normalized()
    z = x.cross(y).normalized()
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(g["pos"])
    return chest_xf @ m if g.get("space", "chest") == "chest" else m


def _point(p, chest_xf, gun):
    """Point donné dans le repère du torse (x, y, z), du monde ("world", p) ou du fusil ("gun", p)."""
    if isinstance(p[0], str):
        if p[0] == "world":
            return Vector(p[1])
        if p[0] == "gun":
            return gun @ Vector(p[1])
        p = p[1]
    return chest_xf @ Vector(p)


# --- Cuisson -------------------------------------------------------------------------------------

def _assign(ad, act):
    ad.action = act
    try:
        if act is not None and len(act.slots):
            ad.action_slot = act.slots[0]
    except Exception:
        pass


def sample_base(ctrl, spec, frames):
    """Pose de l'animation KayKit de base à chaque image : [{os: (translation, rotation)}]."""
    base = spec.get("base")
    if not base:
        return [None] * len(frames)
    name = base[0]
    speed = base[1] if len(base) > 1 else 1.0
    start = base[2] if len(base) > 2 else 0.0
    loop = base[3] if len(base) > 3 else True
    act = bpy.data.actions[name]
    length = act.frame_range[1] - act.frame_range[0]
    ad = ctrl.animation_data_create()
    _assign(ad, act)
    sc = bpy.context.scene
    out = []
    for f in frames:
        t = start + (f - frames[0]) * speed
        t = t % length if loop else min(max(t, 0.0), length)
        if loop and length - t < 1e-3:
            t = 0.0
        sc.frame_set(int(math.floor(t)), subframe=t - math.floor(t))
        out.append({b: (ctrl.pose.bones[b].location.copy(), ctrl.pose.bones[b].rotation_quaternion.copy())
                    for b in DEFORM})
    ad.action = None
    return out


def evaluate(ctrl, spec):
    """Matrices des os exportés à chaque image de l'animation : [{os: matrice}]."""
    f0, f1 = spec["keys"][0][0], spec["keys"][-1][0]
    frames = list(range(f0, f1 + 1))
    base = sample_base(ctrl, spec, frames)
    tracks = build_tracks(spec["keys"])
    rest3 = {b: ctrl.data.bones[b].matrix_local.to_3x3() for b in DEFORM}
    arms = {s: spec.get("arms", {}).get(s, "wrist" if s == "r" else "palm") for s in SIDES}
    for s in SIDES:
        _arm_mode(ctrl, s, arms[s])
    deps = bpy.context.evaluated_depsgraph_get()
    out = []
    for i, f in enumerate(frames):
        a, b, t = sample(tracks["base_w"], f) if "base_w" in tracks else (1.0, 1.0, 0.0)
        base_w = a + (b - a) * t
        for bone in DEFORM:
            pb = ctrl.pose.bones[bone]
            loc, rot = Vector(), Quaternion()
            if base[i] is not None and base_w > 0.0:
                loc = base[i][bone][0] * base_w
                rot = Quaternion().slerp(base[i][bone][1], base_w)
            side = bone[-1] if bone[-2] == "." else None
            if side and bone[:-2] in ARM and arms[side]:
                loc, rot = Vector(), Quaternion()  # bras mené par ses cibles
            tr = tracks.get("body." + bone)
            if tr:
                va, vb, tt = sample(tr, f)
                r, tv = _lerp(va[0], vb[0], tt), _lerp(va[1], vb[1], tt)
                rot = _delta(rest3[bone], r) @ rot
                loc = loc + rest3[bone].inverted() @ Vector(tv)
            pb.location = loc
            pb.rotation_quaternion = rot
        ctrl.update_tag()
        bpy.context.view_layer.update()
        ev = ctrl.evaluated_get(deps)
        chest_xf = ev.pose.bones["chest"].matrix @ RIG["C0"].inverted()
        ga, gb, t = sample(tracks["gun"], f)
        ma, mb = _gun_matrix(ga, chest_xf), _gun_matrix(gb, chest_xf)
        gun = Matrix.Translation(ma.translation.lerp(mb.translation, t)) @ \
            ma.to_quaternion().slerp(mb.to_quaternion(), t).to_matrix().to_4x4()
        _place(ctrl, "tgt_wrist.r", gun @ RIG["K"])
        if "lh" in tracks:
            pa, pb_, t = sample(tracks["lh"], f)
            p = _point(pa, chest_xf, gun).lerp(_point(pb_, chest_xf, gun), t)
            _place(ctrl, "tgt_palm.l", Matrix.Translation(p))
        for s in SIDES:
            tr = tracks.get("elbow_" + s)
            if tr:
                pa, pb_, t = sample(tr, f)
                p = _point(pa, chest_xf, gun).lerp(_point(pb_, chest_xf, gun), t)
            else:
                p = chest_xf @ Vector(ELBOW_POLES[s])
            _place(ctrl, f"pole_elbow.{s}", Matrix.Translation(p))
        ctrl.update_tag()
        bpy.context.view_layer.update()
        ev = ctrl.evaluated_get(deps)
        out.append({b: ev.pose.bones[b].matrix.copy() for b in DEFORM})
    return f0, f1, out


def bake_action(rig, name, f0, mats):
    """Écrit une action à clés denses pour les os exportés."""
    rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    parent = {b.name: (b.parent.name if b.parent else None) for b in rig.data.bones}
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    ad = rig.animation_data_create()
    ad.action = act
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        pb.scale = Vector((1.0, 1.0, 1.0))
    prev = {}
    for i, frame in enumerate(mats):
        for b in DEFORM:
            p = parent[b]
            if p is None:
                basis = rest[b].inverted() @ frame[b]
            else:
                basis = (rest[p].inverted() @ rest[b]).inverted() @ (frame[p].inverted() @ frame[b])
            loc, rot, _ = basis.decompose()
            if b in prev and prev[b].dot(rot) < 0.0:
                rot.negate()
            prev[b] = rot.copy()
            pb = rig.pose.bones[b]
            pb.rotation_quaternion = rot
            pb.keyframe_insert("rotation_quaternion", frame=f0 + i)
            pb.location = loc
            pb.keyframe_insert("location", frame=f0 + i)
    for fc in _fcurves(act, ad):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    act.frame_start, act.frame_end = f0, f0 + len(mats) - 1
    act.use_frame_range = True
    return act


def _fcurves(act, ad):
    try:
        from bpy_extras import anim_utils
        cb = anim_utils.action_get_channelbag_for_slot(act, ad.action_slot)
        return list(cb.fcurves) if cb else []
    except Exception:
        return list(act.fcurves)


def push_nla(rig, actions):
    """Une piste NLA par animation (l'export glTF en fait une animation par piste). Les pistes des
    animations KayKit importées sont retirées : le jeu les emprunte aux modèles d'origine."""
    ad = rig.animation_data
    ad.action = None
    for tr in list(ad.nla_tracks):
        ad.nla_tracks.remove(tr)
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


def preview(rig, name, frame=None):
    """Met l'animation `name` en lecture sur le squelette exporté (aperçu dans Blender, rendus)."""
    S.set_pose(rig, name, bpy.context.scene.frame_current if frame is None else frame)


# --- Export --------------------------------------------------------------------------------------

def export_glb(rig, meshes, rifle, path):
    S.set_pose(rig)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in [rig, rifle] + meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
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

def render_sheet(rig, name, f0, f1, out_dir, cols=7, yaw=-40, cell=(400, 400), top=False):
    import numpy as np
    sc = bpy.context.scene
    cam = S.setup_render(cell)
    if top:  # vue plongeante, proche de la caméra du jeu
        S.aim_camera(cam, yaw, 6.5, (0, -0.5, 0.7), 8.0, 80)
    else:
        S.aim_camera(cam, yaw, 8.0, (0, -0.5, 0.9), 2.2, 86)
    frames = [round(f0 + (f1 - f0) * k / (cols - 1)) for k in range(cols)]
    tiles = []
    tmp = os.path.join(out_dir, "_tile.png")
    for f in frames:
        preview(rig, name, f)
        sc.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(tmp)
        w, h = im.size
        tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    sheet = np.concatenate(tiles, axis=1)
    h, w, _ = sheet.shape
    out = bpy.data.images.new("sheet", w, h, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = os.path.join(out_dir, f"anim_{name}_{yaw:+04d}{'_top' if top else ''}.png")
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    if os.path.exists(tmp):
        os.remove(tmp)
    return sheet


def render_video(rig, done, out_dir, size=(600, 600)):
    """Film de contrôle : toutes les animations à la suite, avec leur nom, de trois quarts
    (renders/film/face) et vues de la caméra du jeu (renders/film/jeu). À assembler avec ffmpeg :
        ffmpeg -framerate 30 -i film/face/%05d.png -framerate 30 -i film/jeu/%05d.png \
               -filter_complex hstack -pix_fmt yuv420p animations.mp4"""
    sc = bpy.context.scene
    cam = S.setup_render(size)
    views = {"face": (-40, 8.0, (0, -0.5, 0.9), 2.2, 80), "jeu": (-25, 6.5, (0, -0.6, 0.7), 8.0, 70)}
    for view in views:
        d = os.path.join(out_dir, "film", view)
        os.makedirs(d, exist_ok=True)
        for f in os.listdir(d):
            os.remove(os.path.join(d, f))
    curve = bpy.data.curves.new("ReviewLabel", "FONT")
    curve.size = 0.045
    label = bpy.data.objects.new("ReviewLabel", curve)
    mat = bpy.data.materials.new("ReviewLabel")
    mat.use_nodes = True
    b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (1, 1, 1, 1)
    b.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    b.inputs["Emission Strength"].default_value = 1.0
    curve.materials.append(mat)
    sc.collection.objects.link(label)
    label.parent = cam
    n = 0
    for name, act, f0, f1 in done:
        loop = ACTIONS[name].get("loop")
        loops = 2 if loop and f1 - f0 < 40 else 1
        seq = [f for _ in range(loops) for f in range(int(f0), int(f1) + (0 if loop else 1))] + ([] if loop else [int(f1)] * 8)
        curve.body = name
        for f in seq:
            preview(rig, name, f)
            for view, (yaw, dist, target, elev, lens) in views.items():
                S.aim_camera(cam, yaw, dist, target, elev, lens)
                label.hide_render = view != "face"
                label.location = (-0.30 * 50.0 / lens, -0.29 * 50.0 / lens, -1.0)
                label.scale = (50.0 / lens,) * 3
                sc.render.filepath = os.path.join(out_dir, "film", view, f"{n:05d}.png")
                bpy.ops.render.render(write_still=True)
            n += 1
    bpy.data.objects.remove(label)
    print(f"SNIPER film : {n} images")


# --- Programme -----------------------------------------------------------------------------------

def build(rig, meshes, rifle, out_dir, argv):
    sc = bpy.context.scene
    ctrl = build_control_rig(rig, rifle)
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    done = []
    for name, spec in ACTIONS.items():
        if only and name not in only:
            continue
        f0, f1, mats = evaluate(ctrl, spec)
        act = bake_action(rig, name, f0, mats)
        done.append((name, act, f0, f1))
        print(f"SNIPER animation {name}: images {f0}-{f1} ({(f1 - f0) / S.FPS:.2f} s)")
    for pb in ctrl.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    push_nla(rig, done)
    if "--sheets" in argv:
        import numpy as np
        renders = os.path.join(out_dir, "renders")
        os.makedirs(renders, exist_ok=True)
        ctrl.hide_render = True
        yaws = [int(v) for v in argv[argv.index("--sheet-yaws") + 1].split(",")] if "--sheet-yaws" in argv else [-40]
        rows = []
        for name, act, f0, f1 in done:
            for yaw in yaws:
                rows.append(render_sheet(rig, name, f0, f1, renders, yaw=yaw, top="--sheet-top" in argv))
        sheet = np.concatenate(rows[::-1], axis=0)
        h, w, _ = sheet.shape
        img = bpy.data.images.new("sheet", w, h, alpha=True)
        img.pixels.foreach_set(sheet.ravel())
        img.filepath_raw = os.path.join(renders, "animations.png")
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
    if "--video" in argv:
        ctrl.hide_render = True
        render_video(rig, done, os.path.join(out_dir, "renders"))
    if "--no-export" not in argv:
        export_glb(rig, meshes, rifle, os.path.join(out_dir, S.NAME + ".glb"))
    # Squelette de contrôle rangé à part.
    coll = bpy.data.collections.new("Controle")
    sc.collection.children.link(coll)
    sc.collection.objects.unlink(ctrl)
    coll.objects.link(ctrl)
    coll.hide_viewport = True
    return done
