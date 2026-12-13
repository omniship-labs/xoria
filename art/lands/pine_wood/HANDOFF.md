# Pine wood art: handoff (13 Dec 2026)

Land art for the pine wood, issue #83 (Land art epic #81). Worktree `~/dev/_git/omniship-labs/xoria-art`, branch `art/83-pine-wood`, made from main at 90203c6. **Local commits only. Push and open a draft PR only after MJ types "yes" in the thread.**

Why pine wood first: it is first in the land-sheet order (`docs/design/09-land-sheets.md`) and has a full sheet. Village green (#27) has the lowest issue number but no sheet yet.

## Files

- Plan and prompts: `art/lands/pine_wood/prompts/pine_wood.md` (asset list, how each piece is made, game paths, settings, every prompt).
- The same prompts as data: `art/lands/pine_wood/prompts/pine_wood.batch.json`.
- Runner: `art/tools/comfy_batch.py SPEC.json [--only a,b] [--seeds 101,102]` queues Z-Image-Turbo on a local ComfyUI (127.0.0.1) and waits. It builds each prompt as shared line + view words + piece line + closing line, or uses the piece line alone for `"frame": "plain"` pieces (textures, marks, 3D piece pictures).
- Raw outputs stay out of git (`art/.gitignore` ignores `raw/`). Full PNGs are in ComfyUI's output folder.
- The import contract the land must meet is `docs/import-format.md` on branch `game/13-import-format` (#13, not merged yet): `assets/art/pine_wood/pine_wood.glb` with `field_0`…`field_8` empties, and `pine_wood_marks.glb` with `cross`/`ring` roots, `piece_N` objects and a `seam` strip.

## Pictures done

Z-Image-Turbo Q4 GGUF in ComfyUI, 8 steps, seeds 101 to 104, about 110 s each.

| Piece | Full PNGs (1.4 to 1.6 MB each, not in git) | Previews in git (JPEG, under 400 KB) |
| --- | --- | --- |
| `pw-concept-slant` 1344×768 | `~/dev/ComfyUI/output/xoria/pine_wood/pw-concept-slant_s10{1..4}_00001_.png` | `art/lands/pine_wood/paintings/concepts/pw-concept-slant_s10{1..4}.jpg` |
| `pw-play-top` 1024×1024 | `~/dev/ComfyUI/output/xoria/pine_wood/pw-play-top_s10{1..4}_00001_.png` | `art/lands/pine_wood/paintings/concepts/pw-play-top_s10{1..4}.jpg` |

Not made yet: the detailed 3D piece pictures (`pw-piece-pine`, `pw-part-trunk`, `pw-part-branch`, `pw-piece-log`, `pw-piece-round`). They were queued, then cleared on the handoff. Also not made: textures, borders, top-down marks, win, tie.

## MJ's feedback so far

- "This is perfect!" (13 Dec), said about the plan and the first concepts. **MJ has not picked a concept number yet.** Default until they do: s101 or s103, which have the clearest grid.
- "make sure that each model has details!": every 3D piece starts from its own picture, with one object filling the frame on plain white and the surface detail written out. These prompts are already in the plan file under "3D piece pictures".

## Prompt fixes pending

- **Old Pine:** in every concept it came out as a broad, oak-like tree. Reword it as "a giant ancient Scots pine with clear tiers of drooping needle branches and a tall orange trunk" in `pw-concept-slant` and `pw-play-top` (and in the land line's "huge ancient pine").
- **Play view:** `pw-play-top` came out as a high slant, not straight down. Strengthen the view words, for example "orthographic, camera pointing straight down, no horizon, no sky", and drop "huge sky with towering clouds" for this piece only, or accept the slant as concept only.
- **Review list:** s101 play view has a tiny mark in the bottom-right corner that may be a signature. Check every pick for marks before showing MJ.

## 3D comparison to run next (as asked by MJ)

All of it runs under the mmk memory guard with the **12 GB cap unchanged**, one run at a time.

1. Make the 3D piece pictures (2 seeds each), then `mmk cutout` to get transparent PNGs.
2. TRELLIS.2 on the whole pine: `mmk 3d pine.png --pipeline-type 512 --no-texture`, then `--pipeline-type 1024 --no-texture`. If the guard stops 1024, fall back to 512 and say so. Never raise the cap.
3. Parts: trunk and branch cluster, each at 512, assembled in Blender 5.1.1 run headless (`/Applications/Blender.app/Contents/MacOS/Blender -b -P script.py`). Use the trunk once and the branch repeated in tiers, rotated each time.
4. For each, report settings, peak memory (RSS and swap growth), time and triangle count, with preview renders from 3 or 4 angles side by side: whole at 512, whole at 1024 and parts assembled.

Staged loading: `mac-model-kit/recipes/3d/lean.py` already loads only the models a run needs and frees each after its stage, but it loads them all at the start. Loading each model only when its stage begins, and saving the in-between result, would lower the peak and might let 1024 or textures fit under 12 GB. This needs a change to mac-model-kit, which the toolkit thread owns: **ask MJ first**, and don't edit it from here.

## Model rules (MJ)

- Only open models on this Mac: Z-Image-Turbo through ComfyUI (`~/dev/ComfyUI`, run with `mmk comfyui`) and TRELLIS.2 through `mmk 3d`, plus CC0 assets.
- 12 GB cap per run (`MODEL_MODE_CAP_GB=12`; the config default is 8). Start only when 12 GB is free. One model at a time. Runs are sandboxed offline with the swap guard; never bypass it.
- Before any run, check for other ComfyUI, python, mflux, TRELLIS or ACE-Step processes, and free memory (`model-mode --check`). If something else is running, wait and re-check every few minutes, give up after about 30 min, and report.
- Don't edit mac-model-kit or the toolkit thread's ComfyUI workflows. Only use them.
- Record each model's revision and licence in `LICENSING.md` when its output first goes into the repo.

Runs so far: one ComfyUI session, 13 Dec 03:55 to 04:09 UTC, with 8 pictures. Peak RSS was 2.4 GB (not counting Metal memory), swap peaked at 2.4 GB, about 0.9 GB above the start, under the 2 GB growth limit. Nothing was stopped by the guard. ComfyUI is stopped.

## Next steps

1. MJ picks a concept (or the default stands). Apply the prompt fixes and rerun the concept and play view on the picked seed.
2. Run the 3D comparison above and report it to MJ.
3. Make the remaining pictures: textures, borders (snowy ridge, rust wastes), top-down marks, win, then tie after the pick.
4. Build `art/lands/pine_wood/models/pine_wood.blend` to the import format and export `assets/art/pine_wood/pine_wood.glb` and `pine_wood_marks.glb`. Check it in Godot against a grey placeholder, and record sources in `LICENSING.md`.
5. Key art (#26) is a dependency of #83 and is still unpainted.
