"""Close the seams of the island's ground (decision, 25 Dec: no holes anywhere).

    pip install numpy scipy pillow embreex meshoptimizer
    python art/island/scripts/island_seams.py

Run it last, after island_edges.py and lighten_land.py, and whenever a land's ground changes: it works
on the models the game loads. Every land's ground is a sheet, and where two sheets meet, at a border
between lands or where a land runs on to the rim, one often lies a little higher than the other or stops
just short of it. From above that is a line; from a walker's height one looks in under the ground.

So along every open edge of the ground this hangs a bank, down to whatever lies below it, or across to the
ground on the far side of the gap, in the ground's own colour there. Where the ground's edge lies on other ground, or under it, nothing is needed.

Under all of it runs a floor of dark earth, just below the lowest the ground comes to there, so that a
crack too fine for a bank shows soil and never the sky. Banks and floor go into
assets/art/island/island_fill.glb as "seam__own", one mesh per land, over any from an earlier run.
"""
import io, json, re, struct, sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import minimum_filter, uniform_filter
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh

here = Path(__file__).resolve()
repo = here.parents[3]
sys.path.insert(0, str(repo / "art/tools"))
sys.path.insert(0, str(here.parent))
from lighten_land import SWAY, WAVES, Model  # noqa: E402
import rim  # noqa: E402

LANDS = ["pine_wood", "snowy_ridge", "cliff_falls", "rust_wastes", "village_green", "pirate_cove",
         "blossom_hills", "jungle_falls", "standing_stones"]
FILL = repo / "assets/art/island/island_fill.glb"
NAME = "seam__own"
# The ground's sheets, by the start of their names. The rest only counts as what a bank may stand on.
GROUND = ("ground", "beyond_", "fill__", "hills_", "dunes_", "north_snow", "east_edge", "south_edge", "cliff_lip", "sandbar",
          "terraces", "banks", "river_bed", "drifts", "ocean", "water")
STEP = 0.4  # metres between the points along an edge
FLUSH = 0.012  # a step lower than this shows only the floor's soil, as a crack does
ACROSS = 1.2  # the widest gap that is bridged
DEEP = 0.6  # how far a bank goes down where nothing lies below
UNDER = 0.08  # and how far it goes into what does
DARK = 0.8  # a bank faces away from the sky
CELL = 1.0  # the floor's squares
BELOW = 0.12  # and how far under the ground it lies
FLOOR = 28.3  # how far out it runs: the cliffs close the rest
SOIL = 0.35  # how much of the ground's light is left down there
UP = np.array([0.0, 1.0, 0.0])


