"""Species geometry in Blender space (+Y nose, +Z dorsal).

All pieces go through the main builder's welding, anatomy UVs, rigging and
normalisation. Measurements here are proportions before normalisation.
"""
from math import sin, cos, pi, tau, sqrt, exp, copysign
from typing import NamedTuple

import pelagic_models
import reef_portraits


def mix(a, b, t):
    return a + (b - a) * t


def eye(b, centre, radius, direction):
    x, y, z = centre
    dx, dy, dz = direction
    r = radius
    b.oval(centre, (r, r, r), region=8, segs=9, rings=5)
    pupil = (x + 0.72*r*dx, y + 0.72*r*dy, z + 0.72*r*dz)
    b.oval(pupil, (0.55*r, 0.55*r, 0.55*r), region=9)


def blade(b, group, origin, end, width, bow=(0, 0, 0), region=None):
    """Curved, tapered appendage from a buried root to a rounded tip."""
    def surface(u, v):
        spread = (2*v-1) * (0.09 + sin(pi*u)**0.68)
        return tuple(mix(a, z, u) + spread*w + sin(u*pi)*k
                     for a, z, w, k in zip(origin, end, width, bow))
    b.grid(group, 9, 3, surface, region=region)


def tail(b, root, length, span, fork, horizontal=False, lower=1.0):
    def web(u, v):
        a = u*2-1
        radius = span * (lower if a < 0 else 1.0)
        e = abs(a)
        extension = length * (1 - fork*(1-e**1.4) - 0.07*e**10)
        y = root + 0.027 - v*(extension + 0.027)
        across = a * mix(0.014, radius, v**0.82)
        rib = 0.004 * sin(u*16*pi) * v
        return (across, y, rib) if horizontal else (rib, y, across)
    b.grid("fin_caudal", 21, 5, web)


class Fish(NamedTuple):
    width: float
    depth: float
    nose: float
    tail_span: float
    fork: float
    dorsal: tuple
    eye: float = 0.026
    shoulder: float = 0.35


# Dorsal fins are described by start, end and peak height.
FISH = {
    "garibaldi": Fish(.114, .266, .24, .185, .23, (.20, .89, .115), .033, .42),
    "california_sheephead": Fish(.143, .236, .42, .170, -.18, (.22, .86, .083), .028),
    "queen_angelfish": Fish(.103, .326, .21, .169, -.18, (.23, .89, .125), .031, .47),
    "french_angelfish": Fish(.118, .352, .20, .173, -.38, (.20, .92, .13), .033, .46),
    "atlantic_herring": Fish(.062, .131, .18, .155, .56, (.41, .62, .115), .026, .40),
    "bluefin_tuna": Fish(.119, .167, .15, .245, .72, (.27, .49, .128), .021),
    "blue_green_chromis": Fish(.083, .235, .21, .202, .49, (.22, .84, .085), .043, .39),
    "flying_fish": Fish(.075, .089, .38, .128, .54, (.62, .83, .084), .033),
    "grouper": Fish(.146, .212, .47, .147, -.34, (.20, .86, .095), .030),
    "lanternfish": Fish(.090, .134, .34, .127, .41, (.37, .59, .102), .056, .27),
    "mandarin_fish": Fish(.134, .152, .41, .158, -.55, (.22, .44, .224), .032, .29),
    "parrotfish": Fish(.131, .194, .37, .168, .14, (.24, .86, .084), .027),
    "red_seabream": Fish(.104, .236, .19, .213, .54, (.24, .87, .090), .037, .39),
    "humphead_wrasse": Fish(.150, .207, .33, .179, -.33, (.31, .88, .082), .030, .38),
    "mudskipper": Fish(.100, .101, .48, .081, -.42, (.20, .39, .126), .036, .23),
    "blue_tang": Fish(.087, .267, .24, .176, .07, (.17, .88, .092), .031, .42),
    "emperor_angelfish": Fish(.105, .302, .25, .161, -.25, (.20, .93, .139), .035, .44),
    "copperband_butterflyfish": Fish(.090, .325, .09, .131, -.13, (.22, .92, .152), .034, .46),
}


