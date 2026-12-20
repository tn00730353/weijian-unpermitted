#!/usr/bin/env python3
"""Real hanging laundry for the game, made with Blender's cloth simulation.

Each garment is cut from a real pattern outline (a T-shirt, a pair of trousers, a bath towel),
as a front and a back panel sewn together at the seams, then hung the way it is in the game:
  shirt_hanger_N    a T-shirt on a wire hanger (origin: the hanger's apex)
  trousers_bar_N    trousers folded over a hanger's bottom bar (origin: the bar's centre)
  towel_line_N      a towel folded over the roof line (origin: the line's centre)
  shirt_peg_N       a T-shirt pegged upside down by its hem (origin: the line's centre)
  trousers_peg_N    trousers pegged by the waistband (origin: the line's centre)
Gravity, the hanger or the line, and the seams make the folds; the result is exported as a GLB
(Blender X = along the line or bar, Z = up) with UVs in metres for the tiled fabric textures.

Needs the `bpy` module (pip install bpy) plus numpy and scipy:
    python tools/make_clothes.py            -> assets/clothes/*.glb
"""
import math
import os
import random
import sys

import bpy  # first: it makes bmesh and mathutils importable
import bmesh
import numpy as np
from scipy.spatial import Delaunay

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "clothes")
RES = 0.022      # mesh spacing of the cut panels, metres
FRAMES = 140


# ---------- pattern outlines (u across, v down from the top edge; metres; closed polygons) ----------

def tshirt_outline():
    # right half, from the neck round to the hem's centre; the left is the mirror
    right = [(0.0, 0.035), (0.05, 0.018), (0.085, 0.0), (0.23, 0.042), (0.335, 0.165),
             (0.27, 0.235), (0.245, 0.21), (0.25, 0.45), (0.255, 0.68), (0.0, 0.69)]
    left = [(-u, v) for (u, v) in reversed(right[1:-1])]
    return right + left


def trousers_outline():
    right = [(0.0, 0.0), (0.20, 0.0), (0.225, 0.18), (0.215, 0.55), (0.205, 0.97),
             (0.04, 0.97), (0.025, 0.55), (0.0, 0.29)]
    left = [(-u, v) for (u, v) in reversed(right[1:-1])]
    return right + left


def towel_outline(w, l):
    return [(-w / 2, 0.0), (w / 2, 0.0), (w / 2, l), (-w / 2, l)]


def tshirt_open(u, v):
    au = abs(u)
    if v < 0.045 and au < 0.095:
        return True                                  # neck opening
    if v > 0.675:
        return True                                  # hem
    # cuff: the edge from (0.335, 0.165) to (0.27, 0.235)
    a, b = np.array([0.335, 0.165]), np.array([0.27, 0.235])
    p = np.array([au, v])
    t = np.clip(np.dot(p - a, b - a) / np.dot(b - a, b - a), 0, 1)
    return np.linalg.norm(p - (a + t * (b - a))) < RES * 0.45


def tshirt_shoulder(u, v):
    au = abs(u)
    return 0.085 <= au <= 0.235 and abs(v - 0.3 * (au - 0.085)) < RES * 0.45


def trousers_open(u, v):
    return v < 0.004 or v > 0.966


# ---------- meshing ----------

def in_poly(pts, poly):
    poly = np.asarray(poly)
    x, y = pts[:, 0], pts[:, 1]
    inside = np.zeros(len(pts), bool)
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        hit = ((yi > y) != (yj > y)) & (x < (xj - xi) * (y - yi) / (yj - yi + 1e-12) + xi)
        inside ^= hit
        j = i
    return inside


def seg_dist(pts, poly):
    d = np.full(len(pts), 1e9)
    for i in range(len(poly)):
        a = np.asarray(poly[i]); b = np.asarray(poly[(i + 1) % len(poly)])
        ab = b - a
        t = np.clip(((pts - a) @ ab) / (ab @ ab), 0, 1)
        d = np.minimum(d, np.linalg.norm(pts - (a + t[:, None] * ab), axis=1))
    return d


