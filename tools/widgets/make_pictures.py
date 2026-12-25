"""Draws the widgets', the iMessage game's and the App Clip's pictures into
their asset catalogs.

    python3 tools/widgets/make_pictures.py

Renders land_pictures.py's SVGs to PNG with Playwright's Chromium (any
recent version): World (the nine lands as one board, 900 px) and one picture
per land (240 px), one land up close per land (900 px, the iMessage game
and the App Clip only), into the asset catalogs of XoriaWidgets, XoriaMessages
and XoriaClip under addons/xoria_native/ios/, plus the iMessage app icon
(the logo, in every size Messages asks for), the App Clip's icon (the app's
own) and its launch colour. Run it after
changing land_pictures.py and commit the PNGs.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(__file__))
import land_pictures as lp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IOS = os.path.join(ROOT, "addons", "xoria_native", "ios")
CATALOGS = [os.path.join(IOS, d, "Assets.xcassets") for d in ("XoriaWidgets", "XoriaMessages", "XoriaClip")]
CLIP = os.path.join(IOS, "XoriaClip", "Assets.xcassets")
MESSAGES_ICON = os.path.join(IOS, "XoriaMessages", "Assets.xcassets", "iMessage App Icon.stickersiconset")
GROUND = "#1f1812"
# Messages' app icon: (size in points, idiom, scale, platform or None).
ICON_SIZES = [
    ("29x29", "iphone", 2, None), ("29x29", "iphone", 3, None),
    ("60x45", "iphone", 2, None), ("60x45", "iphone", 3, None),
    ("29x29", "ipad", 2, None), ("67x50", "ipad", 2, None), ("74x55", "ipad", 2, None),
    ("1024x1024", "ios-marketing", 1, None),
    ("27x20", "universal", 2, "ios"), ("27x20", "universal", 3, "ios"),
    ("32x24", "universal", 2, "ios"), ("32x24", "universal", 3, "ios"),
    ("1024x768", "ios-marketing", 1, "ios"),
]
LANDS = {
    "pine_wood": "LandPineWood", "snowy_ridge": "LandSnowyRidge", "cliff_falls": "LandCliffFalls",
    "rust_wastes": "LandRustWastes", "village_green": "LandVillageGreen", "pirate_cove": "LandPirateCove",
    "blossom_hills": "LandBlossomHills", "jungle_falls": "LandJungleFalls", "standing_stones": "LandStandingStones",
}
INFO = {"author": "xcode", "version": 1}
# The app's icon (the logo: a ring and a cross on warm dark glass), drawn by
# art/brand/make_logo.py. The App Clip and the iMessage game use it too.
APP_ICON = os.path.join(ROOT, "assets", "ui", "logo", "icon-ios-1024.png")
LOGO = os.path.join(ROOT, "assets", "ui", "logo", "icon.svg")
LOGO_SMALL = os.path.join(ROOT, "assets", "ui", "logo", "icon-small.svg")


def logo_icon(w, h):
    """The logo's ring and cross on its dark ground, filling a w by h icon
    (Messages' icons are wider than tall). Small icons use the bolder marks."""
    with open(LOGO_SMALL if h <= 90 else LOGO) as f:
        logo = f.read()
    defs = re.search(r"<defs>.*?</defs>", logo).group(0)
    marks = "".join(re.findall(r"<(?:circle|path) [^>]*/>", logo))
    return (f'<svg width="{w}" height="{h}" viewBox="0 0 {w} {h}" style="display:block">{defs}'
            f'<rect width="{w}" height="{h}" fill="url(#xoria-bg)"/>'
            f'<svg x="{(w - h) / 2}" y="0" width="{h}" height="{h}" viewBox="0 0 512 512">{marks}</svg></svg>')

pictures = {"World": (lp.world(900), 900)}
for land, name in LANDS.items():
    pictures[name] = (lp.svg(land, 240), 240)
# One land up close (the iMessage game and the App Clip only), sharp at 3x.
CLOSE_CATALOGS = CATALOGS[1:]
close = {}
for land, name in LANDS.items():
    close["Close" + name[4:]] = (lp.close(land, 900), 900)

work = tempfile.mkdtemp()
jobs = []
for name, (svg, size) in list(pictures.items()) + list(close.items()):
    page = os.path.join(work, name + ".html")
    with open(page, "w") as f:
        f.write('<html><body style="margin:0;background:transparent">' + svg + "</body></html>")
    first = None
    for catalog in (CLOSE_CATALOGS if name in close else CATALOGS):
        os.makedirs(catalog, exist_ok=True)
        with open(os.path.join(catalog, "Contents.json"), "w") as f:
            json.dump({"info": INFO}, f, indent=2)
        # Keeps Godot from importing the pictures as game textures.
        open(os.path.join(catalog, ".gdignore"), "w").close()
        folder = os.path.join(catalog, name + ".imageset")
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "Contents.json"), "w") as f:
            json.dump({"images": [{"filename": name + ".png", "idiom": "universal"}], "info": INFO}, f, indent=2)
        jobs.append({"page": page, "w": size, "h": size, "out": os.path.join(folder, name + ".png"), "clear": True})

