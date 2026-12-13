"""preview_assets.py -- Blender-side contact-sheet renders for OceanWorld assets.

Renders creature / environment .blend files (or GLBs) with a neutral studio setup so the
silhouette, fin shapes, eyes and terrain relief can be judged without Godot.

Also has a "swim-look" material that emulates what shaders/creature_swim.gdshader paints
(three-band body colour, stripes, eye, gill line, side shading) using a baked vertex colour
layer, so a preview shows roughly what the game will show.

Usage:
  blender --background --factory-startup --python preview_assets.py -- \
      --mode creatures --assets fish_disc,fish_eel --out blender/export_scripts/previews \
      [--views side,threequarter,front] [--res 480x360] [--samples 20] [--sheet name]
      [--uv] [--glb]

  --uv    render a checker texture through UV0 instead of the material (UV sanity check)
  --glb   import assets/<cat>/<name>.glb instead of opening the .blend
"""

import bpy
import json
import math
import os
import sys

import numpy as np
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(__file__))
_ROOT = os.path.dirname(os.path.dirname(_HERE))
CREA_BLEND = os.path.join(_ROOT, "blender", "creatures")
ENV_BLEND = os.path.join(_ROOT, "blender", "environment")
CREA_GLB = os.path.join(_ROOT, "assets", "creatures")
ENV_GLB = os.path.join(_ROOT, "assets", "environment")

BG = (0.055, 0.09, 0.12, 1.0)


# --------------------------------------------------------------------------------------
def script_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    o = {"mode": "creatures", "assets": [], "out": os.path.join(_HERE, "previews"),
         "views": "side,threequarter", "res": "480x360", "samples": 20,
         "sheet": None, "uv": False, "glb": False, "paint": False}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a.startswith("--") and i + 1 < len(argv):
            k = a[2:]
            v = argv[i + 1]
            if k == "assets":
                o[k] = [x.strip() for x in v.split(",") if x.strip()]
            elif k == "views":
                o[k] = [x.strip() for x in v.split(",") if x.strip()]
            elif k in ("samples",):
                o[k] = int(v)
            else:
                o[k] = v
            i += 2
        elif a in ("--uv", "--glb", "--paint"):
            o[a[2:]] = True
            i += 1
        else:
            i += 1
    o["res"] = tuple(int(x) for x in o["res"].split("x"))
    return o


# --------------------------------------------------------------------------------------
def wipe():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for d in list(coll):
            try:
                coll.remove(d)
            except Exception:
                pass


def setup_world(strength=1.0):
    sc = bpy.context.scene
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.09, 0.14, 0.18, 1.0)
    bg.inputs[1].default_value = 0.55
    sc.world = world


def add_light(name, kind, loc, energy, rot=(0, 0, 0), size=3.0, color=(1, 1, 1)):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    if kind == "AREA":
        ld.size = size
    if kind == "SUN":
        ld.angle = math.radians(4.0)
    ob = bpy.data.objects.new(name, ld)
    ob.location = loc
    ob.rotation_euler = rot
    bpy.context.scene.collection.objects.link(ob)
    return ob


def studio_lights():
    # key from front-upper-left, fill from the right, rim from behind
    add_light("key", "AREA", (-2.6, -2.2, 3.2), 420.0,
              rot=(math.radians(42), 0, math.radians(-48)), size=3.0)
    add_light("fill", "AREA", (3.2, -1.6, 0.6), 120.0,
              rot=(math.radians(78), 0, math.radians(62)), size=3.5,
              color=(0.85, 0.93, 1.0))
    add_light("rim", "AREA", (0.4, 3.4, 1.8), 260.0,
              rot=(math.radians(118), 0, math.radians(186)), size=2.5,
              color=(0.8, 0.92, 1.0))


