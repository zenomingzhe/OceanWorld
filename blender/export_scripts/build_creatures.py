#!/usr/bin/env python3
"""
build_creatures.py -- procedural creature base meshes for the OceanWorld Godot prototype.

Generates one mesh per catalogue species, sharing anatomical construction and rig definitions.

Design:
  * Everything is generated from code (swept cross sections, parametric grids, ear-clipped
    polygons); no external assets, no network, no metaballs.  Deterministic.
  * Orientation: creature faces Blender +Y.  With the glTF exporter's +Y-up conversion
    (blender X,Y,Z -> glTF X, Z, -Y) the head therefore ends up at glTF/Godot -Z, which is
    what the swim shader in the contract assumes.  This was verified by parsing POSITION
    accessor min/max out of every exported GLB (z_min is always the head end).
  * Units: each base mesh is normalised so its largest bbox dimension is exactly 1.0 m
    (origin at bbox centre, centred on X).  Per-species real size is applied in Godot from
    data/species/*.json "size_cm" (variant.scale on top of that).
  * Each appendage is built as its own object, so the merged mesh is made of separate loose
    parts (vertex islands) that a vertex shader can sway.  Every island carries a vertex
    group named exactly as in the contract (body, fin_caudal, fin_dorsal, fin_pectoral_l/r,
    fin_pelvic, fin_anal, tentacle_00.., limb_00.., stalk, blades).  The same island tag is
    also written to a FLOAT point attribute "_partid" which is exported into the GLB as the
    custom attribute "_PARTID". Godot reads the region IDs from the Anatomy UV channel.
  * Rigged forms get RIG_<name>, a 3-8 bone spine chain on the body long axis, explicit
    smooth skin weights and a 25 frame (24 fps) looping "swim" action.  First and last
    keyframes are identical, amplitude grows toward the tail, phase travels head -> tail.

Usage (from a shell):
  blender.exe --background --factory-startup --python blender/export_scripts/build_creatures.py
  Optional args after "--":  --only name1,name2   --verbose

Outputs:
  assets/creatures/<name>.glb
  blender/creatures/<name>.blend
  assets/creatures/manifest.json
"""

import bpy
import bmesh
import json
import math
import os
import re
import struct
import sys
import time
import traceback

import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

# --------------------------------------------------------------------------------------
# Paths / constants
# --------------------------------------------------------------------------------------
TAU = math.pi * 2.0
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSET_DIR = os.path.join(ROOT, "assets", "creatures")
BLEND_DIR = os.path.join(ROOT, "blender", "creatures")
MANIFEST_PATH = os.path.join(ASSET_DIR, "manifest.json")

TARGET_DIM = 1.0                      # longest bbox dimension of a finished base mesh (m)
MIN_GLB_BYTES = 3000                  # contract: every GLB must be > 3 KB
TRIS_TARGET_MIN = 800
TRIS_TARGET_MAX = 3000
TRIS_HARD_MAX = 4000

MAT_BASE = (0.72, 0.72, 0.74, 1.0)
MAT_ROUGH = 0.45
MAT_METAL = 0.0

FPS = 24
LOOP_FRAMES = 25                      # 24 frame loop @24fps (frames 1..25 -> 1.0 s)


# --------------------------------------------------------------------------------------
# Part tag registry.  Stable integer ids written into the "_partid" attribute.
# --------------------------------------------------------------------------------------
PART_GROUPS = (
    ["body", "fin_caudal", "fin_dorsal", "fin_pectoral_l", "fin_pectoral_r",
     "fin_pelvic", "fin_anal"]
    + ["tentacle_%02d" % i for i in range(24)]
    + ["limb_%02d" % i for i in range(26)]
    + ["stalk", "blades"]
)
PART_ID = {name: i for i, name in enumerate(PART_GROUPS)}


def part_id(group):
    if group not in PART_ID:
        raise KeyError("unknown part group %r" % group)
    return PART_ID[group]


# --------------------------------------------------------------------------------------
# Small math helpers
# --------------------------------------------------------------------------------------
def clamp(x, a, b):
    return a if x < a else (b if x > b else x)


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(t):
    t = clamp(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def sgnpow(v, p):
    """signed power, used for superellipse cross sections"""
    return math.copysign(abs(v) ** p, v)


def axis_vec(axis, coord):
    a = axis.upper()
    if a == "Y":
        return (0.0, coord, 0.0)
    if a == "Z":
        return (0.0, 0.0, coord)
    return (coord, 0.0, 0.0)


# --------------------------------------------------------------------------------------
# 2D polygon triangulation (ear clipping) -- used for fins / flat blades
# --------------------------------------------------------------------------------------
def _poly_area(poly):
    s = 0.0
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        s += x1 * y2 - x2 * y1
    return s * 0.5


def _pt_in_tri(p, a, b, c):
    d1 = (p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1])
    d2 = (p[0] - c[0]) * (b[1] - c[1]) - (b[0] - c[0]) * (p[1] - c[1])
    d3 = (p[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (p[1] - a[1])
    has_neg = (d1 < 0) or (d2 < 0) or (d3 < 0)
    has_pos = (d1 > 0) or (d2 > 0) or (d3 > 0)
    return not (has_neg and has_pos)


def earcut(poly):
    """Triangulate a simple 2D polygon.  Returns list of (i0,i1,i2) index triples."""
    n = len(poly)
    if n < 3:
        return []
    idx = list(range(n))
    if _poly_area(poly) < 0.0:
        idx.reverse()
    tris = []
    guard = 0
    while len(idx) > 3 and guard < 20000:
        guard += 1
        cut = False
        m = len(idx)
        for i in range(m):
            i0 = idx[(i - 1) % m]
            i1 = idx[i]
            i2 = idx[(i + 1) % m]
            a, b, c = poly[i0], poly[i1], poly[i2]
            cross = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if cross <= 1e-12:
                continue
            inside = False
            for j in idx:
                if j == i0 or j == i1 or j == i2:
                    continue
                if _pt_in_tri(poly[j], a, b, c):
                    inside = True
                    break
            if inside:
                continue
            tris.append((i0, i1, i2))
            del idx[i]
            cut = True
            break
        if not cut:
            # degenerate input: fall back to a fan so we still emit a watertight-ish surface
            for k in range(1, len(idx) - 1):
                tris.append((idx[0], idx[k], idx[k + 1]))
            return tris
    if len(idx) == 3:
        tris.append((idx[0], idx[1], idx[2]))
    return tris


def blade(outline, mapfn):
    """Flat (zero thickness) blade from a 2D outline.  mapfn(a, b) -> (x, y, z)."""
    verts = [mapfn(a, b) for (a, b) in outline]
    return verts, earcut(outline)


def ortho_frame(u, v):
    u = Vector(u).normalized()
    v = Vector(v)
    v = v - u * v.dot(u)
    if v.length < 1e-9:
        v = Vector((0.0, 0.0, 1.0)) - u * u.z
        if v.length < 1e-9:
            v = Vector((0.0, 1.0, 0.0))
    return u, v.normalized()


def blade_plane(outline, origin, u_axis, v_axis):
    """Blade placed on a plane: origin + u_axis*a + v_axis*b."""
    o = Vector(origin)
    u, v = ortho_frame(u_axis, v_axis)
    return blade(outline, lambda a, b: tuple(o + u * a + v * b))


# --------------------------------------------------------------------------------------
# Swept surfaces
# --------------------------------------------------------------------------------------
def ring_xz(x0, y, rx, rz_top, rz_bot, z0, segs, exp=2.0):
    """A cross-section ring in the XZ plane at a given Y, X centred on x0.

    rz_top / rz_bot allow an asymmetric (belly) profile.  exp==2 is an ellipse,
    exp>2 gives a boxy superellipse cross section (boxfish, crab carapace...).
    """
    p = 2.0 / exp
    pts = []
    for k in range(segs):
        a = TAU * k / segs
        ca = math.cos(a)
        sa = math.sin(a)
        if exp != 2.0:
            px = sgnpow(ca, p)
            pz = sgnpow(sa, p)
        else:
            px = ca
            pz = sa
        rz = rz_top if sa >= 0.0 else rz_bot
        pts.append((x0 + rx * px, y, z0 + rz * pz))
    return pts


def sweep_rings(rings, pole_start=None, pole_end=None, cap_start=True, cap_end=True):
    """Bridge equal-length rings into a quad tube.  End caps are pole fans."""
    nseg = len(rings[0])
    verts = []
    faces = []
    for r in rings:
        verts.extend(r)
    for i in range(len(rings) - 1):
        for k in range(nseg):
            a = i * nseg + k
            b = i * nseg + (k + 1) % nseg
            c = (i + 1) * nseg + (k + 1) % nseg
            d = (i + 1) * nseg + k
            faces.append((a, b, c, d))
    if cap_start:
        if pole_start is None:
            r = rings[0]
            ctr = (sum(p[0] for p in r) / nseg,
                   sum(p[1] for p in r) / nseg,
                   sum(p[2] for p in r) / nseg)
        else:
            ctr = pole_start
        ci = len(verts)
        verts.append(ctr)
        for k in range(nseg):
            faces.append((ci, (k + 1) % nseg, k))
    if cap_end:
        off = (len(rings) - 1) * nseg
        if pole_end is None:
            r = rings[-1]
            ctr = (sum(p[0] for p in r) / nseg,
                   sum(p[1] for p in r) / nseg,
                   sum(p[2] for p in r) / nseg)
        else:
            ctr = pole_end
        ci = len(verts)
        verts.append(ctr)
        for k in range(nseg):
            faces.append((ci, off + k, off + (k + 1) % nseg))
    return verts, faces


def sweep_body(stations, segs, exp=2.0, head_ext=0.012, tail_ext=0.012,
               flat_caps=False):
    """Sweep elliptical/superelliptical sections along Y.

    stations: list of (x0, y, rx, rz_top, rz_bot, z0), ordered head (+Y) -> tail (-Y).
    """
    rings = [ring_xz(*st, segs, exp) for st in stations]
    if flat_caps:
        return sweep_rings(rings)
    x_h, y_h, _, _, _, z_h = stations[0]
    x_t, y_t, _, _, _, z_t = stations[-1]
    return sweep_rings(rings,
                       pole_start=(x_h, y_h + head_ext, z_h),
                       pole_end=(x_t, y_t - tail_ext, z_t))


def sweep_path(path, radii_a, radii_b=None, segs=8, head_ext=0.5, tail_ext=0.7):
    """Tube swept along an arbitrary 3D poly-line with parallel-transported frames.

    radii_a: radius along the transported frame normal (roughly vertical).
    radii_b: radius along the binormal (roughly lateral); None = circular tube.
    """
    n = len(path)
    if radii_b is None:
        radii_b = radii_a
    pts = [Vector(p) for p in path]
    tangents = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-9:
            t = Vector((0.0, 1.0, 0.0))
        tangents.append(t.normalized())
    ref = Vector((0.0, 0.0, 1.0))
    if abs(tangents[0].dot(ref)) > 0.95:
        ref = Vector((0.0, 1.0, 0.0))
    nrm = (ref - tangents[0] * ref.dot(tangents[0]))
    if nrm.length < 1e-9:
        nrm = Vector((1.0, 0.0, 0.0))
    nrm.normalize()
    rings = []
    for i in range(n):
        t = tangents[i]
        nrm = nrm - t * nrm.dot(t)
        if nrm.length < 1e-9:
            nrm = Vector((1.0, 0.0, 0.0)) - t * t.x
            if nrm.length < 1e-9:
                nrm = Vector((0.0, 1.0, 0.0)) - t * t.y
        nrm.normalize()
        binm = t.cross(nrm)
        if binm.length < 1e-9:
            binm = Vector((1.0, 0.0, 0.0))
        binm.normalize()
        ra = radii_a[i]
        rb = radii_b[i]
        ring = []
        for k in range(segs):
            a = TAU * k / segs
            p = pts[i] + nrm * (ra * math.cos(a)) + binm * (rb * math.sin(a))
            ring.append((p.x, p.y, p.z))
        rings.append(ring)
    ps = tuple(pts[0] - tangents[0] * (radii_a[0] * head_ext))
    pe = tuple(pts[-1] + tangents[-1] * (radii_a[-1] * tail_ext))
    return sweep_rings(rings, pole_start=ps, pole_end=pe)


def grid_surface(nu, nv, fn, close_u=False):
    """Parametric (u,v) grid -> quad surface.  fn(u, v) -> (x, y, z)."""
    verts = []
    faces = []
    nu_pts = nu if close_u else nu
    for j in range(nv):
        v = j / (nv - 1.0)
        for i in range(nu_pts):
            u = (i / (nu - 1.0)) if not close_u else (i / float(nu))
            verts.append(tuple(fn(u, v)))
    cols = nu_pts
    for j in range(nv - 1):
        for i in range(cols - (0 if close_u else 1)):
            i2 = (i + 1) % cols
            a = j * cols + i
            b = j * cols + i2
            c = (j + 1) * cols + i2
            d = (j + 1) * cols + i
            faces.append((a, b, c, d))
    return verts, faces


def uv_sphere(center, rx, ry, rz, segs=10, rings=5):
    """Lat-long ellipsoid, Z up."""
    cx, cy, cz = center
    verts = [(cx, cy, cz + rz)]
    for j in range(1, rings):
        phi = math.pi * j / rings
        sp = math.sin(phi)
        cp = math.cos(phi)
        for k in range(segs):
            a = TAU * k / segs
            verts.append((cx + rx * sp * math.cos(a),
                          cy + ry * sp * math.sin(a),
                          cz + rz * cp))
    verts.append((cx, cy, cz - rz))
    faces = []
    for k in range(segs):
        faces.append((0, 1 + (k + 1) % segs, 1 + k))
    for j in range(rings - 2):
        base = 1 + j * segs
        nxt = base + segs
        for k in range(segs):
            k2 = (k + 1) % segs
            faces.append((base + k, base + k2, nxt + k2, nxt + k))
    last = len(verts) - 1
    base = 1 + (rings - 2) * segs
    for k in range(segs):
        faces.append((last, base + k, base + (k + 1) % segs))
    return verts, faces


# --------------------------------------------------------------------------------------
# UV0 layout ("skin sheet")
# --------------------------------------------------------------------------------------
# UV0 is a *semantic* unwrap, not a texture atlas.  It is deliberately split into two bands
# so a Godot shader can tell a fin from a body with a single smoothstep on uv.y:
#
#   body / head / eyes        uv.y in [0.00 .. 0.70]
#       uv.x = 0 at the head end, 1 at the tail end
#       uv.y = 0.00 at the dorsal ridge, 0.175 on the +X flank, 0.35 on the belly,
#              0.525 on the -X flank, 0.70 back at the dorsal ridge (seam)
#       the mirror of a point at (u, v) is (u, 0.70 - v)
#       eyeballs are mapped to a tiny disc around their own body uv so that painting a
#       dark disc at (eye_u, eye_v) colours both the eye geometry and the socket.
#
#   fins / tentacles / limbs  uv.y in [0.78 .. 1.00]
#       each part gets its own planar (or tubular) 0..1 unwrap inside that band.
#
# The per-asset eye uv is written to the manifest ("uv_eye") so the shader can place the eye
# without any per-species constant.
UV_BODY_V = 0.70
UV_FIN_V0 = 0.78
UV_FIN_V1 = 0.995
UV_EYE_PATCH = 0.028          # size of the eyeball uv disc, in uv units


def _islands(n_verts, edges):
    """Connected components from an edge list -> list of sorted vertex index lists."""
    parent = list(range(n_verts))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for (a, b) in edges:
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[rb] = ra
    groups = {}
    for i in range(n_verts):
        groups.setdefault(find(i), []).append(i)
    return list(groups.values())


def _pca(co):
    """co: (n,3) float array -> (mean, sorted axes (3,3) descending variance, variances)."""
    c = co - co.mean(axis=0)
    cov = (c.T @ c) / max(1, len(co) - 1)
    vals, vecs = np.linalg.eigh(cov)          # ascending eigenvalues
    order = np.argsort(vals)[::-1]
    vals = vals[order]
    vecs = vecs[:, order]
    # deterministic sign: keep the axis pointing towards +Z / +Y / +X when possible
    for k in range(3):
        v = vecs[:, k]
        for ref in (np.array([0.0, 0.0, 1.0]), np.array([0.0, 1.0, 0.0]), np.array([1.0, 0.0, 0.0])):
            if abs(float(v @ ref)) > 0.25:
                if float(v @ ref) < 0.0:
                    vecs[:, k] = -v
                break
    return co.mean(axis=0), vecs, vals


class BodyFrame(object):
    """Cylindrical projection frame fitted to the main body island."""

    def __init__(self, co, axis_hint=None):
        self.mean, self.axes, self.vals = _pca(co)
        # use the world axis with the largest extent: keeps fish u running head -> tail.
        # axis_hint (the rig's spine axis) wins when it spans a comparable extent, so vertical
        # forms such as the seahorse still get u running from the head down the body.
        ext = co.max(axis=0) - co.min(axis=0)
        axis = int(np.argmax(ext))
        hint = {"X": 0, "Y": 1, "Z": 2}.get(str(axis_hint).upper(), None)
        hint_used = False
        if hint is not None and ext[hint] > 0.45 * ext[axis]:
            axis = hint
            hint_used = True
        self.axis = axis
        lo, hi = float(co[:, axis].min()), float(co[:, axis].max())
        # u = 0 at the head: prefer the end with a larger world +Y (all forms face +Y)
        other = 1 if axis != 1 else 0
        lo_sel = co[co[:, axis] <= lo + (hi - lo) * 0.08]
        hi_sel = co[co[:, axis] >= hi - (hi - lo) * 0.08]
        lo_y = float(lo_sel[:, 1].mean()) if len(lo_sel) else 0.0
        hi_y = float(hi_sel[:, 1].mean()) if len(hi_sel) else 0.0
        # u = 0 at the head.  add_rig() puts the head at the +axis end, so when the rig axis
        # hint was used that is authoritative (seahorse: head at +Z).  Otherwise every
        # creature faces world +Y and the end sitting further towards +Y is the head end.
        self.flip = True if hint_used else (hi_y >= lo_y)
        self.lo, self.hi = lo, hi
        # perpendicular basis: e2 points "up" (dorsal), e1 = axis x e2
        up = np.zeros(3)
        up[2 if axis != 2 else 1] = 1.0
        along = np.zeros(3)
        along[axis] = 1.0
        e2 = up - along * float(up @ along)
        e2 /= max(1e-9, np.linalg.norm(e2))
        e1 = np.cross(along, e2)
        e1 /= max(1e-9, np.linalg.norm(e1))
        self.e1, self.e2 = e1, e2
        # centre line: mean of the cross-section per bin -> follow bent bodies (eels)
        self.nbins = 40
        self.centres = np.zeros((self.nbins, 3))
        idx = np.clip(((co[:, axis] - lo) / max(1e-9, hi - lo) * (self.nbins - 1)), 0, self.nbins - 1)
        for b in range(self.nbins):
            sel = co[np.floor(idx + 0.5).astype(int) == b]
            if len(sel):
                self.centres[b] = sel.mean(axis=0)
        # interpolate empty bins
        known = [b for b in range(self.nbins) if np.any(self.centres[b])]
        for b in range(self.nbins):
            if b in known:
                continue
            nearest = min(known, key=lambda k: abs(k - b)) if known else 0
            self.centres[b] = self.centres[nearest]

    def project(self, co):
        """-> (u, v) with u in [0,1] (0 = head) and v in [0,1] (0 = dorsal, 0.5 = belly)."""
        co = np.atleast_2d(np.asarray(co, dtype=np.float64))
        t = (co[:, self.axis] - self.lo) / max(1e-9, self.hi - self.lo)
        t = np.clip(t, 0.0, 1.0)
        u = np.clip(1.0 - t if self.flip else t, 0.0, 1.0)
        idx = np.clip(np.floor(t * (self.nbins - 1) + 0.5).astype(int), 0, self.nbins - 1)
        d = co - self.centres[idx]
        a1 = d @ self.e1
        a2 = d @ self.e2
        v = (np.arctan2(a1, a2) / TAU) % 1.0
        return u, v


def bake_contact(me):
    """Cosine-weighted visibility at each vertex. No texture cost in schools."""
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])
    extent = max(max(v.co[i] for v in me.vertices) - min(v.co[i] for v in me.vertices)
                 for i in range(3))
    reach = extent * .082
    directions = []
    for i in range(20):
        r = math.sqrt((i + .5) / 20)
        phi = i * 2.39996323
        directions.append(Vector((r * math.cos(phi), r * math.sin(phi), math.sqrt(1 - r*r))))
    shade = []
    for v in me.vertices:
        n = v.normal
        if n.length_squared < .001:
            shade.append(0.0)
            continue
        rotation = n.to_track_quat('Z', 'Y')
        origin = v.co + n * (extent * .00035)
        total = 0.0
        for d in directions:
            hit = tree.ray_cast(origin, rotation @ d, reach)[3]
            if hit is not None:
                total += 1.0 - hit / reach
        shade.append(min(.92, total / len(directions)))
    return shade


