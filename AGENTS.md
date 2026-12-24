# Working on Xoria

For people and coding agents working in this repo. Xoria: Ultimate Tic Tac Toe is ultimate tic-tac-toe played across nine lands of one living, painted 3D world, built in Godot 4.8 with GDScript. The design is in `docs/design/`, starting with "At a glance" at the top of `01-game-design.md`.

## Where things live

| Question | File in `docs/design/` |
| --- | --- |
| Rules, modes, camera, the world | `01-game-design.md` |
| The look, logo, type, art pipeline, asset specs | `02-art-bible.md`, `11-art-prompts.md` |
| Story, the lands' people, names we use | `03-story-bible.md`, `09-land-sheets.md` |
| Engine, architecture, repo layout, nearby and online play, budgets, headsets, licence | `04-technical-design.md` |
| One brief per feature, with acceptance checks | `05-feature-specs.md` |
| Every screen and flow | `06-ux-spec.md` |
| Sound and music | `07-audio-brief.md` |
| Team, tracks, play modes, priorities, dependencies, stages, risks, cuts | `08-production-plan.md` |
| Acceptance checks, decision log, open questions | `10-handoff.md` |

Each fact lives in one file and the others point to it. The mockups are on MJ's canvas "Xoria visuals and UX" (tabs Story, Gameplay, Lands, Brand); ask MJ for a screenshot of a board when a screen's look matters.

## Where the work is tracked

GitHub issues. Each of the four tracks in `08-production-plan.md` is a label with its own epic, and each play mode is a milestone. Every feature brief, stage goal and acceptance check is an issue with its track's label, its play mode's milestone, its priority and the issues it depends on. (Beads is the alternative MJ may choose; never run both.) A pull request says on its issue what's done, what's left, and what was only checked by hand or not yet seen working.

## Tracks

Each track runs in its own Claude Code session and edits only its own folders, so two sessions never touch the same files.

| Track | Priority | Owns | Waits for |
| --- | --- | --- | --- |
| Game | 1 | `core/` except `core/ai/`, `game/`, `net/`, `tools/`, `.github/`, their tests | Nothing |
| Computer players | 2 | `core/ai/`, `tests/ai/` | The rules core from Game |
| Graphics | 2 | `assets/art/`, `art/` except `art/audio/` | Game's import format for lands and marks |
| Audio | 3 | `assets/audio/`, `art/audio/` | Alpha, and Game's sound hooks |

- Work on the highest-priority open issue of your track whose dependencies are merged.
- Need another track's code or interface changed? Open an issue on that track and wait; don't edit its folders.
- Play modes come in order: 1 local play on one device, 2 against the computer, 3 Explore and photo mode, 4 nearby play, then online play (milestone M6), and headsets (M5) after the first release. Don't start a mode's issues before the one it depends on works.

## Rules for every change

- **One issue per pull request,** opened as a draft. MJ reviews and merges; never push to `main`.
- **Fill in "For testers"** in every pull request: one "What changed:" line and one or two "What to test:" lines, each one short sentence for someone playing the game (what they see or feel, and what to try), with no file names, numbers or technical words; or "Nothing" when testers can't see the change. The release notes of every nightly, stable release and TestFlight build are these lines, word for word (`tools/ci/release_notes.py`). A pull request without them is left out of the notes.
- **Tests are required.** Logic lives in `core/` (plain GDScript, no nodes) and is tested headless. CI runs the tests on every pull request and must stay green. Never skip, disable or loosen a test to get a change through.
- **Scenes, art and feel** are checked by hand on real devices. Until someone has, say so plainly in the pull request.
- **Measure with the tools in the game.** The frame meter, the performance check and the pause log are a standing part of it (decision, 24 Dec): a change that adds to the picture or to play keeps them up to date (`docs/phones.md`, Keeping the tools up with the game).
- **Write decisions in neutral words.** Never quote MJ word for word in issues, pull requests, commits, code, comments or docs; paraphrase the decision (for example "Decision (12 Dec): ...").
- **Change a decision in `10-handoff.md` first,** then the file it touches, then the issues.
- **Ask MJ** before anything that costs money, publishes, creates a repo or account, or accepts terms.

## Decisions already made (don't reopen without MJ)

- Godot 4.8, GDScript (not C#). Rust through godot-rust only if a measurement says the computer players are too slow on the web.
- Three layers: `core/` (rules and computer players), `game/` (scenes), `net/` (nearby and online play behind one transport). Each calls only the layer below.
- Play camera looks down on one land at a slant (60 degrees off straight down; the whole-world view 30); a drone flight carries it to the next land between turns. Explore mode is drone flight only, no walking, with a photo mode.
- One shared painterly style with a light flavour per land. Whole-picture effects go where each renderer draws them: glow and a colour grade on every build, depth of field in photo mode on desktop and phones, none in a headset yet (`game/world/post_effects.gd`). The look must work in the Compatibility renderer first, since the web build is seen first.
- The marks on the board keep their land's natural colour: shape alone tells cross from ring (MJ, 13 Dec). Where a player is shown by colour (logo, interface), cross is cool blue and ring warm amber; a computer player's name is violet. Place names are for the team only; the game never shows them.
- Headset-ready from the first sprint: the world is one real-scale scene, the game never moves the camera, and input arrives as a ray. A pull request that breaks these isn't merged.
- Code is AGPL-3.0. The web build uses the export without threads.
- UI colours and reading font come from `@omniship-labs/design-beacon` tokens, never raw values. Almendra is only for the logo, titles and big moments, at 24 px or above.
- Free tools only. **Every asset is MJ's or no one's:** outputs of open models MJ runs (Z-Image-Turbo for pictures, TRELLIS.2 for 3D starting shapes, ACE-Step for sound and music), CC0 or public domain. No chat or cloud generators such as ChatGPT, Gemini, Cloudflare or Stable Audio. Nothing under CC BY, NC or terms where someone else keeps rights. Models run on MJ's Mac only in model mode (other apps closed, 12 GB cap). Record each asset's source and licence in `LICENSING.md`. Fonts are the exception: open source fonts (such as SIL OFL) or fonts free to use with attribution, credited in `LICENSING.md`.

## Things that will trip you up

- The web build has no threads: the computer players think in small slices each frame there.
- A browser can't search the local network, so it always joins a friend by code, QR code or invite link.
- Pirate cove rafts sway: field picking uses the same wave function as the water shader, so taps still land.
- UI colours come from `game/ui/theme_tokens.gd`, which `tools/theme/export_theme.mjs` writes from design-beacon's public repository: never edit it by hand, and run the export after changing `tools/theme/xoria.css`.
