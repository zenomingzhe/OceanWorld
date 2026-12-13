"""Pterois volitans. Blender +Y is forward, +Z is dorsal.

Fin counts and incisions follow the Smithsonian Caribbean shorefish guide
https://biogeodb.stri.si.edu/caribbean/en/thefishes/species/4640
Body depth is about 1/2.8 of standard length, following FishBase.
"""
from math import cos, pi, sin


# Station, half breadth, upper and lower outline. Short, broad upturned
# jaws, high forehead and a raised gill cover taper to a narrow peduncle.
BODY = (
    (.394, .046, .002, -.041), (.376, .064, .015, -.063),
    (.345, .070, .041, -.084), (.309, .082, .084, -.105),
    (.258, .095, .118, -.121), (.218, .103, .127, -.137),
    (.174, .110, .137, -.147), (.165, .102, .139, -.148),
    (.125, .103, .144, -.150), (.061, .099, .144, -.150),
    (-.003, .089, .137, -.138), (-.073, .077, .121, -.117),
    (-.144, .062, .102, -.092), (-.214, .048, .080, -.069),
    (-.277, .037, .057, -.047), (-.344, .027, .039, -.034),
    (-.389, .025, .042, -.038),
)


def mix(a, b, t):
    return a + (b - a) * t


def outline(y, upper=True):
    index = 2 if upper else 3
    for a, b in zip(BODY, BODY[1:]):
        if b[0] <= y:
            return mix(a[index], b[index], (y - a[0]) / (b[0] - a[0]))
    return BODY[-1][index]


def membrane(b, group, rows, normal, incised=False, u_band=(.008, .992)):
    """Close a pleated two-sided fin around its outline, including slit edges.

    Each row is a root-to-tip rail. On deeply divided fins two rails form
    one feather and adjacent feathers share only their basal membrane.
    """
    verts, faces, uv = [], [], []
    count = len(rows[0])
    for i, rail in enumerate(rows):
        for j, (x, y, z, reach) in enumerate(rail):
            gauge = mix(.0034, .00085, reach)
            fold = (.0018 if i % 2 else -.0018) * sin(pi * reach)
            for sign in (-1, 1):
                verts.append(tuple(a + n * (fold + sign * gauge)
                                   for a, n in zip((x, y, z), normal)))
                uv.append((mix(*u_band, i / (len(rows) - 1)), .78 + .215 * reach))
            if not i or not j or (incised and i % 2 == 0 and j > 1):
                continue
            tip = len(verts) - 2
            prev = tip - 2 * count
            faces.extend(((prev-2, tip-2, tip, prev), (prev+1, tip+1, tip-1, prev-1)))
            if j == 1:
                faces.append((prev-2, prev-1, tip-1, tip-2))
            if j == count - 1 or (incised and i % 2 == 0):
                faces.append((prev, tip, tip+1, prev+1))
            if i == 1 or (incised and j > 1):
                faces.append((prev-2, prev, prev+1, prev-1))
            if i == len(rows) - 1 or (incised and j > 1):
                faces.append((tip-2, tip-1, tip+1, tip))
    b.add(group, verts, faces, uvs=uv)


def dorsal_spines(b):
    # The longest spines sit over the shoulder. Each has a broader posterior
    # vane, a curved free end and a much shorter strip of web at its base.
    heights = (.209, .269, .301, .316, .318, .305, .282,
               .249, .214, .183, .147, .105, .078)
    rails = []
    for i, height in enumerate(heights):
        t = i / 12
        base = .193 - .362 * t
        top = outline(base)
        rake = .048 * (1. - t) - .075 * sin(2.68 * t)
        for edge in (-1, 1):
            rail = []
            for v, width in ((0., .011), (.21, .013), (.69, .009), (1., .00075)):
                vane = width * (edge + .52 * sin(pi * v))
                rail.append((.004 * sin(i * 2.4) * v, base + rake*v - .021*v*v - vane,
                             top - .015 + (height + .015)*v, v))
            rails.append(rail)
    membrane(b, "fin_dorsal", rails, (1., 0., 0.), True, (.01, .56))


