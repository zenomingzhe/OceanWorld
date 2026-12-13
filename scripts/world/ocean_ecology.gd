extends RefCounted
## Habitat-specific positions in this compressed teaching map. A route is
## the centre of a patrol area, not a point an animal must pass through.
const Banks := preload("res://scripts/world/outer_reefs.gd")
const ROUTES := {
	"leopard_shark": Vector3(-66, 0, 426),
	"blue_shark": Vector3(591, 0, 493),
	"blue_whale": Vector3(-270, 0, 755),
	"humpback_whale": Vector3(-592, 0, -554),
	"sperm_whale": Vector3(708, 0, 349),
	"orca": Vector3(-722, 0, 57),
	"leatherback_turtle": Vector3(630, 0, 220),
	"whale_shark": Vector3(386, 0, -193),
	"california_sea_lion": Vector3(-93, 0, 426),
	"harbor_seal": Vector3(-358, 0, -18),
	"green_sea_turtle": Vector3(358, 0, 0),
	"dugong": Vector3(358, 0, 0),
	"hawksbill_turtle": Vector3(-680, 0, 430),
	"manta_ray": Vector3(100, 0, 28),
	"hammerhead_shark": Vector3(82, 0, -91),
	"blacktip_reef_shark": Vector3(-44, 0, -73),
	"whitetip_reef_shark": Vector3(-41, 0, 45),
	"bottlenose_dolphin": Vector3(45, 0, 100),
}
# Separate patrols, not extra members of the same pod. Keep the two island
# grass beds away from the dry core even at the outer edge of a dugong patrol.
const GRASS_W := Banks.ISLAND_CENTER + Vector3(-118, 0, 7)
const GRASS_E := Banks.ISLAND_CENTER + Vector3(121, 0, -12)
const SPONGES_N := Banks.ISLAND_CENTER + Vector3(-18, 0, -139)
const SPONGES_SW := Banks.CRESCENT_CENTER + Vector3(-25, 0, 39)
const OTHER_PATROLS := {
	"leopard_shark": [Vector3(54, 0, 476), Vector3(25, 0, -340), Vector3(-368, 0, 4)],
	"blue_shark": [Vector3(-604, 0, -92), Vector3(210, 0, -789), Vector3(-315, 0, 579)],
	"blue_whale": [Vector3(-510, 0, -481), Vector3(574, 0, 191)],
	"humpback_whale": [Vector3(-301, 0, 756), Vector3(580, 0, 245)],
	"sperm_whale": [Vector3(-575, 0, -200), Vector3(726, 0, -128)],
	"orca": [Vector3(-78, 0, 772), Vector3(490, 0, -143)],
	"leatherback_turtle": [Vector3(-494, 0, -567), Vector3(289, 0, 731)],
	"whale_shark": [Vector3(622, 0, 406), Vector3(-492, 0, -455)],
	"california_sea_lion": [Vector3(-358, 0, 0), Vector3(-578, 0, 76)],
	"harbor_seal": [Vector3(85, 0, 412), Vector3(-408, 0, -312)],
	"green_sea_turtle": [Vector3(-41, 0, 6), Banks.CRESCENT_CENTER],
	"dugong": [GRASS_W, GRASS_E],
	"hawksbill_turtle": [Vector3(-358, 0, 0), Vector3(42, 0, -18)],
	"manta_ray": [Vector3(-592, 0, 263), Vector3(556, 0, 81)],
	"hammerhead_shark": [Vector3(-577, 0, 590), Vector3(277, 0, 342)],
	"blacktip_reef_shark": [Banks.CRESCENT_CENTER, Vector3(-93, 0, 59)],
	"whitetip_reef_shark": [Vector3(-358, 0, 0), Banks.CRESCENT_CENTER],
	"bottlenose_dolphin": [Vector3(-552, 0, -116), Vector3(458, 0, 362)],
}

# Each colony contains compatible species. XZ is measured from the patch
# centre, Y is the clearance over the local seabed.
const GRASS_FAUNA := {
	"lined_seahorse": Vector3(-2, 1.2, -3), "gulf_pipefish": Vector3(4, 1.4, 5),
	"queen_conch": Vector3(-5, 0, 3), "southern_stingray": Vector3(5, 0, -4),
}
const SPONGE_FAUNA := {
	"giant_barrel_sponge": Vector3(2, 0, 1), "yellow_tube_sponge": Vector3(-3, 0, -4),
	"queen_angelfish": Vector3(-4, 2.4, 3), "french_angelfish": Vector3(3, 2.1, -5),
}
const REEF_FAUNA := {
	"brain_coral": Vector3(-8, 0, -3), "cleaner_shrimp": Vector3(6, 0, -2),
	"staghorn_coral": Vector3(-3, 0, 5), "sea_anemone": Vector3(0, 0, -7),
	"lamp_shell": Vector3(4, 0, 7), "sand_dollar": Vector3(10, 0, 3),
}
const PATCHES := [
	[GRASS_W, GRASS_FAUNA], [GRASS_E, GRASS_FAUNA],
	[SPONGES_N, SPONGE_FAUNA], [SPONGES_SW, SPONGE_FAUNA],
	[Banks.CRESCENT_CENTER + Vector3(19, 0, 9), REEF_FAUNA],
	[Banks.ISLAND_CENTER + Vector3(9, 0, 110), REEF_FAUNA],
	[Vector3(-83, 0, 441), {"garibaldi": Vector3(0, 4, 0), "ochre_sea_star": Vector3(7, 0, 4)}],
	[Vector3(96, 0, 403), {"garibaldi": Vector3(0, 4, 0), "brittle_star": Vector3(-5, 0, 7)}],
	[Vector3(92, 0, -95), {"long_spined_urchin": Vector3.ZERO}],
	[Vector3(-467, 0, 535), {"giant_squid": Vector3(0, 11, 0)}],
	[Vector3(655, 0, -170), {"giant_squid": Vector3(0, 12, 0)}],
]

