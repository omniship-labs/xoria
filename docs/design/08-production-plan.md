# Production plan

Who builds what, in which order, what each stage must prove, and what to cut if time runs short. This tab owns the stages; the acceptance checks for the first release are in the Handoff tab. Owner: MJ and the lead developer.

## Team

Xoria is built with free tools only (MJ, 11 Dec 2026). Godot, Blender and the Godot MCP server are free already, and the coding runs in Claude Code on MJ's existing Claude plan at no extra cost (MJ, 11 Dec 2026).

| Role | Does | Who | Free tools | Catch |
| --- | --- | --- | --- | --- |
| Owner and producer | Decides, keeps the decision log, runs playtests, merges every pull request and approves every asset | MJ | None | None |
| Lead developer | The Game track: rules, game scenes, play modes, nearby play, CI | AI agent | Claude Code on MJ's existing Claude plan, with the Godot MCP server so it can run the game and see it. Fallback: the Antigravity CLI on a free Google account | Uses the limits of MJ's Claude plan. Antigravity's free tier offers only Gemini 4 Hydrogen, on a weekly quota Google doesn't publish |
| Computer players developer | The Computer players track: every computer level and Mirrow | AI agent | A second Claude Code session on MJ's plan, working only in core/ai/ | Shares the plan's limits with the other tracks' sessions |
| Developer for small issues | Single issues, tests, bug fixes, export setup | AI agent | The same Claude Code setup | Shares the plan's limits |
| Code reviewer | Reviews every pull request before MJ merges it | AI agent | Aider or OpenCode with a free OpenRouter model such as Qwen3-Coder, a different model so it catches different mistakes | About 50 requests a day |
| Art lead | Leads the Graphics track: the look, the Art bible, reviewing every asset against it | AI agent; MJ signs off | Claude Code, reading renders and screenshots | Shares the plan's limits |
| Concept and texture painter | Concept art, land paintings, textures, store art | AI agent | Z-Image-Turbo (Apache 2.0) for everything: the key art, the sky and store art on MJ's Mac (Draw Things or mflux, in model mode), and the lands, borders, villagers, marks and textures pooled across MJ's Mac, Kaggle, Colab, Modal and Lightning AI's free tiers. No ChatGPT, Gemini or Cloudflare (MJ, 12 Dec 2026). The art prompts doc says how | Each free tier has its own limit (about 30 GPU hours a week on Kaggle, $30 a month on Modal). Check Kaggle's terms for commercial projects, and how Modal bills past its free $30, before using them |
| 3D artist | Lands, marks, villagers | AI agent | TRELLIS.2 (MIT) through the trellis-mac port on MJ's Mac, in model mode (12 GB cap), for starting shapes of props, mark pieces and villagers from concept pictures with transparent backgrounds; finishing, the shared villager rig and export in Blender through a Blender MCP server | It makes vertex colours, not texture maps, so pieces are repainted in Blender. It uses Meta's DINOv3, whose licence MJ accepted (12 Dec 2026). Hunyuan3D, RMBG-2.0 (CC BY-NC) and Meshy's free plan (CC BY) are left out |
| Audio designer | The Audio track: everything in the Audio brief | AI agent | ACE-Step 1.5 (MIT) on MJ's Mac, in model mode, for music, one-shots and ambient beds; Kaggle, Colab and Modal for batches; Kenney and Freesound CC0 sounds only. No Stable Audio (MJ, 12 Dec 2026). The Audio brief says how | One-shots from a music model may need trimming; CC0 packs fill the gaps |
| Testers | Playtests on phones and browsers at each stage | Friends and family, plus an AI agent | Claude Code through the Godot MCP server plays scripted games and runs the one-second readability check on screenshots; people judge the feel | Shares the plan's limits |

**What free costs (checked 11 Dec 2026):** the work is slower, because the free GPU, chat and review quotas are small and can change without notice, and the art is less polished, because the open image and 3D models trail the paid ones. Only the store fees can't be free: the App Store charges US$99 a year and Google Play a one-time US$25. The web build is on GitHub Pages for nothing.

**If paid tools are ever wanted:** the strongest picks on 11 Dec 2026 were Claude Fable 5.2 in Claude Code for coding and art review, Claude Sonnet 5.5 for small issues and testing, GPT-6.1 Sol in Codex for code review, GPT Image 2.6 for pictures, Meshy 7.1 and Tripo P2.0 for 3D, and ElevenLabs for sound and music. Models change fast, so recheck this table at the start of each stage.

## Tracks and play modes

The work splits into four tracks (MJ, 12 Dec 2026). Each track is a GitHub label with its own epic, runs in its own Claude Code session and owns its own folders, so two sessions never edit the same files. When a track needs another track's interface changed, it opens an issue on that track first. Priority 1 is built first.

| Priority | Track | Builds | Owns | Depends on |
| --- | --- | --- | --- | --- |
| 1 | Game | The rules core (feature 1); the play view, drone flight, placing marks, land wins, game over and every screen (features 2 to 7, 11 to 13); each play mode's flow; how villagers and rafts move (14, 15); nearby play (10); Explore (16); CI, exports and the release | `core/` except `core/ai/`, `game/`, `net/`, `tools/`, `.github/` and their tests | Nothing. It uses grey placeholders until Graphics and Audio deliver |
| 2 | Computer players | The levels: Beginner, Casual, Strong, Expert and Mirrow (features 8 and 9), and the Master level later, all behind think(state, time budget) | `core/ai/` and `tests/ai/` | The rules core from Game. Until that merges, it builds against the board and move format in the Technical design tab |
| 2 | Graphics | The look, the lands and borders, marks, villagers' models and animations, rafts, the sky, the logo, the icon and store art | `assets/art/`, and `art/` except `art/audio/` | The Art bible, and Game's import format for lands and marks before the first land goes in |
| 3 | Audio | All of the Audio brief | `assets/audio/` and `art/audio/` | Game's sound hooks and the land map. Starts at alpha |

