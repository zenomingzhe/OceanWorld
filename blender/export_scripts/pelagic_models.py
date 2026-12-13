"""Close-range models for eight named species. Blender coordinates, +Y forward.
Reference photographs and anatomy: NOAA Fisheries species profiles.
Keeps the generic atlas body plans independent of these eight silhouettes.
"""
from math import sin, cos, pi, tau, sqrt, exp


def _solid(b, group, rings, region=None):
    """Bridge closed, equal-size sections. Discs of the same part stay welded."""
    n = len(rings[0])
    vertices = [p for ring in rings for p in ring]
    faces = []
    for j in range(len(rings)-1):
        for i in range(n):
            a, c = j*n+i, j*n+(i+1) % n
            faces.append((a, c, c+n, a+n))
    for start in (0, len(vertices)-n):
        faces.append(tuple(range(start, start+n)))
    b.add(group, vertices, faces, region=region)


def _foil(b, group, side, stations, sections=8, tilt=0):
    """Cambered cross-sections from embedded root out to the wingtip.
    Each row is (span, leading edge, trailing edge, height, half thickness).
    """
    rings = []
    for x, front, back, z, thickness in stations:
        ring = []
        for i in range(sections):
            angle = tau * i/sections
            c = cos(angle)
            y = (front+back)*.5 + (front-back)*.5*c
            h = thickness * (sin(angle)*(1+.37*c) + .24*(1-c*c))
            ring.append((side*x, y, z+h+(front-back)*.5*c*tilt))
        rings.append(ring)
    _solid(b, group, rings)


def _eye(b, s, x, y, z, r):
    b.oval((s*x,y,z), (r*.86,r*1.16,r), region=8, segs=8, rings=4)
    b.oval((s*(x+r*.68),y+r*.15,z+r*.05), (r*.42,r*.77,r*.68),
           region=9, segs=8, rings=4)


def _dorsal(b, stations):
    # Each slice records elevation, leading/trailing Y and half-thickness.
    rings = []
    for z, front, back, radius in stations:
        rings.append([(radius*sin(a)*(1+.35*cos(a)),
                       .5*(front+back+(front-back)*cos(a)),z)
                      for a in (i*tau/8 for i in range(8))])
    _solid(b, "fin_dorsal", rings)


# Longitudinal sections indexed by distance from the tip of the nose:
# station, half width, dorsal and ventral radii, and centreline offset.
_BOTTLENOSE = [
    (.000,.012,.009,.009,-.026), (.012,.023,.017,.015,-.026),
    (.045,.028,.019,.021,-.024), (.079,.036,.022,.029,-.019),
    (.091,.043,.033,.035,-.013), (.100,.051,.054,.041,-.009),
    (.117,.059,.073,.052,-.004), (.145,.067,.084,.061,.000),
    (.185,.075,.092,.072,.002), (.242,.081,.098,.085,.002),
]
_KILLER = [
    (.000,.026,.018,.016,-.015), (.011,.045,.032,.034,-.011),
    (.032,.060,.062,.048,-.004), (.060,.071,.079,.058,.003),
    (.096,.081,.091,.070,.007), (.134,.086,.100,.084,.010),
    (.186,.092,.108,.096,.009), (.242,.095,.116,.108,.008),
]
_RORQUAL = [
    (.000,.024,.010,.014,.012), (.010,.043,.017,.024,.011),
    (.040,.060,.026,.040,.011), (.081,.068,.034,.056,.010),
    (.126,.074,.045,.068,.009), (.164,.078,.065,.076,.007),
    (.204,.081,.081,.085,.004), (.257,.084,.096,.092,.001),
]


