"""Sculpting tools for the island's rock: noise, broken blocks and rock surfaces in numpy.

Everything is worked out on plain arrays of points (x, y, z, in metres, z up), so the same tools shape
the cliffs, the loose boulders and the stacks. Every number comes from a fixed seed.
"""
import numpy as np
from scipy.spatial import cKDTree

import meshoptimizer._loader as _loader
import ctypes


def _hash(i, j, k, seed):
    n = (i.astype(np.int64) * 73856093) ^ (j.astype(np.int64) * 19349663) ^ (k.astype(np.int64) * 83492791) ^ (seed * 2654435)
    n = (n ^ (n >> 13)) * 1274126177 & 0x7FFFFFFF
    n = (n ^ (n >> 16)) * 668265263 & 0x7FFFFFFF
    return (n ^ (n >> 15)) / 0x7FFFFFFF


def noise(p, size, seed=0):
    """Smooth noise in -1..1 with swells about `size` metres across (one number, or one per axis)."""
    q = p / np.asarray(size, float)
    c = np.floor(q)
    f = q - c
    f = f * f * f * (f * (f * 6 - 15) + 10)
    c = c.astype(np.int64)
    out = np.zeros(len(p))
    for a in (0, 1):
        for b in (0, 1):
            for d in (0, 1):
                w = (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if d else 1 - f[:, 2])
                out += w * _hash(c[:, 0] + a, c[:, 1] + b, c[:, 2] + d, seed)
    return out * 2 - 1


def fbm(p, size, seed=0, octaves=3):
    out, total, amp = np.zeros(len(p)), 0.0, 1.0
    for o in range(octaves):
        out += amp * noise(p, np.asarray(size, float) / 2 ** o, seed + o * 31)
        total += amp
        amp *= 0.5
    return out / total


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Cells:
    """Space broken into blocks about `size` metres across (one number per axis for flat or tall ones).
    For every point: which block it is in, and how far it is from that block's nearest face."""

    def __init__(self, p, size, seed, jitter=0.85):
        size = np.broadcast_to(np.asarray(size, float), 3)
        q = p / size
        near = np.unique(np.floor(q).astype(np.int64), axis=0)
        around = np.array([(a, b, c) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1)])
        box = np.unique((near[:, None] + around).reshape(-1, 3), axis=0)
        mid = box + 0.5 + (np.stack([_hash(*box.T, seed + 11 * k) for k in range(3)], 1) - 0.5) * jitter
        d, i = cKDTree(mid).query(q, k=3, workers=-1)
        self._box, self._i, self._seed = box, i[:, 0], seed
        self.mid = mid[i[:, 0]] * size
        self.away = p - self.mid
        self.id = i[:, 0]
        # The face between two blocks lies half way between their middles.
        faces = []
        for k in (1, 2):
            gap = (mid[i[:, k]] - mid[i[:, 0]])
            faces.append((d[:, k] ** 2 - d[:, 0] ** 2) / (2 * np.maximum(np.linalg.norm(gap, axis=1), 1e-6)))
        self.edge = np.minimum(*faces) * size.min()

    def pick(self, k=0):
        """A number in 0..1 of the block's own."""
        return _hash(*self._box.T, self._seed + 101 + 17 * k)[self._i]

    def tilt(self, k=0):
        """How far each point lies along a slope of the block's own, in metres."""
        t = np.stack([self.pick(k + a) - 0.5 for a in (3, 4, 5)], 1)
        return (self.away * t).sum(1) * 2


def rgb(*c):
    return np.array(c, float) / 255


def mix(a, b, t):
    t = np.asarray(t)
    return a + (b - a) * (t[..., None] if np.ndim(t) else t)


def simplify(points, faces, error, share=0.0):
    """The same surface, to within `error` metres, with fewer triangles."""
    f = _loader.lib.meshopt_simplify
    f.restype = ctypes.c_size_t
    f.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t,
                  ctypes.c_size_t, ctypes.c_float, ctypes.c_uint, ctypes.c_void_p]
    index = np.ascontiguousarray(faces, np.uint32).reshape(-1)
    at = np.ascontiguousarray(points, np.float32)
    out = np.zeros(len(index), np.uint32)
    n = f(out.ctypes.data, index.ctypes.data, len(index), at.ctypes.data, len(at), 12, int(len(index) * share), error, 4, None)
    return out[:n].reshape(-1, 3).astype(int)


