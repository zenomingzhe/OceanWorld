# ASSET CONTRACT — Blender → Godot

Each marine or coastal animal owns one GLB and one Blender source. Match the species JSON
`base_mesh` to the filename in [the catalogue](SPECIES_MANIFEST.md) and the
`name` in `assets/creatures/manifest.json`. The optional `body_plan` selects a
base form in section 1 for shared movement, rig and validation rules. When
omitted, the model itself defines the base form. Species-specific builders are registered in
`blender/export_scripts/build_creatures.py`. The atlas builder maps measurements
and species traits to geometry. Additional modules cover the focal animals,
including the three portrait modules for jellyfish, seahorses and cephalopods.
The 12 botanical entries use runtime geometry in `scripts/world/island_flora.gd`,
shared by the landscape, the rotating preview and the guide illustrations.

Conventions
-----------
* Units: 1 Blender unit = 1 metre in Godot.
* Model creatures facing **+Y** with **+Z up** in Blender. Export with
  `export_yup=True` and `export_apply=False` to preserve skinning. The imported
  creature faces **-Z** with **+Y up** in Godot.
* The body occupies Blender UV0 V = 0…0.70. Account for glTF's V flip in
  `shaders/creature_motion.gdshaderinc`. Keep the second UV set (`Anatomy`)
  when joining parts. Godot reads baked ambient visibility from UV2.y. Decode the region as `round(UV2.x * 16)` in Godot.
  Values 0, 1–6, 7, 8, 9, 10 and 11 mark body, fins, limbs, iris, pupil,
  shell and raised details respectively. The [deep-sea set](DEEP_SEA.md)
  also uses 12 for accent colour, 13 for the secondary colour, 14 for
  luminous markings and 15 for the barreleye's head shield.
* Origin at the body pivot / centroid, creature centred on the origin in X.
* Triangle budget per base mesh: **800 – 3000 tris**. Hard ceiling 4000.
* All meshes must be a single joined mesh object named `MESH_<name>` (except skinned forms where the
  mesh keeps the name `MESH_<name>` and is parented to armature `RIG_<name>`).
* Materials: one Principled BSDF per mesh, base colour mid-grey `(0.72, 0.72, 0.74)`, roughness 0.45,
  metallic 0.0, no textures. Godot sets the palette on the species material. School instances
  use `INSTANCE_CUSTOM` for subtle hue, scale, speed and phase variation.
* Fins / limbs / tentacles must be **separate loose parts** (not merged into the body) so the
  swim vertex shader can identify them, but joined into one mesh object.
  Name vertex groups `body`, `fin_dorsal`, `fin_caudal`, `fin_pectoral_l/r`, `fin_pelvic`,
  `fin_anal`, `tentacle_00..N`, `limb_00..N` as appropriate.

Skinned forms (armature required)
---------------------------------
Rigs are required for: every `fish_*`, `shark`, `ray`, `manta_ray`, `whale`, `dolphin`, `pinniped`,
`sea_turtle`, `octopus`, `squid_cuttlefish`, `sea_snake`, `nautilus`, `swordfish`, `sailfish`,
`lionfish`, `hammerhead` and `orca`.
* Armature object `RIG_<name>`, 3–8 bones. Use a spine chain for axial swimmers and paired forelimb chains for turtles, sea lions and manta rays.
* One looping action named `swim` (24–48 frames @ 24fps, first and last key identical).
* Export must include the animation (`export_animations=True`, `export_anim_single_armature=True`).

Non-skinned forms (no armature)
-------------------------------
All invertebrates except the cephalopods are unrigged.
`jellyfish`, `sea_anemone`, `crab`, `hermit_crab`, `shrimp_lobster`, `starfish`, `sea_urchin`, `sea_slug`,
`sea_cucumber`, `brittle_star`, `ctenophore`, `brachiopod`, `sand_dollar`, `coral_*` are unrigged —
their motion is done in the vertex shader.

---

## 1. Creature body plans