def _cetacean_body(b, profile, baleen):
    # Subdivide the underside more finely to carry real folds in the surface.
    # They fade into a smooth peduncle instead of floating strips on the belly.
    angles = [i*tau/24 for i in range(24)]
    if baleen:
        # Two shoulders and seven pleats. A three-sample asymmetric section keeps
        # troughs distinct after the neighbouring face normals are averaged.
        angles = [i*pi/14 for i in range(14)]
        angles += [pi] + [pi*1.5+i*.092 for i in range(-10,11)]
    rings = []
    for t, width, top, bottom, z in profile:
        ring = []
        for i, a in enumerate(angles):
            depth = top if a < pi else bottom
            if baleen and 16 <= i <= 34 and i % 3 == 1:
                depth *= 1 - .078 * sin(pi * min(1, t/.52))**.62
            ring.append((cos(a)*width, .5-t, z+sin(a)*depth))
        rings.append(ring)
    rings.insert(0,[(x*.40,y+.008,profile[0][4]+(z-profile[0][4])*.45) for x,y,z in rings[0]])
    _solid(b, "body", rings)


def _rorqual_head(b, profile, humpback):
    # Paired blowholes. The small tubercles are set into the rostrum itself.
    for side in (-1, 1):
        t, _, up, _, z = profile[6]
        b.oval((side*.008, .5-t, z+up-.001), (.004,.010,.0026), region=9, segs=6, rings=3)
        if humpback:
            for j, row in enumerate(profile[1:7]):
                t, width, top, _, z = row
                a = .45 if j % 2 else .83
                b.oval((side*width*cos(a), .5-t, z+top*sin(a)),
                       (.006,.007,.006), segs=5, rings=3)
    if not humpback:
        b.tube([(0, .5-t, z+up-.001) for t, _, up, _, z in profile[:7]],
               [.002,.003,.003,.004,.005,.006,.002], segs=5)


def _flukes(b, side, span, serrated):
    # Swept tips, subtle dihedral and a deep medial notch separate the lobes.
    stations = []
    steps = 13 if serrated else 10
    for j in range(steps+1):
        u = j/steps
        front = -.365 - .129*u**1.64
        back = -.458 - .042*(1-exp(-u*13)) + .021*sin(u*pi)**2
        if serrated and 0 < j < steps and j % 2:
            back += .006
        stations.append((-.002+span*u,front,back,-.009+.027*u**2,
                         .014*(1-u**1.4)+.001))
    _foil(b,"fin_caudal",side,stations)


