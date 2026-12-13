"""Syngnathids for close observation. Profiles use thousandths of a model unit.

Hippocampus counts and proportions follow Smithsonian Shorefishes of the
Greater Caribbean, species 3388 (reidi) and 3387 (erectus).
Phycodurus eques follows Fishes of Australia, species 3126.
H. bargibanti follows the Australian Museum and Fishes of Australia, species 1540.
"""
from math import cos, hypot, pi, sin, tau

from reef_portraits import fin


# Stations run from the crown of the back to the ventral keel, in the YZ plane.
# Their changing inclination lets the head, neck, trunk and coil share one skin.
# dorsal Y,Z, ventral Y,Z, half-width
NECK = (
    (-76,408,   9,303,39), (-108,370, -10,281,38),
    (-126,323,-11,258,37), (-133,278,   6,235,40),
    (-130,235, 32,211,45), (-124,195,  55,184,50),
    (-117,156, 68,155,54), (-114,118,  72,123,56),
    (-120, 81, 70, 91,56), (-134, 48,  62, 59,56),
    (-143, 10, 50, 24,53), (-136,-27,  31,-10,49),
)
LINED_NECK = (
    (-76,408,  9,303,42), (-111,374, -9,281,41),
    (-137,328,-12,260,41), (-146,283,  14,238,44),
    (-147,238, 49,218,51), (-142,196,  84,193,62),
    (-135,156,102,161,70), (-132,118, 110,125,74),
    (-139, 81,108, 89,74), (-153, 48,  96, 52,71),
    (-165, 10, 79, 19,66), (-159,-27,  52,-10,60),
)

# Right half of each section. The three pairs of ridges and keel on the
# trunk resolve into four rounded corners on the prehensile tail.
HEAD = tuple((sin(i*pi/6), cos(i*pi/6)) for i in range(7))
TRUNK = ((0, .98), (.58, .94), (.82, .54), (1, .16),
         (.91, -.35), (.71, -.72), (0, -1))
TAIL = ((0, .98), (.86, .87), (1, 0), (.86, -.87), (0, -.98))
POUCH = ((0, .98), (.70, .84), (1, .12), (.74, -.65), (0, -1))


def mix(a, b, t):
    return tuple(v + (w-v)*t for v, w in zip(a, b))


def point(station, section):
    back, high, belly, low, w = station
    x, h = section
    y, z = mix((belly, low), (back, high), .5 + .5*h)
    return (x*w, y, z)


def ring(station, shape, relief=0):
    side = []
    for i, (x, h) in enumerate(shape):
        # Concentrate tubercles at the intersections of the ridges and rings.
        amount = relief * (1 if i % 2 else .28)
        side.append(point(station, (x*(1+amount), h*(1+amount))))
    return side + [(-x, y, z) for x, y, z in side[-2:0:-1]]


def metres(p):
    return tuple(c*.001 for c in p)


def skin(b, rings, group="body", region=0):
    """Join section loops, reducing resolution at the trunk-to-tail transition."""
    verts, faces, uv = [], [], []
    for j, row in enumerate(rings):
        n = len(row)
        offset = len(verts)
        verts.extend(map(metres, row))
        t = j / (len(rings)-1)
        if group == "blades":
            uv.extend((.008+.984*i/n, .78+.215*t) for i in range(n))
        else:
            uv.extend((t, .70*(i+.5*(n==4))/n) for i in range(n))
        if not j:
            faces.append(tuple(range(n)))
            continue
        m = len(rings[j-1])
        if m == 8 and n == 4:
            # Keep the four tail corners aligned and drop the flat midpoints.
            for i in range(4):
                a = offset-8+2*i
                end = offset+i
                faces.extend(((a, a+1, end, offset+(i-1)%4),
                              (a+1, offset-8+(2*i+2)%8, end)))
            continue
        i = k = 0
        while i < m or k < n:
            edge = [offset - m + i%m, offset + k%n]
            # Advance both sides together on a quad or just one on a triangle.
            step = (i+1)*n - (k+1)*m
            if step >= 0:
                k += 1
                edge.append(offset + k%n)
            if step <= 0:
                i += 1
                edge.append(offset - m + i%m)
            faces.append(tuple(edge))
    faces.append(tuple(range(offset, len(verts))))
    b.add(group, verts, faces, uvs=uv, region=region)


