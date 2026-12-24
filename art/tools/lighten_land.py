"""Makes the lands' models lighter without changing how they look (issue #71).

    pip install numpy scipy embreex meshoptimizer
    python art/tools/lighten_land.py            # every land
    python art/tools/lighten_land.py jungle_falls village_green

Run it after a land's own build script, which writes the full model to
assets/art/<land>/<land>.glb; this rewrites that file in place, then import and
run the tests (tests/test_land_triangles.gd holds each land to its budget).
Running it twice is safe: a light model hardly changes.

Three steps, piece by piece:

1. Triangles nobody can see go: the undersides of rocks, the parts of a snow
   drift inside the next one, ground under a canal bed. Rays run from each
   triangle toward every place a camera can be; if none gets out, it is hidden.
   A piece only hides behind itself and behind the land's big still pieces,
   because the game fades small props that stand in the camera's way.
2. What is left is simplified: corners that lie within a few millimetres of the
   surface without them are dropped. Flat ground needs few triangles, a slope
   keeps its own. Colours and pictures are carried over from the old surface.
3. The game draws a triangle from its front only, so where a camera can see one from behind (the
   inside of a cart, the underside of a roof) it would look straight through: those get a back.

Pieces whose corners a shader moves (waves, swaying ropes and leaves) keep them
where the movement needs them.
"""
import ctypes, json, struct, sys, time
from pathlib import Path
import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
from meshoptimizer._loader import lib
from scipy.spatial import cKDTree

LANDS = ("blossom_hills", "cliff_falls", "jungle_falls", "pine_wood", "pirate_cove", "rust_wastes",
         "snowy_ridge", "standing_stones", "village_green", "island_fill")
REPO = Path(__file__).resolve().parents[2]

# How far a surface may move, in metres. On a phone a land is about 700 pixels across at the
# closest play view, so a pixel covers about 17 mm.
ERROR = 0.006
# Loose natural shapes, where nobody can tell a stone from the same stone with fewer facets.
ROUGH = 0.012
ROUGH_PIECES = ("border_", "drifts", "bank", "headland", "stream", "bright_fall", "pool", "sea_fall", "mouth_rocks",
                "cliff_lip", "haycocks", "rock", "ferns_and_leaves", "platform_vines", "cliff_plants", "frozen_fall")
# The round island's fill lies a hair above the ground it covers, so it may barely move.
CLOSE = 0.003
CLOSE_PIECES = ("fill__",)
# Materials a shader moves by its corners' own places or numbers: never simplified.
WAVES = ("water", "rope", "fall", "bush", "door", "surf", "foam", "rainbow")
# Materials that sway: simplified (their leaves bend as one), but they hide nothing.
SWAY = ("fern", "needles", "tufts", "meadow")
# Pieces the game moves: what hides them now may not in a moment, so only they hide themselves.
MOVES = ("raft", "sheep", "mill_sails", "deer", "jay", "buggy")
# Pieces that hide nothing because you can see through or past them.
THIN = ("water", "fall", "surf", "ocean", "mist", "pool", "stream")

COLOUR_WEIGHT = 0.04  # metres of error for a full step from black to white
NORMAL_WEIGHT = 0.06  # metres of error for a normal turned by one
FINE = 0.05  # metres between the spots looked at on a big triangle that seems hidden
REACH = 2.5  # a triangle that can be seen from this far away can be seen
ROOM = 12.0  # nothing in a land is hollow for longer than this
BEHIND = 0.2  # a drawn surface this close behind a missing back hides that it is missing
# Ground: what lies under its open edges is the island's cliffs, and the next land's ground.
GROUNDS = ("ground", "hills_", "dunes_", "beyond_", "drifts", "north_snow", "east_edge", "south_edge", "cliff_lip", "border_",
           "tree_")  # and trees, whose crowns are leaves on every side
GLIMPSE = 3  # a back seen from fewer of the 200 directions than this is a hairline crack

TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
CODES = {np.dtype(v): k for k, v in TYPES.items()}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
ABSOLUTE = 1 << 2