| # | name | form | rig | notes |
|---|------|------|-----|-------|
| 01 | `fish_fusiform` | spindle (tuna/sardine/grouper) | yes | high aspect caudal, forked tail |
| 02 | `fish_lateral_compressed` | deep laterally compressed (clownfish/tang) | yes | rounded caudal, tall body |
| 03 | `fish_elongate` | elongate (wrasse/goby/needlefish) | yes | long thin body |
| 04 | `fish_disc` | disc / round (butterflyfish, sunfish) | yes | ultra deep, short length |
| 05 | `fish_eel` | eel / serpentine (moray) | yes | no pectorals, continuous dorsal-anal fin |
| 06 | `fish_box` | box / carapace (boxfish) | yes | boxy hexahedral body, hexagon plates look |
| 07 | `fish_puffer` | puffer (inflatable sphere) | yes | spherical body, small fins |
| 08 | `fish_seahorse` | seahorse / seadragon | yes | vertical posture, snout, curled tail |
| 09 | `shark` | shark | yes | torpedo, dorsal fin, heterocercal tail |
| 10 | `manta_ray` | manta (winged ray) | yes | huge pectoral wings, cephalic fins |
| 11 | `ray` | stingray (disc ray) | yes | flattened disc, whip tail |
| 12 | `whale` | baleen whale | yes | 8–12 m long, flukes, hump/knobs optional |
| 13 | `dolphin` | dolphin / toothed whale | yes | 2–4 m, falcate dorsal, beak |
| 14 | `pinniped` | seal / sea lion | yes | fusiform seal body, fore+hind flippers |
| 15 | `octopus` | octopus | yes | 8 tentacles, large head/mantle |
| 16 | `squid_cuttlefish` | squid / cuttlefish | yes | tapered mantle, 8 arms + 2 long tentacles, fins |
| 17 | `jellyfish` | jellyfish | no | bell + oral arms + ~16 tentacles, semi-transparent source |
| 18 | `sea_anemone` | anemone | no | pedal disc + column + tentacle crown |
| 19 | `crab` | crab | no | carapace + 2 claws + 8 legs |
| 20 | `shrimp_lobster` | shrimp / lobster | no | segmented abdomen + antennae + pereiopods |
| 21 | `starfish` | crown-of-thorns sea star | no | 13 arms, raised spines |
| 22 | `sea_urchin` | sea urchin | no | test sphere + spines |
| 23 | `sea_turtle` | sea turtle | yes | carapace + 4 flippers + head |
| 24 | `sea_slug` | nudibranch | no | elongated body + rhinophores + gills |
| 25 | `sea_cucumber` | sea cucumber | no | elongated leathery body, tube feet |
| 26 | `brittle_star` | brittle star | no | small disc + 5 long thin arms |
| 27 | `nautilus` | nautilus | yes | coiled shell + tentacles |
| 28 | `ctenophore` | comb jelly | no | translucent ovoid + comb rows |
| 29 | `coral_branching` | staghorn coral | no | branching antler colony |
| 30 | `coral_brain` | brain coral | no | dome with meandering grooves |
| 31 | `sea_snake` | sea krait | yes | serpentine, flattened tail |
| 32 | `brachiopod` | lamp shell | no | bivalved shell + pedicle |
| 33 | `sand_dollar` | sand dollar | no | flat disc test, 5-petal pattern |
| 34 | `swordfish` | swordfish | yes | long flat bill and crescent tail |
| 35 | `sailfish` | sailfish | yes | bill and tall dorsal sail |
| 36 | `lionfish` | lionfish | yes | dorsal spines and spreading pectoral fans |
| 37 | `hammerhead` | hammerhead shark | yes | broad cephalofoil with lateral eyes |
| 38 | `orca` | killer whale | yes | blunt head, tall dorsal and flukes |
| 39 | `hermit_crab` | hermit crab | no | coiled shell, eyes and claws |

## 2. Environment → `assets/environment/<name>.glb`

| name | notes |
|------|-------|
| `terrain_reef` | 300×300 m seabed heightfield, depth ~8–25 m, reef mounds, sandy channels |
| `terrain_kelp_forest` | 300×300 m rocky seabed, depth ~18–40 m, boulder fields |
| `terrain_open_sand` | 300×300 m rippled sand plain, depth ~35–70 m, gentle dunes |
| `coral_branching_prop` | cluster of branching coral (can reuse coral_branching geometry, scaled) |
| `coral_fan` | sea fan, planar, for the sway shader |
| `coral_table` | table coral |
| `coral_tube` | tube sponge cluster |
| `kelp` | tall stalk ~12–22 m with blade leaves; **separate vertex groups `stalk`, `blades`** |
| `seagrass` | short 0.4–0.9 m clump |
| `rock_a`,`rock_b`,`rock_c` | 3 sizes of boulders, low poly |
| `mineral_vent` | 5.6 m mineral chimney with UV-marked rim for the trench |
| `shipwreck` | broken wooden hull, ~40 m long, recognisable silhouette |
| `cloud_proxy` | closed box 1×1×1 centred at origin (Godot scales it) — the raymarch shell |

Keep the second UV set for kelp and seagrass. The sway shader uses local
blade coordinates to shade and bend the leaves.

## 3. Output rules

* Export GLB **without** embedded textures; all assets are untextured.
* Every asset must also be saved as a `.blend` under `blender/creatures/` or `blender/environment/`.
* The generator scripts live in `blender/export_scripts/` and must be re-runnable headlessly:
  `blender.exe --background --python blender/export_scripts/build_creatures.py`
* Print a final summary line per asset: `ASSET <name> tris=<n> rig=<yes|no> file=<path> size=<bytes>`.