def face(b, lined):
    # A slightly flared mouth and a waisted snout end at the orbital ridge.
    lip = (229,312) if lined else (265,285)
    root = (132,354)
    rows = []
    for t, radius, w in ((0,16,16),(.052,19,19),(.16,15,15),(.55,16,16),
                         (.83,19,18),(1,26,23)):
        y, z = mix(lip, root, t)
        slope = .45 if lined else .52
        rows.append(ring((y+slope*radius,z+radius, y-slope*radius,z-radius,w), HEAD))
    for section in ((115,405, 97,311,36), (92,421, 81,302,44),
                    (62,435, 66,299,47), (26,448, 53,300,48),
                    (-9,449, 37,305,50), (-43,435, 21,307,46)):
        rows.append(ring(section, HEAD))
    b.oval(metres((0, *lip)), (.014,.004,.005), region=9, segs=8, rings=3)
    for s in (-1, 1):
        b.oval(metres((s*38,95,377)), (.016,.026,.026), region=8, segs=10, rings=5)
        b.oval(metres((s*50,99,376)), (.007,.016,.016), region=9, segs=8, rings=4)
        # Broad cheek and brow spines. Their bases sit in the operculum.
        for y, z, dy, dz in ((92,401,-6,25), (58,334,3,-18)):
            b.tube([metres((s*26,y,z)), metres((s*47,y+dy,z+dz))],
                   [.014,.004 if lined else .008], segs=5)

    # A low crumpled coronet in reidi and an edged wedge in erectus.
    coronet = []
    for j, (z, radius) in enumerate(((420,41),(451,30),(474,39),(470,18))):
        loop = []
        for i in range(10):
            angle = i*tau/10
            r = radius*(.8 if i%2 else 1)
            lip_height = (16 if lined else 8)*(-cos(angle) - .32*(i%2))
            loop.append((.76*r*sin(angle), r*cos(angle)-4*j, z+lip_height*(j==2)))
        coronet.append(loop)
    skin(b, coronet)
    return rows


def horse_tail(last, lined):
    # The pouch narrows over the first six tail rings. Below it the spine
    # turns under the belly, winding inwards with progressively shorter plates.
    n = 36 if lined else 35
    reach = 129 if lined else 155
    base = -156 if lined else -134
    controls = (last, (-142,-72,23,-54,48), (-150,-115,1,-101,45),
                (-168,-169,-38,-148,41), (base-28,-211,base+65,-190,37),
                (base-34,-252,base+41,-241,33), (base-31,-290,base+31,-290,30))
    rows = []
    for k in range(1, n*2+1):
        t = k*.5
        if t <= 12:
            i = min(5, int(t/2))
            station = mix(controls[i], controls[i+1], t/2-i)
        else:
            u = (t-12)/(n-12)
            sweep = u*(.57 + .43*u)
            a = sweep*(2.57 if lined else 2.24)*pi
            r = reach*(1-.88*sweep)
            y = base + reach-r*cos(a)
            z = -290-r*sin(a)
            w = 5+25*(1-u)**1.12
            station = (y-w*cos(a),z-w*sin(a),y+w*cos(a),z+w*sin(a),w)
        if t < 7:
            shape = [mix(a,c,t/7) for a,c in zip(POUCH, TAIL)]
        else:
            shape = TAIL
        plate = ring(station, shape, .095 if k%2 else -.022)
        rows.append(plate[1::2] if t>14 else plate)
    return rows


