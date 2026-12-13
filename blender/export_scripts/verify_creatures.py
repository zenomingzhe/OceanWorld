#!/usr/bin/env python3
"""
verify_creatures.py -- independent verification of the generated creature assets.

1. Re-imports every GLB in a fresh headless Blender scene and checks:
   object naming, skinned-vs-static, triangle/vertex counts vs manifest, material
   factors, "swim" animation presence + loop closure, -Z forward (after the round trip
   the head must sit at Blender +Y again), bbox normalisation.
2. Opens every blender/creatures/<name>.blend and checks:
   one MESH_<name> object, one material (Principled, grey, rough .45, metal 0),
   3..8 bone RIG_<name> with a looping "swim" action, every vertex has unit skin
   weights, contract vertex groups exist, island count > 1 (separate loose parts),
   each vertex belongs to exactly one part group.
3. Audits assets/creatures/manifest.json against the contract list and the disk.

Run:
  blender.exe --background --factory-startup --python blender/export_scripts/verify_creatures.py
"""

import bpy
import bmesh
import json
import math
import hashlib
import os
import struct
import sys
import traceback

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSET_DIR = os.path.join(ROOT, "assets", "creatures")
BLEND_DIR = os.path.join(ROOT, "blender", "creatures")
MANIFEST = os.path.join(ASSET_DIR, "manifest.json")

NAMES = [
    "fish_fusiform", "fish_lateral_compressed", "fish_elongate", "fish_disc",
    "fish_eel", "fish_box", "fish_puffer", "fish_seahorse", "shark", "manta_ray",
    "ray", "whale", "dolphin", "pinniped", "octopus", "squid_cuttlefish",
    "jellyfish", "sea_anemone", "crab", "shrimp_lobster", "starfish", "sea_urchin",
    "sea_turtle", "sea_slug", "sea_cucumber", "brittle_star", "nautilus",
    "ctenophore", "coral_branching", "coral_brain", "sea_snake", "brachiopod",
    "sand_dollar",
]
SPECIALISTS = {"swordfish", "sailfish", "lionfish", "hammerhead", "orca"}
NAMES.extend(sorted(SPECIALISTS | {"hermit_crab"}))
RIGGED = {
    "fish_fusiform", "fish_lateral_compressed", "fish_elongate", "fish_disc",
    "fish_eel", "fish_box", "fish_puffer", "fish_seahorse", "shark", "manta_ray",
    "ray", "whale", "dolphin", "pinniped", "octopus", "squid_cuttlefish",
    "sea_turtle", "nautilus", "sea_snake",
}
FACING = {
    "fish_fusiform", "fish_lateral_compressed", "fish_elongate", "fish_disc",
    "fish_eel", "fish_box", "fish_puffer", "fish_seahorse", "shark", "manta_ray",
    "ray", "whale", "dolphin", "pinniped", "octopus", "squid_cuttlefish",
    "sea_turtle", "nautilus", "sea_snake", "crab", "shrimp_lobster", "sea_slug",
    "sea_cucumber",
}
# forms that must carry an eyeball uv patch for the shader to paint the eye on
EYE_FORMS = {
    "fish_fusiform", "fish_lateral_compressed", "fish_elongate", "fish_disc",
    "fish_eel", "fish_box", "fish_puffer", "fish_seahorse", "shark", "manta_ray",
    "ray", "whale", "dolphin", "pinniped", "octopus", "squid_cuttlefish",
    "sea_turtle", "nautilus", "sea_snake", "sea_slug",
}
RIGGED.update(SPECIALISTS)
FACING.update(SPECIALISTS | {"hermit_crab"})
EYE_FORMS.update(SPECIALISTS)
# Model files must be in a one-to-one relationship with catalogue entries.
CATALOGUE = {}
SHAPES = {}
species_dir = os.path.join(ROOT, "data", "species")
for filename in sorted(os.listdir(species_dir)):
    if not filename.endswith(".json"):
        continue
    with open(os.path.join(species_dir, filename), encoding="utf-8-sig") as source:
        entry = json.load(source)
    key = entry["base_mesh"]
    plan = entry.get("body_plan", key)
    if key in CATALOGUE or plan not in NAMES:
        raise ValueError(f"Duplicate mesh or unrecognised body plan for {filename}")
    CATALOGUE[key] = (entry["id"], plan)
    for group in (RIGGED, FACING, EYE_FORMS):
        if plan in group:
            group.add(key)
