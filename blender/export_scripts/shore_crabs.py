"""Shore Coenobitidae. Local +Y is forward, -X is the animal's left, Z=0 is sand."""

from math import cos, exp, sin, tau
from mathutils import Vector


def _limb(side, pair):
    offset = 0 if side < 0 else 1
    return "limb_%02d" % (offset if pair == 0 else 1 + pair + 4 * offset)


def _segment(b, group, start, end, radius, depth=1.0, segs=6):
    """Bulging distal joint with a narrow neck overlapping the next article."""
    a, z = Vector(start), Vector(end)
    radii = [radius * r for r in (.66, .89, 1.0, .78)]
    b.tube([a.lerp(z, t) for t in (0, .13, .87, 1)], radii, group,
           widths=[r * depth for r in radii], segs=segs)


def _walk(b, side, pair, points, r, segs=6):
    group = _limb(side, pair)
    hip, knee, wrist, heel, toe = [Vector((side*x, y, z)) for x, y, z in points]
    _segment(b, group, hip, knee, r, .78, segs)
    _segment(b, group, knee, wrist, r*.88, .88, segs)
    _segment(b, group, wrist, heel, r*.76, .80, segs)
    # Curve the terminal hook inwards to put the sharp tip on the ground.
    curve = heel.lerp(toe, .52) + Vector((side*.012, 0, 0))
    b.tube([heel, curve, toe], [r*.51, r*.37, .003], group, segs=segs)
    if pair == 3:
        # The fourth pereiopod of Birgus ends in a little opposing finger.
        b.tube([heel, heel.lerp(toe, .34) - Vector((side*.017, 0, 0)),
                heel.lerp(toe, .69)], [r*.36, r*.28, .002], group, segs=4)


def _chela(b, side, arm, size, inward, drop, purple=False):
    """Scale in palm space, then tip the complete pincer down and towards the mouth."""
    group = _limb(side, 0)
    shoulder, elbow, carpus = [Vector((side*x, y, z)) for x, y, z in arm]
    _segment(b, group, shoulder, elbow, size*.059, .87)
    _segment(b, group, elbow, carpus, size*.069, .92)
    forward = Vector((-side*sin(inward), cos(inward), 0))
    across = Vector((side*cos(inward), sin(inward), 0))
    up = Vector((0, 0, 1))
    axis = forward*cos(drop) - up*sin(drop)
    opening = (forward*sin(drop) + up*cos(drop))*.92 - across*.39
    region = 13 if purple else 7

    def finger(profile, segs):
        pos = [carpus + size*(axis*y + opening*h) for y, h, _, _ in profile]
        b.tube(pos, [size*r for _, _, r, _ in profile], group, region,
               widths=[size*w for _, _, _, w in profile], segs=segs)

    # Propodus and fixed finger share a single continuous outer contour.
    finger([(-.008, .000, .044, .050), (.034, .006, .083, .075),
            (.096, .000, .098, .079), (.138, -.011, .084, .071),
            (.162, -.038, .053, .053), (.209, -.061, .031, .036),
            (.251, -.052, .020, .024), (.275, -.027, .006, .009)], 8)
    finger([(.125, .043, .034, .042), (.160, .058, .047, .049),
            (.205, .064, .033, .040), (.242, .047, .023, .028),
            (.266, .011, .008, .012)], 6)
    # A small crushing tooth interrupts the smooth cutting edge.
    finger([(.203, -.043, .019, .023), (.206, -.016, .009, .013)], 4)


def _face(b, front, z, hermit=False):
    for s in (-1, 1):
        def path(points):
            return [(s*x, front + y, z + h) for x, y, h in points]

        eye = (.064, .065, .123) if hermit else (.058, .055, .078)
        stalk = path([(.044, -.04, -.008), (.046, .012, .032), eye])
        b.tube(stalk, [.025, .019, .012], region=12 if hermit else 0, segs=6)
        b.oval(stalk[-1], (.022, .027, .028), region=9, segs=8, rings=4)
        # Long outer antennae, short paired olfactory antennules and folded mouthparts.
        b.tube(path([(.071, -.05, -.02), (.094, .027, .016), (.133, .081, .050),
                     (.209, .158, .093), (.296, .246, .097), (.345, .298, .072)]),
               [.021, .014, .009, .0055, .004, .002], region=12 if hermit else 0, segs=4)
        b.tube(path([(.014, -.028, .005), (.019, .064, .032),
                     (.025, .126, .098), (.032, .172, .143)]),
               [.013, .009, .006, .009], region=12 if hermit else 0, segs=4)
        b.tube(path([(.043, -.034, -.042), (.046, .027, -.068),
                     (.021, .058, -.050), (.011, .044, -.018)]),
               [.028, .021, .014, .007], region=7, segs=5)


