# XoriaKit

Xoria's rules in Swift, for the native surfaces that can't run the Godot game: the iMessage game, the Watch app and other extensions (Technical design, Widgets and other native surfaces; issue #299).

- `Rules`, `Board`, `Record`: the same rules as `core/rules.gd`, `core/board.gd` and `core/record.gd`, with every rule toggle, and the same record JSON (`xoria-record`, version 1), so a game can move between XoriaKit and the full game.
- `Board.cellsText` and `landsText` write a game the way the widgets and the Live Activity read it.

The GDScript rules are the reference. `tests/test_rules_cases.gd` plays seeded games with every toggle and checks them against `Tests/XoriaKitTests/rules_cases.json`, and `swift test` here replays the same file. So a rules change that isn't made on both sides fails CI. After a deliberate rules change, write the file again and make the same change here:

```sh
XORIA_WRITE_CASES=1 godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig= -gtest=res://tests/test_rules_cases.gd -gexit
cd native/XoriaKit && swift test
```

`swift test` runs on Linux too (CI uses the `swift:6.1-jammy` image). The `native/` folder has a `.gdignore`, so Godot doesn't import it.