def _apply_uv(me, uvs, regions):
    uvs = np.clip(np.asarray(uvs, dtype=np.float64), 0.0, 1.0)
    layer = me.uv_layers.new(name="UVMap")
    flat = np.zeros(len(me.loops) * 2, dtype=np.float32)
    for loop in me.loops:
        vi = loop.vertex_index
        flat[loop.index * 2] = uvs[vi, 0]
        flat[loop.index * 2 + 1] = uvs[vi, 1]
    # Split the dorsal seam at the polygon level. A 0.69 -> 0.01 interpolation
    # would otherwise put a strip of belly pigment on the back.
    for poly in me.polygons:
        indices = [2 * i + 1 for i in poly.loop_indices]
        vs = flat[indices]
        if max(vs) <= UV_BODY_V + 1e-5 and max(vs) - min(vs) > UV_BODY_V * 0.5:
            for i in indices:
                if flat[i] < UV_BODY_V * 0.5:
                    flat[i] = UV_BODY_V
    layer.data.foreach_set("uv", flat)
    # A second UV set survives both GLTF skinning and MultiMesh conversion.
    # 0 body, 1-6 fins, 7 limbs, 8 iris, 9 pupil, 10 shell, 11 relief.
    # glTF flips V, so Godot receives visibility in UV2.y (1 for open surfaces).
    occlusion = bake_contact(me)
    detail = me.uv_layers.new(name="Anatomy")
    for loop in me.loops:
        detail.data[loop.index].uv = (regions[loop.vertex_index] / 16.0, occlusion[loop.vertex_index])


def _solidify_open_sheets(bm, vert_group):
    """Give every open (boundary-having) loose part a small thickness.

    Flat fins, wing membranes and fringe sheets are modelled as single-sided sheets.  A sheet
    with zero thickness reads as a paper cut-out, so it is solidified into a thin double sided
    slab.  Closed shells (bodies, tubes) are left untouched.

    All islands are collected *before* any geometry is added: solidify() appends faces and an
    ongoing bm.faces iteration would otherwise keep visiting them.
    """
    bm.faces.ensure_lookup_table()
    unseen = set(bm.faces)
    islands = []
    while unseen:
        seed = unseen.pop()
        comp = [seed]
        stack = [seed]
        while stack:
            cur = stack.pop()
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf in unseen:
                        unseen.discard(nf)
                        comp.append(nf)
                        stack.append(nf)
        islands.append(comp)
    jobs = []
    for comp in islands:
        open_edges = 0
        for c in comp:
            for e in c.edges:
                if len(e.link_faces) < 2:
                    open_edges += 1
                    break
            if open_edges:
                break
        if not open_edges:
            continue
        co = np.array([tuple(v.co) for v in set(vv for c in comp for vv in c.verts)])
        if len(co) < 3:
            continue
        extent = float(np.max(co.max(axis=0) - co.min(axis=0)))
        thick = min(0.0035, max(0.0007, 0.006 * extent))
        jobs.append((comp, thick))
    # At a sharp fold Blender's miter can displace a single tip by half a
    # body length. Preserve source coordinates across extrusion and limit
    # the displacement relative to each island's requested wall thickness.
    original = bm.verts.layers.float_vector.new("sheet_origin")
    limit = bm.verts.layers.float.new("sheet_limit")
    for comp, thick in jobs:
        for face in comp:
            for vert in face.verts:
                vert[original] = vert.co
                vert[limit] = 2.0 * thick
        bmesh.ops.solidify(bm, geom=list(comp), thickness=thick)
    for vert in bm.verts:
        if vert[limit] > 0:
            delta = vert.co - vert[original]
            if delta.length > vert[limit]:
                vert.co = vert[original] + delta.normalized() * vert[limit]
    bm.verts.layers.float_vector.remove(original)
    bm.verts.layers.float.remove(limit)
    return len(jobs)


def compute_uvs(verts, edges, islands, vert_group, body_frame, uv_override=None):
    """Assign UV0 to every vertex.

    Returns (uvs, landmarks) where landmarks is a dict ready for the manifest.
    """
    n = len(verts)
    uvs = np.zeros((n, 2), dtype=np.float64)
    co = np.asarray(verts, dtype=np.float64)
    have_override = np.zeros(n, dtype=bool)
    if uv_override is not None:
        for i in range(min(n, len(uv_override))):
            uv = uv_override[i]
            if uv is not None:
                uvs[i, 0] = uv[0]
                uvs[i, 1] = uv[1]
                have_override[i] = True

    # main body island = largest island of the "body" group
    body_islands = [isl for isl in islands
                    if any(vert_group[i] == "body" for i in isl[:1])]
    main = max(body_islands, key=len) if body_islands else None
    main_set = set(main) if main else set()
    body_extent = 0.0
    if main is not None:
        bco = co[main]
        body_extent = float(np.max(bco.max(axis=0) - bco.min(axis=0)))

    fin_groups = set(["fin_caudal", "fin_dorsal", "fin_pectoral_l", "fin_pectoral_r",
                      "fin_pelvic", "fin_anal", "stalk", "blades"])
    eye_centres = []
    for isl in islands:
        g = vert_group[isl[0]]
        ico = co[isl]
        if all(have_override[i] for i in isl):
            # part supplied explicit uv0 at build time (rayed fins): keep it
            continue
        if isl is main or (main is not None and set(isl) == main_set):
            # main body: cylindrical skin sheet
            u, v = body_frame.project(ico)
            uvs[isl, 0] = u
            uvs[isl, 1] = v * UV_BODY_V
            continue
        extent = float(np.max(ico.max(axis=0) - ico.min(axis=0))) if len(ico) else 0.0
        small_body_part = (g == "body" and main is not None
                           and len(isl) <= 64 and extent <= 0.30 * max(body_extent, 1e-6))
        if small_body_part:
            # eyeball / horn / tiny nub: keep it inside the body band, mapped as a small disc
            # around the uv position of its own centre so eye paint lands on it.
            c = ico.mean(axis=0)
            cu, cv = body_frame.project(c.reshape(1, 3))
            cu, cv = float(cu[0]), float(cv[0]) * UV_BODY_V
            _mean, axes, _vals = _pca(ico)
            loc = (ico - c) @ axes[:, :2]
            r = max(1e-6, float(np.max(np.abs(loc))) * 1.02)
            half = UV_EYE_PATCH * 0.5
            uvs[isl, 0] = cu + loc[:, 0] / r * half
            uvs[isl, 1] = cv + loc[:, 1] / r * half
            if g == "body" and len(isl) >= 20:
                eye_centres.append((cu, cv))
            continue
        # appendage band
        _mean, axes, vals = _pca(ico)
        loc = (ico - _mean) @ axes
        tube_like = (vals[2] > 1e-12 and vals[1] / max(vals[2], 1e-12) < 0.45)
        if tube_like:
            along = loc[:, 0]
            rng = max(1e-9, float(along.max() - along.min()))
            ang = (np.arctan2(loc[:, 2], loc[:, 1]) / TAU) % 1.0
            uu = (along - along.min()) / rng
            vv = ang
        else:
            ext = np.maximum(1e-9, loc.max(axis=0) - loc.min(axis=0))
            uu = (loc[:, 0] - loc[:, 0].min()) / ext[0]
            vv = (loc[:, 1] - loc[:, 1].min()) / ext[1]
        uvs[isl, 0] = 0.008 + uu * 0.984
        uvs[isl, 1] = UV_FIN_V0 + vv * (UV_FIN_V1 - UV_FIN_V0)

    landmarks = {}
    if eye_centres:
        # left eye = the one on the +X flank -> uv.y < UV_BODY_V/2
        left = min(eye_centres, key=lambda p: abs(p[1] - UV_BODY_V * 0.25))
        landmarks["uv_eye"] = [round(left[0], 4), round(left[1], 4)]
        landmarks["uv_eye_mirror"] = [round(left[0], 4), round(UV_BODY_V - left[1], 4)]
    landmarks["uv_body_v"] = UV_BODY_V
    landmarks["uv_fin_v"] = [UV_FIN_V0, UV_FIN_V1]
    return uvs, landmarks


