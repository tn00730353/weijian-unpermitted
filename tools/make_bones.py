"""The remains behind the roof mirror, sculpted here: every bone is a signed distance field (smooth
unions, hollows cut out) turned into a mesh, then set down as somebody who sat against the wall.

    python3 tools/make_bones.py   ->  assets/bones/remains.glb

Needs only numpy. Bones are shaped in centimetres round their own origin; the figure is in metres,
x to its left, y up, z away from the wall at its back (z -0.065)."""
import json, math, os, struct
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = np.random.default_rng(1977)
PARTS = []   # verts, normals, colours, faces

# ---------------- fields ----------------
A = lambda *v: np.array(v, dtype=np.float32)
def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)
def ln(v): return np.sqrt((v * v).sum(-1))
def rot(x=0, y=0, z=0):
    x, y, z = map(math.radians, (x, y, z))
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    return (np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]) @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])).astype(np.float32)
def ell(p, c, r, R=None):
    q = p - A(*c)
    if R is not None: q = q @ R
    r = A(*r); a = ln(q / r); b = ln(q / (r * r))
    return a * (a - 1) / np.maximum(b, 1e-5)
def cap(p, a, b, ra, rb=None):
    a, b = A(*a), A(*b); rb = ra if rb is None else rb
    d = b - a; h = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    return ln(p - a - h[..., None] * d) - (ra + (rb - ra) * h)
def box(p, c, hs, r, R=None):
    q = p - A(*c)
    if R is not None: q = q @ R
    q = np.abs(q) - (A(*hs) - r)
    return ln(np.maximum(q, 0)) + np.minimum(q.max(-1), 0) - r
def path(p, pts, rs, k=.3):
    d = None
    for i in range(len(pts) - 1):
        c = cap(p, pts[i], pts[i + 1], rs[i], rs[i + 1]); d = c if d is None else smin(d, c, k)
    return d
def noise(p, f, seed=0):
    """Cheap value: a few crossed sines, -1..1."""
    q = p * f + seed * 1.7
    return (np.sin(q[..., 0] * 1.3 + 2 * np.sin(q[..., 1] * .9)) + np.sin(q[..., 1] * 1.7 + 2 * np.sin(q[..., 2] * 1.1)) + np.sin(q[..., 2] * 1.5 + 2 * np.sin(q[..., 0] * .7))) / 3

# ---------------- field -> mesh (surface nets) ----------------
def mesh(f, lo, hi, h):
    lo = np.array(lo, dtype=np.float32); n = np.ceil((np.array(hi) - lo) / h).astype(int) + 1
    ax = [lo[i] + h * np.arange(n[i], dtype=np.float32) for i in range(3)]
    v = np.concatenate([f(np.stack(np.meshgrid(ax[0][i:i + 24], ax[1], ax[2], indexing="ij"), -1)) for i in range(0, n[0], 24)])
    s = v < 0
    if s[0].any() or s[-1].any() or s[:, 0].any() or s[:, -1].any() or s[:, :, 0].any() or s[:, :, -1].any():
        return mesh(f, lo - 1.5, np.array(hi) + 1.5, h)      # it reaches past the box
    m = tuple(n - 1); acc = np.zeros(m + (3,), np.float32); cnt = np.zeros(m, np.float32)
    sl = lambda o: tuple(slice(o[i], o[i] + m[i]) for i in range(3))
    for a in range(3):
        for u in (0, 1):
            for w in (0, 1):
                o = [0, 0, 0]; o[(a + 1) % 3] = u; o[(a + 2) % 3] = w; e = list(o); e[a] = 1
                va, vb = v[sl(o)], v[sl(e)]; x = (va < 0) != (vb < 0)
                t = np.where(x, va / np.where(x, va - vb, 1), 0)
                q = np.zeros(m + (3,), np.float32) + np.array(o, np.float32); q[..., a] = t
                acc += q * x[..., None]; cnt += x
    act = cnt > 0; idx = np.full(m, -1); idx[act] = np.arange(act.sum())
    P = (np.argwhere(act) + acc[act] / cnt[act][:, None]) * h + lo
    F = []
    for a in range(3):
        b, c = (a + 1) % 3, (a + 2) % 3
        s0 = np.take(s, range(n[a] - 1), a); s1 = np.take(s, range(1, n[a]), a)
        for flip in (False, True):
            g = np.argwhere(s1 & ~s0 if flip else s0 & ~s1)
            def at(db, dc):
                k = g.copy(); k[:, b] -= db; k[:, c] -= dc; return idx[k[:, 0], k[:, 1], k[:, 2]]
            q = np.stack([at(1, 1), at(0, 1), at(0, 0), at(1, 0)], 1)
            if flip: q = q[:, ::-1]
            F += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
    return P.astype(np.float32), np.concatenate(F)
def finish(f, P, F, h, seed=0, tone=1.0):
    """Normals and dirt from the field itself: hollows hold the dark."""
    e = h * .6
    N = np.stack([f(P + d) - f(P - d) for d in np.eye(3, dtype=np.float32) * e], -1)
    N /= np.maximum(ln(N), 1e-6)[:, None]
    occ = np.ones(len(P), np.float32)
    for d, w in ((.45, .30), (1.2, .38), (2.6, .30), (5.0, .26)): occ -= w * np.clip(1 - f(P + N * d) / d, 0, 1)
    occ = np.clip(occ, 0, 1)
    return N.astype(np.float32), colour(P, occ, seed) * tone
def colour(P, occ, seed):
    base = A(.70, .60, .43); pale = A(.83, .77, .62); dirt = A(.20, .125, .065); black = A(.035, .024, .016)
    a = np.clip(.5 + .9 * noise(P, .55, seed), 0, 1)[:, None]; c = base * (1 - a) + pale * a
    st = np.clip(noise(P, 1.3, seed + 5) * .7 + noise(P, 3.7, seed + 9) * .5 - .12, 0, 1)[:, None]
    c = c * (1 - .62 * st) + dirt * .62 * st
    d = np.clip((1 - occ) * 1.35, 0, 1)[:, None]
    c = c * (1 - d) + (dirt * (1 - d) + black * d) * d
    return (c * (1 + .10 * noise(P, 9.0, seed + 2))[:, None]).clip(0, 1)