def render_setup(res, samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.03
    sc.cycles.use_denoising = True
    try:
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = "PNG"
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass


def add_camera(loc, look_at, lens=62.0, ortho=None):
    cd = bpy.data.cameras.new("CAM")
    cd.lens = lens
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    ob = bpy.data.objects.new("CAM", cd)
    ob.location = loc
    direction = Vector(look_at) - Vector(loc)
    ob.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob
    return ob


def import_asset(name, mode, use_glb):
    if mode == "creatures":
        if use_glb:
            bpy.ops.import_scene.gltf(filepath=os.path.join(CREA_GLB, name + ".glb"))
        else:
            bpy.ops.wm.open_mainfile(filepath=os.path.join(CREA_BLEND, name + ".blend"))
    else:
        if use_glb:
            bpy.ops.import_scene.gltf(filepath=os.path.join(ENV_GLB, name + ".glb"))
        else:
            bpy.ops.wm.open_mainfile(filepath=os.path.join(ENV_BLEND, name + ".blend"))


def scene_meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


# --------------------------------------------------------------------------------------
# "swim look": a python port of what the creature shader is expected to paint from UV0.
# This doubles as the specification for the uv-driven shader work.
# --------------------------------------------------------------------------------------
FISH_PALETTES = {
    "fish_fusiform": dict(base=(0.16, 0.30, 0.44), accent=(0.72, 0.82, 0.90),
                          belly=(0.88, 0.90, 0.92), fin=(0.48, 0.62, 0.74),
                          stripes=0.0, gill_u=0.30),
    "fish_lateral_compressed": dict(base=(0.86, 0.30, 0.08), accent=(0.96, 0.96, 0.95),
                                    belly=(0.96, 0.70, 0.46), fin=(0.95, 0.70, 0.40),
                                    stripes=3.0, gill_u=0.28),
    "fish_elongate": dict(base=(0.22, 0.44, 0.30), accent=(0.88, 0.80, 0.34),
                          belly=(0.86, 0.90, 0.78), fin=(0.60, 0.76, 0.54),
                          stripes=2.0, gill_u=0.26),
    "fish_disc": dict(base=(0.93, 0.74, 0.16), accent=(0.10, 0.11, 0.14),
                      belly=(0.96, 0.88, 0.50), fin=(0.95, 0.78, 0.22),
                      stripes=0.0, gill_u=0.32),
    "fish_eel": dict(base=(0.44, 0.40, 0.24), accent=(0.86, 0.82, 0.56),
                     belly=(0.78, 0.76, 0.60), fin=(0.58, 0.54, 0.34),
                     stripes=0.0, gill_u=0.16),
    "sea_snake": dict(base=(0.13, 0.17, 0.22), accent=(0.80, 0.82, 0.78),
                      belly=(0.62, 0.68, 0.68), fin=(0.26, 0.32, 0.38),
                      stripes=7.0, gill_u=0.13),
    "shark": dict(base=(0.30, 0.34, 0.38), accent=(0.52, 0.56, 0.60),
                  belly=(0.88, 0.90, 0.90), fin=(0.34, 0.38, 0.42),
                  stripes=0.0, gill_u=0.31),
}


def _sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0 + 1e-12), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def build_skin_texture(pal, eye_uv=None, uv_body_v=0.70, fin_v=(0.78, 0.995), size=512):
    """Procedurally paint the UV0 "skin sheet" -> RGBA array (H, W, 4).

    This is a CPU reference implementation of the uv-driven creature shader pass: it proves the
    UV layout carries everything the shader needs (body gradient, stripes, gill, mouth, eye,
    fin band with ray striping).
    """
    W = H = size
    u = np.linspace(0.5 / W, 1.0 - 0.5 / W, W)[None, :].repeat(H, axis=0)
    v = np.linspace(0.5 / H, 1.0 - 0.5 / H, H)[:, None].repeat(W, axis=1)
    base = np.array(pal["base"], dtype=np.float64)
    accent = np.array(pal["accent"], dtype=np.float64)
    belly = np.array(pal["belly"], dtype=np.float64)
    fin_col = np.array(pal["fin"], dtype=np.float64)

    is_fin = _sstep(fin_v[0] - 0.035, fin_v[0] + 0.005, v)
    height = np.abs(v - uv_body_v * 0.5) / (uv_body_v * 0.5)      # 1 dorsal, 0 belly
    height = np.clip(height, 0.0, 1.0)
    w = 1.0 - _sstep(0.10, 0.85, height)                          # 1 belly
    col = base[None, None, :] + (belly - base)[None, None, :] * w[:, :, None]

    # vertical body stripes (u = along the body)
    if pal.get("stripes", 0.0) > 0.01:
        bands = np.sin(u * 2.0 * math.pi * pal["stripes"])
        mask = _sstep(0.15, 0.80, bands) * 0.85
        col = col * (1.0 - mask[:, :, None]) + accent[None, None, :] * mask[:, :, None]
    # darker back ridge
    col *= (0.88 + 0.12 * (1.0 - _sstep(0.0, 0.55, height)))[:, :, None]
    # gill crease behind the head: an arc that sweeps backwards towards the flanks
    gill_u = pal.get("gill_u", 0.28)
    gill_u_eff = gill_u + 0.050 * (np.abs(v - uv_body_v * 0.5) / (uv_body_v * 0.5)) ** 1.5
    gill_env = _sstep(0.16, 0.34, height) * (1.0 - _sstep(0.70, 0.90, height))
    gill = _sstep(0.013, 0.003, np.abs(u - gill_u_eff)) * gill_env
    col *= (1.0 - gill * 0.24)[:, :, None]
    # mouth line at the snout tip
    mouth = _sstep(0.026, 0.010, u) * (1.0 - _sstep(0.10, 0.34, height))
    col *= (1.0 - 0.40 * mouth)[:, :, None]
    # eye patch at the exported uv landmark (both eyes are mirror images)
    if eye_uv is not None:
        e1 = np.array(eye_uv, dtype=np.float64)
        e2 = np.array([eye_uv[0], uv_body_v - eye_uv[1]], dtype=np.float64)
        d = np.minimum(np.hypot(u - e1[0], v - e1[1]), np.hypot(u - e2[0], v - e2[1]))
        iris = _sstep(0.026, 0.019, d)
        pupil = _sstep(0.013, 0.009, d)
        rim = _sstep(0.030, 0.026, d) * (1.0 - _sstep(0.026, 0.020, d))
        col = col * (1.0 - rim * 0.45)[:, :, None] + 0.42 * rim[:, :, None]
        col = col * (1.0 - iris * 0.85)[:, :, None] + 0.70 * iris[:, :, None]
        col = col * (1.0 - pupil * 0.98)[:, :, None] + 0.02 * pupil[:, :, None]
    # fin band: membrane colour, fin rays run root -> edge, so they are stripes in u
    span = np.clip((v - fin_v[0]) / max(1e-6, fin_v[1] - fin_v[0]), 0.0, 1.0)
    rays = 0.5 + 0.5 * np.sin(u * 2.0 * math.pi * 13.0)
    fin_rgb = fin_col[None, None, :] * (0.945 + 0.055 * rays)[:, :, None]
    fin_rgb = fin_rgb + (0.06 * span)[:, :, None] * (1.0 - fin_rgb)
    col = col * (1.0 - is_fin[:, :, None]) + fin_rgb * is_fin[:, :, None]
    # a dark root line right at the body/fin boundary
    root = _sstep(fin_v[0] - 0.010, fin_v[0], v) * (1.0 - _sstep(fin_v[0], fin_v[0] + 0.012, v))
    col *= (1.0 - root * 0.35)[:, :, None]
    out = np.ones((H, W, 4), dtype=np.float32)
    out[:, :, :3] = np.clip(col, 0.0, 1.0)
    return out


