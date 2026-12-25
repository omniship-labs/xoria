#!/usr/bin/env python3
"""Makes the zip Play Console's Import achievements page takes.

Names, texts, goals and which one is hidden come from core/achievements.gd,
and the icons are the medals in art/game_center/achievements/, cut round on a
transparent background at 512 x 512, so Google Play Games, Game Center and
the game all show the same thing. Points are Play Console's own (its rules:
5 to 200 each, multiples of 5, 2000 for the whole game).

    python3 tools/play/make_achievements_zip.py out.zip [id ...]

With ids after the file name, only those go in: an import only adds, so an
achievement that Play Console already has must stay out. Google gives each
one its id when it is imported; those go in net/play_games_ids.gd.

Needs Pillow, except with --csv, which prints the metadata sheet only.
"""
import csv
import io
import os
import re
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MEDALS = os.path.join(ROOT, "art", "game_center", "achievements")
ICON = 512
RIM = 1024 * 0.47 + 7  # the medal's gold rim (art/game_center/scripts/game_badges.py)

POINTS = {
    "first_win": 10, "win_online": 20, "every_land": 50, "beat_beginner": 10, "beat_casual": 20,
    "beat_strong": 40, "beat_expert": 100, "beat_mirrow": 75, "clean_sweep": 50, "all_lands": 100,
    "no_land": 10, "ten_friends": 50, "full_tie": 15, "tie_expert": 60, "humble_pie": 10,
    "first_steps": 5, "wanderer": 25, "top_of_world": 25, "old_pine": 15, "every_tree": 40,
    "swim_lands": 30, "round_rim": 50,
}


def achievements(source):
    """The list in core/achievements.gd: id, title, text, hidden and goal."""
    body = source.split("const LIST: Array[Dictionary] = [", 1)[1].split("\n]", 1)[0]
    goals = dict(re.findall(r"^const (\w+_GOAL) := (\d+)$", source, re.M))
    out = []
    for entry in re.findall(r"\{(.*?)\}", body, re.S):
        text = dict(re.findall(r'"(id|title|text)": "([^"]*)"', entry))
        goal = re.search(r'"goal": (\w+)', entry).group(1)
        out.append({**text, "hidden": '"hidden": true' in entry, "goal": int(goals.get(goal, goal))})
    return out


def plain(text):
    """Play Console's sheet takes no commas: "Wisp, the Beginner computer" becomes "Wisp (Beginner)"."""
    text = re.sub(r", the (\w+) computer", r" (\1)", text)
    if "," in text:
        raise SystemExit(f"Play Console's sheet takes no commas: {text}")
    return text


def metadata(items):
    """Rows of AchievementsMetadata.csv: name, description, incremental, steps, state, points, order."""
    rows = []
    for i, a in enumerate(items):
        steps = a["goal"] if a["goal"] > 0 else ""
        rows.append([plain(a["title"]), plain(a["text"]), "True" if steps else "False", steps,
                     "Hidden" if a["hidden"] else "Revealed", POINTS[a["id"]], i + 1])
    return rows


def sheet(rows):
    out = io.StringIO()
    csv.writer(out, lineterminator="\n").writerows(rows)
    return out.getvalue()


def icon(ach_id):
    from PIL import Image, ImageDraw
    medal = Image.open(os.path.join(MEDALS, ach_id + ".png")).convert("RGBA")
    big = Image.new("L", (4096, 4096), 0)
    ImageDraw.Draw(big).ellipse([2048 - RIM * 4, 2048 - RIM * 4, 2048 + RIM * 4, 2048 + RIM * 4], fill=255)
    medal.putalpha(big.resize(medal.size, Image.LANCZOS))
    out = io.BytesIO()
    medal.resize((ICON, ICON), Image.LANCZOS).save(out, "PNG", optimize=True)
    return out.getvalue()


def main(args):
    with open(os.path.join(ROOT, "core", "achievements.gd"), encoding="utf-8") as f:
        items = achievements(f.read())
    rows = list(zip(items, metadata(items)))
    only = args[1:]
    unknown = set(only) - {a["id"] for a in items}
    if not args or unknown:
        raise SystemExit(f"unknown achievements: {sorted(unknown)}" if unknown else __doc__)
    if only:
        rows = [r for r in rows if r[0]["id"] in only]
    if args[0] == "--csv":
        sys.stdout.write(sheet(r[1] for r in rows))
        return
    with zipfile.ZipFile(args[0], "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("AchievementsMetadata.csv", sheet(r[1] for r in rows))
        z.writestr("AchievementsIconsMappings.csv", sheet([r[1][0], r[0]["id"] + ".png"] for r in rows))
        for a, _ in rows:
            z.writestr(a["id"] + ".png", icon(a["id"]))
    print(f"{args[0]}: {len(rows)} achievements, {sum(r[1][5] for r in rows)} points")


if __name__ == "__main__":
    main(sys.argv[1:])