def coconut_crab(b, base):
    # Birgus latro. A heart-shaped shield narrows towards the rostrum. The abdomen
    # turns down under the thorax, with overlapping hardened transverse tergites.
    b.loft([(.198, .041, .031, .042, .226), (.174, .101, .067, .074, .220),
            (.084, .141, .102, .094, .210), (.038, .145, .100, .093, .208),
            (.023, .144, .083, .090, .210), (.000, .158, .097, .092, .207),
            (-.107, .178, .119, .094, .189), (-.178, .164, .103, .084, .179),
            (-.212, .124, .077, .061, .172)], segs=16, exponent=2.52)
    for y, z, width, rise in [(-.206, .172, .147, .096), (-.260, .158, .136, .090),
                              (-.306, .138, .113, .072), (-.323, .100, .078, .052)]:
        b.oval((0, y, z), (width, .065, rise), segs=12, rings=4)
    for s in (-1, 1):
        # Raised branchial chambers on either side of a shallow dorsal furrow.
        b.tube([(s*x, y, z) for x, y, z in
                [(.092, .011, .228), (.112, -.044, .243), (.128, -.107, .228),
                 (.117, -.154, .221), (.095, -.195, .195)]],
               [.032, .071, .073, .063, .033], widths=[.035, .061, .057, .053, .047], segs=8)
        b.tube([(s*x, y, z) for x, y, z in
                [(.018, .184, .267), (.073, .151, .280),
                 (.095, .092, .292), (.074, .048, .290)]],
               [.010, .024, .019, .008], widths=[.019, .033, .026, .012])
        stride = .038*s
        _walk(b, s, 1, [(.104, .046, .158), (.281, .152, .337), (.405, .218+stride*.4, .268),
                        (.477, .264+stride, .116), (.442, .291+stride, .003)], .055)
        _walk(b, s, 2, [(.114, -.040, .144), (.302, -.078, .319), (.427, -.110-stride*.4, .241),
                        (.469, -.123-stride, .102), (.427, -.123-stride, .003)], .053)
        _walk(b, s, 3, [(.106, -.127, .143), (.244, -.220, .218), (.310, -.289, .167),
                        (.331, -.345, .085), (.292, -.366, .003)], .035, segs=5)
        # The much reduced fifth pair folds against the underside.
        b.tube([(s*x, y, z) for x, y, z in
                [(.084, -.151, .135), (.143, -.161, .092), (.115, -.228, .076),
                 (.076, -.246, .086)]], [.023, .019, .014, .004], _limb(s, 4), segs=5)
        _chela(b, s, [(.081, .108, .174), (.211, .202, .237),
                      (.218, .296, .162) if s < 0 else (.218, .271, .196)],
               1.05 if s < 0 else .83, .53 if s < 0 else .84, .32 if s < 0 else .47)
    _face(b, .192, .221)


def _shell(b):
    """Dextral gastropod shell, with a recessed aperture and thick reflected lip."""
    axis = Vector((-.92, -.297, .251)).normalized()
    down = Vector((-axis.z, 0, axis.x)).normalized()
    back = axis.cross(down)
    origin = Vector((.065, -.031, .334))
    n = 12

    def ring(angle, scale=1., depth=0.):
        # A logarithmic coil around a tilted axis. Each new whorl overlaps
        # the previous shoulder, leaving a visible suture below the spire.
        f = exp(-.117*angle)
        radial = down*cos(angle-.50) + back*sin(angle-.50)
        ctr = origin + axis*(.430*(1-f)) + radial*(.177*f)
        ctr += Vector((0, -.079*min(1., angle/1.55) - depth, 0))
        return [ctr + f*scale*(radial*(.171*cos(tau*j/n)) + axis*(.219*sin(tau*j/n)))
                for j in range(n)]

    def surface(rings, rim=False):
        verts = [v for row in rings for v in row]
        faces = []
        for i in range(len(rings) if rim else len(rings)-1):
            a, c = i*n, (i+1) % len(rings)*n
            for j in range(n):
                k = (j+1) % n
                faces.append((a+j, a+k, c+k, c+j))
        if not rim:
            faces.append(tuple(reversed(range(n))))
            faces.append(tuple(range(len(verts)-n, len(verts))))
        b.add("body", verts, faces, region=12 if rim else 10)

    shell = [ring(0, .45, .104), ring(0, .90, .044)]
    shell += [ring(i*tau/14) for i in range(39)]
    shell += [ring(39*tau/14, .70), ring(40*tau/14, .32)]
    surface(shell)
    surface([ring(0, 1.052, .013), ring(0, 1.026, -.009),
             ring(0, .95, -.016), ring(0, .908, .010)], rim=True)


def hermit_crab(b, base):
    # Coenobita clypeatus. P4 and P5 anchor the abdomen inside the shell.
    _shell(b)
    b.tube([(0, .241, .222), (0, .189, .211), (0, .121, .194),
            (0, .051, .191), (0, -.043, .228)],
           [.056, .095, .119, .111, .068], widths=[.087, .133, .162, .143, .085],
           region=11, segs=12)
    for s in (-1, 1):
        stride = .032*s
        _walk(b, s, 1, [(.103, .144, .155), (.265, .220, .314), (.360, .275+stride*.45, .246),
                        (.395, .341+stride, .097), (.366, .389+stride, .003)], .051)
        _walk(b, s, 2, [(.102, .083, .152), (.302, .100, .264), (.414, .072-stride*.45, .207),
                        (.473, .046-stride, .088), (.427, .023-stride, .003)], .050)
        _chela(b, s, [(.073, .161, .161), (.171, .218, .221), (.160, .281, .161)],
               .95 if s < 0 else .55, .392 if s < 0 else .80, .41 if s < 0 else .69,
               purple=s < 0)
    _face(b, .237, .224, hermit=True)


SPECIALIZE = {"crab": coconut_crab, "hermit_crab": hermit_crab}
