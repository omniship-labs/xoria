# Art sources

Working files for Xoria's art. Godot ignores this folder. What the game loads is in `assets/art/`.

| Folder | What's in it |
| --- | --- |
| `lands/<land>/` | Everything for one land |
| `lands/<land>/paintings/` | Painted pictures: `concepts/` (the look), `pieces/` (single objects), `ground/` (clearing and path) |
| `lands/<land>/scripts/` | Scripts that build the land, its marks and its textures |
| `lands/<land>/textures/` | Textures the scripts cut from the paintings. Don't edit by hand |
| `lands/<land>/models/` | Blender files the scripts save. Don't edit by hand |
| `lands/<land>/renders/` | Pictures of the 3D models |
| `lands/<land>/prompts/` | Image prompts and batch files |
| `key_art/` | Key art pictures, prompts and layout script |
| `players/` | Cloud player pictures, prompts and scene script |
| `villagers/` | The villagers: who lives where, the script that builds them, and a line-up of each land's people |
| `game_center/` | Game Center achievement, leaderboard and challenge pictures and the scripts that draw them |
| `tools/` | Scripts that every land uses. Run `lighten_land.py` after building a land |
| `audio/` | Audio track's sources |
| `raw/` | Scratch output, not in git |

A new land copies `lands/pine_wood/`. Every picture and model also has a row in `LICENSING.md`.
