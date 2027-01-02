#!/usr/bin/env python3
"""Films and edits the ad and the store videos. See README.md.

  build.py stills [--only a,b] [--shape wide]   a few small pictures of each shot
  build.py film   [--only a,b] [--shape wide]   films shots into clips
  build.py edit   [--video ad-wide] [--plain]   puts the clips, words and sound together
"""
import argparse, json, os, re, subprocess, tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
OUT = Path(os.environ.get("XORIA_FILM", REPO / "build" / "film"))
GODOT = os.environ.get("GODOT", "godot")
FPS = 30
# name: width, height, screen density (so phones get the phone layout)
SHAPES = {"wide": (1920, 1080, 0), "tall": (1080, 1920, 420), "iphone": (886, 1920, 330)}


def load_shots():
    data = tomllib.loads((HERE / "shots.toml").read_text())
    for shot in data["shots"].values():
        before = shot.get("before", [])
        if isinstance(before, str):
            name, _, count = before.partition(":")
            shot["before"] = data["games"][name][: int(count) if count else None]
    return data["shots"]


def project(shape, size):
    """A copy of the project made of links, with its own window size, so the
    repo itself is untouched and several shapes can be filmed at once."""
    folder = OUT / "project" / f"{shape}-{size[0]}"
    folder.mkdir(parents=True, exist_ok=True)
    for f in REPO.iterdir():
        if f.name in (".git", "build", "override.cfg") or (folder / f.name).is_symlink():
            continue
        (folder / f.name).symlink_to(f)
    (folder / "override.cfg").write_text(
        f"[display]\nwindow/size/window_width_override={size[0]}\nwindow/size/window_height_override={size[1]}\n"
        "[editor]\nmovie_writer/video_quality=0.95\n")
    return folder


def run_game(shape, names, stills):
    w, h, density = SHAPES[shape]
    if stills:
        w, h, density = w // 2, h // 2, density // 2
    work = OUT / shape
    (work / "clips").mkdir(parents=True, exist_ok=True)
    (work / "stills").mkdir(exist_ok=True)
    shots = work / "shots.json"
    shots.write_text(json.dumps(load_shots()))
    avi = work / f"{names[0]}.avi"
    cmd = [GODOT, "--path", str(project(shape, (w, h))), "--rendering-method", "forward_plus",
           "--fixed-fps", str(FPS), "-s", "res://tools/film/film.gd"]
    if not stills:
        cmd += ["--write-movie", str(avi)]
    cmd += ["--", f"--shots={shots}", "--only=" + ",".join(names)]
    if density:
        cmd.append(f"--density={density}")
    if stills:
        cmd.append(f"--count={os.environ.get('COUNT', 4)}")
        cmd.append(f"--stills={work / 'stills'}")
    if os.environ.get("XVFB"):
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 2048x2048x24"] + cmd
    log = work / f"{names[0]}.log"
    with open(log, "w") as f:
        subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, check=True)
    if stills:
        return
    for name, start, count in re.findall(r"^SHOT (\w+) (\d+) (\d+)", log.read_text(), re.M):
        start, end = int(start), int(start) + int(count)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", avi, "-an", "-vf",
                        f"trim=start_frame={start}:end_frame={end},setpts=PTS-STARTPTS",
                        "-c:v", "libx264", "-crf", "12", "-preset", "medium", "-pix_fmt", "yuv420p",
                        work / "clips" / f"{name}.mp4"], check=True)
        print(shape, name, int(count), "frames", flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("do", choices=["stills", "film", "edit"])
    p.add_argument("--only", help="shots, with commas between")
    p.add_argument("--shape", choices=SHAPES, help="default: every shape")
    p.add_argument("--video", help="one video from edit.toml; default: all")
    p.add_argument("--plain", action="store_true", help="without words, logo or badges")
    a = p.parse_args()
    if a.do == "edit":
        import edit
        edit.run(a.video, a.plain, OUT)
        return
    names = a.only.split(",") if a.only else None
    for shape in [a.shape] if a.shape else SHAPES:
        run_game(shape, names or list(load_shots()), a.do == "stills")


if __name__ == "__main__":
    main()
