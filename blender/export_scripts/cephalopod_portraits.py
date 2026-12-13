"""Benthic octopuses and a chambered nautilus for the close-up viewer.

The arm paths and mantle stations use thousandths of a Blender unit. +Y is
anterior and Z points up. Anatomy follows MarLIN's Octopus vulgaris account,
WA Museum's greater blue-ringed octopus and NOAA's Nautilus status review.
"""
from math import cos, exp, pi, sin, tau

from mathutils import Vector


def _skin(b, group, rings, poles, uv_rings, uv_poles, region):
    """Bridge successive sections and close both ends with a triangle fan."""
    n = len(rings[0])
    verts = [p for row in rings for p in row]
    uv = [p for row in uv_rings for p in row]
    faces = []
    for i in range(len(rings) - 1):
        for j in range(n):
            a, d = i*n+j, i*n+(j+1) % n
            faces.append((a, d, d+n, a+n))
    end = len(verts)
    for j in range(n):
        k = (j+1) % n
        faces.append((end, k, j))
        faces.append((end+1, end-n+j, end-n+k))
    b.add(group, [p*.001 for p in verts + list(poles)], faces,
          uvs=uv + list(uv_poles), region=region)


# Angles at the mouth, then nine points describing each individual reach.
# Keep the outer pairs close to the substrate. One of the exploratory arms
# turns upwards and the other reaches forwards with a relaxed hook at its tip.
ARMS = (
    (-139, ((-208,-222,-58), (-262,-263,-79), (-308,-324,-91),
            (-319,-382,-99), (-302,-416,-101), (-272,-427,-103),
            (-248,-417,-107), (-245,-398,-109), (-259,-391,-111))),
    (-94, ((-311,-39,-76), (-362,-83,-69), (-409,-112,-55),
           (-462,-112,-51), (-500,-89,-65), (-520,-55,-77),
           (-553,-40,-92), (-582,-48,-106), (-595,-65,-110))),
    (-54, ((-239,191,-73), (-275,253,-87), (-323,294,-95),
           (-373,306,-99), (-404,289,-102), (-409,260,-105),
           (-395,243,-108), (-375,246,-110), (-370,259,-111))),
    (-18, ((-116,288,-74), (-164,347,-48), (-187,402,1),
           (-179,441,44), (-155,469,60), (-136,495,53),
           (-133,514,31), (-142,514,12), (-154,501,12))),
    (18, ((86,306,-71), (74,374,-86), (79,440,-94),
          (115,492,-97), (163,514,-100), (204,510,-104),
          (228,493,-108), (246,483,-111), (263,487,-112))),
    (54, ((263,161,-75), (333,164,-56), (393,205,-18),
          (401,255,12), (378,292,18), (345,302,14),
          (325,288,8), (327,268,2), (342,266,-1))),
    (94, ((311,-42,-78), (378,-32,-87), (429,7,-93),
          (473,21,-97), (512,10,-100), (536,-20,-104),
          (539,-45,-108), (530,-62,-110), (516,-65,-111))),
    (139, ((197,-229,-76), (214,-299,-89), (251,-354,-95),
           (293,-374,-99), (332,-371,-102), (361,-347,-105),
           (385,-339,-108), (408,-351,-110), (418,-372,-112))),
)


def _frames(i, angle, reach, blue):
    """Use the same moving frame for the skin and both rows of suckers."""
    arm = [Vector((r*sin(angle), r*cos(angle), z)) for r, z in
           ((57, 34), (112, 1), (173, -37), (241, -63))]
    arm.extend(Vector(p) for p in reach)
    if blue:
        # Shorter arms fold closer to the body, with a different leading arm.
        for k, point in enumerate(arm):
            t = max(0, (k-2)/10)
            turn = (.24*cos(2.3*i) - .09) * t
            x, y = point.xy
            point.xy = ((x*cos(turn) - y*sin(turn))*(1-.14*t),
                        (x*sin(turn) + y*cos(turn))*(1-.12*t))
            point.z += (59*sin(i*3.6) + 41)*sin(t*pi)**2
        if i == 3:
            # This arm explores the rock face instead of curling upwards.
            arm[4:] = [Vector(p) for p in (
                (-93,284,-76), (-82,341,-81), (-94,390,-67),
                (-125,427,-50), (-165,445,-38), (-193,441,-35),
                (-210,420,-42), (-205,402,-53), (-190,398,-64))]
    arm[1:-1] = [a*.18 + b*.64 + c*.18 for a, b, c in zip(arm, arm[1:], arm[2:])]
    widths = (59, 60, 54, 47, 41, 35, 29, 23, 17, 12, 8, 5)
    frames = []
    for k, width in enumerate(widths):
        tangent = (arm[k+1] - arm[max(0,k-1)]).normalized()
        side = tangent.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(tangent)
        # Rotate the oral surface outwards on the lifted wrists.
        roll = (.33*sin(i*4.1) + (1.70 if i in (3, 5) else -.32)) * sin(k*pi/12)**2
        if blue:
            roll -= .74*sin(1.4*i)*sin(k*pi/12)
        w = width * (1.-.14*min(1., k/4) if blue else 1.)
        frames.append((arm[k], (cos(roll)*side + sin(roll)*up)*w,
                       (cos(roll)*up - sin(roll)*side)*w*.84))
    return frames, arm[-1]


