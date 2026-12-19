"""Visionneuse des animations du Sniper dans Blender.

    blender Sniper.blend --python sniper_viewer.py

Ajoute l'onglet « Sniper » dans le panneau latéral de la vue 3D (touche N) : un bouton par animation.
"""

import math
import os

import bpy
from mathutils import Euler, Quaternion, Vector

RIG = "Rig"
LABELS = {
    "Rifle_Idle": "Attente (port d'arme)", "Rifle_Run": "Course", "Rifle_Shoot": "Tir debout",
    "Rifle_Aim": "Visée debout", "Rifle_Plant": "Pose d'une mine",
    "Prone_In": "Se coucher", "Prone_Idle": "Couché, à l'affût", "Prone_Shoot": "Tir couché",
    "Prone_Out": "Se relever",
    # Animations KayKit que le jeu emprunte telles quelles.
    "Hit_A": "Coup reçu (KayKit)", "Death_A": "Mort (KayKit)", "Spellcasting": "Rappel (KayKit)",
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
        if len(act.slots):
            ad.action_slot = act.slots[0]
    except Exception:
        pass
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = int(act.frame_range[0]), int(act.frame_range[1])
    sc.frame_set(sc.frame_start)


class SNIPER_OT_play(bpy.types.Operator):
    bl_idname = "sniper.play"
    bl_label = "Jouer l'animation"
    bl_description = "Joue cette animation du sniper en boucle"
    name: bpy.props.StringProperty()

    def execute(self, context):
        play(self.name)
        if not context.screen.is_animation_playing:
            bpy.ops.screen.animation_play()
        return {"FINISHED"}


class SNIPER_PT_anims(bpy.types.Panel):
    bl_label = "Animations du sniper"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Sniper"

    def draw(self, context):
        col = self.layout.column(align=True)
        rig = bpy.data.objects.get(RIG)
        current = rig.animation_data.action.name if rig and rig.animation_data and rig.animation_data.action else ""
        for name, label in LABELS.items():
            if name in bpy.data.actions:
                op = col.operator("sniper.play", text=label, icon="PLAY" if name != current else "RADIOBUT_ON",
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
        space.overlay.show_floor = False
        space.show_region_ui = True
        r3d = space.region_3d
        r3d.view_perspective = "PERSP"
        r3d.view_location = Vector((0.0, -0.4, 0.95))
        r3d.view_distance = 6.5
        r3d.view_rotation = Euler((math.radians(72), 0.0, math.radians(-38))).to_quaternion()
        region = next(r for r in area.regions if r.type == "WINDOW")
        play(os.environ.get("SNIPER_ANIM", "Rifle_Idle"))
        with bpy.context.temp_override(window=win, area=area, region=region):
            if not win.screen.is_animation_playing:
                bpy.ops.screen.animation_play()
        break
    return None


for cls in (SNIPER_OT_play, SNIPER_PT_anims):
    bpy.utils.register_class(cls)
bpy.app.timers.register(_setup, first_interval=1.0)
