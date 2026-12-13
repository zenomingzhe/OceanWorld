extends RefCounted
## Offshore heightfields have a smaller footprint than the imported mainland.
## Their perimeter descends to the abyssal plain without a separate skirt.

const Island := preload("res://scripts/world/lighthouse_island.gd")
const ISLAND_CENTER := Vector3(480, 0, -555)
const CRESCENT_CENTER := Vector3(-680, 0, 430)
const SIDE := 129
const WIDTH := 210.0
# Relative to each entry point facing -Z. One group of each native species
# lives within reach of the diver. Other groups spread over the whole bank.
const SIGHTINGS := {
	"lined_seahorse": Vector3(-1.8, 1.6, -4.2),
	"gulf_pipefish": Vector3(2.6, 1.7, -5.8),
	"southern_stingray": Vector3(0.3, 1.0, -8.7),
	"queen_conch": Vector3(0.9, 0, -4.4),
	"garibaldi": Vector3(1.9, 2.6, -6.6),
	"california_sheephead": Vector3(-2.4, 3.5, -8.3),
	"ochre_sea_star": Vector3(-1.1, 0, -4.0),
	"purple_sea_urchin": Vector3(1.5, 0, -3.3),
	"giant_barrel_sponge": Vector3(-2.0, 0, -6.1),
	"yellow_tube_sponge": Vector3(1.9, 0, -4.2),
	"queen_angelfish": Vector3(-1.6, 2.9, -6.3),
	"french_angelfish": Vector3(2.6, 2.6, -5.0),
}
# XZ is relative to the tile. Y is clearance over the seabed.
const SHOALS := {
	"lighthouse_island": {
		"blue_green_chromis": Vector3(-12, 1.8, 90),
		"yellow_tang": Vector3(28, 2.5, 109),
		"blue_tang": Vector3(-119, 2.5, 24),
		"copperband_butterflyfish": Vector3(122, 2.4, 19),
		"clownfish": Vector3(14, 1.8, -108),
	},
	"crescent_reef": {
		"blue_green_chromis": Vector3(1, 2.9, -6),
		"blue_tang": Vector3(-4, 2.6, -9),
		"yellow_tang": Vector3(8, 2.2, -14),
		"emperor_angelfish": Vector3(-22, 2.1, -7),
		"clownfish": Vector3(23, 1.8, 2),
	},
}
const LANDFALL := {
	"lighthouse_island": Island.LANDING,
	"caldera_isle": Vector3(0,0,39),
	"tidal_isle": Vector3(21,0,27),
	"sunring_atoll": Vector3(-12,0,37),
}
const HABITATS := [
	{"id":"caldera_isle", "center": Vector3(-682,0,-350), "radius": 93.,
		"depth": Vector2(2.,19.), "substrate":{"is_island":true,"coast":1,"sand_color":Color("#64574e"),"rock_amount":.73}},
	{"id":"tidal_isle", "center": Vector3(717,0,45), "radius": 93.,
		"depth": Vector2(2.,14.), "substrate":{"is_island":true,"coast":2,"sand_color":Color("#92784c"),"algae_amount":.56}},
	{"id":"sunring_atoll", "center": Vector3(443,0,578), "radius": 93.,
		"depth": Vector2(2.,15.), "substrate":{"is_island":true,"coast":3,"sand_color":Color("#ecd8ac"),"rock_amount":.09}},
	{"id": "seagrass_meadow", "center": Vector3(358, 0, 0), "radius": 73.0,
		"depth": Vector2(3.5, 8.0), "substrate": {"sand_color": Color("#ded3a1"),
			"sand_dark": Color("#8e925d"), "algae_amount": 0.52, "rock_amount": 0.08}},
	{"id": "rocky_reef", "center": Vector3(-358, 0, 0), "radius": 73.0,
		"depth": Vector2(8, 16), "substrate": {"sand_color": Color("#918473"),
			"rock_color": Color("#474859"), "algae_color": Color("#93584b"), "rock_amount": 0.82}},
	{"id": "sponge_garden", "center": Vector3(-358, 0, 260), "radius": 73.0,
		"depth": Vector2(15, 24), "substrate": {"sand_color": Color("#c99e91"),
			"rock_color": Color("#805968"), "algae_color": Color("#904a62"), "rock_amount": 0.51}},
	{"id": "lighthouse_island", "center": ISLAND_CENTER, "radius": 169.0,
		"depth": Vector2(2, 10), "substrate": {"sand_color": Color("#f6dca2"),
			"sand_dark": Color("#b3986b"), "rock_amount": 0.09, "is_island": true}},
	{"id": "crescent_reef", "center": CRESCENT_CENTER, "radius": 82.0,
		"depth": Vector2(6, 13), "substrate": {"sand_color": Color("#f3d7ae"),
			"algae_color": Color("#477665"), "rock_amount": 0.36}},
]