# --------------------------------------------------------------------------------------
# Builder: collects loose-part objects for one creature
# --------------------------------------------------------------------------------------
class Builder(object):
    def __init__(self, name):
        self.name = name
        self.mesh_name = name  # Atlas builders temporarily replace name with the shared body plan.
        self.parts = []          # list of (group, obj, part_id, uv_override)
        self.thicken_open_sheets = True
        self.final_groups = []
        self.uv_info = {}
        self._body_kd = None
        self._body_pts = None

    def add(self, group, verts, faces, smooth=True, uvs=None, region=None):
        if not verts or not faces:
            return None
        pid = part_id(group)
        me = bpy.data.meshes.new("tmp_%s_%02d" % (group, len(self.parts)))
        me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
        me.validate(verbose=False)
        me.update()
        if len(me.polygons) != len(faces):
            raise RuntimeError("%s/%s: %d of %d faces were invalid" %
                               (self.name, group, len(me.polygons), len(faces)))
        for p in me.polygons:
            p.use_smooth = bool(smooth)
        ob = bpy.data.objects.new("part_%02d_%s" % (len(self.parts), group), me)
        bpy.context.scene.collection.objects.link(ob)
        vg = ob.vertex_groups.new(name=group)
        vg.add(list(range(len(me.vertices))), 1.0, 'REPLACE')
        at = me.attributes.new(name="_partid", type='FLOAT', domain='POINT')
        at.data.foreach_set("value", [float(pid)] * len(me.vertices))
        ob["region"] = min(pid, 7) if region is None else region
        self.parts.append((group, ob, pid, uvs))
        return ob

    # Shared primitives for the species-specific builders.
    def oval(self, centre, radii, group="body", region=None, segs=8, rings=4):
        self.add(group, *uv_sphere(centre, *radii, segs, rings), region=region)

    def tube(self, path, radii, group="body", region=None, segs=6, widths=None):
        self.add(group, *sweep_path(path, radii, widths, segs=segs), region=region)

    def grid(self, group, nu, nv, fn, closed=False, region=None):
        self.add(group, *grid_surface(nu, nv, fn, close_u=closed), region=region)

    def loft(self, sections, segs=20, exponent=2.0, group="body"):
        # Sections run nose to tail as (y, half-width, dorsal height, ventral height, z).
        self.add(group, *sweep_body([(0.0,) + row for row in sections], segs, exp=exponent))

    def reshape(self, transform):
        for group, obj, _, _ in self.parts:
            for point in obj.data.vertices:
                point.co = transform(group, obj["region"], *point.co)
            obj.data.update()
        self._body_kd = None
        self._body_pts = None

    # ----- body surface helper (fins attach to it) -------------------------------------
    def body_surface(self):
        """KD-tree of the main body vertices, used to glue fin roots to the surface."""
        if self._body_kd is not None:
            return self._body_kd
        from mathutils import kdtree
        pts = None
        best = -1
        for (group, ob, _pid, _uv) in self.parts:
            if group != "body":
                continue
            if len(ob.data.vertices) > best:
                best = len(ob.data.vertices)
                pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
        if not pts:
            self._body_kd = False
            return False
        kd = kdtree.KDTree(len(pts))
        for i, p in enumerate(pts):
            kd.insert(p, i)
        kd.balance()
        self._body_kd = kd
        self._body_pts = pts
        return kd

    def body_centre(self):
        if not self._body_pts:
            return Vector((0.0, 0.0, 0.0))
        c = Vector((0.0, 0.0, 0.0))
        for p in self._body_pts:
            c += p
        return c / float(len(self._body_pts))

    # ----- merge all islands into the final mesh --------------------------------------
    def finish(self, object_name):
        if not self.parts:
            raise RuntimeError("%s: no parts were built" % self.name)
        verts = []
        faces = []
        smooth = []
        group_verts = {}
        uv_override = []
        regions = []
        for (group, ob, pid, uvs) in self.parts:
            me = ob.data
            off = len(verts)
            regions.extend([ob["region"]] * len(me.vertices))
            verts.extend(tuple(ob.matrix_world @ v.co) for v in me.vertices)
            for poly in me.polygons:
                faces.append(tuple(i + off for i in poly.vertices))
                smooth.append(poly.use_smooth)
            group_verts.setdefault(group, []).extend(range(off, len(verts)))
            if uvs is not None and len(uvs) == len(me.vertices):
                uv_override.extend([(float(u), float(w)) for (u, w) in uvs])
            else:
                uv_override.extend([None] * len(me.vertices))

        me = bpy.data.meshes.new(object_name)
        me.from_pydata(verts, [], faces)
        me.validate(verbose=False)
        me.update()
        if len(me.polygons) != len(faces):
            raise RuntimeError("%s: merged mesh lost faces (%d/%d)" %
                               (self.name, len(me.polygons), len(faces)))
        for p, sm in zip(me.polygons, smooth):
            p.use_smooth = sm

        # consistent outward normals per island
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.update()

        # per-vertex part group, in the vertex order the mesh currently has
        n0 = len(me.vertices)
        vert_group = [None] * n0
        for group, idxs in group_verts.items():
            for i in idxs:
                vert_group[i] = group

        # weld parts that were authored as adjacent shells (top/bottom/rim of a carapace,
        # turtle shell halves, ...) so they are recognised as one closed part, not as three
        # open sheets that each need a thickness.
        bm = bmesh.new()
        bm.from_mesh(me)
        lay = bm.verts.layers.int.new("partgrp")
        region = bm.verts.layers.int.new("anatomy")
        lay_u = bm.verts.layers.float.new("uvu")
        lay_v = bm.verts.layers.float.new("uvv")
        lay_h = bm.verts.layers.int.new("hasuv")
        for v in bm.verts:
            v[lay] = part_id(vert_group[v.index])
            v[region] = regions[v.index]
            uv = uv_override[v.index] if v.index < len(uv_override) else None
            v[lay_u] = 0.0 if uv is None else uv[0]
            v[lay_v] = 0.0 if uv is None else uv[1]
            v[lay_h] = 0 if uv is None else 1
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=3e-5)
        bm.verts.ensure_lookup_table()
        vert_group = [PART_GROUPS[v[lay]] for v in bm.verts]
        uv_override = [(v[lay_u], v[lay_v]) if v[lay_h] else None for v in bm.verts]
        bm.to_mesh(me)
        bm.free()
        me.update()

        # give open sheets (flat fins, membranes, fringes) a real thickness
        if self.thicken_open_sheets:
            bm = bmesh.new()
            bm.from_mesh(me)
            _solidify_open_sheets(bm, vert_group)
            bm.to_mesh(me)
            bm.free()
            me.update()

        # rebuild islands + per-vertex groups (solidify appends verts at the end)
        n = len(me.vertices)
        edges = [(e.vertices[0], e.vertices[1]) for e in me.edges]
        islands = _islands(n, edges)
        group_per_island = []
        old_n = len(vert_group)
        for isl in islands:
            known = [vert_group[i] for i in isl if i < old_n and vert_group[i] is not None]
            if not known:
                raise RuntimeError("%s: solidify reordered vertices" % self.name)
            group_per_island.append(max(set(known), key=known.count))
        vert_group2 = [None] * n
        for isl, g in zip(islands, group_per_island):
            for i in isl:
                vert_group2[i] = g

        # UV0: body sheet + appendage band + eye patches
        body_frame = None
        body_islands = [isl for isl, g in zip(islands, group_per_island) if g == "body"]
        if body_islands:
            main = max(body_islands, key=len)
            co = np.array([tuple(me.vertices[i].co) for i in main], dtype=np.float64)
            body_frame = BodyFrame(co, getattr(self, "axis_hint", None))
        uvs, uv_info = compute_uvs([tuple(v.co) for v in me.vertices], edges, islands,
                                   vert_group2, body_frame, uv_override=uv_override)
        regions = [item.value for item in me.attributes["anatomy"].data]
        _apply_uv(me, uvs, regions)
        me.attributes.remove(me.attributes["anatomy"])

        # origin at bbox centre, longest dimension normalised to TARGET_DIM
        xs = [v.co.x for v in me.vertices]
        ys = [v.co.y for v in me.vertices]
        zs = [v.co.z for v in me.vertices]
        cx = (min(xs) + max(xs)) * 0.5
        cy = (min(ys) + max(ys)) * 0.5
        cz = (min(zs) + max(zs)) * 0.5
        dim = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
        if dim <= 1e-9:
            raise RuntimeError("%s: degenerate mesh" % self.name)
        scale = TARGET_DIM / dim
        for v in me.vertices:
            v.co = ((v.co.x - cx) * scale,
                    (v.co.y - cy) * scale,
                    (v.co.z - cz) * scale)
        me.update()

        ob = bpy.data.objects.new(object_name, me)
        bpy.context.scene.collection.objects.link(ob)

        for g in sorted(set(group_per_island)):
            idxs = [i for i, gi in enumerate(vert_group2) if gi == g]
            vg = ob.vertex_groups.new(name=g)
            vg.add(idxs, 1.0, 'REPLACE')
        at = me.attributes.new(name="_partid", type='FLOAT', domain='POINT')
        at.data.foreach_set("value", [float(part_id(g)) for g in vert_group2])

        # the temporary island objects are no longer needed
        self.final_groups = sorted(set(group_per_island))
        self.uv_info = uv_info
        self.dims = ((max(xs) - min(xs)) * scale,
                     (max(ys) - min(ys)) * scale,
                     (max(zs) - min(zs)) * scale)
        for (_group, tmp, _pid, _uv) in self.parts:
            bpy.data.objects.remove(tmp, do_unlink=True)
        self.parts = []

        # single Principled BSDF material
        mat = bpy.data.materials.new("MAT_%s" % self.name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
            out = mat.node_tree.nodes.get("Material Output")
            if out is None:
                out = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
            mat.node_tree.links.new(bsdf.outputs[0], out.inputs[0])
        bsdf.inputs["Base Color"].default_value = MAT_BASE
        bsdf.inputs["Roughness"].default_value = MAT_ROUGH
        bsdf.inputs["Metallic"].default_value = MAT_METAL
        mat.use_backface_culling = False
        mat.diffuse_color = MAT_BASE
        me.materials.append(mat)
        return ob


# --------------------------------------------------------------------------------------
# Rig + swim animation
# --------------------------------------------------------------------------------------
# Body centre, shoulder and distal joint on each side. Keep the shell or
# trunk rigid. These use the same five-bone budget as the spine rigs.
FORELIMB_RIGS = {
    "sea_turtle": ("limb_00", "limb_01"),
    "hawksbill_turtle": ("limb_00", "limb_01"),
    "leatherback_turtle": ("limb_00", "limb_01"),
    "manta_ray": ("fin_pectoral_l", "fin_pectoral_r"),
    "california_sea_lion": ("fin_pectoral_l", "fin_pectoral_r"),
}
FLUKE_RIGS = {"whale", "dolphin", "sperm_whale", "humpback_whale", "orca", "dugong"}


def forelimb_weights(obj, name, arm_data):
    groups = {obj.vertex_groups[g].index for g in FORELIMB_RIGS[name]}
    vertices = [v for v in obj.data.vertices if any(g.group in groups for g in v.groups)]
    inner = min(abs(v.co.x) for v in vertices)
    outer = max(abs(v.co.x) for v in vertices)
    joint = inner + (outer-inner)*.52
    origin = sum((v.co for v in vertices if abs(v.co.x) < inner+.02), Vector())
    origin /= sum(abs(v.co.x) < inner+.02 for v in vertices)
    weights = {}
    for side, index in ((1, 1), (-1, 3)):
        for j, (start, end) in enumerate(((inner, joint), (joint, outer))):
            bone = arm_data.edit_bones["spine_%02d" % (index+j)]
            bone.head = (side*start, origin.y, origin.z)
            bone.tail = (side*end, origin.y, origin.z)
            if j:
                bone.parent = arm_data.edit_bones["spine_%02d" % index]
                bone.use_connect = True
        for v in vertices:
            x = v.co.x * side
            if x <= 0:
                continue
            lift = smoothstep(clamp((x-inner)/(outer-inner)*5, 0, 1))
            bend = smoothstep(clamp((x-joint)/(outer-inner)*3+.5, 0, 1))
            w = [1-lift, 0, 0, 0, 0]
            w[index], w[index+1] = lift*(1-bend), lift*bend
            weights[v.index] = w
    return weights


def add_rig(mesh_obj, name, cfg):
    """cfg = {"axis": "Y"|"Z", "bones": 3..8}.  Head is at the +axis end."""
    axis = cfg.get("axis", "Y").upper()
    nb = int(cfg.get("bones", 5))
    if not (3 <= nb <= 8):
        raise ValueError("%s: bone count %d outside 3..8" % (name, nb))
    me = mesh_obj.data
    coords = [getattr(v.co, axis.lower()) for v in me.vertices]
    a_min = min(coords)
    a_max = max(coords)
    if a_max - a_min < 1e-6:
        raise RuntimeError("%s: no extent along %s" % (name, axis))

    arm_data = bpy.data.armatures.new("ARM_%s" % name)
    rig = bpy.data.objects.new("RIG_%s" % name, arm_data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    seg = (a_max - a_min) / float(nb)
    bone_names = []
    for i in range(nb):
        c0 = a_max - i * seg
        c1 = a_max - (i + 1) * seg
        eb = arm_data.edit_bones.new("spine_%02d" % i)
        eb.head = axis_vec(axis, c0)
        eb.tail = axis_vec(axis, c1)
        eb.roll = 0.0
        bone_names.append(eb.name)
    limbs = forelimb_weights(mesh_obj, name, arm_data) if name in FORELIMB_RIGS else None
    bpy.ops.object.mode_set(mode='OBJECT')

    mesh_obj.parent = rig
    mesh_obj.matrix_parent_inverse = Matrix.Identity(4)
    mod = mesh_obj.modifiers.new("Armature", 'ARMATURE')
    mod.object = rig

    # smooth two-bone skin weights along the body axis
    centers = [(i + 0.5) / float(nb) for i in range(nb)]
    span = a_max - a_min
    buckets = {}
    for v in me.vertices:
        coord = getattr(v.co, axis.lower())
        t = (a_max - coord) / span
        t = clamp(t, 0.0, 1.0)
        ws = []
        for i in range(nb):
            w = max(0.0, 1.0 - abs(t - centers[i]) * nb)
            ws.append(w)
        if limbs is not None:
            ws = limbs.get(v.index, (1, 0, 0, 0, 0))
        s = sum(ws)
        if s <= 1e-9:
            ws = [0.0] * nb
            ws[min(nb - 1, int(t * nb))] = 1.0
            s = 1.0
        for i in range(nb):
            w = ws[i] / s
            if w > 1e-4:
                key = (i, round(w, 3))
                buckets.setdefault(key, []).append(v.index)
    for bn in bone_names:
        mesh_obj.vertex_groups.new(name=bn)
    for (i, w), idxs in buckets.items():
        mesh_obj.vertex_groups[bone_names[i]].add(idxs, w, 'REPLACE')
    return rig


def add_swim(rig, name, cfg):
    """Cyclic strokes in bone-local coordinates. Blender Z becomes Godot Y."""
    nb = int(cfg.get("bones", 5))
    frames = LOOP_FRAMES
    amp_root = 0.9 / float(nb) + 0.04
    arm = rig.data

    # Pitch a horizontal fluke, yaw a vertical tail.
    axes = []
    for i in range(nb):
        R = arm.bones["spine_%02d" % i].matrix_local.to_3x3()
        d = R.col[1].normalized()                     # bone direction (armature space)
        ax = d.cross(Vector((0, 0, 1)) if name in FLUKE_RIGS else Vector((1, 0, 0)))
        if name in FORELIMB_RIGS:
            ax = Vector((0, -1 if i in (1, 2) else 1, 0))
        if ax.length < 1e-6:
            ax = Vector((0.0, 0.0, 1.0))
        axes.append((R.transposed() @ ax.normalized()).normalized())

    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    rig.animation_data_create()
    bpy.ops.object.mode_set(mode='POSE')
    act = None
    for f in range(1, frames + 1):
        u = (f - 1) / float(frames - 1)
        for i in range(nb):
            pb = rig.pose.bones["spine_%02d" % i]
            pb.rotation_mode = 'QUATERNION'
            p = (i / float(nb - 1)) if nb > 1 else 1.0
            amp = amp_root * (0.12 + 0.88 * (p ** 1.6))
            ang = amp * math.sin(TAU * u - 0.5 * i)
            if name in FORELIMB_RIGS:
                stroke = .42 if name == "manta_ray" else .54
                ang = 0 if i == 0 else (stroke * math.sin(TAU*u) if i % 2 else
                                        .24*math.sin(TAU*u - 1.24))
            elif name in FLUKE_RIGS:
                ang = (.014 + .32 * p**2) * math.sin(TAU*u - i*.57)
            pb.rotation_quaternion = Quaternion(axes[i], ang)
            pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
        if act is None and rig.animation_data.action is not None:
            act = rig.animation_data.action
    bpy.ops.object.mode_set(mode='OBJECT')
    if act is None:
        raise RuntimeError("%s: no action was created" % name)
    act.name = "swim"
    act.use_fake_user = True
    if rig.animation_data.action.name != "swim":
        raise RuntimeError("%s: action name collision (%r)" %
                           (name, rig.animation_data.action.name))
    return act


# --------------------------------------------------------------------------------------
# Export / verification
# --------------------------------------------------------------------------------------
GLTF_BASE_KW = dict(
    export_format='GLB',
    use_selection=True,
    export_apply=False,              # required for skinned meshes
    export_yup=True,
    export_animations=True,
    export_anim_single_armature=True,
    export_anim_slide_to_zero=True,
    export_attributes=True,          # keep the "_PARTID" custom attribute
    export_optimize_animation_size=False,
    export_reset_pose_bones=True,
    export_materials='EXPORT',
    export_normals=True,
    export_texcoords=True,           # UV0 "skin sheet" -- required by the creature shader
    export_tangents=False,
    export_cameras=False,
    export_lights=False,
    export_extras=False,
    export_skins=True,
    export_def_bones=False,
    export_current_frame=False,
    export_frame_range=False,
)


def _gltf_props():
    return set(p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties)


def gltf_export(filepath, **overrides):
    """Call the glTF exporter, dropping any kwarg this Blender build rejects."""
    props = _gltf_props()
    kw = dict(GLTF_BASE_KW)
    kw.update(overrides)
    kw["filepath"] = filepath
    dropped = [k for k in kw if k not in props]
    for k in dropped:
        kw.pop(k)
    if dropped:
        print("WARN glTF exporter does not accept kwargs: %s" % ",".join(sorted(dropped)),
              flush=True)
    for _attempt in range(12):
        bad = [k for k in kw if k != "filepath" and k not in props]
        for k in bad:
            kw.pop(k, None)
        try:
            bpy.ops.export_scene.gltf(**kw)
            return dropped + bad
        except TypeError as exc:
            msg = str(exc)
            m = re.search(r"keyword \"?'?([A-Za-z_][A-Za-z0-9_]*)'?\"?", msg)
            if m and m.group(1) in kw:
                print("WARN dropping rejected glTF kwarg %r" % m.group(1), flush=True)
                kw.pop(m.group(1))
                dropped.append(m.group(1))
                continue
            raise
    raise RuntimeError("glTF export failed after dropping kwargs")


def export_selection(objs, path, anim):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    gltf_export(path, export_animations=bool(anim))


def parse_glb(path):
    """Cheap GLB header + JSON chunk check.  No import needed."""
    with open(path, "rb") as fh:
        data = fh.read()
    if len(data) < 20 or data[:4] != b"glTF":
        raise RuntimeError("not a binary glTF: %s" % path)
    version, total = struct.unpack("<II", data[4:12])
    if version != 2:
        raise RuntimeError("unexpected glTF version %d" % version)
    if total != len(data):
        raise RuntimeError("GLB length mismatch (%d vs %d)" % (total, len(data)))
    js = None
    off = 12
    while off + 8 <= len(data):
        clen, ctype = struct.unpack("<II", data[off:off + 8])
        chunk = data[off + 8:off + 8 + clen]
        off += 8 + clen
        if ctype == 0x4E4F534A:
            js = json.loads(chunk.decode("utf-8"))
    if js is None:
        raise RuntimeError("GLB has no JSON chunk: %s" % path)

    tris = 0
    verts = 0
    zmin = 1e30
    zmax = -1e30
    ymin = 1e30
    ymax = -1e30
    for m in js.get("meshes", []):
        for p in m.get("primitives", []):
            ia = p.get("indices")
            if ia is not None:
                tris += js["accessors"][ia]["count"] // 3
            pa = js["accessors"][p["attributes"]["POSITION"]]
            verts += pa["count"]
            if "min" in pa and "max" in pa:
                zmin = min(zmin, pa["min"][2])
                zmax = max(zmax, pa["max"][2])
                ymin = min(ymin, pa["min"][1])
                ymax = max(ymax, pa["max"][1])
    anims = [a.get("name", "") for a in js.get("animations", [])]
    custom_attrs = []
    has_uv = False
    for m in js.get("meshes", []):
        for p in m.get("primitives", []):
            if "TEXCOORD_0" in p.get("attributes", {}):
                has_uv = True
            for k in p.get("attributes", {}):
                if k.startswith("_") and k not in custom_attrs:
                    custom_attrs.append(k)
    return {
        "tris": tris,
        "verts": verts,
        "anims": anims,
        "skins": len(js.get("skins", [])),
        "materials": len(js.get("materials", [])),
        "nodes": len(js.get("nodes", [])),
        "zmin": zmin,
        "zmax": zmax,
        "ymin": ymin,
        "ymax": ymax,
        "custom_attrs": custom_attrs,
        "has_uv": has_uv,
        "json": js,
    }


# --------------------------------------------------------------------------------------
# Scene reset / asset build
# --------------------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    try:
        # do not litter blender/creatures with .blend1 backup files on re-runs
        bpy.context.preferences.filepaths.save_version = 0
    except Exception:
        pass
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.render.fps_base = 1.0
    sc.frame_start = 1
    sc.frame_end = LOOP_FRAMES
    sc.frame_current = 1
    try:
        sc.unit_settings.system = 'METRIC'
        sc.unit_settings.scale_length = 1.0
    except Exception:
        pass


def _safe_remove(path):
    try:
        if os.path.isfile(path):
            os.remove(path)
    except Exception:
        pass


def ensure_dirs():
    for d in (ASSET_DIR, BLEND_DIR):
        if not os.path.isdir(d):
            os.makedirs(d)


def _mesh_counts(ob):
    me = ob.data
    me.calc_loop_triangles()
    return len(me.loop_triangles), len(me.vertices)


def build_asset(spec, verbose=False):
    name = spec["name"]
    glb_path = os.path.join(ASSET_DIR, name + ".glb")
    blend_path = os.path.join(BLEND_DIR, name + ".blend")
    _safe_remove(glb_path)

    reset_scene()
    b = Builder(name)
    b.axis_hint = (spec.get("rig") or {}).get("axis")
    if "specialize" in spec:
        spec["specialize"](b, spec["fn"])
    else:
        spec["fn"](b)
    mesh = b.finish("MESH_" + name)

    rig = None
    cfg = spec.get("rig")
    if cfg:
        rig = add_rig(mesh, name, cfg)
        add_swim(rig, name, cfg)
        bpy.context.scene.frame_current = 1

    tris, verts = _mesh_counts(mesh)
    if tris < TRIS_TARGET_MIN or tris > TRIS_TARGET_MAX:
        print("WARN %s tris=%d outside target %d-%d" %
              (name, tris, TRIS_TARGET_MIN, TRIS_TARGET_MAX), flush=True)
    if tris > TRIS_HARD_MAX:
        raise RuntimeError("%s: %d tris exceeds hard ceiling %d" %
                           (name, tris, TRIS_HARD_MAX))

    objs = [mesh] + ([rig] if rig is not None else [])
    export_selection(objs, glb_path, anim=bool(cfg))

    size = os.path.getsize(glb_path)
    if size <= MIN_GLB_BYTES:
        raise RuntimeError("%s: GLB is only %d bytes" % (name, size))
    info = parse_glb(glb_path)
    if info["tris"] != tris:
        print("WARN %s: blender tris=%d glb tris=%d" % (name, tris, info["tris"]),
              flush=True)
    if info["materials"] != 1:
        raise RuntimeError("%s: expected 1 material in GLB, got %d" %
                           (name, info["materials"]))
    if not info["has_uv"]:
        raise RuntimeError("%s: GLB has no TEXCOORD_0 (UV0 is required by the shader)" % name)
    if cfg:
        if "swim" not in info["anims"]:
            raise RuntimeError("%s: GLB has no 'swim' animation (%r)" %
                               (name, info["anims"]))
        if info["skins"] != 1:
            raise RuntimeError("%s: expected 1 skin, got %d" % (name, info["skins"]))
    if info["zmin"] >= 0.0:
        print("WARN %s: head is not at glTF -Z (z range %.3f..%.3f)" %
              (name, info["zmin"], info["zmax"]), flush=True)

    # .blend copy of the same asset
    blend_ok = True
    try:
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    except Exception as exc:
        blend_ok = False
        print("WARN %s: could not save %s (%s)" % (name, blend_path, exc), flush=True)

    rec = {
        "name": name,
        "species_id": spec["species_id"],
        "body_plan": spec["body_plan"],
        "tris": tris,
        "verts": verts,
        "rig": bool(cfg),
        "anim": "swim" if cfg else None,
        "file": "assets/creatures/%s.glb" % name,
        "abs": glb_path,
        "bytes": size,
        "zmin": info["zmin"],
        "zmax": info["zmax"],
        "glb_anims": info["anims"],
        "custom_attrs": info["custom_attrs"],
        "blend_ok": blend_ok,
        "facing": bool(spec.get("facing", True)),
        "uv": True,
        "uv_eye": b.uv_info.get("uv_eye"),
        "uv_eye_mirror": b.uv_info.get("uv_eye_mirror"),
        "dims": b.dims,
    }
    if verbose:
        print("  GROUPS %s" % ",".join(b.final_groups), flush=True)
        print("  CHECK %s tris=%d verts=%d z=[%.3f..%.3f] uv=%s eye=%r "
              "dims=%.3f/%.3f/%.3f" %
              (name, tris, verts, info["zmin"], info["zmax"], info["has_uv"],
               b.uv_info.get("uv_eye"), b.dims[0], b.dims[1], b.dims[2]), flush=True)
    return rec


# --------------------------------------------------------------------------------------
# CLI + main
# --------------------------------------------------------------------------------------
def script_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    opts = {"only": None, "verbose": False}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--only" and i + 1 < len(argv):
            opts["only"] = set(x.strip() for x in argv[i + 1].split(",") if x.strip())
            i += 2
        elif a.startswith("--only="):
            opts["only"] = set(x.strip() for x in a.split("=", 1)[1].split(",") if x.strip())
            i += 1
        elif a == "--verbose":
            opts["verbose"] = True
            i += 1
        else:
            i += 1
    return opts


def write_manifest(records, merge=False):
    entries = []
    for r in records:
        entries.append({
            "name": r["name"],
            "species_id": r["species_id"],
            "body_plan": r["body_plan"],
            "tris": r["tris"],
            "verts": r["verts"],
            "rig": r["rig"],
            "anim": r["anim"],
            "file": r["file"],
            "bytes": r["bytes"],
            "uv": r["uv"],
            "uv_eye": r["uv_eye"],
            "uv_eye_mirror": r["uv_eye_mirror"],
            "size_m": [round(x, 4) for x in r["dims"]],
        })
    if merge:
        try:
            with open(MANIFEST_PATH, "r", encoding="utf-8") as fh:
                old = json.load(fh)
        except Exception:
            old = []
        by_name = {e["name"]: e for e in old}
        for e in entries:
            by_name[e["name"]] = e
        order = [s["name"] for s in SPECSIfAvailable()] or sorted(by_name)
        entries = [by_name[n] for n in order if n in by_name]
        for n in sorted(by_name):
            if n not in order:
                entries.append(by_name[n])
    with open(MANIFEST_PATH, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(entries, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    return entries


def SPECSIfAvailable():
    return SPECS if SPECS else []


def main():
    opts = script_args()
    t_start = time.time()
    ensure_dirs()

    print("BUILD_CREATURES root=%s blender=%s" % (ROOT, bpy.app.version_string), flush=True)
    print("OUTPUT glb=%s blend=%s" % (ASSET_DIR, BLEND_DIR), flush=True)
    print("PARTID_MAP %s" % " ".join("%s=%d" % (g, i) for i, g in enumerate(PART_GROUPS)),
          flush=True)

    only = opts["only"]
    specs = [s for s in SPECS if (not only or s["name"] in only)]
    if only:
        unknown = set(only) - {s["name"] for s in specs}
        if unknown:
            raise ValueError("Unknown model filters: " + ", ".join(sorted(unknown)))
        print("FILTER only=%s (%d specs)" % (",".join(sorted(only)), len(specs)), flush=True)

    records = []
    errors = []
    for spec in specs:
        name = spec["name"]
        t0 = time.time()
        try:
            rec = build_asset(spec, verbose=opts["verbose"])
        except Exception:
            tb = traceback.format_exc()
            errors.append((name, tb))
            _safe_remove(os.path.join(ASSET_DIR, name + ".glb"))
            print("ASSET_FAIL %s" % name, flush=True)
            print(tb.rstrip(), flush=True)
            continue
        records.append(rec)
        print("ASSET %s tris=%d verts=%d rig=%s uv=yes file=%s size=%d (%.2fs)" %
              (name, rec["tris"], rec["verts"], "yes" if rec["rig"] else "no",
               rec["abs"], rec["bytes"], time.time() - t0), flush=True)

    # ---- manifest -------------------------------------------------------------------
    entries = write_manifest(records, merge=bool(only))
    print("MANIFEST %s entries=%d size=%d" %
          (MANIFEST_PATH, len(entries), os.path.getsize(MANIFEST_PATH)), flush=True)

    # ---- summary --------------------------------------------------------------------
    rigged = sum(1 for r in records if r["rig"])
    facing = [r for r in records if r["facing"]]
    facing_ok = sum(1 for r in facing if r["zmin"] < 0.0)
    min_size = min([r["bytes"] for r in records]) if records else 0
    all_glb = 0
    missing = []
    for spec in specs:
        path = os.path.join(ASSET_DIR, spec["name"] + ".glb")
        if os.path.isfile(path) and os.path.getsize(path) > MIN_GLB_BYTES:
            all_glb += 1
        else:
            missing.append(spec["name"])
    print("VERIFY rigged=%d/%d facing_minus_z=%d/%d min_glb_bytes=%d glbs_on_disk=%d/%d" %
          (rigged, len(records), facing_ok, len(facing), min_size,
           all_glb, len(specs)), flush=True)
    if missing:
        print("VERIFY missing_or_small=%s" % ",".join(missing), flush=True)
    print("TOTAL ok=%d fail=%d elapsed=%.1fs" %
          (len(records), len(errors), time.time() - t_start), flush=True)
    if errors:
        print("FAILED %s" % ",".join(n for (n, _tb) in errors), flush=True)
        raise RuntimeError("Some creature models could not be built")


# --------------------------------------------------------------------------------------
# Creature builders are registered below (each calls add_spec at import time).
# --------------------------------------------------------------------------------------
SPECS = []


def add_spec(name, fn, rig=None, facing=True):
    SPECS.append({
        "name": name,
        "fn": fn,
        "rig": rig,
        "facing": facing,
    })


# ======================================================================================
# Shared appendage outlines.  2D unit space: a = distance backwards (-Y), b = +Z / lateral.
# ======================================================================================
OUT_CAUDAL_FORK = [
    (0.000, 0.040), (0.020, 0.060), (0.050, 0.090), (0.090, 0.130),
    (0.130, 0.160), (0.160, 0.172), (0.155, 0.140), (0.135, 0.105),
    (0.110, 0.065), (0.092, 0.025), (0.088, 0.000),
    (0.092, -0.025), (0.110, -0.065), (0.135, -0.105),
    (0.155, -0.140), (0.160, -0.172), (0.130, -0.160),
    (0.090, -0.130), (0.050, -0.090), (0.020, -0.060), (0.000, -0.040),
]
OUT_CAUDAL_ROUND = [
    (0.000, 0.050), (0.020, 0.075), (0.050, 0.098), (0.085, 0.115),
    (0.120, 0.118), (0.155, 0.105), (0.180, 0.075), (0.195, 0.038),
    (0.200, 0.000), (0.195, -0.038), (0.180, -0.075), (0.155, -0.105),
    (0.120, -0.118), (0.085, -0.115), (0.050, -0.098), (0.020, -0.075),
    (0.000, -0.050),
]
OUT_CAUDAL_TRUNCATE = [
    (0.000, 0.050), (0.030, 0.090), (0.080, 0.120), (0.130, 0.125),
    (0.160, 0.110), (0.175, 0.070), (0.180, 0.000), (0.175, -0.070),
    (0.160, -0.110), (0.130, -0.125), (0.080, -0.120), (0.030, -0.090),
    (0.000, -0.050),
]
OUT_DORSAL_TRI = [
    (0.000, 0.010), (0.100, 0.000), (0.095, 0.040), (0.085, 0.100),
    (0.060, 0.170), (0.035, 0.140), (0.015, 0.060),
]
OUT_DORSAL_FALCATE = [
    (0.000, 0.005), (0.130, 0.000), (0.125, 0.060), (0.110, 0.130),
    (0.075, 0.200), (0.035, 0.185), (0.005, 0.110), (-0.010, 0.040),
]
# rounded sail with a pointed rear lobe (butterflyfish / tang dorsal + anal)
OUT_DORSAL_SAIL = [
    (0.000, 0.004), (0.060, -0.004), (0.130, 0.000), (0.166, 0.022),
    (0.160, 0.078), (0.140, 0.152), (0.110, 0.212), (0.080, 0.226),
    (0.050, 0.190), (0.030, 0.130), (0.012, 0.068),
]
OUT_ANAL_SAIL = [
    (0.000, -0.004), (0.050, 0.004), (0.108, 0.000), (0.140, -0.020),
    (0.135, -0.070), (0.118, -0.135), (0.092, -0.180), (0.065, -0.192),
    (0.040, -0.160), (0.022, -0.105), (0.008, -0.055),
]
# short rounded blade for pectorals seen broadside
OUT_PECTORAL_BLADE = [
    (0.000, 0.000), (0.014, 0.022), (0.040, 0.038), (0.074, 0.044),
    (0.108, 0.036), (0.132, 0.018), (0.140, 0.000), (0.132, -0.018),
    (0.108, -0.030), (0.074, -0.034), (0.040, -0.026), (0.014, -0.012),
]
OUT_ANAL_TRI = [
    (0.000, 0.000), (0.080, 0.000), (0.075, -0.050), (0.055, -0.110),
    (0.030, -0.140), (0.010, -0.100), (0.000, -0.030),
]
OUT_PECTORAL_LEAF = [
    (0.000, 0.000), (0.015, 0.012), (0.050, 0.026), (0.090, 0.032),
    (0.125, 0.028), (0.150, 0.015), (0.160, 0.000), (0.150, -0.018),
    (0.125, -0.030), (0.090, -0.032), (0.050, -0.024), (0.015, -0.012),
]
OUT_PECTORAL_SICKLE = [
    (0.000, 0.000), (0.020, 0.020), (0.055, 0.040), (0.090, 0.050),
    (0.120, 0.045), (0.140, 0.025), (0.135, 0.000), (0.110, -0.010),
    (0.075, -0.008), (0.040, -0.006), (0.010, -0.006),
]
OUT_PELVIC = [
    (0.000, 0.000), (0.020, -0.015), (0.045, -0.030), (0.060, -0.020),
    (0.055, 0.000), (0.030, 0.020), (0.010, 0.012),
]
OUT_FLUKE = [
    (0.000, 0.032), (0.022, 0.105), (0.067, 0.212), (0.124, 0.294),
    (0.166, 0.325), (0.142, 0.250), (0.136, 0.185), (0.145, 0.100),
    (0.142, 0.041), (0.107, 0.000), (0.142, -0.041), (0.145, -0.100),
    (0.136, -0.185), (0.142, -0.250), (0.166, -0.325), (0.124, -0.294),
    (0.067, -0.212), (0.022, -0.105), (0.000, -0.032),
]

OUT_FLIPPER = [
    (0.000, 0.000), (0.020, 0.030), (0.060, 0.055), (0.110, 0.065),
    (0.170, 0.060), (0.220, 0.040), (0.240, 0.000), (0.220, -0.035),
    (0.170, -0.050), (0.110, -0.050), (0.060, -0.035), (0.020, -0.015),
]
OUT_SEAWEED_FAN = [
    (0.000, 0.000), (0.020, 0.040), (0.050, 0.080), (0.090, 0.100),
    (0.130, 0.095), (0.165, 0.060), (0.185, 0.000), (0.165, -0.060),
    (0.130, -0.095), (0.090, -0.100), (0.050, -0.080), (0.020, -0.040),
]


def scaled_outline(outline, sa, sb):
    return [(a * sa, b * sb) for (a, b) in outline]


def _best_circular_run(flags):
    """Longest run of True in a circular boolean list -> (start, end, length)."""
    n = len(flags)
    if n == 0:
        return (0, 0, 0)
    if all(flags):
        return (0, n - 1, n)
    best = (0, 0, 0)
    for off in range(n):
        if not flags[off]:
            continue
        length = 0
        while length < n and flags[(off + length) % n]:
            length += 1
        if length > best[2]:
            best = (off, (off + length - 1) % n, length)
    return best


def _fin_base(outline):
    """Find the attachment edge of a fin outline.

    2D fin outlines are authored with a=0 at the body and the fin growing outwards.  The
    attachment edge is the longest straight-ish run of vertices that sits closest to the
    body surface.  Returns (base_point_a, base_point_b).
    """
    A = max(abs(a) for a, b in outline) or 1.0
    B = max(abs(b) for a, b in outline) or 1.0
    best = None
    for axis, span in (("a", A), ("b", B)):
        flags = [abs(a if axis == "a" else b) <= 0.26 * span for (a, b) in outline]
        s, e, length = _best_circular_run(flags)
        if length <= 0 or length >= len(outline):
            continue
        p0, p1 = outline[s], outline[e]
        base_len = math.hypot(p0[0] - p1[0], p0[1] - p1[1])
        if best is None or base_len > best[0]:
            best = (base_len, s, e)
    if best is None:
        return (0.0, 0.0), (0.0, 0.0)
    return outline[best[1]], outline[best[2]]


def _resample_closed(points, target):
    """Resample a closed 2D outline to `target` points, keeping sharp corners sharp.

    The outlines are authored with 7-21 vertices; a fin needs ~13-17 samples around its
    perimeter to read as a smooth blade, so this interpolates along the edges by arc length
    and then snaps the samples nearest to each sharp corner back onto the corner vertex.
    """
    n = len(points)
    if n < 3:
        return list(points)
    P = [Vector(p) for p in points]
    seg = [(P[(i + 1) % n] - P[i]).length for i in range(n)]
    # a degenerate closing edge is fine; guard against a zero-length perimeter
    total = sum(seg)
    if total < 1e-12:
        return list(points)
    # arc length of each vertex
    arc = [0.0]
    for i in range(n):
        arc.append(arc[-1] + seg[i])
    arc = arc[:n]

    def at(s):
        s = s % total
        for i in range(n):
            if arc[i] <= s <= arc[i] + seg[i] or i == n - 1:
                f = 0.0 if seg[i] < 1e-12 else (s - arc[i]) / seg[i]
                f = clamp(f, 0.0, 1.0)
                return P[i] + (P[(i + 1) % n] - P[i]) * f
        return P[0]

    out = [at(total * (k + 0.5) / target) for k in range(target)]
    # keep sharp corners (fork notch, falcate tips, ...)
    for i in range(n):
        prev = P[(i - 1) % n]
        nxt = P[(i + 1) % n]
        d0 = (P[i] - prev)
        d1 = (nxt - P[i])
        if d0.length < 1e-9 or d1.length < 1e-9:
            continue
        ang = math.acos(clamp(d0.normalized().dot(d1.normalized()), -1.0, 1.0))
        if ang < math.radians(45.0):
            continue
        # snap the closest output sample to this corner
        best = min(range(len(out)), key=lambda j: (out[j] - P[i]).length)
        out[best] = P[i].copy()
    return [(p.x, p.y) for p in out]


def add_fin(b, group, outline, origin, u_axis, v_axis, sa=1.0, sb=1.0, smooth=True,
            rays=None, rows=None, thick=None, pleat=None, inset=0.0):
    """A rayed, slightly thick fin blade.

    Instead of a zero-thickness card the fin is a fan built from the attachment edge outwards:
    each fin ray is a column of the grid, alternating rays are pushed a hair in and out of the
    fin plane (corrugation -> visible fin rays under lighting) and the outer edge is scalloped.
    The two layers are offset by a real thickness so the blade catches light and has an edge.
    """
    pts = scaled_outline(outline, sa, sb)
    o = Vector(origin)
    u, v = ortho_frame(u_axis, v_axis)
    nrm = u.cross(v).normalized()
    extent = max(max(abs(a) for a, b in pts), max(abs(b) for a, b in pts))
    if extent < 1e-6:
        return None
    # attachment edge
    B0 = Vector(_fin_base(pts)[0])
    B1 = Vector(_fin_base(pts)[1])
    bdir = B1 - B0
    base_pt = (B0 + B1) * 0.5
    # inward direction = from the blade centroid towards the attachment edge centre
    centroid = Vector((sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)))
    inward = (base_pt - centroid)
    if inward.length < 1e-9:
        inward = Vector((-1.0, 0.0))
    inward = inward.normalized()
    if inset <= 0.0:
        inset = 0.055 * extent

    if rays is None:
        rays = 9 if extent < 0.09 else (13 if extent < 0.18 else 15)
    if rows is None:
        rows = 1 if extent < 0.09 else 2
    per = _resample_closed(pts, rays)
    R = len(per)
    if R < 3:
        verts, faces = blade_plane(pts, origin, u_axis, v_axis)
        return b.add(group, verts, faces, smooth=smooth)
    if thick is None:
        thick = clamp(0.030 * extent, 0.0012, 0.0085)
    if pleat is None:
        pleat = 0.45 * thick
    K = max(1, int(rows))

    # glue the fin root to the body surface: every ray starts on the nearest body vertex,
    # so the blade sits flush on a curved back instead of floating on a straight chord.
    kd = b.body_surface() if hasattr(b, "body_surface") else False
    centre = b.body_centre() if hasattr(b, "body_centre") else Vector((0.0, 0.0, 0.0))

    blen2 = max(1e-12, bdir.length_squared)
    cols = []
    for i, (a, bb) in enumerate(per):
        q = Vector((a, bb))
        if bdir.length >= 1e-9:
            t = clamp(((q - B0).dot(bdir)) / blen2, 0.0, 1.0)
            bp = B0 + bdir * t
        else:
            bp = base_pt
        bpt = o + u * bp.x + v * bp.y
        if kd:
            found = kd.find(bpt)
            tolerance = 0.35 * extent
            if group.startswith(("fin_pectoral", "fin_pelvic")):
                tolerance = max(tolerance, 0.067)
            if found[2] < tolerance + 1e-9:
                bpt = found[0]
        away = bpt - centre
        if away.length > 1e-9:
            bpt = bpt + away.normalized() * (-0.004)
        # scalloped outer edge: alternating rays are a couple of percent longer
        qscale = 1.0 + (0.014 if (i % 2 == 0) else -0.006)
        q = bpt + (o + u * q.x + v * q.y - bpt) * qscale
        sgn = 1.0 if (i % 2 == 0) else -1.0
        col = []
        for j in range(K + 1):
            t = j / float(K)
            p2 = bpt + (q - bpt) * t
            off = pleat * (t ** 1.2) * sgn
            half_t = 0.5 * thick * (1.0 - 0.62 * t)
            col.append((p2, off, half_t))
        cols.append(col)

    verts = []
    uvs = []
    front = [[0] * (K + 1) for _ in range(R)]
    back = [[0] * (K + 1) for _ in range(R)]

    def fin_uv(i, j):
        # uv band for appendages: u = along the fin root, v = root -> trailing edge
        return (0.008 + (i / float(max(1, R - 1))) * 0.984,
                UV_FIN_V0 + (j / float(max(1, K))) * (UV_FIN_V1 - UV_FIN_V0))

    for i in range(R):
        for j in range(K + 1):
            p, off, half_t = cols[i][j]
            front[i][j] = len(verts)
            verts.append(tuple(p + nrm * (off + half_t)))
            uvs.append(fin_uv(i, j))
    for i in range(R):
        for j in range(K + 1):
            p, off, half_t = cols[i][j]
            back[i][j] = len(verts)
            verts.append(tuple(p + nrm * (off - half_t)))
            uvs.append(fin_uv(i, j))

    faces = []
    for i in range(R - 1):
        for j in range(K):
            faces.append((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]))
            faces.append((back[i][j], back[i][j + 1], back[i + 1][j + 1], back[i + 1][j]))
    for i in range(R - 1):                       # outer rim
        faces.append((front[i][K], back[i][K], back[i + 1][K], front[i + 1][K]))
    for j in range(K):                           # leading / trailing rims
        faces.append((front[0][j], back[0][j], back[0][j + 1], front[0][j + 1]))
        faces.append((front[R - 1][j], front[R - 1][j + 1], back[R - 1][j + 1], back[R - 1][j]))
    for i in range(R - 1):                       # root rim (buried in the body)
        faces.append((front[i][0], front[i + 1][0], back[i + 1][0], back[i][0]))
    return b.add(group, verts, faces, smooth=smooth, uvs=uvs)


def add_fin_pair(b, group_l, group_r, outline, origin, u_axis, v_axis,
                 sa=1.0, sb=1.0, smooth=True, **kw):
    ox, oy, oz = origin
    ux, uy, uz = u_axis
    vx, vy, vz = v_axis
    add_fin(b, group_l, outline, (ox, oy, oz), (ux, uy, uz), (vx, vy, vz),
            sa=sa, sb=sb, smooth=smooth, **kw)
    add_fin(b, group_r, outline, (-ox, oy, oz), (-ux, uy, uz), (-vx, vy, vz),
            sa=sa, sb=sb, smooth=smooth, **kw)


def add_fin_pair_same(b, group, outline, origin, u_axis, v_axis,
                      sa=1.0, sb=1.0, smooth=True, **kw):
    """Paired fin that the contract folds into ONE vertex group (fin_pelvic)."""
    ox, oy, oz = origin
    ux, uy, uz = u_axis
    vx, vy, vz = v_axis
    add_fin(b, group, outline, (ox, oy, oz), (ux, uy, uz), (vx, vy, vz),
            sa=sa, sb=sb, smooth=smooth, **kw)
    add_fin(b, group, outline, (-ox, oy, oz), (-ux, uy, uz), (-vx, vy, vz),
            sa=sa, sb=sb, smooth=smooth, **kw)


def add_eyes(b, x, y, z, r, segs=8, rings=5, squash=0.9, pupil=True, tilt=-0.25):
    """Two eyeballs.

    A dark convex pupil intersects the outer eyeball. Both surfaces share
    the body bone group but carry different region IDs for the eye shader.
    """
    for s in (1.0, -1.0):
        centre = Vector((s * x, y, z))
        if b.name not in ("hammerhead", "nautilus", "sea_turtle", "fish_seahorse"):
            # Set the eyeball in the actual surface, including laterally curved bodies.
            kd = b.body_surface()
            if kd:
                nearest, _, dist = kd.find(centre)
                if dist > r * 0.46:
                    centre = nearest + Vector((s * r * 0.12, 0, r * 0.04))
        v, f = uv_sphere(centre, r, r * squash, r, segs, rings)
        b.add("body", v, f, smooth=True, region=8)
        if pupil:
            n = Vector((s, -tilt, 0.18)).normalized()
            v, f = uv_sphere(centre + n * r * 0.80, r * 0.32, r * 0.69, r * 0.67, 10, 5)
            b.add("body", v, f, smooth=True, region=9)


def resample_profile(profile, n):
    """profile: [(t, rx, rz_top, rz_bot, z0), ...] -> n evenly spaced stations."""
    ts = [p[0] for p in profile]
    out = []
    for i in range(n):
        t = i / (n - 1.0)
        j = 0
        while j < len(ts) - 2 and t > ts[j + 1]:
            j += 1
        t0, t1 = ts[j], ts[j + 1]
        f = 0.0 if t1 <= t0 else clamp((t - t0) / (t1 - t0), 0.0, 1.0)
        vals = [lerp(profile[j][k], profile[j + 1][k], f) for k in range(1, len(profile[0]))]
        out.append((t,) + tuple(vals))
    return out


def prof_at(prof, t):
    """Interpolate a uniform resampled profile; returns (rx, rz_top, rz_bot, z0)."""
    t = clamp(t, 0.0, 1.0)
    x = t * (len(prof) - 1)
    i = int(x)
    f = x - i
    i2 = min(i + 1, len(prof) - 1)
    return tuple(lerp(prof[i][k], prof[i2][k], f) for k in range(1, 5))


def fish_body(b, L, profile, n_stations, segs, exp=2.0, smooth=True, wav=None):
    """Sweep a fish body along -Y (head at +L/2), optional lateral S offset wav(t)."""
    prof = resample_profile(profile, n_stations + 3)
    stations = []
    for (t, rx, rzt, rzb, z0) in prof:
        y = 0.5 * L - t * L
        x0 = wav(t) if wav else 0.0
        stations.append((x0, y, rx * L, rzt * L, rzb * L, z0 * L))
    verts, faces = sweep_body(stations, segs, exp=exp,
                              head_ext=0.012 * L, tail_ext=0.006 * L)
    b.add("body", verts, faces, smooth=smooth)
    return prof, stations


# ======================================================================================
# 01 fish_fusiform -- tuna / sardine / grouper spindle
# ======================================================================================
FUSIFORM_PROFILE = [
    (0.000, 0.030, 0.042, 0.038, 0.000),
    (0.045, 0.062, 0.085, 0.075, 0.004),
    (0.100, 0.082, 0.108, 0.095, 0.006),
    (0.175, 0.094, 0.122, 0.108, 0.006),
    (0.260, 0.098, 0.128, 0.113, 0.004),
    (0.350, 0.095, 0.125, 0.108, 0.000),
    (0.450, 0.088, 0.116, 0.098, -0.004),
    (0.560, 0.076, 0.100, 0.082, -0.008),
    (0.670, 0.060, 0.080, 0.064, -0.010),
    (0.770, 0.044, 0.060, 0.047, -0.010),
    (0.850, 0.030, 0.042, 0.033, -0.008),
    (0.910, 0.020, 0.028, 0.022, -0.006),
    (0.950, 0.014, 0.019, 0.015, -0.004),
    (1.000, 0.007, 0.009, 0.007, 0.000),
]


def b_fish_fusiform(b):
    L = 1.0
    prof, _st = fish_body(b, L, FUSIFORM_PROFILE, 16, 22)
    y_tail = -0.5 * L
    _rx, rzt, rzb, z0 = prof_at(prof, 0.97)
    # forked caudal (fast swimmer) -- keeps the fork notch because the outline is resampled
    # with its sharp corners preserved
    add_fin(b, "fin_caudal", OUT_CAUDAL_FORK, (0.0, y_tail + 0.012, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=1.10, sb=1.15, rays=17, rows=2)
    # first dorsal: swept, tall enough to break the silhouette
    rx, rzt, rzb, z0 = prof_at(prof, 0.26)
    add_fin(b, "fin_dorsal", OUT_DORSAL_FALCATE,
            (0.0, 0.24 * L, (z0 + rzt) * L - 0.006),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=1.80, sb=0.80, rows=3)
    # second (small) dorsal
    rx, rzt, rzb, z0 = prof_at(prof, 0.66)
    add_fin(b, "fin_dorsal", OUT_DORSAL_TRI,
            (0.0, 0.01 * L, (z0 + rzt) * L - 0.005),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.62, sb=0.66)
    # anal
    rx, rzt, rzb, z0 = prof_at(prof, 0.66)
    add_fin(b, "fin_anal", OUT_ANAL_TRI, (0.0, -0.02 * L, (z0 - rzb) * L + 0.005),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=1.05, sb=1.05, rows=3)
    # pectorals: long falcate blades on the flank
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_SICKLE,
                 (0.086, 0.235, -0.022), (0.78, -0.56, -0.28), (0.30, 0.62, -0.72),
                 sa=1.30, sb=1.30)
    # pelvics (single shared group per contract)
    add_fin_pair_same(b, "fin_pelvic", OUT_PELVIC,
                      (0.034, 0.10, -0.098), (0.35, -0.30, -0.89),
                      (1.0, 0.0, 0.0), sa=0.95, sb=0.95)
    add_eyes(b, 0.072, 0.408, 0.030, 0.026, segs=9, rings=5)
    if b.name in ("sailfish", "swordfish"):
        tip = 0.79 if b.name == "sailfish" else 0.925
        bill = [(0, y, z) for y, z in ((0.46, 0.0), (0.55, 0.01), (tip, 0.036))]
        b.add("body", *sweep_path(bill, [0.039, 0.019, 0.002], segs=8))
    if b.name == "sailfish":
        def sail(u, v):
            t = 0.18 + 0.61 * u
            _, rz, _, z0 = prof_at(prof, t)
            height = 0.055 + 0.26 * math.sin(math.pi * u) ** 0.45 * (1.0 - 0.51 * u)
            return (0.0, 0.5 - t - v * 0.10, rz + z0 - 0.015 + height * v)
        b.add("fin_dorsal", *grid_surface(16, 3, sail))


add_spec("fish_fusiform", b_fish_fusiform, {"axis": "Y", "bones": 5})


# ======================================================================================
# 02 fish_lateral_compressed -- clownfish / tang
# ======================================================================================
COMPRESSED_PROFILE = [
    (0.000, 0.026, 0.040, 0.036, 0.000),
    (0.050, 0.060, 0.112, 0.106, 0.006),
    (0.120, 0.074, 0.178, 0.172, 0.010),
    (0.210, 0.080, 0.226, 0.216, 0.006),
    (0.320, 0.081, 0.246, 0.232, 0.000),
    (0.430, 0.078, 0.240, 0.224, -0.006),
    (0.540, 0.071, 0.216, 0.198, -0.012),
    (0.650, 0.059, 0.180, 0.160, -0.015),
    (0.750, 0.046, 0.138, 0.118, -0.015),
    (0.840, 0.031, 0.096, 0.078, -0.012),
    (0.910, 0.021, 0.062, 0.048, -0.008),
    (0.960, 0.014, 0.036, 0.026, -0.004),
    (1.000, 0.008, 0.019, 0.014, 0.000),
]


def b_fish_lateral_compressed(b):
    L = 0.78
    prof, _st = fish_body(b, L, COMPRESSED_PROFILE, 18, 22)
    y_tail = -0.5 * L
    _rx, _rzt, _rzb, z0 = prof_at(prof, 0.94)
    # rounded caudal (slow swimmer) with a clear peduncle
    add_fin(b, "fin_caudal", OUT_CAUDAL_ROUND, (0.0, y_tail + 0.010, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.62, sb=0.70, rows=3)
    rx, rzt, rzb, z0 = prof_at(prof, 0.26)
    # tall falcate dorsal running along the back
    add_fin(b, "fin_dorsal", OUT_DORSAL_FALCATE,
            (0.0, 0.30 * L, (z0 + rzt) * L - 0.006),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=2.05, sb=0.95, rows=3)
    rx, rzt, rzb, z0 = prof_at(prof, 0.40)
    add_fin(b, "fin_anal", OUT_ANAL_TRI, (0.0, 0.19 * L, (z0 - rzb) * L + 0.005),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=1.60, sb=1.05, rows=3)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.060, 0.15, -0.035), (0.72, -0.44, -0.53),
                 (0.52, 0.70, -0.49), sa=1.35, sb=1.25)
    add_fin_pair_same(b, "fin_pelvic", OUT_PELVIC,
                      (0.028, 0.03, -0.175), (0.30, -0.24, -0.92),
                      (1.0, 0.0, 0.0), sa=1.05, sb=1.05)
    add_eyes(b, 0.058, 0.250, 0.060, 0.036, segs=9, rings=5)


add_spec("fish_lateral_compressed", b_fish_lateral_compressed, {"axis": "Y", "bones": 4})


# ======================================================================================
# 03 fish_elongate -- wrasse / goby / needlefish
# ======================================================================================
ELONGATE_PROFILE = [
    (0.000, 0.035, 0.045, 0.040, 0.000),
    (0.060, 0.048, 0.062, 0.055, 0.003),
    (0.150, 0.052, 0.070, 0.062, 0.003),
    (0.300, 0.050, 0.068, 0.060, 0.000),
    (0.500, 0.043, 0.060, 0.052, -0.003),
    (0.700, 0.033, 0.046, 0.040, -0.005),
    (0.850, 0.022, 0.031, 0.026, -0.005),
    (0.950, 0.013, 0.018, 0.015, -0.003),
    (1.000, 0.007, 0.010, 0.008, 0.000),
]


def b_fish_elongate(b):
    L = 1.0
    prof, _st = fish_body(b, L, ELONGATE_PROFILE, 18, 18)
    y_tail = -0.5 * L
    _rx, _rzt, _rzb, z0 = prof_at(prof, 0.95)
    add_fin(b, "fin_caudal", OUT_CAUDAL_ROUND, (0.0, y_tail + 0.008, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.66, sb=0.62, rows=3)
    rx, rzt, rzb, z0 = prof_at(prof, 0.13)
    add_fin(b, "fin_dorsal", OUT_DORSAL_TRI, (0.0, 0.36 * L, (z0 + rzt) * L - 0.004),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=3.10, sb=0.60, rows=3)
    rx, rzt, rzb, z0 = prof_at(prof, 0.26)
    add_fin(b, "fin_anal", OUT_ANAL_TRI, (0.0, 0.30 * L, (z0 - rzb) * L + 0.004),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=2.80, sb=0.62, rows=3)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.044, 0.26, -0.022), (0.70, -0.52, -0.49),
                 (0.38, 0.72, -0.58), sa=1.05, sb=1.05)
    add_fin_pair_same(b, "fin_pelvic", OUT_PELVIC,
                      (0.021, 0.14, -0.058), (0.35, -0.30, -0.89),
                      (1.0, 0.0, 0.0), sa=0.75, sb=0.75)
    add_eyes(b, 0.040, 0.402, 0.026, 0.021, segs=8, rings=5)