_simplify = lib.meshopt_simplifyWithAttributes
_simplify.restype = ctypes.c_size_t
_simplify.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t,
                      ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t,
                      ctypes.c_float, ctypes.c_uint, ctypes.c_void_p]


class Model:
    """A .glb: read its numbers, swap a piece's triangles, write it back."""

    def __init__(self, path):
        data = Path(path).read_bytes()
        n = struct.unpack("<I", data[12:16])[0]
        self.doc, self.blob = json.loads(data[20:20 + n]), data[28 + n:]
        self.swapped = {}  # accessor number: its new numbers

    def read(self, i):
        a = self.doc["accessors"][i]
        view, kind, wide = self.doc["bufferViews"][a["bufferView"]], TYPES[a["componentType"]], WIDTH[a["type"]]
        assert view.get("byteStride", 0) in (0, wide * np.dtype(kind).itemsize), "interleaved buffers aren't read"
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(self.blob, kind, a["count"] * wide, start).reshape(-1, wide)

    def replace(self, i, values):
        """Accessor i's numbers become `values`, of the same type. Returns where they are: pieces with
        the same outline can share one accessor, and then the second gets its own."""
        if i in self.swapped:
            self.doc["bufferViews"].append({**self.doc["bufferViews"][self.doc["accessors"][i]["bufferView"]]})
            self.doc["accessors"].append({**self.doc["accessors"][i], "bufferView": len(self.doc["bufferViews"]) - 1})
            i = len(self.doc["accessors"]) - 1
        self.swapped[i] = values
        return i

    def placed(self):
        """Every (node name, mesh number, transform) in the scene."""
        out, nodes = [], self.doc["nodes"]

        def go(i, above):
            node = nodes[i]
            here = above @ transform(node)
            if "mesh" in node:
                out.append((node.get("name", ""), node["mesh"], here))
            for child in node.get("children", []):
                go(child, here)

        for root in self.doc["scenes"][self.doc.get("scene", 0)]["nodes"]:
            go(root, np.eye(4))
        return out

    def write(self, path):
        doc, swapped = self.doc, self.swapped
        chunks, views, size = [], [], 0
        for i, view in enumerate(doc["bufferViews"]):
            start = view.get("byteOffset", 0)
            raw = self.blob[start:start + view["byteLength"]]
            for k, a in enumerate(doc["accessors"]):
                if a.get("bufferView") == i and k in swapped:
                    v = swapped[k]
                    raw = v.tobytes()
                    a["count"], a["componentType"] = len(v), CODES[v.dtype]
                    if "min" in a:
                        a["min"], a["max"] = [x.item() for x in v.min(0)], [x.item() for x in v.max(0)]
            views.append({**view, "byteOffset": size, "byteLength": len(raw)})
            raw += b"\0" * (-len(raw) % 4)
            chunks.append(raw)
            size += len(raw)
        doc["bufferViews"], doc["buffers"][0]["byteLength"] = views, size
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        body = b"".join(chunks)
        Path(path).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(body)) + struct.pack("<II", len(text), 0x4E4F534A)
                               + text + struct.pack("<II", len(body), 0x004E4942) + body)


def transform(node):
    if "matrix" in node:
        return np.array(node["matrix"], float).reshape(4, 4).T
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    m = np.eye(4)
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(node.get("scale", (1, 1, 1)))
    m[:3, 3] = node.get("translation", (0, 0, 0))
    return m


def views(n=200, lowest=-0.95):
    """Directions a camera can look from: all round, from straight above to nearly straight below
    (Explore's drone flies close to the ground and down beside the island)."""
    k = np.arange(n) + 0.5
    y = 1 - (1 - lowest) * k / n
    a, r = np.pi * (1 + 5 ** 0.5) * k, np.sqrt(1 - y * y)
    return np.random.default_rng(1).permutation(np.stack([r * np.cos(a), y, r * np.sin(a)], 1)).astype(np.float32)


VIEWS = views()
SPOTS = np.array([[1 / 3] * 3, [.9, .05, .05], [.05, .9, .05], [.05, .05, .9], [.48, .48, .04], [.04, .48, .48], [.48, .04, .48]])


