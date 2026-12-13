"""Near-field reef fish silhouettes. Dimensions below are in thousandths of the model length.

Longitudinal stations run from the upper jaw (0) to the caudal peduncle (1).
The builder normalises each animal afterwards. The field measurements and
scaling remain in the catalogue. The atlas species have their own generator.
"""
from math import cos, pi, sin, sqrt
from typing import NamedTuple


class Profile(NamedTuple):
    # t, half-width, height of back, height of belly
    body: tuple
    # t, height of fin edge. Negative heights describe the anal fin.
    dorsal: tuple
    anal: tuple
    # station, elevation and radius of eye
    eye: tuple
    # half-span, length, fork depth
    tail: tuple


CLOWN = Profile(
    ((0,17,19,-18),(.026,42,59,-49),(.069,63,108,-94),
     (.119,75,137,-122),(.18,81,163,-140),(.24,88,179,-154),
     (.31,95,191,-166),(.41,94,196,-171),(.51,90,190,-161),
     (.61,81,169,-140),(.72,64,140,-112),(.81,47,111,-85),
     (.89,33,78,-61),(.95,26,58,-49),(1,23,53,-46)),
    ((.218,177),(.275,212),(.34,241),(.42,248),(.53,242),
     (.606,211),(.676,219),(.739,210),(.83,166),(.901,93),(.924,62)),
    ((.525,-160),(.58,-190),(.665,-189),(.759,-162),(.825,-125),(.893,-63)),
    (.117,46,36), (123,194,-.225))

BLUE = Profile(
    ((0,14,1,-26),(.021,27,32,-55),(.064,42,87,-107),
     (.12,54,131,-142),(.188,65,170,-179),(.26,73,196,-203),
     (.356,79,218,-219),(.45,81,222,-221),(.53,78,217,-210),
     (.63,67,194,-185),(.721,55,157,-150),(.795,41,114,-113),
     (.895,26,65,-65),(.955,20,44,-42),(1,18,42,-40)),
    ((.177,165),(.238,214),(.347,258),(.477,279),(.58,273),
     (.74,238),(.866,172),(.932,107),(.935,56)),
    ((.445,-220),(.532,-252),(.65,-244),(.777,-202),
     (.874,-145),(.926,-94),(.923,-51)),
    (.156,93,29), (160,197,.24))

YELLOW = Profile(
    ((0,10,-36,-59),(.035,17,-27,-69),(.081,27,-8,-94),
     (.121,39,38,-124),(.16,50,101,-163),(.228,61,172,-199),
     (.311,68,215,-225),(.416,73,232,-240),(.532,69,225,-235),
     (.633,60,203,-209),(.751,45,156,-169),(.843,33,99,-100),
     (.89,24,58,-66),(.942,17,38,-39),(1,15,36,-35)),
    ((.205,151),(.257,248),(.316,293),(.392,314),(.486,326),
     (.601,319),(.722,284),(.814,231),(.884,154),(.923,79),(.916,41)),
    ((.366,-236),(.431,-283),(.536,-298),(.634,-291),(.758,-248),
     (.839,-187),(.883,-130),(.913,-51)),
    (.209,85,31), (152,195,.097))

COPPER = Profile(
    ((0,10,-58,-80),(.042,14,-54,-84),(.115,18,-51,-89),
     (.182,32,-20,-116),(.241,44,52,-157),(.297,53,121,-197),
     (.364,62,196,-237),(.43,65,243,-257),(.525,67,265,-267),
     (.607,65,254,-255),(.701,56,218,-220),(.796,44,163,-167),
     (.871,32,99,-97),(.929,20,58,-61),(1,17,48,-43)),
    ((.326,155),(.384,262),(.454,307),(.545,316),(.663,311),
     (.784,297),(.874,268),(.924,203),(.938,103),(.943,52)),
    ((.502,-268),(.558,-302),(.692,-301),(.821,-263),
     (.892,-214),(.934,-121),(.947,-49)),
    (.302,37,31), (113,175,-.085))

PROFILES = {"fish_lateral_compressed": CLOWN, "blue_tang": BLUE,
            "fish_disc": YELLOW, "copperband_butterflyfish": COPPER}


