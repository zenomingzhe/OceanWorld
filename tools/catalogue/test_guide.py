"""Check the generated guide in a local browser. Uses a synthetic save only."""
import argparse
import json
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]


def verify(page, guide, width, height):
    errors, remote = [], []
    page.set_default_timeout(8000)
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on("request", lambda request: remote.append(request.url) if request.url.startswith(("https:", "http:")) else None)
    page.set_viewport_size({"width": width, "height": height})
    page.goto(guide.as_uri())
    page.wait_for_selector(".card")

    def layout():
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        assert not errors, errors
        assert not remote, remote

    def save(data):
        page.set_input_files("#save", {"name": "test.json", "mimeType": "application/json", "buffer": data})

    def count(n):
        assert page.inner_text("#count") == f"{n:,} 条记录"

    count(1012)
    assert page.evaluate("new Set(cards.map(c=>c.plate)).size") == 1012
    flagged = set(page.evaluate("cards.filter(c=>c.depth==='待核实').map(c=>c.id)"))
    expected = set()
    for path in (ROOT / "data/species").glob("*.json"):
        entry = json.loads(path.read_text(encoding="utf8"))
        if entry.get("depth_estimate"):
            expected.add(entry["id"])
    assert flagged == expected, flagged ^ expected
    layout()
    page.click(".next")
    assert page.inner_text("#scene") == "红树潮汐岛"
    page.locator(".pin").first.click()
    page.fill("#query", "Hippocampus bargibanti")
    count(1)
    page.locator(".pin").first.click()
    page.click("#compare")
    assert page.locator("dialog .info").count() == 2
    assert page.locator(".info").nth(1).locator("h2").inner_text() == "豆丁海马"
    layout()
    page.keyboard.press("Escape")
    page.click("#clear")
    page.click("#reset")
    page.select_option("#group", label="海岸植物")
    count(12)
    page.select_option("#habitat", label="红树潮汐岛")
    page.locator(".open").first.click()
    page.wait_for_selector("dialog")
    page.click("#close")
    page.fill("#query", "xxx-absent")
    count(0)
    page.click("#reset")
    page.click("#next")
    assert page.inner_text("#page").startswith("第 2 页")
    page.click("#back")
    assert page.inner_text("#page").startswith("第 1 页")
    page.click(".journal summary")
    sample = {"discovered": {"clownfish": {"reviewed": True}, "red_mangrove": {"reviewed": False},
                             "historic_unknown_id": {"reviewed": True}}}
    save(json.dumps(sample).encode())
    page.wait_for_selector("#status")
    assert "已收录 2 / 1012" in page.inner_text("#totals")
    for value, total in [("known", 2), ("new", 1010), ("reviewed", 1), ("pending", 1)]:
        page.select_option("#status", value)
        count(total)
    page.select_option("#group", label="海岸植物")
    count(1)
    assert page.inner_text(".badge") == "已收录"
    layout()
    save(b"bad json")
    page.get_by_text("无法读取", exact=False).wait_for()
    count(1)
    page.click("#forget")
    count(12)
    assert page.is_hidden("#status")
    page.click("#reset")
    count(1012)
    save(b'{"discovered":{}}')
    page.wait_for_selector("#status")
    page.select_option("#status", "known")
    count(0)
    page.reload()
    page.wait_for_selector(".card")
    assert not page.inner_text("#totals")
    count(1012)
    layout()
    print(f"GUIDE_PASS {width}x{height} unverified={len(flagged)} network_requests={len(remote)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--channel", help="Browser channel, e.g. chrome or msedge")
    parser.add_argument("--guide", type=Path, default=ROOT / "exports/OceanWorld-Guide.html")
    args = parser.parse_args()
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel=args.channel, headless=True)
        try:
            for viewport in [(1440, 970), (390, 844)]:
                tab = browser.new_page(offline=True)
                verify(tab, args.guide.resolve(), *viewport)
                tab.close()
        finally:
            browser.close()
