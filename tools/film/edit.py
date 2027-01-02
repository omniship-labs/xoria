"""Puts the filmed clips together: words, logo, badges, music and sounds.
Reads edit.toml; run through build.py."""
import subprocess, tomllib
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent.parent / "assets"
TITLE = str(ASSETS / "ui/fonts/Almendra-Bold.ttf")
SMALL = str(ASSETS / "ui/fonts/Inter-SemiBold.ttf")
FPS = 30
BEAT = 60 / 84
INK, CREAM, AMBER = (46, 27, 12), (255, 247, 230), (255, 190, 84)


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], check=True)


# --- Pictures laid over the film ---------------------------------------------

def shade(size, top, bottom, depth):
    """A soft dark band from top to bottom (0 to 1 of the height)."""
    w, h = size
    band = Image.new("L", (1, h), 0)
    mid, half = (top + bottom) / 2 * h, max((bottom - top) / 2 * h, 1)
    for y in range(h):
        t = max(0.0, 1 - abs(y - mid) / half)
        if y > mid and bottom >= 1:
            t = 1.0
        band.putpixel((0, y), int(depth * t * t * (3 - 2 * t)))
    im = Image.new("RGBA", size, (28, 16, 8, 0))
    im.putalpha(band.resize(size))
    return im


def split(words, font, width):
    """Words into lines, as even as they go. Each line is [(word, amber)]."""
    pieces, amber = [], False
    for word in words.split():
        if word.startswith("*"):
            amber, word = True, word[1:]
        ends = word.endswith("*")
        pieces.append((word.rstrip("*"), amber))
        if ends:
            amber = False
    fits = lambda line: font.getlength(" ".join(p[0] for p in line)) <= width
    for count in range(1, len(pieces) + 1):
        best = None

        def cut(start, left, lines):
            nonlocal best
            if left == 1:
                rest = lines + [pieces[start:]]
                if all(line and fits(line) for line in rest):
                    lengths = [font.getlength(" ".join(p[0] for p in line)) for line in rest]
                    # Even lines, and a new line where the colour changes.
                    cost = max(lengths) - min(lengths) + sum(1000 for line in rest if len({p[1] for p in line}) > 1)
                    if best is None or cost < best[0]:
                        best = (cost, rest)
                return
            for end in range(start + 1, len(pieces) - left + 2):
                if fits(pieces[start:end]):
                    cut(end, left - 1, lines + [pieces[start:end]])
        cut(0, count, [])
        if best:
            return best[1]
    return [pieces]


def draw_words(size, words, at=None, plain=False):
    w, h = size
    tall = h > w
    px = round(w * 0.098) if tall else 104
    font = ImageFont.truetype(TITLE, px)
    lines = split(words, font, w * (0.88 if tall else 0.86))
    lh = round(px * 1.08)
    middle = at * h if at is not None else (h * (0.80 if tall else 0.945) - lh * len(lines) / 2)
    top = round(middle - lh * len(lines) / 2)
    room = 0.16 if tall else 0.22
    end = 1.0 if at is None and not tall else (top + lh * len(lines)) / h + room
    im = shade(size, top / h - room, end, 150)
    soft = Image.new("L", size, 0)
    placed = []
    d = ImageDraw.Draw(soft)
    for i, line in enumerate(lines):
        x = (w - font.getlength(" ".join(p[0] for p in line))) / 2
        for word, amber in line:
            placed.append((x, top + i * lh, word, AMBER if amber else CREAM))
            d.text((x, top + i * lh + 10), word, font=font, fill=210, stroke_width=8, stroke_fill=210)
            x += font.getlength(word + " ")
    dark = Image.new("RGBA", size, (15, 8, 3, 0))
    dark.putalpha(soft.filter(ImageFilter.GaussianBlur(13)))
    im = Image.alpha_composite(im, dark)
    d = ImageDraw.Draw(im)
    for x, y, word, colour in placed:
        d.text((x, y), word, font=font, fill=colour, stroke_width=round(px * 0.07), stroke_fill=INK)
    return im


