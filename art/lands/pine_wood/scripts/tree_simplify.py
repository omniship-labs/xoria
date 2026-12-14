"""Reduce the raw TRELLIS meshes to triangle targets, keeping vertex colours.

    python -I art/lands/pine_wood/scripts/tree_simplify.py art/raw/3d     (mac-model-kit's trellis venv)

Blender's collapse decimate (and quadric simplification) stalls far above the targets on these
foliage meshes, so this merges vertices on a grid and takes each colour from the nearest old vertex.
"""
import os, sys
import numpy as np, trimesh
from scipy.spatial import cKDTree

root = sys.argv[1]
targets = {"pine512": {"whole-800": 800, "whole-20k": 20000},
           "trunk512": {"parts-800-trunk": 240, "parts-20k-trunk": 4000},
           "branch512": {"parts-800-branch": 56, "parts-20k-branch": 1000}}


def cluster(v, f, target):
    """Vertex clustering: merge all vertices in a grid cell; search the cell size for the target."""
    lo, hi = np.ptp(v, axis=0).max() / 2000, np.ptp(v, axis=0).max() / 2
    best = None
    for _ in range(18):
        cell = (lo * hi) ** 0.5
        _, ids = np.unique(np.floor(v / cell).astype(np.int64), axis=0, return_inverse=True)
        ids = ids.reshape(-1)
        tri = ids[f]
        tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
        tri = tri[np.unique(np.sort(tri, axis=1), axis=0, return_index=True)[1]]
        if len(tri) > target:
            lo = cell
        else:
            hi = cell
            n = np.bincount(ids)
            pts = np.stack([np.bincount(ids, v[:, k]) / n for k in range(3)], 1)
            best = pts, tri
    used, tri = np.unique(best[1], return_inverse=True)
    return best[0][used], tri.reshape(-1, 3)


for src, outs in targets.items():
    m = trimesh.load(os.path.join(root, src + ".glb"), force="mesh")
    colors = np.asarray(m.visual.vertex_colors)
    if src == "trunk512":  # drop crumbs left by cropping the source picture
        lab = trimesh.graph.connected_component_labels(m.face_adjacency, node_count=len(m.faces))
        m.update_faces(lab == np.bincount(lab).argmax())
        m.remove_unreferenced_vertices()
        colors = np.asarray(m.visual.vertex_colors)
    tree = cKDTree(m.vertices)
    for name, target in outs.items():
        v, f = cluster(np.asarray(m.vertices), np.asarray(m.faces), target)
        s = trimesh.Trimesh(v, f, process=False)
        s.visual.vertex_colors = colors[tree.query(v)[1]]
        s.export(os.path.join(root, name + ".glb"))
        print(name, "asked", target, "got", len(f), flush=True)
