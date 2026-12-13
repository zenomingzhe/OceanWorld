#!/usr/bin/env python3
"""OceanWorld procedural environment asset builder (Blender 5.3, headless).

Generates every asset from docs/ASSET_CONTRACT.md section 2:

    terrain_reef, terrain_kelp_forest, terrain_open_sand,
    coral_branching_prop, coral_fan, coral_table, coral_tube,
    kelp, seagrass, rock_a, rock_b, rock_c, mineral_vent, shipwreck, cloud_proxy

Outputs (all regenerated in place, run is idempotent):
    assets/environment/<name>.glb        glTF binary, +Y up, 1 unit = 1 metre
    assets/environment/manifest.json     {name, tris, verts, size_m, file, bytes}
    blender/environment/<name>.blend     one scene per asset

Run:
    blender.exe --background --factory-startup \
        --python blender/export_scripts/build_environment.py

Everything is procedural: topology is hand-built with mathutils/bmesh and displaced with
mathutils.noise (Blender's Perlin fBm / turbulence / Voronoi).  No external assets, no network.
All randomness is seeded, so every run produces the same geometry.  Each asset is isolated in a
fresh scene and wrapped in try/except; one failure never stops the batch.

Conventions used by this generator
----------------------------------
* 1 Blender unit = 1 metre.  Exported with export_yup=True (glTF +Y up, -Z forward in Godot).
* Terrain tiles: 300 x 300 m, 320 x 320 quads (204 800 tris), origin at the tile centre and the
  height range centred on Z: z in [-relief/2, +relief/2].  Relief is the full peak-to-trough
  amplitude (reef 16 m, kelp forest 28 m, open sand 45 m).
* props (corals, kelp, seagrass, rocks, shipwreck) sit on the XY plane: origin at the base
  centre, lowest vertex at z = 0 (except cloud_proxy which is centred on the origin).
* One material per mesh: Principled BSDF, base colour (0.72, 0.72, 0.74), roughness 0.55,
  metallic 0.0, no textures.  Backface culling off (glTF doubleSided = true) because kelp blades,
  coral fans and the wreck's inner shell are single-layer ribbons.
* kelp has vertex groups ``stalk`` and ``blades`` (mandatory for the Godot sway shader).  glTF
  cannot carry vertex groups on unskinned meshes, so the same mask is additionally baked into
  UV0 (u = 0 stalk / u = 1 blades, v = normalised height) for the shader to sample.
"""

import bpy
import bmesh
import json
import math
import os
import random
import re
import sys
import time
import traceback

from mathutils import Matrix, Vector, noise

TAU = math.tau
PI = math.pi
Z_AXIS = Vector((0.0, 0.0, 1.0))

# --------------------------------------------------------------------------------------------
# paths -- everything is derived from this file so the script can be launched from any CWD
# --------------------------------------------------------------------------------------------
_HERE = os.path.dirname(os.path.abspath(__file__))
_BLENDER_DIR = os.path.dirname(_HERE)
_PROJECT_ROOT = os.path.dirname(_BLENDER_DIR)
ASSET_DIR = os.path.join(_PROJECT_ROOT, "assets", "environment")
BLEND_DIR = os.path.join(_BLENDER_DIR, "environment")
MANIFEST_PATH = os.path.join(ASSET_DIR, "manifest.json")

# --------------------------------------------------------------------------------------------
# shared constants
# --------------------------------------------------------------------------------------------
MATERIAL_COLOR = (0.72, 0.72, 0.74, 1.0)
MATERIAL_ROUGHNESS = 0.55
MATERIAL_METALLIC = 0.0

TERRAIN_SIZE = 300.0
# 320 x 320 quads = 204 800 triangles per tile, ~0.94 m between vertices.  The old 160 x 160
# grid (1.9 m) is what produced the hard rectangular facets in the Godot lighting: each quad
# was wider than the dune detail it had to represent.
TERRAIN_QUADS = 320
TERRAIN_RELIEF = {
    "terrain_reef": 16.0,          # contract: 8 - 25 m of relief
    "terrain_kelp_forest": 28.0,   # contract: 18 - 40 m of relief
    "terrain_open_sand": 45.0,     # contract: 35 - 70 m of relief
}
# low-pass passes applied to the sampled height field before it is triangulated: removes the
# per-quad crease that made large dunes read as faceted blocks
TERRAIN_SMOOTH_PASSES = 1

# triangle budgets from the asset contract (min, max); terrain is checked for its own range.
TRI_BUDGET = {
    "terrain_reef": (150000, 210000),
    "terrain_kelp_forest": (150000, 210000),
    "terrain_open_sand": (150000, 210000),
    "coral_branching_prop": (400, 2500),
    "coral_fan": (400, 2500),
    "coral_table": (400, 2500),
    "coral_tube": (400, 2500),
    "kelp": (800, 2000),
    "seagrass": (300, 900),
    "rock_a": (300, 800),
    "rock_b": (300, 800),
    "rock_c": (300, 800),
    "mineral_vent": (800, 2500),
    "shipwreck": (3000, 9000),
    "cloud_proxy": (12, 12),
}

MIN_GLB_BYTES = 2048


# --------------------------------------------------------------------------------------------
# tiny math helpers
# --------------------------------------------------------------------------------------------
def clamp(x, lo, hi):
    if x < lo:
        return lo
    if x > hi:
        return hi
    return x


def smoothstep(edge0, edge1, x):
    if edge1 == edge0:
        return 0.0 if x < edge0 else 1.0
    t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def fbm(x, y, z, octaves=4, H=0.7, lacunarity=2.0):
    """Blender's Perlin fractal noise, deterministic, roughly in [-1, 1]."""
    return float(noise.fractal(Vector((x, y, z)), H, lacunarity, octaves))


def ridged(x, y, z, octaves=4, H=0.9, lacunarity=2.0):
    """1 - |fBm|: sharp crests where the noise crosses zero."""
    return 1.0 - abs(fbm(x, y, z, octaves, H, lacunarity))


def voronoi_dists(x, y, z):
    """Blender Voronoi: [distance_to_4_closest_features]; index 0 is the closest."""
    return noise.voronoi(Vector((x, y, z)))[0]


