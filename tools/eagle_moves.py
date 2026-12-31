"""How the eagle moves: his flight (fly), and moves keyed pose by pose (MOVES). Filmed by film-eagle.py.
Flight is timed from dragon flight cycles: a beat of 1.8 s; the body rises as the wings press down; on the way up the arm leads,
the wrist folds and the tips trail; he glides between beats, as big birds do."""
import importlib.util
from math import cos, exp, pi, radians, sin
from pathlib import Path

from mathutils import Matrix, Quaternion, Vector as V

spec = importlib.util.spec_from_file_location('eagle', Path(__file__).with_name('build-eagle.py'))
eagle = importlib.util.module_from_spec(spec)
spec.loader.exec_module(eagle)
turn, bend = eagle.turn, eagle.bend

DOWN = .56  # the share of a beat that presses down
MIDDLE = V((0, 0, 13))  # what he turns about
SHUT = -8  # the jaw's angle with the beak closed; 0 is still ajar
# beat: seconds. swing: degrees the arms go up and down of rest. tuck: how far the wings fold in, 0 to 1. pitch: nose up. speed: studs a second.
GAITS = {
    'flap': dict(beat=1.8, swing=36, rest=9, tuck=0, pitch=3, tail=-6, fan=46, speed=46),
    'climb': dict(beat=1.35, swing=44, rest=8, tuck=0, pitch=32, tail=-16, fan=74, speed=34),
    'glide': dict(beat=3.4, swing=2.2, rest=11, tuck=.06, pitch=-3, tail=-3, fan=34, speed=56),
    'dive': dict(beat=1.8, swing=1.5, rest=5, tuck=1, pitch=-48, tail=2, fan=14, speed=105),
}


def mix(a, b, f):
    return {k: a[k] + (b[k] - a[k]) * f for k in a}


def fly(g, beat, bank=0, steer=0):
    """His pose. g: a gait or a mix of them; beat: which beat he is in and how far, 0 when the wings are up;
    bank: degrees he leans, + to his right; steer: degrees his head looks ahead into a turn, + to his left."""
    def wave(late):  # 1 with the wings up, -1 with them down
        f = (beat - late) % 1
        return cos(pi * f / DOWN) if f < DOWN else -cos(pi * (f - DOWN) / (1 - DOWN))

    def rising(late):  # 0 to 1 to 0 over the upstroke
        f = (beat - late) % 1
        return sin(pi * (f - DOWN) / (1 - DOWN)) ** 2 if f > DOWN else 0

    def pressing(late):
        f = (beat - late) % 1
        return sin(pi * f / DOWN) ** 2 if f < DOWN else 0

    power = min(1, g['swing'] / 36)
    up, down, k = rising(.03) * power, pressing(.03) * power, g['tuck']
    wings = []
    for s in (1, -1):
        lean = s * bank * .12  # the outer wing a little higher in a turn
        a = g['rest'] + g['swing'] * wave(0) + lean
        f = g['rest'] - 9 + g['swing'] * 1.08 * wave(.05) - 16 * up + lean + 5 * k  # the forearm is late
        sa, sf = 15 + 14 * up + 13 * k, -19 + 26 * up - 5 * down + 81 * k  # how far back each bone points
        fold = 12 + 26 * up + 4 * k
        close = lambda a, b: a + (b - a) * k  # tucked, every feather lies straight back
        point = lambda el, back: (-sin(radians(back)) * cos(radians(el)), cos(radians(back)) * cos(radians(el)), sin(radians(el)))
        tip = 10 * down - 12 * up  # pressing down the front edge leads; rising it opens
        back = (-cos(radians(tip)), 0, sin(radians(tip)))
        wings.append(dict(
            arm=point(a, sa), armback=back, fore=point(f, sf), back=back, fold=fold, flex=6 + 34 * rising(.08) * power - 15 * pressing(.08) * power + sin(2 * pi * beat + s) * 1.2,
            lift=(close(22, 5), close(38, 6)), armsweep=(close(112 - .6 * (sa - 15), 66), close(100 - .6 * (sa - 15), 60)), sweep=(close(102 - .6 * (sf + 19), 34), close(80 - .45 * (sf + 19), 24)),
            fan=(close(76 - 34 * up, 14), 4 - 3 * k), grip=(1, .1, -.1), curl=(6 * up, 60)))
    heave = -wave(.07) * power  # the body is lowest as the wings start down, highest as they start up
    pitch = g['pitch'] + 3.5 * wave(.3) * power
    level = pitch * .75  # the neck takes up most of what the body does, so the gaze holds still
    ahead = g['tuck']  # diving, he stretches his neck at what he falls on
    neck = [n + (6 - 2 * i - n) * ahead - level * (1 - .8 * ahead) * (i + 1) / 8 - 5 * heave * sin(pi * (i + 1) / 9) for i, n in enumerate(eagle.FLY['neck'])]
    legs = 4 * wave(.25) * power
    pose = dict(
        root=turn('X', bank) @ turn('Y', -pitch), neck=neck, head=20 + level * (1 - .5 * ahead) - 4 * ahead, jaw=SHUT, yaw=steer * .6, look=steer,
        tail=g['tail'] - 6 * wave(.32) * power, fan=g['fan'], wing=wings,
        leg=[dict(ankle=(-6.0 - .03 * legs, 2.0, 6.7 + .06 * legs), foot=(.8, 0, -.7), toes=(.9, .1, -.5), curl=(40, 75))])
    return pose, heave * 1.7