def add(P, N, C, F, R=np.eye(3), t=(0, 0, 0), s=.01):
    R = np.asarray(R)
    PARTS.append(((P @ R.T) * s + np.array(t), N @ R.T, C, F))
COARSE = 2.3      # one number for how fine it all is: 1.0 is 650 000 triangles, this about a quarter
def sculpt(f, lo, hi, h, R=np.eye(3), t=(0, 0, 0), seed=0, tone=1.0):
    h *= COARSE
    P, F = mesh(f, lo, hi, h); N, C = finish(f, P, F, h, seed, tone); add(P, N, C, F, R, t)

# ---------------- the skull ----------------
def orbit(p, s, g=0.0):
    R = rot(6, s * -20, s * -9)
    q = (p - A(s * 3.4, -.85, 7.1)) @ R
    r = 1.0 + .13 * np.clip(q[..., 2], -4, 1)            # narrows going back
    a = np.power(np.power(np.abs(q[..., 0]) / 1.92, 2.7) + np.power(np.abs(q[..., 1]) / 1.72, 2.7) + 1e-9, 1 / 2.7)
    return np.maximum((a - np.maximum(r, .2)) * 1.7 - g, np.maximum(-q[..., 2] - 4.2, q[..., 2] - 4.0))
def skull(p0):
    p = p0.copy(); side = np.where(p[..., 0] < 0, -1., 1.); X = np.abs(p[..., 0])
    p[..., 0] = X
    d = ell(p, (0, 3.6, -2.6), (6.7, 5.9, 8.3))
    d = smin(d, ell(p, (1.6, 3.8, -4.6), (5.4, 5.1, 5.7)), 2.0)          # the parietal bosses
    d = smin(d, ell(p, (0, 3.1, 2.5), (5.3, 4.9, 4.6)), 2.0)             # forehead
    d = smin(d, ell(p, (0, 0.2, -7.6), (4.6, 3.6, 3.6)), 1.6)            # back of the head
    d = smin(d, ell(p, (0, 1.4, 4.3), (4.9, 2.9, 3.3)), 1.2)              # the brow's mass
    d = smin(d, ell(p, (0, -1.6, 2.6), (4.7, 3.9, 4.1)), 1.0)             # and what the sockets are cut into
    d = smax(d, -box(p, (0, -8.1, -4.6), (9, 4.6, 7.5), 1.5, rot(-12)), 1.3)   # flat underneath
    d = smax(d, -ell(p, (7.75, .4, 1.6), (1.75, 3.7, 3.2)), 1.0)         # the hollow at the temple
    d = smin(d, cap(p, (5.2, -1.5, -2.7), (5.1, -4.4, -2.0), 1.35, .75), .9)  # mastoid
    d = smin(d, path(p, [(.9, .95, 7.35), (3.0, 1.55, 7.25), (5.0, .55, 5.7)], [.62, .60, .62]), .85)  # brow
    d = smin(d, path(p, [(5.05, .5, 5.7), (5.35, -1.2, 5.1), (5.0, -2.9, 5.3)], [.55, .50, .85]), .5)
    d = smin(d, box(p, (0, -4.4, 4.6), (3.0, 3.0, 2.7), 1.5), 1.2)        # upper jaw
    d = smin(d, path(p, [(5.0, -2.9, 5.2), (3.2, -3.6, 6.5), (2.0, -4.2, 6.9)], [.95, .85, .7]), .8)   # cheek
    d = smin(d, path(p, [(1.05, .8, 7.4), (1.2, -1.4, 7.7), (1.9, -3.2, 7.4)], [.68, .66, .8]), .5)
    d = smin(d, path(p, [(1.8, -3.0, 7.2), (3.3, -2.75, 6.95), (4.9, -2.3, 5.7)], [.42, .40, .5]), .45)  # lower rim
    d = smin(d, path(p, [(0, .9, 7.6), (0, -.6, 8.1), (0, -1.9, 9.0)], [.62, .55, .42]), .5)            # nose bones
    d = smax(d, -orbit(p, 1.0), .28)
    d = smin(d, path(p, [(5.3, -2.9, 5.0), (6.7, -2.85, 2.6), (6.75, -2.2, -.2), (6.0, -1.9, -2.0)], [.75, .42, .40, .5]), .35)   # the arch, free of the temple
    na = np.minimum(ell(p, (.62, -4.35, 8.2), (.78, 1.0, 3.4)), cap(p, (.25, -2.2, 9.4), (.42, -4.1, 7.0), .42, .75))
    d = smax(d, -smin(na, cap(p, (0, -2.4, 9.2), (0, -4.6, 8.6), .3, .5), .2), .18)
    d = smin(d, box(p, (.0, -3.9, 5.9), (.06, 1.5, 1.2), .05), .08)        # septum
    d = smin(d, cap(p, (0, -5.35, 7.3), (0, -5.5, 8.0), .3, .12), .25)    # the little spine under it
    d = smax(d, -ell(p, (3.15, -3.55, 7.75), (.25, .2, .8)), .15)          # infraorbital hole
    d = smax(d, -ell(p, (3.6, -4.9, 7.1), (.9, .9, .6)), .5)
    d = smax(d, -ell(p, (0, -9.0, 3.6), (2.1, 3.1, 3.0)), .5)             # roof of the mouth
    d = smin(d, arch(p, -6.2, .62, 0), .35)
    # tooth roots show as ridges, seams wander over the vault
    ang = np.arctan2(X, p[..., 2] - 3.6)
    d = d - .07 * np.cos(ang * 11.5) * np.exp(-((p[..., 1] + 5.9) / 1.0) ** 2) * (p[..., 2] > 3)
    up = p[..., 1] > 1
    w = .35 * np.sin(p[..., 0] * 5.1) + .18 * np.sin(p[..., 0] * 13)
    d = d + .10 * np.exp(-((p0[..., 2] - 1.6 + .10 * X * X + w * .5) / .09) ** 2) * up
    d = d + .10 * np.exp(-((p0[..., 0] + .3 * np.sin(p[..., 2] * 4.7) + .15 * np.sin(p[..., 2] * 11)) / .09) ** 2) * up * (p[..., 2] < 1.4)
    # a crack from the left brow, where something came down on it
    cx = p0[..., 0] - (2.6 + .55 * (p[..., 1] - 2) + .35 * np.sin(p[..., 1] * 2.3) + .15 * np.sin(p[..., 1] * 7))
    d = d + .32 * np.exp(-(cx / .11) ** 2) * (p[..., 1] > 1.9) * (p[..., 1] < 7.6) * (p[..., 2] > 0)
    return d + .035 * noise(p0, 2.1, 3) + .018 * noise(p0, 5.3, 4)
