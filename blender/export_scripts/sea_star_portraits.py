"""Asteroids. Dimensions before normalisation are in metres, oral surface down.

Pisaster morphology follows the Oregon Institute of Marine Biology species
account. For the paired rows of Acanthaster podia see PMCID PMC5442662, fig. 4.
"""
from math import cos, pi, sin, tan, tau
from random import Random

from mathutils import Vector
from mathutils.bvhtree import BVHTree


UP = Vector((0, 0, 1))


def radial(a):
    return Vector((cos(a), sin(a), 0))


# Radius, half-width, depth of the arm. The shared interradial notch fixes
# the width of the first section. Each profile returns via a recessed groove.
CROWN = ((.224, .224*tan(pi/13), .096), (.279,.051,.085),
         (.361,.041,.067), (.433,.027,.048), (.482,.012,.025))
OCHRE = ((.158, .158*tan(pi/5), .141), (.194,.101,.134),
         (.255,.092,.119), (.317,.079,.102), (.378,.065,.082),
         (.433,.049,.064), (.472,.031,.047), (.493,.014,.026))
CROWN_PROFILE = ((-1,.37), (-.65,.85), (0,1), (.65,.85), (1,.37),
                 (.51,0), (0,.29), (-.51,0))
OCHRE_PROFILE = ((-1,.38), (-.86,.72), (-.48,.93), (0,1),
                 (.48,.93), (.86,.72), (1,.38), (.81,.09),
                 (.47,0), (0,.19), (-.47,0), (-.81,.09))


def arm(i, crown):
    """Bend each ray away from its radial axis, lifting just a few tips."""
    sections = CROWN if crown else OCHRE
    n = 13 if crown else 5
    angle = pi/2 + i*tau/n
    reach = .025*sin(i*2.7+.1) if crown else (.01,.024,-.031,.011,-.014)[i]
    turn = .103*sin(i*2.2) if crown else (.19,-.14,-.07,.195,-.11)[i]
    lift = .047 if i in (1, 8) else .012*(1+cos(i*3.3))
    path = []
    for r, w, h in sections + ((.504,0,0),):
        t = (r-sections[0][0])/(.504-sections[0][0])
        a = angle + t*t*turn + .034*sin(i*1.7)*sin(pi*t)
        z = .016 + lift*t**5 + .003*sin(t*pi)*sin(i*3+4*t)
        center = radial(a)*(r+t*reach) + UP*z
        path.append((center, radial(a+pi/2), w*(1+.043*sin(i*2.3)*t), h))
    return path