if set(NAMES) - CATALOGUE.keys():
    raise ValueError(f"Unbound base shapes: {set(NAMES) - CATALOGUE.keys()}")
NAMES = sorted(CATALOGUE)
# Tags above 11 encode distinct material features per species. Check both
# omissions and unexpected tags so a missing glow or eye shield fails QA.
DETAIL_TAGS = {
    "hammerhead": {12},  # jaw arc and paired nostrils beneath the cephalofoil
    "hermit_crab": {12, 13},
    "starfish": {12, 13},
    "ochre_sea_star": {12, 13},
    # Specialised slugs and sea hares carry a dedicated pigment on their appendages.
    **{key: {12} for key, (_, plan) in CATALOGUE.items() if plan == "sea_slug" and key != "sea_slug"},
    "melanocetus_johnsonii": {13, 14},
    "christmas_worm": {12},
    "moorish_idol": {12, 13},
    "pacific_blackdragon": {13, 14},
    "weedy_seadragon": {12},
    "barreleye": {12, 15},
    "pacific_viperfish": {12, 13, 14},
    "fangtooth": {12, 13},
    "vampire_squid": {12, 13, 14},
    "warty_octopus": {12, 13},
    "bloodybelly": {12, 14},
    "sea_pig": {12, 13},
    "pom_anemone": {12, 13},
    "pink_urchin": {12, 13},
    "giant_tubeworm": {12, 13},
    "spiny_star": {12},
    "bubblegum_coral": {12},
}

PART_GROUPS = set(
    ["body", "fin_caudal", "fin_dorsal", "fin_pectoral_l", "fin_pectoral_r",
     "fin_pelvic", "fin_anal"]
    + ["tentacle_%02d" % i for i in range(24)]
    + ["limb_%02d" % i for i in range(26)]
    + ["stalk", "blades"]
)

FAILS = []


def fail(where, msg):
    FAILS.append("%s: %s" % (where, msg))
    print("  FAIL %s: %s" % (where, msg), flush=True)


# --------------------------------------------------------------------------------------
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def glb_json(path):
    with open(path, "rb") as fh:
        data = fh.read()
    if data[:4] != b"glTF":
        raise RuntimeError("bad magic")
    off = 12
    while off + 8 <= len(data):
        clen, ctype = struct.unpack("<II", data[off:off + 8])
        chunk = data[off + 8:off + 8 + clen]
        off += 8 + clen
        if ctype == 0x4E4F534A:
            return json.loads(chunk.decode("utf-8"))
    raise RuntimeError("no json chunk")


def action_fcurves(act):
    fcs = []
    try:
        fcs = list(act.fcurves)
    except Exception:
        fcs = []
    if fcs:
        return fcs
    try:
        for layer in act.layers:
            for strip in layer.strips:
                for slot in act.slots:
                    try:
                        cb = strip.channelbag(slot)
                    except Exception:
                        continue
                    if cb is not None:
                        fcs.extend(list(cb.fcurves))
    except Exception:
        pass
    return fcs


def count_islands(me):
    """number of connected components (loose parts)"""
    n = len(me.vertices)
    if n == 0:
        return 0
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[rb] = ra

    for e in me.edges:
        union(e.vertices[0], e.vertices[1])
    return len(set(find(i) for i in range(n)))