add_spec("fish_elongate", b_fish_elongate, {"axis": "Y", "bones": 5})


# ======================================================================================
# 04 fish_disc -- butterflyfish / sunfish.  Deep body with a pointed snout and big,
#    fringing dorsal / anal fins so the silhouette is never a smooth ellipse.
# ======================================================================================
DISC_PROFILE = [
    (0.000, 0.012, 0.016, 0.014, 0.000),   # pointed snout (butterflyfish beak)
    (0.040, 0.024, 0.034, 0.032, 0.004),
    (0.090, 0.036, 0.080, 0.078, 0.008),   # head
    (0.160, 0.046, 0.152, 0.148, 0.010),
    (0.250, 0.053, 0.214, 0.206, 0.008),
    (0.360, 0.056, 0.252, 0.242, 0.004),
    (0.480, 0.054, 0.258, 0.246, 0.000),
    (0.600, 0.048, 0.238, 0.224, -0.008),
    (0.720, 0.040, 0.196, 0.182, -0.014),
    (0.820, 0.031, 0.148, 0.136, -0.016),
    (0.900, 0.022, 0.100, 0.090, -0.014),
    (0.960, 0.014, 0.055, 0.048, -0.008),
    (1.000, 0.007, 0.022, 0.019, 0.000),
]


