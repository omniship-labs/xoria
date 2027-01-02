# The ad and the store videos

Films the real game and edits the result into every size: the launch ad, wide and tall, and the store versions for iPhone, Mac and Google Play. There are two files to change.

| File | What it decides |
| --- | --- |
| `edit.toml` | The edit: which scenes, in what order, for how long, with which words, music and sounds. |
| `shots.toml` | The shots: which moves are played and where the camera goes. |

## What you need

Godot 4.8 (set `GODOT` to the program if it isn't on the path), Python 3.11 or later with Pillow (`pip install pillow`), and `ffmpeg`. Open the project in Godot once first, so its pictures are imported.

## Change the words, the order or a length

Edit `edit.toml`, then:

```sh
python3 tools/film/build.py edit                    # every video
python3 tools/film/build.py edit --video ad-wide    # just one
python3 tools/film/build.py edit --plain            # without words or logo
```

This uses the clips already filmed and takes a few minutes. On a new machine there are no clips yet: film them first, or put them in the folders below.

## Change what happens in a scene

Edit its entry in `shots.toml`, look at a few small pictures, then film that one scene:

```sh
python3 tools/film/build.py stills --only climb
python3 tools/film/build.py film --only climb
python3 tools/film/build.py edit
```

`--shape wide`, `tall` or `iphone` does only that shape. `python3 tools/film/build.py film` films everything again, for example after the game's look has changed. On a computer without a graphics card that takes about an hour.

## Where things go

Everything is made in `build/film/`, which Git leaves out: `<shape>/clips/` holds each scene as its own film without words, `<shape>/stills/` the small pictures, and `videos/` the finished videos. Set `XORIA_FILM` to use another folder.

## Rules to keep

- The launch ad says the game is in the App Store and on Google Play. It goes out only once that is true.
- App Store previews are 15 to 30 seconds, show only the game itself, and name no prices, other stores or devices. Google Play takes a YouTube link; the video must not name a price or tell people to download.
- The store badges are Apple's and Google's own artwork, so they aren't in this repo. Save them as `pictures/app-store.png` ([Apple](https://developer.apple.com/app-store/marketing/guidelines/)) and `pictures/google-play.png` ([Google](https://partnermarketinghub.withgoogle.com/brands/google-play/visual-identity/badge-guidelines/)); a missing one is left out of the ending. Don't recolour, redraw or animate them. Apple's comes first.
- Only the game's own music and sounds.
