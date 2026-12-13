"""Deep exhibit meshes. +Y points toward the nose, +Z is dorsal."""
from math import sin, cos, pi, tau, sqrt


def polar(a, r, z):
    return r*cos(a), r*sin(a), z


def fish(b, _base):
    from species_models import eye, blade, tail
    slender = b.name == "pacific_viperfish"
    dome = b.name == "barreleye"
    w, h = (.05,.073) if slender else ((.116,.14) if dome else (.15,.222))
    sections = []
    for i in range(25):
        t = i/24
        profile = (.4+.6*sin(min(t/.23,1)*pi/2))*(1-.91*max(0,(t-.23)/.77)**1.08)
        sections.append((.5-t, w*profile, h*profile, h*profile*.82, h*.23*sin(t*pi)))
    b.loft(sections, segs=18 if slender else 24)
    tail(b,-.5,.165, .123 if slender else .151, .44 if slender else .14)
    blade(b,"fin_dorsal",(0,-.13,h*.63),(0,-.37,h*.55+.07),(0,.061,.025),(0,0,.068))
    for s in (-1,1):
        blade(b,"fin_pectoral_l" if s==1 else "fin_pectoral_r", (s*w*.65,.16,0),(s*w*1.76,-.092,-.069),
              (s*.02,.042,.035),(s*.029,.008,0))
        if dome:
            b.oval((s*.053,.31,.143),(.059,.085,.067),region=12,segs=16,rings=9)
            b.oval((s*.053,.34,.194),(.034,.047,.021),region=9)
            b.oval((s*.078,.437,.03),(.018,.023,.015),region=9)
            b.oval((s*.054,.34,.188),(.037,.049,.023),region=8,segs=7,rings=3)
        else:
            eye(b,(s*w*.95,.29,h*.41),.019 if slender else .034,(s,0,0))
            b.tube([(s*.012,.55,-h*.4),(s*w*.68,.432,-h*.77),(s*w,.22,-h*.31)],
                   [.012,.019,.018],region=13)
            for j in range(5):
                y = .534 - j*.031
                x = s*(.017+j*w*.129)
                length = (.143 if slender else .222) * (1-.16*j)
                b.tube([(x,y,-h*.56),(x*1.2,y-.01,-h*.54+length*.6),
                        (x*1.3,y-.038,-h*.55+length)],[.011,.006,.001],region=12)
            if slender:
                for j in range(13):
                    t = j/13
                    b.oval((s*w*(.86-.64*t),.223-t*.61,-.03+.018*t),
                           (.009,.01,.008),region=14,segs=5,rings=3)
    if dome:
        # A curved shield with a narrow rim above the paired tubular eyes.
        b.oval((0,.294,.084),(.139,.218,.154),region=15,segs=18,rings=9)
    elif slender:
        b.tube([(0,.17,.054),(0,.23,.191),(0,.34,.23),(0,.44,.205)],
               [.01,.006,.004,.002])
        b.oval((0,.44,.205),(.012,.012,.012),region=14)


def octopods(b, _base):
    from species_models import eye, blade
    vampire = b.name == "vampire_squid"
    b.oval((0,-.13,.076),(.169,.23,.162),segs=18,rings=10)
    b.oval((0,.07,.047),(.182,.134,.128),segs=14,rings=7)
    for s in (-1,1):
        eye(b,(s*.15,.094,.088),.056,(s,0,.24))
        if vampire:
            blade(b,"fin_pectoral_l" if s==1 else "fin_pectoral_r",(s*.087,-.19,.092),(s*.36,-.25,.18),
                  (0,.099,.037),(0,.019,.038),region=13)
    def arm(a,t):
        r = .131 + (.112 if vampire else .419)*t
        if vampire:
            return r*cos(a), .09+t*.62, .05+r*sin(a)
        return r*cos(a+.29*t*t),r*sin(a+.29*t*t),-.024-.069*t+.04*sin(pi*t)
    for i in range(8):
        a = i*tau/8
        path = [arm(a,j/8) for j in range(9)]
        b.tube(path,[.052*(1-j/9)**.9 for j in range(9)],"limb_%02d"%i,segs=6)
        if vampire:
            def web(u,v):
                return arm(a+u*tau/8, .83*v*(1-.17*sin(pi*u)))
            b.grid("body",5,5,web,region=13)
            b.oval(path[-2],(.014,)*3,region=14,segs=6,rings=3)
        else:
            for j in (2,4,6):
                x,y,z = path[j]
                b.oval((x,y,z+.03),(.019,.021,.012),region=12,segs=5,rings=3)
    if not vampire:
        for j in range(16):
            u = j/16
            x,y,z = polar(j*2.4, .15*sqrt(1-u*u), .07+u*.16)
            b.oval((x,y*1.38-.13,z),(.023,.022,.026),region=13,segs=6,rings=4)
    else:
        for s in (-1,1):
            b.tube([(s*.152,.062,.04),(s*.33,.27,.062),(s*.40,.58,.02),
                    (s*.47,.97,-.049)],[.01,.005,.004,.001],region=12)