def b_fish_disc(b):
    L = 0.62
    prof, _st = fish_body(b, L, DISC_PROFILE, 19, 22)
    y_tail = -0.5 * L
    _rx, _rzt, _rzb, z0 = prof_at(prof, 0.95)
    # truncate caudal fan
    add_fin(b, "fin_caudal", OUT_CAUDAL_TRUNCATE, (0.0, y_tail + 0.010, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.88, sb=0.82, rows=3)
    rx, rzt, rzb, z0 = prof_at(prof, 0.26)
    # long tall sail dorsal fin: the butterflyfish's most recognisable feature
    add_fin(b, "fin_dorsal", OUT_DORSAL_SAIL,
            (0.0, 0.26 * L, (z0 + rzt) * L - 0.008),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=1.95, sb=0.78, rows=3)
    rx, rzt, rzb, z0 = prof_at(prof, 0.42)
    add_fin(b, "fin_anal", OUT_ANAL_SAIL, (0.0, 0.16 * L, (z0 - rzb) * L + 0.007),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=2.00, sb=0.80, rows=3)
    # small rounded pectorals on the flank + pointed pelvics
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_BLADE,
                 (0.050, 0.150, -0.036), (0.74, -0.48, -0.48),
                 (0.26, 0.78, -0.57), sa=0.72, sb=1.10)
    add_fin_pair_same(b, "fin_pelvic", OUT_PELVIC,
                      (0.020, 0.07, -0.150), (0.26, -0.24, -0.94),
                      (1.0, 0.0, 0.0), sa=0.70, sb=0.70)
    add_eyes(b, 0.046, 0.262, 0.062, 0.032, segs=9, rings=5)


add_spec("fish_disc", b_fish_disc, {"axis": "Y", "bones": 4})


# ======================================================================================
# 05 fish_eel -- moray, serpentine.  Defined head (cheeks + jaw line + big eye), thicker
#    body so it does not read as a coloured wire, continuous dorsal/anal fringe.
# ======================================================================================
EEL_PROFILE = [
    (0.000, 0.030, 0.040, 0.036, 0.002),   # snout
    (0.030, 0.062, 0.070, 0.064, 0.004),   # jaws
    (0.070, 0.100, 0.120, 0.104, 0.004),   # big cheeks (moray head)
    (0.110, 0.066, 0.082, 0.076, 0.002),   # neck pinch
    (0.170, 0.060, 0.076, 0.070, 0.000),
    (0.280, 0.058, 0.072, 0.065, -0.002),
    (0.420, 0.055, 0.068, 0.061, -0.004),
    (0.570, 0.053, 0.066, 0.059, -0.006),
    (0.720, 0.044, 0.056, 0.049, -0.008),
    (0.850, 0.031, 0.039, 0.034, -0.008),
    (0.940, 0.019, 0.026, 0.022, -0.005),
    (1.000, 0.008, 0.013, 0.011, 0.000),
]


def _eel_wave(t):
    return 0.087 * math.sin(TAU * t) * smoothstep(t * 4.2)


def add_mouth_ridge(b, snout_y, z, half_width, back, radius, rise=0.0, group="body"):
    """A thin lip/jaw ridge wrapped around the snout at mouth height.

    Morays and sea snakes have a big jaw line; a small tube following the snout surface gives
    a crisp horizontal crease that reads as a mouth under any lighting.
    """
    pts = []
    for s in (-1.0, -0.6, -0.22, 0.0, 0.22, 0.6, 1.0):
        x = s * half_width
        d = back * (1.0 - (1.0 - abs(s)) ** 1.5)
        pts.append((x, snout_y - d, z + rise * abs(s)))
    v, f = sweep_path(pts, [radius] * len(pts), [radius * 0.85] * len(pts),
                      segs=5, head_ext=0.6, tail_ext=0.6)
    b.add(group, v, f, smooth=True)


def b_fish_eel(b):
    L = 1.15
    prof, stations = fish_body(b, L, EEL_PROFILE, 24, 16, wav=_eel_wave)
    # continuous dorsal / anal fringe as ribbons that follow the body top/bottom
    nu = 28
    top_edge = []
    bot_edge = []
    for i in range(nu):
        t = i / (nu - 1.0)
        rx, rzt, rzb, z0 = prof_at(prof, t)
        y = 0.5 * L - t * L
        x = _eel_wave(t)
        top_edge.append((t, x, y, (z0 + rzt) * L, rzt * L))
        bot_edge.append((t, x, y, (z0 - rzb) * L, rzb * L))

    def dorsal_fn(u, v):
        i = int(clamp(u * (nu - 1), 0, nu - 1))
        _t, x, y, ztop, rz = top_edge[i]
        # fringe starts behind the head, peaks over the mid body, fades into the tail
        h = 0.055 * L * (math.sin(math.pi * clamp((u - 0.16) / 0.82, 0.0, 1.0)) ** 0.55)
        return (x, y, ztop - 0.003 + v * h)

    def anal_fn(u, v):
        i = int(clamp(u * (nu - 1), 0, nu - 1))
        _t, x, y, zbot, rz = bot_edge[i]
        h = 0.042 * L * (math.sin(math.pi * clamp((u - 0.26) / 0.74, 0.0, 1.0)) ** 0.55)
        return (x, y, zbot + 0.003 - v * h)

    v, f = grid_surface(28, 3, dorsal_fn)
    b.add("fin_dorsal", v, f, smooth=True)
    v, f = grid_surface(28, 3, anal_fn)
    b.add("fin_anal", v, f, smooth=True)

    # taper the tail into the fringe instead of hanging a lollipop disc on a stick
    _rx, _rzt, _rzb, z0 = prof_at(prof, 0.985)
    add_fin(b, "fin_caudal", OUT_CAUDAL_ROUND,
            (_eel_wave(1.0), -0.5 * L + 0.008, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.34, sb=0.22)
    # jaw line + defined head
    add_mouth_ridge(b, 0.5 * L - 0.010, -0.026, 0.062, 0.085, 0.0105, rise=-0.020)
    add_eyes(b, 0.050, 0.455, 0.040, 0.021, segs=9, rings=5)


add_spec("fish_eel", b_fish_eel, {"axis": "Y", "bones": 8})


# ======================================================================================
# 06 fish_box -- boxfish, boxy superellipse carapace + horns
# ======================================================================================
BOX_PROFILE = [
    (0.000, 0.070, 0.080, 0.075, 0.000),
    (0.060, 0.100, 0.120, 0.115, 0.002),
    (0.140, 0.115, 0.145, 0.140, 0.002),
    (0.300, 0.120, 0.150, 0.150, 0.000),
    (0.500, 0.115, 0.148, 0.150, -0.002),
    (0.700, 0.100, 0.135, 0.140, -0.005),
    (0.850, 0.080, 0.110, 0.115, -0.006),
    (0.950, 0.050, 0.075, 0.080, -0.004),
    (1.000, 0.030, 0.045, 0.050, 0.000),
]


def b_fish_box(b):
    L = 0.62
    prof, _st = fish_body(b, L, BOX_PROFILE, 16, 20, exp=4.0, smooth=False)
    y_tail = -0.5 * L
    _rx, _rzt, _rzb, z0 = prof_at(prof, 0.95)
    add_fin(b, "fin_caudal", OUT_CAUDAL_ROUND, (0.0, y_tail + 0.005, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.40, sb=0.36)
    rx, rzt, rzb, z0 = prof_at(prof, 0.72)
    add_fin(b, "fin_dorsal", OUT_DORSAL_TRI, (0.0, -0.12 * L, (z0 + rzt) * L - 0.003),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.55, sb=0.42)
    rx, rzt, rzb, z0 = prof_at(prof, 0.78)
    add_fin(b, "fin_anal", OUT_ANAL_TRI, (0.0, -0.16 * L, (z0 - rzb) * L + 0.003),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=0.50, sb=0.45)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.079, 0.05, -0.010), (0.90, -0.36, -0.24),
                 (0.25, 0.80, -0.55), sa=0.48, sb=0.48)
    add_fin_pair_same(b, "fin_pelvic", OUT_PELVIC,
                 (0.030, -0.02, -0.090), (0.30, -0.30, -0.90),
                 (1.0, 0.0, 0.0), sa=0.45, sb=0.45)
    add_eyes(b, 0.064, 0.212, 0.020, 0.028, segs=8, rings=5)
    if b.name == 'yellow_boxfish':
        return
    # boxfish "horns": small cones above the eyes (part of the body island group)
    for s in (1.0, -1.0):
        p0 = (s * 0.044, 0.231, 0.063)
        p1 = (s * 0.059, 0.260, 0.142)
        v, f = sweep_path([p0, p1], [0.024, 0.004], segs=5,
                          head_ext=0.3, tail_ext=1.2)
        b.add("body", v, f, smooth=True)


add_spec("fish_box", b_fish_box, {"axis": "Y", "bones": 4})


# ======================================================================================
# 07 fish_puffer -- inflated sphere body, small fins, short spikes
# ======================================================================================
PUFFER_PROFILE = [
    (0.000, 0.030, 0.030, 0.030, 0.000),
    (0.060, 0.120, 0.140, 0.135, 0.000),
    (0.150, 0.190, 0.220, 0.215, 0.000),
    (0.280, 0.235, 0.265, 0.260, 0.000),
    (0.420, 0.252, 0.283, 0.278, 0.000),
    (0.560, 0.245, 0.275, 0.270, 0.000),
    (0.700, 0.205, 0.235, 0.230, 0.000),
    (0.820, 0.140, 0.160, 0.155, 0.000),
    (0.920, 0.070, 0.082, 0.078, 0.000),
    (1.000, 0.022, 0.026, 0.024, 0.000),
]


def b_fish_puffer(b):
    L = 0.66
    prof, _st = fish_body(b, L, PUFFER_PROFILE, 16, 20)
    y_tail = -0.5 * L
    _rx, _rzt, _rzb, z0 = prof_at(prof, 0.95)
    add_fin(b, "fin_caudal", OUT_CAUDAL_ROUND, (0.0, y_tail + 0.005, z0 * L),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.34, sb=0.30)
    rx, rzt, rzb, z0 = prof_at(prof, 0.80)
    add_fin(b, "fin_dorsal", OUT_DORSAL_TRI, (0.0, -0.22 * L, (z0 + rzt) * L - 0.003),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.42, sb=0.30)
    add_fin(b, "fin_anal", OUT_ANAL_TRI, (0.0, -0.22 * L, (z0 - rzb) * L + 0.003),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=0.40, sb=0.32)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.145, 0.04, -0.020), (0.88, -0.32, -0.35),
                 (0.25, 0.80, -0.55), sa=0.68, sb=0.64)
    add_eyes(b, 0.150, 0.235, 0.065, 0.038, segs=8, rings=5)
    # short spines on the upper/forward body
    for i in range(14):
        ang = TAU * (i / 14.0)
        t = 0.22 + 0.34 * ((i * 7 + 3) % 14) / 13.0
        rx, rzt, rzb, z0 = prof_at(prof, t)
        y = 0.5 * L - t * L
        ph = 0.55 + 0.75 * ((i * 5) % 7) / 7.0   # 0..1 position around the ring
        ring_a = TAU * ph
        px = 0.70 * rx * L * math.cos(ring_a)
        pz = (0.70 * rzt * L * math.sin(ring_a)) + z0 * L
        if ring_a < 0:
            pz = 0.70 * rzb * L * math.sin(ring_a) + z0 * L
        p0 = (px, y, pz)
        p1 = (px * 1.28, y - 0.012 * L, z0 * L + (pz - z0 * L) * 1.32)
        v, f = sweep_path([p0, p1], [0.016, 0.002], segs=4,
                          head_ext=0.2, tail_ext=1.5)
        b.add("body", v, f, smooth=True)


add_spec("fish_puffer", b_fish_puffer, {"axis": "Y", "bones": 4})


# ======================================================================================
# 08 fish_seahorse -- vertical posture, snout, prehensile curled tail
# ======================================================================================
def b_fish_seahorse(b):
    # spine in the YZ plane, from the coronet (top) down into the curled tail
    ctrl = [
        (0.00, 0.44), (-0.020, 0.38), (-0.048, 0.30), (-0.060, 0.20),
        (-0.058, 0.10), (-0.040, 0.00), (-0.010, -0.09), (0.030, -0.160),
        (0.090, -0.220), (0.160, -0.260), (0.230, -0.240), (0.270, -0.180),
        (0.270, -0.110), (0.235, -0.060),
    ]
    ra_ctrl = [0.020, 0.038, 0.046, 0.050, 0.051, 0.050, 0.046, 0.040,
               0.032, 0.025, 0.018, 0.013, 0.010, 0.007]
    rb_ctrl = [0.016, 0.030, 0.036, 0.038, 0.038, 0.036, 0.033, 0.028,
               0.023, 0.018, 0.013, 0.010, 0.008, 0.006]
    n = 24
    path = []
    ra = []
    rb = []
    for i in range(n):
        t = i / (n - 1.0)
        x = t * (len(ctrl) - 1)
        j = min(int(x), len(ctrl) - 2)
        f = x - j
        y = lerp(ctrl[j][0], ctrl[j + 1][0], f)
        z = lerp(ctrl[j][1], ctrl[j + 1][1], f)
        # The brood pouch follows the trunk, blending into the tail rings.
        fullness = math.exp(-((z - .107) / .105)**2) if j < 8 else 0
        fullness *= .38 if b.name == "leafy_seadragon" else 1
        path.append((0.0, y + .016 * fullness, z))
        ra.append(lerp(ra_ctrl[j], ra_ctrl[j + 1], f) + .012 * fullness)
        rb.append(lerp(rb_ctrl[j], rb_ctrl[j + 1], f) + .036 * fullness)
    verts, faces = sweep_path(path, ra, rb, segs=14, head_ext=0.4, tail_ext=0.8)
    b.add("body", verts, faces, smooth=True)

    # snout (tube pointing forward +Y)
    b.add("body", *uv_sphere((0.0, 0.018, 0.368), 0.045, 0.066, 0.052, 12, 7))
    # Bony coronet and a segmented ridge down the back.
    for k in range(5):
        y = -0.019 + 0.013 * k
        b.add("body", *sweep_path([(0.0, y, 0.397), (0.0, y-0.016, 0.44 + 0.012*math.sin(k))],
                                   [0.012, 0.003], segs=5), region=11)
    for k in range(4, 15):
        x, y, z = path[k]
        b.add("body", *uv_sphere((x, y - rb[k] * 0.55, z), ra[k] * 0.84, rb[k] * 0.60,
                                  0.012, 8, 4), region=11)
    path_s = [(0.0, 0.010, 0.372), (0.0, 0.080, 0.362), (0.0, 0.150, 0.352),
              (0.0, 0.205, 0.346)]
    v, f = sweep_path(path_s, [0.024, 0.017, 0.012, 0.008],
                      [0.022, 0.015, 0.010, 0.007], segs=8,
                      head_ext=0.3, tail_ext=0.6)
    b.add("body", v, f, smooth=True)

    # dorsal fin on the back
    add_fin(b, "fin_dorsal", OUT_SEAWEED_FAN, (0.0, -0.070, 0.20),
            (0.0, -0.72, -0.70), (0.0, -0.70, 0.72), sa=0.55, sb=0.50)
    # pectoral fins
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.032, 0.010, 0.300), (0.55, 0.35, -0.76),
                 (0.75, -0.60, 0.28), sa=0.30, sb=0.30)
    add_eyes(b, 0.030, 0.040, 0.352, 0.015, segs=7, rings=4)


add_spec("fish_seahorse", b_fish_seahorse, {"axis": "Z", "bones": 5})


# ======================================================================================
# 09 shark
# ======================================================================================
SHARK_PROFILE = [
    (0.000, 0.030, 0.035, 0.030, 0.000),
    (0.040, 0.060, 0.070, 0.060, 0.004),
    (0.100, 0.085, 0.100, 0.085, 0.008),
    (0.180, 0.100, 0.125, 0.105, 0.010),
    (0.280, 0.105, 0.140, 0.115, 0.008),
    (0.400, 0.100, 0.140, 0.110, 0.004),
    (0.520, 0.088, 0.125, 0.095, 0.000),
    (0.650, 0.070, 0.100, 0.075, -0.004),
    (0.760, 0.052, 0.075, 0.055, -0.006),
    (0.860, 0.036, 0.052, 0.038, -0.006),
    (0.930, 0.024, 0.035, 0.026, -0.004),
    (1.000, 0.012, 0.020, 0.014, 0.000),
]


def shark_foil(b, group, stations):
    """Closed foil with independent leading and trailing curves. Stations run bottom to top."""
    sides = 10
    vertices, faces = [], []
    for line, (z, front, rear, thickness) in enumerate(stations):
        for i in range(sides):
            a = TAU*i/sides
            chord = .5 + .5*math.sin(a)
            vertices.append((math.cos(a)*thickness*(.73+.46*chord), rear+(front-rear)*chord, z))
            if line:
                k = (line-1)*sides
                j = (i+1) % sides
                faces.append((k+i,k+j,k+sides+j,k+sides+i))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple(range(len(vertices)-sides,len(vertices))))
    b.add(group, vertices, faces)