def journey(name, dt):
    """[(pose, where the middle of him is)] a frame."""
    if name == 'look around':
        plan, end = [(0, 'glide', 0), (4.4, 'flap', 0), (8.4, 'glide', 0), (12.2, 'flap', 0)], 14.5
    elif name != 'flight':
        plan = [(0, name, 0)]
        end = 2 * GAITS[name]['beat']
    else:  # seconds, gait, bank
        plan = [(0, 'flap', 0), (4.2, 'climb', 0), (8.6, 'glide', 0), (11.0, 'glide', -34), (14.2, 'flap', 0), (16.4, 'dive', 0), (19.4, 'climb', 0), (21.6, 'flap', 0)]
        end = 25
    g, bank, beat, heading, at, t, out = dict(GAITS[plan[0][1]]), 0, 0, 0, V((0, 0, 60)), 0, []
    while t < end - 1e-6:
        _, to, lean = [p for p in plan if p[0] <= t][-1]
        ease = 1 - 2.718 ** (-dt * 2.1)
        g, bank = mix(g, GAITS[to], ease), bank + (lean - bank) * (1 - 2.718 ** (-dt * 1.8))
        heading -= bank * .75 * dt
        beat += dt / g['beat']
        pose, heave = fly(g, beat, bank, -bank * .55)
        if name == 'look around':
            seen = {k: at_time(ks, t) for k, ks in LOOKS.items() if k[0] in ('turn', 'look', 'head', 'tilt', 'eyes')}
            pose['yaw'] += seen['turn', 0]
            pose['look'] += seen['look', 0]
            pose['head'] += seen['head', 0] - REST['head']
            pose.update(tilt=seen['tilt', 0], eyes=(seen['eyes', 0], seen['eyes', 1]), lids=blink(t, (1.0, 4.3, 7.0, 10.2, 13.1)))
        way = V((cos(radians(heading)) * cos(radians(g['pitch'])), sin(radians(heading)) * cos(radians(g['pitch'])), sin(radians(g['pitch']))))
        at = at + way * g['speed'] * dt
        pose['root'] = Matrix.Translation(at + V((0, 0, heave))) @ turn('Z', heading) @ pose['root'] @ Matrix.Translation(-MIDDLE)
        out.append((pose, at.copy(), heading))
        t += dt
    return out


# ---------------------------------------------------------------- moves on the ground
# A move is a list of keys: (second, what changes). What a key does not name stays as the last key left it; 'rest' puts all of it back
# to the standing idle first. A limb hangs from him (wrist, ankle: where, from his body) or is planted (spot: where, in the world), by 'plant'.
# Left and right wings and legs are both told as the left one; mirrored() turns a move round.
S = eagle.STAND
W0, L0 = S['wing'][0], S['leg'][0]
SHOULDER, HIP, HIPS = V((3.6, 2.4, 13)), V((-3.6, 2.2, 9.6)), V((-3.6, 0, 9.6))
ELBOW = SHOULDER + V(W0['arm']).normalized() * eagle.ARM
WRIST = ELBOW + V(W0['fore']).normalized() * eagle.FORE
ANKLE = V(L0['ankle'])
WING = dict(plant=1, wrist=tuple(WRIST), spot=tuple(WRIST), pole=tuple(ELBOW - SHOULDER.lerp(WRIST, .4)), open=0, raised=1, flex=0,
            back=W0['back'], armback=W0['armback'], grip=W0['grip'], curl=W0['curl'])
LEG = dict(plant=1, ankle=tuple(ANKLE), spot=tuple(ANKLE), foot=L0['foot'], toes=L0['toes'], curl=L0['curl'])
REST = dict(at=(0, 0, 0), pitch=0, roll=0, yaw=0, neck=tuple(S['neck']), turn=0, look=0, tilt=0, head=S['head'], jaw=S['jaw'], tail=S['tail'], wag=0, fan=S['fan'],
            air=0, soar=0, trail=0, beat=0, swing=36, rest=9, tuck=0, shake=0, eyes=(0, 0), lids=0)
OPEN = dict(open=1, raised=0, back=(-1, .1, 0), armback=(-1, 0, -.05))  # spread, as in flight
SHUTWING = dict(open=0, raised=1, back=W0['back'], armback=W0['armback'])


def flat(c):
    return {(k, j): x for k, v in c.items() for j, x in enumerate(v if isinstance(v, tuple) else (v,))}


def tracks(move):
    """Every number of a move, over time."""
    now = {**REST, **{l + k: v for l in ('L', 'R') for k, v in WING.items()}, **{l + k: v for l in ('l', 'r') for k, v in LEG.items()}}
    first, out = dict(now), {}
    for t, *changes in move:
        for c in changes:
            if c == 'rest':
                now = dict(first, at=now['at'], beat=now['beat'])
                continue
            for k, v in c.items():
                if k in ('L', 'R', 'l', 'r', 'wings', 'legs'):
                    for side in ('LR' if k == 'wings' else 'lr' if k == 'legs' else k):
                        assert not v.keys() - (WING if side in 'LR' else LEG).keys(), v
                        now.update({side + n: x for n, x in v.items()})
                else:
                    assert k in REST, k
                    now[k] = v
        for k, x in flat(now).items():
            out.setdefault(k, []).append((t, x))
    return out


def at_time(keys, t):
    """A curve through the keys that never swings past one."""
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    i = next(i for i in range(len(keys) - 1) if keys[i + 1][0] > t)
    step = [(keys[j + 1][1] - keys[j][1]) / (keys[j + 1][0] - keys[j][0]) if 0 <= j < len(keys) - 1 else 0 for j in (i - 1, i, i + 1)]
    slope = lambda a, b: 2 * a * b / (a + b) if a * b > 0 else 0
    h, (t0, x0), (_, x1) = keys[i + 1][0] - keys[i][0], keys[i], keys[i + 1]
    m0, m1, u = slope(step[0], step[1]), slope(step[1], step[2]), (t - t0) / h
    return (2 * u ** 3 - 3 * u * u + 1) * x0 + (u ** 3 - 2 * u * u + u) * h * m0 + (3 * u * u - 2 * u ** 3) * x1 + (u ** 3 - u * u) * h * m1


