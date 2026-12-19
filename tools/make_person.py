#!/usr/bin/env python3
"""Build the people of 違建 from the MakeHuman human model.

MakeHuman's base mesh and its targets are made from real body and face measurements; they and
its default skeleton, skin weights and high-poly eyes were released as CC0 by Data Collection AB,
Joel Palmius and Jonas Hauquier (https://github.com/makehumancommunity/makehuman, data/).

    python3 tools/make_person.py <makehuman>/makehuman/data

does, for each person below:
  * the morph: a Taiwanese man (MakeHuman's Asian male targets at his age, average muscle and
    weight), plus a few of MakeHuman's face targets so he is a particular face, not the average;
  * one Catmull-Clark subdivision of the skin, as MakeHuman itself renders it;
  * the pose, with the skeleton and its weights: the inspector stands with the torch in his right
    hand at the chest, the left arm hanging; the old man in the portrait sits up straight;
  * the clothes, cut from the body surface by bone region and let out from it (a short-sleeved
    work shirt, the reflective vest, trousers, shoes; the old man's dark jacket), with the skin
    under them removed so nothing shows through;
  * short hair, a shell over the scalp that thins out at the hairline;
  * a skin texture baked in the model's own UV layout from the face's landmarks: skin tone and
    blotches, lips, eyebrows hair by hair, stubble, the shadow round the eyes, ruddier ears and
    nose, and the eyes' iris from MakeHuman's brown eye.

It writes assets/person/<name>.obj (one surface per material, named for it), the textures, and
<name>.json with the points the game hangs things on (the forehead for the 拆, the torch grip).
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

DATA = sys.argv[1] if len(sys.argv) > 1 else "makehuman/data"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "person")
RNG = np.random.default_rng(1977)


# ---------------------------------------------------------------- reading MakeHuman's files

def read_obj(path):
    v, vt, faces, groups = [], [], [], []
    g = None
    for line in open(path, encoding="utf-8"):
        if line.startswith("v "):
            v.append([float(t) for t in line.split()[1:4]])
        elif line.startswith("vt "):
            vt.append([float(t) for t in line.split()[1:3]])
        elif line.startswith("g "):
            g = line.split()[1]
        elif line.startswith("f "):
            idx = [t.split("/") for t in line.split()[1:]]
            faces.append(([int(a[0]) - 1 for a in idx], [int(a[1]) - 1 if len(a) > 1 and a[1] else -1 for a in idx]))
            groups.append(g)
    return np.array(v), np.array(vt) if vt else np.zeros((0, 2)), faces, groups


def read_target(name):
    path = os.path.join(DATA, "targets", name)
    if not os.path.exists(path) and os.path.exists(path + ".target"):
        path += ".target"
    d = {}
    for line in open(path, encoding="utf-8"):
        if line[:1] in "#\n" or not line.strip():
            continue
        p = line.split()
        d[int(p[0])] = (float(p[1]), float(p[2]), float(p[3]))
    return d


def apply_targets(v, targets):
    v = v.copy()
    for name, w in targets:
        if abs(w) < 1e-4:
            continue
        for i, (x, y, z) in read_target(name).items():
            v[i] += (x * w, y * w, z * w)
    return v


def macro_targets(age, weight=0.5, muscle=0.5):
    """MakeHuman's own blend for a man of `age` years who is fully Asian."""
    if age <= 25:
        ages = {"young": 1.0}
    else:
        o = min(1.0, (age - 25.0) / 65.0)
        ages = {"young": 1.0 - o, "old": o}
    ws = {"averageweight": 1.0} if abs(weight - 0.5) < 1e-3 else (
        {"averageweight": 1 - (weight - 0.5) * 2, "maxweight": (weight - 0.5) * 2} if weight > 0.5 else
        {"averageweight": 1 - (0.5 - weight) * 2, "minweight": (0.5 - weight) * 2})
    ms = {"averagemuscle": 1.0} if abs(muscle - 0.5) < 1e-3 else (
        {"averagemuscle": 1 - (muscle - 0.5) * 2, "maxmuscle": (muscle - 0.5) * 2} if muscle > 0.5 else
        {"averagemuscle": 1 - (0.5 - muscle) * 2, "minmuscle": (0.5 - muscle) * 2})
    out = []
    for a, wa in ages.items():
        out.append(("macrodetails/asian-male-%s.target" % a, wa))
        for m, wm in ms.items():
            for w_, ww in ws.items():
                out.append(("macrodetails/universal-male-%s-%s-%s.target" % (a, m, w_), wa * wm * ww))
    return out


# ---------------------------------------------------------------- mesh helpers

def tri_normals(v, tris):
    a, b, c = v[tris[:, 0]], v[tris[:, 1]], v[tris[:, 2]]
    return np.cross(b - a, c - a)


def vertex_normals(v, tris):
    n = np.zeros_like(v)
    fn = tri_normals(v, tris)
    for k in range(3):
        np.add.at(n, tris[:, k], fn)
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.maximum(ln, 1e-12)


def quads_to_tris(q):
    q = np.asarray(q)
    return np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])


def catmull_clark(v, quads, quv, wts):
    """One level of Catmull-Clark on a quad mesh. quv holds each face corner's UV; wts is a
    (vertices x bones) weight matrix carried along by the same averages."""
    nv = len(v)
    nf = len(quads)
    fp = v[quads].mean(1)
    edges = {}
    for f, q in enumerate(quads):
        for k in range(4):
            a, b = int(q[k]), int(q[(k + 1) % 4])
            key = (a, b) if a < b else (b, a)
            edges.setdefault(key, []).append(f)
    ekeys = list(edges)
    eid = {k: i for i, k in enumerate(ekeys)}
    ea = np.array([k[0] for k in ekeys])
    eb = np.array([k[1] for k in ekeys])
    ep = np.empty((len(ekeys), 3))
    border = np.zeros(nv, bool)
    for i, k in enumerate(ekeys):
        fs = edges[k]
        if len(fs) == 2:
            ep[i] = (v[k[0]] + v[k[1]] + fp[fs[0]] + fp[fs[1]]) / 4.0
        else:
            ep[i] = (v[k[0]] + v[k[1]]) / 2.0
            border[k[0]] = border[k[1]] = True
    # new positions of the old vertices
    fsum = np.zeros((nv, 3)); fcnt = np.zeros(nv)
    for k in range(4):
        np.add.at(fsum, quads[:, k], fp); np.add.at(fcnt, quads[:, k], 1)
    msum = np.zeros((nv, 3)); mcnt = np.zeros(nv)
    mid = (v[ea] + v[eb]) / 2.0
    np.add.at(msum, ea, mid); np.add.at(mcnt, ea, 1)
    np.add.at(msum, eb, mid); np.add.at(mcnt, eb, 1)
    n = np.maximum(fcnt, 1)[:, None]
    F = fsum / n
    R = msum / np.maximum(mcnt, 1)[:, None]
    nv_new = (F + 2 * R + (n - 3) * v) / n
    # border vertices stay on the border curve
    bsum = np.zeros((nv, 3)); bcnt = np.zeros(nv)
    for i, k in enumerate(ekeys):
        if len(edges[k]) == 1:
            bsum[k[0]] += v[k[1]]; bsum[k[1]] += v[k[0]]; bcnt[k[0]] += 1; bcnt[k[1]] += 1
    bb = border & (bcnt == 2)
    nv_new[bb] = 0.75 * v[bb] + 0.125 * bsum[bb]
    nv_new[border & ~bb] = v[border & ~bb]
    V = np.concatenate([nv_new, ep, fp])
    W = np.concatenate([wts, (wts[ea] + wts[eb]) / 2.0, wts[quads].mean(1)])
    E0 = nv
    F0 = nv + len(ekeys)
    nq, nuv = [], []
    for f, q in enumerate(quads):
        uv = quv[f]
        uvc = uv.mean(0)
        for k in range(4):
            a, b, p = int(q[k]), int(q[(k + 1) % 4]), int(q[(k - 1) % 4])
            e_ab = eid[(a, b) if a < b else (b, a)]
            e_pa = eid[(p, a) if p < a else (a, p)]
            nq.append([a, E0 + e_ab, F0 + f, E0 + e_pa])
            nuv.append([uv[k], (uv[k] + uv[(k + 1) % 4]) / 2, uvc, (uv[k] + uv[(k - 1) % 4]) / 2])
    return V, np.array(nq), np.array(nuv), W