# --------------------------------------------------------------------------------------------
# scene / material / mesh plumbing
# --------------------------------------------------------------------------------------------
def reset_scene():
    """Fresh empty scene, metric units.  Keeps installed add-ons (glTF) available."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0  # no .blend1 backups
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def make_material(name="MAT_environment"):
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:  # Blender < 6.0 still needs this flag before node access
        mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        out = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None)
        if out is None:
            out = nodes.new("ShaderNodeOutputMaterial")
        mat.node_tree.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def set_input(key, value):
        socket = bsdf.inputs.get(key)
        if socket is not None:
            socket.default_value = value

    set_input("Base Color", MATERIAL_COLOR)
    set_input("Roughness", MATERIAL_ROUGHNESS)
    set_input("Metallic", MATERIAL_METALLIC)
    mat.use_backface_culling = False  # -> glTF "doubleSided": true
    mat.diffuse_color = MATERIAL_COLOR
    mat.roughness = MATERIAL_ROUGHNESS
    mat.metallic = MATERIAL_METALLIC
    return mat


class MeshBuilder:
    """Accumulates verts/faces/smooth-flags/tags and bakes them into one mesh object."""

    def __init__(self):
        self.verts = []        # [(x, y, z)]
        self.faces = []        # [(i, j, k, ...)]
        self.smooth = []       # per-face shade-smooth flag
        self.uv = []           # per-vertex (u, v) or None
        self.leaves = {}
        self.tags = {}         # vertex-group name -> [vertex index]

    def vert(self, co, tag=None, uv=None):
        idx = len(self.verts)
        self.verts.append((float(co[0]), float(co[1]), float(co[2])))
        self.uv.append(uv)
        if tag is not None:
            self.tags.setdefault(tag, []).append(idx)
        return idx

    def face(self, indices, smooth=True):
        self.faces.append(tuple(int(i) for i in indices))
        self.smooth.append(bool(smooth))

    def to_object(self, name, material, recalc_normals=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.validate(verbose=False)
        if recalc_normals:
            bm = bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(mesh)
            bm.free()
        flags = list(self.smooth[: len(mesh.polygons)])
        if len(flags) < len(mesh.polygons):
            flags.extend([True] * (len(mesh.polygons) - len(flags)))
        mesh.polygons.foreach_set("use_smooth", flags)
        mesh.update()

        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mesh.materials.append(material)

        if any(u is not None for u in self.uv):
            layer = mesh.uv_layers.new(name="UVMap")
            data = layer.data
            for loop in mesh.loops:
                vi = loop.vertex_index
                uv = self.uv[vi] if vi < len(self.uv) else None
                data[loop.index].uv = (0.0, 0.0) if uv is None else uv
        if self.leaves:
            leaf_layer = mesh.uv_layers.new(name="Leaf")
            for loop in mesh.loops:
                leaf_layer.data[loop.index].uv = self.leaves.get(loop.vertex_index, (0.5, 0.0))

        for group_name, indices in self.tags.items():
            if not indices:
                continue
            group = obj.vertex_groups.new(name=group_name)
            group.add(sorted(set(indices)), 1.0, "REPLACE")
        return obj


def shift_to_ground(mb, target_z=0.0):
    """Translate the accumulated geometry so its lowest vertex sits at target_z."""
    if not mb.verts:
        return
    min_z = min(v[2] for v in mb.verts)
    dz = target_z - min_z
    if abs(dz) > 1e-9:
        mb.verts = [(x, y, z + dz) for (x, y, z) in mb.verts]


# --------------------------------------------------------------------------------------------
# primitive helpers (all operate on a MeshBuilder)
# --------------------------------------------------------------------------------------------
def add_grid(mb, grid, smooth=True, flip=False, tag=None):
    """grid: list of rows; each row is a list of points.  Returns the index grid."""
    idx = [[mb.vert(point, tag) for point in row] for row in grid]
    rows = len(idx)
    cols = len(idx[0])
    for r in range(rows - 1):
        for c in range(cols - 1):
            quad = (idx[r][c], idx[r][c + 1], idx[r + 1][c + 1], idx[r + 1][c])
            if flip:
                quad = tuple(reversed(quad))
            mb.face(quad, smooth)
    return idx


def add_tube(mb, points, radii, sides=6, tag=None, smooth=True,
             cap_start=True, cap_end=True, phase=0.0):
    """Sweep a circular cross-section along a polyline.  Returns the ring index lists."""
    pts = [Vector(p) for p in points]
    if len(pts) < 2:
        return []
    rings = []
    for i, point in enumerate(pts):
        if i == 0:
            tangent = pts[1] - pts[0]
        elif i == len(pts) - 1:
            tangent = pts[-1] - pts[-2]
        else:
            tangent = pts[i + 1] - pts[i - 1]
        if tangent.length < 1e-9:
            tangent = Z_AXIS.copy()
        tangent.normalize()
        ref = Z_AXIS if abs(tangent.dot(Z_AXIS)) < 0.95 else Vector((1.0, 0.0, 0.0))
        u = ref.cross(tangent)
        if u.length < 1e-9:
            u = Vector((1.0, 0.0, 0.0))
        u.normalize()
        v = tangent.cross(u)  # u x v == tangent -> rings wind outward
        radius = radii[i] if i < len(radii) else radii[-1]
        ring = []
        for s in range(sides):
            angle = TAU * s / sides + phase
            pos = point + (u * math.cos(angle) + v * math.sin(angle)) * radius
            ring.append(mb.vert(pos, tag))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for s in range(sides):
            s2 = (s + 1) % sides
            mb.face((rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s]), smooth)
    if cap_start:
        mb.face(tuple(reversed(rings[0])), False)
    if cap_end:
        mb.face(tuple(rings[-1]), False)
    return rings


def add_blade(mb, origin, azimuth, length, width_max, elev_deg, droop,
              rows, cols, tag=None, smooth=True, phase=0.0, lateral=0.08, twist=0.0):
    """A curved, ruffled leaf ribbon in a vertical plane (double-sided via the material)."""
    origin = Vector(origin)
    out = Vector((math.cos(azimuth), math.sin(azimuth), 0.0))
    across = Vector((-math.sin(azimuth), math.cos(azimuth), 0.0))
    elev = math.radians(elev_deg)
    grid = []
    for r in range(rows):
        s = r / (rows - 1)
        along = length * math.cos(elev) * s * (1.0 - 0.12 * s)
        rise = length * (math.sin(elev) * s - droop * s * s)
        lat = lateral * length * math.sin(phase + s * 3.1) * s
        centre = origin + out * along + across * lat + Z_AXIS * rise
        width = width_max * (0.10 + 0.90 * math.sin(PI * s) ** 0.72)
        width *= (1.0 - 0.55 * s ** 3)
        theta = twist * s  # twist the blade around its own length so it catches the light
        across_row = across * math.cos(theta) + Z_AXIS * math.sin(theta)
        row = []
        for c in range(cols):
            q = c / (cols - 1) - 0.5
            ruffle = 1.0 + 0.22 * math.sin(s * 19.5 + phase * 1.7 + q * 2.8)
            cup = abs(q) * width * (0.30 + 0.22 * math.sin(phase + s * 15.0))
            row.append(centre + across_row * (q * width * ruffle) + out * cup)
        grid.append(row)
    # Local leaf coordinates for veins and edge curl. Keep the stalk mask in UV0.
    start = len(mb.verts)
    add_grid(mb, grid, smooth=smooth, tag=tag)
    for i in range(rows * cols):
        mb.leaves[start + i] = (i % cols / (cols - 1), i // cols / (rows - 1))
    return grid


def add_box8(mb, corners, smooth=False, tag=None):
    """Corners: bottom ring 0-3 then top ring 4-7 (same winding, see add_box_centered)."""
    i = [mb.vert(c, tag) for c in corners]
    b0, b1, b2, b3, t0, t1, t2, t3 = i
    mb.face((b0, b3, b2, b1), smooth)
    mb.face((t0, t1, t2, t3), smooth)
    mb.face((b0, b1, t1, t0), smooth)
    mb.face((b1, b2, t2, t1), smooth)
    mb.face((b2, b3, t3, t2), smooth)
    mb.face((b3, b0, t0, t3), smooth)


def add_box_centered(mb, center, size, smooth=False, tag=None):
    cx, cy, cz = center
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    add_box8(mb, [
        (cx - hx, cy - hy, cz - hz), (cx + hx, cy - hy, cz - hz),
        (cx + hx, cy + hy, cz - hz), (cx - hx, cy + hy, cz - hz),
        (cx - hx, cy - hy, cz + hz), (cx + hx, cy - hy, cz + hz),
        (cx + hx, cy + hy, cz + hz), (cx - hx, cy + hy, cz + hz),
    ], smooth=smooth, tag=tag)


def add_beam(mb, p0, p1, width, height, up_hint=Z_AXIS, smooth=False, tag=None):
    """Rectangular beam between two points."""
    p0 = Vector(p0)
    p1 = Vector(p1)
    direction = p1 - p0
    if direction.length < 1e-9:
        return
    direction.normalize()
    side = direction.cross(up_hint)
    if side.length < 1e-9:
        side = direction.cross(Vector((1.0, 0.0, 0.0)))
    side.normalize()
    up = side.cross(direction).normalized()
    hw = width * 0.5
    hh = height * 0.5
    corners = []
    for base, sign in ((p0, 1.0), (p1, -1.0)):
        corners.extend([
            base - side * hw - up * hh, base + side * hw - up * hh,
            base + side * hw + up * hh, base - side * hw + up * hh,
        ])
    add_box8(mb, corners, smooth=smooth, tag=tag)


def add_shell_box(mb, q00, q10, q11, q01, thickness, smooth=False, tag=None):
    """A solid plank: outer face q00-q01 plus thickness inward along the face normal."""
    p00, p10, p11, p01 = Vector(q00), Vector(q10), Vector(q11), Vector(q01)
    normal = (p10 - p00).cross(p01 - p00)
    if normal.length < 1e-12:
        normal = Vector((0.0, 0.0, 1.0))
    normal.normalize()
    inner = [p - normal * thickness for p in (p00, p10, p11, p01)]
    b = [mb.vert(p, tag) for p in (p00, p10, p11, p01)]
    t = [mb.vert(p, tag) for p in inner]
    mb.face((b[0], b[1], b[2], b[3]), smooth)
    mb.face((t[0], t[3], t[2], t[1]), smooth)
    mb.face((b[0], t[0], t[1], b[1]), smooth)
    mb.face((b[1], t[1], t[2], b[2]), smooth)
    mb.face((b[2], t[2], t[3], b[3]), smooth)
    mb.face((b[3], t[3], t[0], b[0]), smooth)


def add_ribbon_segment(mb, p0, p1, width0, width1, plane_normal, smooth=True, tag=None):
    """One quad connecting two points in a plane (used by the sea fan lattice)."""
    p0 = Vector(p0)
    p1 = Vector(p1)
    direction = p1 - p0
    if direction.length < 1e-9:
        return
    direction.normalize()
    across = Vector(plane_normal).cross(direction)
    if across.length < 1e-9:
        return
    across.normalize()
    a = mb.vert(p0 + across * (width0 * 0.5), tag)
    b = mb.vert(p0 - across * (width0 * 0.5), tag)
    c = mb.vert(p1 - across * (width1 * 0.5), tag)
    d = mb.vert(p1 + across * (width1 * 0.5), tag)
    mb.face((a, b, c, d), smooth)


# ============================================================================================
# TERRAIN
# ============================================================================================
def _terrain_reef_height(x, y):
    """Reef flat: raised reef banks carrying coral-head mounds, cut by sinuous sandy channels.

    The ground is deliberately *flat between* the reef structures: a seabed reads as a seabed
    when there are level sand areas next to 5-12 m reef banks, not when the whole tile is one
    rolling noise field.
    """
    broad = 2.2 * fbm(x / 165.0, y / 165.0, 0.0, 2, 0.55, 2.0)
    patch = smoothstep(-0.06, 0.34, fbm(x / 88.0, y / 88.0, 31.0, 2, 0.50, 2.0))
    bank = 0.0
    for distance in voronoi_dists(x / 68.0, y / 68.0, 24.0):
        bank += math.exp(-(distance / 0.48) ** 2)
    heads = 0.0
    for distance in voronoi_dists(x / 17.0, y / 17.0, 77.0):
        heads += math.exp(-(distance / 0.33) ** 2)
    reef = (7.6 * bank + 3.8 * heads) * patch
    # sinuous sandy channels: cut into the reef and flatten the floor
    ch_field = ridged(x / 78.0, y / 58.0, 3.7, 2, 0.60, 2.0)
    channel = smoothstep(0.58, 0.88, ch_field)
    h = broad + reef * (1.0 - 0.68 * channel) - 3.4 * channel
    # sand ripples (11 m wavelength) + fine knolls: the detail that survives at distance
    warp = fbm(x / 60.0, y / 60.0, 11.0, 2, 0.50, 2.0)
    h += 0.30 * math.sin((x * 0.62 + y * 0.38) * TAU / 11.0 + warp * 2.6)
    h += 0.55 * fbm(x / 30.0, y / 30.0, 7.3, 2, 0.50, 2.0)
    h += 0.16 * fbm(x / 14.0, y / 14.0, 19.7, 2, 0.45, 2.0)
    return h


def _terrain_kelp_height(x, y):
    """Rocky boulder seabed: rounded bedrock ridges with cobble fields between them."""
    base = 4.6 * fbm(x / 130.0, y / 110.0, 5.5, 3, 0.55, 2.0)
    # two crossing ridge systems, rounded crests (smoothstep instead of ridged^k)
    r1 = smoothstep(0.26, 0.90, ridged(x / 92.0, y / 36.0, 13.3, 2, 0.62, 2.0))
    r2 = smoothstep(0.36, 0.90, ridged(x / 38.0, y / 86.0, 17.9, 2, 0.55, 2.0))
    # boulder clusters
    boulders = 0.0
    for distance in voronoi_dists(x / 11.0, y / 11.0, 41.0):
        boulders += math.exp(-(distance / 0.24) ** 2)
    mask = smoothstep(0.10, 0.55, fbm(x / 55.0, y / 55.0, 23.7, 2, 0.50, 2.0))
    mid = 1.6 * fbm(x / 40.0, y / 40.0, 9.1, 2, 0.50, 2.0)
    rubble = 0.30 * math.sin((x * 0.50 - y * 0.66) * TAU / 10.0
                             + fbm(x / 42.0, y / 42.0, 3.1, 2, 0.50, 2.0) * 2.2)
    return base + 7.6 * r1 + 3.8 * r2 + 3.0 * boulders * mask + mid + rubble


def _terrain_sand_height(x, y):
    """Rippled sand plain: long dunes, flat troughs, wind-blown 11 m ripples."""
    warp = 3.2 * fbm(x / 160.0, y / 160.0, 2.2, 2, 0.50, 2.0)
    dunes = 6.4 * fbm(x / 140.0 + warp * 0.025, y / 100.0 - warp * 0.020,
                      6.6, 2, 0.55, 2.0)
    undulation = 1.7 * fbm(x / 52.0, y / 52.0, 12.4, 2, 0.50, 2.0)
    # asymmetric wave ripples: 11 m wavelength, slightly warped so they read as water made
    phase = (x * 0.40 + y * 0.30) * TAU / 11.0 + warp * 1.8
    ripple = 0.42 * math.sin(phase) + 0.14 * math.sin(phase * 2.0 + 1.1)
    fine = 0.12 * fbm(x / 12.0, y / 12.0, 17.8, 2, 0.45, 2.0)
    return dunes + undulation + ripple + fine


def _smooth_heightfield(heights, count, passes):
    """Binomial 3x3 low-pass over the sampled grid (edges clamped).

    This is what turns a sampled noise field into readable dunes: the 1-2 m sampling noise that
    used to show up as per-quad creases is removed while the 10 m+ dunes are preserved.
    """
    for _ in range(max(0, int(passes))):
        out = list(heights)
        for j in range(count):
            row = j * count
            up = max(0, j - 1) * count
            dn = min(count - 1, j + 1) * count
            for i in range(count):
                il = i - 1 if i > 0 else 0
                ir = i + 1 if i < count - 1 else count - 1
                out[row + i] = 0.25 * heights[row + i] + \
                    0.125 * (heights[row + il] + heights[row + ir] +
                             heights[up + i] + heights[dn + i]) + \
                    0.0625 * (heights[up + il] + heights[up + ir] +
                              heights[dn + il] + heights[dn + ir])
        heights = out
    return heights


def _build_terrain(name, height_fn, relief):
    n = TERRAIN_QUADS
    size = TERRAIN_SIZE
    half = size * 0.5
    step = size / n
    count = n + 1
    z_min = -relief * 0.5
    z_max = relief * 0.5

    heights = [0.0] * (count * count)
    for j in range(count):
        y = -half + j * step
        row = j * count
        for i in range(count):
            heights[row + i] = height_fn(-half + i * step, y)
    heights = _smooth_heightfield(heights, count, TERRAIN_SMOOTH_PASSES)

    lo = min(heights)
    hi = max(heights)
    span = hi - lo
    if span < 1e-6:
        span = 1.0
    scale = (z_max - z_min) / span

    mb = MeshBuilder()
    for j in range(count):
        row = j * count
        for i in range(count):
            x = -half + i * step
            y = -half + j * step
            z = z_min + (heights[row + i] - lo) * scale
            mb.vert((x, y, z))
    for j in range(n):
        row = j * count
        nxt = row + count
        for i in range(n):
            a = row + i
            mb.face((a, a + 1, nxt + i + 1, nxt + i), True)  # +Z winding, smooth shaded

    material = make_material(f"MAT_{name}")
    obj = mb.to_object(f"MESH_{name}", material)
    print(f"  [{name}] heightfield {n}x{n} quads over {size:.0f} m "
          f"({step:.2f} m grid, {2 * n * n} tris), relief={relief:.1f} m, "
          f"z=[{z_min:.2f},{z_max:.2f}], smooth normals, "
          f"{TERRAIN_SMOOTH_PASSES} low-pass passes", flush=True)
    return obj


def build_terrain_reef():
    return _build_terrain("terrain_reef", _terrain_reef_height, TERRAIN_RELIEF["terrain_reef"])


def build_terrain_kelp_forest():
    return _build_terrain("terrain_kelp_forest", _terrain_kelp_height,
                          TERRAIN_RELIEF["terrain_kelp_forest"])


def build_terrain_open_sand():
    return _build_terrain("terrain_open_sand", _terrain_sand_height,
                          TERRAIN_RELIEF["terrain_open_sand"])


# ============================================================================================
# KELP  (tall stalk with blade leaves; vertex groups "stalk" and "blades")
# ============================================================================================
def _kelp_stalk_point(t, height):
    x = (0.85 * math.sin(t * PI * 0.85) + 0.25 * math.sin(t * PI * 2.1 + 0.4)) * (0.35 + 0.65 * t)
    y = 0.30 * math.sin(t * PI * 1.4 + 1.1)
    return Vector((x, y, height * t))


def build_kelp():
    rnd = random.Random(7100)
    height = 18.5  # contract: 12 - 22 m tall

    mb = MeshBuilder()
    stalk_segments = 26
    stalk_sides = 6
    points = [_kelp_stalk_point(k / stalk_segments, height) for k in range(stalk_segments + 1)]
    radii = [0.155 - 0.104 * (k / stalk_segments) for k in range(stalk_segments + 1)]
    add_tube(mb, points, radii, sides=stalk_sides, tag="stalk", smooth=True,
             cap_start=True, cap_end=True)

    # holdfast roots -- little tubes spreading on the seabed
    for r in range(6):
        azimuth = TAU * r / 6 + rnd.uniform(-0.25, 0.25)
        outward = Vector((math.cos(azimuth), math.sin(azimuth), 0.0))
        start = outward * 0.03 + Vector((0.0, 0.0, 0.20))
        mid = outward * 0.26 + Vector((0.0, 0.0, 0.07))
        end = outward * 0.48 + Vector((0.0, 0.0, 0.02))
        add_tube(mb, [start, mid, end], [0.052, 0.038, 0.022],
                 sides=5, tag="stalk", smooth=True, cap_start=True, cap_end=True)

    # broad blade leaves along the stalk (golden-angle spiral)
    blade_count = 30
    for b in range(blade_count):
        t = 0.055 + 0.92 * (b / (blade_count - 1)) ** 0.80
        attach = _kelp_stalk_point(t, height)
        azimuth = b * 2.39996 + rnd.uniform(-0.16, 0.16)
        length = rnd.uniform(2.4, 5.6) * (1.0 - 0.32 * t ** 4)
        width = rnd.uniform(0.38, 0.93)
        elev = rnd.uniform(29.0, 63.0) + 13.0 * t
        add_blade(mb, attach, azimuth, length, width, elev,
                  droop=rnd.uniform(0.22, 0.75), rows=9, cols=3, tag="blades", smooth=True,
                  phase=rnd.uniform(0.0, TAU), lateral=0.24, twist=rnd.uniform(-2.3, 2.3))
        # Pneumatocyst at the base of each blade.
        axis = Vector((math.cos(azimuth), math.sin(azimuth), 1.2)).normalized()
        add_tube(mb, [attach + axis * s for s in (0.05, 0.22, 0.41)],
                 [0.045, 0.112, 0.035], sides=3, tag="stalk", smooth=True)

    # sway mask for the Godot shader: u=0 stalk / u=1 blades, v=normalised height
    mb.uv = [None] * len(mb.verts)
    for idx in mb.tags.get("stalk", []):
        mb.uv[idx] = (0.0, clamp(mb.verts[idx][2] / height, 0.0, 1.0))
    for idx in mb.tags.get("blades", []):
        mb.uv[idx] = (1.0, clamp(mb.verts[idx][2] / height, 0.0, 1.0))

    shift_to_ground(mb, 0.0)
    material = make_material("MAT_kelp")
    obj = mb.to_object("MESH_kelp", material)
    print(f"  [kelp] height={height:.1f} m, stalk verts={len(mb.tags['stalk'])}, "
          f"blade verts={len(mb.tags['blades'])}, vgroups={[g.name for g in obj.vertex_groups]}",
          flush=True)
    return obj


# ============================================================================================
# SEAGRASS
# ============================================================================================
def build_seagrass():
    rnd = random.Random(7200)
    mb = MeshBuilder()
    blade_count = 35
    for b in range(blade_count):
        azimuth = b * 2.39996 + rnd.uniform(-0.40, 0.40)
        radius = 0.03 + 0.31 * math.sqrt(rnd.random())
        base = Vector((math.cos(azimuth) * radius, math.sin(azimuth) * radius, 0.0))
        height = rnd.uniform(0.42, 0.88)  # contract: 0.4 - 0.9 m
        length = height / math.sin(math.radians(rnd.uniform(62.0, 78.0)))
        add_blade(mb, base, azimuth, length, rnd.uniform(0.045, 0.085),
                  elev_deg=rnd.uniform(62.0, 78.0), droop=rnd.uniform(0.22, 0.42),
                  rows=6, cols=3, tag="blades", smooth=True,
                  phase=rnd.uniform(0.0, TAU), lateral=0.07, twist=rnd.uniform(-0.9, 0.9))

    # small root/rhizome mound to bed the clump into the sand
    add_tube(mb, [Vector((0.0, 0.0, -0.07)), Vector((0.0, 0.0, 0.0)),
                  Vector((0.0, 0.0, 0.07))],
             [0.10, 0.075, 0.045], sides=8, smooth=True, cap_start=True, cap_end=True)

    mb.uv = [(1.0, clamp(v[2] / 0.9, 0.0, 1.0)) for v in mb.verts]
    shift_to_ground(mb, 0.0)
    material = make_material("MAT_seagrass")
    obj = mb.to_object("MESH_seagrass", material)
    print(f"  [seagrass] blades={blade_count}", flush=True)
    return obj


# ============================================================================================
# CORALS
# ============================================================================================
def _reef_prop(mb, name, lower, upper):
    """Match the installed footprint without translating the root off its pivot."""
    shift_to_ground(mb)
    lo = [min(p[k] for p in mb.verts) for k in range(2)]
    hi = [max(p[k] for p in mb.verts) for k in range(3)]
    positive = [upper[k] / hi[k] for k in range(3)]
    negative = [lower[k] / lo[k] for k in range(2)]
    mb.verts = [tuple(v * (positive[k] if v >= 0 else negative[k])
                      for k, v in enumerate(p)) for p in mb.verts]
    return mb.to_object(f"MESH_{name}", make_material(f"MAT_{name}"))


def _radial(angle):
    return Vector((math.cos(angle), math.sin(angle), 0.0))


def build_coral_branching_prop():
    """Staghorn thicket. Continuous leaders carry alternating, upturned branchlets."""
    rnd = random.Random(3311)
    mb = MeshBuilder()

    def antler(path, widths, sides):
        # Transport the frame through each bend, even where the stem turns vertical.
        u = _radial(rnd.uniform(0, TAU))
        prev = None
        for i, center in enumerate(path):
            tangent = (path[min(i + 1, len(path)-1)] - path[max(i-1, 0)]).normalized()
            v = tangent.cross(u).normalized()
            u = v.cross(tangent)
            color = 1.0 if i == len(path)-1 else (0.43 if i == len(path)-2 else 0.0)
            ring = []
            for k in range(sides):
                a = TAU * k / sides
                r = widths[i] * rnd.uniform(.94, 1.07)
                ring.append(mb.vert(center + r*(u*math.cos(a) + v*math.sin(a)), uv=(color, 0)))
            if prev is None:
                mb.face(reversed(ring), False)
            else:
                for k in range(sides):
                    mb.face((prev[k-1], prev[k], ring[k], ring[k-1]))
            prev = ring
        mb.face(prev, False)

    add_tube(mb, [(0,0,0), (.03,.02,.14), (-.02,.045,.29)],
             [.42,.39,.21], sides=10)
    for n in range(7):
        a = TAU * n / 7 + rnd.uniform(-.18,.18)
        radial = _radial(a)
        length = rnd.uniform(1.02, 1.47)
        height = rnd.uniform(1.23, 1.73)
        stem = [.12 * radial + .14 * Z_AXIS]
        for j in range(1,7):
            s = j / 6
            extent = length * (1. - (1. - s)**1.9)
            leader = _radial(a + rnd.uniform(-.095,.095)) * extent
            stem.append(leader + Z_AXIS * (.13 + height * (.53*s + .47*s*s)))
        antler(stem, [.132, .118, .104, .079, .063, .049, .026], 6)
        for j in range(1,6):
            spread = (-1 if (n+j)%2 else 1) * rnd.uniform(.86, 1.92)
            base = stem[j].lerp(stem[j-1], rnd.uniform(.03,.34))
            d = _radial(a + spread)
            r = rnd.uniform(.36, .71) * (1.2 - j*.073)
            elbow = base + r * (d * .49 + Z_AXIS * rnd.uniform(.18,.51))
            apex = elbow + r * (d * .19 + Z_AXIS * rnd.uniform(.39,.64))
            antler([base, elbow, apex], [.082-j*.003, .052, .021], 5)
            # Young buds split near the elbow, rather than at a regular terminal fork.
            for b in range(1 + (j+n)%2):
                tip = elbow.lerp(apex if b else base, rnd.uniform(.15,.50))
                direction = _radial(a + spread + (1 if b else -1)*rnd.uniform(.8,1.85))
                end = tip + direction*rnd.uniform(.06,.15) + Z_AXIS*rnd.uniform(.10,.20)
                antler([tip, end], [.042, .014], 4)
    return _reef_prop(mb, "coral_branching_prop", (-1.14521,-1.34089),
                      (1.013744,1.6896,2.05077))


def build_coral_fan():
    """Reticulated sea fan. Branches divide outward and rejoin across small gaps."""
    rnd = random.Random(5522)
    mb = MeshBuilder()
    normal = Vector((0,1,0))
    base = Vector((0,0,.29))
    add_tube(mb, [(0,0,0), (-.014,0,.105), base], [.089,.053,.038], sides=8)

    def web_edge(a, b, width, end_width):
        # Widen each junction slightly to keep the ribbons touching in cross-current.
        pad = (b - a).normalized() * min(.009, width*.42)
        add_ribbon_segment(mb, a - pad, b + pad, width, end_width, normal)

    prev = [base]
    for j in range(1,16):
        fraction = j / 15.
        count = 2*j + 3
        row = []
        for k in range(count):
            t = (k + rnd.uniform(-.23,.23)) / (count-1)
            angle = (t-.5)*2.73 + .034*math.sin(j*.7 + k)
            s = fraction + rnd.uniform(-.014,.014)
            s *= 1. + fraction*(.036*math.cos(t*20) + .037*math.sin(t*47))
            x = math.sin(angle)*s*1.46
            z = .29 + s*(1.22*math.cos(angle)+.44)
            pos = Vector((x, .04*math.sin(4.6*x+z)*z, z))
            row.append(pos)
            parent = prev[round(clamp(t,0.,1.) * (len(prev)-1))]
            width = .017 + .022*(1.-fraction)**2
            if j == 1:
                # The thick attachment ribs still have a silhouette seen edge-on.
                add_tube(mb, [parent, pos], [width*.8,width*.58], sides=4)
            else:
                web_edge(parent, pos, width*1.24, width)
            if k > 0 and j > 2 and rnd.random() < .79:
                web_edge(row[k-1], pos, width*.89, width*.71)
            if j == 15 and rnd.random() < .75:
                web_edge(pos, pos+(pos-parent)*rnd.uniform(.18,.51), .011,.005)
        prev = row
    return _reef_prop(mb, "coral_fan", (-1.11842,-.05735), (1.22656,.069804,1.90034))


def build_coral_table():
    """Overlapping Acropora shelves, each bearing upright shoots on its sunlit face."""
    rnd = random.Random(6655)
    mb = MeshBuilder()

    def plate(center, radius, rings, sectors, shoots):
        phase = rnd.uniform(0.,TAU)
        top = []
        bottom = []
        cap = mb.vert(center)
        foot = mb.vert(center - Z_AXIS*.114)
        faces = []
        for j in range(1, rings+1):
            s = j/rings
            top.append([])
            bottom.append([])
            for k in range(sectors):
                a = TAU*k/sectors
                lobes = (.123*math.sin(3*a+phase)+.086*math.sin(6*a-.4)
                         + .045*math.sin(11*a+phase) + rnd.uniform(-.052,.052))
                rise = s*(.055*s + .035*math.sin(4*a+phase) + .026*math.sin(8*a+s))
                p = center + _radial(a)*radius*s*(1.+s*lobes) + Z_AXIS*rise
                top[-1].append(mb.vert(p, uv=(s**5,0)))
                bottom[-1].append(mb.vert(p - Z_AXIS*(.114-.091*s)))
        for k in range(sectors):
            mb.face((cap, top[0][k-1], top[0][k]))
            mb.face((foot, bottom[0][k], bottom[0][k-1]))
            for j in range(1,rings):
                a, b = top[j-1][k-1], top[j][k-1]
                c, d = top[j][k], top[j-1][k]
                for face in ((a,b,c), (a,c,d)):
                    mb.face(face)
                    faces.append(face)
                mb.face((bottom[j-1][k-1],bottom[j-1][k],bottom[j][k],bottom[j][k-1]))
            mb.face((top[-1][k-1],bottom[-1][k-1],bottom[-1][k],top[-1][k]), False)
        # Use actual triangles for attachment, including the undulations in the rim.
        rnd.shuffle(faces)
        for face in faces[:shoots]:
            a,b,c = (Vector(mb.verts[i]) for i in face)
            p = a.lerp(b,rnd.uniform(.18,.8)).lerp(c,rnd.uniform(.13,.52))
            tilt = (p-center).normalized()*rnd.uniform(.008,.042)
            tip = p + tilt + Z_AXIS*rnd.uniform(.057, .136)
            twig = add_tube(mb, [p-.033*Z_AXIS, tip], [rnd.uniform(.035,.059), .018],
                            sides=4, phase=rnd.uniform(0.,PI))
            for i in twig[-1]:
                mb.uv[i] = (1.,0.)

    add_tube(mb, [(0,0,0),(0,0,.16),(0,0,.405)], [.35,.26,.29], sides=10)
    for a, radius in ((-.46,.76), (3.72,.64)):
        d = _radial(a)
        center = d*.95 + .253*Z_AXIS
        add_tube(mb, [(0,0,.11), d*.51+.101*Z_AXIS, d*.89+.111*Z_AXIS],
                 [.083,.087,.081], sides=7)
        add_tube(mb, [d*.89+.11*Z_AXIS, d*.89+.211*Z_AXIS], [.093,.115], sides=7)
        plate(center,radius,2,24,17)
    plate(Vector((-.064,.14,.462)),1.28,3,44,56)
    return _reef_prop(mb, "coral_table", (-1.50321,-1.76982), (1.84729,1.47881,.68564))


def build_coral_tube():
    """Tube sponges. A shared base gives way to bowed, fluted tubes with open oscula."""
    rnd = random.Random(7788)
    mb = MeshBuilder()
    add_tube(mb, [(0,0,0),(.026,.03,.10),(0,0,.20)], [.59,.52,.38], sides=11)
    # Trace an axial section up the outside, rolling over the lip and down inside.
    # Last column marks the pale rim for the caustics shader.
    profile = [(0.,1.13,0.),(.27,1.07,0.),(.58,.94,0.),(.79,.87,.0),
               (.94,1.04,.31),(1.,1.,.96),(.982,.76,1.),(.89,.65,.05),(.46,.52,0.)]
    for j in range(9):
        phase = rnd.uniform(0.,TAU)
        bearing = _radial(j*TAU/8 + rnd.uniform(-.13,.13))
        base = bearing*(.32 if j else 0.) + Z_AXIS*.038
        reach = rnd.uniform(.24,.44) if j else .075
        height = rnd.uniform(.58,1.22) if j else 1.38
        radius = rnd.uniform(.116,.173) if j else .211
        sides = 10 if j else 13
        prev = None
        for t, width, mask in profile:
            center = base + Z_AXIS*height*t + bearing*reach*(1.-(1.-t)**2)
            center += bearing.cross(Z_AXIS)*math.sin(PI*t+phase)*.038
            ring = []
            for k in range(sides):
                a = TAU*k/sides
                flutes = 1. + .074*math.cos(5*a + phase + t) + .052*math.sin(3*a - t)
                uneven = .27*math.sin(a+phase) + .11*math.cos(3*a+phase) + .06*math.sin(4*a)
                p = center + radius*(_radial(a)*width*flutes + Z_AXIS*uneven*t**3)
                ring.append(mb.vert(p, uv=(mask,0)))
            if prev is None:
                mb.face(reversed(ring),False)
            else:
                for k in range(sides):
                    mb.face((prev[k-1], prev[k], ring[k], ring[k-1]))
            prev = ring
        mb.face(prev,False)
    return _reef_prop(mb, "coral_tube", (-.91313,-.89334), (.99024,.95322,1.45932))


# ============================================================================================
# ROCKS  (noise-displaced icospheres, 320 tris each)
# ============================================================================================
def _build_rock(name, target_size, seed):
    rnd = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0,
                                         location=(0.0, 0.0, 0.0))
    obj = bpy.context.active_object
    obj.name = f"MESH_{name}"
    mesh = obj.data
    mesh.name = f"MESH_{name}"
    offset = Vector((rnd.uniform(-40.0, 40.0), rnd.uniform(-40.0, 40.0),
                     rnd.uniform(-40.0, 40.0)))
    squash = rnd.uniform(0.68, 0.86)

    for vert in mesh.vertices:
        normal = vert.co.copy()
        displacement = 1.0 + 0.36 * fbm(normal.x * 1.35 + offset.x,
                                        normal.y * 1.35 + offset.y,
                                        normal.z * 1.35 + offset.z, 3, 0.72, 2.05)
        displacement += 0.14 * fbm(normal.x * 2.90 + offset.z,
                                   normal.y * 2.90 + offset.y,
                                   normal.z * 2.90 + offset.x, 2, 0.60, 2.20)
        vert.co = normal * displacement
    for vert in mesh.vertices:
        # Bedding planes, with a different inclination on each lithology.
        level = vert.co.z
        terrace = math.sin(level * 10.0 + offset.z)
        vert.co.x *= 1.0 + 0.07 * terrace
        vert.co.y *= 0.84 + 0.12 * terrace
        vert.co.z = (level + 0.054 * terrace + 0.11 * vert.co.x) * squash
        if vert.co.z < -0.42:  # flatten the base so the boulder sits in the sand
            vert.co.z = -0.42 + (vert.co.z + 0.42) * 0.25
    mesh.update()

    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    span_x = max(xs) - min(xs)
    span_y = max(ys) - min(ys)
    span = max(span_x, span_y)
    scale = target_size / span if span > 1e-9 else 1.0
    cx = (max(xs) + min(xs)) * 0.5
    cy = (max(ys) + min(ys)) * 0.5
    min_z = min(zs)
    for vert in mesh.vertices:
        vert.co.x = (vert.co.x - cx) * scale
        vert.co.y = (vert.co.y - cy) * scale
        vert.co.z = (vert.co.z - min_z) * scale
    mesh.update()
    if len(mesh.polygons):
        # Smooth the eroded faces while preserving ledges where the strata fracture.
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.set_sharp_from_angle(angle=math.radians(45))
    mesh.materials.append(make_material(f"MAT_{name}"))
    print(f"  [{name}] boulder target={target_size:.1f} m", flush=True)
    return obj


def build_rock_a():
    return _build_rock("rock_a", 1.0, 9101)


def build_rock_b():
    return _build_rock("rock_b", 3.0, 9102)


def build_mineral_vent():
    """A cluster of chimney stacks with buttresses, fluted rims and recessed mouths."""
    rnd = random.Random(9234)
    mb = MeshBuilder()
    sides = 12
    for k in range(7):
        angle = k * 2.39996
        axis = Vector((math.cos(angle), math.sin(angle), 0.0))
        origin = axis * (0.0 if k == 0 else rnd.uniform(0.6, 1.32))
        height = 5.6 if k == 0 else rnd.uniform(1.15, 4.2)
        radius = 0.86 if k == 0 else rnd.uniform(0.32, 0.59)
        lean = 0.0 if k == 0 else rnd.uniform(0.08, 0.54)
        profile = [(0, 1.6), (0.22, 1.1), (0.38, 0.73), (0.58, 0.77),
                   (0.81, 0.47), (0.89, 0.58), (1.0, 0.39), (0.985, 0.24), (0.81, 0.19)]
        rings = []
        for j, (t, width) in enumerate(profile):
            ring = []
            for i in range(sides):
                a = TAU * i / sides
                radial = radius * width * (1.0 + 0.13 * math.cos(5*a + angle) + rnd.uniform(-0.1, 0.1))
                z = height * t + (rnd.uniform(-0.035, 0.035) if j else 0.0)
                p = origin + axis * (lean * t) + Vector((radial * math.cos(a), radial * math.sin(a), z))
                ring.append(mb.vert(p, uv=(1.0 if j in (6, 7) else 0.0, t)))
            rings.append(ring)
        for j, (a, b) in enumerate(zip(rings, rings[1:])):
            for i in range(sides):
                nxt = (i + 1) % sides
                mb.face((a[i], a[nxt], b[nxt], b[i]), smooth=j < 5)
        mb.face(tuple(reversed(rings[0])), False)
        mb.face(tuple(rings[-1]), False)
    return mb.to_object("MESH_mineral_vent", make_material("MAT_mineral_vent"), recalc_normals=True)


def build_rock_c():
    return _build_rock("rock_c", 8.0, 9103)


# ============================================================================================
# SHIPWRECK  (broken sailing hull, ~40 m, leaning 18 deg, ribs visible through missing planks)
# ============================================================================================
SHIP_LENGTH = 40.0
SHIP_HALF_BEAM = 5.6
SHIP_STATIONS = 20          # lengthwise panels
SHIP_STRAKES = 8            # planks around the girth
SHIP_PHI_MIN = -PI * 0.5
SHIP_PHI_MAX = PI * 0.5
SHIP_LEAN_DEG = 18.0


def _ship_width(t):
    """Half beam: full amidships, narrower stern, fine bow."""
    t = clamp(t, 0.0, 1.0)
    if t < 0.45:
        s = t / 0.45
        return SHIP_HALF_BEAM * (0.62 + 0.38 * math.sin(s * PI * 0.5) ** 1.3)
    s = (t - 0.45) / 0.55
    return SHIP_HALF_BEAM * (1.0 - 0.96 * s ** 2.0)


def _ship_gunwale(t):
    return 2.6 + 2.1 * t * t + 0.6 * (1.0 - t) ** 3


def _ship_keel(t):
    return -3.4 + 3.2 * abs(2.0 * t - 1.0) ** 2.4


def _ship_point(t, phi):
    half_width = _ship_width(t)
    gunwale = _ship_gunwale(t)
    keel = _ship_keel(t)
    x = half_width * math.sin(phi)
    z = keel + (gunwale - keel) * (1.0 - math.cos(phi)) ** 0.9
    y = -SHIP_LENGTH * 0.5 + SHIP_LENGTH * clamp(t, 0.0, 1.0)
    return Vector((x, y, z))


def _ship_normal(t, phi):
    dt = 1e-3
    dp = 1e-3
    t0 = clamp(t - dt, 0.0, 1.0)
    t1 = clamp(t + dt, 0.0, 1.0)
    p0 = clamp(phi - dp, SHIP_PHI_MIN, SHIP_PHI_MAX)
    p1 = clamp(phi + dp, SHIP_PHI_MIN, SHIP_PHI_MAX)
    d_t = _ship_point(t1, phi) - _ship_point(t0, phi)
    d_p = _ship_point(t, p1) - _ship_point(t, p0)
    normal = d_t.cross(d_p)
    if normal.length < 1e-9:
        return Vector((0.0, 0.0, 1.0))
    return normal.normalized()


def _ship_plank_missing(rnd, i, j):
    """Large jagged breach on the port side amidships + bow damage + scattered losses.

    Rows run from j=0 at the port gunwale to j=SHIP_STRAKES at the starboard gunwale, so
    j <= 3 is the exposed port side.  A contiguous (not per-plank random) breach is what makes
    the ribs and the inner hull readable from outside.
    """
    edge = 3.2 + 2.2 * math.sin(i * 0.9 + 0.6) + 1.2 * math.sin(i * 2.3 + 1.1)
    if 4 <= i <= 15 and j <= edge:
        return True
    if i >= 16 and j <= 3 and rnd.random() < 0.45:  # stove-in bow
        return True
    return rnd.random() < 0.05


def build_shipwreck():
    rnd = random.Random(4242)
    mb = MeshBuilder()
    ts = [i / SHIP_STATIONS for i in range(SHIP_STATIONS + 1)]
    phis = [SHIP_PHI_MIN + (SHIP_PHI_MAX - SHIP_PHI_MIN) * j / SHIP_STRAKES
            for j in range(SHIP_STRAKES + 1)]

    def deck_z(t):
        return _ship_gunwale(t) - 0.60

    # ---- outer planking (planks are solid boxes; alternating strakes stand proud) ----
    plank_count = 0
    for i in range(SHIP_STATIONS):
        for j in range(SHIP_STRAKES):
            if _ship_plank_missing(rnd, i, j):
                continue
            q00 = _ship_point(ts[i], phis[j])
            q10 = _ship_point(ts[i + 1], phis[j])
            q11 = _ship_point(ts[i + 1], phis[j + 1])
            q01 = _ship_point(ts[i], phis[j + 1])
            if j % 2 == 0:
                lift = _ship_normal(0.5 * (ts[i] + ts[i + 1]),
                                    0.5 * (phis[j] + phis[j + 1])) * 0.02
                q00 += lift
                q10 += lift
                q11 += lift
                q01 += lift
            add_shell_box(mb, q00, q10, q11, q01, 0.10)
            plank_count += 1

    # ---- inner hull surface (seen through the breach) ----
    inner_grid = []
    for i in range(SHIP_STATIONS + 1):
        row = []
        for j in range(SHIP_STRAKES + 1):
            point = _ship_point(ts[i], phis[j]) - _ship_normal(ts[i], phis[j]) * 0.34
            row.append(point)
        inner_grid.append(row)
    add_grid(mb, inner_grid, smooth=True)  # winding gives inward-facing normals

    # ---- frames / ribs just behind the planking (visible through the breach) ----
    for i in range(1, SHIP_STATIONS, 2):
        t = ts[i]
        dt = 0.11 / SHIP_LENGTH
        for j in range(SHIP_STRAKES):
            n0 = _ship_normal(t, phis[j])
            n1 = _ship_normal(t, phis[j + 1])
            qa0 = _ship_point(t - dt, phis[j]) - n0 * 0.13
            qb0 = _ship_point(t + dt, phis[j]) - n0 * 0.13
            qb1 = _ship_point(t + dt, phis[j + 1]) - n1 * 0.13
            qa1 = _ship_point(t - dt, phis[j + 1]) - n1 * 0.13
            add_shell_box(mb, qa0, qb0, qb1, qa1, 0.18)

    # ---- broken rib heads poking above both gunwales ----
    for i in (2, 5, 9, 13, 17):
        for side in (-1, 1):
            phi = side * SHIP_PHI_MAX
            base = _ship_point(ts[i], phi)
            lip = rnd.uniform(0.5, 1.4)
            add_beam(mb, base, base + Vector((side * 0.10, rnd.uniform(-0.1, 0.1), lip)),
                     0.20, 0.24)
    # diagonal broken deck beams jutting out of the breach
    for i in (6, 9, 12):
        t = ts[i]
        y = -SHIP_LENGTH * 0.5 + SHIP_LENGTH * t
        start = Vector((-_ship_width(t) * 0.45, y, deck_z(t) - 0.18))
        add_beam(mb, start, start + Vector((-2.2, 0.5, 1.1)), 0.22, 0.26)

    # ---- deck beams (stern half, the bow deck is broken away) ----
    for i in range(1, 10, 2):
        t = ts[i]
        half = _ship_width(t) * 0.90
        y = -SHIP_LENGTH * 0.5 + SHIP_LENGTH * t
        z = deck_z(t) - 0.18
        add_beam(mb, Vector((-half, y, z)), Vector((half, y, z)), 0.30, 0.30)

    # ---- deck planking, holed and splintered (worst near the breach) ----
    for i in range(0, 10):
        t_center = (i + 0.5) / SHIP_STATIONS
        half = _ship_width(t_center) * 0.82
        y = -SHIP_LENGTH * 0.5 + SHIP_LENGTH * t_center
        z = deck_z(t_center) + 0.02
        rows = 5
        skip_chance = 0.62 if i >= 5 else 0.28
        for k in range(rows):
            if rnd.random() < skip_chance:
                continue
            xc = (k / (rows - 1) - 0.5) * 2.0 * half
            plank_w = (2.0 * half / rows) * 0.92
            add_box_centered(mb, (xc, y, z), (plank_w, 1.72, 0.09))

    # ---- stern transom ----
    hw0 = _ship_width(0.0)
    keel0 = _ship_keel(0.0)
    gunwale0 = _ship_gunwale(0.0)
    y_stern = -SHIP_LENGTH * 0.5 + 0.02
    transom_rows = 5
    transom_cols = 6
    transom = []
    for r in range(transom_rows):
        fz = r / (transom_rows - 1)
        z = keel0 + (gunwale0 - keel0) * fz
        width_factor = 0.35 + 0.65 * math.sin(PI * 0.5 * min(1.0, fz * 1.15))
        row = []
        for c in range(transom_cols):
            fx = c / (transom_cols - 1) - 0.5
            row.append(mb.vert((fx * 2.0 * hw0 * width_factor, y_stern, z)))
        transom.append(row)
    for r in range(transom_rows - 1):
        for c in range(transom_cols - 1):
            mb.face((transom[r][c], transom[r][c + 1],
                     transom[r + 1][c + 1], transom[r + 1][c]), False)

    # ---- keel and stem ----
    for i in range(6):
        p0 = _ship_point(i / 6.0, 0.0) + Vector((0.0, 0.0, -0.12))
        p1 = _ship_point((i + 1) / 6.0, 0.0) + Vector((0.0, 0.0, -0.12))
        add_beam(mb, p0, p1, 0.55, 0.90)
    add_beam(mb, Vector((0.0, 19.83, -0.20)), Vector((0.0, 18.60, 4.20)), 0.40, 0.50)

    # ---- cap rails along both gunwales ----
    for side in (-1, 1):
        phi = side * SHIP_PHI_MAX
        for i in range(0, SHIP_STATIONS, 2):
            add_beam(mb, _ship_point(ts[i], phi), _ship_point(ts[i + 2], phi), 0.22, 0.18)

    # ---- masts: broken main mast + foremast stump, bowsprit, fallen spars ----
    t_main = (-2.0 + SHIP_LENGTH * 0.5) / SHIP_LENGTH
    main_base = Vector((0.0, -2.0, deck_z(t_main)))
    add_tube(mb, [main_base, main_base + Vector((0.12, 0.0, 2.8)),
                  main_base + Vector((0.26, 0.0, 5.6)), main_base + Vector((0.34, 0.0, 8.0))],
             [0.45, 0.38, 0.31, 0.24], sides=8, smooth=True, cap_start=False, cap_end=True)
    for k in (-1, 0, 1):
        top = main_base + Vector((0.34 + 0.12 * k, 0.07 * k, 8.0))
        add_beam(mb, top, top + Vector((0.08 * k, 0.06 * k, 0.75)), 0.14, 0.14)

    t_fore = (9.0 + SHIP_LENGTH * 0.5) / SHIP_LENGTH
    fore_base = _ship_point(t_fore, 0.0) + Vector((0.0, 0.0, 0.7))
    add_tube(mb, [fore_base, fore_base + Vector((0.06, 0.0, 1.9)),
                  fore_base + Vector((0.14, 0.0, 3.6))],
             [0.34, 0.28, 0.20], sides=8, smooth=True, cap_start=False, cap_end=True)

    add_beam(mb, Vector((0.0, 17.2, 2.9)), Vector((0.0, 22.6, 5.2)), 0.40, 0.40)
    add_beam(mb, Vector((-4.6, -7.6, 1.05)), Vector((5.0, -5.4, 1.35)), 0.30, 0.30)
    add_beam(mb, Vector((-3.2, -12.5, 1.0)), Vector((3.6, -11.4, 1.2)), 0.24, 0.24)
    add_beam(mb, Vector((0.0, -19.9, -3.8)), Vector((0.0, -20.1, 2.6)), 0.45, 0.60)  # stern post

    # ---- splintered plank ends sticking out of the breach ----
    for _ in range(14):
        i = rnd.randint(4, 15)
        j = rnd.randint(0, 3)
        t = (i + 0.5) / SHIP_STATIONS
        phi = phis[j] + (phis[j + 1] - phis[j]) * 0.5
        point = _ship_point(t, phi)
        normal = _ship_normal(t, phi)
        wiggle = Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.6, 0.6),
                         rnd.uniform(-0.25, 0.25)))
        add_beam(mb, point, point + normal * 0.75 + wiggle * 0.45, 0.12, 0.10)

    # ---- lean the wreck 18 degrees to port and rest it on the seabed ----
    # Splintered yard, shrouds with slack and the surviving ratlines on one side.
    yard = main_base + Vector((0.25, 0.0, 5.95))
    add_beam(mb, yard + Vector((-5.9, -0.3, -0.9)), yard + Vector((3.2, 0.16, 0.49)), 0.22, 0.23)
    for side in (-1, 1):
        ropes = []
        for y in (-5.2, -3.0, -0.8):
            anchor = _ship_point((y + SHIP_LENGTH * 0.5) / SHIP_LENGTH, side * SHIP_PHI_MAX)
            points = [anchor.lerp(yard, k / 10) - Z_AXIS * (0.45 * math.sin(PI * k / 10))
                      for k in range(11)]
            add_tube(mb, points, [0.044] * len(points), sides=5)
            ropes.append(points)
        if side < 0:
            for k in range(1, 9):
                add_beam(mb, ropes[0][k], ropes[-1][k], 0.045, 0.055)
    lean = Matrix.Rotation(math.radians(SHIP_LEAN_DEG), 3, "Y")
    for k in range(len(mb.verts)):
        rotated = lean @ Vector(mb.verts[k])
        mb.verts[k] = (rotated.x, rotated.y, rotated.z)
    shift_to_ground(mb, 0.0)

    material = make_material("MAT_shipwreck")
    obj = mb.to_object("MESH_shipwreck", material, recalc_normals=True)
    print(f"  [shipwreck] planks={plank_count}/{SHIP_STATIONS * SHIP_STRAKES}, "
          f"lean={SHIP_LEAN_DEG:.0f} deg", flush=True)
    return obj


# ============================================================================================
# CLOUD PROXY  (1 x 1 x 1 box centred on the origin, 12 tris, normals pointing inward)
# ============================================================================================
def build_cloud_proxy():
    mb = MeshBuilder()
    corners = [
        (-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, 0.5, -0.5), (-0.5, 0.5, -0.5),
        (-0.5, -0.5, 0.5), (0.5, -0.5, 0.5), (0.5, 0.5, 0.5), (-0.5, 0.5, 0.5),
    ]
    idx = [mb.vert(c) for c in corners]
    # outward quad definitions, reversed so all normals face inward (camera lives inside)
    outward = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
               (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    for face in outward:
        mb.face(tuple(reversed(face)), False)
    material = make_material("MAT_cloud_proxy")
    obj = mb.to_object("MESH_cloud_proxy", material)

    # Two UV sets for the raymarch shell: UV0 = box projection (volume space sampling),
    # UV1 = (face id / 6, 0) so the shader can identify the entry face.
    mesh = obj.data
    uv0 = mesh.uv_layers.new(name="UVVolume")
    uv1 = mesh.uv_layers.new(name="UVFace")
    for poly in mesh.polygons:
        normal = poly.normal
        for loop_index in poly.loop_indices:
            vi = mesh.loops[loop_index].vertex_index
            co = mesh.vertices[vi].co
            if abs(normal.x) >= abs(normal.y) and abs(normal.x) >= abs(normal.z):
                uv = (co.y + 0.5, co.z + 0.5)
            elif abs(normal.y) >= abs(normal.z):
                uv = (co.x + 0.5, co.z + 0.5)
            else:
                uv = (co.x + 0.5, co.y + 0.5)
            uv0.data[loop_index].uv = uv
            uv1.data[loop_index].uv = (poly.index / 6.0, 0.0)
    print("  [cloud_proxy] 12 inward-facing tris, UV0 volume proj + UV1 face id", flush=True)
    return obj


# ============================================================================================
# export / reporting
# ============================================================================================
def _filtered_export_kwargs(filepath):
    """Keep only the export kwargs the installed glTF exporter actually understands."""
    kwargs = {
        "filepath": filepath,
        "export_format": "GLB",
        "use_selection": True,
        "export_apply": True,
        "export_yup": True,
    }
    try:
        props = set(p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties)
    except Exception:
        props = None
    if props is not None:
        kwargs = {k: v for k, v in kwargs.items() if k == "filepath" or k in props}
    return kwargs


def export_glb(filepath, obj):
    """Select only obj and export it; retry without kwargs a foreign Blender rejects."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    kwargs = _filtered_export_kwargs(filepath)
    last_error = None
    for _ in range(8):
        try:
            bpy.ops.export_scene.gltf(**kwargs)
            return
        except (TypeError, RuntimeError) as exc:
            last_error = exc
            message = str(exc)
            match = (re.search(r'keyword "([^"]+)"', message)
                     or re.search(r"keyword argument '([^']+)'", message)
                     or re.search(r'keyword argument "([^"]+)"', message))
            bad = match.group(1) if match else None
            if bad and bad in kwargs and bad != "filepath":
                print(f"    [export] kwargs rejected by this Blender: {bad}; retrying", flush=True)
                kwargs.pop(bad)
                continue
            raise
    if last_error is not None:
        raise last_error