def arcpt(a, wide=0.0):
    return (math.sin(a) * (2.75 + wide), 3.7 + math.cos(a) * (3.75 + wide))
def arch(p, y, r, k):
    pts = [arcpt(a) for a in np.linspace(0, 1.75, 6)]
    return path(p, [(x, y, z) for x, z in pts], [r] * 6)
TEETH = [(.13, .43, .33, .95), (.36, .34, .30, .88), (.57, .40, .40, 1.02), (.80, .36, .45, .80), (1.03, .36, .46, .76), (1.29, .50, .52, .72), (1.58, .48, .50, .66)]
def teeth(y0, up, gone):
    """One crown after another; two went missing long ago."""
    def f(p):
        d = np.full(p.shape[:-1], 9., np.float32)
        for s in (-1, 1):
            for i, (a, w, dp, h) in enumerate(TEETH):
                if (s, i) in gone: continue
                x, z = arcpt(a, .06 if up else -.12)
                R = rot(0, math.degrees(a) * s * .93, 0) @ rot((-7 if up else 6) if i < 3 else 0, 0, s * (i - 3) * .8)
                q = (p - A(s * x, y0, z)) @ R
                t = np.clip(q[..., 1] * (-1 if up else 1) / h, -.6, 1.05)
                taper = .74 + .30 * np.clip(t, 0, 1) ** .7
                thin = 1.0 - (.62 if i < 2 else .4 if i == 2 else .08) * np.clip(t, 0, 1)
                e = np.stack([q[..., 0] / taper, (q[..., 1] * (-1 if up else 1) - h * .32), q[..., 2] / thin], -1)
                k = box(e, (0, 0, 0), (w * 1.0, h * .68, dp * .9), .15) * .6
                d = np.minimum(d, k)
        return d
    return f
def jaw(p0):
    p = p0.copy(); X = p[..., 0] = np.abs(p[..., 0])
    b = [(0, -10.4, 7.55), (1.5, -10.3, 7.1), (2.9, -10.0, 5.2), (4.0, -9.5, 2.6), (4.75, -8.6, .3)]
    d = path(p, b, [.72, .72, .66, .66, .7], .5)
    d = smin(d, path(p, [(x, y + 1.05, z * .97) for x, y, z in b[:4]], [.55, .52, .52, .55], .4), .7)
    q = (p - A(5.0, -5.9, -.35)) @ rot(-9, 0, -4)
    d = smin(d, box(q, (0, 0, 0), (.40, 3.0, 1.5), .38), .7)
    d = smin(d, cap(p, (5.1, -3.6, -1.35), (5.15, -2.3, -1.55), .45, .62), .4)    # condyle
    d = smin(d, cap(p, (5.0, -3.7, .8), (5.0, -2.5, 1.35), .5, .2), .4)      # coronoid
    d = smin(d, ell(p, (0, -10.75, 8.0), (1.15, .75, .6)), .5)             # chin
    d = smax(d, -ell(p, (1.75, -9.7, 7.55), (.2, .2, .7)), .12)
    d = smax(d, -ell(p, (0, -9.6, 8.35), (1.8, .35, .35)), .4)
    ang = np.arctan2(X, p[..., 2] - 3.6)
    d = d - .06 * np.cos(ang * 11.5) * np.exp(-((p[..., 1] + 9.2) / .7) ** 2)
    return d + .035 * noise(p0, 2.3, 7)

# ---------------- the rest ----------------
def femur(L):
    def f(p):
        d = path(p, [(0, 0, 0), (0, -L * .33, .75), (0, -L * .66, .7), (0, -L + 3, 0)], [1.45, 1.22, 1.28, 1.75], 1.2)
        d = smin(d, cap(p, (0, -.5, 0), (-3.7, 2.6, .5), 1.4, 1.15), 1.0)
        d = smin(d, ell(p, (-4.4, 3.2, .6), (2.25, 2.25, 2.25)), .35)       # the ball
        d = smin(d, ell(p, (.9, 1.3, -.3), (1.5, 2.2, 1.7)), .8)              # trochanter
        d = smin(d, ell(p, (-.9, -3.8, -1.2), (.9, 1.2, .8)), .6)
        for s in (-1, 1): d = smin(d, ell(p, (s * 2.05, -L, -.7), (1.65, 2.1, 2.9)), .9)
        d = smax(d, -ell(p, (0, -L - 1.2, -2.6), (.85, 2.2, 2.6)), .5)
        d = smax(d, -ell(p, (0, -L - .2, 2.6), (.9, 2.4, .9)), .6)
        return d + .05 * noise(p, 1.6, 1)
    return f, (-7.6, -L - 3.3, -4.6), (4.2, 6.4, 4.2)