def reef_fish(b, _base):
    key = b.name
    f = FISH[key]

    def section(t):
        front = min(t/f.shoulder, 1)
        rear = max(0, (t-f.shoulder)/(1-f.shoulder))
        fullness = f.nose + (1-f.nose)*sin(front*pi/2)**0.84
        thickness = fullness * (0.12 + 0.88*cos(rear*pi/2)**1.35)
        z = -0.019 * sin(pi*t) - 0.15*f.depth * (1-front)**2
        top = f.depth*thickness
        if key == "humphead_wrasse":
            top += .094 * exp(-((t-.21)/.12)**2)
        return f.width*thickness, top, f.depth*thickness*.91, z

    b.loft([(0.5-i/20, *section(i/20)) for i in range(21)])
    tail(b, -.5, .19, f.tail_span, f.fork, lower=1.53 if key == "flying_fish" else 1)

    def median(start, end, height, upper=True, rays=19):
        def membrane(u, v):
            t = mix(start, end, u)
            _, up, down, z = section(t)
            peak = sin(pi*u)**.61
            if key in ("emperor_angelfish", "copperband_butterflyfish", "blue_tang",
                       "queen_angelfish", "french_angelfish"):
                peak *= .52 + .98*u*u
            else:
                peak *= 1.35 - .76*u
            rise = (up if upper else down) - .015 + v*(.021 + height*peak)
            return .004*sin(16*pi*u)*v, .5-t-.075*v*peak, z + (rise if upper else -rise)
        b.grid("fin_dorsal" if upper else "fin_anal", rays, 4, membrane)

    median(*f.dorsal)
    median(.42 if f.depth > .25 else .60, .87, .42*f.depth, False, 13)
    if key in ("mudskipper", "mandarin_fish", "bluefin_tuna", "lanternfish"):
        median(.47 if key in ("mudskipper", "mandarin_fish") else .64, .82,
               .029 if key == "lanternfish" else .076, rays=10)
    w, _, _, z = section(.27)
    e = .16 if key != "copperband_butterflyfish" else .22
    ex, etop, _, ez = section(e)
    for s, group in [(1, "fin_pectoral_l"), (-1, "fin_pectoral_r")]:
        if key == "mudskipper":
            eye(b, (s*.036, .39, .079), f.eye, (s*.64, .47, .58))
        else:
            eye(b, (s*ex*.86, .5-e, ez + etop*.48), f.eye, (s*.94, .31, .10))
        root = (s*w*.88, .23, z-.018)
        if key == "flying_fish":
            blade(b, group, root, (s*.563, -.318, .075), (.089*s, .121, .013),
                  (.049*s, .048, .022))
        elif key == "mudskipper":
            b.tube([root, (s*.149,.219,-.069), (s*.168,.179,-.132)],
                   [.043,.029,.025], group)
            blade(b, group, (s*.163,.194,-.119), (s*.231,.076,-.155), (.038*s,.015,.012))
        else:
            fan = key in ("grouper", "mandarin_fish")
            blade(b, group, root, (s*(w+(.16 if fan else .083)), -.017, z-.085),
                  (0,.009,.083 if fan else .041), (.022*s,0,0))
        if key == "blue_tang":
            b.oval((s*.019,-.393,0), (.008,.048,.012), region=11)
        if key == "lanternfish":
            for i in range(8):
                t = .24 + .081*i
                rx, _, bot, off = section(t)
                b.oval((s*rx*.77, .50-t, off-bot*.64), (.010,.012,.010), region=11, segs=6, rings=3)
    if key in ("mandarin_fish", "red_seabream", "grouper", "blue_green_chromis"):
        for i in range(7):
            t = f.dorsal[0] + i*.041
            _, up, _, off = section(t)
            h = .31 if key == "mandarin_fish" and i == 0 else .09+.029*sin(i*.62)
            b.tube([(0,.50-t,up+off-.024), (0,.45-t,up+off+h)],
                   [.009,.0015], "fin_dorsal", segs=5)
    if key in ("queen_angelfish", "french_angelfish"):
        for side in (-1, 1):
            blade(b, "fin_dorsal" if side > 0 else "fin_anal",
                  (0,-.133,side*.19), (0,-.68 if key == "queen_angelfish" else -.533,side*.23),
                  (0,.008,.064), (0,.01,side*.058))
    if key == "california_sheephead":
        b.oval((0,.468,-.098),(.076,.061,.042),region=11)
        for side in (-1,1):
            b.tube([(side*.026,.487,-.074),(side*.026,.53,-.02)], [.017,.004],region=11)
    if key == "bluefin_tuna":
        for i in range(6):
            t = .715 + i*.046
            _, up, down, off = section(t)
            for sign, level in [(1, up), (-1, -down)]:
                b.tube([(0,.50-t,level+off-.010*sign), (0,.46-t,level+off+.031*sign)],
                       [.014,.001], "fin_dorsal" if sign == 1 else "fin_anal", region=11, segs=5)
    if key == "copperband_butterflyfish":
        b.tube([(0,.438,-.032), (0,.536,-.057), (0,.647,-.071)],
               [.064,.033,.016], widths=[.047,.027,.014], segs=12)
        for s in [-1, 1]:
            b.oval((s*.003,-.298,.231), (.006,.042,.038), region=9)
    elif key in ("grouper", "humphead_wrasse", "parrotfish", "atlantic_herring"):
        broad = key != "atlantic_herring"
        b.oval((0,.485,-.046 if broad else -.024),
               (.072 if broad else .023,.056 if broad else .036,.026 if broad else .011), region=11)
        if key == "parrotfish":
            b.tube([(0,.456,.007),(0,.519,-.002),(0,.541,-.043)],
                   [.051,.037,.009], region=11, widths=[.064,.052,.032], segs=10)
        elif key == "humphead_wrasse":
            b.oval((0,.494,.004), (.072,.047,.029), region=11)