def asset_stats(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    tris = len(mesh.loop_triangles)
    verts = len(mesh.vertices)
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    dims = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    return tris, verts, dims


def finish_asset(name, obj):
    tris, verts, dims = asset_stats(obj)

    budget = TRI_BUDGET.get(name)
    if budget and not (budget[0] <= tris <= budget[1]):
        print(f"    WARN {name}: tris={tris} outside budget {budget}", flush=True)

    blend_path = os.path.join(BLEND_DIR, name + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path, check_existing=False)

    glb_path = os.path.join(ASSET_DIR, name + ".glb")
    export_glb(glb_path, obj)
    size_bytes = os.path.getsize(glb_path)
    if size_bytes <= MIN_GLB_BYTES:
        raise RuntimeError(f"{name}: GLB is only {size_bytes} bytes (expected > {MIN_GLB_BYTES})")

    print(f"ASSET {name} tris={tris} verts={verts} size={size_bytes} "
          f"file={os.path.abspath(glb_path)}", flush=True)

    entry = {
        "name": name,
        "tris": tris,
        "verts": verts,
        "size_m": [round(dims[0], 4), round(dims[1], 4), round(dims[2], 4)],
        "file": f"assets/environment/{name}.glb",
        "bytes": size_bytes,
    }
    if name.startswith("terrain_"):
        entry["grid"] = f"{TERRAIN_QUADS}x{TERRAIN_QUADS}"
        entry["grid_spacing_m"] = round(TERRAIN_SIZE / TERRAIN_QUADS, 3)
        entry["smooth_normals"] = True
        entry["relief_m"] = TERRAIN_RELIEF[name]
    if name == "kelp":
        # Godot reads UV0 as the sway mask, not as a texture coordinate
        entry["uv_mask"] = {"axis": "uv.x", "0.0": "stalk", "1.0": "blades"}
        entry["uv_y"] = "normalised height 0..1"
    if name == "seagrass":
        entry["uv_mask"] = {"axis": "uv.x", "1.0": "blades"}
    return entry


# ============================================================================================
# main
# ============================================================================================
ASSETS = [
    ("terrain_reef", build_terrain_reef),
    ("terrain_kelp_forest", build_terrain_kelp_forest),
    ("terrain_open_sand", build_terrain_open_sand),
    ("coral_branching_prop", build_coral_branching_prop),
    ("coral_fan", build_coral_fan),
    ("coral_table", build_coral_table),
    ("coral_tube", build_coral_tube),
    ("kelp", build_kelp),
    ("seagrass", build_seagrass),
    ("rock_a", build_rock_a),
    ("rock_b", build_rock_b),
    ("rock_c", build_rock_c),
    ("mineral_vent", build_mineral_vent),
    ("shipwreck", build_shipwreck),
    ("cloud_proxy", build_cloud_proxy),
]


def write_manifest(entries):
    with open(MANIFEST_PATH, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(entries, handle, indent=2)
        handle.write("\n")


def main():
    started = time.time()
    os.makedirs(ASSET_DIR, exist_ok=True)
    os.makedirs(BLEND_DIR, exist_ok=True)
    # drop stale Blender auto-backups so blender/environment/ only holds the deliverables
    for stale in os.listdir(BLEND_DIR):
        if stale.endswith(".blend1") or stale.endswith(".blend2"):
            try:
                os.remove(os.path.join(BLEND_DIR, stale))
            except OSError:
                pass
    print(f"=== OceanWorld environment build | Blender {bpy.app.version_string} ===", flush=True)
    print(f"    glb   -> {ASSET_DIR}", flush=True)
    print(f"    blend -> {BLEND_DIR}", flush=True)

    entries = []
    failed = []
    for name, builder in ASSETS:
        asset_started = time.time()
        print(f"--- building {name}", flush=True)
        try:
            reset_scene()
            obj = builder()
            if obj.name != f"MESH_{name}":
                obj.name = f"MESH_{name}"
            entry = finish_asset(name, obj)
            entries.append(entry)
            print(f"    ok in {time.time() - asset_started:.2f}s", flush=True)
        except Exception:
            failed.append(name)
            print(f"FAIL {name}", flush=True)
            traceback.print_exc()

    try:
        write_manifest(entries)
        print(f"MANIFEST {os.path.abspath(MANIFEST_PATH)} entries={len(entries)}", flush=True)
    except Exception:
        print("FAIL manifest", flush=True)
        traceback.print_exc()
        failed.append("manifest")

    elapsed = time.time() - started
    print(f"TOTAL ok={len(entries)} fail={len(failed)} elapsed={elapsed:.1f}s", flush=True)
    if failed:
        print(f"FAILED_ASSETS {', '.join(failed)}", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        traceback.print_exc()
        sys.exit(1)
