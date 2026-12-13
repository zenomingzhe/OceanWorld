"""Parametric extensions of the catalogue body plans. Blender axes: +Y nose, +Z up."""
from math import cos, sin, pi, tau, exp, copysign
from random import Random

import species_models as anatomy
from reef_and_trench import clam


# Width and depth radii, snout fullness, half tail span, fork, dorsal fin and eye.
FISH = {
    'tang': 'blue_tang', 'butter': 'copperband_butterflyfish', 'longnose': 'copperband_butterflyfish',
    'angel': 'emperor_angelfish', 'dwarf': 'queen_angelfish', 'parrot': 'parrotfish',
    'damsel': 'blue_green_chromis', 'perch': 'grouper', 'snap': 'red_seabream',
    'swift': 'bluefin_tuna', 'bait': 'atlantic_herring', 'deep': 'lanternfish',
    'unicorn': (.105, .241, .29, .21, .46, (.23, .86, .10), .028),
    'banner': (.088, .338, .15, .17, .05, (.25, .86, .13), .034),
    'wrasse': (.102, .16, .29, .15, -.16, (.20, .87, .08), .029),
    'cleaner': (.063, .103, .28, .117, .03, (.20, .87, .043), .023),
    'school': (.091, .194, .26, .219, .62, (.21, .83, .103), .042),
    'sweet': (.134, .231, .37, .179, .08, (.25, .85, .108), .032),
    'trigger': (.121, .276, .19, .19, .18, (.44, .86, .17), .034),
    'goby': (.105, .138, .53, .109, -.25, (.23, .47, .144), .041),
    'rock': (.156, .208, .46, .142, -.26, (.17, .85, .121), .039),
    'kelp': (.099, .155, .32, .152, -.09, (.24, .44, .083), .035),
    'jack': (.10, .186, .222, .213, .79, (.31, .81, .12), .03),
    'needle': (.058, .084, .21, .133, .56, (.39, .53, .075), .02),
    'silver': (.079, .364, .15, .223, .72, (.24, .81, .19), .036),
    'dolphinfish': (.092, .15, .57, .234, .81, (.067, .96, .142), .024),
}