def tibia(L):
    def f(p):
        d = path(p, [(0, 0, 0), (0, -L * .3, .35), (0, -L * .7, .1), (0, -L, 0)], [1.7, 1.25, 1.05, 1.55], 1.2)
        d = smin(d, box(p, (0, .7, -.4), (3.5, 1.35, 2.3), 1.1), 1.3)
        d = smin(d, ell(p, (0, -3.2, 1.9), (.9, 1.7, .7)), .8)
        d = smin(d, cap(p, (-1.3, -L + .4, 0), (-1.5, -L - 1.6, .1), .85, .5), .6)
        d = smin(d, cap(p, (3.0, -.9, -1.6), (2.6, -L * .5, -1.2), .75, .52), .15)   # fibula
        d = smin(d, cap(p, (2.6, -L * .5, -1.2), (2.05, -L - .8, -.5), .52, .72), .3)
        d = smin(d, ell(p, (2.0, -L - 1.5, -.4), (.75, 1.4, .95)), .4)
        return d + .05 * noise(p, 1.7, 2)
    return f, (-4.6, -L - 3.6, -3.7), (4.9, 3.2, 3.6)
def patella(p): return smax(ell(p, (0, 0, 0), (2.1, 2.2, 1.1)), -ell(p, (0, 0, -2.1), (3, 3, 1.5)), .3) + .05 * noise(p, 2, 3)
def humerus(L):
    def f(p):
        d = path(p, [(0, 0, 0), (0, -L * .5, .1), (0, -L + 2, 0)], [1.35, 1.0, 1.05], 1.0)
        d = smin(d, ell(p, (-1.0, 1.2, -.3), (2.15, 2.15, 2.1)), .5)
        d = smin(d, ell(p, (1.1, .9, .6), (1.0, 1.5, 1.2)), .5)
        d = smin(d, box(p, (0, -L + .6, 0), (2.7, 1.0, .62), .55), 1.0)
        d = smin(d, cap(p, (-1.7, -L - .5, .2), (1.8, -L - .5, .2), .95, .85), .5)
        d = smax(d, -ell(p, (-.2, -L + .7, -1.1), (.9, 1.0, .75)), .3)
        return d + .04 * noise(p, 1.9, 4)
    return f, (-4.6, -L - 2.4, -3.2), (4.0, 4.2, 3.0)
def forearm(L):
    def f(p):
        d = path(p, [(-1.0, 1.0, -.5), (-1.35, -L * .45, -.4), (-1.35, -L, 0)], [1.0, .72, .55], .8)     # ulna
        d = smin(d, ell(p, (-1.0, 1.5, -.8), (1.0, 1.7, 1.0)), .5)
        d = smax(d, -ell(p, (-1.0, 1.2, .9), (1.4, .95, .95)), .3)
        r = path(p, [(1.1, 0, .2), (1.0, -2.6, .2), (1.75, -L * .5, .2), (1.0, -L, .2)], [.62, .55, .68, .95], .6)
        r = smin(r, box(p, (1.1, .5, .2), (1.05, .4, 1.05), .35), .3)
        r = smin(r, ell(p, (.95, -L - .3, .2), (1.5, 1.0, .95)), .5)
        return np.minimum(d, r) + .035 * noise(p, 2.2, 5)
    return f, (-3.4, -L - 2.0, -2.6), (3.2, 4.0, 2.2)
def digit(l, r):
    """A finger or toe bone, base at 0, tip at -y."""
    def f(p):
        d = path(p, [(0, -r, 0), (0, -l * .5, .06), (0, -l + r, 0)], [r * .82, r * .56, r * .7], .3)
        d = smin(d, ell(p, (0, -r * .9, 0), (r * 1.15, r * .95, r * 1.05)), .25)
        return smin(d, ell(p, (0, -l + r * .8, 0), (r * 1.02, r * .85, r * .95)), .2)
    return f, (-r * 1.7, -l - .3, -r * 1.7), (r * 1.7, .3, r * 1.7)
def vertebra(w, h, sp, tr):
    def f(p):
        R = w * (1 - .10 * np.clip(1 - (p[..., 1] / (h * .5)) ** 2, 0, 1))
        rad = np.sqrt((p[..., 0]) ** 2 + ((p[..., 2] - .2) * 1.25) ** 2) - R
        d = smax(rad, np.abs(p[..., 1]) - h * .5, .3)
        X = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
        d = smin(d, path(X, [(w * .62, .1, -w * .6), (w * .75, .05, -w * 1.15), (0, -.1, -w * 1.8)], [.42, .42, .5], .3), .25)
        d = smin(d, cap(X, (w * .75, .05, -w * 1.15), (w * .75 + tr, .25, -w * 1.45), .42, .38), .3)
        d = smin(d, cap(X, (w * .7, -h * .7, -w * 1.2), (w * .7, h * .7, -w * 1.2), .42), .3)
        z = (p - A(0, 0, -w * 1.8)); q = np.stack([z[..., 0] * 1.7, z[..., 1], z[..., 2]], -1)
        d = smin(d, cap(q, (0, 0, 0), (0, -sp * .75, -sp * .55), .55, .42) * .75, .3)
        return d + .035 * noise(p, 2.6, 6)
    b = w + tr + 1.2
    return f, (-b, -max(h, sp) - 1.3, -w * 1.8 - sp - 1.2), (b, h + 1.0, w + 1.0)