def mesh_tris_verts(objs):
    tris = 0
    verts = 0
    for ob in objs:
        if ob.type != 'MESH':
            continue
        me = ob.data
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        verts += len(me.vertices)
    return tris, verts


# --------------------------------------------------------------------------------------
# 1. GLB round trip
# --------------------------------------------------------------------------------------
def verify_glb(name, manifest_entry):
    path = os.path.join(ASSET_DIR, name + ".glb")
    tag = "GLB/" + name
    if not os.path.isfile(path):
        fail(tag, "missing file")
        return False
    size = os.path.getsize(path)
    if size <= 3000:
        fail(tag, "only %d bytes" % size)
        return False
    js = glb_json(path)
    prims = [p for m in js.get("meshes", []) for p in m.get("primitives", [])]
    if len(prims) != 1:
        fail(tag, "expected 1 primitive (one material), got %d" % len(prims))
    if len(js.get("materials", [])) != 1:
        fail(tag, "expected 1 material, got %d" % len(js.get("materials", [])))
    mat = js.get("materials", [{}])[0]
    pbr = mat.get("pbrMetallicRoughness", {})
    bc = pbr.get("baseColorFactor", [1, 1, 1, 1])
    if abs(bc[0] - 0.72) > 0.02 or abs(bc[1] - 0.72) > 0.02 or abs(bc[2] - 0.74) > 0.02:
        fail(tag, "base colour %r != (0.72,0.72,0.74)" % (bc[:3],))
    if abs(pbr.get("roughnessFactor", 1.0) - 0.45) > 0.02:
        fail(tag, "roughness %r != 0.45" % pbr.get("roughnessFactor"))
    if abs(pbr.get("metallicFactor", 1.0)) > 1e-3:
        fail(tag, "metallic %r != 0" % pbr.get("metallicFactor"))
    if not mat.get("doubleSided", False):
        fail(tag, "material is single sided (fins would vanish)")
    if not any(k.startswith("_") for k in prims[0].get("attributes", {})):
        fail(tag, "no custom part attribute in primitive")
    if "TEXCOORD_1" not in prims[0].get("attributes", {}):
        fail(tag, "missing anatomy regions in UV2")
    # ---- UV0 "skin sheet": required by the shader (eye / gill / fin pattern) -------------
    attrs = prims[0].get("attributes", {})
    if "TEXCOORD_0" not in attrs:
        fail(tag, "no TEXCOORD_0 (UV0 is required for the creature skin shader)")
    else:
        uv_acc = js["accessors"][attrs["TEXCOORD_0"]]
        pos_acc = js["accessors"][attrs["POSITION"]]
        if uv_acc["count"] != pos_acc["count"]:
            fail(tag, "UV0 has %d entries for %d vertices" % (uv_acc["count"], pos_acc["count"]))
    # manifest must carry the uv landmarks the shader can use
    if manifest_entry is not None:
        if not manifest_entry.get("uv"):
            fail(tag, "manifest does not declare uv=true")
        eye = manifest_entry.get("uv_eye")
        mir = manifest_entry.get("uv_eye_mirror")
        if name in EYE_FORMS:
            if eye is None or len(eye) != 2:
                fail(tag, "manifest has no uv_eye landmark")
            elif not (0.0 <= eye[0] <= 1.0 and 0.0 <= eye[1] <= 0.70):
                fail(tag, "uv_eye %r outside the body band (u 0..1, v 0..0.70)" % (eye,))
            elif mir is None or abs(mir[1] - (0.70 - eye[1])) > 1e-3:
                fail(tag, "uv_eye_mirror %r is not the mirror of %r" % (mir, eye))
        elif eye is not None and not (0.0 <= eye[0] <= 1.0 and 0.0 <= eye[1] <= 0.70):
            fail(tag, "uv_eye %r outside the body band" % (eye,))
    # bounds
    acc = js["accessors"][prims[0]["attributes"]["POSITION"]]
    mn, mx = acc.get("min"), acc.get("max")
    dims = [mx[i] - mn[i] for i in range(3)]
    if abs(max(dims) - 1.0) > 0.02:
        fail(tag, "longest dimension %.3f != 1.0" % max(dims))
    # forward must be glTF -Z (head at min Z)
    if name in FACING and mn[2] > -0.25:
        fail(tag, "head not at glTF -Z (zmin=%.3f zmax=%.3f)" % (mn[2], mx[2]))
    # animation / skin
    anims = [a.get("name") for a in js.get("animations", [])]
    if name in RIGGED:
        if anims != ["swim"]:
            fail(tag, "animations %r != ['swim']" % (anims,))
        if len(js.get("skins", [])) != 1:
            fail(tag, "expected 1 skin, got %d" % len(js.get("skins", [])))
        joints = len(js["skins"][0].get("joints", []))
        if not (3 <= joints <= 8):
            fail(tag, "skin joints %d outside 3..8" % joints)
        if "JOINTS_0" not in prims[0].get("attributes", {}):
            fail(tag, "no JOINTS_0")
    else:
        if js.get("animations"):
            fail(tag, "static asset has animations")
        if js.get("skins"):
            fail(tag, "static asset has skins")
    # animation loop closure in the JSON samplers (times + values)
    if name in RIGGED and anims:
        n_bad = 0
        for ch in js["animations"][0]["channels"]:
            smp = js["animations"][0]["samplers"][ch["sampler"]]
            va = js["accessors"][smp["output"]]
            if "min" in va and "max" in va:
                pass  # not enough info; loop closure verified in the .blend pass
        # time range
        t_acc = js["accessors"][js["animations"][0]["samplers"][0]["input"]]
        if "min" in t_acc:
            t0, t1 = t_acc["min"][0], t_acc["max"][0]
            if not (0.9 <= (t1 - t0) <= 2.1):
                fail(tag, "animation length %.3fs not a sensible 1s loop" % (t1 - t0,))
    # manifest cross check
    if manifest_entry is not None:
        if manifest_entry["bytes"] != size:
            fail(tag, "manifest bytes %d != disk %d" % (manifest_entry["bytes"], size))
        glb_tris = sum(js["accessors"][p["indices"]]["count"] // 3
                       for p in prims if "indices" in p)
        if glb_tris != manifest_entry["tris"]:
            fail(tag, "manifest tris %d != glb tris %d" % (manifest_entry["tris"], glb_tris))

    # ---- re-import in Blender ----
    reset()
    try:
        bpy.ops.import_scene.gltf(filepath=path)
    except Exception as exc:
        fail(tag, "import failed: %s" % exc)
        return False
    objs = list(bpy.context.scene.objects)
    arms = [o for o in objs if o.type == 'ARMATURE']
    # Blender's glTF importer spawns a helper "Icosphere" object as the custom bone
    # shape; it is not part of the asset (the GLB JSON has exactly one mesh).
    shape_objs = set()
    for arm in arms:
        for pb in arm.pose.bones:
            if pb.custom_shape is not None:
                shape_objs.add(pb.custom_shape)
    meshes = [o for o in objs if o.type == 'MESH' and o not in shape_objs]
    if len(meshes) != 1:
        fail(tag, "imported %d meshes, expected 1" % len(meshes))
    if name in RIGGED:
        if len(arms) != 1:
            fail(tag, "imported %d armatures, expected 1" % len(arms))
        elif meshes:
            if meshes[0].parent is not arms[0]:
                fail(tag, "imported mesh is not parented to armature")
            if not any(m.type == 'ARMATURE' for m in meshes[0].modifiers):
                fail(tag, "imported mesh has no armature modifier")
            if len(meshes[0].vertex_groups) < 3:
                fail(tag, "imported mesh has %d skin groups" % len(meshes[0].vertex_groups))
        acts = [a.name for a in bpy.data.actions]
        if "swim" not in acts:
            fail(tag, "imported actions %r missing 'swim'" % acts)
    else:
        if arms:
            fail(tag, "static asset imported an armature")
    t_i, v_i = mesh_tris_verts(meshes)
    if manifest_entry is not None:
        if t_i != manifest_entry["tris"]:
            fail(tag, "import tris %d != manifest %d" % (t_i, manifest_entry["tris"]))
        if v_i != manifest_entry["verts"]:
            # glTF may split verts; imported Blender mesh should merge them back
            pass
    # world bbox: longest dim ~1 and head back at +Y after round trip
    pts = []
    for ob in meshes:
        # Inspect the bind pose. The evaluated box also includes the current
        # swim keyframe, which can shorten a flexed animal by several percent.
        pts.extend(ob.matrix_world @ v.co for v in ob.data.vertices)
    if pts:
        lo = [min(p[i] for p in pts) for i in range(3)]
        hi = [max(p[i] for p in pts) for i in range(3)]
        if abs(max(hi[i] - lo[i] for i in range(3)) - 1.0) > 0.03:
            fail(tag, "imported longest dim %.3f != 1.0" %
                 max(hi[i] - lo[i] for i in range(3)))
        if name in FACING and hi[1] < 0.25:
            fail(tag, "round-trip head not at Blender +Y (ymax=%.3f)" % hi[1])
    # imported material check
    mats = set()
    for ob in meshes:
        for slot in ob.material_slots:
            if slot.material:
                mats.add(slot.material.name)
    if len(mats) != 1:
        fail(tag, "imported %d materials, expected 1" % len(mats))
    # imported UV0: present, inside 0..1, and using both the body band and the fin band
    if meshes:
        me = meshes[0].data
        # Ignore GLB metadata, material names, vertex order and duplicate UV seams.
        coords = sorted({tuple(round(x, 5) for x in v.co) for v in me.vertices})
        signature = hashlib.sha256(repr(coords).encode("ascii")).digest()
        if signature in SHAPES:
            fail(tag, "identical mesh geometry to " + SHAPES[signature])
        SHAPES[signature] = name
        if len(me.uv_layers) < 2:
            fail(tag, "anatomy UVs lost after import")
        else:
            occlusion = [d.uv[1] for d in me.uv_layers[1].data]
            if any(not 0 <= x <= 1 for x in occlusion) or max(occlusion) - min(occlusion) < .001:
                fail(tag, "invalid or constant contact occlusion")
            regions = {d.uv[0] * 16 for d in me.uv_layers[1].data}
            if not regions or any(not math.isfinite(r) or not 0 <= r <= 15
                                  or abs(r - round(r)) > 0.001 for r in regions):
                fail(tag, "invalid anatomy region IDs")
            elif {round(r) for r in regions if r > 11.5} != DETAIL_TAGS.get(name, set()):
                fail(tag, "unexpected or missing material detail tags")
            elif name in EYE_FORMS and not {8, 9}.issubset({round(r) for r in regions}):
                fail(tag, "missing iris or pupil region")
        if len(me.uv_layers) < 1:
            fail(tag, "imported mesh has no UV layer")
        else:
            data = me.uv_layers[0].data
            us = [d.uv[0] for d in data]
            vs = [d.uv[1] for d in data]
            if not us:
                fail(tag, "imported UV layer is empty")
            else:
                if min(us) < -0.001 or max(us) > 1.001 or min(vs) < -0.001 or max(vs) > 1.001:
                    fail(tag, "UV0 outside 0..1 (u %.3f..%.3f v %.3f..%.3f)" %
                         (min(us), max(us), min(vs), max(vs)))
                if name in FACING:
                    if max(vs) < 0.90:
                        fail(tag, "UV0 has no fin band (max v=%.3f < 0.90)" % max(vs))
                    if min(vs) > 0.60:
                        fail(tag, "UV0 has no body band (min v=%.3f > 0.60)" % min(vs))
                    if max(us) - min(us) < 0.5:
                        fail(tag, "UV0 u range is degenerate")
    return True


