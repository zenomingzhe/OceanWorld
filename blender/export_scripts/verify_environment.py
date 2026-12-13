#!/usr/bin/env python3
"""Independent verification for the OceanWorld environment assets.

Imports every generated GLB into a fresh Blender scene and re-opens every .blend, then checks:
  * the file exists, matches the manifest byte size and is > 2 KB
  * exactly one MESH_<name> object, triangle count and bbox match the manifest
  * one material with the contract's grey / roughness 0.55 / metallic 0, double sided
  * terrain size 300 x 300 m and relief inside the contract range (z centred)
  * cloud_proxy is exactly 1 x 1 x 1 with all 12 triangle normals facing inward
  * kelp .blend carries non-empty `stalk` and `blades` vertex groups and the GLB bakes the
    same mask into UV0 (u == 0 stalk / u == 1 blades)
  * triangle budgets from docs/ASSET_CONTRACT.md

Run:
    blender.exe --background --factory-startup \
        --python blender/export_scripts/verify_environment.py
"""

import bpy
import json
import math
import os
import struct
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_BLENDER_DIR = os.path.dirname(_HERE)
_PROJECT_ROOT = os.path.dirname(_BLENDER_DIR)
ASSET_DIR = os.path.join(_PROJECT_ROOT, "assets", "environment")
BLEND_DIR = os.path.join(_BLENDER_DIR, "environment")
MANIFEST_PATH = os.path.join(ASSET_DIR, "manifest.json")

NAMES = [
    "terrain_reef", "terrain_kelp_forest", "terrain_open_sand",
    "coral_branching_prop", "coral_fan", "coral_table", "coral_tube",
    "kelp", "seagrass", "rock_a", "rock_b", "rock_c", "mineral_vent", "shipwreck", "cloud_proxy",
]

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

RELIEF_RANGE = {
    "terrain_reef": (8.0, 25.0),
    "terrain_kelp_forest": (18.0, 40.0),
    "terrain_open_sand": (35.0, 70.0),
}

TOL = 0.01
problems = []
report = []


def fail(name, message):
    problems.append(f"{name}: {message}")
    print(f"  !! {name}: {message}", flush=True)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def scene_meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def world_bbox(meshes):
    points = []
    for ob in meshes:
        mw = ob.matrix_world
        points.extend(mw @ v.co for v in ob.data.vertices)
    mins = [min(p[i] for p in points) for i in range(3)]
    maxs = [max(p[i] for p in points) for i in range(3)]
    return mins, maxs


