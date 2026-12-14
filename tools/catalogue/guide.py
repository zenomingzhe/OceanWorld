"""Build a standalone, local field guide from the game's 3D renders and JSON."""
from base64 import b64encode
import json
from pathlib import Path
import re
from struct import unpack

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).parent
GROUPS = dict(osteichthyes="硬骨鱼", chondrichthyes="软骨鱼", mammalia="哺乳动物",
              reptilia="爬行动物", cephalopoda="头足类", cnidaria="刺胞动物",
              crustacea="甲壳动物", echinodermata="棘皮动物", other_invertebrata="其他无脊椎动物",
              coastal_flora="海岸植物")
ACTIVITY = dict(diurnal="白天", cathemeral="昼夜", nocturnal="夜间", crepuscular="晨昏")
PLACES = dict(coral_reef="珊瑚礁", seagrass_meadow="海草床", rocky_reef="岩礁", deep_sea="深海",
              open_ocean="开阔大洋", kelp_forest="海藻林", sandy_flat="沙地", sponge_garden="海绵花园",
              shallow_lagoon="浅潟湖", polar="极地", estuary="河口", intertidal="潮间带",
              coastal_land="海岸陆地", lighthouse_island="灯塔岛", tidal_isle="红树潮汐岛", caldera_isle="玄岩火山岛", sunring_atoll="日环礁")
FEATURED = ("clownfish", "green_sea_turtle", "manta_ray", "blue_ringed_octopus", "red_mangrove",
            "hammerhead_shark", "moon_jelly", "bottlenose_dolphin", "sea_pig", "hippocampus_bargibanti",
            "hermit_crab", "coconut_crab", "ochre_sea_star", "crown_of_thorns", "pom_anemone",
            "giant_tubeworm", "humpback_whale", "orca", "leafy_seadragon", "nautilus")


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def encoded(path):
    return b64encode(path.read_bytes()).decode("ascii")


def field_card(item, atlas):
    plant = "form" in item and "height" in item and "group" not in item
    if plant:
        item = dict(item, group="coastal_flora", features=[item["feature"]], fun_facts=[item["fact"]])
    point = atlas.index(item["id"])
    source = item.get("source_url", "")
    if source and not source.startswith("https://"):
        raise ValueError("Only HTTPS sources are supported")
    size, depth = "", ""
    if plant:
        size = f'{item["height"]:g} m'
    else:
        a, b = item["size_cm"]
        size = f"{b:g} cm" if "size_basis" in item or a == b else f"{a:g}–{b:g} cm"
        levels = item.get("depth_range_m")
        # Match CreatureDatabase.depth_label. Simulated placement bounds are
        # not published natural depths.
        if item["id"] in ("hermit_crab", "coconut_crab"):
            depth = "成体陆栖，幼体在海中"
        elif item["id"] == "mudskipper":
            depth = "潮间带"
        elif item.get("depth_estimate"):
            depth = "待核实"
        elif levels and any(levels):
            depth = "–".join(f"{d:g}" for d in levels) + " m"
    return dict(id=item["id"], name=item["name_zh"], en=item["name_en"], latin=item["name_latin"],
                group=GROUPS[item["group"]], places=[PLACES[v] for v in item["habitat"]],
                activity="全天可见" if plant else ACTIVITY[item["activity"]], plate=point,
                length=size, scale="模型株高" if plant else "模型参考" if "size_basis" in item else "参考尺寸",
                depth=depth, features=item["features"], facts=item["fun_facts"], observation=item.get("observation_zh", ""),
                family=item.get("family") or item.get("taxonomy", {}).get("family", ""),
                sources=item.get("sources", []), link=source)


def build():
    atlas = (ROOT / "assets/species_plates.tres").read_text(encoding="utf-8")
    cells = json.loads("[" + re.search(r"PackedStringArray\((.+)\)", atlas)[1] + "]")
    w, h, cols = map(int, re.search(r"Vector2i\((\d+), (\d+)\)\s+metadata/columns = (\d+)", atlas).groups())
    png = ROOT / "assets/species_plates.png"
    width, height = unpack(">II", png.read_bytes()[16:24])
    assert cols * w == width and height % h == 0
    animals = [load(p) for p in sorted((ROOT / "data/species").glob("*.json"))]
    plants = load(ROOT / "data/flora.json")
    cards = [field_card(record, cells) for record in animals + plants]
    assert (len(animals), len(plants)) == (1000, 12)
    assert len(set(cells)) == len({item["plate"] for item in cards}) == len(cards)
    rank = {key: i for i, key in enumerate(FEATURED)}
    cards.sort(key=lambda c: (rank.get(c["id"], len(rank)), c["latin"]))
    template = (HERE / "guide.html").read_text(encoding="utf-8")
    data = json.dumps(dict(cards=cards, cols=cols, rows=height//h, groups=list(GROUPS.values()),
                           places=list(PLACES.values())), ensure_ascii=False, separators=(",", ":"))
    page = template.replace("@@DATA@@", data.replace("<", r"\u003c"))
    page = page.replace("@@ICON@@", encoded(ROOT / "icon.svg"))
    page = page.replace("@@PLATES@@", encoded(png))
    for scene in ["atoll", "tidal", "volcano", "landfall"]:
        page = page.replace("@@" + scene.upper() + "@@", encoded(ROOT / f"docs/media/{scene}.jpg"))
    assert "@@" not in page
    out = ROOT / "exports/OceanWorld-Guide.html"
    out.parent.mkdir(exist_ok=True)
    out.write_text(page, encoding="utf-8")
    print(f"GUIDE {len(cards)} records, {out.stat().st_size} bytes -> {out}")


if __name__ == "__main__":
    build()