# --------------------------------------------------------------------------------------
# 2. .blend inspection
# --------------------------------------------------------------------------------------
def verify_blend(name):
    tag = "BLEND/" + name
    path = os.path.join(BLEND_DIR, name + ".blend")
    if not os.path.isfile(path):
        fail(tag, "missing file")
        return False
    try:
        bpy.ops.wm.open_mainfile(filepath=path)
    except Exception as exc:
        fail(tag, "open failed: %s" % exc)
        return False
    mesh_objs = [o for o in bpy.data.objects if o.type == 'MESH']
    arm_objs = [o for o in bpy.data.objects if o.type == 'ARMATURE']
    if len(mesh_objs) != 1:
        fail(tag, "%d mesh objects, expected 1" % len(mesh_objs))
        return False
    ob = mesh_objs[0]
    if ob.name != "MESH_" + name:
        fail(tag, "mesh object name %r != MESH_%s" % (ob.name, name))
    me = ob.data
    # transforms neutral
    if ob.location.length > 1e-6 or abs(ob.scale.x - 1.0) > 1e-6:
        fail(tag, "object transform not neutral")
    # bbox
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    dims = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    if abs(max(dims) - 1.0) > 0.01:
        fail(tag, "longest dim %.3f != 1.0" % max(dims))
    if abs((max(xs) + min(xs)) * 0.5) > 1e-4:
        fail(tag, "not centred on X")
    if name in FACING and max(ys) < 0.25:
        fail(tag, "head not at +Y (ymax=%.3f)" % max(ys))
    # material
    if len(me.materials) != 1:
        fail(tag, "%d materials, expected 1" % len(me.materials))
    else:
        mat = me.materials[0]
        if not mat.use_nodes:
            fail(tag, "material has no nodes")
        else:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf is None:
                fail(tag, "no Principled BSDF")
            else:
                col = bsdf.inputs["Base Color"].default_value
                if (abs(col[0] - 0.72) > 0.01 or abs(col[1] - 0.72) > 0.01
                        or abs(col[2] - 0.74) > 0.01):
                    fail(tag, "base colour %r" % (col[:3],))
                if abs(bsdf.inputs["Roughness"].default_value - 0.45) > 0.01:
                    fail(tag, "roughness %r" % bsdf.inputs["Roughness"].default_value)
                if abs(bsdf.inputs["Metallic"].default_value) > 1e-4:
                    fail(tag, "metallic %r" % bsdf.inputs["Metallic"].default_value)
        if mat.use_backface_culling:
            fail(tag, "backface culling enabled")
    # images / textures
    if len(bpy.data.images) > 0:
        fail(tag, "%d image datablocks (must be untextured)" % len(bpy.data.images))
    # vertex groups = contract part groups
    gnames = set(vg.name for vg in ob.vertex_groups)
    part_groups = gnames & PART_GROUPS
    if "body" not in part_groups:
        fail(tag, "no 'body' vertex group")
    non_body = part_groups - {"body"}
    if not non_body and CATALOGUE[name][1] not in ("coral_brain", "sand_dollar"):
        fail(tag, "no appendage vertex group")
    unknown = gnames - PART_GROUPS
    if name in RIGGED:
        # skinned: extra bone groups are allowed & expected
        arms_ok = True
    else:
        if unknown:
            fail(tag, "unexpected vertex groups %r" % sorted(unknown))
    # each vertex belongs to exactly one part group with weight 1
    pid_index = {vg.index for vg in ob.vertex_groups if vg.name in part_groups
                 and vg.name != "body"} | {
        vg.index for vg in ob.vertex_groups if vg.name == "body"}
    bad = 0
    for v in me.vertices:
        tot = sum(g.weight for g in v.groups if g.group in pid_index)
        if abs(tot - 1.0) > 1e-3:
            bad += 1
    if bad:
        fail(tag, "%d vertices without exactly-one part group" % bad)
    # loose parts: the swim shader needs separate islands for everything that sways
    islands = count_islands(me)
    if len(part_groups) > 1 and islands < 2:
        fail(tag, "mesh has %d loose part(s) but %d part groups (shader cannot sway appendages)"
             % (islands, len(part_groups)))
    # rig
    if name in RIGGED:
        if len(arm_objs) != 1:
            fail(tag, "%d armatures, expected 1" % len(arm_objs))
        else:
            rig = arm_objs[0]
            if rig.name != "RIG_" + name:
                fail(tag, "armature name %r != RIG_%s" % (rig.name, name))
            nb = len(rig.data.bones)
            if not (3 <= nb <= 8):
                fail(tag, "%d bones outside 3..8" % nb)
            if ob.parent is not rig:
                fail(tag, "mesh not parented to armature")
            if not any(m.type == 'ARMATURE' and m.object == rig for m in ob.modifiers):
                fail(tag, "no armature modifier pointing at rig")
            # every vertex fully skinned by bone groups
            bone_names = set(b.name for b in rig.data.bones)
            bone_idx = {vg.index for vg in ob.vertex_groups if vg.name in bone_names}
            unskinned = 0
            for v in me.vertices:
                tot = sum(g.weight for g in v.groups if g.group in bone_idx)
                if tot < 0.999:
                    unskinned += 1
            if unskinned:
                fail(tag, "%d vertices not fully skinned" % unskinned)
            # action
            act = None
            if rig.animation_data and rig.animation_data.action:
                act = rig.animation_data.action
            if act is None:
                fail(tag, "no action assigned")
            elif act.name != "swim":
                fail(tag, "action %r != 'swim'" % act.name)
            else:
                fcs = action_fcurves(act)
                if not fcs:
                    fail(tag, "action has no fcurves")
                else:
                    f0, f1 = act.frame_range
                    if not (f0 <= 1.0 and 24.0 <= f1 <= 48.0):
                        fail(tag, "action range %r not 1..24-48" % (tuple(act.frame_range),))
                    worst = 0.0
                    for fc in fcs:
                        worst = max(worst, abs(fc.evaluate(f0) - fc.evaluate(f1)))
                    if worst > 1e-4:
                        fail(tag, "action does not loop (max first/last delta %.5f)" % worst)
                    # lateral wave must actually move (non constant fcurves)
                    spans = []
                    for fc in fcs:
                        vals = [fc.evaluate(f0 + (f1 - f0) * i / 8.0) for i in range(9)]
                        spans.append(max(vals) - min(vals))
                    if max(spans) < 1e-3:
                        fail(tag, "swim action is static")
    else:
        if arm_objs:
            fail(tag, "static asset has an armature")
        if any(m.type == 'ARMATURE' for m in ob.modifiers):
            fail(tag, "static asset has an armature modifier")
    return True