def sunfish(b, _base):
    # End the body in a scalloped clavus rather than a peduncle.
    b.loft([(.42,.023,.033,.037,-.06), (.39,.049,.118,.107,-.043),
            (.34,.078,.220,.137,-.010), (.25,.101,.255,.230,.010),
            (.12,.122,.285,.276,.009), (-.05,.126,.272,.272,0),
            (-.19,.107,.247,.251,0), (-.28,.085,.214,.208,0),
            (-.34,.034,.176,.172,0)], segs=28)
    for s, group in [(1, "fin_dorsal"), (-1, "fin_anal")]:
        blade(b, group, (0,-.175,.165*s), (0,-.277,.573*s), (.081,0,.018*s),
              (0,.032,0))
        eye(b, (s*.072,.309,.064), .032, (.91*s,.42,0))
        blade(b, "fin_pectoral_l" if s == 1 else "fin_pectoral_r",
              (s*.102,.144,.023), (s*.19,-.03,.026), (0,0,.046))
    def clavus(u, v):
        y = -.29 - v*(.071 + .048*sin(pi*u) + .009*cos(16*pi*u))
        return .004*sin(18*pi*u), y, (2*u-1)*(.18 + .014*v)
    b.grid("fin_caudal", 27, 4, clavus)
    b.oval((0,.419,-.057), (.029,.025,.026), region=11)


def flatfish(b, _base):
    # The pigmented side faces upwards, with both eyes above the same jaw.
    def width(t):
        return .032 + .211*sin(pi*t)**.78 * (1.29-.71*t)
    b.loft([(.5-i/20, width(i/20), .012+.22*width(i/20), .009+.105*width(i/20), 0)
            for i in range(21)], exponent=2.3)
    for s, group in [(1, "fin_dorsal"), (-1, "fin_anal")]:
        def fringe(u, v):
            t = .056 + .90*u
            w = width(t) - .015 + (.034 + .043*sin(pi*u))*v
            return s*w, .5-t-.025*v, .004*cos(40*pi*u)*v
        b.grid(group, 32, 4, fringe)
    eye(b, (-.044,.336,.037), .028, (-.18,.34,.92))
    eye(b, (.009,.39,.038), .026, (.12,.50,.87))
    tail(b,-.50,.145,.091,-.35,horizontal=True)
    blade(b, "fin_pectoral_l", (-.048,.232,.044), (-.13,.067,.078), (.035,0,.009))


def electric_ray(b, _base):
    b.oval((0,.12,0), (.345,.335,.065), segs=32, rings=14)
    b.tube([(0,.108,0), (0,-.06,0), (0,-.212,0), (0,-.318,0), (0,-.422,0)],
           [.073,.078,.056,.038,.024], widths=[.102,.128,.098,.057,.027], segs=14)
    for s in (-1, 1):
        eye(b, (.069*s,.326,.044), .022, (.18*s,.29,.93))
        b.oval((s*.072,.259,.057), (.021,.032,.009), region=11)
    for y in (-.193, -.323):
        blade(b, "fin_dorsal", (0,y,.018), (0,y-.072,.142+.11*y), (0,.041,.012))
    tail(b,-.416,.106,.091,-.18)


def reef_shark(b, base):
    base(b)
    def slender(group, region, x, y, z):
        if group == "fin_dorsal" and y > -.24:
            y -= .058
            z *= .83
        return x*(.85+.28*max(0, 7*y-2.23)), y, z*.80
    b.reshape(slender)
    for s in (-1, 1):
        b.tube([(s*.027,.447,-.022), (s*.029,.465,-.037), (s*.028,.469,-.050)],
               [.008,.006,.002], region=11)