def stance(c, t):
    """His pose from the numbers of a move at t."""
    g = dict(swing=c['swing'], rest=c['rest'], tuck=c['tuck'], pitch=c['pitch'], tail=c['tail'], fan=c['fan'])
    f, heave = fly(g, c['beat'], 0, 0)
    air, soar, trail = c['air'], c['soar'], c['trail']
    jitter = lambda n: c['shake'] * (sin(t * 71 + n) + .6 * sin(t * 113 + 2 * n))
    root = (Matrix.Translation(V(c['at']) + HIPS + V((0, 0, heave * air))) @ turn('Z', c['yaw']) @ turn('X', c['roll'])
            @ turn('Y', -c['pitch'] - 3.5 * soar * (sin(2 * pi * c['beat'])) * min(1, c['swing'] / 36)) @ Matrix.Translation(-HIPS))
    inv, spin = root.inverted(), root.to_3x3().inverted()
    lerp = lambda a, b, k: a + (b - a) * k
    vec = lambda a, b, k: V(a).lerp(V(b), k)
    wings, legs, reach = [], [], []
    for s, L, l, fw in ((1, 'L', 'l', f['wing'][0]), (-1, 'R', 'r', f['wing'][1])):
        flip = V((1, s, 1))
        w, leg = {k: c[L + k] for k in WING}, {k: c[l + k] for k in LEG}
        local = lambda p: inv @ (V(p) * flip) * flip  # from the world to his body, both as if on the left
        way = lambda d, k: V(d).lerp(spin @ (V(d) * flip) * flip, k)
        elbow = SHOULDER + V(fw['arm']).normalized() * eagle.ARM
        there = elbow + V(fw['fore']).normalized() * eagle.FORE
        wrist = vec(w['wrist'], local(w['spot']), w['plant']).lerp(there, air)
        pole = vec(w['pole'], elbow - SHOULDER.lerp(there, .4), air)
        joint = bend(SHOULDER, wrist, eagle.ARM, eagle.FORE, pole)
        reach.append((wrist - SHOULDER).length / (eagle.ARM + eagle.FORE))
        o = w['open']
        pick = lambda k: tuple(lerp(lerp(a, b, o), n, air) for a, b, n in zip(eagle.FOLDED['wing'][0][k], eagle.FLY['wing'][0][k], fw[k]))
        wings.append(dict(
            arm=joint - SHOULDER, fore=wrist - joint, back=vec(w['back'], fw['back'], air), armback=vec(w['armback'], fw['armback'], air),
            lift=pick('lift'), armsweep=pick('armsweep'), sweep=pick('sweep'), fan=pick('fan'), fold=lerp(lerp(168, 12, o), fw['fold'], air), flex=lerp(w['flex'], fw['flex'], air),
            flare=W0['flare'], long=W0['long'], raised=w['raised'] * (1 - air), grip=vec(way(w['grip'], w['plant']), fw['grip'], air),
            curl=tuple(lerp(a, b, air) for a, b in zip(w['curl'], fw['curl'])), rolls=max(o, air)))
        fl = f['leg'][0]
        ankle = vec(leg['ankle'], local(leg['spot']), leg['plant']).lerp(V(fl['ankle']), trail)
        reach.append((ankle - HIP).length / (eagle.THIGH + eagle.SHIN))
        legs.append(dict(ankle=ankle, foot=vec(way(leg['foot'], leg['plant']), fl['foot'], trail), toes=vec(way(leg['toes'], leg['plant']), fl['toes'], trail),
                         curl=tuple(lerp(a, b, trail) for a, b in zip(leg['curl'], fl['curl']))))
    return dict(root=root, neck=[lerp(a, b, soar) + jitter(i) * (i + 1) / 8 for i, (a, b) in enumerate(zip(c['neck'], f['neck']))], head=lerp(c['head'], f['head'], soar), jaw=c['jaw'],
                yaw=c['turn'] + jitter(5), look=c['look'] + 1.5 * jitter(6), tilt=c['tilt'], tail=lerp(c['tail'], f['tail'], soar), wag=c['wag'], fan=c['fan'],
                wing=wings, leg=legs, eyes=c['eyes'], lids=c['lids']), reach


def mirrored(move):
    """The same move with his other side."""
    swap = dict(L='R', R='L', l='r', r='l')
    turns = ('roll', 'yaw', 'turn', 'look', 'tilt', 'wag')
    def flip(c):
        return c if isinstance(c, str) else {swap.get(k, k): -v if k in turns else (v[0], -v[1], v[2]) if k == 'at' else v for k, v in c.items()}
    return [(t, *map(flip, cs)) for t, *cs in move]


def play(name, dt):
    """[(pose, where he is, 0, how far each limb reaches)] a frame."""
    move, layer = MOVES[name], LAYERS.get(name)
    keys, out = tracks(move), []
    for n in range(int(move[-1][0] / dt) + 1):
        c = {}
        for (k, j), ks in keys.items():
            c.setdefault(k, []).append(at_time(ks, n * dt))
        c = {k: tuple(v) if isinstance(REST.get(k, WING.get(k[1:], LEG.get(k[1:]))), tuple) else v[0] for k, v in c.items()}
        if layer:
            layer(c, n * dt)
        pose, reach = stance(c, n * dt)
        pose['breath'] = c.get('breath', 0)
        out.append((pose, V(c['at']), 0, reach))
    return out


def hop(limb, t, long, a, b, high=2.5):
    """Keys of one foot or wing hand stepping from a to b."""
    mid = tuple((x + y) / 2 + (high if j == 2 else 0) for j, (x, y) in enumerate(zip(a, b)))
    return [(t, {limb: dict(spot=a)}), (t + long / 2, {limb: dict(spot=mid)}), (t + long, {limb: dict(spot=b)})]


A0, H0 = tuple(ANKLE), tuple(WRIST)
CROUCH = (40, 58, 72, 76, 66, 46, 24, 6)
RAISED = (62, 74, 80, 78, 66, 48, 28, 8)
REACH = (22, 14, 8, 4, 2, 0, -2, -4)
COIL = (96, 124, 134, 122, 90, 48, 12, -8)