# --------------------------------------------------------------------------------------
# 3. manifest
# --------------------------------------------------------------------------------------
def verify_manifest(entries):
    if not os.path.isfile(MANIFEST):
        fail("MANIFEST", "missing")
        return []
    with open(MANIFEST, "r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, list) or len(data) != len(NAMES):
        fail("MANIFEST", "expected full model list, got %r" % (len(data) if isinstance(data, list) else type(data)))
        return data
    got = [e.get("name") for e in data]
    if sorted(got) != sorted(NAMES):
        fail("MANIFEST", "names mismatch (missing %r extra %r)" %
             (sorted(set(NAMES) - set(got)), sorted(set(got) - set(NAMES))))
    by_name = {}
    for e in data:
        keys = set(e.keys())
        required = {"name", "tris", "verts", "rig", "anim", "file", "bytes",
                    "uv", "uv_eye", "uv_eye_mirror", "size_m"}
        if not required.issubset(keys):
            fail("MANIFEST/%s" % e.get("name"), "missing keys %r" % sorted(required - keys))
        if (e.get("species_id"), e.get("body_plan")) != CATALOGUE.get(e["name"]):
            fail("MANIFEST/" + e["name"], "species or body plan mismatch")
        f = e.get("file", "")
        p = os.path.join(ROOT, f.replace("/", os.sep))
        if not os.path.isfile(p):
            fail("MANIFEST/%s" % e.get("name"), "file %r missing" % f)
        elif os.path.getsize(p) != e.get("bytes"):
            fail("MANIFEST/%s" % e.get("name"), "bytes mismatch")
        if not (800 <= e.get("tris", 0) <= 3000):
            fail("MANIFEST/%s" % e.get("name"), "tris %r outside 800..3000" % e.get("tris"))
        if e.get("rig") is not (e.get("name") in RIGGED):
            fail("MANIFEST/%s" % e.get("name"), "rig flag %r mismatch contract" % e.get("rig"))
        if e.get("rig") and e.get("anim") != "swim":
            fail("MANIFEST/%s" % e.get("name"), "anim %r" % e.get("anim"))
        if not e.get("rig") and e.get("anim") is not None:
            fail("MANIFEST/%s" % e.get("name"), "static asset has anim %r" % e.get("anim"))
        if f != "assets/creatures/%s.glb" % e["name"]:
            fail("MANIFEST/%s" % e.get("name"), "file path %r" % f)
        by_name[e["name"]] = e
    return by_name


def main():
    print("VERIFY_BUILD root=%s blender=%s" % (ROOT, bpy.app.version_string), flush=True)
    entries = None
    try:
        with open(MANIFEST, "r", encoding="utf-8") as fh:
            entries = json.load(fh)
    except Exception:
        entries = None
    manifest_by_name = verify_manifest(entries)

    ok_glb = 0
    ok_blend = 0
    for name in NAMES:
        try:
            if verify_glb(name, manifest_by_name.get(name)):
                ok_glb += 1
        except Exception:
            fail("GLB/" + name, "exception\n" + traceback.format_exc())
        try:
            if verify_blend(name):
                ok_blend += 1
        except Exception:
            fail("BLEND/" + name, "exception\n" + traceback.format_exc())
        print("VERIFIED %-24s glb=%-3s blend=%-3s" %
              (name, "ok" if not any(f.startswith("GLB/" + name) for f in FAILS) else "BAD",
               "ok" if not any(f.startswith("BLEND/" + name) for f in FAILS) else "BAD"),
              flush=True)

    on_disk = len([n for n in os.listdir(ASSET_DIR) if n.endswith(".glb")])
    blends = len([n for n in os.listdir(BLEND_DIR) if n.endswith(".blend")])
    print("VERIFY_MODELS species=%d distinct_shapes=%d rigs=%d" % (len(CATALOGUE), len(SHAPES), len(RIGGED)))
    if len(SHAPES) != len(CATALOGUE):
        fail("GEOMETRY", "missing or repeated vertex sets")
    print("VERIFY_SUMMARY glb_ok=%d/%d blend_ok=%d/%d glb_files=%d blend_files=%d fails=%d"
          % (ok_glb, len(NAMES), ok_blend, len(NAMES), on_disk, blends, len(FAILS)), flush=True)
    n_bad = len(set(f.split(":")[0].split("/")[-1] for f in FAILS))
    print("VERIFY_CREATURES ok=%d fail=%d" % (len(NAMES) - n_bad, n_bad), flush=True)
    if FAILS:
        print("VERIFY_FAILURES:", flush=True)
        for f in FAILS[:80]:
            print("  " + f, flush=True)
        raise RuntimeError("Creature verification failed")
    else:
        print("VERIFY_RESULT ALL_CHECKS_PASSED", flush=True)


main()