def jellies(b, _base):
    if b.name == "bloodybelly":
        for s in (-1,1):
            b.oval((s*.106,0,-.11),(.18,.193,.256),segs=18,rings=10)
        b.oval((0,0,.13),(.215,.188,.267),segs=24,rings=12)
        b.oval((0,0,.044),(.126,.109,.19),region=12,segs=18,rings=10)
        for i in range(8):
            a = tau*i/8
            b.tube([polar(a,.224*sin(pi*(j+1)/14)**.59,.375-j*.047) for j in range(13)],
                   [.009]*13,"limb_%02d"%i,region=14,segs=5)
        return
    ghost = b.name == "phantom_jelly"
    bell = .094 if ghost else .47
    def canopy(u,v):
        a = tau*u
        t = min(v*1.25,1)
        r = bell * sin(t*pi*.61) * (1+.041*cos(12*a)*t) * (1-max(0,v-.8)*1.9)
        return polar(a, r, bell*(cos(t*pi*.55)+.051*cos(12*a)*t))
    b.grid("body",36,10,canopy,closed=True)
    for i in range(4 if ghost else 6):
        a = i*tau/(4 if ghost else 6)
        if ghost:
            def ribbon(u,v):
                t = v
                k = a+.38*sin(9*t+i)
                w = (u-.5)*.091*(1-.77*t)*(.91+.11*cos(22*t))
                x,y,z = polar(k,.032+.117*t+.046*sin(t*11+i)*t,.024-t*(1.43+.12*cos(i)))
                return x-w*sin(k+9*t),y+w*cos(k+9*t),z+.012*cos(26*t+u)
            # Show both faces of each thin oral arm, including its twists.
            b.grid("limb_%02d"%i,4,24,ribbon,region=7)
            b.grid("limb_%02d"%i,4,24,lambda u,v: ribbon(1-u,v),region=7)
        else:
            b.tube([polar(a,.136+.067*t,.09-.63*t) for t in (0,.3,.6,.94,1)],
                   [.077,.073,.081,.051,.014],"limb_%02d"%i,segs=10)


def sea_pig(b, _base):
    b.oval((0,0,.045),(.225,.406,.179),segs=22,rings=12)
    for s in (-1,1):
        for i in range(6):
            y = -.286+i*.111
            b.tube([(s*.127,y,.059),(s*.216,y,-.029),(s*.264,y+.027,-.176),
                    (s*.298,y+.05,-.196)],[.055,.044,.026,.021],"limb_%02d"%(i+(6 if s>0 else 0)),segs=8,region=12)
        for y in (-.18,.17):
            b.tube([(s*.111,y,.125),(s*.157,y,.293),(s*.236,y+.057,.322)],
                   [.042,.022,.008],region=13)
    for j in range(9):
        x,z,_ = polar(j*tau/9,.082,0)
        b.tube([(x*.8,.359,z),(x*1.5,.462,z*1.2)],[.022,.013],region=12)