def pelvis(p0):
    p = p0.copy(); p[..., 0] = np.abs(p[..., 0])
    # the wings: a piece of a thin bowl
    q = (p - A(3.6, 5.8, 3.4)) @ rot(-8, 6, 0)
    d = smax(np.abs(ell(q, (0, 0, 0), (9.6, 9.4, 9.0))) - .52, ell(p, (9.4, 6.8, -1.2), (6.4, 7.0, 7.6)), .3)
    rim = path(p, [(5.0, 8.2, -5.0), (8.6, 12.2, -3.2), (12.0, 11.9, .8), (12.6, 9.0, 5.0)], [.95, .72, .72, .85], .6)
    d = smin(d, rim, .7)
    d = smin(d, path(p, [(12.4, 8.8, 4.9), (10.6, 4.8, 4.0), (8.6, .4, 2.2)], [.75, .85, 1.7], .8), 1.0)
    d = smin(d, path(p, [(4.6, 6.6, -4.8), (6.6, 2.8, -1.4), (8.2, .0, 1.0)], [1.4, 1.25, 1.9], .8), 1.0)
    d = smin(d, ell(p, (8.9, -.6, 1.4), (3.0, 3.2, 3.2)), .8)
    d = smax(d, -ell(p, (11.0, -1.2, 2.1), (2.5, 2.5, 2.5)), .25)          # socket
    d = smin(d, path(p, [(8.0, .4, 3.8), (4.4, .3, 6.4), (1.1, -.9, 7.0)], [1.0, .8, 1.15], .5), .7)
    d = smin(d, path(p, [(1.0, -1.6, 6.8), (3.4, -5.0, 4.4), (6.0, -7.0, 1.4)], [.95, .72, 1.35], .5), .5)
    d = smin(d, path(p, [(6.2, -6.8, 1.0), (7.6, -4.0, -.4), (8.2, -1.0, -.2)], [1.5, 1.2, 1.5], .5), .7)
    # sacrum
    t = np.clip((7.6 - p0[..., 1]) / 11., 0, 1); c = -4.6 - 3.0 * np.sin(t * 2.5); wd = 5.2 * (1 - t) ** .75 + .6
    s = smax(smax(np.sqrt((p0[..., 2] - c) ** 2 + .02) - (1.5 - .8 * t), p[..., 0] - wd, .7), np.abs(p0[..., 1] - 2.1) - 5.6, .4)
    for i in range(4): s = smax(s, -ell(p, (1.9 - .25 * i, 5.4 - i * 2.2, -4.2 - 3 * math.sin((2.2 + 2.2 * i) / 11 * 2.5) + 1.4), (.55, .42, 1.0)), .2)
    d = smin(d, s, .3)
    return d + .06 * noise(p0, 1.4, 8)
def scapula(p):
    c = np.abs(p[..., 2] + .012 * (p[..., 0] ** 2 + p[..., 1] ** 2)) - .40
    e = np.maximum(np.maximum(p[..., 0] * .22 + p[..., 1] - 5.0, -p[..., 0] - 4.8), p[..., 0] * .80 - p[..., 1] * .42 - 5.0)
    d = smax(c, e, .3)
    d = smin(d, path(p, [(-4.6, 4.8, -.4), (-4.6, -9.5, -.9), (4.2, -.6, .1)], [.5, .55, .8], .4), .5)
    d = smin(d, path(p, [(-4.2, 2.2, -.9), (2.0, 4.4, -2.4), (6.6, 6.4, -1.2)], [.4, .6, .75], .4), .4)
    d = smin(d, ell(p, (5.0, 2.8, .4), (1.3, 2.0, 1.4)), .6)
    d = smin(d, path(p, [(4.4, 4.4, .6), (4.8, 5.4, 2.4), (6.4, 4.6, 3.6)], [.7, .6, .5], .3), .4)
    return d + .04 * noise(p, 1.9, 9)
def sternum(p):
    d = box(p, (0, 0, 0), (1.55, 4.8, .5), .45)
    d = smin(d, box(p, (0, 6.6, -.15), (2.9, 1.9, .55), .5), .6)
    d = smin(d, cap(p, (0, -4.8, 0), (0, -7.0, .2), .55, .3), .5)
    return d + .10 * np.cos(p[..., 1] * 2.2) * (np.abs(p[..., 0]) > 1.1) + .05 * noise(p, 2, 1)
def clav(p): return path(p, [(0, 0, 0), (4.2, .3, 1.2), (9.0, .9, .2), (14.0, 1.2, -1.7)], [1.05, .62, .60, .85], .7) + .03 * noise(p, 2, 2)

def look(d, up):
    """Rotation taking -y to direction d with +z towards up."""
    y = -np.array(d, float); y /= np.linalg.norm(y); z = np.array(up, float); z -= y * (z @ y); z /= np.linalg.norm(z)
    return np.stack([np.cross(y, z), y, z], 1)
def bone(maker, a, b, up, h, trim=0.0, mirror=False, seed=0):
    a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a) * 100
    f, lo, hi = maker(L - trim)
    if mirror:
        g = f; f = lambda p: g(p * A(-1, 1, 1)); lo, hi = (-hi[0], lo[1], lo[2]), (-lo[0], hi[1], hi[2])
    sculpt(f, lo, hi, h, look(b - a, up), a, seed)
def digits(pts, r, up, h=.13):
    for i in range(len(pts) - 1):
        a, b = np.array(pts[i], float), np.array(pts[i + 1], float)
        f, lo, hi = digit(np.linalg.norm(b - a) * 100, r * (1 - .13 * i))
        sculpt(f, lo, hi, h, look(b - a, up), a, i)
def tube(pts, wide, thick, seed, cart=0.0):
    """A rib: a flat strap along a curve; past `cart` it is the dried brown gristle."""
    pts = np.array(pts, float); n = len(pts); K = 10
    T = np.gradient(pts, axis=0); T /= ln(T)[:, None]; P, N = [], []
    cen = pts.mean(0) * [0, 0, 0] + [0, 0, .035]
    for i in range(n):
        out = pts[i] - cen; out[1] = 0; out -= T[i] * (out @ T[i]); out /= max(np.linalg.norm(out), 1e-6); up = np.cross(T[i], out)
        e = .55 if i in (0, n - 1) else 1.0; sw = 1 + .10 * math.sin(i * 1.7 + seed)
        for k in range(K):
            a = 2 * math.pi * k / K; c, s = math.cos(a), math.sin(a)
            P.append(pts[i] + (out * c * thick + up * s * wide * sw) * e); m = out * c / thick + up * s / wide; N.append(m / np.linalg.norm(m))
    P.append(pts[0]); N.append(-T[0]); P.append(pts[-1]); N.append(T[-1])
    F = []
    for i in range(n - 1):
        for k in range(K):
            a, b, c, d = i * K + k, i * K + (k + 1) % K, (i + 1) * K + (k + 1) % K, (i + 1) * K + k
            F += [(a, b, c), (a, c, d)]
    for k in range(K): F += [(n * K, (k + 1) % K, k), (n * K + 1, (n - 1) * K + k, (n - 1) * K + (k + 1) % K)]
    P, N, F = np.array(P), np.array(N), np.array(F)
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    bad = (np.cross(b - a, c - a) * N[F].sum(1)).sum(-1) < 0; F[bad] = F[bad][:, ::-1]
    inn = np.clip(-(N * (P - cen) * [1, 0, 1]).sum(-1) / .10, 0, 1)
    C = colour(P * 100, 1 - .45 * inn, seed)
    if cart:
        g = np.append(np.repeat(np.linspace(0, 1, n) > cart, K), [False, True]); C[g] = C[g] * A(.5, .38, .3)
    add(P, N, C, F, s=1.0)