def lerp(a, b, t):
    return a + (b - a) * t


def section(fish, t):
    for a, b in zip(fish.body, fish.body[1:]):
        if b[0] >= t:
            return tuple(lerp(v, w, (t - a[0]) / (b[0] - a[0])) for v, w in zip(a[1:], b[1:]))
    return fish.body[-1][1:]


def along(t):
    return .4 - .8 * t


def fin(b, group, rays, steps, surface, normal=(1, 0, 0)):
    """Laminated rays with a sturdy leading edge and a thin pleated margin.
    UV0.x identifies individual rays, UV0.y runs from the socket to the tip.
    """
    verts, faces, uv = [], [], []
    for i in range(rays):
        u = i / (rays - 1)
        for j in range(steps):
            v = j / (steps - 1)
            p = surface(u, v)
            depth = lerp(2.5, .86, v) + .64 * (1. - u)**8
            pleat = (1.3 if i % 2 else -1.3) * v**1.4
            for side in (-1, 1):
                verts.append(tuple(.001 * (a + (side * depth + pleat) * c)
                                   for a, c in zip(p, normal)))
                uv.append((.008 + .984 * u, .78 + .215 * v))

    for i in range(rays):
        for j in range(steps):
            a = 2 * (i * steps + j)
            c = a + 2 * steps
            if i < rays - 1 and j < steps - 1:
                faces.extend(((a, a+2, c+2, c), (a+1, c+1, c+3, a+3)))
            if i in (0, rays-1) and j < steps - 1:
                faces.append((a, a+1, a+3, a+2))
            if j in (0, steps-1) and i < rays - 1:
                faces.append((a, c, c+1, a+1))
    b.add(group, verts, faces, uvs=uv)


def median(b, f, upper):
    edge = f.dorsal if upper else f.anal
    sign = 1 if upper else -1
    def strip(u, v):
        q = u * (len(edge) - 1)
        n = min(int(q), len(edge) - 2)
        t, z = (lerp(a, b, q - n) for a, b in zip(edge[n], edge[n+1]))
        # Each ray starts forward of its distal tip. Roots are buried in the loft.
        anchor = t - .056 * sin(pi*u)
        body = section(f, anchor)[1 if upper else 2]
        if upper and f in (COPPER, YELLOW, CLOWN) and .06 < u < .58:
            z -= 5.7 * sin(pi*q)**2
        # Godot expands tall sail fins in these two catalogue variants.
        # Sink the socket by the maximum extra span as well as its own seam.
        allowance = .15 if f is YELLOW else (.08 if f is COPPER else 0.)
        base = body * (1. - allowance) - sign * 15
        return (0, 1000 * along(lerp(anchor, t, v)), lerp(base, z, v))
    fin(b, "fin_dorsal" if upper else "fin_anal", 2*len(edge)-1, 4, strip)


def caudal(b, f):
    span, length, fork = f.tail
    def tail(u, v):
        a = u * 2 - 1
        # Use a continuous circular fan for ocellaris, fork the two tang tails.
        if f is CLOWN:
            a = sin(1.08 * a) / sin(1.08)
            extension = length * sqrt(1. - .49*a*a) - 15*a**12
        else:
            extension = length * (1. - fork * (1. - a*a) - (.046 if fork > 0 else .182)*a**12)
        return (0, lerp(-377, -400-extension, v), a * lerp(24, span, v**.86))
    fin(b, "fin_caudal", 23, 4, tail)


def paired(b, f, side):
    # Fan-shaped pectoral with a narrow root, pointed upper and round lower lobe.
    socket = .392 if f is COPPER else .315
    radius = section(f, socket)[0]
    def pectoral(u, v):
        a = u * 2 - 1
        reach = (153 if f is CLOWN else 183) + a * 26 - 58 * a**4
        outward = (96 if f is CLOWN else 65) + a * 12
        return (side * (radius - 13 + outward*v + 24*sin(pi*v)),
                1000 * along(socket) - reach*v,
                -38 + a * lerp(21, 69, v) - 38*v*(f is CLOWN))
    fin(b, "fin_pectoral_l" if side == 1 else "fin_pectoral_r",
        13, 4, pectoral, (side, .42, 0))
    t = .391 if f is COPPER else .317
    depth = section(f, t)[2]
    def pelvic(u, v):
        reach = 81 + 27*u + 31*sin(pi*u)
        drop = (99 if f is CLOWN else 83) - 52*u
        return (side * (14 + 36*v), 1000*along(t) - 51*u - reach*v,
                depth + 43 - v*(drop + 38) + 3*u)
    fin(b, "fin_pelvic", 6, 3, pelvic, (side, .13, .27))


