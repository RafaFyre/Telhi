"""Builds the Spider Conclave's two Lobby Beasts, Tarantula Morning and Tarantula Night.

Run with Blender 5.1 in background from the Telhi root (about 20 seconds):
  blender -b --factory-startup --python-exit-code 1 -P tools/tarantulas.py [-- norender]
Writes src/shared/Tarantula{Morning,Night}Geometry.luau and TarantulaBounds.luau (baked by ShellrazerMeshes.luau, nothing
to upload) and a .blend and pictures in assets/models/tarantulas. Units, axes and stream format are tools/shellrazer.py's:
an adult's unit is 10 studs, the nose points down +X, z is up, feet at 0. The tower is the Adult Shellrazer's own.
"""
import sys
from pathlib import Path
from math import sqrt
sys.path.append(str(Path(__file__).parent))
from beast_mesh import *

OUT = ROOT / 'assets/models/tarantulas'
OUT.mkdir(parents=True, exist_ok=True)
TOOL = 'tools/tarantulas.py'
RENDER = 'norender' not in sys.argv

# Palette slots, the same in both: leg, leg light, leg dark, joint ring, shell, shell light, shell dark, abdomen, abdomen light,
# hair, warm (lips and jaw fringe), fang, eye, eye rim, then the howdah: timber, plank, plank light, iron, brass
LEG, LEG2, LEG3, RING, SHELL, SHELL2, SHELL3, ABD, ABD2, HAIR, WARM, FANG, EYE, RIM, TIMBER, PLANK, PLANK2, IRON, BRASS = range(19)
KINDS = {
    # Photo 1: brown-black velvet legs with tan-orange joints, a bald grey-tan shield, rust fringe, long bare black fangs.
    'Morning': dict(palette='35281f 48372c 241a16 8f5a38 8a7a66 a3927b 66584a 2f2825 3d3430 8f5228 a04a26 100f12 0b0a0c c9b48c'.split() + HOWDAH,
                    hair=.45, fangs=True, girth=1.25),
    # Photos 2 and 3: blue-black all over, pinkish-grey rings and long pale-tipped hair, a pale lip, no fangs showing.
    'Night': dict(palette='262a31 363c45 17191e 85767a 2a3d48 3b5a67 1b2730 292b32 3a3d45 8a7f84 b98f84 0c0c10 08080a 55636b'.split() + HOWDAH,
                  hair=1.0, fangs=False, girth=1.34),
}
# The rig's leg, in Tarantula.luau too: hip to knee, knee to ankle, ankle to toe.
FEMUR, SHANK, FOOT = 8.0, 9.6, 8.2


def limb(name, spine, k):
    """A leg segment from the origin along +X. spine: x, z, half width, half height, color of the band after it."""
    start(name)
    rows = [across(x, 0, z, w * k['girth'], h * k['girth'], h * k['girth'], 8) for x, z, w, h, _ in spine]
    # A lighter stripe along the top, as the light catches the velvet
    loft(rows, [s[4] for s in spine[:-1]], lambda j, i, c: LEG2 if c == LEG and i in (1, 2) else c)
    hair = k['hair']
    furry(rows, 150 * hair, .42 + .5 * hair, (.75, 0, 0), [HAIR, LEG2, LEG3])