def whale_shark(b, _base):
    """Rhincodon typus. Longitudinal distances are fractions of total length from snout."""
    # Closed lofts keep the fins independent of the trunk for the swim rig.
    def shell(group, rings, region=None, loop=False, uvs=None):
        n = len(rings[0])
        verts = [p for ring in rings for p in ring]
        faces = []
        for j in range(len(rings) if loop else len(rings)-1):
            a, c = j*n, (j+1)*n % len(verts)
            for i in range(n):
                k = (i+1) % n
                faces.append((a+i, a+k, c+k, c+i))
        if not loop:
            faces.extend((tuple(reversed(range(n))), tuple(range(len(verts)-n, len(verts)))))
        b.add(group, verts, faces, region=region, uvs=uvs)

    # Distance, half beam, dorsal/ventral depths, centre height, section power,
    # lateral keel and upper ridge relief. The two high ridges fade on the peduncle.
    profile = [
        (.003,.080,.013,.017,-.012,.77,0,0),
        (.011,.089,.021,.025,-.011,.73,0,0),
        (.033,.097,.030,.034,-.010,.72,0,0),
        (.063,.101,.040,.042,-.008,.74,0,0),
        (.107,.104,.052,.052,-.005,.79,0,0),
        (.164,.102,.064,.062,-.002,.86,0,0),
        (.280,.096,.082,.074, .001,.96,.001,.001),
        (.346,.089,.087,.076, .003,1.0,.006,.005),
        (.422,.078,.084,.071, .006,1.0,.006,.005),
        (.502,.065,.073,.061, .007,1.0,.006,.005),
        (.575,.051,.061,.046, .006,1.0,.006,.004),
        (.645,.039,.046,.033, .004,1.0,.006,.003),
        (.705,.028,.034,.024, .002,1.0,.007,.002),
        (.771,.019,.023,.017, .001,1.0,.009,.001),
        (.829,.016,.014,.014, .000,.94,.010,0),
        (.861,.010,.018,.011, .003,.98,.003,0),
        (.881,.005,.012,.006, .009,1.0,0,0)]
    # Paired samples across each crest preserve relief under smooth shading.
    quadrant = [0, 12, 16, 28, 38, 42, 54, 64, 68, 79, 90]
    angles = quadrant + [180-a for a in reversed(quadrant[:-1])] + list(range(195,360,15))

    def section(d, width, top, belly, z, power, keel, ridge):
        ring = []
        for angle in angles:
            # Three crests per flank grow out of the skin, preserving its UV pattern.
            k = min(angle, 180-angle)
            a = pi*angle/180
            lift = keel if k in (12, 16) else ridge if k in (38, 42, 64, 68) else 0
            x = (width+lift)*copysign(abs(cos(a))**power, cos(a))
            h = (top+lift if angle < 180 else belly)*copysign(abs(sin(a))**power, sin(a))
            setback = max(0, 1-d/.060)*(.012*(x/width)**4 + .004*max(0, -sin(a)))
            ring.append((x, .5-d-setback, z+h-.25*setback))
        return ring

    skin = [section(*row) for row in profile]
    # Fold the nose inwards around the oral opening. A separate dark palate
    # intersects the recessed walls, keeping UV2 region boundaries unambiguous.
    throat = section(.040,.064,.010,.014,-.012,.80,0,0)
    shell("body", [throat] + skin)
    shell("body", [section(.010,.081,.015,.018,-.012,.77,0,0),
                   section(.036,.070,.011,.015,-.012,.80,0,0)], region=9)
    lip = []
    for i, (x, y, z) in enumerate(skin[0]):
        a = pi*angles[i]/180
        nx, nz = .19*cos(a), sin(a)
        scale = .0026/sqrt(nx*nx+nz*nz)
        lip.append([(x+scale*nx*cos(v), y+.0028*sin(v), z+scale*nz*cos(v))
                    for v in (tau*j/5 for j in range(5))])
    shell("body", lip, region=11, loop=True)

    # Independent leading and trailing edges, rounded nose and fine trailing edge.
    # Paired fins use a lateral span and a height at each station.
    def foil(group, stations, side=0):
        chord = [(0,0),(.12,.78),(.36,1),(.72,.5),(1,0),(.72,-.5),(.36,-1),(.12,-.78)]
        rings = []
        for span, front, rear, thickness, *height in stations:
            ring = []
            for u, v in chord:
                y = .5-mix(front, rear, u)
                t = v*thickness
                ring.append((side*span, y, height[0]+t) if side else (t, y, span))
            rings.append(ring)
        shell(group, rings)

    for side, group in ((1,"fin_pectoral_l"),(-1,"fin_pectoral_r")):
        eye(b, (side*.098,.442,-.004), .0055, (side*.97,.23,0))
        b.oval((side*.084,.483,-.007), (.003,.003,.002), region=9, segs=6, rings=3)

        # Five bowed branchial slits. Follow the actual shoulder facets so that
        # the tapering ends sink gently into the skin, above the pectoral root.
        for d in (.189,.207,.224,.241,.260):
            rows, uvs = [], []
            for k in range(-3, 4):
                angle = angles[k] - (360 if k < 0 else 0)
                f = sin(pi*(angle+45)/73)
                t = (d+.006*f-.164)/(.280-.164)
                x, y, z = [mix(a,c,t) for a,c in zip(skin[5][k], skin[6][k])]
                w = .00045+.0020*f
                rows.append([(side*(x+delta),y+v*w,z) for delta,v in
                             [(-.002,0), (.0003+.0013*f,1), (.0002+.0004*f,-1)]])
                # Explicit flank UVs keep the little slits out of the eye landmark search.
                v = .70*(90-angle)/360
                uvs.extend([((.5-p[1])/.881, v if side > 0 else .70-v) for p in rows[-1]])
            shell("body", rows, region=9, uvs=uvs)

        foil(group, [
            (.064,.206,.307,.016,-.039), (.086,.219,.318,.014,-.043),
            (.117,.241,.317,.011,-.047), (.155,.267,.328,.008,-.054),
            (.194,.303,.350,.006,-.063), (.221,.340,.371,.004,-.067),
            (.231,.369,.374,.001,-.067)], side)
        foil("fin_pelvic", [
            (.015,.516,.593,.010,-.041), (.036,.528,.599,.008,-.048),
            (.056,.551,.598,.005,-.056), (.073,.587,.593,.001,-.062)], side)

    foil("fin_dorsal", [
        (.058,.402,.548,.016), (.073,.420,.567,.013), (.097,.448,.536,.011),
        (.124,.474,.530,.008), (.156,.506,.537,.005), (.171,.531,.537,.001)])
    foil("fin_dorsal", [
        (.026,.642,.711,.008), (.039,.652,.724,.006),
        (.061,.678,.709,.004), (.080,.706,.710,.001)])
    foil("fin_anal", [
        (-.015,.663,.739,.008), (-.029,.673,.737,.006),
        (-.043,.687,.721,.004), (-.062,.712,.716,.001)])
    # Adult semi-lunate caudal fin. The longer upper lobe has no terminal notch.
    foil("fin_caudal", [
        (-.133,.941,.946,.001), (-.120,.919,.945,.003), (-.084,.887,.930,.006),
        (-.043,.862,.918,.009), (-.019,.841,.914,.011), (-.006,.811,.914,.014),
        ( .013,.812,.920,.015), ( .033,.847,.930,.013), ( .070,.883,.950,.010),
        ( .115,.922,.972,.007), ( .155,.961,.992,.004), ( .178,.995,1.0,.001)])