def save_texture(name, arr):
    h, w = arr.shape[0], arr.shape[1]
    img = bpy.data.images.new("skin_" + name, width=w, height=h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr).ravel())
    path = os.path.join(_TEX_DIR, "skin_%s.png" % name)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    return path


_TEX_DIR = os.path.join(_HERE, "previews", "textures")


def make_material(kind="clay", tex_path=None):
    mat = bpy.data.materials.new("PREVIEW_" + kind)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.46
    bsdf.inputs["Metallic"].default_value = 0.0
    if kind == "clay":
        bsdf.inputs["Base Color"].default_value = (0.72, 0.72, 0.74, 1.0)
    elif kind == "swim":
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(tex_path, check_existing=True)
        tex.interpolation = "Linear"
        tex.extension = "CLIP"
        uvn = nt.nodes.new("ShaderNodeUVMap")
        uvn.uv_map = "UVMap"
        nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
    elif kind == "uvcheck":
        tex = nt.nodes.new("ShaderNodeTexChecker")
        tex.inputs["Scale"].default_value = 12.0
        tex.inputs["Color1"].default_value = (0.95, 0.35, 0.12, 1.0)
        tex.inputs["Color2"].default_value = (0.10, 0.45, 0.85, 1.0)
        uvn = nt.nodes.new("ShaderNodeUVMap")
        uvn.uv_map = "UVMap"
        nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def load_manifest():
    for p in (os.path.join(CREA_GLB, "manifest.json"), os.path.join(ENV_GLB, "manifest.json")):
        try:
            with open(p, "r", encoding="utf-8") as fh:
                data = json.load(fh)
            return {e["name"]: e for e in data}
        except Exception:
            continue
    return {}


MANIFEST = {}


def assign_material(kind, paint_name=None):
    tex_path = None
    if kind == "swim":
        pal = FISH_PALETTES.get(paint_name) or FISH_PALETTES.get("fish_fusiform")
        entry = MANIFEST.get(paint_name, {})
        eye_uv = entry.get("uv_eye")
        arr = build_skin_texture(pal, eye_uv=eye_uv)
        os.makedirs(_TEX_DIR, exist_ok=True)
        tex_path = save_texture(paint_name or "generic", arr)
    mat = make_material(kind, tex_path=tex_path)
    for ob in scene_meshes():
        ob.data.materials.clear()
        ob.data.materials.append(mat)
        for p in ob.data.polygons:
            p.use_smooth = p.use_smooth


