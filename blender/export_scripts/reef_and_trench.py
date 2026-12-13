"""Additional reef, pelagic and deep-sea species. Blender axes: +Y forward, +Z up."""
from math import cos, sin, pi, tau, exp, sqrt

from species_models import FISH, Fish, blade, eye, reef_fish, tail


FISH.update({
    "moorish_idol": Fish(.096, .324, .046, .168, .12, (.25, .86, .163), .028, .42),
    "banggai_cardinalfish": Fish(.098, .216, .23, .26, .73, (.19, .38, .247), .052, .37),
})


def reef_species(b, base):
    reef_fish(b, base)
    if b.name == "moorish_idol":
        b.tube([(0,.202,.341),(0,.135,.49),(0,-.09,.591),(0,-.386,.61),
                (0,-.601,.58),(0,-.793,.489)], [.032,.024,.021,.011,.008,.002],
               "fin_dorsal", region=13)
        for s in (-1,1):
            b.tube([(s*.055,.284,.123),(s*.062,.308,.157), (s*.054,.331,.175)],
                   [.011,.009,.002], region=12)
    else:
        for s in (-1,1):
            blade(b, "fin_pelvic", (s*.034,.207,-.128), (s*.07,-.20,-.408),
                  (0,.076,-.018), (.02*s,.04,-.03))
        blade(b, "fin_dorsal", (0,.01,.155), (0,-.47,.348), (0,.15,.056), (0,.025,.083))
        blade(b, "fin_anal", (0,-.05,-.115), (0,-.44,-.268), (0,.104,-.025))


def yellow_boxfish(b, base):
    base(b)
    b.reshape(lambda group, region, x, y, z: (x*1.54, y*.79, z*1.62))
    b.oval((0,.245,0),(.029,.012,.014),region=9)


def cowfish(b, _base):
    b.loft([(.40,.032,.026,.026,-.04),(.36,.064,.088,.057,0),
            (.305,.092,.125,.105,0),(.205,.117,.139,.137,0),(.05,.13,.14,.132,0),
            (-.08,.119,.108,.122,0),(-.17,.076,.066,.088,-.009),
            (-.23,.031,.035,.038,0),(-.357,.029,.029,.029,0)], segs=22,exponent=3.5)
    tail(b,-.357,.226,.139,-.084)
    b.oval((0,.394,-.044),(.034,.015,.013),region=11)
    for s in (-1, 1):
        eye(b,(s*.09,.277,.058),.036,(s,.3,0))
        blade(b, "fin_pectoral_l" if s==1 else "fin_pectoral_r", (s*.104,.172,-.027),
              (s*.214,.058,-.047),(.01,.004,.049))
        blade(b, "fin_dorsal" if s==1 else "fin_anal",(0,-.137,s*.066),
              (0,-.265,s*.137),(0,.063,.02))
        b.tube([(.061*s,.29,.081),(.087*s,.363,.138),(.115*s,.450,.191),
                (.121*s,.543,.267)], [.040,.032,.017,.002], segs=9)
        b.tube([(.078*s,-.063,-.073),(.122*s,-.153,-.106),(.162*s,-.337,-.131)],
               [.038,.029,.002], segs=8)


def sharks(b, base):
    base(b)
    blue = b.name == "blue_shark"

    def shape(group, region, x, y, z):
        if blue:
            if group in ("fin_pectoral_l", "fin_pectoral_r"):
                extent = max(0, abs(x)-.062)
                x *= 1 + 1.8*extent
                y -= .53*extent
                z -= .39*extent
            if group == "fin_dorsal":
                y -= .044
            return x*.80, y + .088*max(0, (y-.33)*6)**2, z*.78
        if group == "fin_dorsal":
            if y < -.2:
                z *= 1.48
            else:
                z *= .81
        return x*.90, y-.035*max(0, 8*(y-.375)), z*.90
    b.reshape(shape)