def corner_normals(points, faces, angle=42.0):
    """A normal for each corner of each triangle: smooth over a face of rock, sharp over its edges."""
    p = points[faces]
    flat = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    area = np.linalg.norm(flat, axis=1, keepdims=True)
    unit = flat / np.maximum(area, 1e-12)
    corner = faces.reshape(-1)
    order = np.argsort(corner, kind="stable")
    first = np.searchsorted(corner[order], np.arange(len(points) + 1))
    out = np.repeat(unit, 3, 0)
    limit = np.cos(np.radians(angle))
    face_of = order // 3
    # Corner by corner, all pairs of triangles round it, in blocks of equal count.
    counts = np.diff(first)
    for n in np.unique(counts[counts > 1]):
        v = np.nonzero(counts == n)[0]
        rows = first[v][:, None] + np.arange(n)
        fs = face_of[rows]
        u = unit[fs]
        near = np.einsum("vik,vjk->vij", u, u) > limit
        total = np.einsum("vij,vjk->vik", near.astype(float), flat[fs])
        total /= np.maximum(np.linalg.norm(total, axis=2, keepdims=True), 1e-12)
        out[order[rows]] = total
    return out.reshape(-1, 3, 3)


def ball(detail):
    """A round ball of even triangles, radius 1: points and faces."""
    t = (1 + 5 ** 0.5) / 2
    v = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1),
         (-t, 0, -1), (-t, 0, 1)]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    v, f = np.array(v, float), np.array(f)
    for _ in range(detail):
        edges = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
        pairs, back = np.unique(edges, axis=0, return_inverse=True)
        back = back.reshape(3, -1) + len(v)
        v = np.concatenate([v, (v[pairs[:, 0]] + v[pairs[:, 1]]) / 2])
        a, b, c = f.T
        ab, bc, ca = back
        f = np.concatenate([np.stack(t, 1) for t in ((a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca))])
    return v / np.linalg.norm(v, axis=1, keepdims=True), f


def painted(colour, away, up, crack, hollow, seed, p, stroke=0.05):
    """A painter's light on rock colour: planes that differ from their neighbours, pale worn edges,
    dark cracks and hollows, sky on the tops, and dry brush strokes."""
    k = 1 + 0.16 * smooth(0.1, 0.9, up) - 0.2 * smooth(0.1, 0.9, -up)
    k -= 0.5 * hollow
    k += 0.2 * away
    brush = noise(p, (0.9, 0.9, 0.09), seed) * noise(p, (0.5, 0.5, 0.5), seed + 5)
    k += stroke * np.sign(brush) * smooth(0.12, 0.2, np.abs(brush))
    out = colour * np.clip(k, 0.25, 1.6)[:, None]
    return mix(out, out * rgb(70, 74, 96), smooth(0, 1, crack) * 0.85)


def boulder(size, seed, colour, moss=None, blocks=0.8, round_=0.6, detail=5, error=0.012, foot=0.25):
    """A loose rock standing on z = 0, `size` its half extents: points, faces, normals and a colour for
    each corner. blocks: how angular (0 a river stone, 1 freshly broken)."""
    rng = np.random.default_rng(seed)
    v, f = ball(detail)
    size = np.asarray(size, float)
    small = float(size.min())
    # Squarer than a ball, then broken along planes.
    p = np.sign(v) * np.abs(v) ** round_
    p = p / np.linalg.norm(p, axis=1, keepdims=True) ** 0.55 * size
    for _ in range(int(4 + 9 * blocks)):
        n = rng.normal(size=3)
        n /= np.linalg.norm(n)
        far = (p @ n).max() * rng.uniform(0.72, 0.93)
        over = np.maximum(p @ n - far, 0)
        p = p - n * (over * (0.6 + 0.4 * blocks))[:, None]
    q = p + rng.uniform(-50, 50, 3)
    n = p / np.linalg.norm(p, axis=1, keepdims=True)
    big, fine = Cells(q + 0.08 * small * np.stack([noise(q, small * 0.6, seed + s) for s in (1, 2, 3)], 1), small * 1.25, seed), \
        Cells(q, small * 0.45, seed + 1)
    crack = 1 - smooth(0.0, 0.05 * small, big.edge)
    d = big.tilt() * 0.35 * blocks + fine.tilt() * 0.25 * blocks - crack * 0.05 * small * blocks + 0.05 * small * noise(q, small * 0.7, seed)
    p = p + n * d[:, None]
    p[:, 2] += size[2] * (1 - foot)
    kept = simplify(p, f, error)
    normals = corner_normals(p, kept)
    face_up = np.zeros(len(p))
    np.add.at(face_up, kept.reshape(-1), normals.reshape(-1, 3)[:, 2])
    face_up /= np.maximum(np.bincount(kept.reshape(-1), minlength=len(p)), 1)
    tone = np.asarray(colour) * (0.92 + 0.16 * big.pick(1) + 0.1 * (fine.pick(2) - 0.5))[:, None]
    c = painted(tone, smooth(0.02, 0.06, big.edge / small) * 0, face_up, crack * 0.8, smooth(0.5, 0.0, p[:, 2] / size[2]) * 0.5, seed, q)
    if moss is not None:
        on = smooth(0.35, 0.6, face_up + 0.35 * noise(q, 0.35, seed + 9))
        c = mix(c, np.asarray(moss) * (0.9 + 0.25 * noise(q, 0.12, seed + 4))[:, None], on)
    return p, kept, normals, np.clip(c, 0, 1)