def fish(b, base, profile, genus, rng, morph):
    template = FISH[profile]
    f = anatomy.FISH[template] if isinstance(template, str) else anatomy.Fish(*template)
    if genus == 'Zebrasoma':
        f = f._replace(depth=.313, dorsal=(.14, .92, .219), nose=.116)
    elif genus == 'Argyropelecus':
        f = f._replace(depth=.26, width=.055, shoulder=.27)
    elif genus in ('Anoplogaster', 'Melanocetus'):
        f = f._replace(depth=.30 if genus == 'Melanocetus' else .213,
                       shoulder=.24, width=.17, eye=.024, nose=.62)
    elif genus == 'Scomber':
        f = f._replace(depth=.112, width=.084)
    elif genus == 'Nemateleotris':
        f = f._replace(dorsal=(.21, .31, .267), width=.072)
    # Percentage estimates from the species morphology table. Blend towards
    # the measured ratio while keeping the median fins and paired eyes on the loft.
    if morph.get('body_depth'):
        target = max(.68*f.depth, min(1.33*f.depth, morph['body_depth']/185))
        f = f._replace(depth=.28*f.depth + .72*target)
    fork = dict(rounded=-.22, truncate=.0, emarginate=.27, forked=.59, lunate=.82)
    if morph.get('tail') in fork:
        f = f._replace(fork=fork[morph['tail']])
    start, end, h = f.dorsal
    anatomy.FISH[b.name] = f._replace(
        shoulder=f.shoulder*rng.uniform(.94, 1.08), nose=f.nose*rng.uniform(.85, 1.12),
        tail_span=f.tail_span*rng.uniform(.90, 1.12), eye=f.eye*rng.uniform(.92, 1.07),
        dorsal=(start*rng.uniform(.92, 1.08), end*rng.uniform(.96, 1.04), h*rng.uniform(.85, 1.15)))
    anatomy.reef_fish(b, base)
    if profile in ('longnose', 'butter', 'needle'):
        length = {'longnose': .211, 'butter': .055, 'needle': .11}[profile]
        b.tube([(0,.425,-.029), (0,.5,-.046), (0,.5+length,-.06)],
               [.059,.032,.014], widths=[.041,.025,.014], segs=10)
    if profile in ('perch', 'sweet', 'parrot'):
        b.oval((0,.48,-.045), (.064,.052,.025), region=11)
        if profile == 'parrot':
            b.tube([(0,.456,.007),(0,.519,-.002),(0,.541,-.043)],
                   [.051,.037,.009], region=11, widths=[.064,.052,.032], segs=10)
    if profile == 'banner':
        anatomy.blade(b,'fin_dorsal',(0,.165,.249),(0,-.38,.736),(0,.042,.018),(0,.12,.144))
    if profile == 'trigger':
        b.tube([(0,.23,.16),(0,.15,.415)],[.032,.002],'fin_dorsal')
    if profile == 'unicorn' and b.name in ('naso_unicornis','naso_brevirostris'):
        b.tube([(0,.309,.129),(0,.416,.175),(0,.568,.18)],[.057,.03,.002])
    if profile in ('goby', 'kelp', 'needle','swift'):
        anatomy.blade(b,'fin_dorsal',(0,-.04,f.depth*.62),(0,-.365,.059),(0,.034,.063),(0,0,.067))
    if profile == 'kelp':
        b.tube([(0,.445,-.063),(0,.45,-.157)],[.012,.001])
    if profile == 'swift':
        for i in range(6):
            t = .715+i*.046
            ratio = (t-f.shoulder)/(1-f.shoulder)
            for s in (-1, 1):
                z = s*f.depth*(.12+.88*cos(ratio*pi/2)**1.35)-.019*sin(pi*t)
                b.tube([(0,.5-t,z-.013*s),(0,.46-t,z+.029*s)],[.015,.001],
                       'fin_dorsal' if s>0 else 'fin_anal',region=11,segs=5)
    if genus == 'Melanocetus':
        b.tube([(0,.26,.21),(0,.307,.415),(0,.516,.465),(0,.612,.38)],[.016,.012,.009,.008])
        b.oval((0,.612,.38),(.036,.036,.036),region=14)
        # The gape is angled up from the chin. Separate both arches from the
        # throat so the long inward-facing teeth read in three-quarter view.
        b.oval((0,.491,-.051),(.117,.047,.151),region=13,segs=12,rings=6)
        for sign in (-1, 1):
            arch = [(sign*.113*sin(i*pi/6), .528-.037*sin(i*pi/6)-.028*cos(i*pi/6),
                     -.048+.152*cos(i*pi/6)) for i in range(7)]
            b.tube(arch,[.019,.021,.018,.016,.018,.026,.026],segs=6)
            for k in range(8):
                a = (.16 + .095*k) * pi
                c = cos(a)
                origin = (sign*.107*sin(a), .54-.038*sin(a)-.026*c, -.048+.151*c)
                tip = (origin[0]*.89, origin[1]+.012, origin[2]-copysign(.031+.056*abs(c),c))
                b.tube([origin, tip],[.0068,.0006],region=11,segs=3)


def bivalve(b, profile, rng):
    # Two convex valves with radial ribs tapering toward the hinge.
    ribs = rng.randint(12, 19)
    width = {'scallop':.45,'mussel':.197,'oyster':.392}[profile]
    for side in (-1, 1):
        def valve(u, v):
            angle = (u-.5)*pi*.86
            radius = .061+.94*v
            ridge = .012*cos(ribs*tau*u) if profile=='scallop' else .005*sin(57*v)
            x = width*radius*sin(angle)
            y = -.447+radius*(.48+.45*cos(angle))
            z = .034*v+.13*sin(v*pi)**.72*sin(u*pi)**.65+ridge*v
            return x, y, .16+z*side
        b.grid('body',37,9,valve)
    b.oval((0,.046,.16),(.53*width,.364,.076),group='limb_00',region=7,segs=14,rings=7)
    b.oval((0,-.39,.16),(.42*width,.075,.047),segs=10,rings=6)


def appendages(b, profile):
    for s in (-1,1):
        if profile=='clawed':
            b.tube([(s*.05,.24,0),(s*.17,.354,-.06),(s*.207,.50,-.047)],[.035,.037,.042])
            b.oval((s*.207,.53,-.045),(.076,.135,.052))
            for j in (-1,1):
                b.tube([(s*.207+j*.038,.57,-.042),(s*.207+j*.053,.694,-.042),
                        (s*.207+j*.014,.762,-.046)],[.029,.022,.004])
        elif profile=='swimcrab':
            b.tube([(s*.13,-.062,0),(s*.268,-.21,-.031)],[.023,.022])
            b.oval((s*.299,-.241,-.031),(.071,.119,.017))
        elif profile=='hare':
            b.oval((s*.084,-.02,.078),(.062,.311,.093),segs=12,rings=6)
        elif profile=='bottomshark':
            b.tube([(s*.043,.427,-.035),(s*.052,.48,-.065)],[.009,.001])