def animal(name, k):
    fuzz = k['hair']
    night = name == 'Night'

    # ---- the shield over head and chest (body)
    start('body')
    rows = [across(x, 0, z, w, up, down, 16, p) for x, z, w, up, down, p in [
        (-.7, 9.5, .9, .6, .5, 2), (-.1, 9.6, 2.5, 1.5, 1.2, 2.1), (1.2, 9.7, 4.0, 2.2, 1.7, 2.2), (3.0, 9.7, 4.6, 2.55, 1.9, 2.3),
        (4.8, 9.7, 4.45, 2.6, 1.8, 2.3), (6.4, 9.8, 3.75, 2.65, 1.6, 2.4), (7.8, 10.0, 3.15, 2.6, 1.4, 2.6),
        (9.2, 10.2, 2.75, 2.3, 1.2, 2.8), (9.75, 10.3, 2.45, 1.7, .9, 2.8)]]
    # Above the rim is the shield, its grooves running out from the middle; below is velvet
    loft(rows, SHELL, lambda j, i, c: (WARM if j == 7 and i in (0, 7) else SHELL3 if (min(i, 7 - i) + j) % 4 == 0 else SHELL2 if i in (3, 4) or min(i, 7 - i) == j % 3 else SHELL) if i < 8 else LEG3)
    # The eyes: eight on one low mound, the way tarantulas have them
    mound = V((8.35, 0, 12.35))
    loft([across(mound.x + dx, 0, mound.z, w, h, .5, 10) for dx, w, h in [(-1.1, .4, .1), (-.6, 1.0, .5), (.1, 1.2, .72), (.7, 1.0, .55), (1.05, .5, .15)]], SHELL3)
    for y, dx, dz, r in [(.38, .72, .48, .33), (.95, .55, .2, .27), (.72, -.1, .6, .23), (1.1, -.15, .32, .19)]:
        for s in (-1, 1):
            at = mound + V((dx, s * y, dz))
            for size, push, color in ((1.15, 0, RIM), (.95, .16, EYE)):
                p = at + V((.8, s * y * .5, .6)).normalized() * push
                loft([across(p.x + r * size * sin(t), p.y, p.z, r * size * cos(t), r * size * cos(t), r * size * cos(t), 6) for t in (-1.3, -.5, .4, 1.3)], color)
    # The pale lip over the jaws, and hair all round the rim
    for i in range(6):
        a, b = [(9.72 - .5 * abs(y / 2.3) ** 2, y, 10.35) for y in (-2.3 + 4.6 * i / 6, -2.3 + 4.6 * (i + 1) / 6)]
        beam(a, b, .42, .34, WARM if night else RIM)
    rim = 130 if night else 170
    for i in range(rim):
        t = 2 * pi * (i + rng.random() * .6) / rim
        if abs(t - pi) < .35 or t < .5 or t > 2 * pi - .5:
            continue
        x, y = 4.4 + 5.2 * cos(t), 4.75 * sin(t) * (1 if cos(t) < .2 else 1 - .32 * (cos(t) - .2))
        spike(V((x, y, 9.75 + rng.uniform(-.2, .45))), V((cos(t), sin(t), rng.uniform(.1, .7))), rng.uniform(.9, 1.6), .1, HAIR if not night else rng.choice([HAIR, LEG2]))
    if night:
        furry(rows, 170, .6, (-.3, 0, .1), [HAIR, SHELL2, LEG2], lambda p: p.z > 10.2 and not (abs(p.y) < 1.4 and p.x > 7))

    # ---- the abdomen (tail), on a narrow waist
    start('tail')
    big = 1.0 if night else .95
    rows = [across(x, 0, 9.55 + dz, w * big, h * big, h * big * .92, 16) for x, dz, w, h in [
        (.4, .1, .75, .7), (-.5, .15, 1.2, 1.1), (-1.4, .2, 2.9, 2.6), (-3.0, .3, 4.45, 3.9), (-5.4, .4, 5.3, 4.5), (-7.8, .35, 5.2, 4.5),
        (-9.9, .15, 4.3, 3.8), (-11.5, -.2, 2.8, 2.5), (-12.5, -.6, 1.2, 1.1)]]
    loft(rows, ABD, lambda j, i, c: ABD2 if (i * 5 + j * 3) % 7 < 2 else c)
    furry(rows, 520 if night else 150, 1.15 if night else .55, (-.85, 0, .1), [HAIR, ABD2, HAIR] if night else [ABD2, HAIR, LEG3], lambda p: p.x < -1)
    for s in (-1, 1):  # spinnerets
        loft([across(x, s * y, z, r, r, r, 6) for x, y, z, r in [(-11.9, .5, 8.4, .42), (-12.8, .72, 8.15, .33), (-13.5, .85, 8.2, .12)]], LEG3)

    # ---- the jaws, one each side, hinged at the lip
    for s in (-1, 1):
        start('jaw' + str(s))
        wide = 1.22 if night else 1.05  # Night's are a broad furry curtain
        rows = [across(x, s * y * wide, z, w * wide, up, down, 12, 2.2) for x, y, z, w, up, down in [
            (8.9, 1.15, 9.5, .95, .7, .9), (9.7, 1.2, 9.5, 1.2, 1.1, 1.6), (10.7, 1.22, 9.2, 1.24, 1.25, 2.3), (11.7, 1.2, 8.6, 1.18, 1.3, 2.6),
            (12.5, 1.15, 7.9, 1.0, 1.15, 2.2), (13.0, 1.1, 7.3, .68, .8, 1.35), (13.2, 1.08, 6.9, .3, .35, .6)]]
        loft(rows, LEG, lambda j, i, c: LEG2 if i in (2, 3) else WARM if not night and j >= 1 and (i > 6 or i == (5 if s > 0 else 0)) else c)
        furry(rows, 260 if night else 130, 1.0 if night else .6, (.15, 0, -.9), [HAIR, LEG2, LEG2] if night else [WARM, LEG2, LEG3])
        for i in range(60):  # the brush between and under them
            x = rng.uniform(10.2, 12.6)
            spike(V((x, s * rng.uniform(.25, 1.7), 8.0 - (x - 10.2) * .62)), V((.12, -s * .12, -1)), rng.uniform(.7, 1.3), .08, WARM if not night else rng.choice([HAIR, LEG3]))
        if k['fangs']:
            # Long, bare and black: out of the end of the jaw, bowed outward, the point curling back in under
            curve = [(12.45, 1.25, 6.7, .44), (12.95, 1.42, 5.6, .39), (13.0, 1.62, 4.4, .31), (12.7, 1.68, 3.3, .21), (12.15, 1.55, 2.45, .03)]
            loft([[V((x + r * cos(t), s * y + r * sin(t), z)) for t in [2 * pi * i / 7 for i in range(7)]] for x, y, z, r in curve], FANG)

    # ---- one leg in three pieces, drawn ten times (the short pair by the jaws are the same leg, smaller)
    limb('hip', [(-1.2, -.5, .75, .75, LEG3), (-.3, -.2, 1.0, 1.02, LEG), (1.2, .22, 1.06, 1.14, LEG), (4.6, .4, 1.02, 1.08, LEG), (7.0, .16, .86, .9, RING), (7.6, .04, .84, .86, LEG3), (8.35, 0, .55, .6, 0)], k)
    limb('shin', [(-.55, 0, .55, .6, LEG3), (0, .1, .88, .9, LEG), (2.2, .52, .9, .92, LEG), (2.75, .5, .78, .8, RING), (3.15, .46, .8, .82, LEG), (6.0, .3, .84, .86, LEG), (8.7, .05, .74, .76, RING), (9.25, 0, .68, .7, LEG3), (9.9, 0, .45, .48, 0)], k)
    limb('foot', [(-.35, 0, .45, .48, LEG3), (.1, 0, .68, .7, LEG), (3.6, .22, .64, .64, LEG), (4.7, .16, .56, .57, RING), (5.05, .13, .58, .6, LEG), (7.2, .02, .62, .5, LEG3), (8.0, 0, .46, .34, LEG3), (8.35, 0, .2, .16, 0)], k)

    # ---- the howdah: a cross-shaped platform the towers stand on, held off the hair by timbers and strapped on
    start('howdah')
    platform()
    for x, y, z in [(5.6, 1.3, 11.9), (3.0, 3.2, 11.3), (3.0, 1.2, 12.1), (.6, 2.6, 11.0), (-.6, 4.8, 10.8), (-3.0, 4.6, 11.0), (-3.0, 2.2, 12.8)]:
        for s in (-1, 1):
            beam((x, s * y, TOP - .3), (x, s * y * .97, z), .42, .42, TIMBER)
            box(x, s * y * .97, z + .1, .75, .75, .22, IRON)
    # Girths: one round the chest between the legs' roots, two round the abdomen
    for x, cz, w, up, down in [(-3.4, 9.85, 4.74, 4.25, 3.85), (-6.2, 9.92, 5.5, 4.72, 4.32)]:
        a, b = [across(x + dx, 0, cz, w * big + .1, up * big + .06, down * big + .1, 24) for dx in (-.32, .32)]
        c, d = [[V((p.x, p.y * .95, cz + (p.z - cz) * .95)) for p in r] for r in (a, b)]
        n = len(a)
        fs = []
        for i in range(n):
            j = (i + 1) % n
            fs += [(i, j, n + j, n + i), (2 * n + i, 2 * n + j, j, i), (n + i, n + j, 3 * n + j, 3 * n + i)]
        add(a + b + c + d, fs, IRON)
        for s in (-1, 1):
            box(x, s * (w * big + .12), cz, .9, .2, .75, BRASS)


