import json, sys, time, urllib.request

URL = "http://127.0.0.1:8190"
SECS = 45

SKETCHES = [
    ("a_storybook_folk", "warm storybook folk theme, wooden flute melody, nylon guitar, pizzicato strings, soft hand percussion, playful and gentle, fable, memorable hummable melody, instrumental", 92, "D major", "4"),
    ("b_music_box_waltz", "gentle lullaby waltz, music box and celesta melody, soft harp, warm cello, calm and whimsical, bedtime fable, memorable melody, instrumental", 84, "F major", "3"),
    ("c_village_band", "cheerful village band tune, accordion and fiddle melody, acoustic guitar, light frame drum, bouncy and playful, folk dance, memorable melody, instrumental", 112, "G major", "4"),
    ("d_small_orchestra", "small orchestral fable theme, oboe melody, warm strings, harp arpeggios, glockenspiel sparkle, calm and wondrous, adventure storybook, memorable melody, instrumental", 96, "Eb major", "4"),
]

def graph(prefix, tags, bpm, key, ts, seed):
    return {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "acestep_v1.5_turbo.safetensors", "weight_dtype": "default"}},
        # Low-memory loader from ~/dev/ComfyUI/custom_nodes/ace15_lite: the 0.6B encoder only, no 1.7B LM.
        "2": {"class_type": "ACE15LiteTextEncoderLoader", "inputs": {"clip_name": "qwen_0.6b_ace15.safetensors"}},
        "3": {"class_type": "VAELoader", "inputs": {"vae_name": "ace_1.5_vae.safetensors"}},
        "4": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.0}},
        "5": {"class_type": "TextEncodeAceStepAudio1.5", "inputs": {
            "clip": ["2", 0], "tags": tags, "lyrics": "[Instrumental]", "seed": seed, "bpm": bpm,
            "duration": SECS, "timesignature": ts, "language": "en", "keyscale": key,
            "generate_audio_codes": False, "cfg_scale": 2.0, "temperature": 0.85, "top_p": 0.9, "top_k": 0, "min_p": 0.0}},
        "6": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["5", 0]}},
        "7": {"class_type": "EmptyAceStep1.5LatentAudio", "inputs": {"seconds": SECS, "batch_size": 1}},
        "8": {"class_type": "KSampler", "inputs": {"model": ["4", 0], "positive": ["5", 0], "negative": ["6", 0], "latent_image": ["7", 0],
            "seed": seed, "steps": 8, "cfg": 1.0, "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0}},
        "9": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["8", 0], "vae": ["3", 0]}},
        "10": {"class_type": "SaveAudioAdvanced", "inputs": {"audio": ["9", 0], "filename_prefix": f"xoria-theme-sketch/{prefix}_s{seed}", "format": "flac"}},
    }

def post(p):
    req = urllib.request.Request(URL + "/prompt", json.dumps({"prompt": p}).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(req))["prompt_id"]

seeds = [int(s) for s in sys.argv[1:]] or [11, 29]
ids = []
import os
for prefix, tags, bpm, key, ts in [s for s in SKETCHES if s[0].startswith(os.environ.get("ONLY",""))]:
    for seed in seeds:
        ids.append(post(graph(prefix, tags, bpm, key, ts, seed)))
print("queued", len(ids))
t0 = time.time()
while True:
    q = json.load(urllib.request.urlopen(URL + "/queue"))
    if not q["queue_running"] and not q["queue_pending"]:
        break
    time.sleep(5)
print("done in", round(time.time() - t0), "s")
for i in ids:
    h = json.load(urllib.request.urlopen(f"{URL}/history/{i}")).get(i, {})
    print(i, h.get("status", {}).get("status_str"), [m for m in h.get("status", {}).get("messages", []) if m[0] == "execution_error"][:1])