MOVES, LAYERS, LOOKS = {}, {}, {}
# He sinks, throws his wings up, leaps off legs and wing hands together on the first big beat, and climbs away.
MOVES['take off'] = [
    (0,),
    (.55, dict(at=(-1.5, 0, -2.6), pitch=-4, neck=CROUCH, head=22, jaw=-8, tail=20, fan=50)),
    (.8, dict(at=(-1.6, 0, -2.8), pitch=2, beat=-.12, swing=46, rest=12), dict(wings=dict(plant=1, raised=.9))),
    (1.12, dict(at=(1.5, 0, 1.2), pitch=30, air=1, beat=.04, neck=RAISED, tail=2, fan=80), dict(wings=dict(plant=0, raised=0, **{k: v for k, v in OPEN.items() if k != 'raised'}))),
    (1.22, dict(at=(3, 0, 3), pitch=34, beat=.15), dict(legs=dict(plant=1))),
    (1.42, dict(at=(8, 0, 12), beat=.38), dict(legs=dict(plant=0, ankle=(-6.5, 2.2, 1.2), foot=(-.5, .06, -.9), toes=(.2, .1, -1), curl=(20, 40)))),
    (1.75, dict(at=(16, 0, 23), pitch=34, beat=.62, soar=.6, trail=.4, tail=-14)),
    (2.3, dict(at=(32, 0, 37), pitch=32, beat=1.05, soar=1, trail=1, tail=-16, fan=74)),
    (3.6, dict(at=(76, 0, 62), pitch=28, beat=2.05, swing=42)),
    (5.4, dict(at=(154, 0, 78), pitch=6, beat=3.05, swing=36, rest=9, tail=-6, fan=46)),
    (6.4, dict(at=(200, 0, 81), pitch=3, beat=3.61)),
]
AIRBORNE = dict(air=1, soar=1, trail=1, jaw=-8), dict(wings=dict(plant=0, **OPEN), legs=dict(plant=0))
DOWNFEET = dict(ankle=(-3.4, 2.9, .9), foot=(.1, .06, -1), toes=(.8, .15, -.35), curl=(-16, 14))
# He glides in, rears back and beats against his own speed, feet out in front, sinks into his legs and folds onto his wing hands.
MOVES['landing'] = [
    (0, *AIRBORNE, dict(at=(-100, 0, 46), pitch=-7, swing=2, rest=12, beat=-.6, tail=-3, fan=36)),
    (1.2, dict(at=(-52, 0, 31), pitch=2, swing=5, rest=16, beat=-.2, fan=60)),
    (1.65, dict(at=(-35, 0, 27), pitch=30, swing=30, rest=24, beat=.0, tail=-14, fan=90, soar=.7, trail=.3), dict(legs=DOWNFEET)),
    (2.15, dict(at=(-18, 0, 21), pitch=42, beat=.5, soar=.35, trail=0, neck=(20, 24, 22, 14, 2, -12, -22, -30))),
    (2.6, dict(at=(-8, 0, 13), pitch=40, beat=1.02, swing=26, rest=28)),
    (2.92, dict(at=(-2.5, 0, 5), pitch=33, beat=1.42, soar=0), dict(legs=dict(plant=0))),
    (3.06, dict(at=(-.8, 0, 1), pitch=25, beat=1.6), dict(legs=dict(plant=1, foot=L0['foot'], toes=L0['toes'], curl=L0['curl']))),
    (3.24, dict(at=(-.3, 0, -2.6), pitch=12, beat=1.85, air=1, neck=(44, 56, 62, 60, 48, 28, 8, -8)), dict(wings=dict(plant=1, raised=0))),
    (3.62, dict(at=(.4, 0, -2.2), pitch=-3, air=0, beat=2, neck=CROUCH, tail=22, fan=70), dict(wings=dict(raised=.6, open=.2, back=W0['back'], armback=W0['armback']))),
    (4.3, 'rest'),
    (4.7, 'rest'),
]
FISTS = dict(spot=(13.5, 13.5, 2.7))
# Out of a stoop he throws his wings back, and comes down on feet and both wing hands at once.
MOVES['ground slam'] = [
    (0, *AIRBORNE, dict(at=(-78, 0, 86), pitch=-50, tuck=1, swing=1.5, rest=5, beat=0, tail=2, fan=14)),
    (.62, dict(at=(-22, 0, 28), pitch=-42, tail=2), dict(wings=dict(wrist=(-2, 17, 33), pole=(-1, .6, .2), raised=0))),
    (.86, dict(at=(-6, 0, 11), pitch=20, tuck=.2, air=.1, soar=.2, trail=0, jaw=30, fan=95, tail=-8, neck=(70, 84, 86, 78, 60, 34, 8, -10)), dict(legs=DOWNFEET)),
    (.98, dict(at=(-2, 0, 4.6), pitch=14, air=0, soar=0), dict(legs=dict(plant=.6), wings=dict(plant=.15, open=.8))),
    (1.05, dict(at=(1, 0, -3.8), pitch=-7, jaw=40, head=30, neck=(8, 14, 22, 28, 26, 14, 0, -10), tail=36, fan=110),
        dict(legs=dict(plant=1, foot=L0['foot'], toes=L0['toes'], curl=L0['curl']), wings=dict(plant=1, open=0, raised=1, back=W0['back'], armback=W0['armback'], curl=(-20, 40), **FISTS))),
    (1.2, dict(at=(1, 0, -4.1), shake=.8, tail=26)),
    (1.6, dict(at=(1, 0, -3.4), shake=0, head=14)),
    (2.3, dict(at=(.8, 0, -1.6), pitch=0, jaw=6, neck=CROUCH, head=24, tail=16, fan=80), dict(wings=FISTS)),
    (2.5, dict(L=dict(spot=(10.2, 12.2, 6)), R=FISTS)),
    (2.7, dict(L=dict(spot=H0), R=FISTS)),
    (2.9, dict(R=dict(spot=(10.2, 12.2, 6)))),
    (3.1, 'rest'),
    (3.6, 'rest'),
]
DUST = {'landing': (3.06, (0, 0, 0), .45), 'ground slam': (1.05, (5, 0, 0), 1)}  # when, where and how big a hit on the ground is