def smooth(v, quads, mask, it, lam=0.5):
    """Laplacian smoothing of the vertices in mask (cloth loses the body's small detail)."""
    nb_sum = np.zeros_like(v)
    v = v.copy()
    for _ in range(it):
        nb_sum[:] = 0
        cnt = np.zeros(len(v))
        for k in range(4):
            a = quads[:, k]; b = quads[:, (k + 1) % 4]
            np.add.at(nb_sum, a, v[b]); np.add.at(cnt, a, 1)
            np.add.at(nb_sum, b, v[a]); np.add.at(cnt, b, 1)
        avg = nb_sum / np.maximum(cnt, 1)[:, None]
        v[mask] += lam * (avg[mask] - v[mask])
    return v


# ---------------------------------------------------------------- the skeleton

class Skeleton:
    def __init__(self, verts):
        d = json.load(open(os.path.join(DATA, "rigs", "default.mhskel"), encoding="utf-8"))
        self.bones = d["bones"]
        J = d["joints"]
        self.head = {n: verts[J[b["head"]]].mean(0) for n, b in self.bones.items()}
        self.tail = {n: verts[J[b["tail"]]].mean(0) for n, b in self.bones.items()}
        self.names = list(self.bones)
        self.index = {n: i for i, n in enumerate(self.names)}
        order, seen = [], set()

        def visit(n):
            if n in seen:
                return
            p = self.bones[n]["parent"]
            if p:
                visit(p)
            seen.add(n); order.append(n)
        for n in self.names:
            visit(n)
        self.order = order
        w = json.load(open(os.path.join(DATA, "rigs", "default_weights.mhw"), encoding="utf-8"))["weights"]
        self.W = np.zeros((len(verts), len(self.names)))
        for n, lst in w.items():
            if n in self.index:
                for i, x in lst:
                    if i < len(verts):
                        self.W[i, self.index[n]] = x
        s = self.W.sum(1, keepdims=True)
        self.W = np.where(s > 0, self.W / np.maximum(s, 1e-9), 0)

    def pose(self, rot):
        """rot: bone -> function(G_parent, skeleton) giving a 3x3 world rotation about the bone's
        posed head. Returns each bone's 4x4 world transform."""
        G = {}
        for n in self.order:
            p = self.bones[n]["parent"]
            Gp = G[p] if p else np.eye(4)
            if n in rot:
                h = Gp[:3, :3] @ self.head[n] + Gp[:3, 3]
                R = rot[n](Gp, self)
                T = np.eye(4)
                T[:3, :3] = R
                T[:3, 3] = h - R @ h
                G[n] = T @ Gp
            else:
                G[n] = Gp
        return G

    def skin(self, v, W, G):
        out = np.zeros_like(v)
        tot = np.zeros(len(v))
        for n, i in self.index.items():
            w = W[:, i]
            m = w > 1e-6
            if not m.any():
                continue
            T = G[n]
            out[m] += w[m, None] * (v[m] @ T[:3, :3].T + T[:3, 3])
            tot[m] += w[m]
        rest = 1.0 - tot
        out += np.clip(rest, 0, 1)[:, None] * v
        return out


def align(a, b):
    """The smallest rotation taking direction a to direction b."""
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    c = np.cross(a, b); s = np.linalg.norm(c); d = float(np.dot(a, b))
    if s < 1e-9:
        return np.eye(3) if d > 0 else -np.eye(3)
    k = c / s
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    ang = math.atan2(s, d)
    return np.eye(3) + math.sin(ang) * K + (1 - math.cos(ang)) * K @ K


def axis_angle(k, ang):
    k = k / np.linalg.norm(k)
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + math.sin(ang) * K + (1 - math.cos(ang)) * K @ K


def posed(G, p):
    return G[:3, :3] @ p + G[:3, 3]


def aim(bone, target_dir, tail_bone=None):
    """Rotate a bone (about its posed head) so its posed direction points along target_dir."""
    def f(Gp, sk):
        tb = tail_bone or bone
        d = Gp[:3, :3] @ (sk.tail[tb] - sk.head[bone])
        return align(d, np.asarray(target_dir, float))
    return f


def two_bone(shoulder, upper, upper2, lower, lower2, wrist, target, pole, sk):
    """Aim upper arm and forearm so the wrist lands on target, the elbow bent toward pole."""
    S = sk.head[upper]
    E = sk.head[lower]
    Wr = sk.head[wrist]
    l1 = np.linalg.norm(E - S); l2 = np.linalg.norm(Wr - E)
    t = np.asarray(target, float) - S
    dist = min(np.linalg.norm(t), (l1 + l2) * 0.995)
    tdir = t / np.linalg.norm(t)
    cos_a = (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist)
    a = math.acos(max(-1, min(1, cos_a)))
    pdir = np.asarray(pole, float) - S
    pdir = pdir - tdir * np.dot(pdir, tdir)
    pdir /= np.linalg.norm(pdir)
    elbow = S + l1 * (math.cos(a) * tdir + math.sin(a) * pdir)
    wrist_p = S + tdir * dist
    return elbow, wrist_p


# ---------------------------------------------------------------- noise for textures

def value_noise(shape, scale, rng, octaves=4):
    h, w = shape
    out = np.zeros(shape)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        s = max(2, int(scale * (2 ** o)))
        g = rng.random((s + 1, s + 1))
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += amp * (np.asarray(img, float) / 255.0)
        tot += amp
        amp *= 0.5
    return out / tot


def noise3(p, freq, seed):
    """Smooth 3D value noise at points p (N x 3)."""
    r = np.random.default_rng(seed)
    perm = r.random((32, 32, 32))
    q = p * freq
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out = out + w * perm[(i[:, 0] + dx) % 32, (i[:, 1] + dy) % 32, (i[:, 2] + dz) % 32]
    return out


# ---------------------------------------------------------------- baking a texture in UV space