def seadragon(b, _base):
    # Arch the neck above the trunk, taper to a long, straight tail.
    b.loft([(.49,.019,.014,.013,.12),(.411,.022,.022,.019,.135),
            (.399,.042,.051,.04,.153),(.351,.045,.058,.045,.169),
            (.286,.025,.038,.032,.161),(.246,.026,.038,.032,.111),
            (.228,.031,.039,.034,.045),(.183,.045,.072,.063,-.001),
            (.122,.057,.091,.086,-.016),(.021,.046,.084,.059,-.008),
            (-.073,.032,.041,.033,.029),(-.183,.019,.023,.018,.079),
            (-.302,.014,.012,.014,.074),(-.411,.009,.009,.01,.024),
            (-.496,.003,.004,.005,.012)], segs=19)
    for s, side in [(-1,"fin_pectoral_l"),(1,"fin_pectoral_r")]:
        eye(b, (s*.037,.375,.172), .018, (s,.32,.18))
        blade(b, side,(s*.027,.304,.155),(s*.091,.251,.152),(.005,.01,.027))
    blade(b,"fin_dorsal",(0,-.126,.068),(0,-.208,.136),(0,.083,.001))
    for i,(y,z,direction) in enumerate([(.34,.201,1),(.27,.146,1),(.148,.052,1),
            (.139,-.075,-1),(.05,-.064,-1),(-.07,.058,1),(-.261,.068,1),
            (-.347,.053,-1),(-.414,.03,1)]):
        for side in (-1,1):
            blade(b,"limb_%02d"%i,(0,y,z),(.026*side,y-.063,z+.08*direction),
                  (.015,.019,.007*direction),(.016*side,.004,.025*direction),region=12)


def garden_eel(b, _base):
    path = [(0,.53*t**3+.043*sin(t*6),t-.28*t**5) for t in [i/33 for i in range(34)]]
    b.tube(path,[.021+.009*sin(i*pi/33)+.008*(i/33)**3 for i in range(34)],segs=13)
    b.oval((0,.522,.723),(.034,.064,.034),segs=14,rings=7)
    for s in (-1,1):
        eye(b,(s*.027,.54,.735),.012,(s,.23,.14))
    b.oval((0,.58,.719),(.017,.008,.004),region=9)
    for s in (-1,1):
        blade(b,"fin_pectoral_l" if s==1 else "fin_pectoral_r", (s*.024,.43,.734),
              (s*.048,.388,.746),(.003,.002,.009))


def blackdragon(b, _base):
    b.loft([(.5,.026,.014,.02,0),(.473,.041,.028,.031,.002),
            (.433,.036,.03,.03,0),(.382,.025,.026,.022,0),
            (.28,.022,.026,.02,-.002),(.10,.017,.02,.016,-.008),
            (-.12,.012,.016,.014,-.012),(-.33,.008,.011,.01,-.004),
            (-.47,.005,.008,.006,0)], segs=18)
    tail(b,-.47,.056,.038,.44)
    for s in (-1,1):
        eye(b,(s*.034,.457,.01),.011,(s,.25,.1))
        for i in range(5):
            y = .501-.014*i
            b.tube([(s*.023,y,-.006),(s*.024,y+.006,-.049+.006*i)],
                   [.004,.0006],region=13,segs=5)
        for i in range(17):
            t = i/17
            b.oval((s*(.023-.016*t),.392-.825*t,-.012-.007*sin(t*pi)),
                   (.003,.005,.003),region=14,segs=5,rings=3)
    b.tube([(0,.471,-.024),(0,.472,-.06),(0,.453,-.104),(0,.422,-.136),
            (0,.453,-.17)],[.003]*5,region=11)
    b.oval((0,.453,-.17),(.007,.014,.007),region=14)
    for name,s in [("fin_dorsal",1),("fin_anal",-1)]:
        blade(b,name,(0,-.251,s*.011),(0,-.416,s*.036),(0,.122,.009*s))



def isopod(b, _base):
    b.oval((0,.29,.029),(.159,.14,.11),segs=14,rings=7)
    for i in range(7):
        t = i / 6
        y = .21-.069*i
        r = .17+.046*sin(t*pi)
        b.oval((0,y,.024), (r,.084,.127+.017*sin(pi*t)),segs=12,rings=5)
        for s in (-1,1):
            path = [(s*.109,y,-.017),(s*(r+.012),y+.009,-.014),
                    (s*(r+.041),y+.016,-.065),(s*(r+.032),y+.041,-.101)]
            b.tube(path,[.021,.019,.014,.004],"limb_%02d"%(2*i+int(s>0)),segs=5)
    b.oval((0,-.294,.001),(.16,.155,.091),segs=14,rings=6)
    for s in (-1,1):
        eye(b,(s*.117,.349,.051),.035,(s,.6,0))
        blade(b,"limb_15",(s*.091,-.27,.028),(s*.151,-.45,-.028),(.072,0,.02))
        for k in range(2):
            b.tube([(s*.06,.388,0),(s*.081,.444,.008),
                    (s*(.145+k*.087),.507+k*.055,-.032)],
                   [.011,.008,.002],"tentacle_00",segs=5)
    for k in range(-4,5):
        x = .027*k
        b.tube([(x,-.397,.02),(x*1.13,-.478+.004*k*k,-.03)],[.016,.003],segs=5)


