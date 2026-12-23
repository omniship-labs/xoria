"""Builds every villager into assets/art/villagers/villagers.glb, and pictures of them.

    python3 -c "import bpy, runpy, sys; sys.argv = sys.argv[1:]; runpy.run_path(sys.argv[0])" \
        art/villagers/scripts/build_villagers.py [--pictures]
    or: Blender -b -P art/villagers/scripts/build_villagers.py -- --pictures

One mesh each, named <land>-<name>. --pictures also draws a line-up of each land's
people to art/villagers/renders/. After building, let Godot import the .glb.
"""
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from figure import Shape, build, col  # noqa: E402
from people import LANDS  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "../../.."))
MOST = 1500  # triangles in one villager; Godot draws simpler ones further away


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    made = {}
    for land, people in LANDS.items():
        for who in people:
            ob = bpy.data.objects.new(f"{land}-{who['name']}", build(who))
            ob["tall"] = who["tall"]
            ob["still"] = who["carries"] == "still"
            scene.collection.objects.link(ob)
            made[ob.name] = ob
            tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            print(f"{ob.name}: {tris}")
            assert tris <= MOST, f"{ob.name} has {tris} triangles"
    out = os.path.join(REPO, "assets/art/villagers/villagers.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_yup=True, export_animations=False, export_extras=True)
    print("wrote", out, os.path.getsize(out), flush=True)
    if "--pictures" in sys.argv:
        pictures(scene, made)


def pictures(scene, made):
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising = 24, True
    scene.render.resolution_x, scene.render.resolution_y = 1200, 420
    scene.render.image_settings.file_format = "JPEG"
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("sky")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"].inputs
    sky[0].default_value, sky[1].default_value = (0.72, 0.84, 1, 1), 0.95
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.color, sun.data.angle, sun.rotation_euler = 2.6, (1, 0.92, 0.78), 0.1, (1.0, 0, 2.65)
    ground = Shape()
    ground.lathe([(9, 0), (0.001, 0.001)], col("8fbf62"), n=48)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    for ob in (sun, camera, bpy.data.objects.new("ground", ground.finish("ground"))):
        scene.collection.objects.link(ob)
    scene.camera, camera.data.lens = camera, 54
    camera.location = (0, 8.2, 1.7)
    camera.rotation_euler = (Vector((0, 0, 0.62)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    for land, people in LANDS.items():
        for ob in made.values():
            ob.hide_render = True
        for i, who in enumerate(people):
            ob = made[f"{land}-{who['name']}"]
            ob.hide_render = False
            ob.location = ((2.5 - i) * 0.8, 0, 0)
            ob.rotation_euler = (0, 0, (i - 2.5) * -0.08 - 0.12)
            ob.scale = (who["tall"],) * 3
        scene.render.filepath = os.path.join(REPO, f"art/villagers/renders/{land}.jpg")
        bpy.ops.render.render(write_still=True)


main()