def draw_logo(size):
    w, h = size
    tall = h > w
    logo = Image.open(HERE / "pictures/logo.png").convert("RGBA")
    lw = round(w * (0.86 if tall else 0.56))
    logo = logo.resize((lw, round(logo.height * lw / logo.width)), Image.LANCZOS)
    cy = round(h * (0.27 if tall else 0.33))
    glow = Image.new("L", (w // 8, h // 8), 0)
    r = lw / 16
    ImageDraw.Draw(glow).ellipse([w / 16 - r * 1.1, cy / 8 - r * 0.5, w / 16 + r * 1.1, cy / 8 + r * 0.5], fill=130)
    im = Image.new("RGBA", size, (30, 18, 10, 0))
    im.putalpha(glow.filter(ImageFilter.GaussianBlur(14)).resize(size))
    im.alpha_composite(logo, ((w - lw) // 2, cy - logo.height // 2))
    return im


def draw_ending(size, scene):
    """The call to play: a title, the two store badges and a line under them."""
    w, h = size
    tall = h > w
    im = shade(size, 0.42 if tall else 0.36, 1.0, 215)
    d = ImageDraw.Draw(im)
    line = lambda y, text, font, px, colour: d.text(
        (w / 2, y), text, font=ImageFont.truetype(font, px), fill=colour, anchor="mm",
        stroke_width=max(px // 14, 3), stroke_fill=INK)
    y = h * (0.62 if tall else 0.63)
    line(y, scene["title"], TITLE, round(w * 0.12) if tall else 104, CREAM)
    high = round(w * 0.125) if tall else 96
    badges = [HERE / "pictures" / f for f in ("app-store.png", "google-play.png")] if scene.get("badges") else []
    badges = [Image.open(b).convert("RGBA") for b in badges if b.exists()]
    badges = [b.crop(b.getbbox()) for b in badges]
    badges = [b.resize((round(b.width * high / b.height), high), Image.LANCZOS) for b in badges]
    gap = high // 2
    y += high * (1.3 if tall else 1.35)
    x = (w - sum(b.width for b in badges) - gap * (len(badges) - 1)) // 2
    for b in badges:
        im.alpha_composite(b, (x, round(y - high / 2)))
        x += b.width + gap
    y += high * (1.05 if tall else 1.0)
    line(y, scene["small"], SMALL, round(w * 0.036) if tall else 34, AMBER)
    if badges:
        credit = "App Store is a trademark of Apple Inc. Google Play is a trademark of Google LLC."
        d.text((w / 2, h * 0.975), credit, font=ImageFont.truetype(SMALL, round(w * 0.02) if tall else 17),
               fill=(255, 247, 230, 190), anchor="mm")
    return im


def draw_device(size, name, height, cx, bottom, edge, corner, stand=False):
    """A picture of the game in a plain phone, tablet or laptop."""
    w, h = size
    k = 2
    screen = Image.open(HERE / "pictures" / f"{name}.jpg")
    sw = round(screen.width * height / screen.height)
    screen = screen.resize((sw * k, height * k), Image.LANCZOS)
    im = Image.new("RGBA", (w * k, h * k), (0, 0, 0, 0))
    x, y = round((cx - sw / 2) * k), (bottom - height) * k
    d = ImageDraw.Draw(im)
    body = [x - edge * k, y - edge * k, x + (sw + edge) * k, y + (height + edge) * k]
    shadow = Image.new("L", size, 0)
    ImageDraw.Draw(shadow).rounded_rectangle([body[0] // k, body[1] // k + 14, body[2] // k, body[3] // k + 14],
                                             corner + edge, fill=150)
    d.rounded_rectangle(body, (corner + edge) * k, fill=(24, 22, 24, 255), outline=(96, 92, 94, 255), width=3)
    mask = Image.new("L", screen.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, screen.width - 1, screen.height - 1], corner * k, fill=255)
    im.paste(screen, (x, y), mask)
    if stand:
        d.rounded_rectangle([body[0] - 70 * k, body[3] - 4, body[2] + 70 * k, body[3] + 20 * k], 12 * k,
                            fill=(186, 182, 182, 255))
    under = Image.new("RGBA", size, (10, 6, 4, 0))
    under.putalpha(shadow.filter(ImageFilter.GaussianBlur(22)))
    return Image.alpha_composite(under, im.resize(size, Image.LANCZOS))


def devices(size):
    w, h = size
    if h > w:
        s = w / 1080
        return [draw_device(size, "laptop", round(500 * s), w * 0.5, round(h * 0.33), 12, 10, True),
                draw_device(size, "tablet", round(720 * s), w * 0.66, round(h * 0.66), 14, 14),
                draw_device(size, "phone", round(640 * s), w * 0.24, round(h * 0.68), 9, 30)]
    return [draw_device(size, "laptop", 560, 960, 680, 14, 10, True),
            draw_device(size, "tablet", 560, 1530, 750, 16, 14),
            draw_device(size, "phone", 560, 440, 750, 9, 32)]


# --- The cut -------------------------------------------------------------------

def clip_for(out, film, shot):
    for shape in film:
        clip = out / shape / "clips" / f"{shot}.mp4"
        if clip.exists():
            return clip
    raise SystemExit(f"{shot} has not been filmed for {film[0]}: build.py film --shape {film[0]} --only {shot}")


def footage(size, scene, first, frames):
    """The steps that turn a clip into this scene's picture, from one frame on."""
    chain = (f"trim=start_frame={first}:end_frame={first + frames},setpts=PTS-STARTPTS,"
             f"tpad=stop_mode=clone:stop_duration=1,trim=end_frame={frames},"
             f"scale={size[0]}:{size[1]}:force_original_aspect_ratio=increase,crop={size[0]}:{size[1]},setsar=1,"
             f"eq=saturation=1.13:contrast=1.05,fps={FPS},settb=AVTB,format=yuv420p")
    if scene["shot"] == "devices":
        chain += ",gblur=sigma=16,eq=brightness=-0.1"
    return chain


def overlays(size, scene, begins, ends, plain):
    """[picture, starts, slides up from, fades out] for one scene."""
    if plain:
        return []
    found = []
    if scene["shot"] == "devices":
        found += [(im, 0.12 * i, 200, ends) for i, im in enumerate(devices(size))]
    if scene["shot"] == "end":
        found.append((draw_logo(size), 0.1, 0, False))
        if "title" in scene:
            found.append((draw_ending(size, scene), 0.7, 24, False))
    if scene.get("words"):
        found.append((draw_words(size, scene["words"], scene.get("at")), 0.1 if begins else -1.0, 26, ends))
    return found


def run(only, plain, out):
    plan = tomllib.loads((HERE / "edit.toml").read_text())
    for name, video in plan["videos"].items():
        if only is None or only == name:
            tall = video["size"][1] > video["size"][0]
            scenes = [{**s, **(s.get("tall", {}) if tall else {})} for s in plan[video["scenes"]]]
            make(name, video, scenes, plain, out)


def make(name, video, scenes, plain, out):
    size = tuple(video["size"])
    work = out / "edit" / name
    work.mkdir(parents=True, exist_ok=True)
    beat, parts = 0, []
    for i, scene in enumerate(scenes):
        if scene.get("keep"):
            scene["words"], scene["at"] = scenes[i - 1].get("words"), scenes[i - 1].get("at")
        scene["start"] = round(beat * BEAT * FPS)
        beat += scene["beats"]
        scene["frames"] = round(beat * BEAT * FPS) - scene["start"]
    for i, scene in enumerate(scenes):
        length = scene["frames"] / FPS
        scene["first"] = round(scene.get("from", 0) * FPS)
        scene["clip"] = clip_for(out, video["film"], "end" if scene["shot"] == "devices" else scene["shot"])
        ends = not (i + 1 < len(scenes) and scenes[i + 1].get("keep"))
        inputs, last = ["-i", scene["clip"]], "v0"
        graph = [f"[0:v]{footage(size, scene, scene['first'], scene['frames'])}[v0]"]
        if i and scene.get("blend"):
            # The scene before runs on for a moment and melts into this one.
            old, count = scenes[i - 1], round(scene["blend"] * FPS)
            inputs += ["-i", old["clip"]]
            graph += [f"[1:v]{footage(size, old, old['first'] + old['frames'], count)}[old]",
                      f"[old][v0]xfade=duration={scene['blend']}:offset=0[mix]"]
            last = "mix"
        films = len(inputs) // 2
        for n, (im, at, slide, fades) in enumerate(overlays(size, scene, not scene.get("keep"), ends, plain), films):
            picture = work / f"{i:02}-{n}.png"
            im.save(picture)
            inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{length:.4f}", "-i", picture]
            fade = f",fade=in:st={at}:d=0.25:alpha=1" if at >= 0 else ""
            if fades:
                fade += f",fade=out:st={length - 0.18:.3f}:d=0.18:alpha=1"
            graph.append(f"[{n}:v]format=rgba{fade}[p{n}]")
            graph.append(f"[{last}][p{n}]overlay=0:'{slide}*pow(max(0,1-(t-{at})/0.35),3)'[v{n}]")
            last = f"v{n}"
        part = work / f"{i:02}.mp4"
        ffmpeg(*inputs, "-filter_complex", ";".join(graph), "-map", f"[{last}]", "-frames:v", scene["frames"],
               "-c:v", "libx264", "-preset", "veryfast", "-crf", "10", "-pix_fmt", "yuv420p", "-r", FPS, part)
        parts.append(part)
    (work / "parts.txt").write_text("".join(f"file '{p}'\n" for p in parts))
    total = sum(s["frames"] for s in scenes) / FPS
    sound(scenes, total, work / "sound.wav")
    result = out / "videos" / f"{name}{'-plain' if plain else ''}.mp4"
    result.parent.mkdir(exist_ok=True)
    # What the App Store asks for: H.264 High 4.0, 10 to 12 Mbps, stereo AAC at 256 kbps.
    ffmpeg("-f", "concat", "-safe", "0", "-i", work / "parts.txt", "-i", work / "sound.wav",
           "-vf", f"fade=out:st={total - 0.3:.3f}:d=0.3,format=yuv420p", "-c:v", "libx264", "-profile:v", "high",
           "-level", "4.0", "-preset", "slow", "-b:v", "11M", "-maxrate", "12M", "-bufsize", "24M", "-r", FPS,
           "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart",
           "-map_metadata", "-1", "-t", f"{total:.4f}", result)
    print(result, f"{total:.1f} s", flush=True)


def sound(scenes, total, wav):
    tunes, inputs, graph = [], [], []
    for scene in scenes:
        if "music" in scene:
            tunes.append((scene["start"] / FPS, *scene["music"]))
    n = 0

    def add(file, begin, skip, loud, end=None):
        nonlocal n
        inputs.extend(["-i", file])
        chain = f"[{n}:a]aresample=48000,aformat=channel_layouts=stereo,"
        if end is not None:
            # Tunes start again when they run out, as they do in the game.
            chain += f"aloop=loop=-1:size=2000000000,atrim=start={skip},asetpts=PTS-STARTPTS,"
        chain += f"volume={loud}"
        if end is not None:
            chain += f",atrim=end={end - begin + 0.4:.3f},afade=t=in:d=0.08,afade=t=out:st={end - begin:.3f}:d=0.4"
        graph.append(chain + f",adelay={round(begin * 1000)}:all=1[a{n}]")
        n += 1

    for i, (begin, file, skip, loud) in enumerate(tunes):
        add(ASSETS / "audio/music" / file, begin, skip, loud, tunes[i + 1][0] if i + 1 < len(tunes) else total)
    for scene in scenes:
        for file, at, loud in scene.get("sound", []):
            add(ASSETS / "audio" / file, scene["start"] / FPS + at, 0, loud)
    graph.append("".join(f"[a{i}]" for i in range(n)) + f"amix=inputs={n}:normalize=0:duration=longest,apad,"
                 f"atrim=end={total},loudnorm=I=-15:TP=-1.5:LRA=9,aresample=48000,afade=t=out:st={total - 1}:d=1[a]")
    ffmpeg(*inputs, "-filter_complex", ";".join(graph), "-map", "[a]", wav)
