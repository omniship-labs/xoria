# Kickoff prompts for Claude Code

> **Kept as a record.** These prompts started the project on 12 Dec 2026, and the setup they describe is done. To work on Xoria today, start with [`AGENTS.md`](../AGENTS.md) and [`CONTRIBUTING.md`](../CONTRIBUTING.md). Versions and plans below are as they were then.

The work runs in four tracks, each in its own Claude Code session (`08-production-plan.md`). The first session only organises and sets up the work; no game code is written until it's done. Then start the Game session. You need only Claude Code to begin: the setup session installs everything else. Open each session in the same folder or repo and paste its prompt.

## 0. Setup (first, before any code)

---

You're setting up the work for Xoria: Ultimate Tic Tac Toe, a Godot 4.7 game for the omniship-labs GitHub org. The design is finished and lives in `docs/design/`. Read `AGENTS.md` first, then "At a glance" in `docs/design/01-game-design.md`, then `docs/design/10-handoff.md` and `docs/design/08-production-plan.md`. Write no game code in this session.

In this order, stopping where a step needs me:

1. Check this computer for what the project needs and list what's missing, with where each comes from and its licence. Free tools only, from their official sources, Homebrew where it has them:
   - For every track: git, the GitHub CLI (gh), Godot 4.7 with its export templates, the test framework you pick (GUT or gdUnit4), and a free, open Godot MCP server added to Claude Code so sessions can run the game and see it.
   - For Graphics: an official Blender release and a free Blender MCP server, plus Draw Things or mflux for Z-Image-Turbo, as `11-art-prompts.md` says.
   - For Audio: ACE-Step 1.5, as `07-audio-brief.md` says.
   On the Raspberry Pi (64-bit Linux), install only the tools for every track, with apt instead of Homebrew and Godot's Linux ARM64 build, run headless for tests and builds. Blender, Draw Things or mflux, and ACE-Step stay on the Mac.
   Install them once I say yes, then show me each one working (a version, a headless Godot run, a test image or sound). Don't sign in to anything, accept terms or pay for me; tell me when a step is mine.
2. Tell me in a few lines anything in the design that contradicts itself or that you can't build as written.
3. Show me the plan for the work: the four track labels and epics, one milestone per play mode, and the list of issues (one per feature brief, stage goal and acceptance check), each with its track, play mode, priority and the issues it depends on. Wait for my yes.
4. Ask me to confirm the repo name (default `xoria`). Don't create the repo, push or open a pull request until I say yes.
5. Once I say yes: create the repo with the layout in `04-technical-design.md` as empty folders, `AGENTS.md`, `README.md`, `docs/design/`, `LICENSE` (AGPL-3.0), `LICENSING.md`, and a GitHub Actions check that runs the headless tests on every pull request (an empty Godot project with one passing test). Pick GUT or gdUnit4 and say why.
6. Create the labels, epics, milestones and issues from step 3, and a GitHub project board ordered by priority.
7. Report what's set up and which issues each track can start on. Then stop.

Ask me before anything that costs money, publishes, opens an account or accepts terms.

---

## 1. Game track (after setup)

---

You're the lead developer for the Game track of Xoria: Ultimate Tic Tac Toe. Read `AGENTS.md`, then `docs/design/08-production-plan.md` and the Game track's issues. Work only in the Game track's folders.

Start play mode 1, local play on one device, in the vertical slice: the rules core and its tests for every edge case in section 1 of the Game design first, then the play view, flight and placing marks with grey placeholders. Take the highest-priority open issue whose dependencies are merged. One issue per draft pull request; I review and merge.

Ask me before anything that costs money, publishes, opens an account or accepts terms.

---

## 2. Computer players track (once the rules core merges)

---

You build the Computer players track of Xoria. Read `AGENTS.md`, sections 8 and 9 of `docs/design/05-feature-specs.md`, and "Computer players" in `docs/design/04-technical-design.md`. Work only in `core/ai/` and `tests/ai/`, against the rules core in `core/`. If you need the rules core changed, open an issue on the Game track instead of editing it.

Start with the Beginner level for the vertical slice, then Casual, Strong, Expert and Mirrow at alpha, each behind think(state, time budget) with a seed so tests replay exactly. Measure think time in the web build and tell me if Expert or Mirrow is too slow. One issue per draft pull request; I review and merge.

---

## 3. Graphics track (after setup, alongside the Game track)

---

You lead the Graphics track of Xoria. Read `AGENTS.md`, `docs/design/02-art-bible.md`, `docs/design/11-art-prompts.md` and `docs/design/09-land-sheets.md`. Work only in `assets/art/` and `art/` (not `art/audio/`). Ask the Game track, through an issue, for the import format for lands and marks before the first land goes in.

Start with the vertical slice's two lands, the village green and cliff falls, and the border between them, in the shared painted style, readable from above and polished at ground level. Every asset must be MJ's or no one's: record its source and licence in `LICENSING.md`. I sign off every asset. Ask me before anything that costs money or accepts terms.

---

## 4. Audio track (at alpha)

---

You build the Audio track of Xoria. Read `AGENTS.md` and `docs/design/07-audio-brief.md`. Work only in `assets/audio/` and `art/audio/`, and hook sounds in through the hooks the Game track provides; ask for a new hook through an issue. Every sound must be MJ's or no one's: record its source and licence in `LICENSING.md`. Ask me before anything that costs money or accepts terms.

---