def pectoral(b, side):
    # Long, unbranched upper rays sweep aft. The lower rays turn down,
    # shorten and join a deeper web. Bow both wings out of the flank.
    rails = []
    for i in range(14):
        for edge in (-1, 1):
            rail = []
            cleft = .215 + .43 * (i / 13)**1.4
            for v, width in ((0., .39), (cleft, .39), (.77, .21), (1., .029)):
                u = (i + edge * width) / 13
                angle = .493 - 2.14 * u
                length = .474 + .049 * sin(pi*u) - .255 * u**2
                fan = length * cos(angle)
                x = .078 + (.147 + .157*sin(pi*u) + .201*fan)*v + .052*sin(pi*v)
                y = .157 - .033*u - .85*fan*v - .018*v*v
                z = .007 - .084*u + .77*length*sin(angle)*v - .015*v*v
                rail.append((side*x, y, z, v))
            rails.append(rail)
    group = "fin_pectoral_l" if side > 0 else "fin_pectoral_r"
    membrane(b, group, rails, (side * .85, .53, 0.), True)


def soft_fins(b):
    for upper, group, n in ((True, "fin_dorsal", 11), (False, "fin_anal", 9)):
        rails = []
        for i in range(n):
            u = i / (n-1)
            y = mix(-.185 if upper else -.156, -.321, u)
            sign = 1 if upper else -1
            z = outline(y, upper) - .013 * sign
            # Recess the trailing margin to leave the caudal peduncle exposed.
            length = .062 + .066 * sin(pi*u*.89) - .048*u*u
            height = .094 + .034 * sin(pi*u) - .077*u*u
            if not upper and i < 3:
                height = (.050, .107, .124)[i]
            rails.append([(0., y-length*v, z+height*v*sign, v) for v in (0., .59, 1.)])
        membrane(b, group, rails, (1., 0., 0.), u_band=(.60, .99) if upper else (.008, .992))

    tail = []
    for i in range(15):
        angle = (i/7 - 1.) * 1.25
        tail.append([(0., -.372 - (.119 + .113*cos(angle))*v,
                      (.033 + .106*v)*sin(angle), v) for v in (0., .57, 1.)])
    membrane(b, "fin_caudal", tail, (1., 0., 0.))

    for side in (-1, 1):
        rails = []
        for i in range(6):
            u = i / 5
            rails.append([(side*(.035 + (.105-.062*u)*v),
                           .159 - .061*u - (.134+.104*u)*v,
                           -.103 - (.187-.096*u+.036*sin(pi*u))*v, v)
                          for v in (0., .57, 1.)])
        membrane(b, "fin_pelvic", rails, (side*.86, 0., .5))


def head(b):
    for side in (-1, 1):
        b.oval((side*.077, .258, .067), (.025, .037, .036), region=8, segs=10, rings=5)
        b.oval((side*.096, .265, .070), (.010, .023, .023), region=9, segs=8, rings=4)
        # Leaf-shaped supraocular cirrus above a low projecting brow.
        b.tube([(side*.072, .258, .088), (side*.085, .264, .129),
                (side*.099, .284, .191), (side*.112, .268, .231)],
               [.013, .007, .012, .001], widths=[.009, .004, .005, .001], segs=4)
        b.tube([(side*.066, .295, .079), (side*.085, .267, .099),
                (side*.079, .223, .092)], [.006, .013, .005], segs=5)
        b.tube([(side*.097, .226, .024), (side*.108, .189, .012),
                (side*.119, .156, .026)], [.007, .012, .001], segs=4)
        # Branched mandibular barbels.
        b.tube([(side*.037, .375, -.045), (side*.055, .382, -.105),
                (side*.064, .364, -.156)], [.012, .007, .001], segs=4)
        b.tube([(side*.052, .380, -.097), (side*.075, .394, -.130)],
               [.005, .001], segs=4)
    for z, reach in ((-.010, .397), (-.029, .402)):
        b.oval((0., reach, z), (.050, .014, .012), segs=8, rings=3)
    b.oval((0., .407, -.019), (.036, .005, .003), region=9, segs=8, rings=3)


def lionfish(b, _base):
    b.loft([(y, w, (hi-lo)*.5, (hi-lo)*.5, (hi+lo)*.5)
            for y, w, hi, lo in BODY], segs=16, exponent=2.12)
    head(b)
    dorsal_spines(b)
    soft_fins(b)
    for side in (-1, 1):
        pectoral(b, side)


SPECIALIZE = {"lionfish": lionfish}