def centre(land):
    i = LANDS.index(land)
    return np.array([(i % 3 - 1) * 12.0, 0.0, (i // 3 - 1) * 12.0])


def picture_of(model, path, mat, known={}):
    """The material's picture as numbers, or None."""
    tex = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
    if tex is None:
        return None
    n = model.doc["textures"][tex["index"]]["source"]
    if (path, n) not in known:
        image = model.doc["images"][n]
        if "uri" in image:
            raw = (path.parent / image["uri"]).read_bytes()
        else:
            view = model.doc["bufferViews"][image["bufferView"]]
            raw = model.blob[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]]
        known[path, n] = np.asarray(Image.open(io.BytesIO(raw)).convert("RGB"), float) / 255
    return known[path, n]


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def pieces():
    """Every mesh of the lands and the fill, in the board's space."""
    out, lent = [], {}
    for land in LANDS:
        path = repo / f"assets/art/{land}/{land}.glb"
        model = Model(path)
        for name, mesh, xf in model.placed():
            for prim in model.doc["meshes"][mesh]["primitives"]:
                mat = model.doc["materials"][prim["material"]]
                lent.setdefault((land, name), picture_of(model, path, mat))
                out.append(piece(model, land, name, prim, mat, xf, picture_of(model, path, mat)))
    model = Model(FILL)
    nodes = model.doc["nodes"]
    for holder in nodes:
        for i in holder.get("children", []):
            name = re.sub(r"\.\d{3}$", "", nodes[i].get("name", ""))
            if "mesh" not in nodes[i] or name == NAME:
                continue
            for prim in model.doc["meshes"][nodes[i]["mesh"]]["primitives"]:
                mat = model.doc["materials"][prim["material"]]
                out.append(piece(model, holder["name"], name, prim, mat, np.eye(4), lent.get((holder["name"], name.split("__")[1]))))
    return out


def piece(model, land, name, prim, mat, xf, picture):
    at = prim["attributes"]
    points = model.read(at["POSITION"]).astype(float) @ xf[:3, :3].T + xf[:3, 3] + centre(land)
    index = model.read(prim["indices"]).reshape(-1, 3).astype(int)
    if np.linalg.det(xf[:3, :3]) < 0:
        index = index[:, ::-1]
    colour = np.ones((len(points), 3))
    if "COLOR_0" in at:
        c = model.read(at["COLOR_0"])
        colour = c[:, :3].astype(float) / (np.iinfo(c.dtype).max if c.dtype.kind == "u" else 1)
    if picture is not None and "TEXCOORD_0" in at:
        uv = model.read(at["TEXCOORD_0"]).astype(float)
        h, w = picture.shape[:2]
        colour = colour * linear(picture[(uv[:, 1] * h).astype(int) % h, (uv[:, 0] * w).astype(int) % w])
    hard = not any(w in mat["name"] for w in SWAY + ("rope", "fall", "bush", "surf", "foam", "rainbow"))
    return dict(land=land, name=name, points=points, index=index, colour=colour, hard=hard,
                ground=hard and name.startswith(GROUND), water=any(w in mat["name"] for w in WAVES) or name == "ocean")


class Things:
    """What a ray meets, seen from either side."""

    def __init__(self, tris):
        self.scene = rtcore_scene.EmbreeScene()
        TriangleMesh(self.scene, tris.reshape(-1, 3).astype(np.float32), np.arange(len(tris) * 3).reshape(-1, 3).astype(np.int32))

    def far(self, start, way, most=100.0):
        """How far each ray goes, `most` where it meets nothing."""
        way = np.broadcast_to(way, start.shape).astype(np.float32)
        hit = self.scene.run(start.astype(np.float32), way.copy(), query="INTERSECT", output=True, dists=np.full(len(start), most, np.float32))
        return np.where(hit["primID"] >= 0, hit["tfar"], most)


def open_edges(p):
    """The edges only one triangle has: (their two points, the triangle's third, both points' colours)."""
    key, kind = np.unique(np.round(p["points"] * 1000).astype(np.int64), axis=0, return_inverse=True)
    f = kind.reshape(-1)[p["index"]]
    whole = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 2] != f[:, 0])
    f, own = f[whole], p["index"][whole]
    a, b, c = (np.concatenate([own[:, np.roll([0, 1, 2], -k)[q]] for k in range(3)]) for q in range(3))
    fa, fb = (np.concatenate([f[:, np.roll([0, 1, 2], -k)[q]] for k in range(3)]) for q in range(2))
    alone = ~np.isin(fa * len(key) + fb, fb * len(key) + fa)
    return [v[alone] for v in (a, b, c)]


def banks(p, things):
    """The points, triangles and colours of the banks along one sheet's open edges."""
    pts = p["points"]
    a, b, c = open_edges(p)
    flat = lambda v: v * (1, 0, 1)
    along = flat(pts[b] - pts[a])
    long = np.linalg.norm(along, axis=1)
    keep = (long > 1e-4) & (np.hypot(*((pts[a] + pts[b]) / 2)[:, [0, 2]].T) < rim.RADIUS - 0.02)
    a, b, c, along = a[keep], b[keep], c[keep], along[keep] / long[keep, None]
    if not len(a):
        return None
    out = np.cross(along, UP)
    out *= np.where((out * (pts[c] - pts[a])).sum(1) > 0, -1, 1)[:, None]
    # Out at a corner is halfway between its two edges, so that the bank turns it in one piece.
    spot = lambda i: [tuple(v) for v in np.round(pts[i] * 1000).astype(int)]
    mean = {}
    for ends in (a, b):
        for k, o in zip(spot(ends), out):
            mean[k] = mean.get(k, 0) + o
    turned = lambda ends: np.array([mean[k] / max(np.linalg.norm(mean[k]), 0.3) for k in spot(ends)])
    oa, ob = turned(a), turned(b)
    # Points along every edge, a step apart.
    top, way, tint, strips = [], [], [], []
    for n, (i, j) in enumerate(zip(a, b)):
        many = max(1, int(np.ceil(np.linalg.norm(pts[i] - pts[j]) / STEP)))
        t = np.linspace(0, 1, many + 1)[:, None]
        first = len(top)
        top += list(pts[i] * (1 - t) + pts[j] * t)
        way += list(oa[n] * (1 - t) + ob[n] * t)
        tint += list(p["colour"][i] * (1 - t) + p["colour"][j] * t)
        strips += [(first + k, first + k + 1, n) for k in range(many)]
    top, way, tint = np.array(top), np.array(way), np.array(tint)
    low, needed, gap = feet(top, way, things)
    if p["water"]:  # it lies in its bed, but may stop short of a shore
        needed = gap
    faces = []
    for i, j, n in strips:
        if needed[i] or needed[j]:
            quad = np.array([top[i], top[j], low[j], low[i]])
            normal = np.cross(quad[1] - quad[0], quad[3] - quad[0]) + np.cross(quad[3] - quad[2], quad[1] - quad[2])
            order = [(0, 1, 2), (0, 2, 3)] if normal @ (out[n] + 0.3 * UP) > 0 else [(0, 2, 1), (0, 3, 2)]
            faces += [([quad[k] for k in tri], [tint[(i, j, j, i)[k]] * (1 if k < 2 else DARK) for k in tri]) for tri in order]
    if not faces:
        return None
    # Nothing past the rim: what hangs over it is pulled in to it.
    tris = np.array([f[0] for f in faces])
    reach = np.maximum(np.hypot(tris[..., 0], tris[..., 2]), 1e-6)
    tris[..., [0, 2]] *= np.minimum(1, rim.RADIUS / reach)[..., None]
    return tris, np.array([f[1] for f in faces])