# ---------------------------------------------------------------- attacks
# Each one: drawn back so it can be read, a fast blow, a held end, then back to the idle.
WALL = dict(open=1, raised=0, back=(-.45, 0, .9), armback=(-.6, 0, .8))  # a spread wing on its edge, its flat side to the front
_WING_SWIPE = [
    (0,),
    (.5, dict(at=(-2.5, -1, -1), yaw=24, roll=-5, turn=-26, look=-30, neck=CROUCH, jaw=8, wag=-14), dict(L=dict(plant=0, wrist=(-5, 21, 21), pole=(-1, .2, .6), flex=-8, **WALL))),
    (.66, dict(at=(-2.8, -1.2, -1.3), yaw=27), dict(L=dict(wrist=(-6, 21, 21)))),
    (.82, dict(at=(2, .5, -2), yaw=-8, roll=6, turn=0, look=4, jaw=26, wag=8), dict(L=dict(wrist=(17, 17, 7), flex=4, pole=(-.2, 1, .5)))),
    (.94, dict(at=(3, 1, -2), yaw=-30, roll=8, turn=18, look=24, wag=22), dict(L=dict(wrist=(22, .5, 7), flex=16))),
    (1.2, dict(yaw=-33, jaw=14), dict(L=dict(wrist=(21, -2, 8)))),
    (1.62, dict(at=(1, 0, -1), yaw=-8, roll=0, turn=4, look=6, wag=6, neck=CROUCH), dict(L=dict(wrist=(12, 14, 9), flex=0, open=.5, raised=.4))),
    (1.95, 'rest'),
    (2.3, 'rest'),
]
MOVES['wing swipe left'] = _WING_SWIPE
MOVES['wing swipe right'] = mirrored(_WING_SWIPE)
# He turns his back on them: once round on the spot, off his wing hands, the tail stiff and late behind him.
HALF = dict(plant=0, wrist=(-1, 17, 16), pole=(-1, .4, .5), open=.75, raised=.2, back=(-1, .1, -.1), armback=(-1, 0, -.1))
MOVES['tail swipe'] = [
    (0,),
    (.45, dict(at=(-1, 0, -2.6), yaw=-20, turn=30, look=36, wag=-26, tail=6, fan=40, neck=CROUCH, jaw=6)),
    (.62, dict(at=(-1, 0, -2.2), yaw=-14), dict(wings=dict(HALF), legs=dict(plant=1))),
    (.72, dict(at=(0, 0, .8), yaw=30, roll=-6, turn=40, look=60, wag=-38, tail=0, fan=70, pitch=6), dict(legs=dict(plant=0, foot=(.2, .06, -1)))),
    (.98, dict(at=(6, 0, 2), yaw=185, wag=-14, roll=-10, pitch=8, tail=-4, fan=84, jaw=20)),
    (1.16, dict(at=(3, 0, .8), yaw=305, wag=30, turn=20, look=26)),
    (1.3, dict(at=(1, 0, 0), yaw=352, wag=38, roll=-2, pitch=2, turn=-6, look=-8), dict(legs=dict(plant=1, foot=L0['foot']))),
    (1.48, dict(at=(0, 0, -2.4), yaw=364, wag=14, roll=0, pitch=0, turn=0, look=0, tail=14), dict(wings=dict(plant=1, **SHUTWING))),
    (2.0, 'rest', dict(yaw=360)),
    (2.35, 'rest', dict(yaw=360)),
]
# Three bites that follow on: a straight snap, a hooked one from the side with the head on its side, then a step in with all his weight.
MOVES['lunge bite 1'] = [
    (0,),
    (.38, dict(at=(-3, 0, -.8), pitch=5, neck=COIL, head=16, jaw=4, tail=20)),
    (.5, dict(at=(-3.3, 0, -1), jaw=20)),
    (.62, dict(at=(4, 0, -1.6), pitch=-6, neck=REACH, head=12, jaw=44, tail=6)),
    (.7, dict(at=(5, 0, -1.8), pitch=-8, neck=(14, 6, 2, 0, -2, -4, -6, -8), head=18, jaw=-8)),
    (.88, dict(at=(4.6, 0, -1.7), head=22)),
    (1.2, 'rest', dict(jaw=-8)),
    (1.5, 'rest'),
]
MOVES['lunge bite 2'] = [
    (0,),
    (.36, dict(at=(-2.4, -1, -.8), pitch=3, yaw=8, turn=46, look=38, tilt=-18, neck=(84, 104, 110, 98, 74, 44, 16, -2), head=14, jaw=6, wag=-14)),
    (.48, dict(turn=52, look=40, jaw=24)),
    (.62, dict(at=(3.4, .6, -2.2), pitch=-6, yaw=-4, turn=16, look=-6, tilt=-48, neck=REACH, head=6, jaw=44, wag=6)),
    (.72, dict(at=(4, 1, -2.4), yaw=-12, turn=-34, look=-54, tilt=-62, neck=(16, 8, 4, 0, -2, -4, -4, -4), jaw=-8, wag=16)),
    (.92, dict(turn=-38, look=-56, tilt=-50)),
    (1.3, 'rest', dict(jaw=-8)),
    (1.6, 'rest'),
]
STEP = 9.0
_forth = lambda p: (p[0] + STEP, p[1], p[2])
_up = lambda p, z=4: (p[0] + STEP / 2, p[1], p[2] + z)
MOVES['lunge bite 3'] = [
    (0,),
    (.5, dict(at=(-4, 0, -2.4), pitch=8, neck=COIL, head=22, jaw=8, tail=24, fan=60)),
    (.66, dict(at=(-4.2, 0, -2.8), jaw=26)),
    (.76, dict(at=(2, 0, -.4), pitch=2, neck=(60, 60, 54, 44, 30, 14, 0, -8)), dict(wings=dict(spot=_up(H0)), legs=dict(spot=_up(A0, 2.5)))),
    (.88, dict(at=(STEP + 3, 0, -1), pitch=-8, neck=(26, 18, 10, 4, 0, -4, -6, -8), head=8, jaw=48, tail=2), dict(wings=dict(spot=_forth(H0)), legs=dict(spot=_forth(A0)))),
    (.97, dict(at=(STEP + 4.5, 0, -1.3), pitch=-9, head=16, jaw=-8)),
    (1.12, dict(at=(STEP + 4.2, 0, -1.3), head=20)),
    (1.28, dict(at=(STEP + 1, 0, -.4), pitch=8, neck=(66, 84, 92, 84, 64, 40, 20, 6), head=-14, tilt=16)),  # torn upward
    (1.6, dict(at=(STEP, 0, -.6), pitch=0, head=20, tilt=0)),
    (1.85, dict(at=(STEP / 2, 0, -.4), neck=CROUCH), dict(L=dict(spot=_up(H0)), r=dict(spot=_up(A0, 2.5)))),
    (2.05, dict(L=dict(spot=H0), R=dict(spot=_forth(H0)), r=dict(spot=A0), l=dict(spot=_forth(A0)))),
    (2.25, dict(at=(1.5, 0, -.4)), dict(R=dict(spot=_up(H0)), l=dict(spot=_up(A0, 2.5)))),
    (2.45, 'rest', dict(at=(0, 0, 0), jaw=-8)),
    (2.75, 'rest'),
]
# He gathers himself, rears up on his feet with both wings thrown open, and screams; then drops back onto his wing hands.
SPREAD = dict(plant=0, wrist=(1, 22.5, 24), pole=(-1, .1, .5), open=1, raised=0, back=(-.55, .1, -.8), armback=(-.6, 0, -.8), flex=-6)
SCREAM = dict(neck=(58, 62, 58, 48, 34, 18, 2, -10), head=30, jaw=50)
MOVES['roar'] = [
    (0,),
    (.6, dict(at=(-1.5, 0, -2.6), pitch=-6, neck=(30, 40, 48, 48, 36, 16, -8, -28), head=52, jaw=-8, tail=24, fan=60)),
    (.82, dict(wings=dict(plant=0, wrist=(3, 17, 15), open=.2, raised=.6))),
    (1.05, dict(at=(-1.5, 0, 0), pitch=34, neck=(76, 92, 98, 92, 74, 48, 24, 8), head=14, jaw=14, tail=-20, fan=120), dict(wings=SPREAD)),
    (1.3, dict(at=(-.5, 0, .2), pitch=30, shake=1.1, **SCREAM)),
    (2.5, dict(at=(-.2, 0, 0), pitch=27, shake=1.3, jaw=54), dict(wings=dict(wrist=(3, 23, 21)))),
    (2.75, dict(shake=0, jaw=30, pitch=26)),
    (3.02, dict(at=(.5, 0, -2.6), pitch=-3, neck=CROUCH, head=26, jaw=10, tail=22, fan=80), dict(wings=dict(plant=1, **SHUTWING, flex=0))),
    (3.5, 'rest'),
    (3.8, 'rest'),
]