def principled(material):
    if material is None or material.node_tree is None:
        return None
    return next((n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)


def check_material(name, material):
    if material is None:
        fail(name, "no material")
        return
    bsdf = principled(material)
    if bsdf is None:
        fail(name, "material has no Principled BSDF")
        return
    color = tuple(bsdf.inputs["Base Color"].default_value)[:3]
    roughness = float(bsdf.inputs["Roughness"].default_value)
    metallic = float(bsdf.inputs["Metallic"].default_value)
    if max(abs(c - t) for c, t in zip(color, (0.72, 0.72, 0.74))) > 0.002:
        fail(name, f"base colour {color} != (0.72, 0.72, 0.74)")
    if abs(roughness - 0.55) > 0.002:
        fail(name, f"roughness {roughness} != 0.55")
    if abs(metallic) > 0.002:
        fail(name, f"metallic {metallic} != 0")
    if material.use_backface_culling:
        fail(name, "material is single sided (expected doubleSided)")


def read_glb_json(path):
    """Parse a binary glTF and return (json_chunk, bin_chunk)."""
    with open(path, "rb") as handle:
        data = handle.read()
    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise ValueError("not a GLB file")
    offset = 12
    chunks = []
    while offset < length:
        chunk_length, chunk_type = struct.unpack_from("<II", data, offset)
        chunks.append((chunk_type, data[offset + 8: offset + 8 + chunk_length]))
        offset += 8 + chunk_length
    json_chunk = next(chunk for ctype, chunk in chunks if ctype == 0x4E4F534A)
    bin_chunk = next((chunk for ctype, chunk in chunks if ctype == 0x004E4942), b"")
    return json.loads(json_chunk.decode("utf-8")), bin_chunk


def check_glb_json(name, path, entry):
    """Inspect the raw glTF: untextured single material, +Y up, triangle count."""
    gltf, _ = read_glb_json(path)
    if gltf.get("textures") or gltf.get("images"):
        fail(name, "GLB contains textures/images (must be untextured)")
    if gltf.get("animations") or gltf.get("skins"):
        fail(name, "GLB contains animation or skin data")
    materials = gltf.get("materials", [])
    if len(materials) != 1:
        fail(name, f"GLB has {len(materials)} materials (expected 1)")
    else:
        material = materials[0]
        pbr = material.get("pbrMetallicRoughness", {})
        color = pbr.get("baseColorFactor", [1, 1, 1, 1])[:3]
        if max(abs(c - t) for c, t in zip(color, (0.72, 0.72, 0.74))) > 0.002:
            fail(name, f"GLB baseColorFactor {color} != grey 0.72/0.72/0.74")
        if abs(pbr.get("roughnessFactor", 1.0) - 0.55) > 0.002:
            fail(name, f"GLB roughnessFactor {pbr.get('roughnessFactor')} != 0.55")
        if abs(pbr.get("metallicFactor", 1.0)) > 0.002:
            fail(name, f"GLB metallicFactor {pbr.get('metallicFactor')} != 0")
        if not material.get("doubleSided", False):
            fail(name, "GLB material is not doubleSided")

    primitives = gltf["meshes"][0]["primitives"]
    if len(primitives) != 1:
        fail(name, f"GLB has {len(primitives)} primitives (expected 1)")
    prim = primitives[0]
    index_accessor = gltf["accessors"][prim["indices"]]
    glb_tris = index_accessor["count"] // 3
    if glb_tris != entry["tris"]:
        fail(name, f"GLB triangle count {glb_tris} != manifest {entry['tris']}")

    # +Y up convention: glTF positions must have Y as the vertical (Blender Z) axis.
    position = gltf["accessors"][prim["attributes"]["POSITION"]]
    low, high = position["min"], position["max"]
    extents = [high[i] - low[i] for i in range(3)]
    if name.startswith("terrain_"):
        relief = RELIEF_RANGE[name]
        if abs(extents[0] - 300.0) > TOL or abs(extents[2] - 300.0) > TOL:
            fail(name, f"glTF X/Z extents {extents[0]:.2f}/{extents[2]:.2f} != 300 (Y-up broken?)")
        if not (relief[0] <= extents[1] <= relief[1]):
            fail(name, f"glTF Y (vertical) extent {extents[1]:.2f} outside relief {relief}")
        # smooth vertex normals: one normal per vertex, no per-face normal splitting
        attrs = prim["attributes"]
        if "NORMAL" not in attrs:
            fail(name, "GLB has no NORMAL accessor")
        else:
            n_pos = gltf["accessors"][attrs["POSITION"]]["count"]
            n_nor = gltf["accessors"][attrs["NORMAL"]]["count"]
            if n_nor != n_pos:
                fail(name, f"{n_nor} normals for {n_pos} vertices -> normals are split "
                           f"(the surface would shade as flat facets)")
        tris = index_accessor["count"] // 3
        if tris < 150000 or tris > 210000:
            fail(name, f"{tris} tris outside the 150k-210k high-tessellation band")
        if entry.get("grid") != "320x320":
            fail(name, f"manifest grid {entry.get('grid')!r} != '320x320'")
        if not entry.get("smooth_normals"):
            fail(name, "manifest does not declare smooth_normals")
    if name == "kelp":
        mask = entry.get("uv_mask")
        if not mask:
            fail(name, "manifest does not document the UV0 sway mask (u=0 stalk / u=1 blades)")
    if name == "cloud_proxy":
        if max(abs(v) for v in (low[0], low[1], low[2], high[0], high[1], high[2])) > 0.5001:
            fail(name, f"glTF box bounds are not +/-0.5: min={low} max={high}")


def check_glb(entry):
    name = entry["name"]
    path = os.path.join(ASSET_DIR, entry["file"].replace("assets/environment/", ""))
    if not os.path.isfile(path):
        fail(name, "GLB missing")
        return
    size = os.path.getsize(path)
    if size <= 2048:
        fail(name, f"GLB only {size} bytes")
    if abs(size - entry["bytes"]) > 0:
        fail(name, f"GLB bytes {size} != manifest {entry['bytes']}")
    check_glb_json(name, path, entry)

    reset()
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = scene_meshes()
    if len(meshes) != 1:
        fail(name, f"expected 1 mesh object, imported {len(meshes)}")
        return
    obj = meshes[0]
    if obj.name != f"MESH_{name}":
        fail(name, f"object name {obj.name!r} != MESH_{name}")

    obj.data.calc_loop_triangles()
    tris = len(obj.data.loop_triangles)
    if tris != entry["tris"]:
        fail(name, f"imported tris {tris} != manifest {entry['tris']}")
    budget = TRI_BUDGET[name]
    if not (budget[0] <= tris <= budget[1]):
        fail(name, f"tris {tris} outside budget {budget}")

    mins, maxs = world_bbox(meshes)
    dims = tuple(maxs[i] - mins[i] for i in range(3))
    for axis, (got, want) in enumerate(zip(dims, entry["size_m"])):
        if abs(got - want) > TOL:
            fail(name, f"bbox axis {axis} {got:.4f} != manifest {want}")

    if len(obj.data.materials) != 1:
        fail(name, f"expected 1 material, got {len(obj.data.materials)}")
    else:
        check_material(name, obj.data.materials[0])

    # ---- asset specific checks -------------------------------------------------------------
    if name.startswith("terrain_"):
        if abs(dims[0] - 300.0) > TOL or abs(dims[1] - 300.0) > TOL:
            fail(name, f"terrain footprint {dims[0]:.2f} x {dims[1]:.2f} != 300 x 300")
        low, high = RELIEF_RANGE[name]
        if not (low <= dims[2] <= high):
            fail(name, f"relief {dims[2]:.2f} m outside contract {low}-{high} m")
        if abs((mins[2] + maxs[2]) * 0.5) > 0.05:
            fail(name, "height range is not centred on the origin")
        if abs(mins[0] + maxs[0]) > 0.05 or abs(mins[1] + maxs[1]) > 0.05:
            fail(name, "tile is not centred on the origin in X/Y")
        # every face must be smooth shaded, otherwise the Godot lighting shows facets
        flat = sum(1 for poly in obj.data.polygons if not poly.use_smooth)
        if flat:
            fail(name, f"{flat}/{len(obj.data.polygons)} faces are flat shaded")
        # and the tessellation must be the raised 320x320 grid
        expected = 2 * 320 * 320
        if tris != expected:
            fail(name, f"{tris} tris != {expected} (expected 320x320 quads)")

    if name == "cloud_proxy":
        if max(abs(d - 1.0) for d in dims) > 1e-4:
            fail(name, f"cube dims {dims} != 1 x 1 x 1")
        if max(abs(v) for v in (mins[0], mins[1], mins[2], maxs[0], maxs[1], maxs[2])) > 0.5001:
            fail(name, "cube is not centred on the origin")
        if tris != 12:
            fail(name, f"tris {tris} != 12")
        outward = 0
        for poly in obj.data.polygons:
            if poly.center.dot(poly.normal) > 0.0:
                outward += 1
        if outward:
            fail(name, f"{outward}/{len(obj.data.polygons)} faces point outward (must all be inward)")
        if abs(entry["size_m"][0] - 1.0) > 1e-4 or abs(entry["size_m"][2] - 1.0) > 1e-4:
            fail(name, "manifest size != 1 x 1 x 1")

    if name in ("kelp", "seagrass"):
        if len(obj.data.uv_layers) < 2:
            fail(name, "missing leaf UVs")
        else:
            for axis in (0, 1):
                coords = [loop.uv[axis] for loop in obj.data.uv_layers[1].data]
                if (not coords or min(coords) > 0.001 or max(coords) < 0.999
                        or any(not -0.001 <= value <= 1.001 for value in coords)):
                    fail(name, f"leaf UV axis {axis} must cover 0..1")

    if name == "kelp":
        if dims[2] < 12.0 or dims[2] > 22.0:
            fail(name, f"kelp height {dims[2]:.2f} m outside 12-22 m")
        uv_layers = len(obj.data.uv_layers)
        if uv_layers < 1:
            fail(name, "GLB has no UV mask (u=0 stalk / u=1 blades)")
        else:
            uv = obj.data.uv_layers[0].data
            u_values = set()
            for loop_uv in uv:
                u_values.add(round(float(loop_uv.uv[0]), 3))
            if not {0.0, 1.0}.issubset(u_values):
                fail(name, f"UV0 mask values {sorted(u_values)[:6]} lacks 0.0 and 1.0")
            if any(abs(u) > 1e-3 and abs(u - 1.0) > 1e-3 for u in u_values):
                fail(name, f"UV0 mask contains values other than 0/1: {sorted(u_values)[:8]}")

    if name == "seagrass":
        if not (0.4 <= dims[2] <= 0.9):
            fail(name, f"seagrass clump height {dims[2]:.2f} m outside 0.4-0.9 m")

    if name in ("rock_a", "rock_b", "rock_c"):
        expected = {"rock_a": 1.0, "rock_b": 3.0, "rock_c": 8.0}[name]
        if abs(max(dims) - expected) > TOL:
            fail(name, f"boulder max dimension {max(dims):.3f} != {expected}")

    if name == "mineral_vent":
        if not 5.5 < dims[2] < 5.7 or not obj.data.uv_layers:
            fail(name, "chimney requires a 5.6 m main stack and a mineral rim UV mask")
    if name == "shipwreck":
        if not (38.0 <= dims[1] <= 45.0):
            fail(name, f"wreck length {dims[1]:.2f} m not ~40 m")
        if dims[2] > 18.0:
            fail(name, f"wreck height {dims[2]:.2f} m too tall for an 18 deg lean")
        if not (3000 <= tris <= 9000):
            fail(name, f"wreck tris {tris} outside 3000-9000")

    if name == "coral_fan" and dims[1] > 0.35:
        fail(name, f"sea fan is not planar (thickness {dims[1]:.2f} m)")

    report.append((name, tris, "%.2f x %.2f x %.2f" % dims, size))
    print(f"  ok {name}: tris={tris} size={dims[0]:.2f}x{dims[1]:.2f}x{dims[2]:.2f} bytes={size}",
          flush=True)


def check_blend(entry):
    name = entry["name"]
    path = os.path.join(BLEND_DIR, name + ".blend")
    if not os.path.isfile(path):
        fail(name, "blend missing")
        return
    reset()
    bpy.ops.wm.open_mainfile(filepath=path)
    meshes = scene_meshes()
    if len(meshes) != 1 or meshes[0].name != f"MESH_{name}":
        fail(name, f"blend object set is wrong: {[o.name for o in meshes]}")
        return
    obj = meshes[0]
    if name == "kelp":
        groups = {g.name: 0 for g in obj.vertex_groups}
        if "stalk" not in groups or "blades" not in groups:
            fail(name, f"blend vertex groups {sorted(groups)} missing stalk/blades")
        else:
            for vert in obj.data.vertices:
                for assign in vert.groups:
                    group_name = obj.vertex_groups[assign.group].name
                    if assign.weight > 0.0:
                        groups[group_name] = groups.get(group_name, 0) + 1
            if groups.get("stalk", 0) < 10:
                fail(name, f"stalk group has too few verts ({groups.get('stalk', 0)})")
            if groups.get("blades", 0) < 10:
                fail(name, f"blades group has too few verts ({groups.get('blades', 0)})")
            print(f"  ok blend {name}: vgroups stalk={groups.get('stalk', 0)} "
                  f"blades={groups.get('blades', 0)}", flush=True)
    if len(obj.data.materials) != 1:
        fail(name, f"blend has {len(obj.data.materials)} materials (expected 1)")


def main():
    print("=== Environment verification ===", flush=True)
    with open(MANIFEST_PATH, "r", encoding="utf-8") as handle:
        manifest = json.load(handle)
    entries = {entry["name"]: entry for entry in manifest}
    if sorted(entries) != sorted(NAMES):
        fail("manifest", f"names mismatch: {sorted(entries)}")

    print("--- import GLBs ---", flush=True)
    for name in NAMES:
        entry = entries.get(name)
        if entry is None:
            fail(name, "missing from manifest")
            continue
        try:
            check_glb(entry)
        except Exception as exc:  # noqa: BLE001 - one bad asset must not stop the run
            fail(name, f"exception during GLB check: {type(exc).__name__}: {exc}")

    print("--- open .blend files ---", flush=True)
    for name in NAMES:
        entry = entries.get(name)
        if entry is None:
            continue
        try:
            check_blend(entry)
        except Exception as exc:  # noqa: BLE001
            fail(name, f"exception during blend check: {type(exc).__name__}: {exc}")

    print("", flush=True)
    for name, tris, dims, size in report:
        print(f"VERIFY {name} tris={tris} size_m={dims} bytes={size}", flush=True)
    if problems:
        print(f"VERIFY_TOTAL ok={len(report)} fail={len(problems)}", flush=True)
        for problem in problems:
            print(f"VERIFY_PROBLEM {problem}", flush=True)
    else:
        print(f"VERIFY_TOTAL ok={len(report)} fail=0", flush=True)
    print("=== verification done ===", flush=True)


if __name__ == "__main__":
    main()