def b_shark(b):
    L = .95
    hammer = b.name == "hammerhead"
    profile = [(t, x*.89, top*.81, bottom*.82, z) for t,x,top,bottom,z in SHARK_PROFILE]
    if b.mesh_name == "hammerhead":
        # Adult S. mokarran. Carry the flattened head straight into the shoulder
        # so the median notch, nasal scallops and tapered blades share one skin.
        rings = []
        span = (0, .105, .225, .35, .54, .76, .895, .974, 1)
        setback = (.008, 0, 0, .001, .002, .007, .005, .009, .016)
        # y, half-span, dorsal and ventral depth, blade thickness, nose relief
        for y, width, top, bottom, blade, relief in [
                (.4864,.137,.002,.002,.002,1), (.480,.146,.011,.009,.009,.95),
                (.465,.149,.022,.017,.015,.66), (.439,.150,.035,.026,.017,.28),
                (.410,.146,.046,.036,.012,0), (.395,.139,.051,.041,.007,0),
                (.387,.123,.054,.043,.003,0), (.379,.082,.058,.047,.002,0)]:
            ring = []
            for k in range(32):
                a = TAU*k/32
                j = abs(8-k%16)
                x = math.copysign(width*span[j], math.cos(a))
                depth = top if k < 16 else bottom
                root = max(0., 1-(x/.076)**2)**1.42
                tip = math.sqrt(1-span[j]**8)
                z = .004 + math.copysign((blade+(depth-blade)*root)*tip, math.sin(a))
                ring.append((x, y-relief*setback[j], z))
            rings.append(ring)
        rings.append(ring_xz(0,.364,.064,.064,.052,.005,32))
        rings.append(ring_xz(0,.338,.069,.073,.062,.008,32))
        rings.append(ring_xz(0,.286,.081,.092,.078,.009,32))
        for t, x, top, bottom, z in profile[4:]:
            rings.append(ring_xz(0, (.5-t)*L, x*L, top*L, bottom*L, z*L, 32))
        v, f = sweep_rings(rings, cap_start=False, pole_end=(0,-.506*L,0))
        # Close the leading edge across its thickness, preserving the notches.
        f.extend([(0,31,1), (15,17,16)])
        f.extend((i,32-i,31-i,i+1) for i in range(1,15))
        # Use section angles so the light belly extends onto the flat blades.
        skin_length = .4864 + .506*L
        uv = [((.4864-y)/skin_length, UV_BODY_V*((.25-k/32)%1))
              for k, (x,y,z) in enumerate(v[:-1])]
        b.add("body", v, f, uvs=uv+[(1., UV_BODY_V*.25)])

        # Fit the jaw arc and short nostril slits to the underside of the head.
        skin = BVHTree.FromPolygons(v, f)
        def crease(points, radii):
            path = [skin.ray_cast((x,y,-.15), (0,0,1))[0] for x,y in points]
            verts, faces = sweep_path(path, radii, segs=5)
            uv = [((.4864-y)/skin_length, .35-.69*x) for x,y,z in verts]
            b.add("body", verts, faces, region=12, uvs=uv)

        arc = [i/7 for i in range(-7,8)]
        crease([(.043*s, .416-.046*s*s) for s in arc],
               [.0009+.0023*(1-s*s) for s in arc])
        for s in (-1,1):
            crease([(s*.110,.468), (s*.119,.466), (s*.127,.463), (s*.132,.459)],
                   [.0006,.002,.0024,.0006])
        add_eyes(b, .146, .447, .004, .0078, segs=10, rings=5, tilt=-.16)
    else:
        prof, _st = fish_body(b, L, profile, 18, 22)
    # Tail keel continues into a long upper lobe. Preserve the subterminal notch.
    shark_foil(b, "fin_caudal", [
        (-.120,-.597,-.601,.001),(-.105,-.568,-.599,.004),
        (-.066,-.512,-.562,.008),(-.028,-.461,-.533,.012),
        (-.012,-.422,-.541,.014),(.014,-.419,-.562,.017),
        (.047,-.464,-.598,.013),(.103,-.534,-.643,.010),
        (.144,-.591,-.641,.007),(.152,-.603,-.669,.006),
        (.178,-.647,-.682,.004),(.200,-.685,-.689,.001)])
    if b.mesh_name == "hammerhead":
        # The tall first dorsal folds back over its free tip. A smaller sickle
        # and a deeply incised anal fin oppose one another on the peduncle.
        shark_foil(b, "fin_dorsal", [
            (.087,.156,-.021,.020),(.109,.146,-.051,.018),
            (.119,.136,-.028,.016),(.132,.123,.002,.015),
            (.157,.105,.014,.013),(.194,.084,.013,.011),
            (.232,.060,.003,.009),(.267,.032,-.015,.007),
            (.295,-.001,-.035,.004),(.310,-.033,-.046,.002),
            (.314,-.047,-.051,.001)])
        shark_foil(b, "fin_dorsal", [
            (.029,-.242,-.331,.010),(.040,-.251,-.348,.008),
            (.050,-.265,-.313,.007),(.064,-.278,-.304,.006),
            (.084,-.290,-.308,.005),(.104,-.306,-.318,.003),
            (.116,-.322,-.325,.001)])
        shark_foil(b, "fin_anal", [
            (-.100,-.333,-.337,.001),(-.086,-.313,-.329,.003),
            (-.065,-.292,-.318,.005),(-.049,-.281,-.318,.006),
            (-.037,-.268,-.348,.007),(-.024,-.262,-.339,.008)])

        # Cambered paired fins with concave trailing margins and swept tips.
        for side, group in ((1,"fin_pectoral_l"), (-1,"fin_pectoral_r")):
            for part, sections in [
                (group, [
                    (.065,.221,.081,-.028,.017),(.087,.215,.063,-.036,.015),
                    (.108,.194,.078,-.044,.012),(.132,.169,.078,-.052,.010),
                    (.163,.132,.065,-.063,.008),(.194,.091,.041,-.073,.006),
                    (.219,.047,.016,-.080,.004),(.235,.008,-.003,-.083,.002),
                    (.239,-.010,-.013,-.083,.0007)]),
                ("fin_pelvic", [
                    (.022,-.098,-.189,-.047,.010),(.036,-.112,-.202,-.059,.008),
                    (.048,-.133,-.178,-.068,.007),(.062,-.154,-.177,-.077,.005),
                    (.076,-.178,-.193,-.086,.003),(.086,-.207,-.210,-.092,.001)])]:
                rings = []
                for x, front, rear, z, thickness in sections:
                    ring = []
                    for k in range(8):
                        a = TAU*k/8
                        chord = .5+.5*math.cos(a)
                        h = thickness*math.sin(a)*(.73+.46*chord+.3*math.sin(a))
                        ring.append((side*x, lerp(rear,front,chord), z+h))
                    rings.append(ring)
                b.add(part, *sweep_rings(rings))
        return
    factor = 1.0 if hammer else .68
    shark_foil(b, "fin_dorsal", [
        (.082,.165,-.039,.021),(.110,.151,-.048,.019),
        (.114+.033*factor,.128,.008,.016),
        (.114+.085*factor,.088,.016,.012),
        (.114+.14*factor,.035,-.003,.009),
        (.114+.185*factor,-.021,-.035,.005),
        (.114+.200*factor,-.048,-.051,.001)])
    shark_foil(b, "fin_dorsal", [
        (.034,-.237,-.339,.008),(.06,-.259,-.331,.008),
        (.089,-.283,-.310,.006),(.116 if hammer else .101,-.322,-.326,.0015)])
    rx, rzt, rzb, z0 = prof_at(prof, 0.82)
    add_fin(b, "fin_anal", OUT_ANAL_TRI,
            (0.0, -0.30, (z0 - rzb) * L + 0.004),
            (0.0, -1.0, 0.0), (0.0, 0.0, -1.0), sa=0.62, sb=0.46)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_SICKLE,
                 (0.062, 0.198, -0.028), (0.87, -0.53, -0.18),
                 (0.22, 0.66, -0.72), sa=1.44, sb=1.17, rows=3)
    add_fin_pair_same(b, "fin_pelvic", OUT_PELVIC,
                      (0.036, -0.08, -0.054), (0.35, -0.35, -0.87),
                      (1.0, 0.0, 0.0), sa=0.70, sb=0.70)
    if b.name == "hammerhead":
        # Cephalofoil with eyes at the lateral ends.
        for side in (-1, 1):
            v, f = sweep_path([(side * x, y, z) for x, y, z in
                               [(0.,.398,.003),(.086,.421,.005),(.156,.424,.009),
                                (.194,.423,.007),(.212,.419,.005)]],
                              [.041,.031,.022,.025,.021], [.077,.057,.054,.058,.056], segs=10)
            b.add("body", v, f)
        add_eyes(b, .217, .452, .010, .012)
    else:
        add_eyes(b, .068, .395, .037, .016, segs=9, rings=5)


add_spec("shark", b_shark, {"axis": "Y", "bones": 6})


# ======================================================================================
# 10 manta_ray -- huge pectoral wings, cephalic fins, whip tail
# ======================================================================================
def b_manta_ray(b):
    L = 0.62
    profile = [
        (0.000, 0.060, 0.030, 0.028, 0.000),
        (0.080, 0.105, 0.045, 0.042, 0.000),
        (0.200, 0.130, 0.055, 0.052, 0.000),
        (0.400, 0.130, 0.058, 0.055, 0.000),
        (0.600, 0.115, 0.052, 0.050, 0.000),
        (0.800, 0.085, 0.040, 0.038, 0.000),
        (0.920, 0.050, 0.026, 0.024, 0.000),
        (1.000, 0.025, 0.014, 0.012, 0.000),
    ]
    prof, _st = fish_body(b, L, profile, 14, 18, exp=2.6)

    # wings: curved grid surfaces (separate loose parts per side)
    nu, nv = 16, 8

    def wing_fn(sign):
        def fn(u, v):
            s = u
            c = v
            x = sign * (0.049 + 0.745 * (s ** 1.10))
            y_le = 0.26 - 0.32 * s ** 1.65
            y_te = -0.30 + 0.21 * s ** 0.78
            y = lerp(y_le, y_te, c)
            z = 0.012 + 0.065 * s * s - 0.045 * math.sin(math.pi * c) * s
            return (x, y, z)
        return fn

    for sign, group in ((1.0, "fin_pectoral_l"), (-1.0, "fin_pectoral_r")):
        v, f = grid_surface(nu, nv, wing_fn(sign))
        b.add(group, v, f, smooth=True)

    # cephalic fins (little horns beside the mouth)
    add_fin_pair_same(b, "body", OUT_PECTORAL_LEAF,
                      (0.049, 0.24, 0.012), (0.12, 0.97, 0.20),
                      (0.85, -0.10, 0.52), sa=0.55, sb=0.30)

    # whip tail
    tail = []
    n = 16
    for i in range(n):
        t = i / (n - 1.0)
        tail.append((0.0, -0.30 - 0.58 * t, 0.010 + 0.010 * t))
    v, f = sweep_path(tail, [0.020 * (1.0 - 0.85 * (i / 15.0)) for i in range(16)],
                      segs=5, head_ext=0.3, tail_ext=0.6)
    b.add("fin_caudal", v, f, smooth=True)
    # small dorsal fin at the tail base
    add_fin(b, "fin_dorsal", OUT_DORSAL_TRI, (0.0, -0.30, 0.020),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.45, sb=0.28)
    add_eyes(b, 0.088, 0.255, 0.022, 0.016, segs=8, rings=4)
    b.oval((0,.298,-.004),(.059,.026,.013),region=9,segs=16)
    for side in (-1, 1):
        for k in range(5):
            y = .16 - .033*k
            b.tube([(side*.019, y, -.05), (side*.054,y+.008,-.05),
                    (side*.092,y+.004,-.038)],[.001,.004,.001], region=9,segs=4)


add_spec("manta_ray", b_manta_ray, {"axis": "Y", "bones": 5})


# ======================================================================================
# 11 ray -- stingray, flattened disc + whip tail
# ======================================================================================
def b_ray(b):
    L = 0.75
    profile = [
        (0.000, 0.050, 0.020, 0.018, 0.000),
        (0.060, 0.150, 0.032, 0.030, 0.000),
        (0.160, 0.290, 0.040, 0.038, 0.000),
        (0.300, 0.360, 0.045, 0.042, 0.000),
        (0.450, 0.350, 0.044, 0.041, 0.000),
        (0.600, 0.290, 0.040, 0.037, 0.000),
        (0.750, 0.200, 0.032, 0.029, 0.000),
        (0.880, 0.110, 0.022, 0.019, 0.000),
        (0.960, 0.050, 0.012, 0.010, 0.000),
        (1.000, 0.020, 0.006, 0.005, 0.000),
    ]
    fish_body(b, L, profile, 16, 22, exp=2.4)
    tail = []
    n = 18
    for i in range(n):
        t = i / (n - 1.0)
        tail.append((0.0, -0.36 - 0.66 * t, 0.004 + 0.012 * t * t))
    radii = [0.016 * (1.0 - 0.90 * (i / 17.0)) for i in range(18)]
    v, f = sweep_path(tail, radii, segs=5, head_ext=0.3, tail_ext=0.6)
    b.add("fin_caudal", v, f, smooth=True)
    add_fin(b, "fin_dorsal", OUT_DORSAL_TRI, (0.0, -0.34, 0.014),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.40, sb=0.24)
    for s in (-1, 1):
        b.oval((s*.065,.285,.022), (.031,.042,.021))
        b.oval((s*.067,.264,.039), (.016,.020,.005), region=9)
        b.oval((s*.065,.301,.038), (.017,.018,.014),region=8)
        b.oval((s*.068,.305,.048), (.011,.011,.007),region=9)


add_spec("ray", b_ray, {"axis": "Y", "bones": 4})


# ======================================================================================
# 12 whale -- baleen whale with flukes
# ======================================================================================
WHALE_PROFILE = [
    (0.000, 0.030, 0.040, 0.038, 0.000),
    (0.030, 0.055, 0.070, 0.065, 0.004),
    (0.080, 0.075, 0.100, 0.095, 0.006),
    (0.150, 0.088, 0.122, 0.115, 0.006),
    (0.250, 0.094, 0.132, 0.122, 0.004),
    (0.380, 0.092, 0.130, 0.118, 0.000),
    (0.520, 0.084, 0.122, 0.105, -0.004),
    (0.660, 0.072, 0.108, 0.090, -0.008),
    (0.780, 0.056, 0.088, 0.070, -0.010),
    (0.880, 0.038, 0.062, 0.046, -0.008),
    (0.950, 0.024, 0.042, 0.028, -0.005),
    (1.000, 0.014, 0.026, 0.016, 0.000),
]


def b_whale(b):
    L = 0.95
    prof, _st = fish_body(b, L, WHALE_PROFILE, 20, 20)
    add_fin(b, "fin_caudal", OUT_FLUKE, (0.0, -0.5 * L + 0.01, 0.0),
            (0.0, -1.0, 0.0), (1.0, 0.0, 0.0), sa=0.77, sb=0.76)
    rx, rzt, rzb, z0 = prof_at(prof, 0.66)
    add_fin(b, "fin_dorsal", OUT_DORSAL_FALCATE,
            (0.0, -0.20, (z0 + rzt) * L - 0.003),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.50, sb=0.42)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.080, 0.20, -0.040), (0.60, -0.36, -0.72),
                 (0.18, 0.85, -0.49), sa=1.45, sb=1.15)
    # Bilateral throat grooves follow the ventral section of the body sweep.
    for i in range(-4, 5):
        line = []
        angle = 0.18 * i
        for k in range(9):
            t = 0.09 + 0.045 * k
            rx, _, rz, z0 = prof_at(prof, t)
            line.append((L * rx * math.sin(angle), L * (0.5 - t), L * (z0 - rz * math.cos(angle))))
        b.add("body", *sweep_path(line, [0.0028] * len(line), segs=4), region=11)
    add_eyes(b, 0.078, 0.360, 0.030, 0.015, segs=8, rings=4)


add_spec("whale", b_whale, {"axis": "Y", "bones": 6})


# ======================================================================================
# 13 dolphin -- falcate dorsal, beak, flukes
# ======================================================================================
DOLPHIN_PROFILE = [
    (0.000, 0.014, 0.014, 0.013, 0.000),
    (0.040, 0.022, 0.022, 0.020, 0.000),
    (0.090, 0.038, 0.036, 0.033, 0.000),
    (0.140, 0.070, 0.070, 0.065, 0.002),
    (0.200, 0.085, 0.100, 0.090, 0.004),
    (0.300, 0.092, 0.120, 0.108, 0.004),
    (0.420, 0.090, 0.125, 0.110, 0.000),
    (0.560, 0.080, 0.115, 0.098, -0.004),
    (0.700, 0.064, 0.095, 0.078, -0.008),
    (0.820, 0.046, 0.070, 0.055, -0.010),
    (0.910, 0.030, 0.048, 0.034, -0.008),
    (0.960, 0.020, 0.034, 0.022, -0.005),
    (1.000, 0.011, 0.020, 0.012, 0.000),
]


def b_dolphin(b):
    L = 0.90
    orca = b.name == "orca"
    profile = DOLPHIN_PROFILE
    if orca:
        profile = [(0.0, 0.032, 0.04, 0.03, 0.0), (0.06, 0.076, 0.082, 0.064, 0.01),
                   (0.15, 0.096, 0.112, 0.092, 0.012)] + profile[4:]
    prof, _st = fish_body(b, L, profile, 23, 22)
    add_fin(b, "fin_caudal", OUT_FLUKE, (0.0, -0.5 * L + 0.008, 0.0),
            (0.0, -1.0, 0.0), (1.0, 0.0, 0.0), sa=0.69, sb=0.61)
    rx, rzt, rzb, z0 = prof_at(prof, 0.46)
    add_fin(b, "fin_dorsal", OUT_DORSAL_FALCATE,
            (0.0, -0.02, (z0 + rzt) * L - 0.003),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=1.31, sb=1.13 if orca else 0.65)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_PECTORAL_LEAF,
                 (0.082, 0.22, -0.030), (0.72, -0.42, -0.55),
                 (0.20, 0.80, -0.56), sa=0.95, sb=0.85)
    add_eyes(b, 0.073 if orca else 0.041, 0.350, 0.020, 0.012, segs=8, rings=4)


add_spec("dolphin", b_dolphin, {"axis": "Y", "bones": 6})


# ======================================================================================
# 14 pinniped -- seal / sea lion
# ======================================================================================
PINNIPED_PROFILE = [
    (0.000, 0.030, 0.028, 0.026, 0.000),
    (0.040, 0.055, 0.050, 0.045, 0.002),
    (0.080, 0.070, 0.068, 0.060, 0.004),
    (0.130, 0.065, 0.070, 0.062, 0.004),
    (0.200, 0.085, 0.090, 0.080, 0.002),
    (0.320, 0.105, 0.115, 0.100, 0.000),
    (0.460, 0.110, 0.120, 0.105, -0.002),
    (0.600, 0.100, 0.112, 0.095, -0.006),
    (0.740, 0.082, 0.095, 0.078, -0.010),
    (0.850, 0.060, 0.072, 0.058, -0.012),
    (0.930, 0.040, 0.050, 0.038, -0.010),
    (1.000, 0.020, 0.028, 0.018, -0.004),
]


def b_pinniped(b):
    L = 0.90
    fish_body(b, L, PINNIPED_PROFILE, 18, 20)
    add_fin_pair(b, "fin_pectoral_l", "fin_pectoral_r", OUT_FLIPPER,
                 (0.092, 0.24, -0.040), (0.80, -0.36, -0.48),
                 (0.16, 0.72, -0.67), sa=1.05, sb=0.95)
    for sign, group in ((1.0, "fin_pelvic"), (-1.0, "fin_pelvic")):
        add_fin(b, group, OUT_FLIPPER,
                (sign * 0.050, -0.40, -0.020),
                (sign * 0.32, -0.90, -0.28), (sign * 0.10, 0.25, -0.96),
                sa=0.95, sb=0.85)
    add_fin(b, "fin_caudal", OUT_FLIPPER, (0.0, -0.445, -0.010),
            (0.0, -1.0, 0.0), (1.0, 0.0, 0.0), sa=0.55, sb=0.60)
    if b.name == "pinniped":
        b.oval((0, .374, .028), (.074,.091,.079),segs=14,rings=8)
        for s in (-1,1):
            b.oval((s*.023,.442,.011), (.034,.042,.031),region=11)
        b.oval((0,.475,.027), (.024,.014,.016),region=9)
    add_eyes(b, .063, .405, .057, .017, segs=9, rings=5)
    for s in (-1,1):
        for k in range(4):
            b.tube([(s*.032,.449,.012), (s*.064,.478,.014-.004*k),
                    (s*(.089+.009*k),.487-.008*k,.029-.016*k)], [.002,.0014,.0006],
                   region=11, segs=4)


add_spec("pinniped", b_pinniped, {"axis": "Y", "bones": 5})


# ======================================================================================
# 15 octopus -- 8 tentacles
# ======================================================================================
def b_octopus(b):
    # Compact mantle and low radial arm fan for rock and sand dwellers.
    b.loft([(.29,.042,.052,.044,.012),(.243,.134,.125,.081,.026),
            (.18,.158,.171,.091,.039),(.09,.167,.166,.102,.054),
            (.014,.146,.139,.098,.069),(-.085,.163,.168,.112,.085),
            (-.21,.184,.171,.146,.094),(-.31,.147,.141,.124,.077),
            (-.389,.052,.054,.051,.063)], segs=18)
    for s in (-1,1):
        b.oval((s*.113,.178,.143),(.055,.071,.055))
        b.oval((s*.143,.203,.168),(.036,.038,.034),region=8)
        b.oval((s*.163,.222,.177),(.024,.030,.011),region=9)
    for i in range(8):
        th = TAU * i / 8.0 + 0.18
        a = (i-3.5)*.65
        pts = []
        radii = []
        for k in range(13):
            t = k/12
            bend = a + .18*math.sin(6*t+i) + (-1 if i%2 else 1)*t**4*.74
            r = .09 + (.545 + .08*math.cos(3*th))*t
            pts.append((math.sin(bend)*r, .157 + math.cos(bend)*r,
                        -.105+.127*(1-t)**3+.013*math.sin(i+9*t)))
            radii.append(.006+.048*(1-t)**1.3)
        name = "tentacle_%02d" % i
        b.tube(pts, radii, name, segs=6)
        for k in range(3, 10, 2):
            x, y, z = pts[k]
            r = radii[k]
            b.oval((x,y,z-r*.84),(r*.59,r*.59,r*.37),name,region=11,segs=5,rings=3)


add_spec("octopus", b_octopus, {"axis": "Y", "bones": 6})


# ======================================================================================
# 16 squid_cuttlefish -- tapered mantle, 8 arms + 2 long tentacles
# ======================================================================================
SQUID_PROFILE = [
    (0.000, 0.075, 0.075, 0.075, 0.000),
    (0.080, 0.110, 0.115, 0.110, 0.000),
    (0.200, 0.140, 0.150, 0.140, 0.000),
    (0.340, 0.155, 0.165, 0.150, 0.000),
    (0.500, 0.150, 0.160, 0.145, 0.000),
    (0.660, 0.125, 0.140, 0.120, 0.000),
    (0.800, 0.090, 0.105, 0.085, 0.000),
    (0.910, 0.050, 0.062, 0.046, 0.000),
    (1.000, 0.018, 0.024, 0.016, 0.000),
]