def seen(tris, one_sided, blockers, solid):
    """Which of `tris` (n, 3, 3) a camera can see past `blockers`. The game doesn't draw a triangle
    from behind, so one only blocks the view from its front, unless it is `solid` (drawn both ways)."""
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, blockers.reshape(-1, 3).astype(np.float32), np.arange(len(blockers) * 3).reshape(-1, 3).astype(np.int32))
    walls = scene, face_normals(blockers).astype(np.float32), solid
    normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    size = np.linalg.norm(normal, axis=1)
    normal /= np.maximum(size, 1e-12)[:, None]
    out = np.zeros(len(tris), bool)
    look(walls, tris, normal, one_sided, out, np.flatnonzero(size > 1e-10), SPOTS)
    # A big triangle can show between the spots tried so far: look again, every few centimetres.
    left = np.flatnonzero(~out & (size > 1e-10))
    step = np.ceil(np.linalg.norm(tris[left] - np.roll(tris[left], 1, 1), axis=2).max(1) / FINE).astype(int) if len(left) else left
    for n in np.unique(step[step > 2]):
        i, j = np.meshgrid(np.arange(n), np.arange(n), indexing="ij")
        i, j = i[i + j < n] + 1 / 3, j[i + j < n] + 1 / 3
        look(walls, tris, normal, one_sided, out, left[step == n], np.stack([i, j, n - i - j], 1) / n)
    return out


def blocked(walls, start, d):
    """Which rays from `start` toward d meet something drawn within REACH."""
    scene, facing, solid = walls
    front = solid | (facing @ d > 0)
    out, left, room = np.zeros(len(start), bool), np.arange(len(start)), np.full(len(start), REACH, np.float32)
    start = start.copy()
    for _ in range(12):
        hit = scene.run(start[left], np.broadcast_to(d, (len(left), 3)).copy(), query="INTERSECT", output=True, dists=room[left])
        met = hit["primID"] >= 0
        left, tri, far = left[met], hit["primID"][met], hit["tfar"][met]
        out[left[front[tri]]] = True
        through = ~front[tri]
        left, far = left[through], far[through] + 0.0005
        if not len(left):
            break
        start[left] += far[:, None] * d
        room[left] -= far
        left = left[room[left] > 0]
        if not len(left):
            break
    return out


def look(walls, tris, normal, one_sided, out, left, spots):
    """Marks in `out` which of the triangles `left` can be seen at any of `spots`."""
    for d in VIEWS:
        facing = normal[left] @ d
        some = left[facing > 0.03] if one_sided else left[np.abs(facing) > 0.03]
        off = normal * np.where(normal @ d > 0, 0.002, -0.002)[:, None]
        for spot in spots:
            if not len(some):
                break
            start = (np.einsum("k,nkj->nj", spot, tris[some]) + off[some]).astype(np.float32)
            gone = ~blocked(walls, start, d)
            out[some[gone]] = True
            some = some[~gone]
        left = left[~out[left]]
        if not len(left):
            break


def need_backs(tris, everything):
    """Which of `tris`, drawn from the front only, a camera above them can see from behind."""
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, everything.reshape(-1, 3).astype(np.float32), np.arange(len(everything) * 3).reshape(-1, 3).astype(np.int32))
    normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    size = np.linalg.norm(normal, axis=1)
    normal /= np.maximum(size, 1e-12)[:, None]
    facing = face_normals(everything)
    times = np.zeros((len(SPOTS), len(tris)), int)
    for d in VIEWS[VIEWS[:, 1] > 0.05]:
        some = np.flatnonzero((normal @ d < -0.05) & (size > 2e-4) & (times.max(0) < GLIMPSE))
        for k, spot in enumerate(SPOTS):
            start = (np.einsum("k,nkj->nj", spot, tris[some]) - normal[some] * 0.002).astype(np.float32)
            far = scene.run(start, np.broadcast_to(d, start.shape).copy(), query="DISTANCE")
            clear = np.flatnonzero(far > ROOM)
            # With something drawn close behind it, looking through it changes nothing.
            on = scene.run(start[clear] + (normal[some[clear]] * 0.004).astype(np.float32), np.broadcast_to(-d, (len(clear), 3)).copy(),
                           query="INTERSECT", output=True)
            close = (on["primID"] >= 0) & (on["tfar"] < BEHIND) & (facing[on["primID"]] @ d > 0)
            times[k, some[clear[~close]]] += 1
    # One that has its back already: another triangle on the same corners, facing the other way.
    middle = tris.mean(1)
    tree = cKDTree(np.concatenate([middle, normal], 1))
    has = tree.query(np.concatenate([middle, -normal], 1))[0] < 0.01
    return (times.max(0) >= GLIMPSE) & ~has