def pom_anemone(b, _base):
    from mathutils import Vector

    # Liponema brevicorne in its inflated form. The oral disc folds down
    # over the short column, leaving just the flattened foot visible below.
    profile = [
        (.137, .137, -.283), (.188, .188, -.274), (.190, .190, -.245),
        (.169, .169, -.211), (.238, .238, -.166), (.298, .298, -.091),
        (.322, .322, .025), (.305, .305, .117), (.244, .244, .211),
        (.146, .146, .280), (.088, .079, .268), (.067, .045, .285),
        (.047, .019, .280), (.033, .010, .246),
    ]
    sides = 16
    verts, faces = [], []
    for k, (rx, ry, z) in enumerate(profile):
        for j in range(sides):
            a = tau*j/sides
            fold = 1 + .023*sin(3*a + 4*z) + .016*cos(5*a - 3*z)
            verts.append((rx*cos(a)*fold, ry*sin(a)*fold, z))
            if k:
                p = k*sides + j
                q = k*sides + (j+1)%sides
                faces.append((p-sides, q-sides, q, p))
    faces.extend((tuple(reversed(range(sides))), tuple(range(len(verts)-sides, len(verts)))))
    b.add("body", verts, faces, region=0)
    b.oval((0,0,.252), (.046,.017,.011), region=13, segs=6, rings=3)

    # Short tentacles in offset whorls. Neighbours share a gentle sweep,
    # with a different bend and fullness for each fleshy, blunt end.
    for row, count in enumerate((7, 14, 20, 24, 25)):
        for j in range(count):
            phase = 2.4*j + 1.37*row
            a = tau*(j + .48*row + .081*sin(phase))/count
            theta = .378 + .386*row + .086*cos(3*a + row*.62) + .059*sin(phase)
            r, h = sin(theta), cos(theta)
            root = Vector(polar(a, .288*r, .025 + .251*h - (.036 if row == 0 else 0)))
            normal = Vector(polar(a, r, h))
            along = Vector(polar(a, h, -r))
            across = Vector((-sin(a), cos(a), 0))
            length = .164 + .027*cos(phase) + .022*sin(4*a + row)
            width = .059 + .007*sin(phase*1.61) - .002*row
            bend = across*(.071 + .046*sin(3*a + row*.55) + .019*cos(phase))
            bend += along*(.033*cos(phase*1.23) - .018*row + .022)
            # Rotate successive pentagons half a step so the silhouette
            # rounds over the tip without long straight edges down the sides.
            verts, faces = [], [tuple(reversed(range(5)))]
            cap = min(.37, width / (normal*length + 1.78*bend).length)
            sections = ((0., 1.12), (1-1.33*cap, .98), (1-.34*cap, .73))
            for k, (t, radius) in enumerate(sections):
                center = root + normal*(length*t) + bend*t*(.22 + .78*t)
                tangent = (normal*length + (.22 + 1.56*t)*bend).normalized()
                u = across.cross(tangent).normalized()
                v = tangent.cross(u)
                for i in range(5):
                    angle = tau*(i + .5*k)/5 + phase
                    verts.append(center + width*radius*(u*cos(angle) + v*sin(angle)))
                    if k:
                        p = 5*(k-1) + i
                        q = 5*(k-1) + (i+1)%5
                        faces.extend(((p, q, p+5), (q, q+5, p+5)))
            verts.append(root + normal*length + bend)
            faces.extend((10+i, 10+(i+1)%5, 15) for i in range(5))
            region = 12 if sin(phase + row) > .76 else 0
            b.add("limb_%02d" % ((j+5*row)%18), verts, faces, region=region)
    # Preserve the exhibit footprint and resting height after normalisation.
    b.reshape(lambda group, region, x, y, z: (.928*x, y, 1.159*z))


def radial(b, _base):
    b.oval((0,0,0),(.284,.284,.232),segs=24,rings=12)
    n = 118
    for i in range(n):
        a = i*2.399963
        u = 1-1.86*(i+.5)/n
        r = sqrt(1-u*u)
        tip = .422+.051*sin(7.7*i)
        b.tube([polar(a,.244*r,.186*u),polar(a,tip*r,tip*.85*u)],
               [.021,.002],"limb_%02d"%(i%24),region=12 if i%4 else 13,segs=5)


