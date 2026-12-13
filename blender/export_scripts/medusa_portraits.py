"""Scyphomedusae in a relaxed stroke, with the lip at z ~= 0 before normalisation.

The two surfaces of the bell share a margin. A closed crown leaves room for
the gastric pockets above the mouth and keeps the underside visible with
backface culling. Arm and tentacle roots sit just inside that surface.
"""
from math import cos, pi, sin, sqrt, tau


def _polar(a, radius, across, z):
    return radius*cos(a) - across*sin(a), radius*sin(a) + across*cos(a), z


def _shell(b, group, rings, top, bottom, region, folded=False):
    """Bridge rings, doubling the angular resolution only where the lip needs it."""
    verts, faces, previous = [], [], []
    for ring in rings:
        row = list(range(len(verts), len(verts) + len(ring)))
        verts.extend(ring)
        if not previous:
            if top is None:  # triangular filament root
                faces.append(tuple(row))
            else:
                verts.append(top)
                faces.extend((len(verts)-1, row[i-1], j) for i, j in enumerate(row))
        elif len(previous) == len(row):
            if folded:  # Match diagonals on both sides of each folded lip.
                for i, j in enumerate(row):
                    p, q, u, v = previous[i-1], row[i-1], j, previous[i]
                    if i in (3, 4):
                        faces.extend(((p, q, v), (q, u, v)))
                    else:
                        faces.extend(((p, q, u), (p, u, v)))
            else:
                faces.extend((previous[i-1], row[i-1], j, previous[i]) for i, j in enumerate(row))
        else:
            reverse = len(previous) > len(row)
            a, c = (row, previous) if reverse else (previous, row)
            assert len(c) == 2*len(a)
            for i, j in enumerate(a):
                mid = c[2*i-1]
                strip = ((a[i-1], c[2*i-2], mid), (a[i-1], mid, j), (j, mid, c[2*i]))
                faces.extend(tri[::-1] if reverse else tri for tri in strip)
        previous = row
    verts.append(bottom)
    faces.extend((len(verts)-1, j, previous[i-1]) for i, j in enumerate(previous))
    b.add(group, verts, faces, region=region)


def _bell(b, crown, mouth, profile, contour):
    # Outer cap -> shoulder -> recurved lip -> subumbrella -> four-lipped mouth.
    rings = [[contour(tau*i/n, r, z) for i in range(n)] for n, r, z in profile]
    _shell(b, "body", rings, (0, 0, crown), (0, 0, mouth), 0)


def _filament(b, bundle, steps, radius, path):
    # A tapered strand ends in a point. The strands in one tuft share a group
    # but each is a separate island for the travelling bend in creature_motion.
    rings = []
    for k in range(steps):
        t = k/steps
        x, y, z = path(t)
        width = radius*(1 - .76*t**.69)
        rings.append([(x + width*cos(j*tau/3), y + width*sin(j*tau/3), z)
                      for j in range(3)])
    _shell(b, "tentacle_%02d" % bundle, rings, None, path(1.), 7)


def _arms(b, steps, root, length, span, axis):
    """Four grooved oral arms with a firm keel and two independently fluted lips."""
    for i in range(4):
        azimuth = i*pi/2
        phase = i*2.39
        reach = length*(1 + .091*sin(phase))
        rings = []
        for j in range(steps):
            t = j/steps
            a, r, width, twist = axis(t, phase)
            w = span*width
            x, y, z = _polar(azimuth + a, r, 0, root - reach*t)
            # Both lips scallop along the feeding groove, widening below the root.
            left = 1 + .29*sin(2.17*j + phase)
            right = 1 + .27*cos(2.36*j + phase)
            section = ((.30, 0), (-.32*left, left), (-.59*left, .91*left),
                       (-.04, 0), (-.59*right, -.91*right), (-.32*right, -right))
            points = [_polar(azimuth + a + twist, d*w, s*w, z) for d, s in section]
            rings.append([(x + u, y + v, h) for u, v, h in points])
            if j == 0:
                top = (x, y, z + .002)
        a, r, _, _ = axis(1., phase)
        tip = _polar(azimuth + a, r, 0, root - reach)
        _shell(b, "limb_%02d" % i, rings, top, tip, 11, folded=True)


