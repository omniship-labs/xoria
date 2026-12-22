"""Draws the widgets' pictures into their asset catalog.

    python3 tools/widgets/make_pictures.py

Renders land_pictures.py's SVGs to PNG with Playwright's Chromium (any
recent version): World (the nine lands as one board, 900 px) and one picture
per land (240 px), into addons/xoria_native/ios/XoriaWidgets/Assets.xcassets.
Run it after changing land_pictures.py and commit the PNGs.
"""
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(__file__))
import land_pictures as lp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CATALOG = os.path.join(ROOT, "addons", "xoria_native", "ios", "XoriaWidgets", "Assets.xcassets")
LANDS = {
    "pine_wood": "LandPineWood", "snowy_ridge": "LandSnowyRidge", "cliff_falls": "LandCliffFalls",
    "rust_wastes": "LandRustWastes", "village_green": "LandVillageGreen", "pirate_cove": "LandPirateCove",
    "blossom_hills": "LandBlossomHills", "jungle_falls": "LandJungleFalls", "standing_stones": "LandStandingStones",
}
INFO = {"author": "xcode", "version": 1}

pictures = {"World": (lp.world(900), 900)}
for land, name in LANDS.items():
    pictures[name] = (lp.svg(land, 240), 240)

work = tempfile.mkdtemp()
jobs = []
os.makedirs(CATALOG, exist_ok=True)
with open(os.path.join(CATALOG, "Contents.json"), "w") as f:
    json.dump({"info": INFO}, f, indent=2)
# Keeps Godot from importing the pictures as game textures.
open(os.path.join(CATALOG, ".gdignore"), "w").close()
for name, (svg, size) in pictures.items():
    page = os.path.join(work, name + ".html")
    with open(page, "w") as f:
        f.write('<html><body style="margin:0;background:transparent">' + svg + "</body></html>")
    folder = os.path.join(CATALOG, name + ".imageset")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"images": [{"filename": name + ".png", "idiom": "universal"}], "info": INFO}, f, indent=2)
    jobs.append({"page": page, "size": size, "out": os.path.join(folder, name + ".png")})

script = """
const {chromium} = require('playwright');
const jobs = JSON.parse(process.argv[1]);
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const j of jobs) {
    await page.setViewportSize({width: j.size, height: j.size});
    await page.goto('file://' + j.page);
    await page.screenshot({path: j.out, omitBackground: true, clip: {x: 0, y: 0, width: j.size, height: j.size}});
  }
  await browser.close();
})();
"""
subprocess.run(["node", "-e", script, json.dumps(jobs)], check=True)
print(f"make_pictures: {len(jobs)} pictures in {CATALOG}")
