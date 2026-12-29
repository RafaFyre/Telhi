"""What the Lobby Beasts' generators share (tarantulas.py, hogs.py): low-poly solids, hair, the howdah's floor, the packed
stream ShellrazerMeshes.luau bakes, and the pictures. Units, axes and stream format are tools/shellrazer.py's: an adult's
unit is 10 studs, the nose points down +X, z is up, feet at 0.
"""
import bpy, bmesh, struct, random
from pathlib import Path
from math import sin, cos, pi
from mathutils import Vector as V, Matrix

ROOT = Path.cwd()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
geo, rng = {}, random.Random()
HOWDAH = '66391f 93552b b47239 343638 e1b76b'.split()  # the last five slots of every palette: timber, plank, plank light, iron, brass


def start(name):
    global g
    g = geo.setdefault(name, ([], [], []))


def add(verts, faces, c):
    vs, fs, cs = g
    n = len(vs)
    vs.extend(tuple(v) for v in verts)
    fs.extend(tuple(n + i for i in f) for f in faces)
    cs.extend([c] * len(faces) if isinstance(c, int) else c)


def loft(rows, c, seams=None):
    """Rings joined up and capped. c: a color, or a color per band; seams(j, i, color) may recolor a face."""
    n, m = len(rows[0]), len(rows)
    band = (lambda j: c) if isinstance(c, int) else (lambda j: c[j])
    fs, cs = [tuple(range(n))], [band(0)]
    for j in range(m - 1):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            fs.append((a, b, b + n, a + n))
            cs.append(seams(j, i, band(j)) if seams else band(j))
    fs.append(tuple(range(n * (m - 1), n * m)))
    add([v for r in rows for v in r], fs, cs + [band(m - 2)])


def across(x, y, z, w, up, down, n=12, p=2.0):
    """A cross-section at x: w to each side, up and down from z; p over 2 squares it off."""
    out = []
    for i in range(n):
        t = 2 * pi * (i + .5) / n
        c, s = cos(t), sin(t)
        r = (abs(c) ** p + abs(s) ** p) ** (-1 / p)
        out.append(V((x, y + w * r * c, z + (up if s > 0 else down) * r * s)))
    return out


def beam(p, q, w, h, c, n=4):
    p, q = V(p), V(q)
    axis = (q - p).normalized()
    u = axis.cross(V((0, 0, 1)) if abs(axis.z) < .99 else V((1, 0, 0))).normalized()
    v = axis.cross(u)
    r = .707107 if n == 4 else .5
    loft([[pt + u * w * r * cos((2 * i + 1) * pi / n) + v * h * r * sin((2 * i + 1) * pi / n) for i in range(n)] for pt in (p, q)], c)


def box(x, y, z, a, b, h, c):
    beam((x - a / 2, y, z), (x + a / 2, y, z), b, h, c)


def spike(at, out, length, width, c):
    """One stiff hair: a three-sided cone, open where it's sunk in the skin."""
    out = out.normalized()
    u = out.cross(V((0, 0, 1)) if abs(out.z) < .9 else V((1, 0, 0))).normalized()
    v = out.cross(u)
    base = at - out * width
    add([base + (u * cos(a) + v * sin(a)) * width for a in (0, 2 * pi / 3, 4 * pi / 3)] + [at + out * length],
        [(0, 1, 3), (1, 2, 3), (2, 0, 3)], c)