def cut_panel(poly, rng):
    """Points on the outline every RES, a jittered grid inside, Delaunay triangles inside the outline."""
    edge = []
    for i in range(len(poly)):
        a = np.asarray(poly[i]); b = np.asarray(poly[(i + 1) % len(poly)])
        n = max(1, int(math.ceil(np.linalg.norm(b - a) / RES)))
        for k in range(n):
            edge.append(a + (b - a) * k / n)
    edge = np.array(edge)
    lo, hi = np.min(poly, 0), np.max(poly, 0)
    gx = np.arange(lo[0], hi[0] + RES, RES)
    gy = np.arange(lo[1], hi[1] + RES, RES * 0.866)
    inner = []
    for j, y in enumerate(gy):
        for x in gx:
            inner.append((x + (RES / 2 if j % 2 else 0) + rng.uniform(-0.1, 0.1) * RES, y + rng.uniform(-0.1, 0.1) * RES))
    inner = np.array(inner)
    keep = in_poly(inner, poly) & (seg_dist(inner, poly) > RES * 0.55)
    pts = np.vstack([edge, inner[keep]])
    tri = Delaunay(pts).simplices
    cen = pts[tri].mean(1)
    tri = tri[in_poly(cen, poly)]
    # drop slivers along concave notches (between trouser legs)
    good = []
    for t in tri:
        p = pts[t]
        m = (p[0] + p[1] + p[2]) / 3
        # edge midpoints pulled a little toward the middle: a midpoint ON the outline is not
        # "outside", only one across a notch (between the trouser legs) is
        mids = [m + 0.9 * ((p[0] + p[1]) / 2 - m), m + 0.9 * ((p[1] + p[2]) / 2 - m), m + 0.9 * ((p[2] + p[0]) / 2 - m)]
        if in_poly(np.array([m] + mids), poly).all():
            good.append(t)
    good = np.array(good)
    # Delaunay does not keep one winding: turn every triangle counter-clockwise, so the panel's
    # normals agree (a mixed winding shades as a saw-tooth edge)
    p = pts[good]
    area = (p[:, 1, 0] - p[:, 0, 0]) * (p[:, 2, 1] - p[:, 0, 1]) - (p[:, 2, 0] - p[:, 0, 0]) * (p[:, 1, 1] - p[:, 0, 1])
    flip = area < 0
    good[flip] = good[flip][:, [0, 2, 1]]
    # points no kept triangle uses would be loose particles falling away: drop them, renumber
    used = np.zeros(len(pts), bool)
    used[good.ravel()] = True
    remap = np.cumsum(used) - 1
    return pts[used], remap[good], int(used[:len(edge)].sum())


def build_garment(name, poly, place, layers, open_fn=None, pin_fn=None, rng=None):
    """place(u, v, layer) -> (x, y, z) start position. Two layers are sewn along every outline
    point open_fn() does not call open; pin_fn(u, v) marks the vertices held by the hanger or peg."""
    pts, tris, n_edge = cut_panel(poly, rng)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    vs = []
    for L in range(layers):
        row = []
        for (u, v) in pts:
            row.append(bm.verts.new(place(u, v, L)))
        vs.append(row)
    bm.verts.ensure_lookup_table()
    for L in range(layers):
        for t in tris:
            idx = list(t) if L == 0 else list(reversed(t))
            try:
                f = bm.faces.new([vs[L][i] for i in idx])
            except ValueError:
                continue
            for loop, i in zip(f.loops, idx):
                u, v = pts[i]
                loop[uv_layer].uv = (u + (0.5 if L else 0.0), -v)
    sewn = 0
    if layers == 2:
        for i in range(n_edge):
            u, v = pts[i]
            if open_fn is not None and open_fn(u, v):
                continue
            bm.edges.new((vs[0][i], vs[1][i]))
            sewn += 1
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    g = ob.vertex_groups.new(name="pin")
    if pin_fn is not None:
        for L in range(layers):
            ids = [L * len(pts) + i for i, (u, v) in enumerate(pts) if pin_fn(u, v, L)]
            g.add(ids, 1.0, "REPLACE")
    return ob, sewn