# ---------------------------------------------------------------- pictures: the standing pose, as Tarantula.luau works it out
def rigging():
    """The legs' numbers, read from the game's own module so the pictures can't drift from it."""
    import re
    src = (ROOT / 'src/shared/Tarantula.luau').read_text()
    rows = re.search(r'local LEGS = \{(.*?)\n\}', src, re.S).group(1)
    return [[float(v) for v in re.findall(r'-?[\d.]+', r)] for r in re.findall(r'\{([^{}]*)\}', rows)]


def stand(meshes, tower):
    objects = []

    def put(id, matrix=Matrix()):
        o = bpy.data.objects.new(meshes[id].name, meshes[id])
        o.matrix_world = matrix
        scene.collection.objects.link(o)
        objects.append(o)

    for id in meshes:
        if id not in ('hip', 'shin', 'foot'):
            put(id)
    for hx, hy, hz, tx, ty, size, thick in rigging():  # the module's x is sideways and z is backward
        for s in (-1, 1):
            hip, toe = V((-hz, -s * hx, hy)), V((-ty, -s * tx, .3 * thick))
            w = V((toe.x - hip.x, toe.y - hip.y, 0)).normalized()
            ankle = toe - w * 4.6 * size + V((0, 0, 6.79 * size))
            d, a, b = ankle - hip, FEMUR * size, SHANK * size
            along = (a * a - b * b + d.length_squared) / (2 * d.length)
            up = (V((0, 0, 1)) - d * (d.z / d.length_squared)).normalized()
            assert a * a > along * along, 'leg cannot reach'
            knee = hip + d.normalized() * along + up * sqrt(a * a - along * along)
            put('hip', look(hip, knee, size, thick))
            put('shin', look(knee, ankle, size, thick))
            put('foot', look(ankle, toe, size, thick))
    for o in tower:
        o.hide_render = False
    pts = [o.matrix_world @ v.co for o in objects for v in o.data.vertices]
    print('stands', [(round(min(a), 2), round(max(a), 2)) for a in zip(*pts)])
    return objects


SHOTS = [
    ('Angle', (46, 34, 26), (1, 0, 12.5), 47, False), ('Front', (60, 0, 26), (0, 0, 9), 42, True),
    ('Low', (48, -26, 13), (1, 0, 9), 42, True), ('Side', (0, -70, 14), (0, 0, 12.5), 40, False), ('Top', (1, 0, 80), (0, 0, 0), 42, True)]
layouts, built = {}, {}
for name, k in KINDS.items():
    layouts[name], built[name] = make('Tarantula', name, k, animal, {'hip': 10, 'shin': 10, 'foot': 10}, TOOL)
write_bounds('Tarantula', layouts, TOOL)

if RENDER:
    tower = studio()
    for name in KINDS:
        objects = stand(built[name], tower)
        render(OUT, name, objects, tower, SHOTS)
        for o in tower + objects:
            o.hide_render = False
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT / f'{name}.blend'))
        for o in objects:
            bpy.data.objects.remove(o, do_unlink=True)
