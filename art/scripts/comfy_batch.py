#!/usr/bin/env python3
"""Queue Z-Image-Turbo pictures on a local ComfyUI (127.0.0.1 only) and wait.

Usage: comfy_batch.py SPEC.json [--only name1,name2] [--seeds 101,102] [--port 8188]

SPEC.json: {"shared": "...", "closing": "...", "views": {"slant": "...", "top": "..."},
            "pieces": [{"name", "text", "width", "height", "view"?, "frame"?: "scene"|"plain",
            "init"?: file in ComfyUI's input folder, "denoise"?, "mask"?: file there}]}
"scene" pieces get shared line + view words + text + closing line; "plain" pieces use text alone.
Outputs land in ComfyUI's output folder under xoria/<land>/<name>_s<seed>_*.png.
"""
import json, sys, time, urllib.request, argparse

ap = argparse.ArgumentParser()
ap.add_argument("spec"); ap.add_argument("--only", default="")
ap.add_argument("--seeds", default="101,102,103,104"); ap.add_argument("--port", type=int, default=8188)
a = ap.parse_args()
spec = json.load(open(a.spec))
url = f"http://127.0.0.1:{a.port}"
only = set(filter(None, a.only.split(",")))
seeds = [int(s) for s in a.seeds.split(",")]

def prompt_text(p):
    if p.get("frame", "scene") == "plain":
        return p["text"]
    return " ".join([p.get("shared", spec["shared"]), spec["views"][p.get("view", "slant")] + ".", p["text"], spec["closing"]])

def graph(text, w, h, seed, prefix, init=None, denoise=1, mask=None):
    g = {
        "1": {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": "z-image-turbo-Q4_K_M.gguf"}},
        "2": {"class_type": "CLIPLoaderGGUF", "inputs": {"clip_name": "Qwen3-4B-Q4_K_M.gguf", "type": "lumina2"}},
        "3": {"class_type": "VAELoader", "inputs": {"vae_name": "ae.safetensors"}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"text": text, "clip": ["2", 0]}},
        "5": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["4", 0]}},
        "6": {"class_type": "EmptySD3LatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
        "7": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3}},
        "8": {"class_type": "KSampler", "inputs": {"model": ["7", 0], "positive": ["4", 0], "negative": ["5", 0],
              "latent_image": ["6", 0], "seed": seed, "steps": 8, "cfg": 1, "sampler_name": "res_multistep",
              "scheduler": "simple", "denoise": denoise}},
        "9": {"class_type": "VAEDecode", "inputs": {"samples": ["8", 0], "vae": ["3", 0]}},
        "10": {"class_type": "SaveImage", "inputs": {"images": ["9", 0], "filename_prefix": prefix}},
    }
    if init:  # start from a picture in ComfyUI's input folder
        g["11"] = {"class_type": "LoadImage", "inputs": {"image": init}}
        g["6"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["11", 0], "vae": ["3", 0]}}
    if init and mask:  # repaint only the white parts of the mask
        g["12"] = {"class_type": "LoadImageMask", "inputs": {"image": mask, "channel": "red"}}
        g["13"] = {"class_type": "SetLatentNoiseMask", "inputs": {"samples": g["6"], "mask": ["12", 0]}}
        g["13"]["inputs"]["samples"] = ["6", 0]
        g["8"]["inputs"]["latent_image"] = ["13", 0]
    return g

def post(path, body):
    r = urllib.request.Request(url + path, json.dumps(body).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r))

queued = []
for p in spec["pieces"]:
    if only and p["name"] not in only:
        continue
    for s in seeds:
        prefix = f"xoria/{spec['land']}/{p['name']}_s{s}"
        pid = post("/prompt", {"prompt": graph(prompt_text(p), p["width"], p["height"], s, prefix, p.get("init"), p.get("denoise", 1), p.get("mask"))})["prompt_id"]
        queued.append((pid, prefix, time.time()))
print(f"queued {len(queued)}", flush=True)
t0 = time.time()
for pid, prefix, _ in queued:
    while True:
        h = json.load(urllib.request.urlopen(f"{url}/history/{pid}"))
        if pid in h:
            st = h[pid].get("status", {})
            files = [i["filename"] for o in h[pid]["outputs"].values() for i in o.get("images", [])]
            print(f"{time.time()-t0:6.0f}s {prefix} {st.get('status_str')} {files}", flush=True)
            break
        time.sleep(5)