def cetacean(b, _base):
    killer, hump = b.name == "orca", b.name == "humpback_whale"
    baleen = b.name in ("whale","humpback_whale")
    head = _RORQUAL if baleen else (_KILLER if killer else _BOTTLENOSE)
    body = [
        (.325,.084,.107,.094,.000), (.415,.082,.112,.093,-.002),
        (.503,.076,.107,.084,-.004), (.591,.065,.093,.068,-.005),
        (.679,.052,.076,.057,-.007), (.747,.041,.060,.047,-.010),
        (.813,.033,.047,.038,-.011), (.865,.025,.038,.030,-.010),
        (.906,.018,.027,.024,-.008), (.936,.011,.016,.012,-.008),
    ]
    girth = 1.12 if killer else (1.09 if hump else (1 if baleen else .95))
    profile = head + [(t,w*girth,up*girth,down*girth,z+(.018*exp(-((t-.65)/.09)**2) if hump else 0))
                      for t,w,up,down,z in body]
    _cetacean_body(b, profile, baleen)
    for side, group in [(1,"fin_pectoral_l"),(-1,"fin_pectoral_r")]:
        # The corners of the jaws turn up slightly in the bottlenose dolphin.
        line = []
        end = 7 if baleen else (6 if killer else 8)
        for t,w,up,down,z in profile[:end]:
            h = (-.19+.15*exp(-((t-.128)/.050)**2)) if not (baleen or killer) else -.22
            line.append((side*w*sqrt(1-h*h), .5-t, z+(up if h>0 else down)*h))
        lip = profile[0][4] - profile[0][3]*.19
        line[:0] = [(.0003*side,.5084,lip), (side*.37*profile[0][1],.508,lip)]
        # Keep the segments below the eye-patch size used by the UV exporter.
        for i in range(0,len(line)-1,3):
            segment = line[i:i+4]
            b.tube(segment,[.0019]*len(segment),region=9,segs=4)
        t,w,up,_,z = profile[end-1]
        _eye(b,side,w*.988,.5-t,z+up*(.13 if baleen or killer else .18),
             .006 if baleen else (.009 if killer else .010))
        _flukes(b,side,.191 if hump else (.147 if baleen else .163),hump)
        if baleen:
            length = .249 if hump else .159
            wing = []
            for j in range(14):
                u = j/13
                y = .197-.191*u if hump else .20-.092*u
                width = (.034+.011*sin(pi*u))*(1-u**2.75)**.65 + .002
                rise = .009 if hump and j%2 and 0 < j < 13 else 0
                wing.append((.071+length*u,y+width+rise,y-width,
                             -.033 - (.192 if hump else .116)*u**.78, .014*(1-u)+.001))
            _foil(b,group,side,wing,tilt=-.19)
        else:
            wing = []
            for j in range(10):
                u = j/9
                width = (.039 if killer else .029)*(1+.69*sin(pi*u))*(1-u**1.8)**(.37 if killer else .72)+.002
                y = .247 - (.115 if killer else .139)*u
                wing.append((.070+.126*u, y+width,y-width,-.038-.106*u**.74,.016*(1-u)+.002))
            _foil(b,group,side,wing,tilt=-.25)
    if baleen:
        _rorqual_head(b, profile, hump)
        base = .080 if hump else .051
        y = -.196 if hump else -.245
        _dorsal(b, [(base+dz, y+front, y+back, r) for dz,front,back,r in [
            (-.026,.068,-.050,.015),(.000,.033,-.037,.012),
            (.012,.013,-.020,.007),(.026,-.006,-.018,.004),(.032,-.018,-.021,.001)]])
    else:
        t,_,up,_,z = profile[6 if killer else 9]
        b.oval((0,.5-t,z+up-.001),(.013,.006,.003),region=9)
        if killer:
            _dorsal(b,[(.080,.132,-.037,.022),(.125,.108,-.020,.017),
                       (.155,.091,.001,.013),(.210,.069,.011,.010),
                       (.247,.053,.014,.007),(.277,.037,.017,.004),
                       (.290,.026,.021,.001)])
        else:
            _dorsal(b,[(.073,.154,-.045,.020),(.104,.107,-.026,.016),
                       (.120,.088,-.006,.013),(.146,.057,-.001,.010),
                       (.166,.026,-.010,.006),(.182,-.006,-.027,.004),
                       (.189,-.030,-.035,.001)])


