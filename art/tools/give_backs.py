"""Closes the props one can see into (decision, 25 Dec: no holes anywhere).

    pip install numpy scipy pillow embreex meshoptimizer
    python art/tools/give_backs.py                  # every land and the ground between
    python art/tools/give_backs.py jungle_falls     # one

The game draws a triangle from its front only, so where someone looks at one from behind (into a hollow
branch, under a roof, at the lee side of a sail) there is a hole with the sky in it. lighten_land.py gives
such triangles a back where they can be seen from above. This does the same for everywhere a walker or
Explore's drone can be, among all the lands standing together: from a great many places in the open air,
close to things, it looks all round and gives a back to every triangle met from behind.

Run it after lighten_land.py, share_textures.py and island_seams.py, then import and run the tests.
Running it twice is safe: what has a back needs none.
"""
import sys, time
from pathlib import Path

import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
from scipy.spatial import cKDTree

repo = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(repo / "art/tools"))
sys.path.insert(0, str(repo / "art/island/scripts"))
from island_seams import FILL, GROUND, LANDS, centre  # noqa: E402
from lighten_land import SWAY, WAVES, Model, face_normals, pack, with_backs  # noqa: E402

VIEWS, AGAIN, ROUND = 700_000, 900_000, 8_000  # places to look from, those where a hole was met before, how many at a time
RAYS = 128  # looks from each place
AIR = 0.12  # a place that meets more backs than this lies inside something
NEAR, FAR = 0.12, 9.0  # metres: closer than this no camera comes, and further off a hole is a speck
OPEN = 2  # looks that must get out
TURNS = ("mill_sails",)  # these go round, so they are seen from angles no look here finds: backs all over
TWICE = 2  # looks that must meet a back before it counts
CLOSE = 0.02  # a back with the front of something else this close behind it hides nothing


ROCK = FILL.parent / "island.glb"  # the cliffs round the rim, which have both sides already


def ball(n):
    k = np.arange(n) + 0.5
    y, a = 1 - 2 * k / n, np.pi * (1 + 5 ** 0.5) * k
    r = np.sqrt(1 - y * y)
    return np.stack([r * np.cos(a), y, r * np.sin(a)], 1)


def read(path, land):
    """The model, and each of its pieces wherever it stands."""
    model, out = Model(path), []
    nodes = model.doc["nodes"]
    # The fill has a holder for every land. Names repeat there, so go by the mesh, which only one node has.
    holder = {nodes[i]["mesh"]: n.get("name") for n in nodes for i in n.get("children", []) if "mesh" in nodes[i]}
    for name, mesh, xf in model.placed():
        if name.endswith("navmesh") or path == ROCK and not name.startswith(("cliff_", "lip_")):
            continue
        for k, prim in enumerate(model.doc["meshes"][mesh]["primitives"]):
            mat = model.doc["materials"][prim["material"]]
            points = model.read(prim["attributes"]["POSITION"]).astype(float) @ xf[:3, :3].T + xf[:3, 3]
            tris = points[model.read(prim["indices"]).reshape(-1, 3).astype(int)] + (0 if path == ROCK else centre(land or holder[mesh]))
            if np.linalg.det(xf[:3, :3]) < 0:
                tris = tris[:, ::-1]
            thin = any(w in mat["name"] for w in SWAY + ("rope", "fall", "bush", "surf", "foam", "rainbow"))
            both = thin or mat.get("doubleSided", False) or mat["name"].startswith("cliff_") and land is None
            out.append(dict(land=land, key=(mesh, k), tris=tris, thin=thin, ground=name.startswith(GROUND + ("seam__",)),
                            turns=name.startswith(TURNS),
                            wants=not both and name != "ocean" and not any(w in mat["name"] for w in WAVES)))
    return model, out