def stack(tall, wide, seed, colours, turf, error=0.012):
    """A sea stack of slate standing on z = 0: thin layers that jut unevenly, turf on its ledges and top."""
    rng = np.random.default_rng(seed)
    around, up = 80, max(10, int((tall + 0.4) / 0.055))
    a = np.arange(around) * 2 * np.pi / around
    z = np.linspace(-0.4, tall, up)
    shift = rng.uniform(-40, 40, 3)
    A, Z = np.meshgrid(a, z)
    way = np.stack([np.cos(A), np.sin(A), np.zeros_like(A)], -1).reshape(-1, 3)
    h = Z.reshape(-1)
    lean = rng.normal(size=2) * 0.05
    r0 = wide * (1.12 - 0.42 * np.clip(h / tall, 0, 1) ** 1.2) * (1 + 0.3 * noise(way * 0.9 + shift, 0.9, seed))
    p = way * r0[:, None] + np.stack([lean[0] * h, lean[1] * h, h], 1)
    q = p + shift
    edges = np.cumsum(rng.choice([0.1, 0.16, 0.24, 0.36, 0.5], 80))
    level = tall - h + 0.05 * noise(q, 0.9, seed + 2)
    k = np.clip(np.searchsorted(edges, level), 0, 79)
    seam = np.minimum(level - np.where(k > 0, edges[np.maximum(k - 1, 0)], 0), edges[k] - level)
    flat = Cells(np.stack([q[:, 0], q[:, 1], k * 50.0], 1), (0.75, 0.75, 50), seed + 3)
    flat.away[:, 2] = 0
    d = 0.3 * wide * (flat.pick() - 0.5) + 0.1 * flat.tilt() - 0.05 * (1 - smooth(0, 0.035, seam)) - 0.08 * (1 - smooth(0, 0.05, flat.edge))
    p = p + way * d[:, None]
    p[-around:, 2] += 0.05 * noise(q[-around:], 0.4, seed)
    top = np.concatenate([p, p[-around:].mean(0, keepdims=True) + (0, 0, 0.08)])
    r, c = np.meshgrid(np.arange(up - 1), np.arange(around), indexing="ij")
    i, j = (r * around + c).reshape(-1), (r * around + (c + 1) % around).reshape(-1)
    rim_ = (up - 1) * around + np.arange(around)
    f = np.concatenate([np.stack([i, j, j + around], 1), np.stack([i, j + around, i + around], 1),
                        np.stack([rim_, np.roll(rim_, -1), np.full(around, len(p))], 1)])
    kept = simplify(top, f, error)
    n = corner_normals(top, kept)
    face_up = np.zeros(len(top))
    np.add.at(face_up, kept.reshape(-1), n.reshape(-1, 3)[:, 2])
    face_up /= np.maximum(np.bincount(kept.reshape(-1), minlength=len(top)), 1)
    q = np.concatenate([q, q[-1:]])
    add = lambda v, last: np.concatenate([v, [last]])
    pal = np.array(colours) / 255
    tone = pal[(add(flat.pick(1), 0.5) * len(pal) * 0.9999).astype(int)]
    crack = add(np.maximum(1 - smooth(0, 0.03, seam), 1 - smooth(0, 0.05, flat.edge)), 0) * 0.7
    c = painted(tone, np.zeros(len(top)), face_up, crack, smooth(0.6, 0.0, add(h, tall)) * 0.4, seed, q)
    on = smooth(0.4, 0.65, face_up + 0.25 * noise(q, 0.3, seed + 5))
    return top, kept, n, np.clip(mix(c, np.asarray(turf) * (0.9 + 0.2 * noise(q, 0.12, seed + 6))[:, None], on), 0, 1)