def spline(pts, n):
    pts = np.array(pts, float); t = np.linspace(0, len(pts) - 1, n); q = np.vstack([2 * pts[0] - pts[1], pts, 2 * pts[-1] - pts[-2]]); o = []
    for u in t:
        i = min(int(u), len(pts) - 2); f = u - i; a, b, c, d = q[i:i + 4]
        o.append(.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.array(o)

def figure():
    # sat down against the back wall, knees fallen outwards, chin on the chest
    sculpt(pelvis, (-14.6, -9.6, -10.6), (14.6, 14.6, 9.6), .30, rot(-14), (0, .088, .022), 1)
    sp = spline([(0, .165, -.024), (.002, .26, -.030), (.006, .37, -.036), (.014, .49, -.024), (.022, .575, .004), (.028, .640, .034)], 23)
    tan = np.gradient(sp, axis=0); Tv = []
    for i in range(23):
        k = i / 22; up = tan[i] / np.linalg.norm(tan[i])
        if i < 5: w, h, s, tr = 2.35, 2.75, 1.7, 1.7
        elif i < 17: w, h, s, tr = 1.95 - .05 * (i - 5), 2.15, 2.0, 1.5
        else: w, h, s, tr = 1.2, 1.55, 1.0, .5
        f, lo, hi = vertebra(w, h * .93, s, tr)
        R = look(-up, (0, 0, 1)); Tv.append((sp[i], R))
        sculpt(f, lo, hi, .20, R @ rot(0, rng.uniform(-3, 3), rng.uniform(-2, 2)), sp[i], i)
    st = np.array((.012, .425, .105)); SR = rot(20, 2, 2)
    sculpt(sternum, (-3.6, -8, -1.4), (3.6, 9.4, 1.4), .22, SR, st, 3)
    for i in range(12):
        v = sp[16 - i]; w = [.062, .088, .106, .118, .126, .131, .133, .133, .129, .121, .108, .092][i]
        dp = [.050, .066, .075, .080, .083, .084, .084, .082, .078, .070, .058, .048][i]
        end = [.93, .92, .90, .87, .84, .80, .76, .72, .68, .62, .50, .40][i]; drop = [.055, .078, .098, .118, .135, .145, .150, .145, .13, .10, .07, .045][i]
        for s in (-1, 1):
            if (s, i) in ((1, 7),): continue                         # this one lies on the floor
            pts = []
            sag = rng.uniform(-.006, .006)
            for u in np.linspace(0, 1, 18):
                a = u * end * math.pi
                pts.append((v[0] + s * (.014 + w * math.sin(a) ** .85 * (1 if u else 0)), v[1] + .006 - (drop + sag) * u ** 1.3, v[2] - .018 + dp * (1 - math.cos(a)) + (-.012 * math.sin(a * 2) if a < 1.57 else 0)))
            if i < 6:
                e = st + SR @ np.array((s * 1.7, 5.2 - i * 1.95, 0)) * .01
                a = np.array(pts[-1]); pts += [tuple(a + (e - a) * f + np.array((0, -.006, .004)) * math.sin(f * math.pi)) for f in (.35, .7, 1.0)]
            tube(pts, [.0050, .0062, .0066, .0068, .0070, .0070, .0070, .0068, .0066, .0062, .0056, .0048][i], .0034, i * 2 + s, .86 if i < 6 else 0)
    tube([(.33 + .13 * math.cos(a) * 1.0, .0075 + .004 * math.sin(a * 2), .10 + .075 * math.sin(a)) for a in np.linspace(.2, 2.9, 18)], .0034, .0066, 77)
    for s in (-1, 1):
        sh = np.array((s * .158, .560 - (.012 if s > 0 else 0), .012))
        M = np.diag([s, 1, 1])
        def mir(f): return (lambda p, f=f, s=s: f(p * A(s, 1, 1)))
        lo, hi = (-1.4, -1.4, -3.0), (15.4, 2.6, 2.4)
        if s < 0: lo, hi = (-hi[0], lo[1], lo[2]), (-lo[0], hi[1], hi[2])
        sculpt(mir(clav), lo, hi, .20, rot(0, 0, s * 4), (s * .028 + .014, .522, .068), 5)
        lo, hi = (-6.0, -11, -4.0), (8.2, 8.0, 5.0)
        if s < 0: lo, hi = (-hi[0], lo[1], lo[2]), (-lo[0], hi[1], hi[2])
        sculpt(mir(scapula), lo, hi, .26, rot(8, -s * 22, 0), (s * .105, .515, -.026), 6)
        el = np.array((s * .262, .292 - .01 * s, .020)); wr = np.array((s * .108, .198 + .012 * s, .128))
        if s > 0: el, wr = np.array((.286, .300, .004)), np.array((.232, .158, .160))     # this arm slid off, over the shin
        bone(humerus, sh, el, (0, .2, 1), .24, 0, s < 0, 7)
        bone(forearm, el + (wr - el) * .06, wr, (0, .55, .8), .21, 1.0, s < 0, 8)
        # the hand, folded over what it was holding
        d = np.array((-s * .92, -.32, .10)) if s < 0 else np.array((-.50, -.80, .02)); d /= np.linalg.norm(d); up = np.array((0, .9, .25)) if s < 0 else np.array((.3, .1, 1.0)); up -= d * (up @ d); up /= np.linalg.norm(up); wd = np.cross(d, up)
        for a, b, r in ((.4, -1.0, .85), (.5, 0.1, .9), (.4, 1.1, .8), (1.6, -1.3, .75), (1.7, -.3, .8), (1.6, .7, .75), (1.4, 1.6, .7)):
            c = wr + (d * a + wd * b * s) * .01
            sculpt(lambda p, r=r: ell(p, (0, 0, 0), (r, r * .85, r * .8)) + .08 * noise(p, 2.5, r * 9), (-1.3,) * 3, (1.3,) * 3, .16, look(d, up), c, 2)
        for j in range(4):
            o = (j - 1.5); b0 = wr + (d * 2.2 + wd * s * o * .85) * .01
            k = b0 + (d * (6.3 - .35 * j) + wd * s * o * .55 + up * .5) * .01
            f1 = k + (d * 3.0 + (np.array((0, -1.6 - .3 * j, 2.2)) if s < 0 else -up * .8) + wd * s * o * .1) * .01
            f2 = f1 + ((d * .9 + np.array((0, -2.0, .2))) if s < 0 else (d * 1.9 - up * .9)) * .01
            f3 = f2 + (np.array((s * .5, -1.4, -.9)) if s < 0 else (d * 1.2 - up * .8)) * .01
            digits([b0, k, f1, f2, f3], .62 - .04 * (j == 3), up)
        t0 = wr + (d * 1.8 + wd * s * -1.9) * .01; t1 = t0 + (d * 3.4 - wd * s * 1.8 + up * .6) * .01; t2 = t1 + (d * 2.7 - wd * s * .3) * .01
        digits([t0, t1, t2, t2 + (d * 2.0) * .01], .68, up)
        # legs
        hip = np.array((s * .098, .083, .040)); kn = np.array((s * .468, .168 + (.02 if s > 0 else 0), .082)); an = np.array((s * .108, .062, .150 if s > 0 else .092))
        ax = (kn - hip) / np.linalg.norm(kn - hip); fr = np.array((0, .75, .65))
        # the ball sits in the socket: the shaft starts a hand's breadth further out
        bone(femur, hip + ax * .035 + np.array((0, .028, 0)), kn, fr, .30, 2.0, s < 0, 9)
        pr = np.array((s * .55, .8, .15)); sculpt(patella, (-2.8, -2.9, -2), (2.8, 2.9, 2), .22, look((0, -1, .0), (s * .9, .45, .3)), kn - ax * .006 + np.array((0, .030, .016)), 4)
        kt = kn + np.array((-s * .004, -.040, .010))
        bone(tibia, kt, an, (s * .15, .8, .6), .26, 1.0, s < 0, 10)
        fd = np.array((-s * .97, -.10, .10 if s > 0 else -.02)); fd /= np.linalg.norm(fd); fu = np.array((0, .55, .83)); fu -= fd * (fu @ fd); fu /= np.linalg.norm(fu); fw = np.cross(fd, fu)
        def tarsus(p):
            q = box(p, (0, 3.2, -1.7), (1.35, 2.7, 1.6), 1.0); q = smin(q, ell(p, (0, 0, .2), (1.7, 2.3, 1.6)), .5)
            for x, y, r in ((-1.0, -2.6, 1.15), (.7, -2.5, 1.2), (-1.6, -4.4, .95), (-.3, -4.6, .9), (.9, -4.6, .95)): q = smin(q, ell(p, (x, y, -.2 - .15 * abs(x)), (r, r * 1.1, r)), .18)
            return q + .06 * noise(p, 2.2, 3)
        ft = an + np.array((0, -.022, 0))
        sculpt(tarsus, (-3.4, -6.4, -4.2), (3.0, 6.8, 2.6), .22, look(fd, fu), ft, 11)
        for j in range(5):
            o = j - 2; b0 = ft + (fd * 5.4 + fw * o * .85) * .01; k = b0 + (fd * (6.4 - .25 * abs(o)) + fw * o * .5 - fu * 1.2) * .01
            t = k + (fd * 2.6 + fu * .2) * .01; t2 = t + (fd * 1.5 - fu * .7) * .01
            digits([b0, k, t, t2], .72 if j == (0 if s > 0 else 4) else .55, fu, .15)
    # the head, bowed to the drawing in its lap, the jaw fallen open
    HR = rot(24, 9, 7); hp = np.array((.034, .712, .060))
    sculpt(skull, (-8.2, -8.2, -12.6), (8.2, 11.6, 10.6), .098, HR, hp, 21)
    def enamel(f, lo, hi, R, t):
        P, F = mesh(f, lo, hi, .12); N, C = finish(f, P, F, .12, 4); g = np.clip((np.abs(P[:, 1:2] - (lo[1] + hi[1]) / 2) / 1.0), 0, 1)
        add(P, N, (.35 * C + .65 * A(.80, .71, .50) * (.55 + .45 * C[:, :1] / .8)).clip(0, 1), F, R, t)
    enamel(teeth(-6.75, True, {(1, 3)}), (-3.7, -8.6, 2.2), (3.7, -5.4, 8.6), HR, hp)
    piv = A(0, -2.3, -1.5); J = rot(15, 0, 1.5); jt = hp + HR @ (piv - J @ piv) * .01
    sculpt(jaw, (-6.6, -12.2, -4.0), (6.6, -.8, 9.4), .11, HR @ J, jt, 22)
    enamel(teeth(-8.35, False, {(-1, 0), (1, 5)}), (-3.7, -9.7, 2.2), (3.7, -6.6, 8.6), HR @ J, jt)

def vest():
    """The 稽查 vest, gone slack on the ribs and hanging open: cloth in the same mesh, faded and stained."""
    nu, nv = 110, 64; P = np.zeros((nv, nu, 3)); keep = np.ones((nv, nu), bool); C = np.zeros((nv, nu, 3))
    for i in range(nv):
        v = i / (nv - 1); gap = math.radians(40 - 14 * v + 5 * math.sin(v * 9)); sh = max(0., (v - .72) / .28)
        for k in range(nu):
            u = k / (nu - 1); a = gap + (2 * math.pi - 2 * gap) * u          # 0 is straight ahead
            fold = (.010 * math.sin(a * 9 + 2.2 * math.sin(v * 3)) + .006 * math.sin(a * 17 + v * 5)) * (1.15 - .8 * v) + .003 * math.sin(v * 23 + a * 4)
            rx = (.158 + fold) * (1 - .52 * sh ** 1.4); rz = ((.112 if math.cos(a) > 0 else .080) + fold) * (1 - .30 * sh ** 1.6)
            x = rx * math.sin(a); z = .022 + rz * math.cos(a)
            y = .255 + .338 * v - .050 * sh * abs(math.sin(a)) ** 2 * 0 - .018 * (1 - v) * math.cos(a * 3 + 1) + .006 * math.sin(a * 5) * (1 - v)
            y += .012 * sh * abs(math.sin(a))
            P[i, k] = (x + .010 * v, y, max(z, -.066 + .004 * math.sin(a * 13)))
            hole = ((v - .73) / .20) ** 2 + ((abs(math.sin(a)) - 1) / .22) ** 2 < 1 and abs(math.cos(a)) < .62
            if v > .93: hole = False
            keep[i, k] = not hole
            c = np.array((.50, .58, .10)); strip = abs(v - .20) < .055 or abs(v - .42) < .055 or abs(abs(math.sin(a)) - .62) < .085 and v > .42
            if strip: c = np.array((.52, .53, .52))
            if k in (0, nu - 1) or i in (0, nv - 1): c = c * .55
            C[i, k] = c
    Q = P.reshape(-1, 3); gr = np.clip(noise(Q * 100, .33, 3) * .8 + noise(Q * 100, 1.1, 6) * .5 + .25 + .5 * (1 - (Q[:, 1:2] - .255) / .338)[:, 0] - .25, 0, 1)[:, None]
    C = C.reshape(-1, 3); C = C * (1 - .72 * gr) + np.array((.13, .09, .05)) * .72 * gr
    du = np.gradient(P, axis=1); dv = np.gradient(P, axis=0); N = np.cross(du, dv).reshape(-1, 3); N /= np.maximum(ln(N), 1e-9)[:, None]
    out = Q - np.array((.01, 0, .02)); out[:, 1] = 0
    if (N * out).sum() < 0: N = -N
    F = []
    for i in range(nv - 1):
        for k in range(nu - 1):
            if keep[i, k] and keep[i + 1, k] and keep[i, k + 1] and keep[i + 1, k + 1]:
                a, b, c, d = i * nu + k, i * nu + k + 1, (i + 1) * nu + k + 1, (i + 1) * nu + k; F += [(a, b, c), (a, c, d)]
    F = np.array(F); g = (np.cross(Q[F[:, 1]] - Q[F[:, 0]], Q[F[:, 2]] - Q[F[:, 0]]) * N[F[:, 0]]).sum(-1) < 0; F[g] = F[g][:, ::-1]
    add(Q, N, C, F, s=1.0); add(Q - N * .0022, -N, C * .6, F[:, ::-1], s=1.0)

def glb(out):
    """Several meshes, each under 65 536 vertices (16-bit indices): one block of 120 000 brought the
    renderer down. remains.glb.import keeps the engine's own simplifying off, it dents the skull."""
    groups, n = [[]], 0
    for p in PARTS:
        if n + len(p[0]) > 60000: groups.append([]); n = 0
        groups[-1].append(p); n += len(p[0])
    views, acc, meshes, blobs, off, tv, tf = [], [], [], [], 0, 0, 0
    for g in groups:
        for p in g:                                  # flat against the wall it leans on
            z = p[0][:, 2]; z[z < -.055] = -.055 + (z[z < -.055] + .055) * .15
        P = np.concatenate([p[0] for p in g]).astype("<f4"); N = np.concatenate([p[1] for p in g]).astype("<f4"); N /= np.maximum(ln(N), 1e-6)[:, None]
        C = np.concatenate([p[2] for p in g]); C = (np.c_[C, np.ones(len(C))] * 255).round().astype("u1")
        o = 0; F = []
        for p in g: F.append(p[3] + o); o += len(p[0])
        F = np.concatenate(F); F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])].astype("<u2")
        base = len(acc); tv += len(P); tf += len(F)
        for i, (arr, ct, ty) in enumerate(((P, 5126, "VEC3"), (N, 5126, "VEC3"), (C, 5121, "VEC4"), (F, 5123, "SCALAR"))):
            raw = arr.tobytes(); raw += b"\0" * (-len(raw) % 4)
            views.append({"buffer": 0, "byteOffset": off, "byteLength": len(raw), "target": 34963 if i == 3 else 34962}); off += len(raw); blobs.append(raw)
            e = {"bufferView": len(views) - 1, "componentType": ct, "count": F.size if i == 3 else len(P), "type": ty}
            if i == 0: e["min"] = P.min(0).tolist(); e["max"] = P.max(0).tolist()
            if i == 2: e["normalized"] = True
            acc.append(e)
        meshes.append({"primitives": [{"attributes": {"POSITION": base, "NORMAL": base + 1, "COLOR_0": base + 2}, "indices": base + 3, "material": 0}]})
    k = len(meshes)
    j = {"asset": {"version": "2.0", "generator": "tools/make_bones.py"}, "scene": 0, "scenes": [{"nodes": list(range(k))}], "nodes": [{"mesh": i, "name": "Remains%d" % i} for i in range(k)],
         "meshes": meshes, "materials": [{"name": "Bone", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .85}}], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": off}]}
    js = json.dumps(j).encode(); js += b" " * (-len(js) % 4); bn = b"".join(blobs)
    with open(out, "wb") as w: w.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(bn)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(bn), b"BIN\0") + bn)
    print(k, "meshes", tv, "vertices", tf, "triangles", off // 1024, "KB")

if __name__ == "__main__":
    figure(); vest(); os.makedirs(os.path.join(ROOT, "assets/bones"), exist_ok=True); glb(os.path.join(ROOT, "assets/bones/remains.glb"))