def tubeworm(b, _base):
    # Riftia: an irregular tube grows by adding thin overlapping collars.
    # Model the entire rim and its recessed inner wall as one closed shell.
    def center(z):
        return (.019*sin(8*z+.3) + .035*z*z, .013*sin(6*z+2)+.008*z)

    profile = [(0., .037), (.018, .040)]
    for i, z in enumerate((.093,.191,.314,.39,.481,.547,.629,.703,.764,.805)):
        r = .036 + .003*cos(i*1.37) + .007*z
        profile.extend(((z-.016, r), (z, r+.0026), (z+.004, r-.0006)))
    profile.extend(((.824,.043), (.839,.046), (.843,.045), (.844,.039),
                    (.84,.036), (.809,.032), (.799,.026)))
    sides = 13
    verts, faces = [], []
    for i, (z, radius) in enumerate(profile):
        x, y = center(z)
        for j in range(sides):
            angle = tau*j/sides
            r = radius*(1 + .028*sin(3*angle+13*z) + .017*cos(5*angle+4*z))
            height = z + min(z/.1, 1)*(.004*sin(2*angle+7*z) - .006*cos(angle))
            verts.append((x + r*cos(angle), y + .95*r*sin(angle), height))
            if i:
                a = i*sides + j
                d = i*sides + (j+1)%sides
                faces.append((a-sides, d-sides, d, a))
    top = len(verts) - sides
    faces.extend((tuple(reversed(range(sides))), tuple(range(top, top+sides))))
    b.add("body", verts, faces, region=0)
    for j in range(9):
        # Small concretions nested in the lower, older wall.
        z, a = .02 + .035*j + .015*cos(j*1.4), j*2.39996
        x, y = center(z)
        r = .006 + .0026*cos(1.79*j)
        # Set the nodule center just under the local tube surface.
        layer = next(k for k, (height, _) in enumerate(profile) if height >= z)
        lo, low = profile[layer-1]
        hi, high = profile[layer]
        wall = low + (high-low)*(z-lo)/(hi-lo) - .0011
        b.oval((x+wall*cos(a), y+.95*wall*sin(a), z),
               (r, .83*r, 1.52*r), region=7, segs=5, rings=3)

    # The branchial lamellae fan out in opposed rows along an obturaculum.
    # The free tips bend with the current, leaving the outer edge feathered.
    x, y = center(.832)

    def plume(t, angle=0., distance=0.):
        return (x + .056*t*t + distance*cos(angle),
                y - .014*sin(pi*t) + distance*sin(angle),
                .794 + .258*t)

    b.tube([plume(t) for t in (0.,.18,.31,.54,.75,.94,1.)],
           [.021,.033,.029,.024,.019,.011,.005],
           "tentacle_00", region=13, segs=9)
    for side in (0., pi):
        for row in (-1, 1):
            for j in range(12):
                t = j/11
                ruffle = sin(3.81*j + side*.47 + row*1.8)
                a = side + row*(.64+.22*sin(8*t+side)) + .32*t + .135*ruffle
                start = .196 + .673*t + .012*ruffle
                extent = (.043 + .027*sin(t*pi) - .019*t*t)*(1+.119*sin(4*j+row))
                end = start + .165 + .093*sin(pi*t) - .047*t + .02*ruffle
                group = "tentacle_%02d" % (j+1)
                mid = plume(start+.42*(end-start), a, .74*extent)
                # Flatten each lamella. Slightly offset the outer filaments to
                # keep the dark grooves visible obliquely as well as head-on.
                b.tube([plume(start, a, .009), mid, plume(end, a+.08, extent)],
                       [.011,.013-.005*t,.0017], group, region=13,
                       widths=[.006,.006,.0013], segs=4)
                if j % 3 != 1:
                    hair = plume(end+.021, a+row*.245, extent*1.14)
                    b.tube([mid, hair], [.005,.0009], group, region=12, segs=4)


def star(b, _base):
    b.oval((0,0,0),(.267,.267,.101),segs=21,rings=9)
    for i in range(5):
        a = i*tau/5
        b.tube([polar(a,r,h) for r,h in [(.1,0),(.246,0),(.398,-.02),(.5,-.043)]],
               [.119,.101,.071,.016],"limb_%02d"%i,widths=[.185,.142,.095,.024],segs=12)
        for j in range(6):
            p = polar(a+.085*(-1)**j,.075+.061*j,.108-.011*j)
            b.oval(p,(.032,.032,.029),region=12,segs=8,rings=4)


def coral(b, _base):
    def branch(x,z,angle,size,n):
        end_x = x+size*sin(angle)
        end_z = z+size*cos(angle)
        r = .014+.008*n
        b.tube([(x,0,z),((x+end_x)/2,.036*sin(x*17),(z+end_z)/2),(end_x,0,end_z)],
               [r*1.3,r,r*.74],group="limb_%02d"%n if n<4 else "body",segs=7)
        b.oval((end_x,0,end_z),(r*1.32,)*3,region=12,segs=7,rings=4)
        if n:
            for s in (-1,1):
                branch(end_x,end_z,angle*.74+s*(.41+.12*cos(end_z*19)),size*.795,n-1)
    branch(0,0,0,.35,4)


SPECIALIZE = {
    **dict.fromkeys(("barreleye","pacific_viperfish","fangtooth"),fish),
    **dict.fromkeys(("vampire_squid","warty_octopus"),octopods),
    **dict.fromkeys(("bloodybelly","big_red_jelly","phantom_jelly"),jellies),
    "sea_pig": sea_pig,
    "pom_anemone": pom_anemone,
    "pink_urchin": radial,
    "giant_tubeworm": tubeworm,
    "spiny_star": star,
    "bubblegum_coral": coral,
}