def b_squid_cuttlefish(b):
    L = 0.90
    prof, _st = fish_body(b, L, SQUID_PROFILE, 16, 16)
    # lateral mantle fins (cuttlefish ribbon fins)
    for sign, group in ((1.0, "fin_pectoral_l"), (-1.0, "fin_pectoral_r")):
        def fn(u, v, sign=sign):
            t = u
            y = 0.30 * L * 0.5 - t * 0.82 * L
            rx = lerp(0.140, 0.040, t ** 0.8) * L
            w = (0.055 * math.sin(math.pi * clamp(t * 0.95 + 0.05, 0.0, 1.0)) ** 0.6) * L
            return (sign * (rx * 0.98 + v * w), y, 0.0)
        v, f = grid_surface(10, 3, fn)
        b.add(group, v, f, smooth=True)
    # 8 short arms
    for i in range(8):
        th = TAU * i / 8.0 + 0.2
        dx, dz = math.cos(th), math.sin(th)
        pts = []
        n = 7
        for k in range(n):
            t = k / (n - 1.0)
            r = 0.070 + 0.16 * (t ** 0.8)
            y = 0.42 + 0.30 * t - 0.06 * t * t
            z = dz * r + 0.010 - 0.06 * t * t
            pts.append((dx * r, y, z))
        radii = [lerp(0.022, 0.005, (k / (n - 1.0)) ** 0.85) for k in range(n)]
        v, f = sweep_path(pts, radii, segs=5, head_ext=0.2, tail_ext=0.9)
        b.add("tentacle_%02d" % i, v, f, smooth=True)
    # 2 long tentacles with club tips
    for i, th in ((8, -0.45), (9, math.pi + 0.45)):
        dx, dz = math.cos(th), math.sin(th)
        pts = []
        n = 12
        for k in range(n):
            t = k / (n - 1.0)
            r = 0.055 + 0.05 * t + 0.03 * (t ** 3)
            y = 0.42 + 0.86 * t - 0.08 * t * t
            z = dz * r - 0.02
            pts.append((dx * r, y, z))
        radii = []
        for k in range(n):
            t = k / (n - 1.0)
            r = lerp(0.017, 0.009, t)
            if t > 0.86:
                r = lerp(0.009, 0.026, (t - 0.86) / 0.14) * (1.0 - 0.25 * (t - 0.86) / 0.14)
            radii.append(r)
        v, f = sweep_path(pts, radii, segs=5, head_ext=0.2, tail_ext=0.9)
        b.add("tentacle_%02d" % i, v, f, smooth=True)
    add_eyes(b, 0.128, 0.345, 0.035, 0.034, segs=8, rings=5)


add_spec("squid_cuttlefish", b_squid_cuttlefish, {"axis": "Y", "bones": 6})


# ======================================================================================
# 23 sea_turtle -- carapace, plastron, 4 flippers, head
# ======================================================================================
def b_sea_turtle(b):
    RX, RY, H = 0.20, 0.30, 0.16
    nu, nv = 22, 9

    def carapace_fn(u, v):
        a = TAU * u
        r = v
        x = RX * r * math.cos(a)
        y = RY * r * math.sin(a)
        z = H * ((1.0 - r * r) ** 0.55) + 0.008 * math.sin(5.0 * a) * r
        return (x, y, z)

    v, f = grid_surface(nu, nv, carapace_fn, close_u=True)
    b.add("body", v, f, smooth=True, region=10)
    # Raised vertebral and costal scutes, fitted individually to the domed shell.
    scute_rows = () if b.name == 'leatherback_turtle' else range(-2, 3)
    for row in scute_rows:
        for col in (-1, 0, 1):
            sx = col * 0.44
            sy = row * 0.35 + abs(col) * 0.15
            if sx * sx + sy * sy > 0.63:
                continue
            def plate(u, v):
                a = TAU * u
                x = sx + 0.28 * v * math.cos(a)
                y = sy + 0.193 * v * math.sin(a)
                h = H * max(0.0, 1.0 - x*x - y*y) ** 0.55
                return RX * x, RY * y, h + 0.013 * (1.0 - v*v) - 0.003
            b.add("body", *grid_surface(6, 3, plate, close_u=True), region=10)
    # plastron: flat oval under the carapace
    def plastron_fn(u, v):
        a = TAU * u
        r = v
        return (RX * 0.92 * r * math.cos(a), RY * 0.92 * r * math.sin(a), -0.035)
    v, f = grid_surface(nu, 3, plastron_fn, close_u=True)
    b.add("body", v, f, smooth=True)
    # side wall connecting carapace rim to plastron rim
    wall = []
    for j in range(2):
        ring = []
        for i in range(nu):
            a = TAU * i / nu
            r = 1.0
            x = RX * r * math.cos(a)
            y = RY * r * math.sin(a)
            z = 0.008 * math.sin(5.0 * a) if j == 0 else -0.035
            ring.append((x, y, z))
        wall.append(ring)
    v, f = sweep_rings(wall, cap_start=False, cap_end=False)
    b.add("body", v, f, smooth=True)

    # neck + head
    neck_pts = [(0.0, RY * 0.72, 0.02), (0.0, RY * 0.95, 0.035),
                (0.0, RY * 1.18, 0.045), (0.0, RY * 1.38, 0.040)]
    v, f = sweep_path(neck_pts, [0.052, 0.046, 0.054, 0.037],
                      [0.050, 0.041, 0.054, 0.037], segs=10,
                      head_ext=0.4, tail_ext=1.6)
    b.add("body", v, f, smooth=True)
    # front flippers (rooted on the carapace rim so they read as attached)
    add_fin_pair(b, "limb_00", "limb_01", OUT_FLIPPER,
                 (0.148, 0.132, -0.004), (0.93, -0.22, -0.16),
                 (0.12, 0.92, -0.37), sa=1.40, sb=1.10, rays=11)
    # hind flippers
    add_fin_pair(b, "limb_02", "limb_03", OUT_FLIPPER,
                 (0.088, -0.184, -0.012), (0.60, -0.78, -0.18),
                 (0.22, 0.12, -0.97), sa=0.85, sb=0.72, rays=11)
    # tail
    add_fin(b, "body", OUT_PELVIC, (0.0, RY * -0.97, -0.020),
            (0.0, -1.0, 0.0), (1.0, 0.0, 0.0), sa=0.60, sb=0.30)
    add_eyes(b, 0.034, RY * 1.28, 0.060, 0.014, segs=8, rings=4)


add_spec("sea_turtle", b_sea_turtle, {"axis": "Y", "bones": 5})


# ======================================================================================
# 27 nautilus -- planispiral shell + tentacle crown
# ======================================================================================
def b_nautilus(b):
    # planispiral shell: logarithmic spiral in the YZ plane (coil axis = X).
    # Tube radius is proportional to the spiral radius (c = tanh(pi*k)) so consecutive
    # whorls just touch and the shell reads as a proper nautilus coil.
    n = 34
    phi_end = 4.0 * math.pi
    k = 0.20
    c = math.tanh(math.pi * k)
    pts = []
    ra = []
    for i in range(n):
        t = i / (n - 1.0)
        phi = t * phi_end
        r = 0.022 * math.exp(k * phi)
        pts.append((0.0, r * math.sin(phi), r * math.cos(phi)))
        ra.append(c * r + 0.003)
    rb = [x * 0.62 for x in ra]
    v, f = sweep_path(pts, ra, rb, segs=10, head_ext=0.2, tail_ext=1.5)
    b.add("body", v, f, smooth=True)
    # tentacle crown at the aperture (front, +Y)
    # The living chamber and hood fill the gap from the spiral to the arms.
    b.add("body", *uv_sphere((0.0, 0.188, 0.073), 0.102, 0.135, 0.120, 16, 9), region=11)
    cy, cz = 0.265, 0.018
    for i in range(14):
        th = TAU * i / 14.0
        dx, dz = math.cos(th), math.sin(th)
        pts2 = []
        m = 5
        for kk in range(m):
            t = kk / (m - 1.0)
            pts2.append((dx * (0.045 + 0.060 * t),
                         cy + 0.13 * t + 0.02 * t * t,
                         cz + dz * (0.045 + 0.055 * t) + 0.015 * t))
        v, f = sweep_path(pts2, [0.016, 0.014, 0.012, 0.009, 0.006],
                          segs=5, head_ext=0.2, tail_ext=0.9)
        b.add("tentacle_%02d" % i, v, f, smooth=True)
    add_eyes(b, 0.065, 0.300, 0.030, 0.020, segs=8, rings=4)


add_spec("nautilus", b_nautilus, {"axis": "Y", "bones": 4})


# ======================================================================================
# 31 sea_snake -- serpentine krait with paddle tail
# ======================================================================================
SNAKE_PROFILE = [
    (0.000, 0.030, 0.026, 0.024, 0.000),   # rounded snout
    (0.035, 0.052, 0.040, 0.036, 0.002),   # flattened krait head
    (0.080, 0.058, 0.043, 0.038, 0.002),
    (0.120, 0.040, 0.038, 0.034, 0.000),   # neck
    (0.200, 0.036, 0.036, 0.032, 0.000),
    (0.400, 0.033, 0.034, 0.030, -0.002),
    (0.600, 0.030, 0.034, 0.030, -0.004),
    (0.750, 0.026, 0.040, 0.034, -0.004),
    (0.860, 0.020, 0.050, 0.044, -0.002),  # paddle tail starts
    (0.940, 0.013, 0.058, 0.050, 0.000),
    (1.000, 0.007, 0.046, 0.040, 0.002),
]


def b_sea_snake(b):
    L = 1.10

    def wav(t):
        return 0.116 * math.sin(TAU * t * 1.35) * smoothstep(t * 4.2)

    fish_body(b, L, SNAKE_PROFILE, 26, 16, wav=wav)
    add_fin(b, "fin_caudal", OUT_CAUDAL_ROUND,
            (wav(1.0), -0.5 * L + 0.012, 0.0),
            (0.0, -1.0, 0.0), (0.0, 0.0, 1.0), sa=0.20, sb=0.30)
    add_mouth_ridge(b, 0.5 * L - 0.008, -0.014, 0.052, 0.070, 0.0085, rise=-0.012)
    add_eyes(b, 0.044, 0.470, 0.020, 0.015, segs=8, rings=4)


add_spec("sea_snake", b_sea_snake, {"axis": "Y", "bones": 8})


# ======================================================================================
# 17 jellyfish -- bell + 4 oral arms + 12 tentacles
# ======================================================================================
def b_jellyfish(b):
    R, H = 0.30, 0.22

    def bell_fn(u, v):
        a = TAU * u
        th = v * math.pi * 0.5
        lip = smoothstep((v - 0.82) / 0.18)
        r = R * math.sin(th) * (1.0 - 0.10 * lip)
        z = H * math.cos(th) - 0.06 * H * lip + 0.016 * math.cos(12 * a) * v ** 5
        r *= 1.0 + 0.032 * math.sin(12 * a) * v ** 2
        return (r * math.cos(a), r * math.sin(a), z)

    v, f = grid_surface(48, 10, bell_fn, close_u=True)
    b.add("body", v, f, smooth=True)

    # oral arms: 4 ruffled ribbons
    for i in range(4):
        a = TAU * i / 4.0 + 0.4

        def arm_fn(u, v, a=a):
            t = u
            rr = 0.09 + 0.11 * t + 0.015 * math.sin(TAU * t * 2.0 + a)
            z = 0.218 - 0.575 * t
            cx, cy = math.cos(a) * rr, math.sin(a) * rr
            tx, ty = -math.sin(a), math.cos(a)
            w = 0.030 * (1.0 - 0.50 * t) * (0.55 + 0.45 * math.sin(TAU * t * 2.2 + a))
            return (cx + tx * (v - 0.5) * w * 2.0 + 0.02 * math.sin(TAU * t * 1.7 + a) * t,
                    cy + ty * (v - 0.5) * w * 2.0,
                    z)

        v, f = grid_surface(10, 3, arm_fn)
        b.add("tentacle_%02d" % i, v, f, smooth=True)

    # 12 thin marginal tentacles
    for i in range(12):
        a = TAU * i / 12.0
        pts = []
        m = 6
        for k in range(m):
            t = k / (m - 1.0)
            r = 0.27 * (1 + 0.032 * math.sin(12*a)) * (1.0 - 0.13 * t)
            wig = 0.025 * t * math.sin(TAU * t * 1.3 + i)
            pts.append((math.cos(a) * r - math.sin(a) * wig,
                        math.sin(a) * r + math.cos(a) * wig,
                        -0.0132 + 0.016*math.cos(12*a) - (0.14 + 0.05*math.cos(i * 2.4)) * t))
        radii = [0.007 * (1.0 - 0.55 * (k / (m - 1.0))) for k in range(m)]
        v, f = sweep_path(pts, radii, segs=4, head_ext=0.2, tail_ext=0.8)
        b.add("tentacle_%02d" % (4 + i), v, f, smooth=True)


add_spec("jellyfish", b_jellyfish, None, facing=False)


# ======================================================================================
# 18 sea_anemone -- pedal disc + column + tentacle crown
# ======================================================================================
def b_sea_anemone(b):
    col = [(0, 0, -0.22), (0, 0, -0.14), (0, 0, -0.03), (0, 0, 0.10), (0, 0, 0.18)]
    v, f = sweep_path(col, [0.192, 0.157, 0.136, 0.176, 0.203], segs=18,
                      head_ext=0.01, tail_ext=0.4)
    b.add("body", v, f, smooth=True)
    v, f = sweep_path([(0, 0, -0.245), (0, 0, -0.205)], [0.21, 0.205], segs=18,
                      head_ext=0.05, tail_ext=0.01)
    b.add("body", v, f, smooth=True)
    v, f = uv_sphere((0, 0, 0.180), 0.205, 0.205, 0.046, segs=18, rings=4)
    b.add("body", v, f, smooth=True)
    k = 0
    for ring_i, (rr, z0) in enumerate(((0.153, 0.179), (0.082, 0.193))):
        for j in range(12):
            a = TAU * j / 12.0 + 0.13 * ring_i
            pts = []
            m = 6
            for s in range(m):
                t = s / (m - 1.0)
                rad = rr + 0.13 * t + 0.045 * t * math.sin(5*t + j)
                pts.append((math.cos(a) * rad, math.sin(a) * rad,
                            z0 + (0.235 + 0.043 * math.cos(5*a) + 0.07 * ring_i) * t - 0.045 * t * t))
            v, f = sweep_path(pts, [0.023, 0.022, 0.018, 0.014, 0.019, 0.021], segs=7,
                              head_ext=0.2, tail_ext=1.2)
            b.add("tentacle_%02d" % k, v, f, smooth=True)
            k += 1


add_spec("sea_anemone", b_sea_anemone, None, facing=False)


# ======================================================================================
# 19 crab -- carapace, 2 claws, 8 legs, eyestalks
# ======================================================================================
CRAB_PROFILE = [
    (0.000, 0.30, 0.060, 0.040, 0.020),
    (0.080, 0.52, 0.085, 0.050, 0.028),
    (0.200, 0.62, 0.100, 0.055, 0.024),
    (0.380, 0.65, 0.105, 0.055, 0.016),
    (0.550, 0.62, 0.100, 0.052, 0.008),
    (0.720, 0.52, 0.090, 0.046, 0.000),
    (0.860, 0.40, 0.075, 0.038, -0.008),
    (0.950, 0.24, 0.050, 0.026, -0.012),
    (1.000, 0.09, 0.025, 0.014, -0.010),
]


def b_crab(b):
    L = 0.42
    fish_body(b, L, CRAB_PROFILE, 14, 20, exp=3.2, smooth=True)
    # 8 walking legs (4 per side), splayed out and down
    for side, s in ((0, 1.0), (1, -1.0)):
        for j in range(4):
            y0 = 0.10 - j * 0.085
            pts = [(s * 0.145, y0, 0.002), (s * 0.28, y0 + (1.5-j)*0.024, 0.043),
                   (s * 0.36, y0 + (1.5-j)*0.053, 0.059), (s * 0.45, y0 + (1.5-j)*0.083, -0.051),
                   (s * 0.48, y0 + (1.5-j)*0.108, -0.122), (s * 0.45, y0 + (1.5-j)*0.12, -0.186)]
            v, f = sweep_path(pts, [0.029, 0.035, 0.029, 0.022, 0.014, 0.004],
                              segs=5, head_ext=0.15, tail_ext=0.8)
            b.add("limb_%02d" % (2 + side * 4 + j), v, f, smooth=True)
    # 2 claws (arm + two pincer fingers), limb_00 / limb_01
    for side, s in ((0, 1.0), (1, -1.0)):
        g = "limb_%02d" % side
        pts = [(s * 0.13, 0.17, 0.005), (s * 0.18, 0.26, 0.020),
               (s * 0.21, 0.33, 0.025), (s * 0.23, 0.38, 0.020),
               (s * 0.24, 0.41, 0.015)]
        v, f = sweep_path(pts, [0.032, 0.030, 0.028, 0.026, 0.024], segs=5,
                          head_ext=0.15, tail_ext=0.3)
        b.add(g, v, f, smooth=True)
        cx, cy, cz = s * 0.24, 0.41, 0.015
        b.add(g, *uv_sphere((cx, cy, cz), 0.070, 0.084, 0.058, 10, 6))
        for pinch in (-1, 1):
            jaw = [(cx + s * pinch * dx, cy + dy, cz + dz)
                   for dx, dy, dz in ((0.032, 0.02, 0), (0.054, 0.087, 0.016), (0.018, 0.148, 0.02))]
            b.add(g, *sweep_path(jaw, [0.036, 0.024, 0.006], segs=6))
    # eyestalks + eyes
    for s in (1.0, -1.0):
        v, f = sweep_path([(s * 0.075, 0.13, 0.036), (s * 0.080, 0.145, 0.125),
                           (s * 0.082, 0.150, 0.160)],
                          [0.014, 0.012, 0.010], segs=4,
                          head_ext=0.1, tail_ext=0.2)
        b.add("body", v, f, smooth=True)
        v, f = uv_sphere((s * 0.082, 0.150, 0.168), 0.028, 0.028, 0.026,
                         segs=7, rings=4)
        b.add("body", v, f, smooth=True, region=9)

    if b.name == "hermit_crab":
        def whorl(u, v):
            a = u * TAU * 2.5
            centre = 0.15 * (1 - u)
            radius = 0.162 * (1 - 0.9 * u)
            r = centre + radius * math.cos(TAU * v)
            return (radius * math.sin(TAU * v) + 0.22 * u, -0.16 + math.cos(a) * r, 0.14 + math.sin(a) * r)
        b.add("body", *grid_surface(6, 26, lambda u, v: whorl(v, u), close_u=True), region=10)


add_spec("crab", b_crab, None, facing=True)


# ======================================================================================
# 20 shrimp_lobster -- segmented body, tail fan, antennae, pereiopods
# ======================================================================================
SHRIMP_PROFILE = [
    (0.000, 0.030, 0.030, 0.028, 0.010),
    (0.050, 0.055, 0.060, 0.055, 0.012),
    (0.120, 0.075, 0.080, 0.075, 0.012),
    (0.220, 0.080, 0.085, 0.080, 0.010),
    (0.350, 0.078, 0.082, 0.078, 0.006),
    (0.450, 0.075, 0.080, 0.076, 0.002),
    (0.560, 0.070, 0.078, 0.072, -0.004),
    (0.680, 0.062, 0.072, 0.064, -0.010),
    (0.800, 0.050, 0.060, 0.052, -0.014),
    (0.900, 0.036, 0.045, 0.038, -0.016),
    (0.960, 0.022, 0.028, 0.024, -0.014),
    (1.000, 0.012, 0.016, 0.013, -0.010),
]


def b_shrimp_lobster(b):
    L = 0.85
    fish_body(b, L, SHRIMP_PROFILE, 22, 14)
    # tail fan: 5 flat blades
    for i, a in enumerate((-0.62, -0.31, 0.0, 0.31, 0.62)):
        u = (math.sin(a), -math.cos(a), 0.0)
        add_fin(b, "fin_caudal", OUT_PECTORAL_LEAF, (0.0, -0.5 * L + 0.01, -0.005),
                u, (math.cos(a), math.sin(a), 0.0), sa=0.62, sb=0.62)
    # rostrum / spike at the head
    v, f = sweep_path([(0.0, 0.5 * L, 0.03), (0.0, 0.5 * L + 0.10, 0.05)],
                      [0.020, 0.003], segs=4, head_ext=0.1, tail_ext=1.0)
    b.add("body", v, f, smooth=True)
    # antennae
    for i in range(2):
        s = 1.0 if i == 0 else -1.0
        pts = []
        m = 10
        for k in range(m):
            t = k / (m - 1.0)
            pts.append((s * (0.018 + 0.17 * t), 0.385 + 0.25 * t,
                        0.025 + 0.23 * t * (1 - t) + 0.078 * t))
        v, f = sweep_path(pts, [0.008 * (1.0 - 0.6 * (k / (m - 1.0))) for k in range(m)],
                          segs=4, head_ext=0.15, tail_ext=0.8)
        b.add("tentacle_%02d" % i, v, f, smooth=True)
    if b.name == "shrimp_lobster":
        for s in (-1,1):
            for k in range(2):
                b.tube([(s*.025,.38,.031), (s*(.061+.045*k),.50,.103),
                        (s*(.101+.191*k),.64,.14), (s*(.11+.28*k),.82-.17*k,.081)],
                       [.008,.005,.003,.0015],"tentacle_%02d" % (k+3),region=11,segs=5)
            b.tube([(s*.037,.312,-.031), (s*.105,.401,-.089),(s*.108,.507,-.124)],
                   [.014,.008,.004], "limb_09",region=11,segs=5)
    # 8 pereiopods (walking legs)
    for side, s in ((0, 1.0), (1, -1.0)):
        for j in range(4):
            y0 = 0.24 - j * 0.075
            pts = [(s * 0.043, y0, -0.024), (s * 0.10, y0 - 0.02, -0.10),
                   (s * 0.12, y0 - 0.04, -0.18), (s * 0.11, y0 - 0.05, -0.23)]
            v, f = sweep_path(pts, [0.012, 0.010, 0.007, 0.004], segs=4,
                              head_ext=0.15, tail_ext=0.8)
            b.add("limb_%02d" % (side * 4 + j), v, f, smooth=True)
    # eyestalks
    for s in (1.0, -1.0):
        v, f = sweep_path([(s * 0.024, 0.36, 0.029), (s * 0.055, 0.44, 0.10),
                           (s * 0.060, 0.46, 0.125)],
                          [0.010, 0.009, 0.008], segs=4, head_ext=0.1, tail_ext=0.2)
        b.add("body", v, f, smooth=True)
        v, f = uv_sphere((s * 0.060, 0.46, 0.132), 0.021, 0.021, 0.019,
                         segs=7, rings=4)
        b.add("body", v, f, smooth=True, region=9)