def horse_fins(b, trunk, lined):
    def dorsal(u, v):
        # Elevated base spans the last two trunk rings and the first tail ring.
        sample = 3*u
        i = min(int(sample), 2)
        back, z = mix(anchor[i], anchor[i+1], sample-i)
        reach = (121 if lined else 108) + 26*sin(pi*u) - 64*u**4 - 31*(1-u)**6
        return (0, back + 21 - reach*v, z + (19 - 42*u)*v)
    anchor = [station[:2] for station in trunk[-3:]] + [(-141,-54)]
    fin(b, "fin_dorsal", 19 if lined else 17, 3, dorsal)
    for s in (-1,1):
        def ear(u, v):
            # Account for the catalogue's 0.7 fin scale on the longsnout.
            span = (86 if lined else 103) - 20*(2*u-1)**4
            root = 27 if lined else 15
            tuck = 0 if lined else 26*(1-v)
            return (s*(root+span*v*.69), 7-.88*span*v-12*u-tuck,
                    383-39*u + tuck + v*((20 if lined else 53)-53*u))
        fin(b, "fin_pectoral_l" if s > 0 else "fin_pectoral_r",
            9, 2, ear, (s,.68,0))
    def anal(u, v):
        return (0, trunk[-1][2]-17+v*(28+11*sin(pi*u)-10*u), -6-16*u-22*u*v)
    fin(b, "fin_anal", 4, 2, anal)


def seahorse(b, _base):
    lined = b.name == "lined_seahorse"
    trunk = LINED_NECK if lined else NECK
    rows = face(b, lined)
    rows.append(ring(trunk[0], TRUNK))
    for i, (a, c) in enumerate(zip(trunk, trunk[1:]), 1):
        relief = .155 if lined and i in (1,3,5,11) else (.10 if lined else .069)
        rows.append(ring(mix(a,c,.33), TRUNK, -.011))
        rows.append(ring(mix(a,c,.74), TRUNK, relief))
        rows.append(ring(c, TRUNK, -.022))
    if lined:
        for s in (-1, 1):
            for ridge in (2, 3):
                # Pale lines follow the arch, riding on the actual skin.
                path = [metres(row[s*ridge]) for row in rows[-34:-23]]
                b.tube(path, [.002] + [.0036]*9 + [.001], region=11, segs=3)
    else:
        # Small pale tubercles on the dorsal ridges.
        for row in rows[-32::6]:
            for s in (-1,1):
                knob = mix(row[s], row[2*s], .16)
                b.oval(metres(knob), (.006,.008,.005), region=11, segs=5, rings=3)
    rows.extend(horse_tail(trunk[-1], lined))
    skin(b, rows)
    horse_fins(b, trunk, lined)


# The neck descends into a deep, laterally compressed abdomen. The tail
# extends back in a separate arch. It cannot coil around a holdfast.
DRAGON_HEAD = (
    (481,-62, 459,-80,11), (473,-48, 446,-69,14),
    (446,-26, 426,-40, 9), (386, 48, 360, 28,11),
    (372, 75, 338, 43,16), (354,109, 312, 46,24),
    (320,135, 293, 54,29), (286,146, 268, 70,26),
)
DRAGON_TRUNK = (
    (253,150, 246, 79,22), (209,128, 227, 63,20),
    (176, 84, 206,  6,22), (156, 49, 183,-73,25),
    (122, 32, 148,-131,29), (87, 36, 100,-152,34),
    ( 49, 48,  46,-137,34), ( 17, 67,  -5,-88,30),
    ( -9, 85, -32, -23,25), (-34,104, -53, 32,22),
)
DRAGON_TAIL = (
    DRAGON_TRUNK[-1], (-99,122, -104, 67,19), (-166,119,-160, 78,16),
    (-232, 87,-222, 55,13), (-293, 35,-281, 14,11),
    (-346,-25,-335,-42, 8), (-405,-74,-400,-87, 6),
    (-466,-95,-466,-102,4),
)


def leaf(b, origin, delta, width, twist, region, lobed):
    """A narrow stalk opening into a folded, gently twisted lamina."""
    x, y, z = origin
    dx, dy, dz = delta
    length = hypot(dy, dz)
    loops = []
    # Unequal lobes, with a notch on one side of the larger blades.
    for t, left, right in ((0,.12,.12), (.29,.16,.13), (.49,.66,.92),
                           (.67,1,.44 if lobed else 1), (.86,.78,.84), (1,.13,.12)):
        roll = twist*(t-.25)
        arch = sin(t*pi)
        drift = width*twist*(.48*arch + .14*sin(t*tau))
        loop = []
        for side, fold in ((0,1), (1,0), (0,-1), (-1,0)):
            a = side*(left if side<0 else right)*width
            h = fold*(1.5 + 2*arch)
            offset = drift + a*cos(roll) - h*sin(roll)
            loop.append((x + dx*t + a*sin(roll) + h*cos(roll),
                         y + dy*t - dz/length*offset,
                         z + dz*t + dy/length*offset))
        loops.append(loop)
    skin(b, loops, "blades", region=region)


