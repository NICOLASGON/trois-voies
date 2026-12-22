"""Visionneuse des animations du Dragon dans Blender.

    blender Dragon.blend --python dragon_viewer.py

Ajoute l'onglet « Dragon » dans le panneau latéral de la vue 3D (touche N) : un bouton par animation.
"""

import math

import os

import bpy
from mathutils import Euler, Quaternion, Vector

RIG = "Rig_Dragon"
LABELS = {
    "Idle": "Repos (vol stationnaire)", "Fly": "Déplacement", "Attack": "Attaque",
    "Spell_Ember": "A · Braise bondissante", "Spell_Gust": "Z · Bourrasque", "Takeoff": "E · Plein ciel (envol)",
    "Spell_Breath": "R · Souffle du dragon", "Channel": "Canalisation (rappel)", "Death": "Mort",
}


def play(name, context=None):
    rig = bpy.data.objects[RIG]
    act = bpy.data.actions[name]
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    ad = rig.animation_data
    ad.action = act
    try:
        if ad.action_slot is None and len(act.slots):
            ad.action_slot = act.slots[0]
    except Exception:
        pass
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = int(act.frame_range[0]), int(act.frame_range[1])
    sc.frame_set(sc.frame_start)


class DRAGON_OT_play(bpy.types.Operator):
    bl_idname = "dragon.play"
    bl_label = "Jouer l'animation"
    bl_description = "Joue cette animation du dragon en boucle"
    name: bpy.props.StringProperty()

    def execute(self, context):
        play(self.name)
        if not context.screen.is_animation_playing:
            bpy.ops.screen.animation_play()
        return {"FINISHED"}


class DRAGON_PT_anims(bpy.types.Panel):
    bl_label = "Animations du dragon"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Dragon"

    def draw(self, context):
        col = self.layout.column(align=True)
        rig = bpy.data.objects.get(RIG)
        current = rig.animation_data.action.name if rig and rig.animation_data and rig.animation_data.action else ""
        for name, label in LABELS.items():
            if name in bpy.data.actions:
                op = col.operator("dragon.play", text=label, icon="PLAY" if name != current else "RADIOBUT_ON",
                                  depress=name == current)
                op.name = name
        self.layout.operator("screen.animation_play", text="Lecture / pause", icon="PAUSE")


def _setup():
    wm = bpy.context.window_manager
    if not wm.windows:
        return 0.5
    win = wm.windows[0]
    for area in win.screen.areas:
        if area.type != "VIEW_3D":
            continue
        space = area.spaces.active
        space.shading.type = "MATERIAL"
        space.overlay.show_bones = False
        space.overlay.show_floor = True
        space.show_region_ui = True
        r3d = space.region_3d
        r3d.view_perspective = "PERSP"
        r3d.view_location = Vector((0.0, 0.0, 2.1))
        r3d.view_distance = 10.0
        r3d.view_rotation = Euler((math.radians(72), 0.0, math.radians(-32))).to_quaternion()
        region = next(r for r in area.regions if r.type == "WINDOW")
        play(os.environ.get("DRAGON_ANIM", "Idle"))
        with bpy.context.temp_override(window=win, area=area, region=region):
            if not win.screen.is_animation_playing:
                bpy.ops.screen.animation_play()
        break
    return None


for cls in (DRAGON_OT_play, DRAGON_PT_anims):
    bpy.utils.register_class(cls)
bpy.app.timers.register(_setup, first_interval=1.0)
