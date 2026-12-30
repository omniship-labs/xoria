# Bluetooth on computers

Godot can't reach a computer's Bluetooth, so this small program does it for the game: in Rust on Windows and Linux (`src`), in Swift on the Mac (`mac`). It sits beside the game (`xoria-bluetooth.exe`, or `xoria-bluetooth` on Linux and inside `Xoria.app/Contents/MacOS` on the Mac). Without it everything else works and there is just no Bluetooth.

- **Who starts it:** the game, when Play online first opens (`net/bluetooth_helper.gd`). It ends by itself when the game does.
- **How they talk:** one JSON object per line, the same lines as the phones' native code (listed in `addons/xoria_native/ios/XoriaNative.swift`). On Windows and Linux over a socket on this computer only: the program calls the game and has to know the one-time token the game started it with. On the Mac through the program's input and output, because the Mac App Store app may not listen on a socket.
- **On the air, Windows and Linux:** it looks for Xoria's Bluetooth service and connects to every device that offers it. Phones, tablets and Macs always do while Play online is open. Two of these computers don't find each other this way, since neither offers the service.
- **On the air, Mac:** it is the iPhone's own Bluetooth code (`addons/xoria_native/ios/XoriaBle.swift`), which offers the service as well as looking for it, so a Mac plays with everything that has Bluetooth, other Macs included.
- **The radio:** the [btleplug](https://github.com/deviceplug/btleplug) library on Windows (its own Bluetooth, Windows 10 and later) and Linux (BlueZ), and Apple's CoreBluetooth on the Mac.

## Build and test

```bash
cargo test --locked                                       # the pieces that need no radio
cargo build --locked                                      # on Linux: libdbus-1-dev and pkg-config
python3 ../../tests/bluetooth/run.py target/debug/xoria-bluetooth   # against a pretend phone (Linux)
```

`tools/ci/build_bluetooth.sh` makes the builds that ship: Windows and Linux from Linux, the Mac's on a Mac just before each app is signed (`.github/actions/mac-notarize` for the download, `testflight-mac` for the App Store). The unsigned Mac zip a pull request makes has none. To try it from the editor, put the program in the folder Godot itself is in.

CI plays it against a pretend phone on Linux and starts it on a real Windows and a real Mac, but no CI machine has a radio: whether it finds a real phone is checked by hand.