def cloth(ob, fabric):
    m = ob.modifiers.new("Cloth", "CLOTH")
    s = m.settings
    s.quality = 12
    s.mass = fabric["mass"]   # per vertex, as Blender takes it
    s.air_damping = 1.0
    s.tension_stiffness = s.compression_stiffness = fabric["stretch"]
    s.shear_stiffness = fabric["stretch"] * 0.5
    s.bending_stiffness = fabric["bend"]
    s.tension_damping = s.compression_damping = 5.0
    s.bending_damping = 0.5
    s.vertex_group_mass = "pin"
    s.use_sewing_springs = True
    s.sewing_force_max = 6.0
    s.shrink_min = 0.0
    c = m.collision_settings
    c.collision_quality = 4
    c.distance_min = 0.004
    c.use_self_collision = True
    c.self_distance_min = 0.003
    c.self_friction = 8.0
    m.point_cache.frame_start = 1
    m.point_cache.frame_end = FRAMES
    return m


def collider(ob, friction=20.0):
    m = ob.modifiers.new("Collision", "COLLISION")
    ob.collision.cloth_friction = friction
    ob.collision.thickness_outer = 0.003
    return m


def rod(name, a, b, r):
    a, b = np.asarray(a, float), np.asarray(b, float)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=r, depth=float(np.linalg.norm(b - a)), location=tuple((a + b) / 2))
    ob = bpy.context.active_object
    ob.name = name
    d = (b - a) / np.linalg.norm(b - a)
    ob.rotation_mode = "QUATERNION"
    from mathutils import Vector
    ob.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector(tuple(d)))
    collider(ob)
    return ob


def settle_and_export(ob, path, scene):
    for f in range(1, FRAMES + 1):
        scene.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    out = bpy.data.objects.new(ob.name + "_done", me)
    bpy.context.collection.objects.link(out)
    # drop the sewing threads, smooth it once, shade smooth
    bm = bmesh.new()
    bm.from_mesh(me)
    loose = [e for e in bm.edges if not e.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="EDGES")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    sub = out.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    bpy.ops.object.select_all(action="DESELECT")
    out.select_set(True)
    bpy.context.view_layer.objects.active = out
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
                              export_normals=True, export_texcoords=True, export_materials="NONE",
                              export_yup=True)
    verts = len(out.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices) if False else len(me.vertices)
    zs = [v.co.z for v in me.vertices]
    print("  %s: %d verts, hangs %.2f m" % (os.path.basename(path), verts, max(zs) - min(zs)))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, FRAMES
    sc.render.fps = 30
    return sc


JERSEY = {"mass": 0.15, "stretch": 15.0, "bend": 0.08}
DENIM = {"mass": 0.45, "stretch": 40.0, "bend": 1.5}
TERRY = {"mass": 0.35, "stretch": 20.0, "bend": 0.4}


def shirt_on_hanger(i):
    sc = reset()
    seed = (1, 3)[i]   # the two takes that hang straight (others twist the panels round the wire)
    rng = random.Random(100 + seed)
    np.random.seed(100 + seed)
    # hanger: apex at the origin, arms to (+-0.20, -0.06), the bottom bar between their ends
    arm = 0.06 / 0.20
    rod("armL", (0, 0, 0), (-0.20, 0, -0.06), 0.0035)
    rod("armR", (0, 0, 0), (0.20, 0, -0.06), 0.0035)
    rod("bar", (-0.20, 0, -0.06), (0.20, 0, -0.06), 0.0035)
    lean = rng.uniform(-0.02, 0.02)
    gap = 0.012

    def place(u, v, L):
        au = abs(u)
        top = -0.027 + 0.008                       # the neck point sits on the wire
        # the shoulder line follows the hanger arm's slope; below it the body falls straight
        z = top - v - (0.0 if au < 0.085 else 0.0)
        y = (gap if L == 0 else -gap) * (1.0 if v > 0.02 else 0.6)
        return (u + lean * max(0.0, v - 0.1), y + rng.uniform(-0.001, 0.001), z)

    poly = tshirt_outline()
    ob, sewn = build_garment("shirt", poly, place, 2,
                             open_fn=lambda u, v: tshirt_open(u, v) or tshirt_shoulder(u, v),
                             pin_fn=lambda u, v, L: abs(u) < 0.16 and v < 0.3 * max(0.0, abs(u) - 0.085) + RES * 0.6,
                             rng=rng)
    cloth(ob, JERSEY)
    settle_and_export(ob, os.path.join(OUT, "shirt_hanger_%d.glb" % i), sc)