def seen_from_behind(pieces, rng):
    """For each piece's triangles, whether someone in the open air looks at them from behind."""
    hard = [p for p in pieces if not p["thin"]]
    tris = np.concatenate([p["tris"] for p in hard])
    wants = np.concatenate([np.full(len(p["tris"]), p["wants"]) for p in hard])
    ground = np.concatenate([np.full(len(p["tris"]), p["ground"]) for p in hard])
    normal = face_normals(tris)
    # One that has its back already: another triangle on the same corners, facing the other way.
    key = np.concatenate([tris.mean(1), normal * 0.3], 1)
    has = cKDTree(key).query(key * (1, 1, 1, -1, -1, -1))[0] < 0.004
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, tris.reshape(-1, 3).astype(np.float32), np.arange(len(tris) * 3).reshape(-1, 3).astype(np.int32))

    def look(start, way):
        hit = scene.run(start.astype(np.float32), way.astype(np.float32), query="INTERSECT", output=True)
        return hit["primID"], hit["tfar"]

    size = np.linalg.norm(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), axis=1)
    often = np.sqrt(np.minimum(size, 0.3))
    often /= often.sum()
    times, fan = np.zeros(len(tris), int), ball(RAYS)
    good = []  # the places a hole was seen from: a little to the side there is often more of it
    for turn_ in range((VIEWS + AGAIN) // ROUND):
        t = rng.choice(len(tris), ROUND, p=often)
        off = rng.choice([0.3, 0.8, 1.6, 3.0], ROUND) * rng.choice([1, 1, 1, -1], ROUND)
        at = (tris[t] * rng.dirichlet([1, 1, 1], ROUND)[..., None]).sum(1) + normal[t] * off[:, None]
        if turn_ >= VIEWS // ROUND and good:
            if turn_ % 20 == 0:
                known = np.concatenate(good)
                _, one = np.unique(np.floor(known / 0.15).astype(int), axis=0, return_index=True)
                good = [known[one]]
            at = good[0][rng.integers(len(good[0]), size=ROUND)] + rng.normal(0, 0.12, (ROUND, 3))
        over, _far = look(at, np.tile([0.0, 1.0, 0.0], (len(at), 1)))
        at = at[(at[:, 1] > -1.0) & ~((over >= 0) & ground[over] & (normal[over, 1] > 0))]  # never from under the ground
        turn, _ = np.linalg.qr(rng.normal(size=(3, 3)))
        start, way = np.repeat(at, RAYS, 0), np.tile(fan @ turn, (len(at), 1))
        tri, far = look(start, way)
        slant = (normal[tri] * way).sum(1)
        behind = (tri >= 0) & (slant > 0) & ~has[tri]
        # Nor from a place shut in on every side, which nobody can get to: some look from there must reach the sky.
        air = np.repeat((behind.reshape(-1, RAYS).mean(1) < AIR) & ((tri < 0).reshape(-1, RAYS).sum(1) >= OPEN), RAYS)
        met = np.flatnonzero(behind & air & wants[tri] & (slant > 0.1) & (far > NEAR) & (far < FAR))
        beyond, more = look(start[met] + way[met] * (far[met, None] + 0.002), way[met])
        covered = (beyond >= 0) & (more < CLOSE) & ((normal[beyond] * way[met]).sum(1) < 0)
        np.add.at(times, tri[met[~covered]], 1)
        good.append(start[met[~covered]])
    out, first = {}, 0
    for p in hard:
        need = times[first:first + len(p["tris"])] >= TWICE
        if p["turns"]:
            need = ~has[first:first + len(p["tris"])]
        first += len(p["tris"])
        if p["wants"]:  # copies share their triangles
            out[p["land"], p["key"]] = out.get((p["land"], p["key"]), False) | need
    return out


if __name__ == "__main__":
    start = time.time()
    path = {land: repo / f"assets/art/{land}/{land}.glb" for land in LANDS}
    path[None] = FILL
    found = {land: read(path[land], land) for land in path}
    pieces = [p for _model, ps in found.values() for p in ps] + read(ROCK, None)[1]
    need = seen_from_behind(pieces, np.random.default_rng(25))
    for land in sys.argv[1:] or path:
        model, given = found[land][0], 0
        for (mesh, k) in {p["key"] for p in found[land][1] if p["wants"]}:
            which = need[land, (mesh, k)]
            if not which.any():
                continue
            prim = model.doc["meshes"][mesh]["primitives"][k]
            arrays = {n: model.read(i) for n, i in prim["attributes"].items()}
            arrays, index = pack(*with_backs(arrays, model.read(prim["indices"]).reshape(-1, 3).astype(int), which))
            prim["indices"] = model.replace(prim["indices"], index.reshape(-1, 1).astype(np.uint16 if len(arrays["POSITION"]) < 65535 else np.uint32))
            for n, i in list(prim["attributes"].items()):
                prim["attributes"][n] = model.replace(i, arrays[n])
            given += int(which.sum())
        if given:
            model.write(path[land])
        print(f"{land or 'island_fill'}: {given} triangles given a back ({time.time() - start:.0f} s)", flush=True)