def moon(b, _base):
    # Aurelia aurita. Shallow dish with eight barely separated marginal lobes.
    def contour(a, r, z):
        lip = (r/.5)**7
        notch = (.5 - .5*cos(8*a))**3
        z += lip*(.010*notch + .006*sin(3*a + .4) + .004*sin(5*a))
        if r < .19 and z < .100:
            z -= .007*(r/.18)**2*cos(4*a)
        return _polar(a, r - .009*lip*notch, 0, z)

    _bell(b, .177, .084, (
        (16,.127,.170), (32,.258,.148), (32,.375,.108), (32,.431,.080),
        (64,.469,.053), (64,.494,.018), (64,.500,.001), (64,.488,-.011), (32,.478,.013),
        (32,.445,.045), (32,.353,.068), (16,.180,.086), (16,.054,.090),
        (16,.027,.073)), contour)

    # The four horseshoes open towards the centre. Their projected centres
    # (+/- .084, +/- .084) and radius agree with the moon_bell shader.
    for i in range(4):
        a = pi/4 + i*pi/2
        path, widths = [], []
        for j in range(13):
            angle = (j/12 - .5)*5.06
            path.append(_polar(a, .084*sqrt(2) + .057*cos(angle), .057*sin(angle),
                               .105 + .005*cos(3*angle + i)))
            widths.append(.009 + .011*sin(pi*j/12)**.65)
        b.tube(path, widths, region=11, segs=5, widths=[1.1*w for w in widths])

    def axis(t, phase):
        a = .29*sin(4*t + phase)*t + .31*t
        r = .042 + .174*sin(1.8*t) + .032*t*cos(6*t + phase)
        return a, r, (.29 + .84*sin(pi*t)**.72)*(1-.52*t), .53*sin(6*t + phase)
    _arms(b, 13, .087, .411, .066, axis)

    # Sample the fine fringe around the full circumference, leaving tiny gaps
    # at the eight sensory notches. Keep its tips within the bell diameter.
    for i in range(80):
        a = (i + .5)*tau/80 + pi/8
        x, y, z = contour(a, .489, -.002)
        length = .062 + .012*sin(1.82*i) + .006*cos(3*a)
        def fringe(t):
            u, v, _ = _polar(a, -.018*t*t, .012*t*sin(5*a + 2*t), 0)
            return x + u, y + v, z - length*t
        _filament(b, i//10, 2, .0046, fringe)


def nettle(b, _base):
    # Chrysaora pacifica. Six marginal lappets and five threads per octant.
    def contour(a, r, z):
        lip = (r/.25)**6
        fold = cos(8*a)
        if z < .020:
            z += lip*.007*cos(48*a)
        z += lip*(.011*fold + .006*sin(3*a))
        return _polar(a, r - .005*lip*fold, 0, z)

    _bell(b, .175, .076, (
        (12,.050,.174), (24,.132,.150), (24,.193,.122), (48,.237,.077),
        (48,.249,.033), (48,.248,.005), (96,.243,-.011), (48,.236,.001),
        (24,.220,.040), (24,.175,.073), (24,.105,.087), (12,.060,.079),
        (12,.025,.069)), contour)

    def axis(t, phase):
        a = 2.42*t + .115*sin(8*t + phase)
        r = .044 + .050*sin(pi*t) + .019*sin(12*t + phase)*t
        return a, r, (.31 + .78*sin(pi*t)**.58)*(1-.58*t), .65*sin(8*t + phase)
    _arms(b, 16, .084, 1.036, .066, axis)

    for i in range(8):
        for j in range(-2, 3):
            a = (i + .5)*pi/4 + j*tau/48
            x, y, z = contour(a, .243, -.004)
            phase = 2.4*i + .59*j
            length = 1.394 - .168*abs(j) + .153*sin(phase*1.7)
            def thread(t):
                radial = -.065*sin(2.77*t) + .030*t*sin(7*t + phase) - .063*t*t
                sway = .059*t*cos(5.4*t + phase) + .011*j*t
                u, v, _ = _polar(a, radial, sway, 0)
                return x + u + .036*t*t, y + v - .033*t*t, z - length*t
            _filament(b, i, 7 - abs(j), .0069 - .0008*abs(j), thread)


def mane(b, _base):
    # Cyanea capillata. Eight pairs of thick lappets, a deep central mass of
    # oral folds and subumbrellar U-shaped clusters of long trailing threads.
    def contour(a, r, z):
        lip = (r/.35)**5
        cleft = (.5 + .5*cos(8*a))**3
        r -= lip*(.030*cleft + .010*cos(16*a))
        z += lip*(.036*cleft + .015*cos(16*a) + .009*sin(3*a))
        return _polar(a, r, 0, z)

    _bell(b, .214, .061, (
        (16,.090,.210), (32,.200,.190), (32,.274,.144), (32,.315,.092),
        (64,.345,.052), (64,.352,.000), (64,.324,-.015), (32,.300,.017),
        (32,.259,.047), (16,.152,.072), (16,.080,.057), (16,.039,.044)), contour)

    def axis(t, phase):
        a = .62*t + .16*sin(6*t + phase)
        r = .065 + .088*sin(2.8*t) + .020*sin(11*t + phase)*t
        return a, r, (.34 + .78*sin(pi*t)**.52)*(1-.22*t), .39*sin(9*t + phase)
    _arms(b, 13, .069, .700, .096, axis)

    # Four shorter folded gonads alternate with the feeding arms.
    for i in range(4):
        a = pi/4 + i*pi/2
        path = [_polar(a, .116 + .044*sin(j*.56), .031*sin(2.31*j+i), .079 - j*.049)
                for j in range(6)]
        b.tube(path, [.021,.042,.055,.050,.036,.013], region=11, segs=4,
               widths=[.025,.026,.032,.029,.022,.008])

    # Each filament stands in for several of the hundreds of fine hairs.
    for i in range(8):
        for j in range(6):
            side = (j - 2.5)/2.5
            a = i*pi/4 + .168*side
            radius = .238 + .035*side*side
            x, y, z = contour(a, radius, .068)
            phase = i*1.67 + .76*j
            length = 1.613 - .46*abs(side) + .187*cos(phase*1.73)
            def hair(t):
                radial = .037*sin(4.7*t) + .071*t*sin(5.44*t + phase) - .067*t*t
                sway = t*(.091*sin(5.1*t + i + .12*j) + .052*side)
                u, v, _ = _polar(a, radial, sway, 0)
                return x + u + .087*t*t, y + v + .061*t*t, z - length*t
            _filament(b, i, 6 - int(abs(j-2.5)), .008 - .002*abs(side), hair)


SPECIALIZE = {"jellyfish": moon, "japanese_sea_nettle": nettle, "lion_mane_jelly": mane}