add_spec("shrimp_lobster", b_shrimp_lobster, None, facing=True)


# ======================================================================================
# 21 starfish -- 5 pentaradial arms
# ======================================================================================
def b_starfish(b):
    v, f = uv_sphere((0, 0, 0.0), 0.13, 0.13, 0.055, segs=16, rings=5)
    b.add("body", v, f, smooth=True)
    # Crown-of-thorns sea star: many short arms with tapering aboral spines.
    for i in range(13):
        a = math.pi * 0.5 + TAU * i / 13.0
        pts = []
        m = 8
        for k in range(m):
            t = k / (m - 1.0)
            r = 0.06 + (0.31 + 0.03 * math.sin(5*a)) * t
            z = 0.015 + 0.02 * math.sin(math.pi * t) - 0.02 * t
            pts.append((math.cos(a) * r, math.sin(a) * r, z))
        ra = [0.030 * (1.0 - 0.85 * (k / (m - 1.0))) for k in range(m)]
        rb = [0.055 * (1.0 - 0.87 * (k / (m - 1.0))) for k in range(m)]
        for k in (1, 2, 3, 4, 5):
            x, y, z = pts[k]
            b.add("limb_%02d" % i, *sweep_path([(x, y, z), (x * 1.1, y * 1.1, z + 0.092 - 0.005 * k)],
                                                [0.016, 0.002], segs=4), region=11)
        v, f = sweep_path(pts, ra, rb, segs=7, head_ext=0.3, tail_ext=0.9)
        b.add("limb_%02d" % i, v, f, smooth=True)


add_spec("starfish", b_starfish, None, facing=False)


# ======================================================================================
# 22 sea_urchin -- three sets of 26 radiating spines
# ======================================================================================
def b_sea_urchin(b):
    v, f = uv_sphere((0, 0, 0), 0.17, 0.17, 0.17, segs=24, rings=14)
    b.add("body", v, f, smooth=True)
    for i in range(78):
        yy = 1.0 - 2.0 * (i + 0.5) / 78.0
        phi = math.acos(clamp(yy, -1.0, 1.0))
        th = 2.399963 * i
        d = Vector((math.sin(phi) * math.cos(th),
                    math.sin(phi) * math.sin(th),
                    math.cos(phi)))
        base = d * 0.165
        ln = 0.17 + 0.135 * (((i * 7) % 5) / 4.0)
        mid = d * (0.165 + ln * 0.55)
        tip = d * (0.165 + ln)
        v, f = sweep_path([tuple(base), tuple(mid), tuple(tip)],
                          [0.017, 0.010, 0.002], segs=4,
                          head_ext=0.2, tail_ext=1.4)
        b.add("limb_%02d" % (i % 26), v, f, smooth=True)


add_spec("sea_urchin", b_sea_urchin, None, facing=False)


# ======================================================================================
# 24 sea_slug -- nudibranch, rhinophores + gill plume + cerata
# ======================================================================================
SLUG_PROFILE = [
    (0.000, 0.030, 0.028, 0.026, 0.000),
    (0.060, 0.060, 0.045, 0.040, 0.004),
    (0.150, 0.075, 0.058, 0.050, 0.006),
    (0.300, 0.080, 0.062, 0.052, 0.004),
    (0.500, 0.075, 0.058, 0.048, 0.000),
    (0.700, 0.062, 0.050, 0.040, -0.004),
    (0.850, 0.045, 0.038, 0.030, -0.008),
    (0.950, 0.028, 0.024, 0.018, -0.010),
    (1.000, 0.014, 0.012, 0.009, -0.010),
]


def b_sea_slug(b):
    L = 0.55
    fish_body(b, L, SLUG_PROFILE, 16, 16)
    # rhinophores (club tipped)
    for i, s in ((0, 1.0), (1, -1.0)):
        v, f = sweep_path([(s * 0.017, 0.215, 0.011), (s * 0.040, 0.250, 0.115),
                           (s * 0.046, 0.268, 0.160)],
                          [0.011, 0.009, 0.015], segs=6,
                          head_ext=0.2, tail_ext=0.5)
        b.add("tentacle_%02d" % i, v, f, smooth=True)
    # gill plume
    for i in range(7):
        a = TAU * i / 7.0 + 0.3
        r0 = 0.035 + 0.020 * ((i % 3) / 2.0)
        v, f = sweep_path([(math.cos(a) * r0 * 0.25, -0.155, 0.008),
                           (math.cos(a) * (r0 + 0.02), -0.170, 0.095),
                           (math.cos(a) * (r0 + 0.03), -0.180, 0.135)],
                          [0.007, 0.006, 0.003], segs=4,
                          head_ext=0.2, tail_ext=0.8)
        b.add("tentacle_%02d" % (2 + i), v, f, smooth=True)
    # cerata: leaf-like dorsal projections
    for i in range(8):
        j = i // 2
        s = 1.0 if (i % 2 == 0) else -1.0
        y = 0.115 - j * 0.075
        add_fin(b, "blades", OUT_PECTORAL_LEAF,
                (s * 0.024, y, 0.010),
                (s * 0.75, -0.25, 0.56), (0.0, -1.0, 0.0),
                sa=0.75, sb=0.75, rays=11)
    add_eyes(b, 0.043, 0.232, 0.042, 0.011, segs=7, rings=4)


add_spec("sea_slug", b_sea_slug, None, facing=True)


# ======================================================================================
# 25 sea_cucumber -- leathery capsule, tube feet, oral tentacles
# ======================================================================================
CUCUMBER_PROFILE = [
    (0.000, 0.020, 0.020, 0.020, 0.000),
    (0.050, 0.070, 0.070, 0.068, 0.000),
    (0.150, 0.098, 0.100, 0.095, 0.000),
    (0.350, 0.108, 0.112, 0.105, 0.000),
    (0.550, 0.105, 0.108, 0.100, 0.000),
    (0.750, 0.092, 0.095, 0.088, 0.000),
    (0.900, 0.070, 0.072, 0.066, 0.000),
    (1.000, 0.030, 0.030, 0.028, 0.000),
]


def b_sea_cucumber(b):
    L = 0.55
    prof, _ = fish_body(b, L, CUCUMBER_PROFILE, 18, 20)
    # tube feet on the lower half
    for i in range(20):
        t = 0.12 + 0.72 * ((i * 13) % 20) / 19.0
        a = TAU * ((i * 7) % 20) / 20.0
        rx, rzt, rzb, z0 = prof_at(prof, t)
        y = 0.5 * L - t * L
        if math.sin(a) < 0.0:
            px = 0.80 * rx * L * math.cos(a)
            pz = (z0 + 0.80 * rzb * L * math.sin(a))
        else:
            px = 0.80 * rx * L * math.cos(a)
            pz = (z0 + 0.80 * rzt * L * math.sin(a))
        base = (px, y, pz)
        tip = (px * 1.49, y, z0 + (pz - z0) * 1.48)
        v, f = sweep_path([base, tip], [0.017, 0.005], segs=4,
                          head_ext=0.3, tail_ext=1.3)
        b.add("limb_%02d" % i, v, f, smooth=True)
    # 8 oral tentacles at the mouth (+Y)
    for i in range(8):
        a = TAU * i / 8.0
        dx, dz = math.cos(a), math.sin(a)
        pts = []
        m = 4
        for k in range(m):
            t = k / (m - 1.0)
            rad = 0.014 + 0.065 * t
            pts.append((dx * rad, 0.5 * L - 0.029 + 0.131 * t,
                        dz * rad + 0.01 * t))
        v, f = sweep_path(pts, [0.012, 0.010, 0.008, 0.004], segs=5,
                          head_ext=0.2, tail_ext=1.0)
        b.add("tentacle_%02d" % i, v, f, smooth=True)


add_spec("sea_cucumber", b_sea_cucumber, None, facing=True)


# ======================================================================================
# 26 brittle_star -- small disc + 5 long whip arms
# ======================================================================================
def b_brittle_star(b):
    v, f = uv_sphere((0, 0, 0), 0.09, 0.09, 0.028, segs=16, rings=5)
    b.add("body", v, f, smooth=True)
    for i in range(5):
        a = math.pi * 0.5 + TAU * i / 5.0
        pts = []
        m = 16
        for k in range(m):
            t = k / (m - 1.0)
            r = 0.045 + 0.46 * t
            z = 0.008 + 0.02 * math.sin(math.pi * t) - 0.012 * t
            wob = 0.02 * math.sin(TAU * t * 1.7 + i) * t
            pts.append((math.cos(a) * r - math.sin(a) * wob,
                        math.sin(a) * r + math.cos(a) * wob, z))
        for k in range(2,13,2):
            for side in (-1, 1):
                x,y,z = pts[k]
                d = (.048-.002*k)*side
                b.tube([(x,y,z), (x-d*math.sin(a),y+d*math.cos(a),z+.011)],
                       [.006,.001], "limb_%02d" % i, segs=4)
        ra = [0.012 * (1.0 - 0.75 * (k / (m - 1.0))) for k in range(m)]
        rb = [0.020 * (1.0 - 0.82 * (k / (m - 1.0))) for k in range(m)]
        v, f = sweep_path(pts, ra, rb, segs=5, head_ext=0.2, tail_ext=1.0)
        b.add("limb_%02d" % i, v, f, smooth=True)


add_spec("brittle_star", b_brittle_star, None, facing=False)


# ======================================================================================
# 28 ctenophore -- comb jelly, ovoid + comb rows + 2 tentacles
# ======================================================================================
def b_ctenophore(b):
    v, f = uv_sphere((0, 0, 0.02), 0.130, 0.140, 0.200, segs=28, rings=15)
    b.add("body", v, f, smooth=True)
    # 8 comb rows: raised strips running pole to pole
    for k in range(8):
        th = TAU * k / 8.0 + 0.2

        def row_fn(u, v, th=th):
            t = u
            z = -0.165 + 0.34 * t
            fac = math.sqrt(max(0.0, 1.0 - (z / 0.20) ** 2))
            rx, ry = 0.130 * fac * 1.05, 0.140 * fac * 1.05
            a2 = th + (v - 0.5) * 0.30
            return (rx * math.cos(a2), ry * math.sin(a2), z)

        v, f = grid_surface(18, 2, row_fn)
        b.add("blades", v, f, smooth=True)
    # 2 long trailing tentacles
    for i in range(2):
        s = 1.0 if i == 0 else -1.0
        pts = []
        m = 14
        for k in range(m):
            t = k / (m - 1.0)
            pts.append((s * (0.03 + 0.05 * t + 0.02 * math.sin(TAU * t * 1.5)),
                        -0.02 - 0.60 * t,
                        -0.10 - 0.30 * t))
        v, f = sweep_path(pts, [0.006 * (1.0 - 0.5 * (k / (m - 1.0))) for k in range(m)],
                          segs=4, head_ext=0.2, tail_ext=1.0)
        b.add("tentacle_%02d" % i, v, f, smooth=True)


add_spec("ctenophore", b_ctenophore, None, facing=False)


# ======================================================================================
# 29 coral_branching -- recursive staghorn colony
# ======================================================================================
def prand(i):
    x = math.sin(i * 127.1 + 311.7) * 43758.5453
    return x - math.floor(x)


def _coral_group(depth, idx):
    if depth == 0:
        return "body"
    if depth == 1:
        return "limb_%02d" % idx
    if depth == 2:
        return "limb_%02d" % (2 + idx)
    if depth == 3:
        return "limb_%02d" % (6 + idx)
    return "blades"


def _coral_branch(b, start, direction, length, radius, depth, idx):
    d = Vector(direction).normalized()
    n_st = 4 if depth < 4 else 3
    perp = d.cross(Vector((0.0, 1.0, 0.0)))
    if perp.length < 1e-5:
        perp = Vector((0.0, 0.0, 1.0)).cross(d)
    if perp.length < 1e-5:
        perp = Vector((1.0, 0.0, 0.0))
    perp.normalize()
    bend = 0.10 + 0.12 * prand(idx * 5 + depth * 19)
    pts = []
    for k in range(n_st):
        t = k / (n_st - 1.0)
        p = (Vector(start) + d * (length * t) + perp * (bend * length * t * t)
             + Vector((0.0, 0.0, 0.05 * length * t * t)))
        pts.append(tuple(p))
    ra = [radius * (1.0 - 0.30 * (k / (n_st - 1.0))) for k in range(n_st)]
    segs = (12, 10, 8, 7, 6)[depth]
    v, f = sweep_path(pts, ra, segs=segs, head_ext=0.2, tail_ext=0.8)
    b.add(_coral_group(depth, idx), v, f, smooth=True)
    if depth >= 4:
        return
    tip = Vector(pts[-1])
    for c in range(2):
        ang = math.radians(36.0 + 28.0 * prand(idx * 13 + c * 7 + depth * 3))
        roll = (prand(idx * 23 + c * 11 + depth * 5) - 0.5) * 1.7
        # rotation axis near +Y so the antler colony fans out in the XZ plane, with
        # a little roll for 3D volume
        axis = Vector((math.sin(roll), math.cos(roll), 0.0))
        nd = Quaternion(axis.normalized(), ang * (1.0 if c == 0 else -1.0)) @ d
        nd = (nd + Vector((0.0, 0.0, 0.22))).normalized()
        new_len = length * (0.78 + 0.07 * prand(idx * 3 + c + 7))
        new_rad = max(0.005, radius * 0.66)
        _coral_branch(b, tip, nd, new_len, new_rad, depth + 1,
                      idx * 2 + c if depth > 0 else c)


def b_coral_branching(b):
    _coral_branch(b, (0.0, 0.0, -0.48), (0.03, 0.02, 1.0), 0.26, 0.060, 0, 0)
    for i in range(3):
        a = TAU * i / 3
        _coral_branch(b, (.01, 0, -.34), (.83*math.cos(a), .83*math.sin(a), .81),
                      .24, .038, 3, i+8)


add_spec("coral_branching", b_coral_branching, None, facing=False)


# ======================================================================================
# 30 coral_brain -- dome with meandering grooves
# ======================================================================================
def b_coral_brain(b):
    RX, RY, H = 0.34, 0.34, 0.22
    nu, nv = 60, 20

    def dome_fn(u, v):
        a = TAU * u
        r = v
        z = H * ((1.0 - r * r) ** 0.55)
        z += 0.020 * math.sin(7.0 * a + 4.0 * math.pi * r) * math.sin(math.pi * (r ** 0.8))
        return (RX * r * math.cos(a), RY * r * math.sin(a), z)

    v, f = grid_surface(nu, nv, dome_fn, close_u=True)
    b.add("body", v, f, smooth=True)

    def floor_fn(u, v):
        a = TAU * u
        r = v
        return (RX * r * math.cos(a), RY * r * math.sin(a), 0.0)

    v, f = grid_surface(nu, 2, floor_fn, close_u=True)
    b.add("body", v, f, smooth=True)


add_spec("coral_brain", b_coral_brain, None, facing=False)


# ======================================================================================
# 32 brachiopod -- two valves + pedicle stalk
# ======================================================================================
def b_brachiopod(b):
    RX, RY, H = 0.20, 0.26, 0.13
    nu, nv = 42, 9

    def top_fn(u, v):
        a = TAU * u
        r = v
        z = H * ((1.0 - r * r) ** 0.70)
        z += 0.012 * math.cos(9.0 * a) * r
        return (RX * r * math.cos(a), RY * r * math.sin(a), z)

    v, f = grid_surface(nu, nv, top_fn, close_u=True)
    b.add("body", v, f, smooth=True)

    def bot_fn(u, v):
        a = TAU * u
        r = v
        z = -H * 0.55 * ((1.0 - r * r) ** 0.80)
        z -= 0.010 * math.cos(9.0 * a) * r
        return (RX * r * math.cos(a), RY * r * math.sin(a), z)

    v, f = grid_surface(nu, nv, bot_fn, close_u=True)
    b.add("body", v, f, smooth=True)

    v, f = sweep_path([(0.0, -0.185, -0.018), (0.0, -0.235, -0.14),
                       (0.0, -0.225, -0.24), (0.0, -0.185, -0.32)],
                      [0.032, 0.026, 0.020, 0.012], segs=6,
                      head_ext=0.2, tail_ext=0.8)
    b.add("stalk", v, f, smooth=True)


add_spec("brachiopod", b_brachiopod, None, facing=False)


# ======================================================================================
# 33 sand_dollar -- flat test with 5-petal pattern
# ======================================================================================
def b_sand_dollar(b):
    R, H = 0.42, 0.035
    nu, nv = 48, 12

    def petal(u, v):
        a = TAU * u
        win = math.sin(math.pi * min(1.0, v * 1.05)) ** 1.5
        return 0.010 * (0.5 + 0.5 * math.cos(5.0 * a + math.pi)) * win

    def top_fn(u, v):
        a = TAU * u
        r = v
        z = H * ((1.0 - r * r) ** 0.5) + petal(u, v) - 0.004
        return (R * r * math.cos(a), R * r * math.sin(a), z)

    def bot_fn(u, v):
        a = TAU * u
        r = v
        z = -H * 0.8 * ((1.0 - r * r) ** 0.5) + 0.002
        return (R * r * math.cos(a), R * r * math.sin(a), z)

    v, f = grid_surface(nu, nv, top_fn, close_u=True)
    b.add("body", v, f, smooth=True)
    v, f = grid_surface(nu, nv, bot_fn, close_u=True)
    b.add("body", v, f, smooth=True)
    # rim wall
    top_ring = []
    bot_ring = []
    for i in range(nu):
        a = TAU * i / nu
        top_ring.append((R * math.cos(a), R * math.sin(a), -0.004))
        bot_ring.append((R * math.cos(a), R * math.sin(a), 0.002))
    v, f = sweep_rings([top_ring, bot_ring], cap_start=False, cap_end=False)
    b.add("body", v, f, smooth=True)


add_spec("sand_dollar", b_sand_dollar, None, facing=False)

for form in ("swordfish", "sailfish", "lionfish"):
    add_spec(form, b_fish_fusiform, {"axis": "Y", "bones": 5})
add_spec("hammerhead", b_shark, {"axis": "Y", "bones": 6})
add_spec("orca", b_dolphin, {"axis": "Y", "bones": 6})
add_spec("hermit_crab", b_crab, None, facing=True)


def register_catalogue():
    """Resolve body plans before touching any output, including on filtered builds."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from atlas_models import make_builder
    from species_models import SPECIALIZE
    from deep_models import SPECIALIZE as deep_models
    from reef_and_trench import SPECIALIZE as reef_and_trench
    from medusa_portraits import SPECIALIZE as medusae
    from seahorse_portraits import SPECIALIZE as seahorses
    from cephalopod_portraits import SPECIALIZE as cephalopods
    from shore_crabs import SPECIALIZE as crabs
    from sea_star_portraits import SPECIALIZE as sea_stars
    from lionfish_portrait import SPECIALIZE as lionfish
    builders = {**SPECIALIZE, **deep_models, **reef_and_trench,
                **medusae, **seahorses, **cephalopods, **crabs, **sea_stars, **lionfish}
    folder = os.path.join(ROOT, "data", "species")
    plans = {spec["name"]: spec for spec in SPECS}
    by_mesh = {}
    for filename in sorted(os.listdir(folder)):
        if not filename.endswith(".json"):
            continue
        with open(os.path.join(folder, filename), encoding="utf-8-sig") as source:
            entry = json.load(source)
        name = entry["base_mesh"]
        plan = entry.get("body_plan", name)
        if name in by_mesh:
            raise ValueError("Multiple species use mesh " + name)
        spec = dict(plans[plan], name=name, species_id=entry["id"], body_plan=plan)
        if name in builders:
            spec['specialize'] = builders[name]
        elif entry.get('atlas_profile'):
            spec['specialize'] = make_builder(entry)
            if plan in FLUKE_RIGS:
                FLUKE_RIGS.add(name)
        elif name != plan:
            spec["specialize"] = builders[name]
        by_mesh[name] = spec
    SPECS[:] = [by_mesh[key] for key in plans] + [
        by_mesh[key] for key in sorted(by_mesh.keys() - plans.keys())]



if __name__ == "__main__":
    register_catalogue()
    main()