def trousers_over_bar(i):
    sc = reset()
    rng = random.Random(200 + i)
    rod("bar", (-0.25, 0, 0), (0.25, 0, 0), 0.0035)
    fold = 0.48 + rng.uniform(-0.05, 0.05)        # where the legs cross the bar
    gap = 0.010

    def place(u, v, L):
        return (u * 0.92, v - fold, 0.0035 + 0.004 + (gap if L == 0 else 0.0))

    ob, sewn = build_garment("trousers", trousers_outline(), place, 2, open_fn=trousers_open,
                             pin_fn=lambda u, v, L: abs(v - fold) < RES * 0.7 and abs(u) < 0.2, rng=rng)
    cloth(ob, DENIM)
    settle_and_export(ob, os.path.join(OUT, "trousers_bar_%d.glb" % i), sc)


def towel_over_line(i):
    sc = reset()
    rng = random.Random(300 + i)
    rod("line", (-0.6, 0, 0), (0.6, 0, 0), 0.006)
    w, l = rng.choice([(0.40, 0.80), (0.34, 0.70), (0.50, 0.90)])
    fold = l * rng.uniform(0.40, 0.48)

    def place(u, v, L):
        return (u, v - fold, 0.006 + 0.005)

    ob, _ = build_garment("towel", towel_outline(w, l), place, 1,
                          pin_fn=lambda u, v, L: abs(v - fold) < RES * 0.7, rng=rng)
    cloth(ob, TERRY)
    settle_and_export(ob, os.path.join(OUT, "towel_line_%d.glb" % i), sc)


def shirt_pegged(i):
    sc = reset()
    rng = random.Random(400 + i)
    rod("line", (-0.6, 0, 0), (0.6, 0, 0), 0.006)
    # upside down: the hem is pegged to the line, the body and sleeves fall from it
    gap = 0.010

    def place(u, v, L):
        hv = 0.69 - v                             # distance from the hem
        return (u, 0.012 + hv, 0.004 + (gap if L == 0 else 0.0))

    pegs = [-0.15, 0.15] if rng.random() < 0.6 else [-0.2, 0.0, 0.2]
    ob, _ = build_garment("shirt", tshirt_outline(), place, 2, open_fn=tshirt_open,
                          pin_fn=lambda u, v, L: v > 0.69 - RES * 0.8 and min(abs(u - p) for p in pegs) < 0.025,
                          rng=rng)
    cloth(ob, JERSEY)
    settle_and_export(ob, os.path.join(OUT, "shirt_peg_%d.glb" % i), sc)


def trousers_pegged(i):
    sc = reset()
    rng = random.Random(500 + i)
    rod("line", (-0.6, 0, 0), (0.6, 0, 0), 0.006)
    gap = 0.010

    def place(u, v, L):
        return (u, 0.012 + v, 0.004 + (gap if L == 0 else 0.0))

    ob, _ = build_garment("trousers", trousers_outline(), place, 2, open_fn=trousers_open,
                          pin_fn=lambda u, v, L: v < RES * 0.8 and min(abs(u - p) for p in (-0.17, 0.17)) < 0.03,
                          rng=rng)
    cloth(ob, DENIM)
    settle_and_export(ob, os.path.join(OUT, "trousers_peg_%d.glb" % i), sc)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    jobs = [("shirt_hanger", shirt_on_hanger, 2), ("trousers_bar", trousers_over_bar, 2),
            ("towel_line", towel_over_line, 2), ("shirt_peg", shirt_pegged, 2), ("trousers_peg", trousers_pegged, 2)]
    for key, fn, n in jobs:
        if only and only != key:
            continue
        for i in range(n):
            print(key, i, flush=True)
            fn(i)