def cetacean(b, _base):
    sperm = b.name == "sperm_whale"
    # A bluff forehead and underslung jaw versus a rounded, downturned muzzle.
    head = ([(.50,.079,.117,.070,.038), (.48,.107,.144,.094,.033),
             (.37,.115,.155,.101,.020), (.25,.117,.153,.113,.014),
             (.17,.108,.142,.116,.012)] if sperm else
            [(.49,.041,.033,.040,-.061), (.46,.064,.077,.064,-.043),
             (.42,.086,.089,.078,-.014), (.34,.101,.109,.099,.002),
             (.255,.110,.113,.111,.003)])
    profile = head + [(.08,.136,.137,.127,0), (-.06,.137,.132,.118,0),
                      (-.17,.111,.112,.102,0), (-.30,.084,.091,.071,0),
                      (-.395,.049,.054,.053,0), (-.485,.019,.022,.027,0)]
    b.loft(profile, segs=28, exponent=2.68 if sperm else 2.05)
    tail(b,-.48,.138,.19 if sperm else .16,.29,horizontal=True)
    for s, group in [(1,"fin_pectoral_l"),(-1,"fin_pectoral_r")]:
        eye(b, (s*.114,.211,-.043) if sperm else (s*.089,.403,.013),
            .013 if sperm else .015, (s*.95,.22,.15))
        blade(b,group,(s*.093,.133 if sperm else .215,-.054),
              (s*.188,-.018,-.109 if sperm else -.168), (.011*s,.040,-.035))
    if sperm:
        b.tube([(0,.223,-.084),(0,.357,-.104),(0,.488,-.098)],
               [.037,.025,.016],widths=[.066,.054,.030],segs=12)
        for k in range(6):
            b.oval((0,-.184-.041*k,.101-.012*k),
                   (.023, .052-.005*k, .044/(k+1)**.68),region=11)
        b.oval((.036,.444,.173),(.014,.024,.005),region=9)
    else:
        b.oval((0,.468,-.085),(.076,.082,.061),segs=14,rings=7)
        for s in (-1,1):
            b.oval((s*.027,.478,-.013),(.007,.013,.006),region=9)
            for i in range(6):
                x = s*(.013+.009*i)
                b.tube([(x,.504,-.090),(x*1.38,.525,-.153)], [.003,.0008],region=11,segs=4)


def sea_lion(b, base):
    base(b)
    def neck(group, region, x, y, z):
        if group.startswith("fin_pectoral"):
            x += copysign(max(0,abs(x)-.09)*.61,x)
            z *= 1.19
        return x, y, z + .119*max(0,(y-.17)/.31)**1.7
    b.reshape(neck)
    b.oval((0,.423,.112),(.065,.079,.069),segs=14,rings=7)
    for s in (-1,1):
        b.tube([(s*.057,.356,.089),(s*.083,.338,.135),(s*.079,.313,.132)],
               [.018,.012,.004],region=11)
        b.oval((s*.024,.493,.103),(.031,.052,.029))
    b.oval((0,.538,.122),(.024,.014,.018),region=9)


def sea_dragon(b, base):
    base(b)
    # Leaf lobes on the nape, back and curved tail.
    for i, (y,z) in enumerate([(-.032,.364),(-.064,.275),(-.066,.179),
                               (-.059,.069),(-.018,-.085),(.093,-.221),(.236,-.222)]):
        for s in (-1,1):
            l = .103+.034*sin(2.3*i+s)
            dy = -.124 if i < 5 else .081
            dz = .12 if i < 3 else -.095
            path = [(s*.009,y,z),(s*.054,y+.29*dy,z+.25*dz),
                    (s*l,y+.74*dy,z+.75*dz),(s*l*1.1,y+dy,z+dz)]
            b.tube(path,[.005,.011,.031,.002],"blades",segs=5,widths=[.004,.006,.008,.002])
    b.reshape(lambda g,r,x,y,z: (x, y - .32*z, z + .17*y))