static func height(id: String, x: float, z: float) -> float:
	var ridge := sin(x * 0.21 + sin(z * 0.13))
	var swell := cos(z * 0.15 + sin(x * 0.09))
	var r := Vector2(x,z).length()
	var angle := atan2(z,x)
	match id:
		"caldera_isle":
			var cone := 15.2 - r*.368 + 1.08*ridge + .83*swell
			var rim := 8.9*exp(-pow((r-18.3-ridge*1.4)/7.8,2)) * (.86+.14*sin(angle*7))
			var crater := 20.7*exp(-r*r/112.)
			var ribs := (sin(13.*angle+ridge)+sin(23.*angle+swell))*.58*smoothstep(6.,18.,r)
			var shore := cone + rim - crater + ribs
			if r >= 32.0:
				return shore

			# The high north wall is intact. A saddle on the south face lets
			# a player climb from the landing to the lake on the same mesh.
			var fold := r + 1.45 * ridge + 0.55 * swell + 1.08 * sin(4.0 * angle + swell)
			var wall := smoothstep(7.5, 17.8, fold) * (1.0 - smoothstep(17.8, 32.0, fold))
			var uplift := 13.2 - 5.7 * sin(angle + 0.29) + 2.65 * sin(4.0 * angle - 0.15) + 1.75 * ribs
			var massif := shore + uplift * wall * smoothstep(6.5, 10.0, r)
			var climb := 2.5 + 0.54 * (32.5 - z)
			var descent := 0.82 * (z - 6.4)
			var saddle := 0.5 * (climb + descent - sqrt(pow(climb - descent, 2) + 1.7))
			var trail := x + 1.3 * sin(z * 0.28) + 0.32 * ridge
			var breach := (1.0 - smoothstep(3.1, 15.5, absf(trail))) * smoothstep(0.0, 4.1, z)
			var summit := lerpf(massif, saddle + 0.18 * ridge + 0.12 * swell, breach)
			return lerpf(summit, shore, smoothstep(28.0, 32.0, r))
		"tidal_isle":
			var shoal := 3.46-.089*r + .43*ridge + .34*swell
			var estuary := x-5.5*sin(z*.186)
			var fork := z+.54*x-6.*cos(x*.13)
			return shoal - 5.2*exp(-estuary*estuary/23.) - 3.3*exp(-fork*fork/28.)
		"sunring_atoll":
			var crest := r-33.6-2.7*ridge-1.6*cos(5.*angle)
			var inlet := smoothstep(.18,.48,absf(angle))
			return -6.7+.54*swell+.32*ridge+10.5*exp(-crest*crest/117.)*inlet
		"crescent_reef":
			var rim := Vector2(x, z - 9.0).length() - 25.0 + ridge * 1.6
			var arc := exp(-rim * rim / 43.0) * (1.0 - smoothstep(5.0, 32.0, z))
			return -14.3 + 7.6 * arc + 0.84 * ridge + 0.46 * swell
		"seagrass_meadow":
			# Shallow parallel sand waves with a sinuous channel.
			var channel := x + 6.0 * sin(z * 0.12)
			return -8.8 + 0.72 * ridge + 0.39 * swell - 1.4 * exp(-channel * channel * 0.024)
		"rocky_reef":
			# The eroded shelves run diagonally across the reef.
			var fold := sin(x * 0.30 - z * 0.13 + 0.65 * swell)
			return -17.6 + 3.1 * tanh(2.4 * fold) + 1.4 * ridge + 0.54 * sin(z * 0.61 + x)
		"sponge_garden":
			var basin := sqrt(x*x + z*z) + 2.6 * ridge
			return -25.6 + 1.6 * cos(basin * 0.27) + 1.1 * swell + 0.53 * ridge
	return -70.0


static func build(id: String, floor_y: float, tile_scale: float) -> ArrayMesh:
	if id == "lighthouse_island":
		return Island.build(floor_y, tile_scale)
	var vertices := PackedVector3Array()
	var step := WIDTH / (SIDE - 1)
	for row in SIDE:
		for col in SIDE:
			var x := col * step - WIDTH * 0.5
			var z := row * step - WIDTH * 0.5
			var radius := Vector2(x, z).length()
			var indent := 4.0 * sin(x * 0.11) + 3.0 * sin(z * 0.08)
			var t := smoothstep(46.0 + indent, WIDTH * 0.5, radius)
			var ribs := 2.6 * sin(x * 0.13 + cos(z * 0.21)) + 1.6 * cos(radius * 0.29)
			var y := lerpf(height(id, x, z), floor_y - 0.08, t) + ribs * 4.0 * t * (1.0 - t)
			vertices.append(Vector3(x, y, z))
	return preload("res://scripts/world/shelf_terrain.gd").grid(vertices, SIDE)