def with_backs(arrays, index, need):
    """The same triangles, and once more from behind the ones in `need`."""
    flip = index[need][:, ::-1]
    n = len(arrays["POSITION"])
    out = {name: np.concatenate([v, v[flip.reshape(-1)] * (-1 if name == "NORMAL" else 1)]) for name, v in arrays.items()}
    return {k: v.astype(arrays[k].dtype) for k, v in out.items()}, np.concatenate([index, n + np.arange(flip.size).reshape(-1, 3)])


def weld(keys):
    """(one row of each kind, each row's kind)"""
    _, first, kind = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    return first, kind.reshape(-1)


def simplify(points, index, values, weights, error):
    index, out = np.ascontiguousarray(index, np.uint32), np.zeros(len(index), np.uint32)
    points, values = np.ascontiguousarray(points, np.float32), np.ascontiguousarray(values, np.float32)
    weights = np.ascontiguousarray(weights, np.float32)
    n = _simplify(out.ctypes.data, index.ctypes.data, len(index), points.ctypes.data, len(points), 12, values.ctypes.data,
                  values.shape[1] * 4, weights.ctypes.data, len(weights), None, 0, error, ABSOLUTE, None)
    return out[:n].reshape(-1, 3).astype(int)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def face_normals(corners):
    return unit(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]))


def shown(colour):
    """A stored colour as the eye takes it, 0 to 1."""
    c = colour[:, :3].astype(float)
    if colour.dtype.kind == "u":
        c /= np.iinfo(colour.dtype).max
    return np.clip(c, 0, 1) ** (1 / 2.2)