def make_builder(entry):
    profile, plan = entry['atlas_profile'], entry['body_plan']
    genus = entry['taxonomy']['genus']

    def build(b, base):
        rng = Random(entry['id'])
        if profile in FISH:
            fish(b,base,profile,genus,rng,entry.get('morphology',{}))
        elif profile in ('scallop','oyster','mussel'):
            bivalve(b,profile,rng)
        else:
            builder = {
                'flat':anatomy.flatfish, 'pipe':anatomy.pipefish, 'jelly':anatomy.jelly,
                'slug':anatomy.slug, 'hare':anatomy.slug, 'star':anatomy.ochre,
                'urchin':anatomy.purple_urchin, 'clam':clam, 'sponge':anatomy.sponge,
                'squid':anatomy.squid, 'cuttle':anatomy.squid,
            }.get(profile)
            # Let existing builders select their anatomy-specific branches.
            name = b.name
            b.name = {'cuttle':'cuttlefish','sponge':'giant_barrel_sponge' if genus=='Xestospongia'
                      else 'tube_sponge'}.get(profile,plan)
            if builder:
                builder(b,base)
            else:
                base(b)
            b.name = name
            appendages(b,profile)
        width, height = rng.uniform(.9,1.09), rng.uniform(.90,1.095)
        bias, reach = rng.uniform(-.12,.12), rng.uniform(.89,1.13)
        if profile in ('right','tigershark','spongecrab','porpoise'):
            width *= 1.24
            height *= 1.17
        if profile in ('bottomshark','shrimp','snake','moray'):
            width *= .82
            height *= .83
        if genus=='Stichodactyla':
            height *= .48
        if genus=='Acropora' and entry['id']=='acropora_palmata':
            width *= 1.68
            height *= .77

        def shape(group,region,x,y,z):
            if group=='fin_caudal' and profile=='thresher':
                y -= max(z,0)*2.8
                z += max(z,0)*.77
            if group=='fin_dorsal' and profile in ('right','gray','beluga'):
                z = min(z, .052)
            if profile in ('porpoise','beluga'):
                y -= max(0,y-.35)*.66
            if profile=='spider' and group.startswith('limb'):
                x += copysign(max(0,abs(x)-.11)*.76,x)
            if profile=='spider':
                y *= 1.35
            if profile=='lobster' and group.startswith('tentacle'):
                y += max(0,y-.39)*.62
            if profile=='jelly' and group.startswith('tentacle'):
                z -= max(0,-z-.08)*(reach-.66 if genus=='Chrysaora' else reach-1.25)
            if profile=='urchin' and genus=='Diadema':
                scale=1+max(0,(x*x+y*y+z*z)**.5-.25)*8
                x,y,z=x*scale,y*scale,z*scale
            if profile=='flat' and genus=='Bothus':
                x=-x
            if profile=='hammer':
                # Arched leading margin in the smaller hammerheads and a rounder bonnet.
                if y > .31:
                    y -= .051*(x/.226)**2
                    if entry['id']=='sphyrna_lewini':
                        y -= .017*exp(-((abs(x)-.105)/.034)**2)
                    if entry['id']=='sphyrna_tiburo':
                        x *= 1-.42*exp(-((y-.406)/.12)**2)
                if group=='fin_dorsal':
                    z -= max(0,z-.113)*.39
            if group=='fin_caudal' and genus in ('Carcharodon','Isurus','Lamna'):
                if z < 0:
                    z *= 1.48
                    y -= .32*abs(z)
            if profile=='slug' and group.startswith('tentacle'):
                z *= 1.16
                y += .24*max(z-.09,0)
            if profile=='turtle' and genus=='Natator':
                z *= .77
            if profile=='boulder':
                z += .015*sin(23*x)*cos(28*y)
            return x*width*(1+bias*y), y*(1+bias*.33), z*height*(1-bias*y)
        b.reshape(shape)
    return build