def _suckers(b, group, frames):
    # Each rim and its depressed centre form a closed, shallow cup. The back
    # pole sinks into the arm, including where the oral surface twists.
    verts, uv, faces = [], [], []
    for row in (-1, 1):
        for k in range(2, 8):
            t = .37 + row*.12
            p, side, up = [a.lerp(c, t) for a, c in zip(frames[k], frames[k+1])]
            axis = up.cross(side).normalized() * side.length
            centre = p + row*.42*side - 1.045*up
            rim = .451 if k < 5 else .41
            start = len(verts)
            verts.extend((centre + .18*up, centre + .89*up))
            uv.extend(((0., .92), (.8, .92)))
            for j in range(5):
                a = tau*j/5
                verts.append(centre + rim*(cos(a)*axis + sin(a)*side))
                uv.append((1., .92))
                x, y = start+2+j, start+2+(j+1) % 5
                faces.extend(((start, x, y), (start+1, y, x)))
    b.add(group, [p*.001 for p in verts], faces, uvs=uv, region=11)


def _arm(b, i, angle, reach, blue):
    frames, tip = _frames(i, angle, reach, blue)
    group = "tentacle_%02d" % i
    rings, uv = [], []
    for k, (p, side, up) in enumerate(frames):
        rings.append([p + cos(j*pi/3)*up + sin(j*pi/3)*side for j in range(6)])
        # Symmetric distances from the dorsal midline avoid an axial UV seam.
        uv.append([(k/12, .78+.22*min(j,6-j)/3) for j in range(6)])
    _skin(b, group, rings, (frames[0][0]*.62, tip), uv, ((0., .89), (1., .89)), 7)
    _suckers(b, group, frames)


def _web(b, angles, blue):
    """Scalloped web, thick at the crown and thin at the free edge."""
    rings, uv = [], []
    for layer in range(3):
        ring, row = [], []
        for i, start in enumerate(angles):
            end = angles[i+1] if i < 7 else angles[0] + tau
            for j in range(4):
                a = start + (end-start)*j/4
                fold = cos(j*pi/4)**4
                outer = (173 if blue else 192) + 54*fold
                r = (105, outer, 110)[layer]
                z = (53 + 3*fold, 25 - .39*outer, -46)[layer]
                ring.append(Vector((r*sin(a), r*cos(a), z)))
                row.append((.5+r*sin(a)*.002, (.13, .205, .35)[layer] + r*cos(a)*.00024))
        rings.append(ring)
        uv.append(row)
    _skin(b, "body", rings, (Vector((0,0,74)), Vector((0,0,-26))),
          uv, ((.5, .13), (.5, .35)), 0)


def _head(b, blue):
    # Crown, raised eye sockets, narrow neck, then the rounded mantle sac.
    stations = ((136,43,38,28,25), (99,91,75,52,43), (58,117,88,76,68),
                (24,121,89,89,80), (-12,114,87,86,80), (-53,93,78,77,68),
                (-80,97,84,77,66), (-111,114,103,88,64), (-164,136,123,105,59),
                (-223,135,128,104,49), (-276,116,108,87,39),
                (-316,81,77,66,31), (-337,40,41,34,26))
    b.loft([tuple(a*.001 for a in row) for row in stations], segs=16)

    def brow(group, region, x, y, z):
        arch = max(0., 1.-((y-.021)/.077)**2) * max(0., 1.-((z-.144)/.066)**2)
        x *= 1. + .29*arch
        z += .048*arch*min(1., (x/.102)**2)
        if y < -.061:
            t = min(1., (-y-.061)/.19)
            if blue:
                # A compact, oval mantle with a steeper rear slope.
                x *= 1. - .14*t
                z += .073*t
                y = -.061 + (y+.061)*.77
            else:
                # Low, uneven papillae interrupt the dorsal contour.
                z += .009*sin(81*x+.6)*sin(96*y)*min(1., max(0., z/.11))
        return x, y, z

    b.reshape(brow)
    for s in (-1, 1):
        b.oval((s*.116,.027,.140), (.029,.043,.030), region=8, segs=10, rings=4)
        b.oval((s*.141,.031,.142), (.009,.034,.008), region=9, segs=8, rings=3)
        # Supraocular fold, with a higher papilla on the common octopus.
        peak = .166 if blue else .173
        b.tube([(s*.103,-.020,.146), (s*.111,.005,peak),
                (s*.114,.042,.167), (s*.104,.068,.139)],
               [.013,.018,.016,.010], segs=5)


