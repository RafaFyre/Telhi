"""Films the eagle's moves (eagle_moves.py).
blender -b --factory-startup --python-exit-code 1 -P tools/film-eagle.py -- <folder for the frames> <a gait, flight or a move> [three|side|front|back|face] [every] [first]
first: the frame to start on, to share a long film between several runs. A move is checked too: nothing through the ground, no limb overstretched, no jumps."""
import os
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.path.append(str(Path(__file__).parent))
from eagle_moves import *


def main():
    out, name, *rest = sys.argv[sys.argv.index('--') + 1:]
    view, every, first = rest + ['three', '1', '0'][len(rest):]
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    eagle.rng.seed('eagle')
    eagle.geo.clear()
    eagle.bird()
    mats = [eagle.material('eagle' + str(i), h) for i, h in enumerate(eagle.PALETTE + ['b7a27e', '5f7350', '6b805a'])]
    for m in mats:
        m.diffuse_color = m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value
    meshes = {}
    for id, (vs, fs, cs) in eagle.geo.items():
        me = bpy.data.meshes.new(id)
        me.from_pydata(vs, [], fs)
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set('material_index', cs)
        meshes[id] = me
    grounded = name in MOVES
    frames = play(name, 1 / 30) if grounded else journey(name, 1 / 30)
    # a checked ground, to see him travel
    size, xs, ys = 10 if grounded else 40, [p.x for _, p, *_ in frames], [p.y for _, p, *_ in frames]
    low = 0 if grounded else min(p.z for _, p, *_ in frames) - 45
    wide = 30 if grounded else 14
    cells = [(i, j) for i in range(int(min(xs) // size) - wide, int(max(xs) // size) + wide + 1) for j in range(int(min(ys) // size) - wide, int(max(ys) // size) + wide + 1)]
    ground = bpy.data.meshes.new('Ground')
    ground.from_pydata([((i + a) * size, (j + b) * size, low) for i, j in cells for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))], [], [[4 * n + k for k in range(4)] for n in range(len(cells))])
    for m in mats[-2:]:
        ground.materials.append(m)
    ground.polygons.foreach_set('material_index', [(i + j) % 2 for i, j in cells])
    scene.collection.objects.link(bpy.data.objects.new('Ground', ground))
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    sh.light, sh.color_type, sh.show_shadows, sh.show_cavity = 'STUDIO', 'MATERIAL', False, True
    sh.show_specular_highlight, sh.show_backface_culling = False, True
    scene.view_settings.view_transform, scene.view_settings.exposure = 'Standard', 1.5
    scene.world = bpy.data.worlds.new('Sky')
    scene.world.color = (.17, .23, .28)
    scene.render.resolution_x, scene.render.resolution_y = 800, 500
    cam = bpy.data.objects.new('Camera', bpy.data.cameras.new('Camera'))
    cam.data.clip_end, cam.data.lens = 3000, 42
    scene.collection.objects.link(cam)
    scene.camera = cam
    off = dict(three=(108, 98, 21), side=(4, 150, 4), front=(136, 6, 6), back=(-105, 30, 40), face=(30, 25, 3))[view]
    if grounded and view != 'face':
        off = [x * (.8 if name in ('take off', 'landing', 'ground slam', 'roar') or 'grapple' in name or 'wing' in name else .66) for x in off]
    puffs = []
    if name in DUST:
        import bmesh
        puff, bm = bpy.data.meshes.new('Puff'), bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1)
        bm.to_mesh(puff)
        puff.materials.append(mats[-3])
        puffs = [bpy.data.objects.new('Puff', puff) for _ in range(30)]
        for o in puffs:
            scene.collection.objects.link(o)
    prey = PREY.get(name)
    if prey:
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=prey['size'][0], depth=prey['size'][1])
        post = bpy.context.object
        post.data.materials.append(mats[eagle.TONGUE])
        beak = lambda t: (lambda p: next(m for id, m in eagle.pose(p) if id == 'head'))(frames[round(t * 30)][0]) @ Matrix.Translation(V((2.1, 0, -.95))) @ turn('X', 90) @ Matrix.Scale(1 / 1.5, 4)
    objs, look, eye, gaze, worst = [], None, None, None, dict(low=(9, 0), reach=(0, 0))
    for n, (pose, at, heading, *reach) in enumerate(frames):
        look = heading if look is None else look + (heading - look) * .04  # the camera is slow to follow a turn
        parts = eagle.pose(pose)
        if not objs:
            for id, _ in parts:
                objs.append(bpy.data.objects.new(id, meshes[id]))
                scene.collection.objects.link(objs[-1])
        eye = at.copy() if eye is None else eye.lerp(at, .5)
        if grounded and int(first) == 0:
            worst['reach'] = max(worst['reach'], *((round(x, 3), round(n / 30, 2), 'LlRr'[i]) for i, x in enumerate(reach[0])))
            worst['low'] = min(worst['low'], *((round((m @ v.co).z, 2), round(n / 30, 2), id) for id, m in parts if id in ('talon', 'primary', 'clump', 'head', 'jaw', 'rectrix', 'body') for v in list(meshes[id].vertices)[::1 if id == 'talon' else 7]))
        if n % int(every) != int(first):
            continue
        for o, (_, m) in zip(objs, parts):
            o.matrix_world = m
        at = eye + MIDDLE if grounded else at
        for i, o in enumerate(puffs):
            when, spot, big = DUST[name]
            age, a = (n / 30 - when) / (.75 + .3 * (i * 7 % 5) / 4), i * 2.39996
            o.hide_render = not 0 <= age < 1
            far = (12 + 30 * (1 - (1 - min(1, max(0, age))) ** 3) + 4 * sin(i * 5)) * big
            o.location = V(spot) + V((cos(a) * far, sin(a) * far, (1 + 4 * age) * big))
            o.scale = [max(.01, (2.2 + sin(i * 3)) * big * 1.6 * (min(1, age * 6) * (1 - age) ** .7 if 0 <= age < 1 else 0))] * 3
        if prey:
            t = n / 30
            if 'keys' in prey:
                a, b = next((a, b) for a, b in zip(prey['keys'], prey['keys'][1:]) if a[0] <= t < b[0])
                u = ((t - a[0]) / (b[0] - a[0])) ** 2
                post.matrix_world = Matrix.Translation(V(a[1]).lerp(V(b[1]), u)) @ turn('X', a[2] + (b[2] - a[2]) * u)
            else:
                t0, t1 = prey['held']
                if t < t0:  # it stands where he will take it
                    post.matrix_world = eagle.between(Matrix.Translation(beak(t0).translation), beak(t0), max(0, 1 - (t0 - t) / .06))
                elif t < t1:
                    post.matrix_world = beak(t)
                else:
                    u = min(t - t1, 1.32)
                    p = beak(t1).translation + V((62 * u, 6 * u, 26 * u - 45 * u * u))
                    p.z = max(p.z, prey['size'][0])
                    post.matrix_world = Matrix.Translation(p) @ turn('Y', 520 * u) @ turn('X', 90)
        if view == 'face':
            here = next(m for id, m in parts if id == 'head').translation - at
            gaze = here if n == 0 else gaze.lerp(here, .06)
            at = at + gaze + V((3, 0, 0))
        cam.location = at + turn('Z', look) @ V(off)
        cam.rotation_euler = (at + V((0, 0, -1)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = str(Path(out).resolve() / f'{n:04d}.png')
        bpy.ops.render.render(write_still=True)


    if grounded and int(first) == 0:
        print('CHECK', name, worst)


main()