def slug(b, _base):
    b.oval((0,0,0),(.184,.425,.086),segs=24,rings=12)
    def skirt(u, v):
        a = tau*u
        fold = sin(9*a + 3*v)
        r = .67 + (.36 + .08*fold)*v
        return (.265*r*cos(a), .45*r*sin(a),
                .014+.021*cos(a*3)+v*(.060*fold+.023*sin(17*a)))
    b.grid("blades", 52, 6, skirt, closed=True, region=11)
    for i, s in enumerate([-1,1]):
        b.tube([(s*.049,.284,.018),(s*.060,.327,.098),(s*.072,.322,.157)],
               [.021,.016,.023], "tentacle_%02d" % i, segs=9, region=12)
        eye(b,(s*.054,.361,.036),.011,(s*.55,.84,0))
    for i in range(6):
        a = tau*i/6
        b.tube([(0,-.244,.042),(.059*cos(a),-.24+.07*sin(a),.136),
                (.091*cos(a),-.25+.092*sin(a),.168)],
               [.018,.024,.004],"tentacle_%02d" % (i+2),segs=7,region=12)


def jelly(b, _base):
    box = b.name == "box_jellyfish"
    def dome(u, v):
        a = tau*u
        if box:
            r = .184*sin(pi*v*.5)**.45
            return (r*copysign(abs(cos(a))**.42,cos(a)),
                    r*copysign(abs(sin(a))**.42,sin(a)), .357*(1-v**1.76))
        r = .405*sin(pi*v*.50)*(1+.04*sin(8*a)*v)
        return r*cos(a), r*sin(a), .193*cos(pi*v*.50) + .028*cos(16*a)*v**5
    b.grid("body", 32 if box else 44, 7, dome, closed=True)
    arms = 16 if box else 24
    for i in range(arms):
        a = (i//4+.5)*pi/2 if box else tau*round(i*44/arms)/44
        x,y,z = dome(a/tau,1)
        length = (.98 if box else .775) + .16*sin(i*1.76)
        path = []
        for k in range(7):
            t = k/6
            r = .11*sin(t*5+i)*t
            offset = (.011+.055*t)*(i%4-1.5) if box else .025*sin(13*t+i)*min(1,5*t)
            path.append((x+r*cos(a)-offset*sin(a),y+r*sin(a)+offset*cos(a),z+.001-t*length))
        b.tube(path,[.009,.007,.006,.0055,.005,.004,.0018],"tentacle_%02d" % i,segs=4)
        if not box and i%3 == 0:
            def frill(u,v):
                w = (.032+.028*sin(u*26))*(v*2-1)
                d = .162+.047*sin(9*u+i)
                return d*cos(a)-w*sin(a), d*sin(a)+w*cos(a), .186-.710*u
            b.grid("tentacle_%02d" % i, 9, 2, frill)


def blue_octopus(b, base):
    base(b)
    def mantle(group, region, x, y, z):
        if group.startswith("tentacle"):
            return x*.84, .16 + (y-.16)*.86, z + .022*sin(18*x)*abs(y-.16)
        return x, y, z*.93
    b.reshape(mantle)


def squid(b, base):
    base(b)
    cuttle = b.name == "cuttlefish"
    def mantle(group, region, x, y, z):
        if cuttle:
            if group.startswith("fin_pectoral"):
                z += .027*sin(y*51)*max(0,abs(x)-.056)*8
                y = .163 + (y-.135)*.78
            if y > .42:
                y = .42 + (y-.42)*.38
            return 1.37*x, y, z*.86
        if group.startswith("fin_pectoral"):
            t = max(0, (.135-y)/.738)
            band = abs(x) - (.140-.10*t**.8)*.9*.98
            x = copysign(.10*(1-t)+.014+band*2.5,x)
            y = -.121-.304*t
        if y > .43:
            y = .43 + 1.51*(y-.43)
        if region in (8,9):
            x = copysign(.124+1.6*(abs(x)-.128),x)
            y = .345 + (y-.345)*1.6
            z = .035 + (z-.035)*1.6
        return x,y,z
    b.reshape(mantle)
    if not cuttle:
        for s in [-1,1]:
            for j in range(6):
                t = .88 + j*.023
                r = .055 + .05*t + .03*t**3
                y = .43 + 1.51*(.86*t-.08*t*t-.01)
                b.oval((s*(cos(.45)*r-.009),y,-sin(.45)*r-.018),
                       (.010,.012,.010),region=11,segs=6,rings=3)


def crustacean(b, base):
    base(b)
    krill = b.name == "antarctic_krill"
    mantis = b.name == "mantis_shrimp"
    def remodel(group, region, x, y, z):
        if group.startswith("tentacle"):
            scale = .54 if mantis else 1.18 if krill else 2.83
            y = .385+(y-.385)*scale
            x *= .64 if mantis else 1.1
        if group.startswith("limb"):
            x += copysign(max(0, -z-.03)*(.33 if krill else .61), x)
            z *= .63 if krill else .85
        if group == "fin_caudal":
            x *= 1.14 if krill else 1.93
        if y < 0 and krill:
            z -= .94*y*y
        return x, y, z
    b.reshape(remodel)
    for s in (-1,1):
        if krill:
            for i in range(8):
                y = .25-.04*i
                b.tube([(s*.041,y,-.043),(s*.071,y-.032,-.113),(s*.058,y-.075,-.181)],
                       [.008,.006,.0018],"limb_%02d" % (i+8),segs=4)
        elif mantis:
            b.tube([(s*.052,.253,-.032),(s*.116,.282,-.111),(s*.132,.424,-.097),
                    (s*.112,.393,-.014)], [.034,.039,.024,.046],"limb_09",segs=9)
            b.oval((s*.115,.389,-.018),(.055,.046,.054),"limb_09",region=11)
            b.oval((s*.061,.456,.137),(.049,.025,.029),region=8)
            b.oval((s*.067,.477,.147),(.036,.016,.016),region=9)
        else:
            for i in range(6):
                y = .32-.061*i
                b.tube([(s*.052,y,.044),(s*.092,y+.029,.113)],
                       [.017,.001],region=11,segs=5)
            b.tube([(s*.021,.369,.023),(s*.092,.695,.134),(s*.175,.916,.132),
                    (s*.208,1.075,.105)], [.025,.014,.008,.002],"tentacle_03",segs=6)
    for k in range(5):
        t = k/4
        y = -.045-.287*t
        z = -.007-.008*t-(.94*y*y if krill else 0)
        b.oval((0,y,z),(.083-.037*t,.045,.082-.035*t),region=10, segs=10,rings=4)



def lined_seahorse(b, base):
    base(b)
    def arch(group, region, x, y, z):
        if z > .31:
            y -= max(0, y-.074)*.32
        elif z < -.03:
            y *= .84
        if region in (8,9):
            x += copysign(.006,x)
        return x*1.12, y, z
    b.reshape(arch)
    for side in (-1,1):
        for j in range(2):
            path = []
            for k in range(8):
                t = k/7
                path.append((side*(.03+.012*t),-.021-.035*t+.017*j,.338-.18*t))
            b.tube(path, [.005]*8, region=11, segs=4)


def pipefish(b, _base):
    sections = [(.50,.012,.012,.009,.018), (.407,.009,.010,.007,.017),
                (.362,.024,.031,.020,.022), (.316,.028,.036,.022,.019)]
    for i in range(18):
        t = i/17
        w = .028 + .012*sin(t*pi*1.4) - .008*t
        sections.append((.29-.79*t,w,.89*w,1.14*w,.019-.025*sin(pi*t)))
    b.loft(sections, segs=14)
    tail(b,-.5,.085,.049,-.47)
    for s in (-1,1):
        eye(b, (s*.021,.36,.034),.013,(s,0,0))
        blade(b, "fin_pectoral_l" if s > 0 else "fin_pectoral_r",
              (s*.023,.29,.025), (s*.051,.216,.016), (0,.002,.027))
    blade(b,"fin_dorsal",(0,.03,.019),(0,-.113,.069),(0,.069,.002))


def southern_ray(b, base):
    base(b)
    def diamond(group, region, x, y, z):
        wing = min(1, (abs(x)/.36)**1.8)
        x *= 1.03 + wing*.45
        y -= wing*.115 + .48*max(0,-.37-y)
        return x, y, z + .029*wing
    b.reshape(diamond)
    for side in (-1,1):
        blade(b,"fin_pelvic",(side*.05,-.237,0),(side*.135,-.387,-.004),
              (side*.055,.024,.004))


def conch(b, _base):
    # Overlapping whorls spiral around the long axis toward the aperture.
    path, radii = [], []
    for i in range(65):
        t = i/64
        a = 7*pi*t
        r = .012+.154*t**1.8
        path.append((r*cos(a),-.44+.59*t,.045+r*sin(a)))
        radii.append(.012+.181*t**2)
    b.tube(path, radii, segs=10)
    b.oval((0,.074,.008),(.255,.29,.204),segs=16,rings=9)
    b.oval((0,.169,-.155),(.149,.284,.058),segs=13,rings=6)
    def lip(u,v):
        a = mix(-1.4,1.48,u)
        return .066+(.095+.30*v)*cos(a),.08+(.2+.153*v)*sin(a),-.055-.115*v+.025*cos(9*a)*v
    b.grid("body",25,6,lip,region=11)
    for i in range(9):
        a = tau*i/9
        b.tube([(.145*cos(a),-.017,.025+.14*sin(a)),
                (.326*cos(a),-.145,.03+.304*sin(a))],[.065,.004],segs=7)
    for side in (-1,1):
        end = (side*.124,.434,.038)
        b.tube([(side*.041,.303,-.145),end], [.037,.017],
               "tentacle_%02d" % (0 if side < 0 else 1))
        eye(b,end,.027,(.4*side,.86,.3))


def ochre(b, _base):
    b.oval((0,0,0),(.177,.177,.079),segs=17,rings=8)
    for i in range(5):
        a = tau*i/5
        path, radii = [], []
        for k in range(10):
            t = k/9
            r = .067 + (.36+.027*cos(i*2))*t
            th = a + .18*t*t*sin(7*i+1)
            p = (r*cos(th),r*sin(th),-.02*t+.012*sin(pi*t))
            path.append(p)
            radii.append(.075-.065*t)
            if 1 <= k <= 7:
                b.oval((p[0],p[1],p[2]+radii[-1]*.95),(.013,.013,.011),region=11,segs=5,rings=3)
        b.tube(path,radii,"limb_%02d" % i, widths=[r*1.55 for r in radii],segs=11)


def purple_urchin(b, _base):
    b.oval((0,0,0),(.26,.26,.19),segs=22,rings=10)
    for i in range(122):
        h = 1 - 1.79*(i+.5)/122
        a = 2.399963*i
        r = sqrt(1-h*h)
        d = (cos(a)*r, sin(a)*r, .73*h)
        length = .382 + .037*cos(i*2)
        b.tube([tuple(k*v for v in d) for k in (.247,length)],
               [.027,.005], "limb_%02d" % (i%22), segs=5)


def sponge(b, _base):
    # A continuous wall folds over the rim and back down the inner cavity.
    barrel = b.name == "giant_barrel_sponge"
    count = 1 if barrel else 6
    for i in range(count):
        a = tau*i/5
        reach = 0 if barrel or i == 5 else .23
        height = .85 if barrel else .73+.213*cos(i*2.34)
        radius = .39 if barrel else .092
        def wall(u,v):
            theta = tau*u
            t = 1-abs(2*v-1)
            outer = v <= .5
            wave = .029*sin(5*theta+i)+.015*cos(theta*9)
            z = height*t*(1+wave*t)
            ridge = .072*sin(theta*17+.6*sin(7*t)) if barrel else .036*sin(6*theta)
            w = .78+.27*sin(t*pi) if barrel else .91+.09*sin(4*t+i)
            r = radius*(w+ridge+.019*sin(theta*8+t*23))
            if not outer:
                r *= .79*min(1,t*2)
            shift = reach*(.51+.72*t)
            return shift*cos(a)+r*cos(theta),shift*sin(a)+r*sin(theta),z
        b.grid("body", 56 if barrel else 12, 13 if barrel else 9, wall, closed=True)
    if not barrel:
        b.oval((0,0,.04),(.212,.212,.064),segs=15,rings=7)


def magnificent_anemone(b, _base):
    # Fluted column and broad oral disc, with a clear mouth at the centre.
    def column(u, v):
        a = tau*u
        r = .217 + .139*v**3 + .038*cos(4*a+v)*v**2
        return (r*cos(a), r*sin(a), .26*v+.036*sin(4*a)*v)
    b.grid("body", 24, 5, column, True)
    def disk(u, v):
        a = tau*u
        r = .03 + v*(.326 + .038*cos(4*a+1))
        return (r*cos(a), r*sin(a), .21+.05*v+.036*sin(4*a)*v)
    b.grid("body", 24, 4, disk, True)
    b.oval((0,0,.218), (.043,.029,.013),region=11)
    for i in range(66):
        a = i*2.399963
        r = .052+.266*sqrt(i/66)
        x, y = r*cos(a),r*sin(a)
        z = .21+(.05+.036*sin(4*a))*r/.35
        height = .125+.034*sin(11*a)+.027*r
        points = []
        for t in (0,.34,.71,1):
            arc = .023*sin(4.6*t+3*a)*t
            points.append((x*(1+.23*t)+arc+.022*t*t,
                           y*(1+.21*t)+.021*sin(3.9*t+7*a)*t,
                           z-.018+(height+.018)*t))
        b.tube(points, [.016,.019,.015,.010],
               "tentacle_%02d" % (i%24), segs=4)


SPECIALIZE = {
    "magnificent_anemone": magnificent_anemone,
    "lined_seahorse": lined_seahorse,
    "gulf_pipefish": pipefish,
    "southern_stingray": southern_ray,
    "queen_conch": conch,
    "ochre_sea_star": ochre,
    "purple_sea_urchin": purple_urchin,
    "giant_barrel_sponge": sponge,
    "yellow_tube_sponge": sponge,
    **dict.fromkeys(FISH, reef_fish),
    **reef_portraits.SPECIALIZE,
    "ocean_sunfish": sunfish,
    "flounder": flatfish,
    "electric_ray": electric_ray,
    "whitetip_reef_shark": reef_shark,
    "whale_shark": whale_shark,
    "california_sea_lion": sea_lion,
    "sperm_whale": cetacean,
    "dugong": cetacean,
    **dict.fromkeys(("dolphin", "orca", "whale", "humpback_whale"), pelagic_models.cetacean),
    **dict.fromkeys(("sea_turtle", "hawksbill_turtle", "leatherback_turtle"), pelagic_models.turtle),
    "manta_ray": pelagic_models.manta,
    "leafy_seadragon": sea_dragon,
    "spanish_dancer": slug,
    "box_jellyfish": jelly,
    "lion_mane_jelly": jelly,
    "blue_ringed_octopus": blue_octopus,
    "cuttlefish": squid,
    "giant_squid": squid,
    "antarctic_krill": crustacean,
    "mantis_shrimp": crustacean,
    "spiny_lobster": crustacean,
}