def manta(b, _base):
    # Broad terminal mouth, lateral eyes and five pairs of ventral gills.
    body = [
        (.316,.109,.033,.029,.000),(.290,.138,.045,.039,.003),
        (.237,.158,.057,.048,.005),(.170,.168,.070,.056,.006),
        (.100,.168,.077,.057,.007),(.025,.160,.076,.053,.007),
        (-.056,.145,.067,.049,.006),(-.137,.119,.052,.040,.005),
        (-.209,.083,.041,.030,.003),(-.262,.049,.027,.017,.001),
        (-.301,.023,.017,.012,.001),
    ]
    b.loft(body,segs=24,exponent=2.4)
    b.oval((0,.318,-.005),(.105,.019,.023),region=9,segs=20,rings=5)
    for side, group in [(1,"fin_pectoral_l"),(-1,"fin_pectoral_r")]:
        _eye(b,side,.142,.278,.013,.016)
        # Each rolled cephalic lobe is a tapering curved sheet rooted in the jaw.
        def lobe(u,v):
            a = -.55 + u*(2.65+2.24*v)
            r = .052 - .027*v
            return (side*(.113 + r*cos(a) - .024*v**2),
                    .243 + .220*v + .012*sin(pi*u)*v,
                    -.009 + r*sin(a) + .035*v**2)
        b.grid("body",9,7,lobe)
        for i in range(5):
            y = .165 - .042*i
            line = []
            for j in range(6):
                x = .026 + j*(.020-.0012*i)
                yj = y + .006*sin(j*pi/5)
                # Interpolate between the same sections as the belly. A deeper
                # arc floats clear of the body, a flat bar vanishes inside it.
                for u,v in zip(body,body[1:]):
                    if v[0] <= yj <= u[0]:
                        k = (yj-u[0]) / (v[0]-u[0])
                        _,width,_,down,z = [a+k*(c-a) for a,c in zip(u,v)]
                        bottom = z - down*(1-(x/width)**2.4)**(1/2.4)
                        line.append((side*x,yj,bottom))
                        break
            b.tube(line,[.001,.003,.003,.003,.003,.001],region=9,segs=4)
        # Continuously cambered foils with convex leading and concave trailing
        # edges. Blending the rig weights across the root keeps the disc intact.
        wing = []
        for j in range(16):
            u = j/15
            front = .257-.305*u**1.66
            back = -.263+.176*(1-(1-u)**3.5)+.029*u
            wing.append((.056+.74*u,front,back,.007+.084*u**2-.027*sin(pi*u),
                         .053*(1-u)**1.32+.0013))
        _foil(b, group, side, wing, sections=10, tilt=.012)
    _dorsal(b,[(.009,-.187,-.321,.015),(.043,-.222,-.297,.012),
               (.072,-.261,-.296,.006),(.083,-.298,-.302,.002)])
    b.tube([(.018*sin(t*pi),-.273-.482*t,.004+.018*t*t)
            for t in (i/15 for i in range(16))],
           [.0018+.015*(1-i/15)**3 for i in range(16)],
           group="fin_caudal",segs=6)


def _scute(b, surface, outline, imbricate):
    # The edges are buried in the shell. A second, bevelled ring rises above
    # them, with an overlapping lip toward the back on the hawksbill.
    vertices = []
    faces = []
    n = len(outline)
    t0, q0 = (sum(column)/n for column in zip(*outline))
    for level, scale in [(-.015,.995),(.006,.974)]:
        for t,q in outline:
            x,y,h = surface(t0+(t-t0)*scale,q0+(q-q0)*scale)
            lift = .010 if imbricate and t>t0 else 0.
            vertices.append((x,y-lift,h+level+lift))
    x,y,h = surface(t0,q0)
    vertices.append((x,y,h+.009))
    for i in range(n):
        j = (i+1)%n
        faces.extend([(i,j,n+j,n+i),(n+j,n+i,2*n)])
    faces.append(tuple(range(n)))
    b.add("body",vertices,faces,region=10)


def _shell(b, leather, hawk):
    def surface(t, q):
        curve = sqrt(4*t*(1.-t))
        width = .21*curve*(1+(.52 if leather else .25)*(.5-t))
        height = (.138 if leather else .151)*curve**1.25
        z = height*sqrt(max(0.,1-q*q))
        y = .285 - (.68 if leather else .59)*t
        return (q*width,y,.002+z)

    rings = []
    for i in range(17):
        t = .5-.497*cos(pi*i/16)
        ring = []
        steps = 24 if leather else 14
        for j in range(steps+1):
            x,y,z = surface(t,sin(pi*(j/steps-.5)))
            if leather and j in (3,6,9,12,15,18,21):
                # Seven longitudinal keels, continuous into the tapered tail.
                z += .016*sin(pi*t)**.65
            ring.append((x,y,z))
        for j in range(1,8):
            x,y,_ = surface(t,cos(pi*j/8))
            ring.append((x*.95,y,-.007-.026*sin(pi*t)**.40*sin(pi*j/8)))
        rings.append(ring)
    _solid(b,"body",rings,region=10)
    # Slightly arched ventral plate with a continuous outward-facing rim.
    b.oval((0,.005,-.017),(.181,.263,.038),region=11,segs=20,rings=6)
    if leather:
        return
    if hawk:
        # The posterior marginal scutes project farther than the curved rim.
        for s in (-1,1):
            for i in range(6):
                t = .45+i*.083
                x,y,_ = surface(t,.95*s)
                x2,y2,_ = surface(t+.084,s)
                verts = [surface(t,.84*s),surface(t+.08,.83*s),
                         (x*1.055,y,.001),(x2+s*.028,y2-.016,-.009),
                         (x*.95,y,-.010),(x2*.87,y2,-.005)]
                b.add("body",verts,[(0,2,3,1),(4,5,3,2),(0,1,5,4),(0,4,2),(1,3,5)],region=10)
    for i in range(5):
        a = .041+i*.18
        c = a+.09
        d = a+.18
        _scute(b,surface,[(a,-.174),(a,.174),(c,.334),(d,.174),(d,-.174),(c,-.334)],hawk)
    for s in (-1,1):
        for i in range(4):
            a = .13+i*.18
            c = a+.09
            d = a+.18
            shape = [(a,.35),(a,.66),(c,.845),(d,.66),(d,.35),(c,.196)]
            _scute(b,surface,[(t,q*s) for t,q in shape],hawk)