# Microhabitats for the reef extension. Each seed keeps its own scatter stream
# so extending this list never reshuffles the rest of the map.
const LOCAL_SITES := {
	"garden_eel": [11, Vector3(-85,0,-337), Vector3(-9,0,-372), Vector3(82,0,-372), Vector3(-10,0,-492)],
	"giant_clam": [2, Vector3(57,0,-76), Vector3(-106,0,-5), Vector3(-647,0,433), Vector3(491,0,-661)],
	"banggai_cardinalfish": [5, Vector3(351,1,-12), GRASS_W, GRASS_E, Vector3(483,1,-443)],
	"moorish_idol": [3, Vector3(-32,2,53), Vector3(65,2,-8), Vector3(-647,2,448),
		Vector3(-345,2,42), Vector3(490,2,-453)],
	"yellow_boxfish": [1, Vector3(-81,1,0), Vector3(57,1,-52), Vector3(-643,1,450),
		Vector3(-341,1,18), Vector3(497,1,-657)],
	"weedy_seadragon": [1, Vector3(-77,1,445), Vector3(-22,1,360), Vector3(90,1,400),
		Vector3(-349,1,-17), Vector3(-45,1,536)],
	"japanese_sea_nettle": [3, Vector3(-331,47,491), Vector3(343,47,645),
		Vector3(-477,47,-295), Vector3(187,47,-813)],
}

const SHORE_HEIGHTS := {"coconut_crab": 2.75, "hermit_crab": 1.36, "mudskipper": 0.0}
const BOTTOM := ["flounder", "spanish_dancer", "blue_spotted_stingray", "electric_ray",
	"southern_stingray", "goby", "common_octopus", "blue_ringed_octopus"]
const KELP := ["california_sheephead", "purple_sea_urchin", "ochre_sea_star"]
const COLD_BOUNDARY := Vector2(105, 665)
const OPEN_RADIUS := 880.0

var _open_cells: Array[Vector2] = []
var _cursor := 0


static func polar(p: Vector2) -> bool:
	return p.y > COLD_BOUNDARY.y and p.x < COLD_BOUNDARY.x


static func open_water(p: Vector2) -> bool:
	if p.length() > OPEN_RADIUS or polar(p) or (absf(p.x) < 266 and absf(p.y) < 680):
		return false
	for bank: Dictionary in Banks.HABITATS:
		var c: Vector3 = bank.center
		if p.distance_to(Vector2(c.x, c.z)) < float(bank.radius) + 84.0:
			return false
	return true


func _init() -> void:
	# Cover open corridors first, then reuse them at different depths. Avoid
	# changing the global RNG when other parts of the scene are regenerated.
	for x in range(-5, 6):
		for z in range(-5, 6):
			var p := Vector2(x, z) * 165.0
			if open_water(p):
				_open_cells.append(p)
	var rng := RandomNumberGenerator.new()
	rng.seed = 72536
	for i in range(_open_cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := _open_cells[i]
		_open_cells[i] = _open_cells[j]
		_open_cells[j] = temp


func offshore(id: String, index: int, total: int, rng: RandomNumberGenerator) -> Vector3:
	if id == "antarctic_krill":
		var x := lerpf(-515.0, 57.0, (float(index) + 0.5) / total)
		return Vector3(x, -rng.randf_range(9, 34), 700.0 + (index % 2) * 67.0)
	var point := _open_cells[_cursor % _open_cells.size()]
	_cursor += 1
	var jitter := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(10.0, 62.0)
	if open_water(point + jitter):
		point += jitter
	return Vector3(point.x, 0, point.y)


static func shore(id: String, index: int, total: int, terrain: TerrainBuilder) -> Vector3:
	var bearing := TAU * (float(index) + 0.34) / total
	if id == "mudskipper":
		# Sheltered intertidal flat on either side of the southern landing.
		bearing = [1.43, 1.71, 0.18, 3.03][index % 4]
	var axis := Vector3(cos(bearing), 0, sin(bearing))
	var inner := 10.0
	var outer := 126.0
	for step in 12:
		var r := (inner + outer) * 0.5
		var p := Banks.ISLAND_CENTER + axis * r
		if terrain.ground_height_at(p.x, p.z) > float(SHORE_HEIGHTS[id]):
			inner = r
		else:
			outer = r
	return Banks.ISLAND_CENTER + axis * inner
