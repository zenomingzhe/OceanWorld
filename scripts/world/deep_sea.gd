extends RefCounted
## The 70 m world compresses distant deep-water habitats for observation.
## Natural depth ranges belong to the catalogue, never to this placement table.
const ENCOUNTERS := {
	# Offset from the trench entry in metres. Y is clearance above the bottom.
	"giant_tubeworm": Vector3(-4.3, 0, -3.0),
	"sea_pig": Vector3(1.4, 0, -3.1),
	"pom_anemone": Vector3(-2.4, 0, 2.8),
	"bubblegum_coral": Vector3(5.5, 0, -6),
	"warty_octopus": Vector3(2.3, 0, 4.7),
	"spiny_star": Vector3(-7, 0, -7),
	"pink_urchin": Vector3(0.2, 0, -5.1),
	"barreleye": Vector3(-1.6, 3.5, -4),
	"vampire_squid": Vector3(2.2, 3.9, -5.4),
	"bloodybelly": Vector3(-3.4, 4.9, 2.1),
	"fangtooth": Vector3(6.7, 4, 1.8),
	"pacific_viperfish": Vector3(-5.1, 6.8, -7.1),
	"big_red_jelly": Vector3(0, 6, -9),
	"phantom_jelly": Vector3(12, 13, -10),
	"giant_isopod": Vector3(-5.4, 0, 4.7),
	"pacific_blackdragon": Vector3(7.3, 8.2, 4.1),
}
const ENTRY := Vector3(0, 0, 215)
# Along the trench, around both outer banks and in the cross-channels.
const STATIONS := [
	Vector2(-78,215), Vector2(-48,215), Vector2(-24,215), Vector2(34,215), Vector2(71,215),
	Vector2(224,0), Vector2(230,103), Vector2(320,144), Vector2(728,-221),
	Vector2(-224,-8), Vector2(-750,-112), Vector2(-327,130), Vector2(-425,624),
	Vector2(-250,342), Vector2(281,644), Vector2(215,-271), Vector2(-446,-707),
	Vector2(-207,-173), Vector2(68,-862), Vector2(-761,125), Vector2(688,488),
	Vector2(416,142), Vector2(-401,-130), Vector2(-232,97), Vector2(229,-359),
]
const COPIES := 10


static func placement(id: String, index: int) -> Vector3:
	var offset: Vector3 = ENCOUNTERS[id]
	if index == 0:
		return ENTRY + offset
	# Coprime stride keeps each species distributed across the entire map.
	var slot := ENCOUNTERS.keys().find(id)
	var station: Vector2 = STATIONS[(slot * 2 + (index - 1) * 7) % STATIONS.size()]
	var displacement := Vector2.from_angle(slot * 2.4 + index * 1.73) * (3.0 + (slot % 4) * 2.6)
	# The first five trench outcrops and every fourth offshore station have vents.
	if id == "giant_tubeworm":
		station = STATIONS[index - 1] if index <= 5 else STATIONS[5 + (index - 6) * 4]
	var pos := station + displacement
	return Vector3(pos.x, offset.y, pos.y)


static func cluster_count(id: String) -> int:
	match id:
		"giant_tubeworm": return 16
		"bubblegum_coral": return 4
		"sea_pig", "pink_urchin", "pom_anemone": return 8
		"warty_octopus", "phantom_jelly", "giant_isopod", "pacific_blackdragon": return 1
	return 3