def bake(tris, tri_uv, attr, size, shade):
    """Rasterise triangles in UV space; for each texel interpolate attr (per corner, N x 3 x k)
    and call shade(attrs) -> RGB(A). Returns a float image and a coverage mask."""
    H = W = size
    acc = np.zeros((H, W, attr.shape[2]))
    cov = np.zeros((H, W), bool)
    uv = tri_uv * np.array([W - 1, H - 1])
    for t in range(len(tris)):
        p = uv[t]
        x0, y0 = np.floor(p.min(0)).astype(int)
        x1, y1 = np.ceil(p.max(0)).astype(int)
        x0 = max(x0 - 1, 0); y0 = max(y0 - 1, 0); x1 = min(x1 + 1, W - 1); y1 = min(y1 + 1, H - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        a, b, c = p
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12:
            continue
        l0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        l1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        l2 = 1 - l0 - l1
        e = -1.2 / max(1.0, np.abs(p.max(0) - p.min(0)).max())
        inside = (l0 >= e) & (l1 >= e) & (l2 >= e)
        if not inside.any():
            continue
        yy, xx = ys[inside], xs[inside]
        lw = np.stack([l0[inside], l1[inside], l2[inside]], 1)
        val = lw @ attr[t]
        acc[yy, xx] = val
        cov[yy, xx] = True
    flat = acc[cov]
    img = np.zeros((H, W, 4))
    img[cov] = shade(flat)
    return img, cov


def dilate(img, cov, it=8):
    """Grow the baked islands outward so mip-maps and seams never pick up the empty background."""
    img = img.copy(); cov = cov.copy()
    for _ in range(it):
        nb = np.zeros_like(img); cnt = np.zeros(cov.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            s = np.roll(np.roll(cov, dy, 0), dx, 1)
            nb += np.roll(np.roll(img, dy, 0), dx, 1) * s[..., None]
            cnt += s
        grow = (~cov) & (cnt > 0)
        img[grow] = nb[grow] / cnt[grow][:, None]
        cov = cov | grow
    return img


# ---------------------------------------------------------------- the people

PEOPLE = {
    "inspector": {
        "age": 38, "weight": 0.5, "muscle": 0.55, "height": 1.71,
        "face": [("nose/nose-width2-decr|incr", 0.25), ("nose/nose-flaring-decr|incr", 0.3), ("nose/nose-point-width-decr|incr", 0.2),
                 ("cheek/l-cheek-bones-decr|incr", 0.4), ("cheek/r-cheek-bones-decr|incr", 0.4),
                 ("cheek/l-cheek-volume-decr|incr", -0.35), ("cheek/r-cheek-volume-decr|incr", -0.35),
                 ("chin/chin-width-decr|incr", 0.2), ("chin/chin-prominent-decr|incr", -0.2),
                 ("head/head-square", 0.2), ("head/head-fat-decr|incr", -0.35),
                 ("mouth/mouth-upperlip-volume-decr|incr", -0.45), ("mouth/mouth-lowerlip-volume-decr|incr", -0.35),
                 ("mouth/mouth-lowerlip-height-decr|incr", -0.2), ("nose/nose-volume-decr|incr", -0.15), ("eyes/l-eye-height2-decr|incr", 0.2), ("eyes/r-eye-height2-decr|incr", 0.2),
                 ("mouth/mouth-scale-horiz-decr|incr", 0.15), ("eyebrows/eyebrows-trans-down|up", -0.25),
                 ("neck/neck-scale-horiz-decr|incr", 0.2)],
        "skin": (0.80, 0.62, 0.50), "hair": (0.05, 0.042, 0.036), "hair_len": 1.0, "stubble": 0.55,
        "pose": "torch", "outfit": "inspector",
    },
    "elder": {
        "age": 74, "weight": 0.45, "muscle": 0.4, "height": 1.64,
        "face": [("nose/nose-width2-decr|incr", 0.3), ("cheek/l-cheek-bones-decr|incr", 0.5), ("cheek/r-cheek-bones-decr|incr", 0.5),
                 ("chin/chin-prominent-decr|incr", -0.1), ("head/head-oval", 0.4), ("mouth/mouth-scale-horiz-decr|incr", 0.1),
                 ("mouth/mouth-upperlip-volume-decr|incr", -0.6), ("mouth/mouth-lowerlip-volume-decr|incr", -0.5),
                 ("head/head-fat-decr|incr", -0.4), ("head/head-age-decr|incr", 0.8), ("eyes/l-eye-bag-decr|incr", 0.6), ("eyes/r-eye-bag-decr|incr", 0.6)],
        "skin": (0.74, 0.58, 0.47), "hair": (0.62, 0.61, 0.6), "hair_len": 0.7, "stubble": 0.25,
        "pose": "sit", "outfit": "jacket",
    },
}


def face_targets(spec):
    out = []
    for name, w in spec:
        if "|" in name:
            base, pair = name.rsplit("-", 1)[0], name.rsplit("-", 1)[1]
            lo, hi = pair.split("|")
            # names like nose/nose-width2-decr|incr
            stem = name[: name.rfind("-")]
            out.append(("%s-%s.target" % (stem, hi if w > 0 else lo), abs(w)))
        else:
            out.append((name + ".target", w))
    return out


def build(name, P):
    v0, vt, faces, groups = read_obj(os.path.join(DATA, "3dobjs", "base.obj"))
    targets = macro_targets(P["age"], P["weight"], P["muscle"]) + face_targets(P["face"])
    present = []
    for t, w in targets:
        path = os.path.join(DATA, "targets", t)
        if os.path.exists(path):
            present.append((t, w))
        else:
            print("  (no target %s)" % t)
    v = apply_targets(v0, present)
    v *= 0.1                                    # decimetres to metres
    sk = Skeleton(v)
    # the body's quads, with their corner UVs
    body = [i for i, g in enumerate(groups) if g == "body"]
    quads = np.array([faces[i][0] for i in body])
    quv = np.array([[vt[j] for j in faces[i][1]] for i in body])
    # throw away the vertices the body does not use (helpers), keep an index map
    used = np.unique(quads)
    remap = -np.ones(len(v), int); remap[used] = np.arange(len(used))
    bv = v[used]; bq = remap[quads]; bw = sk.W[used]
    V, Q, QUV, W = catmull_clark(bv, bq, quv, bw)
    # where everything is in the rest pose (for regions and the texture)
    rest = V.copy()
    tris_rest = quads_to_tris(Q)
    N_rest = vertex_normals(rest, tris_rest)

    # ---------------- landmarks of the face, rest pose
    eyeL = v[[i for f, g in zip(faces, groups) if g == "helper-l-eye" for i in f[0]]].mean(0)
    eyeR = v[[i for f, g in zip(faces, groups) if g == "helper-r-eye" for i in f[0]]].mean(0)
    eyes_mid = (eyeL + eyeR) / 2
    ipd = np.linalg.norm(eyeL - eyeR)
    head_top = rest[:, 1].max()
    # the mouth from the skeleton's lip bones: upper lip top, the line between the lips, the
    # lower lip's edge and the corners
    up_top = sk.head["oris06"]
    lip_line = (sk.tail["oris05"] + sk.tail["oris01"]) / 2
    low_bot = sk.head["oris01"]
    corner = np.abs(sk.tail["oris03.L"][0]) + 0.004
    mouth = {"c": lip_line, "up": up_top[1] - lip_line[1], "lo": lip_line[1] - low_bot[1] + 0.002, "w": corner}
    nose_tip = sk.head["levator06.L"] * np.array([0, 1, 1])
    mouth_y = lip_line[1]
    print("  %s: eyes %.3f apart, nose tip %.3f, mouth %.3f, top %.3f" % (name, ipd, nose_tip[1], mouth_y, head_top))

    # ---------------- regions (rest pose, by bone weights and height)
    idx = sk.index

    def wsum(names):
        return sum(W[:, idx[n]] for n in names if n in idx)
    arm = wsum([n for n in sk.names if any(k in n for k in ("upperarm", "lowerarm", "wrist", "finger", "metacarpal"))])
    hand = wsum([n for n in sk.names if any(k in n for k in ("wrist", "finger", "metacarpal"))])
    legs = wsum([n for n in sk.names if any(k in n for k in ("upperleg", "lowerleg", "pelvis"))])
    foot = wsum([n for n in sk.names if any(k in n for k in ("foot", "toe"))])
    neck_y = sk.head["neck01"][1]
    waist_y = sk.head["spine04"][1] + 0.01
    ankle_y = sk.head["foot.R"][1]
    # how far along the upper arm, 0 at the shoulder joint, 1 at the elbow
    along = np.zeros(len(V))
    for s in (".L", ".R"):
        a0 = sk.head["upperarm01" + s]; a1 = sk.head["lowerarm01" + s]
        d = a1 - a0
        t = (rest - a0) @ d / (d @ d)
        side = (rest[:, 0] * a0[0]) > 0
        along = np.where(side, t, along)
    torso = (rest[:, 1] > waist_y - 0.02) & (rest[:, 1] < neck_y + 0.012) & (arm < 0.5)
    # the collar sits on the neck a little higher at the back
    collar_cut = neck_y + 0.012 - 0.035 * np.clip((rest[:, 2] - sk.head["neck01"][2]) / 0.06, 0, 1)
    torso &= rest[:, 1] < collar_cut
    sleeve_end = 0.55 if P["outfit"] == "inspector" else 2.2
    sleeve = (arm >= 0.5) & (along < sleeve_end) & (hand < 0.3)
    if P["outfit"] == "jacket":
        sleeve &= along < 2.05
    shirt = torso | sleeve
    trousers = (rest[:, 1] <= waist_y + 0.015) & (foot < 0.5) & (rest[:, 1] > ankle_y + 0.02) & (arm < 0.3)
    shoes = (rest[:, 1] <= ankle_y + 0.045) & (arm < 0.3)
    vest = torso & (rest[:, 1] > waist_y + 0.03) & (rest[:, 1] < neck_y - 0.03)
    # armholes: above the armpit only the shoulder straps; a V at the front of the neck
    armpit_y = sk.head["upperarm01.L"][1] - 0.075
    strap = np.abs(rest[:, 0]) < 0.115 + 0.4 * np.clip(armpit_y - rest[:, 1], 0, 1)
    vest &= (rest[:, 1] < armpit_y) | strap
    front = rest[:, 2] > sk.head["spine01"][2]
    vee = np.abs(rest[:, 0]) < np.clip((rest[:, 1] - (neck_y - 0.2)) * 0.55, 0, 1)
    vest &= ~(front & vee)
    if P["outfit"] != "inspector":
        vest[:] = False
    hair_reg, hair_amt = hair_region(rest, N_rest, eyes_mid, ipd, head_top, sk)

    # ---------------- the pose
    rot = {}
    if P["pose"] == "torch":
        hang_l = np.array([0.18, -1.0, 0.1])
        rot["upperarm01.L"] = aim("upperarm01.L", hang_l, "upperarm02.L")
        rot["lowerarm01.L"] = aim("lowerarm01.L", np.array([0.08, -1.0, 0.32]), "lowerarm02.L")
        rot["wrist.L"] = aim("wrist.L", np.array([0.02, -1.0, 0.15]))
        sh = sk.head["upperarm01.R"]
        # the torch at the chest, a little to the right, pointing ahead (MakeHuman looks along +z)
        g0 = V[:, 1].min()
        k = (V[:, 1].max() - g0) / P["height"]       # game metres to rest-pose units
        wrist_target = np.array([-0.17 * k, g0 + 1.07 * k, 0.30 * k])
        elbow, wp = two_bone("shoulder01.R", "upperarm01.R", "upperarm02.R", "lowerarm01.R", "lowerarm02.R", "wrist.R",
                             wrist_target, sh + np.array([-0.25, -0.35, -0.2]), sk)
        rot["upperarm01.R"] = aim("upperarm01.R", elbow - sh, "upperarm02.R")
        rot["lowerarm01.R"] = aim("lowerarm01.R", wp - elbow, "lowerarm02.R")
        rot["wrist.R"] = aim("wrist.R", np.array([0.05, -0.05, 1.0]))
    else:
        hang_l = np.array([0.12, -1.0, 0.25]); hang_r = np.array([-0.12, -1.0, 0.25])
        rot["upperarm01.L"] = aim("upperarm01.L", hang_l, "upperarm02.L")
        rot["upperarm01.R"] = aim("upperarm01.R", hang_r, "upperarm02.R")
        rot["lowerarm01.L"] = aim("lowerarm01.L", np.array([0.05, -0.4, 1.0]), "lowerarm02.L")
        rot["lowerarm01.R"] = aim("lowerarm01.R", np.array([-0.05, -0.4, 1.0]), "lowerarm02.R")
    G = sk.pose(rot)
    # fingers: wrapped round the torch on the right, loosely curled on the left
    for s, curl in ((".R", 1.15 if P["pose"] == "torch" else 0.5), (".L", 0.42)):
        for f in range(1, 6):
            for seg in range(1, 4):
                b = "finger%d-%d%s" % (f, seg, s)
                if b not in sk.bones:
                    continue
                ang = curl * (0.55 if f == 1 else (0.85, 1.0, 0.75)[seg - 1])
                rot[b] = finger_rot(b, s, ang, f == 1)
    G = sk.pose(rot)
    PV = sk.skin(V, W, G)

    # ---------------- feet on the ground, height, and turned to face -z like the game's player
    scale = P["height"] / (PV[:, 1].max() - PV[:, 1].min() + 0.025)
    ground = PV[:, 1].min()

    def to_game(p):
        p = (p - np.array([0, ground, 0])) * scale
        p[..., 1] += 0.022                     # the shoe soles
        return p * np.array([-1, 1, -1])

    PV = to_game(PV)
    tris = quads_to_tris(Q)
    # winding: Godot wants clockwise seen from outside; after the half turn the order still holds,
    # check it on the head's top (its normal should point up)
    N = vertex_normals(PV, tris)
    top = np.argmax(PV[:, 1])
    if N[top, 1] < 0:
        tris = tris[:, ::-1]; N = -N
        Q = Q[:, ::-1]; QUV = QUV[:, ::-1]

    def shell(mask, off, it=0, keep_feature=0.0):
        """A garment: the body's faces under mask, smoothed and let out along the normals."""
        fm = mask[Q].all(1)
        sub = Q[fm]
        P2 = PV.copy()
        if it:
            inner = np.zeros(len(PV), bool)
            inner[sub.ravel()] = True
            edge = np.zeros(len(PV), bool)
            outside = ~fm
            edge[Q[outside & mask[Q].any(1)].ravel()] = True
            P2 = smooth(P2, sub, inner & ~edge, it)
        # straighten the hem: smooth the garment's edge along itself, so it is a line and not
        # the staircase of the faces it was cut from
        ecount = {}
        for q in sub:
            for k in range(4):
                a_, b_ = int(q[k]), int(q[(k + 1) % 4])
                key = (a_, b_) if a_ < b_ else (b_, a_)
                ecount[key] = ecount.get(key, 0) + 1
        nb = {}
        for (a_, b_), c_ in ecount.items():
            if c_ == 1:
                nb.setdefault(a_, []).append(b_); nb.setdefault(b_, []).append(a_)
        if nb:
            bi = np.array(list(nb))
            for _ in range(14):
                avg = np.array([P2[nb[i]].mean(0) for i in bi])
                P2[bi] += 0.6 * (avg - P2[bi])
        n2 = vertex_normals(P2, quads_to_tris(sub))
        off_v = off if np.isscalar(off) else off
        P2 = P2 + n2 * (off_v if np.isscalar(off_v) else off_v[:, None])
        # never inside the skin
        d = np.einsum("ij,ij->i", P2 - PV, N)
        need = np.minimum(d - 0.004, 0)
        P2 -= N * need[:, None]
        return P2, sub, fm

    parts = []
    mats = {}
    covered = np.zeros(len(Q), bool)
    # interior of a garment: faces whose vertices are all inside it and away from its edge
    def interior(mask, rings=2):
        m = mask.copy()
        for _ in range(rings):
            fm = m[Q].all(1)
            keep = np.zeros(len(m), bool)
            keep[Q[fm].ravel()] = True
            edge = np.zeros(len(m), bool)
            for k in range(4):
                bad = ~fm
                edge[Q[bad][:, k]] = True
            m = m & ~edge
        return m[Q].all(1)

    out_faces = []
    if P["outfit"] == "inspector":
        cloth = [("Shirt", shirt, 0.011, 6), ("Trousers", trousers, 0.017, 14), ("Shoes", shoes, 0.012, 6)]
    else:
        cloth = [("Jacket", shirt, 0.014, 8), ("Trousers", trousers, 0.017, 14), ("Shoes", shoes, 0.012, 6)]
    legs_axis = {}
    for sd in (".L", ".R"):
        legs_axis[sd] = [to_game(posed(G["upperleg01" + sd], sk.head["upperleg01" + sd])),
                         to_game(posed(G["lowerleg01" + sd], sk.head["lowerleg01" + sd])),
                         to_game(posed(G["foot" + sd], sk.head["foot" + sd]))]
    for key, mask, off, it in cloth:
        P2, sub, fm = shell(mask, off, it)
        if key == "Trousers":
            P2 = hang_trousers(P2, np.unique(sub), legs_axis)
        if key == "Shoes":
            P2 = shape_shoes(P2, sub, legs_axis)
        out_faces.append((key, P2, sub))
        covered |= interior(mask)
    if vest.any():
        P2, sub, fm = shell(vest, 0.022, 8)
        out_faces.append(("Vest", P2, sub))
    # the hair shell
    P2 = PV + N * (hair_amt * 0.0075 * P["hair_len"] - 0.0012)[:, None]
    hsub = Q[hair_reg[Q].any(1)]
    out_faces.append(("Hair", P2, hsub))
    body_faces = Q[~covered]
    body_uv = QUV[~covered]

    # ---------------- the eyes, fitted to the eye helpers as MakeHuman does
    eyes = fit_proxy(os.path.join(DATA, "eyes", "high-poly", "high-poly.mhclo"), v)
    ev, evt, efaces = eyes
    # the eyes move with the head; the head bone is not posed, so only the global fit applies
    ev = to_game(ev)

    # ---------------- write
    os.makedirs(OUT, exist_ok=True)
    obj = os.path.join(OUT, name + ".obj")
    with open(obj, "w") as f:
        f.write("# %s, built by tools/make_person.py from the MakeHuman model (CC0)\no %s\n" % (name, name))
        base = 1
        tbase = 1
        nbase = 1
        def put(key, P_, quads_, quv_=None):
            nonlocal base, tbase, nbase
            used_ = np.unique(quads_)
            rm = -np.ones(len(P_), int); rm[used_] = np.arange(len(used_))
            q_ = rm[quads_]
            Pu = P_[used_]
            nn = vertex_normals(Pu, quads_to_tris(q_))
            f.write("usemtl %s\n" % key)
            for p in Pu:
                f.write("v %.5f %.5f %.5f\n" % tuple(p))
            for n in nn:
                f.write("vn %.4f %.4f %.4f\n" % tuple(n))
            if quv_ is not None:
                for c in quv_.reshape(-1, 2):
                    f.write("vt %.5f %.5f\n" % tuple(c))
                for k, qq in enumerate(q_):
                    t0 = tbase + k * 4
                    f.write("f %d/%d/%d %d/%d/%d %d/%d/%d %d/%d/%d\n" % (
                        qq[0] + base, t0, qq[0] + nbase, qq[1] + base, t0 + 1, qq[1] + nbase,
                        qq[2] + base, t0 + 2, qq[2] + nbase, qq[3] + base, t0 + 3, qq[3] + nbase))
                tbase += len(q_) * 4
            else:
                for qq in q_:
                    f.write("f %d//%d %d//%d %d//%d %d//%d\n" % (
                        qq[0] + base, qq[0] + nbase, qq[1] + base, qq[1] + nbase, qq[2] + base, qq[2] + nbase, qq[3] + base, qq[3] + nbase))
            base += len(Pu); nbase += len(Pu)
        put("Skin", PV, body_faces, body_uv)
        for key, P2, sub in out_faces:
            fm = np.zeros(len(Q), bool)
            # find each garment face's UVs (same faces as the body's)
            lookup = {tuple(q): i for i, q in enumerate(Q)}
            uvs = np.array([QUV[lookup[tuple(q)]] for q in sub])
            put(key, P2, sub, uvs)
        # eyes: triangles or quads as they come
        f.write("usemtl Eyes\n")
        etris = np.array([[fv[0], fv[k], fv[k + 1]] for fv, ft in efaces for k in range(1, len(fv) - 1)])
        en = vertex_normals(ev, etris)
        # the eye's normals point out of the eyeball
        for g in (ev[: len(ev) // 2], ev[len(ev) // 2:]):
            pass
        for p in ev:
            f.write("v %.5f %.5f %.5f\n" % tuple(p))
        for n in en:
            f.write("vn %.4f %.4f %.4f\n" % tuple(n))
        for c in evt:
            f.write("vt %.5f %.5f\n" % tuple(c))
        for fv, ft in efaces:
            f.write("f " + " ".join("%d/%d/%d" % (a + base, b + tbase, a + nbase) for a, b in zip(fv, ft)) + "\n")
    print("  wrote", obj)

    # ---------------- textures
    bake_skin(name, P, rest, N_rest, Q, QUV, eyes_mid, ipd, eyeL, eyeR, nose_tip, mouth, head_top, sk, hair_amt)
    bake_cloth(name, P)
    if vest.any():
        bake_vest(name, rest, Q, QUV, waist_y, neck_y)
    eye_png = os.path.join(DATA, "eyes", "materials", "brown_eye.png")
    if os.path.exists(eye_png):
        Image.open(eye_png).convert("RGBA").resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "eye.png"))

    # ---------------- the points the game needs
    head_c = to_game((eyeL + eyeR) / 2 - np.array([0, 0, 0.02]))
    fore_rest = eyes_mid + np.array([0, 0.045, 0.0])
    fore_i = np.argmin(np.linalg.norm(rest - fore_rest - np.array([0, 0, 0.05]), axis=1) + 5 * np.abs(rest[:, 0]))
    fore = PV[fore_i]; fore_n = N[fore_i]
    pts = {"forehead": fore.tolist(), "forehead_normal": fore_n.tolist(), "head": head_c.tolist(),
           "eyes": to_game(eyes_mid).tolist()}
    if P["pose"] == "torch":
        palm = posed(G["finger3-1.R"], sk.head["finger3-1.R"]) * 0.55 + posed(G["wrist.R"], sk.head["wrist.R"]) * 0.45
        pts["grip"] = to_game(palm).tolist()
    if vest.any():
        vb = PV[vest]
        pts["vest_back"] = [0.0, float(np.percentile(vb[:, 1], 70)), float(vb[:, 2].max())]
        pts["vest_front"] = [0.0, float(np.percentile(vb[:, 1], 70)), float(vb[:, 2].min())]
    pts["top"] = float(PV[:, 1].max())
    json.dump(pts, open(os.path.join(OUT, name + ".json"), "w"), indent=1)
    print("  points", {k: np.round(np.array(x), 3).tolist() for k, x in pts.items()})


def hang_trousers(P2, ids, axis):
    """Trousers hang straight from the hips: round each leg's axis no closer than a cloth radius
    that narrows a little from the thigh to the hem."""
    out = P2.copy()
    for i in ids:
        p = P2[i]
        side = ".L" if (p[0] * axis[".L"][0][0]) > 0 else ".R"
        hip, knee, ankle = axis[side]
        if p[1] > hip[1] + 0.02:
            continue
        best = None
        for a, b, r0, r1 in ((hip, knee, 0.085, 0.066), (knee, ankle, 0.066, 0.058)):
            d = b - a
            t = float(np.clip(np.dot(p - a, d) / np.dot(d, d), 0, 1))
            q = a + d * t
            dist = np.linalg.norm(p - q)
            if best is None or dist < best[0]:
                best = (dist, q, r0 + (r1 - r0) * t)
        dist, q, rmin = best
        # near the crotch the two legs meet: let the cloth stay where it is there
        w = np.clip((hip[1] - p[1]) / 0.12, 0, 1)
        r = p - q
        r[1] *= 0.15
        n = np.linalg.norm(r)
        if n < 1e-6:
            continue
        want = max(n, rmin * (0.6 + 0.4 * w))
        out[i] = q + r / n * want + np.array([0, p[1] - q[1], 0]) * 0.0 + (p - q) * 0.0
        out[i][1] = p[1]
    return out


def shape_shoes(P2, sub, axis):
    """Shoes: the toes smoothed away into a toe box, a flat sole on the ground."""
    ids = np.unique(sub)
    mask = np.zeros(len(P2), bool); mask[ids] = True
    out = smooth(P2, sub, mask, 18)
    n = vertex_normals(out, quads_to_tris(sub))
    out[ids] += n[ids] * 0.006
    out[ids, 1] = np.maximum(out[ids, 1], 0.0)
    return out


def finger_rot(b, s, ang, thumb):
    def f(Gp, sk):
        # curl about the hand's side-to-side axis (from the little finger's knuckle to the index)
        a = posed(Gp, sk.head["finger5-1" + s]) if False else None
        i2 = sk.head["finger2-1" + s]; i5 = sk.head["finger5-1" + s]
        axis = Gp[:3, :3] @ (i2 - i5)
        # flexion bends the finger toward the palm; the palm normal is the cross of the hand's
        # axis and its length; pick the sign that moves the tip that way
        d = Gp[:3, :3] @ (sk.tail[b] - sk.head[b])
        wr = sk.head["wrist" + s]
        length = Gp[:3, :3] @ (sk.head["finger3-1" + s] - wr)
        palm = np.cross(axis, length)
        # MakeHuman's palm faces down in the rest pose: the palm normal should point that way
        rest_down = Gp[:3, :3] @ np.array([0, -1.0, 0])
        if np.dot(palm, rest_down) < 0:
            palm = -palm
        if thumb:
            axis = Gp[:3, :3] @ (sk.head["finger3-1" + s] - wr)
        R = axis_angle(axis, ang)
        if np.dot(R @ d - d, palm) < 0:
            R = axis_angle(axis, -ang)
        return R
    return f


def fit_proxy(path, v):
    """MakeHuman's .mhclo fitting: each proxy vertex is a weighted triangle of base vertices plus
    an offset scaled by the body's own size."""
    lines = open(path, encoding="utf-8").read().splitlines()
    scales = {}
    refs = []
    obj_file = None
    mode = None
    for l in lines:
        p = l.split()
        if not p or p[0].startswith("#"):
            continue
        if p[0] in ("x_scale", "y_scale", "z_scale"):
            a, b, s = int(p[1]), int(p[2]), float(p[3])
            ax = "xyz".index(p[0][0])
            scales[ax] = abs(v[a, ax] - v[b, ax]) / s
        elif p[0] == "obj_file":
            obj_file = p[1]
        elif p[0] == "verts":
            mode = "verts"
        elif p[0] in ("weights", "delete_verts"):
            mode = None
        elif mode == "verts":
            if len(p) == 1:
                refs.append(([int(p[0])], [1.0], [0, 0, 0]))
            elif len(p) >= 9:
                refs.append(([int(p[0]), int(p[1]), int(p[2])], [float(p[3]), float(p[4]), float(p[5])],
                             [float(p[6]), float(p[7]), float(p[8])]))
    pv, pvt, pf, _ = read_obj(os.path.join(os.path.dirname(path), obj_file))
    out = np.zeros((len(refs), 3))
    sc = np.array([scales.get(0, 1), scales.get(1, 1), scales.get(2, 1)])
    for i, (r, w, o) in enumerate(refs):
        out[i] = sum(v[a] * ww for a, ww in zip(r, w)) + np.array(o) * sc
    return out, pvt, pf


def hair_region(rest, N, eyes_mid, ipd, top, sk):
    """Scalp: above a hairline that runs across the forehead, over the temples, round behind the
    ears and down to the nape, all of it smooth. Returns the vertex mask and a 0..1 amount that
    thins to nothing at the hairline."""
    h0 = sk.head["head"]
    c = np.array([0.0, eyes_mid[1], h0[2] + 0.01])
    d = rest - c
    x, y, z = d[:, 0], d[:, 1], d[:, 2]
    t = np.clip(np.arctan2(np.abs(x), z) / math.pi, 0, 1)   # 0 front, 0.5 side, 1 back

    def ease(a, b, v):
        q = np.clip((v - a) / (b - a), 0, 1)
        return q * q * (3 - 2 * q)
    front_line = eyes_mid[1] + 1.2 * ipd
    temple = eyes_mid[1] + 0.55 * ipd
    over_ear = eyes_mid[1] + 0.62 * ipd
    nape = sk.head["neck03"][1] + 0.015
    # a slightly receding M at the temples, then down the sideburn, up over the ear, down the back
    line = front_line + (temple - front_line) * ease(0.1, 0.33, t)
    line = line - 0.35 * ipd * np.exp(-((t - 0.40) / 0.035) ** 2)          # sideburn
    line = line + (over_ear - line) * ease(0.43, 0.5, t) * (1 - ease(0.6, 0.68, t))
    line = line + (nape - line) * ease(0.62, 0.95, t)
    above = rest[:, 1] - line
    # nothing on the ear itself
    ear_c = np.array([0.0, eyes_mid[1] - 0.15 * ipd, h0[2] + 0.0])
    ear = np.exp(-(((np.abs(rest[:, 0]) - 0.07) / 0.018) ** 2 + ((rest[:, 1] - ear_c[1]) / 0.035) ** 2 + ((rest[:, 2] - ear_c[2]) / 0.03) ** 2))
    head_only = ease(sk.head["neck03"][1] - 0.03, sk.head["neck03"][1], rest[:, 1])
    amt = np.clip(above / 0.016, 0, 1) ** 0.8 * head_only * (1 - ear)
    # crew cut: fuller on top, short at the sides and the nape
    amt *= 0.55 + 0.45 * ease(eyes_mid[1] + 0.6 * ipd, eyes_mid[1] + 1.6 * ipd, rest[:, 1])
    mask = amt > 0.0
    return mask, amt


def bake_skin(name, P, rest, N, Q, QUV, eyes_mid, ipd, eyeL, eyeR, nose_tip, mouth, top, sk, hair_amt):
    tris = quads_to_tris(Q)
    tuv = np.concatenate([QUV[:, [0, 1, 2]], QUV[:, [0, 2, 3]]])
    # flip V: OBJ's origin is bottom-left, images top-left
    tuv = tuv.copy(); tuv[..., 1] = 1 - tuv[..., 1]
    attr = np.concatenate([rest, N, hair_amt[:, None]], 1)[tris]
    sr, sg, sb = P["skin"]
    hr, hg, hb = P["hair"]

    def shade(a):
        p = a[:, :3]; n = a[:, 3:6]; hair = a[:, 6]
        d = p - eyes_mid
        x, y, z = d[:, 0] / ipd, d[:, 1] / ipd, d[:, 2] / ipd
        ax = np.abs(x)
        col = np.tile(np.array([sr, sg, sb]), (len(p), 1))
        # broad blotches and fine mottling
        n1 = noise3(p, 18.0, 1) - 0.5
        n2 = noise3(p, 90.0, 2) - 0.5
        n3 = noise3(p, 400.0, 3) - 0.5
        col *= (1 + 0.10 * n1[:, None] + 0.07 * n2[:, None] + 0.05 * n3[:, None])
        # uneven tone: some patches warmer, some more olive
        n4 = noise3(p, 35.0, 4) - 0.5
        col += n4[:, None] * np.array([0.03, 0.01, -0.025])
        # freckles and moles, a few
        spots = np.clip((noise3(p, 700.0, 5) - 0.8) * 6, 0, 1) * 0.25
        col *= (1 - spots[:, None] * np.array([0.6, 0.75, 0.85]))
        on_head = (p[:, 1] > sk.head["neck01"][1]).astype(float)
        # warmer, ruddier: cheeks, nose, ears, lips
        cheek = np.exp(-(((ax - 0.62) / 0.33) ** 2 + ((y + 0.75) / 0.35) ** 2)) * on_head * (z > -0.6)
        nose = np.exp(-((ax / 0.22) ** 2 + ((y + 0.75) / 0.45) ** 2)) * on_head * (z > -0.1)
        ears = (ax > 0.95) * on_head * np.exp(-((y + 0.4) / 0.7) ** 2)
        red = 0.10 * cheek + 0.09 * nose + 0.08 * ears
        col = col * (1 - red[:, None]) + red[:, None] * np.array([0.66, 0.36, 0.33])
        # inside the nostrils
        nost = on_head * (ax < 0.32) * (y < -0.6) * (y > -1.05) * (z > 0.0) * np.clip(-n[:, 1] * 1.6 - 0.2, 0, 1) * (n[:, 2] > -0.6)
        col *= (1 - 0.65 * nost[:, None])
        # the hollows round the eyes: darker, a little purple-brown
        sock = np.exp(-(((ax - 0.5) / 0.32) ** 2 + ((y + 0.08) / 0.2) ** 2)) * on_head * (z > -0.5)
        col *= (1 - 0.16 * sock[:, None] * np.array([1.0, 1.08, 0.95]))
        # lips
        c = mouth["c"]
        m = p - c
        mw = mouth["w"]
        u = np.clip(np.abs(m[:, 0]) / mw, 0, 1.5)
        # the upper lip's edge: a cupid's bow, high either side of the middle, down to the corner
        top = mouth["up"] * (1.0 - 0.18 * np.exp(-(u / 0.12) ** 2) + 0.06 * np.exp(-((u - 0.3) / 0.12) ** 2)) * (1 - u ** 2.2)
        bot = mouth["lo"] * (1 - u ** 2.0)
        front = (m[:, 2] > -0.025) & on_head.astype(bool) & (u < 1)
        inside = np.where(m[:, 1] >= 0, (top - m[:, 1]) / 0.0025, (bot + m[:, 1]) / 0.0025)
        lipa = np.clip(inside, 0, 1) * front * np.clip((1 - u) / 0.15, 0, 1)
        lipc = np.array([0.62, 0.37, 0.35]) * (1 + 0.06 * n2[:, None])
        lipc = np.where((m[:, 1] < 0)[:, None], lipc * 1.04, lipc * 0.94)
        col = col * (1 - 0.7 * lipa[:, None]) + lipc * 0.7 * lipa[:, None]
        # the dark line where the lips meet, fading into the corners
        la = np.exp(-(m[:, 1] / 0.0011) ** 2) * front * np.clip((1.08 - u) / 0.2, 0, 1)
        col *= (1 - 0.55 * la[:, None])
        # eyebrows, hair by hair: a band over each eye, thicker at the inner end
        bx = (ax - 0.12) / 0.62                         # 0 at the inner end, 1 at the tail
        arch = 0.42 + 0.10 * np.sin(np.clip(bx, 0, 1) * math.pi * 0.85) - 0.06 * bx
        thick = 0.13 * (1 - 0.55 * np.clip(bx, 0, 1))
        brow = (bx > 0) & (bx < 1.02) & (np.abs(y - arch) < thick) & (z > -0.55) & on_head.astype(bool)
        strands = noise3(p * np.array([1.0, 0.25, 1.0]), 1400.0, 7)
        bd = np.clip((thick - np.abs(y - arch)) / thick, 0, 1) * (0.55 + 0.6 * strands) * np.clip((1.02 - bx) / 0.25, 0, 1)
        bd = np.clip(bd * np.clip(bx / 0.08, 0, 1), 0, 1)
        brc = np.array([0.06, 0.05, 0.045]) * 0.4 + np.array(P["hair"]) * 0.6
        col = np.where(brow[:, None], col * (1 - 0.9 * bd[:, None]) + brc * 0.9 * bd[:, None], col)
        # stubble: jaw, chin, upper lip; shaved this morning, a long night ago
        jaw = (y < -1.15) & (y > -2.35) & (ax < 1.05) & (z > -0.6) & on_head.astype(bool)
        moust = (y < -0.95) & (m[:, 1] > 0.0) & (np.abs(m[:, 0]) < mw * 1.1) & (m[:, 2] > -0.03)
        st = (jaw | moust) & (lipa < 0.05)
        dots = (noise3(p, 2600.0, 9) > 0.62).astype(float)
        amount = P["stubble"] * (0.25 + 0.75 * dots) * np.clip((-(y + 1.15)) / 0.2, 0, 1)
        amount = np.where(moust, P["stubble"] * (0.25 + 0.75 * dots), amount)
        col = np.where(st[:, None], col * (1 - 0.32 * amount[:, None]) + np.array([0.12, 0.1, 0.09]) * 0.32 * amount[:, None], col)
        # under the hair: the scalp shows a grey-blue shadow of cropped hair
        hcol = np.array([hr, hg, hb])
        sc = np.clip(hair * 1.6, 0, 1) * 0.75
        col = col * (1 - sc[:, None]) + hcol * sc[:, None]
        # palms and soles are paler, knuckles a little redder
        rgb = np.clip(col, 0, 1)
        return np.concatenate([rgb, np.ones((len(p), 1))], 1)

    img, cov = bake(tris, tuv, attr, 2048, shade)
    img = dilate(img, cov, 10)
    im = Image.fromarray((np.clip(img[..., :3], 0, 1) ** (1 / 1.0) * 255).astype(np.uint8))
    im.save(os.path.join(OUT, name + "_skin.jpg"), quality=93)

    # the skin's relief, as a normal map: pores everywhere (bigger on the nose and cheeks), the
    # fine lines of a man near forty at the forehead and the corners of the eyes, the lip creases
    def shade_h(a):
        p = a[:, :3]
        d = p - eyes_mid
        x, y, z = d[:, 0] / ipd, d[:, 1] / ipd, d[:, 2] / ipd
        ax = np.abs(x)
        on_head = (p[:, 1] > sk.head["neck01"][1]).astype(float)
        pore = noise3(p, 1500.0, 31)
        pore = -np.clip(0.42 - pore, 0, 1) * 2.0             # small pits
        tz = np.exp(-((ax / 0.5) ** 2 + ((y + 0.7) / 0.6) ** 2)) * on_head
        h = pore * (0.5 + 0.8 * tz) + 0.35 * (noise3(p, 420.0, 32) - 0.5)
        fore = on_head * np.clip((y - 0.75) / 0.2, 0, 1) * np.clip((1.45 - y) / 0.2, 0, 1) * (ax < 0.9) * (z > -0.6)
        h += -0.22 * fore * (np.sin(y * ipd * 2 * math.pi / 0.009 + 1.5 * noise3(p, 40.0, 33)) > 0.86) * (P["age"] / 40.0)
        crow = on_head * np.exp(-(((ax - 0.98) / 0.12) ** 2 + ((y + 0.05) / 0.18) ** 2)) * (z > -0.8)
        ang = np.arctan2(y + 0.05, ax - 0.85)
        h += -0.25 * crow * (np.sin(ang * 14 + 2 * noise3(p, 60.0, 34)) > 0.75) * (P["age"] / 40.0)
        m = p - mouth["c"]
        lipz = (np.abs(m[:, 0]) < mouth["w"]) & (m[:, 1] < mouth["up"]) & (m[:, 1] > -mouth["lo"]) & (m[:, 2] > -0.025)
        h += -0.5 * lipz * (np.sin(m[:, 0] * 2 * math.pi / 0.0016) > 0.7)
        return np.stack([h, h, h, np.ones(len(p))], 1)
    img, cov = bake(tris, tuv, attr, 2048, shade_h)
    hgt = dilate(img, cov, 6)[..., 0]
    gx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5
    gy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5
    k = 0.9
    nrm = np.stack([-gx * k, gy * k, np.ones_like(hgt)], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_skin_n.png"))

    # the hair: strands combed back from the forehead, darker roots, a strand normal map
    def shade_hair(a):
        p = a[:, :3]
        # strands run front to back on top and down the sides: stretch the noise along them
        q = p * np.array([1.0, 0.35, 0.08])
        s1 = 0.6 * noise3(q, 5200.0, 11) + 0.4 * noise3(q, 2600.0, 13)
        s2 = noise3(p, 260.0, 12)
        v = 0.75 + 0.55 * (s1 - 0.5) + 0.25 * (s2 - 0.5)
        rgb = np.clip(np.array(P["hair"]) * v[:, None] * 1.6, 0, 1)
        return np.concatenate([rgb, s1[:, None]], 1)
    img, cov = bake(tris, tuv, attr, 1024, shade_hair)
    img = dilate(img, cov, 10)
    Image.fromarray((np.clip(img[..., :3], 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_hair.jpg"), quality=92)
    hgt = img[..., 3]
    gx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5
    gy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5
    nrm = np.stack([-gx * 1.4, gy * 1.4, np.ones_like(hgt)], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_hair_n.png"))


def bake_vest(name, rest, Q, QUV, waist_y, neck_y):
    """The reflective vest: fluorescent yellow-green polyester with two silver bands round the
    body, stitched edges, a little grime."""
    tris = quads_to_tris(Q)
    tuv = np.concatenate([QUV[:, [0, 1, 2]], QUV[:, [0, 2, 3]]]).copy()
    tuv[..., 1] = 1 - tuv[..., 1]
    attr = rest[tris]
    h = neck_y - waist_y

    def shade(a):
        y = (a[:, 1] - waist_y) / h
        col = np.tile(np.array([0.74, 0.88, 0.1]), (len(a), 1))
        mesh = noise3(a, 1800.0, 21)
        col *= (0.9 + 0.12 * mesh)[:, None]
        grime = noise3(a, 30.0, 22)
        col *= (1 - 0.12 * np.clip(grime - 0.45, 0, 1) * 2)[:, None]
        for b in (0.2, 0.42):
            band = np.abs(y - b) < 0.045
            edge = np.abs(np.abs(y - b) - 0.045) < 0.006
            col = np.where(band[:, None], np.array([0.78, 0.79, 0.8]) * (0.92 + 0.1 * noise3(a, 600.0, 23))[:, None], col)
            col = np.where(edge[:, None], col * 0.75, col)
        return np.concatenate([np.clip(col, 0, 1), np.ones((len(a), 1))], 1)
    img, cov = bake(tris, tuv, attr, 1024, shade)
    img = dilate(img, cov, 10)
    Image.fromarray((np.clip(img[..., :3], 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_vest.jpg"), quality=92)


def bake_cloth(name, P):
    """A cotton weave for the shirt and trousers (tiling detail; the colour is set in the game)."""
    path = os.path.join(OUT, "weave.png")
    if os.path.exists(path):
        return
    s = 512
    yy, xx = np.mgrid[0:s, 0:s]
    warp = np.sin(xx * 2 * math.pi / 4.0) * 0.5 + 0.5
    weft = np.sin(yy * 2 * math.pi / 4.0) * 0.5 + 0.5
    over = ((xx // 4 + yy // 4) % 2).astype(float)
    v = 0.78 + 0.12 * (over * warp + (1 - over) * weft) + 0.08 * (value_noise((s, s), 16, RNG, 3) - 0.5)
    Image.fromarray((np.clip(v, 0, 1) * 255).astype(np.uint8)).save(path)


if __name__ == "__main__":
    only = sys.argv[2:] or list(PEOPLE)
    for n in only:
        print(n)
        build(n, PEOPLE[n])