# Three blows of a wing hand that follow on: a hook across his front, the back of the hand out again, and one from overhead that rakes the ground.
CLAWS = dict(curl=(-26, 12))  # open wide
HOOKS = dict(curl=(12, 52))  # closing
_CLAW = {
    1: [
        (0,),
        (.42, dict(at=(-2, -.8, -1), yaw=16, roll=-5, turn=-14, look=-18, neck=CROUCH, jaw=6, wag=-10), dict(L=dict(plant=0, wrist=(3, 20, 19), pole=(-1, .6, .6), grip=(.7, -.3, .5), **CLAWS))),
        (.54, dict(yaw=19), dict(L=dict(wrist=(2, 20.5, 20)))),
        (.68, dict(at=(3, .6, -2), yaw=-10, roll=6, turn=8, look=10, jaw=24, wag=10), dict(L=dict(wrist=(21, 9, 7), pole=(-.3, 1, .7), grip=(.7, -.7, -.3)))),
        (.77, dict(at=(3.4, 1, -2.2), yaw=-22, turn=18, look=22), dict(L=dict(wrist=(18, -5, 6), grip=(.2, -1, -.3), **HOOKS))),
        (.98, dict(yaw=-24, jaw=10), dict(L=dict(wrist=(16, -6, 6)))),
        (1.16, dict(yaw=-10), dict(L=dict(wrist=(13, 5, 8.5), grip=W0['grip'], curl=W0['curl']))),
        (1.35, 'rest'),
        (1.6, 'rest'),
    ],
    2: [
        (0,),
        (.4, dict(at=(-1.6, .8, -1.4), yaw=-20, roll=5, turn=14, look=20, neck=CROUCH, jaw=6, wag=12), dict(L=dict(plant=0, wrist=(15, -4, 7), pole=(-.2, 1, .8), grip=(.3, -1, 0), **HOOKS))),
        (.5, dict(yaw=-23), dict(L=dict(wrist=(14, -5, 7)))),
        (.63, dict(at=(2.4, -.4, -1.4), yaw=6, roll=-4, turn=-4, look=-2, jaw=24, wag=-6), dict(L=dict(wrist=(23, 11, 9), grip=(.8, .6, 0), **CLAWS))),
        (.74, dict(at=(2, -.8, -1.2), yaw=24, roll=-7, turn=-16, look=-18, wag=-14), dict(L=dict(wrist=(12, 24, 12), pole=(-1, .3, .6), grip=(.2, 1, .1)))),
        (.96, dict(yaw=26, jaw=10), dict(L=dict(wrist=(9, 24.5, 12)))),
        (1.35, 'rest'),
        (1.6, 'rest'),
    ],
    3: [
        (0,),
        (.5, dict(at=(-2.4, 0, 0), pitch=16, yaw=6, roll=-6, neck=(66, 84, 92, 88, 72, 48, 24, 6), head=30, jaw=8, tail=-4), dict(L=dict(plant=0, wrist=(6, 12, 32), pole=(-1, .8, .2), grip=(.8, 0, .6), **CLAWS), R=dict(plant=1))),
        (.64, dict(pitch=18), dict(L=dict(wrist=(5, 12, 33)))),
        (.78, dict(at=(4, 0, -2.2), pitch=-7, yaw=-4, roll=4, neck=(34, 40, 44, 42, 32, 18, 4, -8), head=34, jaw=30, tail=20), dict(L=dict(plant=1, spot=(27, 6, 3.4), pole=(-.6, .7, 1), grip=(.8, 0, -.45), curl=(-4, 30)))),
        (.92, dict(at=(4, 0, -2.6), shake=.5)),
        (1.02, dict(shake=0)),
        (1.22, dict(at=(1, 0, -2.2), pitch=-2, jaw=12), dict(L=dict(spot=(15, 9.5, 4.8), curl=(8, 44)))),
        (1.4, dict(at=(.4, 0, -.8), pitch=0), dict(L=dict(spot=(10, 10.6, 6.5), curl=W0['curl']))),
        (1.6, 'rest'),
        (1.9, 'rest'),
    ],
}
# The elbow drawn back past his flank, then the whole arm out straight, talons first, his weight behind it.
_STAB = [
    (0,),
    (.42, dict(at=(-4, -.6, -1.6), yaw=22, turn=-18, look=-22, neck=COIL, head=20, jaw=4, wag=-10), dict(L=dict(plant=0, wrist=(4.5, 13, 11), pole=(-1, .5, .7), grip=(1, -.05, 0), curl=(4, 6)))),
    (.56, dict(at=(-4.4, -.6, -1.8), yaw=25), dict(L=dict(wrist=(3, 13, 11.5)))),
    (.67, dict(at=(4.4, .4, -2.4), pitch=-4, yaw=-14, turn=8, look=12, neck=(40, 50, 54, 50, 38, 20, 4, -8), jaw=28, wag=8), dict(L=dict(wrist=(28, 6.5, 10), pole=(-.2, .6, 1), curl=(0, 3)))),
    (.86, dict(at=(4.8, .4, -2.5), yaw=-15), dict(L=dict(wrist=(28.2, 6.5, 10)))),
    (1.02, dict(at=(1, 0, -1.6), pitch=0, yaw=6, jaw=8), dict(L=dict(wrist=(10, 13, 9)))),  # pulled out again
    (1.35, 'rest'),
    (1.6, 'rest'),
]
for n, m in [('claw %s ' + str(n), m) for n, m in _CLAW.items()] + [('claw stab %s', _STAB)]:
    MOVES[n % 'left'], MOVES[n % 'right'] = m, mirrored(m)