def fronds(b):
    # Anchor, reach, half-span. Offset the two flanks so their silhouettes
    # stay distinct, with the longest lobes above the nape and on the tail.
    clumps = (
        ((7,315,116),  (41,  39,133), 22),
        ((4,305, 61),  (28,  14,-84), 16),
        ((7,230,122),  (62, -71,148), 37),
        ((7,183, 40),  (71,-138, 94), 34),
        ((8,157,-95),  (74,  51,-114),34),
        ((5, 80,-121), (43, -56,-104),26),
        ((9,  4,-49),  (69,-159,-99), 28),
        ((6,-198, 82), (77,-117,121), 38),
        ((5,-254, 42), (69, -12,-112),24),
        ((3,-328,-17), (51,-128, 76), 29),
        ((1,-432,-89), (39, -98,-23), 21),
    )
    for i, ((x,y,z), (dx,dy,dz), width) in enumerate(clumps):
        for s in (-1,1):
            reach = .93+.19*sin(i*3.8+s)
            angle = .28+.12*cos(i*2)
            leaf(b, (s*x,y,z), (s*dx,reach*(dy+s*angle*dz),reach*(dz-s*angle*dy)),
                 width*(1+.16*s), s*(.76+.40*cos(2*i+s)),
                 7 if (i+s)%4==0 else 11, i%3!=1 or s>0)


def dragon(b, _base):
    head = tuple((sin(i*pi/4), cos(i*pi/4)) for i in range(5))
    rows = [ring(station, head) for station in DRAGON_HEAD]
    rows.append(ring(DRAGON_TRUNK[0], POUCH))
    for a, c in zip(DRAGON_TRUNK, DRAGON_TRUNK[1:]):
        for j in range(1,5):
            rows.append(ring(mix(a,c,j/4), POUCH, .094 if j%2 else -.024))
    for a, c in zip(DRAGON_TAIL, DRAGON_TAIL[1:]):
        for j in range(1,7):
            rows.append(ring(mix(a,c,j/6), TAIL, .08 if j%2 else 0))
    skin(b, rows)
    b.oval(metres((0,470,-71)), (.009,.004,.004), region=9, segs=6, rings=3)
    for s in (-1,1):
        b.oval(metres((s*23,338,84)), (.011,.017,.017), region=8, segs=8, rings=4)
        b.oval(metres((s*31,340,83)), (.005,.010,.010), region=9, segs=7, rings=4)
        def pectoral(u,v):
            reach = 57 + 16*sin(pi*u)
            return (s*(10+reach*v*.72), 265-v*reach, 121-27*u+v*(24-38*u))
        fin(b, "fin_pectoral_l" if s>0 else "fin_pectoral_r",
            10, 2, pectoral, (s,.72,0))
    def dorsal(u,v):
        i = int(u>.5)
        y,z = mix(DRAGON_TAIL[i][:2], DRAGON_TAIL[i+1][:2], 2*u-i)
        return (0, y-v*(20+18*u), z-22+v*(47+38*sin(pi*u)))
    def anal(u,v):
        return (0, -43-18*u-14*v, 46-35*v+11*u)
    fin(b, "fin_dorsal", 18, 3, dorsal)
    fin(b, "fin_anal", 4, 2, anal)
    fronds(b)