def lighten_faceted(arrays, index, error):
    """Flat facets, coloured corner by corner: simplified by place, then each new facet takes the
    colours of the old surface at its corners."""
    points = arrays["POSITION"]
    first, kind = weld(np.round(points * 4000).astype(int))
    colours = shown(arrays["COLOR_0"]) if "COLOR_0" in arrays else np.zeros((len(points), 3))
    share = np.bincount(kind[index.reshape(-1)], minlength=len(first))
    mean = np.stack([np.bincount(kind[index.reshape(-1)], colours[index.reshape(-1), k], len(first)) for k in range(3)], 1)
    mean /= np.maximum(share, 1)[:, None]
    new = simplify(points[first], kind[index].reshape(-1), mean, [COLOUR_WEIGHT * error / ERROR] * 3, error)
    if not len(new):
        return arrays, index
    old = {tuple(np.roll(t, -int(np.argmin(t)))): i for i, t in enumerate(kind[index])}
    kept = np.array([old.get(tuple(np.roll(t, -int(np.argmin(t)))), -1) for t in new])

    corners = points[first][new].astype(float)
    normals = face_normals(corners)
    spots = np.array([[1, 1, 1], [8, 1, 1], [1, 8, 1], [1, 1, 8], [4, 4, 1], [1, 4, 4], [4, 1, 4]], float)
    spots /= spots.sum(1, keepdims=True)
    source = points[index].astype(float)
    scale = max(4 * error, 0.02)  # a normal turned right round counts like this far away
    tree = cKDTree(np.concatenate([np.einsum("sk,nkj->nsj", spots, source),
                                   np.repeat(face_normals(source)[:, None] * scale, len(spots), 1)], 2).reshape(-1, 6))
    inner = corners * 0.8 + corners.mean(1, keepdims=True) * 0.2
    _, hit = tree.query(np.concatenate([inner, np.repeat(normals[:, None] * scale, 3, 1)], 2).reshape(-1, 6))
    tri, spot = index[hit // len(spots)], spots[hit % len(spots)]
    out = {}
    for name, v in arrays.items():
        if name == "POSITION":
            w = corners.reshape(-1, 3)
        elif name == "NORMAL":
            w = np.repeat(normals, 3, 0)
        else:
            w = np.einsum("nk,nkj->nj", spot, v[tri].astype(float))
        if v.dtype.kind == "u":
            w = np.round(w)
        w = w.astype(v.dtype)
        same = np.flatnonzero(kept >= 0)  # untouched facets stay exactly as they were
        if name != "POSITION" and len(same):
            was = index[kept[same]]
            for a in range(3):  # the corner that sits at the same place
                at = kind[was]
                k = np.argmax(at == new[same][:, a][:, None], axis=1)
                w[same * 3 + a] = v[was[np.arange(len(same)), k]]
        out[name] = w
    return out, np.arange(len(new) * 3).reshape(-1, 3)


def lighten_smooth(arrays, index, error):
    """Smooth or painted pieces: a corner goes only if the surface, its light, its picture and its
    colour stay as they were without it."""
    points = arrays["POSITION"]
    keys, values, weights = [np.round(points * 4000)], [], []
    for name, v in arrays.items():
        if name == "POSITION":
            continue
        if name == "NORMAL":
            keys.append(np.round(v * 50))
            values.append(v)
            weights += [NORMAL_WEIGHT] * 3
        elif name.startswith("COLOR"):
            keys.append(np.round(shown(v) * 60))
            values.append(shown(v))
            weights += [COLOUR_WEIGHT] * 3
        elif name.startswith("TEXCOORD"):
            keys.append(np.round(v * 8000))
            a, b = index[:, [0, 1, 2]].reshape(-1), index[:, [1, 2, 0]].reshape(-1)
            long, wide = np.linalg.norm(points[a] - points[b], axis=1), np.linalg.norm(v[a] - v[b], axis=1)
            if (wide > 1e-6).any():
                values.append(v)
                weights += [0.5 * float(np.median(long[wide > 1e-6] / wide[wide > 1e-6]))] * 2
    first, kind = weld(np.concatenate(keys, 1).astype(int))
    new = simplify(points[first], kind[index].reshape(-1), np.concatenate(values, 1)[first], weights, error)
    return ({name: v[first] for name, v in arrays.items()}, new) if len(new) else (arrays, index)


def pack(arrays, index):
    """Only the corners in use, each once."""
    names = list(arrays)
    raw = np.concatenate([arrays[n].view(np.uint8).reshape(len(arrays[n]), -1) for n in names], 1)
    used, back = np.unique(index, return_inverse=True)
    first, kind = weld(raw[used])
    return {n: arrays[n][used[first]] for n in names}, kind[back.reshape(-1)].reshape(-1, 3)


def lighten(path):
    model = Model(path)
    doc = model.doc
    pieces, uses = [], {}
    for name, mesh, xf in model.placed():
        if name.endswith("navmesh"):
            continue
        for k, prim in enumerate(doc["meshes"][mesh]["primitives"]):
            points = model.read(prim["attributes"]["POSITION"]).astype(float) @ xf[:3, :3].T + xf[:3, 3]
            index = model.read(prim["indices"]).reshape(-1, 3).astype(int)
            piece = {"name": name, "key": (mesh, k), "prim": prim, "mat": doc["materials"][prim["material"]],
                     "tris": points[index], "xf": xf, "scale": np.linalg.norm(xf[:3, :3], axis=0).max()}
            if np.linalg.det(xf[:3, :3]) < 0:
                piece["tris"] = piece["tris"][:, ::-1]
            pieces.append(piece)
            uses.setdefault(piece["key"], []).append(piece)

    def both_ways(mat):  # the swaying shaders draw both sides whatever the model says
        return mat.get("doubleSided", False) or any(w in mat["name"] for w in WAVES + SWAY)

    def hides(p):
        return not any(w in p["mat"]["name"] for w in WAVES + SWAY + ("aurora", "glass")) and not any(w in p["name"] for w in THIN)

    # The island's fill holds a piece for every land, all built round the same middle, so they only
    # seem to stand in front of each other.
    standing = Path(path).stem != "island_fill"
    big = [p for p in pieces if hides(p) and np.ptp(p["tris"].reshape(-1, 3), 0)[[0, 2]].min() > 6]
    before = after = 0
    done, backs = [], []
    for (mesh, k), places in uses.items():
        prim, name, mat = places[0]["prim"], places[0]["name"], places[0]["mat"]
        index = model.read(prim["indices"]).reshape(-1, 3).astype(int)
        arrays = {n: model.read(i) for n, i in prim["attributes"].items()}
        count = len(index)
        keep = np.zeros(count, bool)
        for p in places if standing else ():  # gone only if hidden everywhere it stands
            walls = [q for q in big if q["name"] != p["name"] and not p["name"].startswith(MOVES)] + [q for q in pieces if q["name"] == p["name"] and hides(q)]
            keep |= seen(p["tris"], not both_ways(mat), np.concatenate([q["tris"] for q in walls]),
                         np.concatenate([np.full(len(q["tris"]), both_ways(q["mat"])) for q in walls])) if walls else True
        if standing and keep.any():
            index = index[keep]
        if not any(w in mat["name"] for w in WAVES):
            error = CLOSE if name.startswith(CLOSE_PIECES) else ROUGH if name.startswith(ROUGH_PIECES) else ERROR
            error /= max(p["scale"] for p in places)
            corners = arrays["POSITION"][index]
            faceted = np.abs((arrays["NORMAL"][index] * face_normals(corners)[:, None]).sum(2)).mean() > 0.995
            painted = "pbrMetallicRoughness" in mat and "baseColorTexture" in mat["pbrMetallicRoughness"]
            meadow = "meadow" in mat["name"]  # its picture numbers hold each point's height
            arrays, index = (lighten_faceted if faceted and not painted and not meadow else lighten_smooth)(arrays, index, error)
        done.append((places, count, arrays, index))
    lit = [(places, arrays["POSITION"][index].astype(float)) for places, _, arrays, index in done]
    everything = np.concatenate([(t @ p["xf"][:3, :3].T + p["xf"][:3, 3]) for places, t in lit for p in places])
    for places, count, arrays, index in done:
        prim, mat = places[0]["prim"], places[0]["mat"]
        if standing and not both_ways(mat) and hides(places[0]) and not places[0]["name"].startswith(GROUNDS):
            need = np.zeros(len(index), bool)
            for p in places:
                tris = arrays["POSITION"][index].astype(float) @ p["xf"][:3, :3].T + p["xf"][:3, 3]
                need |= need_backs(tris if np.linalg.det(p["xf"][:3, :3]) > 0 else tris[:, ::-1], everything)
            if need.any():
                backs += [(int(need.sum()) * len(places), places[0]["name"])]
                arrays, index = with_backs(arrays, index, need)
        arrays, index = pack(arrays, index)
        prim["indices"] = model.replace(prim["indices"], index.reshape(-1, 1).astype(np.uint16 if len(arrays["POSITION"]) < 65535 else np.uint32))
        for n, i in list(prim["attributes"].items()):
            prim["attributes"][n] = model.replace(i, arrays[n])
        before, after = before + count * len(places), after + len(index) * len(places)
    if backs:
        print("  backs given:", ", ".join(f"{n} {name}" for n, name in sorted(backs, reverse=True)[:12]))
    model.write(path)
    return before, after


if __name__ == "__main__":
    for land in sys.argv[1:] or LANDS:
        start = time.time()
        was, now = lighten(REPO / f"assets/art/{'island' if land == 'island_fill' else land}/{land}.glb")
        print(f"{land}: {was} triangles, now {now} ({time.time() - start:.0f} s)", flush=True)
