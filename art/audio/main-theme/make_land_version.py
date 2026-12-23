"""Re-voice the main theme for a land with ACE-Step 1.5 through ComfyUI.

Audio-to-audio: the chosen take is encoded to latents and re-sampled with a
partial denoise and the land's instruments in the prompt, so the tune, tempo
and length stay while the sound changes. Runs against a ComfyUI started with
`mmk comfyui` (offline, memory capped) and the ace15_lite text encoder node.

    MODE=codes python3 make_land_version.py <land>[,<land>...|all] <denoise> [seed ...]

MODE picks how the tune is carried over:
  codes  (default) melody codes from the waltz via the ace15_lite node, an
         empty latent and full denoise: new instruments, same tune
  ref    ComfyUI's Set Reference Audio (cover mode, but the waltz's sound
         is also passed in as the timbre reference)
  a2a    re-sample the waltz itself at partial denoise; keeps the sound too,
         so every land sounded the same (tried 23 Dec 2026)
"""
import os
import json, sys, time, urllib.request

URL = "http://127.0.0.1:8190"
SRC = "xoria_main_theme_src.flac"  # music box waltz, seed 29, copied into ComfyUI/input
SECS, BPM, KEY, TS = 45, 84, "C major", "3"  # the sketch came out in C
BASE = "gentle lullaby waltz, same melody, calm and whimsical fable, instrumental"

LANDS = {
    "pine_wood": "wooden music box and wooden flute lead, marimba, wooden chimes, plucked acoustic guitar, soft log drum, forest folk",
    "snowy_ridge": "glass bells and celesta lead, music box, soft airy pads, sleigh bells, crystalline winter",
    "cliff_falls": "solo violin lead, rising string ensemble, harp, misty and soaring",
    "rust_wastes": "harmonica lead, twangy electric guitar, metal percussion, junkyard clanks, dusty western",
    "blossom_hills": "bamboo flute shakuhachi lead, koto, soft wind chimes, gentle and floral",
    "village_green": "tin whistle lead, accordion, acoustic guitar, hand claps, village bell, pastoral",
    "pirate_cove": "squeezebox concertina lead, fiddle, upright bass, barrel drum, sea shanty",
    "jungle_falls": "bright wooden flute lead, marimba, kalimba, shakers and hand drums, lush tropical",
    "standing_stones": "wordless choir lead, low drone, frame drum, ancient and mysterious, night",
}


MODE = os.environ.get("MODE", "codes")


def graph(land, denoise, seed):
    tags = f"{LANDS[land]}, {BASE}"
    g = {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "acestep_v1.5_turbo.safetensors", "weight_dtype": "fp8_e4m3fn"}},
        "2": {"class_type": "ACE15LiteTextEncoderLoader", "inputs": {"clip_name": "qwen_0.6b_ace15.safetensors"}},
        "3": {"class_type": "VAELoader", "inputs": {"vae_name": "ace_1.5_vae.safetensors"}},
        "4": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.0}},
        "5": {"class_type": "TextEncodeAceStepAudio1.5", "inputs": {
            "clip": ["2", 0], "tags": tags, "lyrics": "[Instrumental]", "seed": seed, "bpm": BPM,
            "duration": SECS, "timesignature": TS, "language": "en", "keyscale": KEY,
            "generate_audio_codes": False, "cfg_scale": 2.0, "temperature": 0.85, "top_p": 0.9, "top_k": 0, "min_p": 0.0}},
        "6": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["5", 0]}},
        "7": {"class_type": "LoadAudio", "inputs": {"audio": SRC}},
        "8": {"class_type": "VAEEncodeAudio", "inputs": {"audio": ["7", 0], "vae": ["3", 0]}},
        "9": {"class_type": "KSampler", "inputs": {"model": ["4", 0], "positive": ["5", 0], "negative": ["6", 0], "latent_image": ["8", 0],
            "seed": seed, "steps": 8, "cfg": 1.0, "sampler_name": "euler", "scheduler": "simple", "denoise": denoise}},
        "10": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["9", 0], "vae": ["3", 0]}},
        "11": {"class_type": "SaveAudioAdvanced", "inputs": {"audio": ["10", 0],
            "filename_prefix": f"xoria-main-theme/{MODE}/{land}_d{int(denoise * 100)}_s{seed}", "format": "flac"}},
        "12": {"class_type": "EmptyAceStep1.5LatentAudio", "inputs": {"seconds": SECS, "batch_size": 1}},
        "13": {"class_type": "ACE15AudioCodesFromLatent", "inputs": {"model": ["4", 0], "conditioning": ["5", 0], "latent": ["8", 0]}},
        "14": {"class_type": "ReferenceTimbreAudio", "inputs": {"conditioning": ["5", 0], "latent": ["8", 0]}},
    }
    pos, lat = {"codes": ("13", "12"), "ref": ("14", "12"), "a2a": ("5", "8")}[MODE]
    g["9"]["inputs"]["positive"][0] = pos
    g["9"]["inputs"]["latent_image"][0] = lat
    return g


def post(p):
    req = urllib.request.Request(URL + "/prompt", json.dumps({"prompt": p}).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(req))["prompt_id"]


if __name__ == "__main__":
    lands = sys.argv[1].split(",") if sys.argv[1] != "all" else list(LANDS)
    denoises = [float(d) for d in sys.argv[2].split(",")]
    seeds = [int(s) for s in sys.argv[3:]] or [7]
    ids = [post(graph(l, d, s)) for l in lands for d in denoises for s in seeds]
    print("queued", len(ids))
    t0 = time.time()
    while True:
        q = json.load(urllib.request.urlopen(URL + "/queue"))
        if not q["queue_running"] and not q["queue_pending"]:
            break
        time.sleep(3)
    print("done in", round(time.time() - t0), "s")
    for i in ids:
        h = json.load(urllib.request.urlopen(f"{URL}/history/{i}")).get(i, {})
        print(i, h.get("status", {}).get("status_str"))