def nettle(b, _base):
    def canopy(u, v):
        a = tau*u
        r = .26*sin(v*1.72)*(1+.035*cos(16*a)*v**3)
        return (r*cos(a),r*sin(a),.197*cos(v*1.6)+.009*cos(32*a)*v**4)
    b.grid("body",48,5,canopy,closed=True)
    for i in range(24):
        a = tau*((i//3)*6+i%3)/48
        x,y,z = canopy(a/tau,1)
        path = []
        for j in range(7):
            t = j/6
            path.append((x+.043*t*sin(12*t+i),y+.052*t*cos(13*t+i),z-t*(1.31+.28*sin(i))))
        b.tube(path,[.007-.004*j/6 for j in range(7)],"tentacle_%02d"%i,segs=4)
    for j in range(4):
        def frill(u,v):
            a = j*pi/2 + 3*u
            w = (v-.5)*(.146+.04*sin(u*39))*(1-u*.7)
            r = .064+.027*sin(17*u+j)
            return (r*cos(a)-w*sin(a),r*sin(a)+w*cos(a),.093-1.04*u+.025*sin(u*50+v*3))
        b.grid("limb_%02d"%j,14,2,frill,region=11)


def clam(b, _base):
    for s in (-1,1):
        def valve(u,v):
            a = tau*u
            flute = .051*cos(5*a)
            height = (v**.73)*(.399+flute)
            x = s*(.048+.125*v+.067*sin(v*pi)+(.087+.027*cos(5*a))*cos(a)*(.018+.982*v))
            return (x, .464*sin(a)*(.23+.77*v**.61),height)
        b.grid("body",32,6,valve,closed=True)
        def mantle(u,v):
            v = .018 + .982*v
            a = tau*u
            return (s*(.128+.131*cos(a)*v), .452*sin(a)*v,
                    .43+.052*cos(5*a)*v+.034*sin(pi*v))
        b.grid("limb_00",30,4,mantle,closed=True,region=7)
    b.oval((0,0,.136),(.156,.316,.132),segs=12,rings=6)
    b.oval((0,0,.355),(.131,.348,.092),region=7,segs=14,rings=5)
    for y in (-.186,.147):
        b.oval((0,y,.449),(.036,.065,.013),region=9)


def worm(b, _base):
    b.oval((0,0,.04),(.174,.134,.105),segs=13,rings=6)
    for s in (-1,1):
        for j in range(33):
            t = j/33
            a = 2.61*tau*t
            x = s*(.081+.126*t)
            r = .252*(1-.89*t)
            z = .112+.461*t
            dx = cos(a)*r
            dy = sin(a)*r
            b.tube([(x,0,z),(x+dx*.65,dy*.65,z+.042),(x+dx,dy,z+.09)],
                   [.014,.021-.011*t,.004],"tentacle_%02d"%(j%24),
                   region=7 if (j//3)%2 else 12,segs=5)
        b.tube([(s*.054,0,.072),(s*.159,0,.332),(s*.207,0,.58)],
               [.029,.022,.009],"limb_00",region=7)


SPECIALIZE = {
    "garden_eel": garden_eel,
    "christmas_worm": worm,
    "giant_clam": clam,
    "banggai_cardinalfish": reef_species,
    "moorish_idol": reef_species,
    "fish_box": cowfish,
    "yellow_boxfish": yellow_boxfish,
    "weedy_seadragon": seadragon,
    "leopard_shark": sharks,
    "blue_shark": sharks,
    "japanese_sea_nettle": nettle,
    "giant_isopod": isopod,
    "pacific_blackdragon": blackdragon,
}