def face(b, f):
    t, z, r = f.eye
    w, top, belly = section(f, t)
    x = w * sqrt(1. - ((2*z - top - belly) / (top - belly))**2)
    for side in (-1, 1):
        # A buried sclera and broad, nearly flush pupil prevent a stalk-like eye.
        pupil = r * .66
        b.oval((side*(x - r*.10)*.001, along(t), z*.001),
               (r*.00051, r*.001, r*.001), region=8, segs=11, rings=6)
        b.oval((side*(x + r*.235)*.001, along(t)+r*.00008, z*.001),
               (pupil*.00039, pupil*.001, pupil*.001), region=9, segs=9, rings=4)
        nose = t * (.77 if f is COPPER else .48)
        rx, high, low = section(f, nose)
        b.oval((side*rx*.00092, along(nose), (.62*high + .38*low)*.001),
               (.0026, .0042, .0036), region=9, segs=6, rings=3)
        if f in (YELLOW, BLUE):
            # Low longitudinal relief over the groove of the caudal peduncle.
            b.oval((side*.026, along(.90), .002), (.007, .047, .008), region=11, segs=8, rings=3)

    w, high, low = section(f, 0.)
    line = .0005 * (high + low)
    for sign in (-1, 1):
        b.oval((0, .403 + sign*.001, line + sign*.0065),
               (w*.00112, .011, .0061), segs=8, rings=3)
    b.oval((0, .408, line), (w*.00097, .0044, .0022), region=9, segs=8, rings=3)


def portrait(b, _base):
    f = PROFILES[b.name]
    # The gill cover is a raised fold in the same shell as the cheek.
    gill = .395 if f is COPPER else .264
    stations = sorted(set(row[0] for row in f.body) | {gill - .015, gill, gill + .006})
    sections = []
    for t in stations:
        w, high, low = section(f, t)
        height = (high-low) * .0005
        sections.append((along(t), w*.001, height, height, (high+low)*.0005))
    b.loft(sections, segs=22)
    def operculum(group, region, x, y, z):
        t = (.4-y)/.8
        _, high, low = section(f, t)
        h = (2000*z - high - low) / (high-low)
        fold = max(0., 1.-((t-gill)/.089)**2)**2
        ridge = max(0., 1.-abs(t-gill)/.006)
        shoulder = max(0., 1. - h*h)**3
        x *= 1. + shoulder * (.078*ridge + .023*fold)
        y -= .017 * fold * shoulder
        return x, y, z
    b.reshape(operculum)
    face(b, f)
    median(b, f, True)
    median(b, f, False)
    caudal(b, f)
    for s in (-1, 1):
        paired(b, f, s)
    if f is COPPER:
        # Ocellus on the rear dorsal membrane, not on the body.
        for region, radius, depth in [(11, .046, .006), (9, .036, .008)]:
            verts = [(0., along(.792) + radius*cos(i*pi/9), .237 + radius*sin(i*pi/9))
                     for i in range(18)]
            faces = []
            for side in (-1, 1):
                # The nested disks cross the fin on both sides. Give each a
                # shallow rim to avoid material seams when viewing head-on.
                for i in range(18):
                    verts.append((side*depth, lerp(along(.792), verts[i][1], .93),
                                   lerp(.237, verts[i][2], .93)))
                start = len(verts)-18
                faces.append(tuple(range(start, start+18)))
                for i in range(18):
                    j = (i+1) % 18
                    faces.append((i, j, start+j, start+i))
            b.add("fin_dorsal", verts, faces, region=region)


SPECIALIZE = dict.fromkeys(PROFILES, portrait)
