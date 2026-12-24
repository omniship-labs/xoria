"""Builds every animal into assets/art/animals/animals.glb, and a picture of them.

    python3 -c "import bpy, runpy, sys; sys.argv = sys.argv[1:]; runpy.run_path(sys.argv[0])" \
        art/animals/scripts/build_animals.py [--pictures]

One mesh each, named after its kind; the ones that come as a flock or a shoal are one
mesh too. After building, let Godot import the .glb.
"""
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from animals import CAST, FLOCKS  # noqa: E402
from creature import Creature, col  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "../../.."))
MOST = 1500  # triangles in one mesh, the same as a villager
LINES = [["stag", "deer", "fox", "squirrel", "jay", "owl"],
         ["brown_goat", "raven", "snow_hare", "seal", "snowy_owl", "marmot", "heron"],
         ["tortoise", "lizard", "sheep", "dog", "cat", "duck", "hare", "songbird"],
         ["capybara", "monkey", "parrot", "frog", "red_frog", "pink_dolphin", "otter"],
         ["dolphin", "turtle", "octopus", "crab", "gull", "pelican"]]


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene, made = bpy.context.scene, {}
    for name, make in {**CAST, **FLOCKS}.items():
        shape = make()
        me = shape.finish_flock(name, make.count) if name in FLOCKS else shape.finish(name)
        ob = made[name] = bpy.data.objects.new(name, me)
        if name in FLOCKS:
            ob["count"] = make.count
        scene.collection.objects.link(ob)
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        size = [max(v.co[i] for v in me.vertices) - min(v.co[i] for v in me.vertices) for i in range(3)]
        print(f"{name}: {tris} triangles, {size[0]:.2f} x {size[1]:.2f} x {size[2]:.2f} m")
        assert tris <= MOST, f"{name} has {tris} triangles"
    out = os.path.join(REPO, "assets/art/animals/animals.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_yup=True, export_animations=False, export_extras=True)
    print("wrote", out, os.path.getsize(out), flush=True)
    if "--pictures" in sys.argv:
        pictures(scene, made)


def pictures(scene, made):
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising = 16, True
    scene.render.resolution_x, scene.render.resolution_y = 1800, 480
    scene.render.image_settings.file_format = "JPEG"
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("sky")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"].inputs
    sky[0].default_value, sky[1].default_value = (0.72, 0.84, 1, 1), 0.95
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.color, sun.data.angle, sun.rotation_euler = 2.6, (1, 0.92, 0.78), 0.1, (1.0, 0, 2.65)
    ground = Creature()
    ground.lathe([(9, 0), (0.001, 0.001)], col("8fbf62"), n=48)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    for ob in (sun, camera, bpy.data.objects.new("ground", ground.finish("ground"))):
        scene.collection.objects.link(ob)
    scene.camera, camera.data.lens = camera, 70
    camera.location = (0, 8.2, 2.6)
    camera.rotation_euler = (Vector((0, 0, 0.3)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    os.makedirs(os.path.join(REPO, "art/animals/renders"), exist_ok=True)
    afloat = {"dolphin": 0.14, "pink_dolphin": 0.14, "turtle": 0.06, "octopus": 0.05, "otter": 0.08, "duck": 0.02}
    for line, names in enumerate(LINES):
        for ob in made.values():
            ob.hide_render = True
        step = 4.0 / len(names)
        for i, name in enumerate(names):
            ob = made[name]
            ob.hide_render = False
            ob.location = ((len(names) / 2 - 0.5 - i) * step, 0, afloat.get(name, 0))
            ob.rotation_euler = (0, 0, -0.75)
        scene.render.filepath = os.path.join(REPO, f"art/animals/renders/line_{line + 1}.jpg")
        bpy.ops.render.render(write_still=True)


main()