def octopus(b, _base):
    blue = b.name == "blue_ringed_octopus"
    _head(b, blue)
    angles = [deg*pi/180 for deg, _ in ARMS]
    _web(b, angles, blue)
    for i, (_, reach) in enumerate(ARMS):
        _arm(b, i, angles[i], reach, blue)


def _shell(b):
    """Planispiral shell, with an overlapping inner whorl and a rolled lip.

    The meridional profile is fuller on the umbilical side. UV.x counts
    1.25 turns in growth order. UV.y runs from 0 on the outer keel to .70
    at the umbilicus on either side, so the bands meet across the keel.
    """
    profile = ((0,1), (.117,.97), (.233,.87), (.313,.719), (.350,.54),
               (.345,.346), (.300,.188), (.202,.099), (0,.025))
    rings, uv = [], []
    for index in range(39):
        u = min(index/35, 1.)
        angle = .70 + 1.25*tau*(u-1)
        radius = 470*exp(.164*(angle-.70))
        # Tuck the first visible chamber behind the final whorl.
        if index < 5:
            radius *= .45 + .11*index
        flare, offset = ((1., 0.), (1.018, 7.), (.943, 10.), (.866, -12.))[max(0, index-35)]
        axis = Vector((0, sin(angle), -cos(angle)))
        forward = Vector((0, cos(angle), sin(angle)))
        ring, row = [], []
        for j in range(16):
            k = min(j,16-j)
            x, r = profile[k]
            width = radius*x*flare*(1 if j < 8 else -1)
            distance = radius*(.52+(r-.52)*flare)
            ring.append(Vector((width,0,0)) + axis*distance + forward*offset)
            row.append((u, .70*k/8))
        rings.append(ring)
        uv.append(row)
    _skin(b, "body", rings, (Vector((0,0,0)), axis*242-forward*80),
          uv, ((0.,.70), (1.,.35)), 10)
    b.oval((0,0,0), (.045,.023,.023), region=10, segs=6, rings=3)


def _crown(b):
    # The longer sensory tentacles emerge between two denser inner rows.
    # Share 24 motion groups between 92 individual suckerless tentacles.
    for layer, (count, steps, sides) in enumerate(((24,3,4), (32,2,3), (36,1,4))):
        for i in range(count):
            a = tau*(i+.37*layer)/count
            dx, dz = cos(a), sin(a)
            radial = (88, 61, 33)[layer]
            length = (190, 124, 78)[layer] * (.93+.20*sin(13.7*i+3*layer))
            spread = (72,36,13)[layer] * (.98+.37*cos(i*4.65))
            bend = sin(15.9*i-2.6*layer)

            def point(t):
                radius = radial + spread*max(0., t)**1.6
                sideways = 29*bend*t + 15*sin(pi*t)*cos(3.5*i)
                return Vector((dx*radius - dz*sideways,
                               231 + 23*layer + length*t,
                               -141 + (.70 if dz > 0 else .96)*dz*radius + dx*sideways
                               + 4*t - 39*t*t + 21*t*sin(i*.9) + 14*sin(pi*t)*sin(5.2*i)))

            rings, uv = [], []
            for k in range(steps):
                t = k/steps
                p = point(t)
                radius = (13.5, 10., 7.5)[layer]*(1.-.91*t)
                rings.append([p + Vector((cos(tau*j/sides),0,sin(tau*j/sides)))*radius
                              for j in range(sides)])
                uv.append([(t, .78+.22*j/(sides-1)) for j in range(sides)])
            _skin(b, "tentacle_%02d" % (i%24), rings, (point(-.12), point(1.)),
                  uv, ((0.,.89), (1.,.89)), 7)


def nautilus(b, _base):
    _shell(b)
    b.loft([(.294,.046,.044,.045,-.144), (.265,.105,.089,.109,-.139),
            (.209,.144,.130,.159,-.137), (.147,.143,.139,.155,-.140),
            (.083,.093,.098,.104,-.151)], segs=12)
    # The muscular dorsal hood overhangs the crown. It seals the aperture
    # when the animal withdraws.
    b.loft([(.320,.038,.009,.009,-.035), (.303,.082,.019,.020,-.024),
            (.257,.119,.041,.031,-.012), (.205,.131,.052,.042,-.002),
            (.161,.123,.063,.047,-.008), (.135,.088,.051,.044,-.023),
            (.123,.057,.020,.028,-.047)], segs=12)
    for s in (-1,1):
        b.oval((s*.138,.208,-.114), (.031,.043,.039), region=8, segs=9, rings=5)
        b.oval((s*.167,.215,-.115), (.006,.008,.009), region=9, segs=6, rings=3)
    _crown(b)


SPECIALIZE = {"octopus": octopus, "blue_ringed_octopus": octopus, "nautilus": nautilus}