# Adult H. bargibanti has a bulbous mouth, a short neck and fleshy skin
# obscuring the bony plates. The brood chamber is on the trunk.
PYGMY = (
    (256,312,242,270,22), (252,326,230,257,30),
    (235,327,218,264,31), (219,322,206,272,26),
    (203,336,188,268,35), (184,374,160,241,55),
    (153,410,128,229,70), (120,434, 84,229,78),
    ( 77,443, 50,228,84), ( 27,442, 26,225,80),
    (-25,431,  8,215,78), (-75,400, -3,206,75),
    (-115,367, -4,198,70), (-151,317, 10,184,69),
    (-176,260, 57,169,79), (-183,214, 99,151,95),
    (-179,160,143,117,111), (-174,111,163, 72,128),
    (-179, 69,174, 25,132), (-183, 21,166,-30,126),
    (-187,-29,145,-75,119), (-180,-68,109,-113,106),
    (-166,-104,60,-143,88), (-151,-135, 5,-176,72),
    (-142,-166,-25,-196,56),
)


def pygmy_tail():
    # A gorgonian twig crosses along X. Keeping the inner radius constant
    # leaves the tapering tail in contact with it throughout the turn.
    circular = tuple((sin(i*pi/4), cos(i*pi/4)) for i in range(5))
    rows = []
    controls = (PYGMY[-1], (-137,-211,-43,-225,47),
                (-130,-265,-55,-267,38), (-131,-323,-62,-321,35),
                (-133,-388,-67,-388,33))
    for a, c in zip(controls, controls[1:]):
        rows.extend([ring(mix(a,c,.5), circular), ring(c, circular)])
    for i in range(1,25):
        u = i/24
        angle = 1.68*pi*u
        w = 33 - 24*u**1.2
        dy, dz = -cos(angle), -sin(angle)
        rows.append(ring(((67+2*w)*dy, -388+(67+2*w)*dz,
                          67*dy, -388+67*dz, w), circular))
    return rows


def pygmy(b, _base):
    trunk = [ring(section, HEAD) for section in PYGMY]
    tail = pygmy_tail()
    skin(b, trunk + tail)
    b.oval(metres((0,249,291)), (.017,.005,.007), region=9, segs=8, rings=3)
    b.oval(metres((0,32,452)), (.043,.047,.048), region=11, segs=9, rings=5)
    for s in (-1,1):
        b.oval(metres((s*66,134,348)), (.024,.037,.037), region=8, segs=10, rings=5)
        b.oval(metres((s*84,139,347)), (.011,.023,.023), region=9, segs=8, rings=4)
        # One rounded spine above each orbit and one on each cheek.
        b.oval(metres((s*51,133,410)), (.029,.032,.035), region=11, segs=8, rings=4)
        b.oval(metres((s*48,115,251)), (.031,.032,.029), region=11, segs=8, rings=4)
        # Broad, irregular fleshy growths echo the closed polyps of Muricella.
        for j, k, r in ((9,1,26), (12,1,35), (14,3,21), (15,1,31),
                        (16,5,24), (17,2,27), (18,4,31), (19,1,22),
                        (20,3,20), (21,5,28), (22,1,25), (23,3,20)):
            p = mix(trunk[j][s*k], trunk[j+1][s*k], .23 + .21*sin(j*4+s))
            b.oval(metres(p), metres((r, r*.96, r*1.06)), region=11, segs=6, rings=4)
        for i, r in ((2,16), (6,14), (11,11), (16,9)):
            b.oval(metres(tail[i][s]), metres((r,r,r)), region=11, segs=5, rings=3)

        def pectoral(u, v):
            span = 62 + 21*sin(pi*u)
            return (s*(46+.83*span*v), -26-v*span, 356-45*u+v*(33-58*u))
        fin(b, "fin_pectoral_l" if s>0 else "fin_pectoral_r",
            10, 2, pectoral, (s,.83,0))

    # Short-based dorsal fin wholly on the trunk. Adults lack an anal fin.
    def dorsal(u, v):
        return (0, -154-v*(73+43*sin(pi*u)), 63-86*u+v*(14-42*u))
    fin(b, "fin_dorsal", 14, 3, dorsal)


SPECIALIZE = {"fish_seahorse": seahorse, "lined_seahorse": seahorse,
              "leafy_seadragon": dragon, "hippocampus_bargibanti": pygmy}