def _turtle_head(b, leather, hawk):
    width = .84 if hawk else (1.14 if leather else 1.)
    nose = .487 if hawk else .453
    snout = [
        (nose,.011,.012,.006,.018 if hawk else .036),
        (nose-.016,.021,.023,.012,.035 if hawk else .040),
        (.431,.037,.036,.025,.045),
        (.413,.046,.043,.032,.046),
        (.395,.052,.048,.039,.046),
        (.374,.055,.050,.045,.046),
        (.348,.051,.044,.048,.042),
        (.324,.044,.037,.041,.038),
        (.304,.046,.042,.044,.033),
        (.273,.053,.048,.048,.023),
        (.231,.057,.053,.049,.016),
    ]
    b.loft([(y,w*width,up,down,z) for y,w,up,down,z in snout],segs=16)
    b.oval((0,.403,.025),(.038*width,.048,.015),region=11,segs=10)
    for s in (-1,1):
        _eye(b,s,.048*width,.394,.061,.013)
        b.oval((s*.013*width,.435,.077),(.003,.005,.003),region=9,segs=6,rings=3)
        if leather:
            b.tube([(s*.014,.437,.046),(s*.016,.458,.019)],
                   [.015,.002],segs=7)
        else:
            for k in range(2 if hawk else 1):
                b.oval((s*.013,.410+.015*k,.088-.007*k),
                       (.012,.009 if hawk else .015,.003),region=10,segs=6,rings=3)
        b.tube([(s*.009*width,nose-.003,.022 if hawk else .031),
                (s*.034*width,.432,.033),(s*.042*width,.413,.035),
                (s*.051*width,.389,.040)],[.001,.002,.002,.001],region=9,segs=4)


def turtle(b, _base):
    leather = b.name == "leatherback_turtle"
    hawk = b.name == "hawksbill_turtle"
    _shell(b,leather,hawk)
    _turtle_head(b,leather,hawk)
    b.tube([(0,-.245,-.008),(0,-.307,-.019),(0,-.339,-.026)],
           [.030,.018,.003],segs=7)
    for side, group, rear in [(1,"limb_00","limb_02"),(-1,"limb_01","limb_03")]:
        blade = []
        extension = .432 if leather else (.343 if hawk else .316)
        for i in range(12):
            u = i/11
            center = .174 + .061*sin(pi*u)-.131*u**1.48
            half = .056*(1+.32*sin(pi*u))*(1-u**1.58)**.68+.003
            blade.append((.110+extension*u,center+half,center-half,
                          .014-.073*u-.014*sin(pi*u),.031*(1-u)**1.6+.002))
        _foil(b,group,side,blade,tilt=-.23)
        _foil(b,rear,side,[
            (.067,-.154,-.245,.004,.029),(.102,-.163,-.260,-.006,.027),
            (.146,-.184,-.299,-.020,.023),(.181,-.202,-.311,-.028,.016),
            (.212,-.228,-.312,-.036,.013),(.234,-.259,-.303,-.041,.007),
            (.239,-.280,-.289,-.043,.003)],tilt=.10)
