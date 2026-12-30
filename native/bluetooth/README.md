# Bluetooth on Windows and Linux

Godot can't reach a computer's Bluetooth, so this small Rust program does it for the game. It sits beside the game (`xoria-bluetooth.exe`, or `xoria-bluetooth` on Linux). Without it everything else works and there is just no Bluetooth.

- **Who starts it:** the game, when Play online first opens (`net/bluetooth_helper.gd`). It ends by itself when the game does.
- **How they talk:** over a socket on this computer only, one JSON object per line, the same lines as the phones' native code (listed in `addons/xoria_native/ios/XoriaNative.swift`). The program calls the game and has to know the one-time token the game started it with.
- **On the air:** it looks for Xoria's Bluetooth service and connects to every phone that offers it. Phones always do while Play online is open, so a computer plays with an iPhone, an iPad or an Android phone. Two computers don't find each other this way, since neither offers the service.
- **The radio:** the [btleplug](https://github.com/deviceplug/btleplug) library, which uses Windows' own Bluetooth (Windows 10 and later) and BlueZ on Linux.

## Build and test

```bash
cargo test --locked                                       # the pieces that need no radio
cargo build --locked                                      # on Linux: libdbus-1-dev and pkg-config
python3 ../../tests/bluetooth/run.py target/debug/xoria-bluetooth   # against a pretend phone (Linux)
```

`tools/ci/build_bluetooth.sh` makes the builds that ship, both from Linux. To try it from the editor, put the program in the folder Godot itself is in.

CI plays it against a pretend phone on Linux and starts it on a real Windows, but no CI machine has a radio: whether it finds a real phone is checked by hand.