Inside the tracks, the game is built one play mode at a time, and local play on one device comes first (MJ, 12 Dec 2026). Each play mode is a GitHub milestone.

| Priority | Play mode | Features | Tracks | Depends on | Stage |
| --- | --- | --- | --- | --- | --- |
| 1 | Local play: two people take turns on the same phone, tablet or computer, on grey meshes | 1 to 7, and undo from 11 | Game | Nothing | Vertical slice, done on the web and desktop; the phone check comes at alpha |
| 2 | Against the computer | 8 and 9, and the computer choice in New game | Computer players and Game | Local play working end to end | Beginner in the slice, the other four levels at alpha |
| 3 | Explore and photo mode | 16 | Game and Graphics | The world, camera and drone from local play | Alpha |
| 4 | Nearby play: Wi-Fi and browser join first, Bluetooth after | 10 | Game | The game record from local play, and the phone builds | Alpha |
| 5 | Online play with friends far away, and achievements (milestone M6) | 10a and 13b | Game | Nearby play | Alpha |
| 6 | Headsets: Quest, then Vision Pro, then phone AR | 17 to 19 | Game and Graphics | The first release | Later |

Save and resume (12), settings and themes (13), villagers (14) and the pirate cove rafts (15) serve every play mode, so they come in by alpha, each with the first mode that needs it.

## Stages and what each must prove

**Where it stands (22 Dec 2026):** play modes 1 to 4 and online play are built and playable, and all nine lands are in the game as first models. Still open before beta: the villagers' models, all sound and music, and checks on more real devices.

1. **Prototype. Done:** the Xoria 3D world prototype and the canvas.
2. **Vertical slice: proves the look and the feel.** The repo with a headless test run in CI and an empty web export live on GitHub Pages; the rules core with tests for every edge case; the camera, the drone flight and its camera touch; local play on one device on grey meshes for every land, mark and win, then the Beginner computer; on the web and desktop. It proves the feel and the readability of the grid early, without waiting for art (MJ, 12 Dec 2026). The painted look is proved by the Land art epic: one issue per land, each with its borders, marks and win looks, and one Game task that puts every land into the grid.
3. **Alpha: proves the whole game works.** Every first-release feature in, with placeholder art where needed: play modes 1 to 4, including Explore, all five computer opponents including Mirrow, undo, save and resume, settings and themes from design-beacon, nearby play and the phone builds.
4. **Beta: proves the content.** All nine lands and their borders, marks, villagers, the logo and sound. After this, only fixes, speed and polish.
5. **Release.** Every acceptance check in the Handoff tab passes, the web build is live and listed on the org homepage, the store apps are submitted, and desktop builds ship from release tags.
6. **Later.** Headsets (milestone M5), puzzles, replay analysis, and the Master computer level. Online play and achievements come before them, as milestone M6 (Decision, 17 Dec).

Game starts at once on grey meshes; Graphics starts at once on the key art and the Land art epic, which nothing in play mode 1 waits for; Computer players starts as soon as the rules core merges; Audio starts at alpha.

## Risks

| Risk | Why it matters | Plan |
| --- | --- | --- |
| The look on the web | The web renderer has fewer effects than desktop | Build the vertical slice for the web first and judge it there |
| Computer speed on the web | Expert and Mirrow may be slow in GDScript without threads | Measure in the slice; move the core to Rust if needed |
| Readability | Busy lands or swaying rafts could hide fields | The one-second readability check at every stage |
| Nearby play on iOS | Local network and Bluetooth permissions are strict | Build the WebSocket join first; native plugins after |
| AGPL and the App Store | The licences clash | The dual-licence setup in the Technical design tab, before submitting |
| Art scope | Nine lands with marks and villagers is the biggest job | The cut list below |
| Explore at ground level | Every land must hold up when the drone skims it | Each land issue in the Land art epic includes ground-level polish, judged in the land integration task |
| Comfort in a headset | A dropped frame or a moving view makes people feel sick | No camera moves; a headset budget per land; test every stage on a Quest 3 |
| Phone AR on iOS | Godot 4 has no maintained ARKit support | Quest first; phone AR only once a plugin works |

## If time runs short, cut in this order

1. Replay.
2. Bluetooth play (keep Wi-Fi and browser join).
3. Villager quirks (keep villagers working, walking and cheering).
4. Desktop builds (keep web and phones).
5. Land-specific win animations (keep one shared win with each land's material).

The rules, the five computer opponents, the nine lands, Explore and nearby play over Wi-Fi are never cut.

## How the work runs

- Every merge to main updates the web build on GitHub Pages, so MJ can always play the latest.
- A playtest at the end of each stage, on at least two phones and one browser.
- Any change to a decision goes in the decision log first, then the tab it touches, then the issues.
- An issue is done when its acceptance check passes, its tests are in, and anything only checked by hand says so.