DUST['claw left 3'], DUST['claw right 3'] = (.78, (27, 6, 0), .3), (.78, (27, -6, 0), .3)

# He leaps on them feet first, wings beating, bears them down and stands on them, squeezing; then hops back.
GRIP = 3.0  # how much higher his feet are on them than on the ground
_PIN = (16.4, 3.3, ANKLE.z + GRIP)
MOVES['grapple with back legs'] = [
    (0,),
    (.45, dict(at=(-2, 0, -3), pitch=-3, neck=CROUCH, jaw=4, beat=-.25, swing=34, rest=26, tail=20)),
    (.68, dict(at=(3, 0, 5), pitch=26, air=1, beat=.0, tail=-10, fan=100, neck=(60, 66, 62, 50, 30, 8, -14, -30), head=30), dict(wings=dict(plant=0, **OPEN), legs=dict(plant=0, ankle=(-1, 2.6, 1.2), foot=(.1, .06, -1), toes=(1, .2, .1), curl=(-24, 6)))),
    (.95, dict(at=(13, 0, 12), pitch=40, beat=.4, jaw=34), dict(legs=dict(ankle=(4.2, 2.8, 4), foot=(.7, .06, -.7), toes=(1, .2, .3)))),
    (1.12, dict(at=(18.6, 0, 7.5), pitch=28, beat=.6), dict(legs=dict(ankle=(1.4, 3.1, 1.8), foot=(.35, .06, -1), toes=(1, .2, -.1), curl=(-6, 24)))),
    (1.24, dict(at=(20.6, 0, 1.4), pitch=8, beat=.78, swing=17, rest=34, neck=(30, 32, 28, 16, -4, -26, -46, -58), head=52, jaw=40), dict(legs=dict(plant=1, spot=_PIN, foot=L0['foot'], toes=L0['toes'], curl=(8, 46)))),
    (1.42, dict(at=(20.4, 0, 2.6), pitch=12, beat=1.0)),
    (1.68, dict(at=(20.6, 0, .9), pitch=5, beat=1.5, jaw=12), dict(legs=dict(curl=(14, 56)))),
    (1.94, dict(at=(20.4, 0, 2.6), pitch=12, beat=2.0)),
    (2.2, dict(at=(20.6, 0, .9), pitch=5, beat=2.5, jaw=44)),
    (2.5, dict(at=(19.4, 0, 1.2), pitch=14, beat=2.96, swing=30, jaw=16), dict(legs=dict(plant=1, curl=(-20, 10)))),
    (2.78, dict(at=(9.5, 0, 6.5), pitch=22, beat=3.5, neck=RAISED, head=26), dict(legs=dict(plant=0, ankle=(-3.8, 3.1, 2.4), foot=(.2, .06, -1), toes=(1, .2, 0)))),
    (3.05, dict(at=(1.4, 0, 1.6), pitch=14, beat=3.8), dict(legs=dict(plant=0, spot=A0, ankle=A0, curl=L0['curl']))),
    (3.2, dict(at=(0, 0, -2.2), pitch=4, beat=4, air=.7, tail=18), dict(wings=dict(plant=1), legs=dict(plant=1))),
    (3.5, dict(at=(0, 0, -1.6), pitch=-2, air=0, neck=CROUCH, fan=80), dict(wings=dict(SHUTWING, raised=.8))),
    (3.9, 'rest'),
    (4.2, 'rest'),
]
# He snatches them up in his beak, shakes them, and flings them away.
_SHAKE = [(1.02 + .13 * i, dict(turn=s * 30, look=s * 52, tilt=-s * 20, yaw=s * 5, wag=-s * 10)) for i, s in enumerate((1, -1, 1, -1, 1, -1))]
MOVES['grapple with head'] = [
    (0,),
    (.4, dict(at=(-3, 0, -.8), pitch=4, neck=COIL, head=18, jaw=20, tail=20)),
    (.56, dict(at=(4, 0, -1.8), pitch=-6, neck=(18, 10, 4, 0, -4, -8, -10, -12), head=16, jaw=44, tail=6)),
    (.64, dict(at=(5, 0, -2), head=16, jaw=16)),
    (.86, dict(at=(1, 0, -.8), pitch=4, neck=(62, 76, 80, 72, 54, 32, 14, 2), head=6, tail=16)),
    *_SHAKE,
    (1.86, dict(turn=0, look=0, tilt=0, yaw=0, wag=0, at=(-2.4, 0, -1.8), pitch=6, neck=(80, 104, 116, 112, 92, 60, 30, 12), head=-8)),
    (2.02, dict(at=(3.6, 0, -.6), pitch=2, neck=(44, 46, 44, 38, 30, 20, 12, 6), head=-16, jaw=44)),
    (2.3, dict(at=(3, 0, -.8), neck=(48, 54, 54, 48, 38, 24, 12, 2), head=6, jaw=40)),
    (2.8, 'rest'),
    (3.1, 'rest'),
]
# What he grabs in the films, a stand-in post. size: how thick and long. keys: when, where, how far tipped over; held: in his beak from, till.
PREY = {
    'grapple with back legs': dict(size=(2, 9), keys=[(0, (18.6, 0, 4.5), 0), (1.1, (18.6, 0, 4.5), 0), (1.24, (18.4, 0, 2), 90), (9, (18.4, 0, 2), 90)]),
    'grapple with head': dict(size=(1.3, 8), held=(.64, 2.0)),
}