def feet(top, way, things):
    """Where a bank from each point ends, and whether one is needed there."""
    beside = top + way * 0.012
    # Just past the edge: is there something over it (it lies buried), and how far below is the next thing?
    buried = things.far(beside + UP * 0.004, UP, 0.4) < 0.4
    drop = things.far(beside + UP * 0.012, -UP) - 0.012
    drop = np.where(drop < -FLUSH, 0, drop)
    low = top - UP * 0.03
    near = drop < DEEP * 2.5
    low[near] = (top + way * 0.004 - UP * (np.maximum(drop, 0) + UNDER)[:, None])[near]
    # Nothing near below: look for the far side of the gap.
    gap = ~near & ~buried
    low[gap] = (top - UP * DEEP)[gap]
    left = np.flatnonzero(gap)
    for w in np.arange(0.03, ACROSS, 0.03):
        if not len(left):
            break
        start = top[left] + way[left] * w + UP * 0.6
        fall = things.far(start, -UP) - 0.6
        found = fall < DEEP * 2.5
        on = left[found]
        low[on] = top[on] + way[on] * (w + 0.05) - UP * (np.maximum(fall[found], 0) + 0.03)[:, None]
        left = left[~found]
    return low, ~buried & (drop > FLUSH), gap


def floor(sheets):
    """The soil under the ground: its triangles, their colours and the land each belongs to."""
    tris = np.concatenate([p["points"][p["index"]] for p in sheets])
    tint = np.concatenate([p["colour"][p["index"]].mean(1) for p in sheets])
    fine = 5  # looks at the ground this often to a square's side
    n = int(np.ceil(rim.RADIUS / CELL))
    line = np.arange(-n * fine, n * fine + 1) * CELL / fine
    x, z = np.meshgrid(line, line, indexing="ij")
    start = np.stack([x.reshape(-1), np.full(x.size, 40.0), z.reshape(-1)], 1)
    hit = Things(tris).scene.run(start.astype(np.float32), np.broadcast_to(-UP, start.shape).astype(np.float32).copy(),
                                 query="INTERSECT", output=True)
    met = hit["primID"] >= 0
    level = np.where(met, 40 - hit["tfar"], np.inf)
    # The lowest anywhere on the squares round each corner, so that no square comes up through the ground.
    low = minimum_filter(level.reshape(x.shape), 2 * fine + 1, mode="nearest")[::fine, ::fine] - BELOW
    shade = np.where(met[:, None], tint[hit["primID"]], 0).reshape(*x.shape, 3)
    share = np.maximum(uniform_filter(met.reshape(x.shape).astype(float), 2 * fine + 1)[::fine, ::fine], 1e-6)
    colour = np.stack([uniform_filter(shade[..., k], 2 * fine + 1)[::fine, ::fine] for k in range(3)], -1) / share[..., None]
    at = np.arange(-n, n + 1) * CELL
    X, Z = np.meshgrid(at, at, indexing="ij")
    corner = np.stack([X, low, Z], -1)
    fits = np.isfinite(low) & (np.hypot(X, Z) < FLOOR)
    faces, colours, lands = [], [], []
    for i in range(len(at) - 1):
        for j in range(len(at) - 1):
            for tri in (((i, j), (i, j + 1), (i + 1, j + 1)), ((i, j), (i + 1, j + 1), (i + 1, j))):
                if all(fits[t] for t in tri):
                    faces.append([corner[t] for t in tri])
                    colours.append([colour[t] * SOIL for t in tri])
                    col, row = (min(2, max(0, int((v + CELL / 2 + 18) // 12))) for v in (at[i], at[j]))
                    lands.append(LANDS[row * 3 + col])
    return np.array(faces), np.array(colours), np.array(lands)


def add(model, meshes):
    """Puts the banks into the fill's model."""
    doc = model.doc
    names = {n.get("name"): i for i, n in enumerate(doc["nodes"])}
    mat = next(i for i, m in enumerate(doc["materials"]) if m["name"] == "fill-vcol")
    blob = bytearray(model.blob)

    def store(v, kind):
        blob.extend(b"\0" * (-len(blob) % 4))
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": v.nbytes})
        blob.extend(v.tobytes())
        doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126 if v.dtype == np.float32 else 5125,
                                 "count": len(v), "type": kind, **({"min": v.min(0).tolist(), "max": v.max(0).tolist()} if kind == "VEC3" else {})})
        return len(doc["accessors"]) - 1

    for land, (tris, colour) in meshes.items():
        tris = tris - centre(land)
        normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
        normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-12)
        # Lit half as the ground it hangs from, so that it reads as the ground's own turned edge.
        normal = normal + UP
        normal /= np.linalg.norm(normal, axis=1, keepdims=True)
        rows = np.concatenate([tris.reshape(-1, 3), np.repeat(normal, 3, 0), colour.reshape(-1, 3)], 1).astype(np.float32)
        used, back = np.unique(rows, axis=0, return_inverse=True)
        attributes = {"POSITION": store(used[:, :3].copy(), "VEC3"), "NORMAL": store(used[:, 3:6].copy(), "VEC3"),
                      "COLOR_0": store(used[:, 6:].copy(), "VEC3")}
        prim = {"attributes": attributes, "indices": store(back.reshape(-1).astype(np.uint32), "SCALAR"), "material": mat}
        old = next((i for i in doc["nodes"][names[land]].get("children", []) if doc["nodes"][i].get("extras", {}).get("seam")), None) if land in names else None
        if old is not None:
            doc["meshes"][doc["nodes"][old]["mesh"]]["primitives"] = [prim]
            continue
        doc["meshes"].append({"name": NAME, "primitives": [prim]})
        doc["nodes"].append({"name": NAME, "mesh": len(doc["meshes"]) - 1, "extras": {"seam": True}})
        child = len(doc["nodes"]) - 1
        if land not in names:
            doc["nodes"].append({"name": land})
            names[land] = len(doc["nodes"]) - 1
            doc["scenes"][doc.get("scene", 0)]["nodes"].append(names[land])
        doc["nodes"][names[land]].setdefault("children", []).append(child)
    model.blob = bytes(blob)
    drop_unused(model)


def drop_unused(model):
    """Leaves out the numbers nothing uses any more, such as an earlier run's banks."""
    doc = model.doc
    used = sorted({i for m in doc["meshes"] for p in m["primitives"] for i in [p["indices"], *p["attributes"].values()]})
    where = {i: n for n, i in enumerate(used)}
    doc["accessors"] = [doc["accessors"][i] for i in used]
    for m in doc["meshes"]:
        for p in m["primitives"]:
            p["indices"] = where[p["indices"]]
            p["attributes"] = {k: where[i] for k, i in p["attributes"].items()}
    held = sorted({a["bufferView"] for a in doc["accessors"]} | {i["bufferView"] for i in doc.get("images", []) if "bufferView" in i})
    where = {i: n for n, i in enumerate(held)}
    doc["bufferViews"] = [doc["bufferViews"][i] for i in held]
    for a in doc["accessors"] + [i for i in doc.get("images", []) if "bufferView" in i]:
        a["bufferView"] = where[a["bufferView"]]


if __name__ == "__main__":
    everything = pieces()
    things = Things(np.concatenate([p["points"][p["index"]] for p in everything if p["hard"]]))
    meshes = {}
    soil, soil_colour, under = floor([p for p in everything if p["ground"]])
    for land in LANDS:
        found = [q for q in (banks(p, things) for p in everything if p["ground"] and p["land"] == land) if q]
        found.append((soil[under == land], soil_colour[under == land]))
        meshes[land] = tuple(np.concatenate(v) for v in zip(*found))
        print(land, len(meshes[land][0]), "triangles, the floor's", len(found[-1][0]))
    model = Model(FILL)
    add(model, meshes)
    model.write(FILL)
