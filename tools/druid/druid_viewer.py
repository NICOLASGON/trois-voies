"""Visionneuse du Druide et de l'Ours dans Blender, côte à côte et animés.

    blender tools/druid/Bear.blend --python tools/druid/druid_viewer.py

Onglet « Druide » dans le panneau latéral de la vue 3D (touche N) : un bouton par animation. Le druide
joue les animations du Mage (assets/characters/Mage.glb), comme en jeu.
"""

import os

import bpy
from mathutils import Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
MAGE = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "characters", "Mage.glb"))
GAP = 1.9
# (libellé, animation)
DRUID = [("Repos", "2H_Melee_Idle"), ("Course", "Running_A"), ("Attaque", "1H_Ranged_Shoot"), ("A · Ronces", "Spellcast_Shoot"),
         ("Z · Sève de vie", "Spellcast_Raise"), ("E · Peau d'écorce", "Block"), ("R · Métamorphose", "Spellcast_Long"), ("Mort", "Death_A")]
BEAR = [("Repos", "Idle"), ("Galop", "Run"), ("Attaque", "Attack"), ("A · Coup de griffes", "Spell_Claws"), ("Z · Rugissement", "Spell_Roar"),
        ("E · Charge", "Spell_Charge"), ("R · Surgissement", "Rise"), ("Mort", "Death")]


def play(rig_name, name):
    rig = bpy.data.objects[rig_name]
    act = bpy.data.actions.get(name)
    if act is None:
        print("VIEWER animation absente :", name)
        return
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    ad = rig.animation_data_create()
    ad.action = act
    if ad.action_slot is None and len(act.slots):
        ad.action_slot = act.slots[0]
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = int(act.frame_range[0]), int(act.frame_range[1])
    sc.frame_set(sc.frame_start)


class DRUID_OT_play(bpy.types.Operator):
    bl_idname = "druid.play"
    bl_label = "Jouer l'animation"
    bl_description = "Joue cette animation en boucle"
    rig: bpy.props.StringProperty()
    name: bpy.props.StringProperty()

    def execute(self, context):
        play(self.rig, self.name)
        if not context.screen.is_animation_playing:
            bpy.ops.screen.animation_play()
        return {"FINISHED"}


class DRUID_PT_anims(bpy.types.Panel):
    bl_label = "Druide et Ours"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Druide"

    def draw(self, context):
        for title, rig, rows in (("Druide", "Rig_Druid", DRUID), ("Ours", "Rig_Bear", BEAR)):
            col = self.layout.column(align=True)
            col.label(text=title)
            for label, name in rows:
                op = col.operator("druid.play", text=label, icon="PLAY")
                op.rig, op.name = rig, name


def load_druid():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=MAGE)  # pour ses animations seulement
    for act in bpy.data.actions:
        act.use_fake_user = True
    for ob in set(bpy.data.objects) - before:
        bpy.data.objects.remove(ob)
    with bpy.data.libraries.load(os.path.join(HERE, "Druid.blend")) as (src, dst):
        dst.objects = [n for n in src.objects if not n.startswith("Review")]
    for ob in dst.objects:
        if ob is None:
            continue
        bpy.context.scene.collection.objects.link(ob)
        if ob.type == "ARMATURE":
            ob.name = "Rig_Druid"
            ob.location.x -= GAP


def show():
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type != "VIEW_3D":
                continue
            sp = area.spaces.active
            sp.shading.type = "MATERIAL"
            sp.overlay.show_overlays = False
            sp.show_region_ui = True
            r3 = sp.region_3d
            r3.view_perspective = "PERSP"
            r3.view_location = (0, -0.1, 1.2)
            r3.view_distance = 9.5
            r3.view_rotation = Vector((0.25, -1.0, 0.32)).to_track_quat("Z", "Y")
            with bpy.context.temp_override(window=win, area=area, region=next(r for r in area.regions if r.type == "WINDOW")):
                if not win.screen.is_animation_playing:
                    bpy.ops.screen.animation_play()
    return None


def main():
    bpy.utils.register_class(DRUID_OT_play)
    bpy.utils.register_class(DRUID_PT_anims)
    load_druid()
    bpy.data.objects["Rig_Bear"].location.x += GAP * 0.7
    for rig in ("Rig_Druid", "Rig_Bear"):
        bpy.data.objects[rig].hide_set(True)
    play("Rig_Druid", "2H_Melee_Idle")
    play("Rig_Bear", "Idle")
    if not bpy.app.background:
        bpy.app.timers.register(show, first_interval=1.0)


main()