# ---------------------------------------------------------------- what he does when nothing happens
def blink(t, times):
    """How far his lids are down: quick shut, a little slower open."""
    return max([0] + [min(1, (t - a) / .06) if t < a + .09 else max(0, 1 - (t - a - .09) / .13) for a in times if a <= t < a + .22])


def glances(looks):
    """Keys of him looking about as birds do: the eyes go first, the head snaps after them and is held dead still.
    looks: (when, degrees to his left, degrees down from rest, head on its side)."""
    keys, was = [(0,)], (0, 0)
    for t, yaw, nod, tilt in looks:
        glance = tuple(max(-1, min(1, x)) for x in ((yaw - was[0]) / 30, (was[1] - nod) / 18))
        long = .13 + abs(yaw - was[0]) / 420
        keys += [(t, {}), (t + .07, dict(eyes=glance)), (t + .07 + long, dict(turn=yaw * .55, look=yaw, head=REST['head'] + nod, tilt=tilt, eyes=(glance[0] * .5, glance[1] * .5))), (t + .25 + long, dict(eyes=(0, 0)))]
        was = yaw, nod
    return keys


def breathe(c, t, long=3.6, deep=1):
    """In for two fifths of a breath, out for the rest: the chest fills and lifts him, the neck and tail give."""
    f = t / long % 1
    b = (.5 - .5 * cos(pi * f / .4) if f < .4 else .5 + .5 * cos(pi * (f - .4) / .6)) * deep
    late = .5 - .5 * cos(2 * pi * (f - .3))
    c['at'] = (c['at'][0] - .12 * b, c['at'][1], c['at'][2] + .75 * b - .3)
    c['pitch'] += 1.3 * b
    c['neck'] = tuple(n + 2.2 * (b - .5) * (1 - i / 7) - 1.6 * (late - .5) * i / 7 for i, n in enumerate(c['neck']))
    c['tail'] -= 2.2 * (late - .5)
    c['fan'] += 4 * b
    c['jaw'] += 2.5 * b
    c['breath'] = b


def idle(c, t):
    breathe(c, t)
    c['lids'] = blink(t, (1.5, 4.12, 6.6, 9.9, 10.2, 13.2))
    # his weight goes slowly from one side to the other, and the tail balances it
    sway = sin(2 * pi * t / 14.4)
    c['at'] = (c['at'][0], c['at'][1] + .7 * sway, c['at'][2])
    c['roll'] += 1.3 * sway
    c['wag'] += -5 * sin(2 * pi * t / 14.4 - .6) + 9 * exp(-((t - 7.7) / .12) ** 2) - 9 * exp(-((t - 7.95) / .14) ** 2)
    # one wing hand is lifted, flexed and set down again
    lift = lambda a, b: sin(pi * (t - a) / (b - a)) ** 2 if a < t < b else 0
    up = lift(11.0, 12.0)
    c['Rspot'] = (c['Rspot'][0] + .8 * up, c['Rspot'][1], c['Rspot'][2] + 2.6 * up)
    c['Rcurl'] = (c['Rcurl'][0] + 14 * up, c['Rcurl'][1] + 26 * up)
    c['shake'] += .9 * lift(8.5, 9.3)  # he shakes his neck feathers out


MOVES['breathing'] = [(0,), (7.2,)]
MOVES['standing idle'] = glances([(1.45, 34, 0, 0), (2.9, 46, 6, 10), (4.05, -28, -4, 0), (5.6, -40, 14, -14), (6.5, 0, 4, 0), (9.85, 12, 22, 24), (12.4, 16, 2, 0), (13.15, 0, 0, 0)]) + [(14.4, 'rest')]
LAYERS = {'breathing': breathe, 'standing idle': idle}
LOOKS = tracks(glances([(.9, 40, 0, 0), (2.4, 58, 16, 0), (4.2, 0, 0, 0), (5.2, -46, 8, 0), (6.9, 0, 34, 0), (8.6, 20, 44, 26), (10.1, -18, 40, -18), (11.8, -70, 0, 0), (13.0, 0, 0, 0)]) + [(14.5,)])  # in flight; far down: hunting