# The Live Activity's pictures. iOS draws a grey box, or starts no activity,
# for a picture larger than the space it is shown in, so these are made at
# the size the Dynamic Island and Lock Screen use, for 2x and 3x screens.
live = {"LiveWorld": (lp.world, 120), "LiveWorldSmall": (lp.world, 24)}
for land, name in LANDS.items():
    live["Live" + name[4:]] = (lambda size, land=land: lp.svg(land, size), 26)
for name, (draw, points) in live.items():
    folder = os.path.join(CATALOGS[0], name + ".imageset")
    os.makedirs(folder, exist_ok=True)
    images = []
    for scale in (2, 3):
        file, px = f"{name}@{scale}x.png", points * scale
        page = os.path.join(work, file + ".html")
        with open(page, "w") as f:
            f.write('<html><body style="margin:0;background:transparent">' + draw(px) + "</body></html>")
        jobs.append({"page": page, "w": px, "h": px, "out": os.path.join(folder, file), "clear": True})
        images.append({"filename": file, "idiom": "universal", "scale": f"{scale}x"})
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": INFO}, f, indent=2)

os.makedirs(MESSAGES_ICON, exist_ok=True)
icon_images = []
for points, idiom, scale, platform in ICON_SIZES:
    w, h = (int(n) * scale for n in points.split("x"))
    name = f"icon-{points}@{scale}x-{idiom}.png"
    if w == h == 1024:
        shutil.copyfile(APP_ICON, os.path.join(MESSAGES_ICON, name))
    else:
        page = os.path.join(work, name + ".html")
        with open(page, "w") as f:
            f.write(f'<html><body style="margin:0">{logo_icon(w, h)}</body></html>')
        jobs.append({"page": page, "w": w, "h": h, "out": os.path.join(MESSAGES_ICON, name), "clear": False})
    entry = {"filename": name, "idiom": idiom, "scale": f"{scale}x", "size": points}
    if platform:
        entry["platform"] = platform
    icon_images.append(entry)
with open(os.path.join(MESSAGES_ICON, "Contents.json"), "w") as f:
    json.dump({"images": icon_images, "info": INFO}, f, indent=2)

# The App Clip's icon: the app's own 1024 px icon, which Xcode scales for every use.
clip_icon = os.path.join(CLIP, "AppIcon.appiconset")
os.makedirs(clip_icon, exist_ok=True)
shutil.copyfile(APP_ICON, os.path.join(clip_icon, "icon-1024.png"))
with open(os.path.join(clip_icon, "Contents.json"), "w") as f:
    json.dump({"images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios",
                           "size": "1024x1024"}], "info": INFO}, f, indent=2)
# The launch screen's colour (Info.plist's UILaunchScreen), the board's ground.
ground = os.path.join(CLIP, "Ground.colorset")
os.makedirs(ground, exist_ok=True)
rgb = [int(GROUND[i:i + 2], 16) for i in (1, 3, 5)]
with open(os.path.join(ground, "Contents.json"), "w") as f:
    json.dump({"colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {
        "red": f"{rgb[0] / 255:.3f}", "green": f"{rgb[1] / 255:.3f}", "blue": f"{rgb[2] / 255:.3f}",
        "alpha": "1.000"}}}], "info": INFO}, f, indent=2)

script = """
const {chromium} = require('playwright');
const jobs = JSON.parse(process.argv[1]);
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const j of jobs) {
    await page.setViewportSize({width: j.w, height: j.h});
    await page.goto('file://' + j.page);
    await page.screenshot({path: j.out, omitBackground: j.clear, clip: {x: 0, y: 0, width: j.w, height: j.h}});
  }
  await browser.close();
})();
"""
subprocess.run(["node", "-e", script, json.dumps(jobs)], check=True)
print(f"make_pictures: {len(jobs)} pictures in {len(CATALOGS)} catalogs")