def skin(b, paths, crown):
    """A single closed skin. Neighbouring roots share a notch vertex, the
    two sides of the disk converge separately on the back and the mouth.
    """
    profile = CROWN_PROFILE if crown else OCHRE_PROFILE
    size = len(profile)
    half = size//2
    verts, faces, uv = [], [], []

    def vertex(p, v):
        uv.append((min(1., 1.97*p.xy.length), v))
        verts.append(p)
        return len(verts)-1

    poles = [vertex(UP*(.132 if crown else .174), 0), vertex(UP*.065, .70)]
    notches, inner = [], [[], []]
    for path in paths:
        p, side, w, h = path[0]
        notches.append(vertex(p-side*w+UP*h*.51, .35))
    for i, path in enumerate(paths):
        prev = []
        for j, (p, side, w, h) in enumerate(path[:-1]):
            row = []
            for k, (x, z) in enumerate(profile):
                if j == 0 and k in (0, half):
                    row.append(notches[(i+k//half) % len(paths)])
                else:
                    row.append(vertex(p+side*(w*x)+UP*(h*z), .35-.35*sin(tau*k/size)))
            if j:
                for k in range(size):
                    faces.append((prev[k-1], row[k-1], row[k], prev[k]))
            else:
                # Domed disk above. Below, star-shaped oral folds carry the
                # ambulacral channels almost all the way to the mouth.
                for k, idx in enumerate(row):
                    lower = k >= half
                    z = profile[k][1]
                    q = verts[idx].copy()
                    q *= .23 if lower else .55
                    q.z = (.013+.048*z if lower else
                           (.112 if crown else .148) + z*(.012 if crown else .015))
                    # Store the two inner rings independently. Their last
                    # vertices join the next sector after every arm is swept.
                    inner[lower].append((idx, vertex(q, .64 if lower else .04)))
            prev = row
        tip = vertex(path[-1][0]+UP*.012, .35)
        for k in range(size):
            faces.append((prev[k-1], tip, prev[k]))
    for lower, loop in enumerate(inner):
        if lower:
            # The underside of each cross section runs clockwise.
            loop = [v for k in range(len(loop)-half, -1, -half) for v in loop[k:k+half]]
        for k, (end, inside) in enumerate(loop):
            start, last = loop[k-1]
            faces.append((start, end, inside, last))
            faces.append((last, inside, poles[lower]))
    # Raycast onto Blender's actual diagonals, especially in the steep
    # saddles where a different quad split could leave an ossicle floating.
    mesh = b.add("body", verts, faces, uvs=uv, region=0).data
    mesh.calc_loop_triangles()
    return BVHTree.FromPolygons(verts, [t.vertices[:] for t in mesh.loop_triangles],
                                all_triangles=True)


def surface(tree, p, direction=UP):
    hit, normal, _, _ = tree.ray_cast(p+direction*.4, -direction)
    return hit, normal


class Relief:
    """Batch small closed projections by part with base-to-tip UVs."""
    def __init__(self):
        self.verts, self.faces, self.uv = [], [], []

    def cone(self, origin, axis, radius, sides=3):
        cross = axis.normalized().cross(Vector((1,0,0))).normalized()
        other = axis.normalized().cross(cross)
        start = len(self.verts)
        for j in range(sides):
            a = tau*j/sides + start*2.4
            self.verts.append(origin + (cross*cos(a) + other*sin(a))*radius)
            self.uv.append((0., .5+.25*sin(a)))
            self.faces.append((start+j, start+(j+1)%sides, start+sides))
        self.faces.append(tuple(reversed(range(start, start+sides))))
        self.verts.append(origin+axis)
        self.uv.append((1., .5))

    def add(self, b, group, region):
        b.add(group, self.verts, self.faces, uvs=self.uv, region=region)


def podia(b, group, tree, path, crown):
    # A limited sample of the two or four staggered rows. Flat terminal
    # disks contact the substratum, decreasing in size towards the arm tip.
    rows = (-.225,.225) if crown else (-.33,-.11,.11,.33)
    feet = Relief()
    p, side, width, _ = path[0]
    # Extend each ambulacrum inwards over the disk.
    path = [(p*.52+UP*.008, side, width*.56, 0)] + path
    count = 7 if crown else 9
    for j, x in enumerate(rows):
        for k in range(count):
            u = (k+.12+.36*(j%2))*(len(path)-2)/count
            a = int(u)
            p, side, w, _ = path[a]
            q, lat, width, _ = path[a+1]
            pos = (p+side*x*w).lerp(q+lat*x*width, u-a)
            root, _ = surface(tree, pos, -UP)
            foot = pos+side*(.002*sin(k*3+j))
            foot.z -= .014 + .002*cos(k*1.7+j)
            feet.cone(foot, root-foot+UP*.015, min(.009, w*(.17 if crown else .105)))
    feet.add(b, group, 13)


def thorn(relief, tree, pos, length, lean, rng, sides=3):
    point, normal = surface(tree, pos)
    direction = (.40*normal + .60*UP + lean + .20*radial(rng.random()*tau)).normalized()
    length *= rng.uniform(.81, 1.12)
    relief.cone(point-direction*.009, direction*(length+.009), length*.169, sides)


def crown_of_thorns(b, base):
    rng = Random(940)
    paths = [arm(i, True) for i in range(13)]
    tree = skin(b, paths, True)
    disk = Relief()
    for i in range(74):
        p = radial(2.399963*i)*(.209*((i+.4)/74)**.5)
        thorn(disk, tree, p, .089, p*1.4, rng, 4 if i < 25 else 3)
    disk.add(b, "body", 12)
    for i, path in enumerate(paths):
        group = "limb_%02d" % i
        spikes = Relief()
        for j, (p, side, w, h) in enumerate(path[:-1]):
            slope = radial(tau*i/13 + pi/2)
            thorn(spikes, tree, p+side*w*rng.uniform(-.24,.24),
                  .079-.009*j, slope*(.22+.16*j), rng)
            if j < 4:
                for sign in (-1,1):
                    q, lat, width, _ = path[j+1]
                    pos = (p+side*(sign*.64*w)).lerp(q+lat*(sign*.64*width), rng.uniform(.28,.63))
                    thorn(spikes, tree, pos, .064-.007*j, side*sign*.74+slope*.4, rng)
        spikes.add(b, group, 12)
        podia(b, group, tree, path, True)


def ochre_sea_star(b, base):
    rng = Random(439)
    paths = [arm(i, False) for i in range(5)]
    tree = skin(b, paths, False)

    def bead(relief, pos):
        point, normal = surface(tree, pos)
        r = rng.uniform(.007,.012)
        relief.cone(point-normal*.0015, normal*r*.79, r, 4)

    # An irregular pentagonal chain on the disk, then short arcs of blunt
    # calcareous spines that follow the shrinking girth of each ray.
    disk = Relief()
    for j in range(35):
        a = pi/2 + tau*j/35
        r = .094+.026*cos(5*(a-pi/2))+rng.uniform(-.006,.006)
        bead(disk, radial(a)*r)
    for j in range(5):
        bead(disk, radial(tau*j/5)*rng.uniform(.022,.040))
    disk.add(b, "body", 12)
    p, _ = surface(tree, radial(.92)*.05)
    b.oval(p, (.018,.016,.005), region=11, segs=7, rings=3)
    for i, path in enumerate(paths):
        group = "limb_%02d" % i
        ossicles = Relief()
        for j in range(7):
            p, side, w, h = path[j]
            for k in (range(-2,3) if j < 6 else (0,)):
                x = .365*k+rng.uniform(-.08,.08)
                q, other, width, _ = path[j+1]
                t = .10+.77*x*x+rng.uniform(-.1,.1)
                bead(ossicles, (p+side*w*x).lerp(q+other*width*x, t))
        ossicles.add(b, group, 12)
        podia(b, group, tree, path, False)


SPECIALIZE = {"starfish": crown_of_thorns, "ochre_sea_star": ochre_sea_star}