def furry(rows, count, length, lean, colors, keep=None, width=.055, comb=None):
    """Scatters spikes over a loft's sides, leaning toward `lean`, evenly by area. comb: lie
    along the skin instead, lifted off it by this much."""
    n = len(rows[0])
    quads = []
    for j in range(len(rows) - 1):
        middle = sum((v for v in rows[j] + rows[j + 1]), V()) / (2 * n)
        for i in range(n):
            q = [V(rows[j][i]), V(rows[j][(i + 1) % n]), V(rows[j + 1][(i + 1) % n]), V(rows[j + 1][i])]
            normal = (q[2] - q[0]).cross(q[3] - q[1])
            if normal.dot(sum(q, V()) / 4 - middle) < 0:
                normal = -normal
            if normal.length > 1e-6:
                quads.append((q, normal.length, normal.normalized()))
    for q, _, normal in rng.choices(quads, [a for _, a, _ in quads], k=round(count)):
        a, b = rng.random(), rng.random()
        at = q[0].lerp(q[1], a).lerp(q[3].lerp(q[2], a), b)
        if keep and not keep(at):
            continue
        jitter = V((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * .3
        way = normal + V(lean) + jitter
        if comb is not None:
            way = V(lean) + jitter
            way = (way - normal * way.dot(normal)).normalized() + normal * comb
        spike(at, way, length * rng.uniform(.65, 1.25), width, rng.choice(colors))


# Where the howdah's floor runs (x0, x1, half width), under the Adult's towers, and its top. Tarantula.luau and Hog.luau have the same.
FLOOR = [(3.4, 6.35, 1.75), (-3.45, 3.4, 5.35), (-6.85, -3.45, 1.95)]
TOP = 14.73


def platform(timber=14):
    """The howdah's floor. timber: the palette slot of the first of HOWDAH."""
    TIMBER, PLANK, PLANK2, IRON, BRASS = range(timber, timber + 5)
    for x0, x1, w in FLOOR:
        n = max(1, round((x1 - x0) / .55))
        for i in range(n):
            a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
            box((a + b) / 2, 0, TOP - .15, b - a - .03, 2 * w, .3, PLANK if i % 2 else PLANK2)
        for s in (-1, 1):
            box((x0 + x1) / 2, s * (w - .1), TOP - .5, x1 - x0, .28, .5, TIMBER)
            for i in range(3):
                box(x0 + (x1 - x0) * (i + .5) / 3, s * (w + .08), TOP - .5, .3, .12, .3, BRASS)
        for x in (x0 + .15, x1 - .15):
            box(x, 0, TOP - .5, .3, 2 * w, .5, TIMBER)


def material(name, h):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    b.inputs['Base Color'].default_value = [v / 12.92 if v < .04045 else ((v + .055) / 1.055) ** 2.4 for v in c] + [1]
    b.inputs['Roughness'].default_value = .8
    return m


def make(prefix, name, k, animal, copies, tool):
    """Meshes, the packed stream (tools/shellrazer.py's format) and each piece's middle and size. copies: how often each is drawn."""
    geo.clear()
    rng.seed(name)
    animal(name, k)
    mats = [material(name + str(i), h) for i, h in enumerate(k['palette'])]
    layout, encoded, meshes, total = {}, {}, {}, 0
    for id, (vs, fs, cs) in geo.items():
        mesh = bpy.data.meshes.new(name + ' ' + id)
        mesh.from_pydata(vs, [], fs)
        for m in mats:
            mesh.materials.append(m)
        for poly, c in zip(mesh.polygons, cs):
            poly.material_index = c
        bm = bmesh.new()
        bm.from_mesh(mesh)
        # Closed pieces face outward; the open cones and girths are already wound by hand, checked below
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        ext = [(min(a), max(a)) for a in zip(*[v.co for v in mesh.vertices])]
        layout[id] = [round((a + b) / 2, 5) for a, b in ext] + [round(b - a, 5) for a, b in ext]
        center = V(layout[id][:3])
        q = [tuple(round(t * 1000) for t in (v.co.x - center.x, v.co.z - center.z, -(v.co.y - center.y))) for v in mesh.vertices]
        raw = bytearray(struct.pack('<H', len(q)))
        for p in q:
            raw.extend(struct.pack('<hhh', *p))
        for f in mesh.polygons:
            a, b, c = [V(q[i]) for i in f.vertices]
            if (b - a).cross(c - a).length_squared > 0:
                raw.extend(struct.pack('<HHHB', *f.vertices, f.material_index))
        encoded[id] = raw.hex()
        assert len(mesh.polygons) < 20000 and len(q) < 60000, id
        n = copies.get(id, 1)
        total += len(mesh.polygons) * n
        print(name, id, len(mesh.polygons), 'triangles', f'x{n}' if n > 1 else '')
        meshes[id] = mesh
    print(name, total, 'triangles drawn')
    with open(ROOT / f'src/shared/{prefix}{name}Geometry.luau', 'w', newline='\n') as out:
        out.write(f'-- Generated by {tool}. One hex stream per rigid part.\nreturn {{\n')
        out.write('    palette = {' + ', '.join('0x' + h for h in k['palette']) + '},\n')
        for id, data in encoded.items():
            out.write(f'    ["{id}"] = "{data}",\n')
        out.write('}\n')
    return layout, meshes


def write_bounds(prefix, layouts, tool):
    with open(ROOT / f'src/shared/{prefix}Bounds.luau', 'w', newline='\n') as f:
        f.write(f'-- Generated by {tool}. Blender centers and dimensions.\nreturn {{\n')
        for name, data in layouts.items():
            f.write(f'\t{prefix}{name} = {{\n')
            for id, values in data.items():
                f.write(f'\t\t["{id}"] = {{' + ', '.join(map(str, values)) + '},\n')
            f.write('\t},\n')
        f.write('}\n')


def look(a, b, scale, thick):
    x = (b - a).normalized()
    y = V((0, 0, 1)).cross(x).normalized()
    z = x.cross(y)
    return Matrix.Translation(a) @ Matrix((x, y, z)).transposed().to_4x4() @ Matrix.Diagonal((scale, thick, thick, 1))


def render(out, name, objects, tower, shots):
    """shots: label, camera, what it looks at, width, whether the howdah and tower are off."""
    for label, pos, at, wide, bare in shots:
        for o in tower + [o for o in objects if o.data.name.endswith('howdah')]:
            o.hide_render = bare
        scene.camera.data.ortho_scale = wide
        scene.camera.location = pos
        scene.camera.rotation_euler = (V(at) - V(pos)).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = str(out / f'{name}{label}.png')
        bpy.ops.render.render(write_still=True)


def studio():
    """Sets up the pictures. Returns the Adult Shellrazer's tower."""
    bpy.ops.import_scene.gltf(filepath=str(ROOT / 'assets/models/shellrazers/Adult.glb'))
    tower = []
    for o in list(scene.objects):
        if o.name[0].isupper():
            tower.append(o)
        else:
            bpy.data.objects.remove(o, do_unlink=True)
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    sh.light, sh.color_type, sh.show_shadows, sh.show_cavity = 'STUDIO', 'MATERIAL', True, True
    for m in bpy.data.materials:
        if m.use_nodes and 'Principled BSDF' in m.node_tree.nodes:
            m.diffuse_color = m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value
    for o in tower:
        for m in o.data.materials:
            m.diffuse_color = (.3, .12, .045, 1)
    scene.view_settings.view_transform = 'Standard'
    scene.world = bpy.data.worlds.new('Sky')
    scene.world.color = (.62, .65, .68)
    sh.show_specular_highlight, sh.show_backface_culling = False, True  # as Roblox draws it
    scene.view_settings.exposure = .9
    scene.render.resolution_x, scene.render.resolution_y = 1100, 820
    cam = bpy.data.objects.new('Camera', bpy.data.cameras.new('Camera'))
    cam.data.type, cam.data.clip_end = 'ORTHO', 500
    scene.collection.objects.link(cam)
    scene.camera = cam
    return tower