# --------------------------------------------------------------------------------------
def render_view(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def make_sheet(paths, cols, out):
    """Stitch rendered PNGs into one contact sheet (numpy, no PIL)."""
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        w, h = im.size
        buf = np.empty(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(buf)
        arr = buf.reshape(h, w, 4)[::-1, :, :]     # flip vertically
        imgs.append(arr)
        bpy.data.images.remove(im)
    h, w = imgs[0].shape[0], imgs[0].shape[1]
    rows = (len(imgs) + cols - 1) // cols
    sheet = np.zeros((rows * h, cols * w, 4), dtype=np.float32)
    sheet[:, :, 3] = 1.0
    for i, arr in enumerate(imgs):
        r, c = divmod(i, cols)
        sheet[r * h:(r + 1) * h, c * w:(c + 1) * w, :] = arr[:h, :w, :]
    out_img = bpy.data.images.new("sheet", width=cols * w, height=rows * h, alpha=True)
    out_img.pixels.foreach_set(sheet[::-1, :, :].ravel())
    out_img.filepath_raw = out
    out_img.file_format = "PNG"
    out_img.save()


# --------------------------------------------------------------------------------------
CREATURE_VIEWS = {
    # name: (camera position, look-at, ortho scale or None)
    "side":        ((3.0, 0.0, 0.10), (0.0, 0.0, 0.0), 1.30),
    "threequarter": ((2.05, 1.75, 0.95), (0.0, 0.02, 0.0), 1.42),
    "front":       ((0.55, 2.9, 0.35), (0.0, 0.10, 0.0), 1.30),
    "top":         ((0.0, -0.02, 3.0), (0.0, 0.0, 0.0), 1.40),
    "back34":      ((2.2, -2.4, 1.1), (0.0, -0.05, 0.0), 1.45),
    "low":         ((2.6, 1.0, -0.45), (0.0, 0.0, 0.0), 1.35),
}

ENV_VIEWS = {
    # name: camera (x, y, height above surface), look-at (x, y, height above surface), lens
    "low":    ((6.0, -55.0, 2.4), (0.0, 25.0, 1.2), 52.0),
    "close":  ((6.0, -52.0, 1.8), (0.0, 12.0, 1.1), 50.0),
    "god":    ((0.0, -60.0, 55.0), (0.0, 30.0, 0.0), 50.0),
    "rim":    ((-40.0, -30.0, 12.0), (10.0, 40.0, 0.0), 55.0),
}


def terrain_surface_z(x, y):
    """Sample the rendered terrain's height by raycasting straight down."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    origin = Vector((x, y, 500.0))
    hit, loc, _n, _i, ob, _m = bpy.context.scene.ray_cast(depsgraph, origin, Vector((0, 0, -1)))
    if hit:
        return loc.z
    return 0.0


def main():
    global MANIFEST
    o = script_args()
    os.makedirs(o["out"], exist_ok=True)
    MANIFEST = load_manifest()
    names = o["assets"]
    if not names:
        print("no --assets given", flush=True)
        return
    all_paths = []
    for name in names:
        wipe()
        import_asset(name, o["mode"], o["glb"])
        render_setup(o["res"], o["samples"])
        setup_world()
        if o["mode"] == "environment":
            # a seabed wants directional light, not a studio key/fill/rim triplet
            sun = add_light("sun", "SUN", (40.0, -60.0, 90.0), 3.4,
                            rot=(math.radians(52.0), 0.0, math.radians(-38.0)),
                            color=(1.0, 0.97, 0.90))
            add_light("bounce", "AREA", (0.0, -60.0, 60.0), 2600.0,
                      rot=(math.radians(20.0), 0, 0), size=60.0, color=(0.55, 0.75, 0.95))
        else:
            studio_lights()
        kind = "uvcheck" if o["uv"] else ("swim" if o["paint"] else "clay")
        assign_material(kind, paint_name=name)
        shots = []
        if o["mode"] == "creatures":
            for vname in o["views"]:
                cam = CREATURE_VIEWS[vname]
                add_camera(cam[0], cam[1], ortho=cam[2])
                p = os.path.join(o["out"], "%s_%s.png" % (name, vname))
                render_view(p)
                shots.append(p)
        else:
            for vname in o["views"]:
                pos, look, lens = ENV_VIEWS[vname]
                pos = list(pos)
                look = list(look)
                pos[2] += terrain_surface_z(pos[0], pos[1])
                look[2] += terrain_surface_z(look[0], look[1])
                add_camera(pos, look, lens=lens)
                p = os.path.join(o["out"], "%s_%s.png" % (name, vname))
                render_view(p)
                shots.append(p)
        sheet = os.path.join(o["out"], "sheet_%s.png" % name)
        make_sheet(shots, min(3, len(shots)), sheet)
        all_paths.append(sheet)
        print("PREVIEW %s -> %s" % (name, sheet), flush=True)
    if len(all_paths) > 1:
        cols = min(3, len(all_paths)) if len(all_paths) > 1 else 1
        make_sheet(all_paths, cols, os.path.join(o["out"], o["sheet"] or "contact_sheet.png"))
    print("PREVIEW_DONE", flush=True)


if __name__ == "__main__":
    main()
