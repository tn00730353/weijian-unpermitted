#!/usr/bin/env python3
"""Soft furnishings for the game, made with Blender's cloth simulation (see make_clothes.py).

  quilt_N      a cotton-filled 棉被 lying over a bed, the top end turned back (lining showing);
               the last one over a mattress on the floor
  sheet_N      the bed sheet, creased, hanging a hand's breadth over the mattress
  pillow_N     a stuffed pillow with a dent where a head was; the last a square seat cushion
  sofa_0       a three-seat sofa: loose covers over a stuffed frame, seat cushions sat hollow

Beds: origin on the mattress top's centre, Blender X along the bed (head at -X), Y toward the wall,
Z up. Sofa: origin on the floor at its centre, X along it, the front facing -Y. UVs are in metres.
Vertex colours carry wear and the dark of the creases. Needs bpy, numpy, scipy:
    python tools/make_bedding.py [quilt|sheet|pillow|sofa [from]]      -> assets/bedding/*.glb
"""
import math
import os
import random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_clothes as mc

OUT = os.path.join(mc.ROOT, "assets", "bedding")
HX, HY = 0.905, 0.435        # half the mattress


def box(name, c, h, bevel=0.0, collide=True, friction=80.0):
    bpy.ops.mesh.primitive_cube_add(size=2.0, location=c)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = h
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        m = ob.modifiers.new("b", "BEVEL")
        m.width = bevel
        m.segments = 5
        bpy.ops.object.modifier_apply(modifier="b")
    if collide:
        mc.collider(ob, friction)
    return ob


def bed(floor=False, over=0.0):
    box("mattress", (0, 0, -0.075 + over), (HX, HY + over, 0.075), 0.045)
    if floor:
        box("ground", (0, 0, -0.26), (2.0, 2.0, 0.1))
        return
    box("rail", (0, -0.455, -0.2), (0.9, 0.02, 0.07), 0.01)
    box("wall", (0, 0.50, 0.1), (1.4, 0.02, 0.6))
    box("foot", (0.945, 0, -0.1), (0.02, 0.45, 0.17), 0.01)


def panel(name, w, l, res, place, layers, rng):
    """A rectangle w (Y) by l (X). Two layers share the rim: a closed bag. place(u, v, L) -> xyz."""
    mc.RES = res
    pts, tris, n = mc.cut_panel([(-l / 2, -w / 2), (l / 2, -w / 2), (l / 2, w / 2), (-l / 2, w / 2)], rng)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rim = [min(l / 2 - abs(p[0]), w / 2 - abs(p[1])) < 1e-4 for p in pts]
    rows = [[bm.verts.new(place(u, v, 0)) for u, v in pts]]
    if layers == 2:
        rows.append([rows[0][i] if rim[i] else bm.verts.new(place(p[0], p[1], 1)) for i, p in enumerate(pts)])
    for L in range(layers):
        for t in tris:
            if layers == 2 and all(rim[i] for i in t):
                continue                   # a corner snipped off: the two layers meet on its long side
            idx = list(t) if L == 0 else list(reversed(t))
            f = bm.faces.new([rows[L][i] for i in idx])
            f.material_index = L
            for loop, i in zip(f.loops, idx):
                loop[uv].uv = (pts[i][0], pts[i][1])
    return finish(name, bm, layers)


def finish(name, bm, mats):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.vertex_groups.new(name="pin")
    for k in range(mats):
        me.materials.append(bpy.data.materials.new("part%d" % k))
    return ob


def cloth(ob, mass, stretch, bend, pressure=0.0, grow=0.0, self_d=0.006, frames=90, gravity=1.0, selfc=True):
    m = mc.cloth(ob, {"mass": mass, "stretch": stretch, "bend": bend})
    s = m.settings
    s.quality = 8
    s.use_sewing_springs = False
    s.shrink_min = -grow
    s.air_damping = 2.0
    s.effector_weights.gravity = gravity
    if pressure:
        s.use_pressure = True
        s.uniform_pressure_force = pressure
    c = m.collision_settings
    c.use_self_collision = selfc
    c.self_distance_min = self_d
    c.distance_min = 0.005
    m.point_cache.frame_end = frames
    return m


def run(sc, frames):
    sc.frame_end = frames
    for f in range(1, frames + 1):
        sc.frame_set(f)


def baked(ob):
    """The settled mesh as a plain object."""
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = bpy.data.meshes.new_from_object(ev)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    out = bpy.data.objects.new(ob.name + "_done", me)
    bpy.context.collection.objects.link(out)
    return out


def colour(ob, wear=None, deep=0.55):
    """Dark in the creases (how far a vertex lies under its neighbours' plane), lighter where worn."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    k = np.zeros(len(bm.verts))
    for v in bm.verts:
        nb = [e.other_vert(v).co for e in v.link_edges]
        if nb:
            mid = sum(nb[1:], nb[0].copy()) / len(nb)
            ln = sum((n - v.co).length for n in nb) / len(nb)
            k[v.index] = (mid - v.co).dot(v.normal) / max(ln, 1e-5)
    for _ in range(3):
        k2 = k.copy()
        for v in bm.verts:
            nb = [k[e.other_vert(v).index] for e in v.link_edges]
            if nb:
                k2[v.index] = 0.5 * k[v.index] + 0.5 * sum(nb) / len(nb)
        k = k2
    cl = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(bm.verts):
        c = 1.0 - min(deep, max(0.0, k[i]) * 2.6)
        w = wear(v.co, k[i]) if wear else 0.0
        cl.data[i].color = (c, c, c, 1.0 - w)
    me.color_attributes.render_color_index = 0
    me.color_attributes.active_color_index = 0
    bm.free()


def export(obs, path, sub=1):
    bpy.ops.object.select_all(action="DESELECT")
    n = 0
    for ob in obs:
        for p in ob.data.polygons:
            p.use_smooth = True
        if sub:
            m = ob.modifiers.new("Sub", "SUBSURF")
            m.levels = m.render_levels = sub
        ob.select_set(True)
        n += len(ob.data.polygons) * (4 if sub else 1)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
                              export_normals=True, export_texcoords=True, export_materials="PLACEHOLDER",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_yup=True)
    lo = np.min([np.min([v.co[:] for v in ob.data.vertices], 0) for ob in obs], 0)
    hi = np.max([np.max([v.co[:] for v in ob.data.vertices], 0) for ob in obs], 0)
    print("  %s: %d faces, %s .. %s, %d KB" % (os.path.basename(path), n, lo.round(2), hi.round(2), os.path.getsize(path) // 1024), flush=True)


def quilt(i):
    sc = mc.reset()
    rng = random.Random(40 + i)
    bed(i == 3, 0.012)       # room for the sheet under it
    w, l = 1.36, 1.62
    back = (0.34, 0.5, 0.22, 0.62)[i]          # how much of the top end is turned back
    skew = (0.03, 0.16, -0.08, 0.25)[i]
    x1 = 0.90                              # the foot end, against the footboard
    shift = -0.17
    ph = rng.random() * 6.28
    wave = (0.010, 0.022, 0.014, 0.024)[i]

    def place(u, v, L):
        t = u + l / 2                      # from the top end
        r = 0.045
        h = 0.055 + (0.012 if L == 0 else 0.0)
        th = 0.012 if L == 0 else 0.0
        edge = back + skew * v
        z = h
        if t < edge - math.pi * r / 2:     # the part lying turned over
            d = edge - t
            x = edge + (d - math.pi * r)
            z = 0.055 + 2 * r + (0.012 - th)
        elif t < edge + math.pi * r / 2:
            a = (edge + math.pi * r / 2 - t) / r
            x = edge + math.pi * r / 2 - (r - th + 0.006) * math.sin(a) - math.pi * r / 2
            z = 0.055 + r - (r - th) * math.cos(a)
        else:
            x = t - math.pi * r / 2
            x = max(x, edge)
        z += wave * (1 + math.sin(u * 11 + v * 5 + ph)) + wave * math.sin(v * 13 - u * 4 + ph)
        return (x1 - l + math.pi * r / 2 + x, v + shift + 0.02 * math.sin(u * 6 + ph), z + 0.01)

    ob = panel("quilt", w, l, 0.042, place, 2, rng)
    # held where it lies flat on the middle of the bed, on its under side
    ob.vertex_groups["pin"].add([v.index for v in ob.data.vertices if v.co.z < 0.075 and v.co.x > 0.3 and abs(v.co.y) < 0.05], 1.0, "REPLACE")
    cloth(ob, 0.35, 14.0, 1.2, pressure=0.55, grow=0.03, self_d=0.012, frames=110)
    run(sc, 110)
    d = baked(ob)
    colour(d)
    export([d], os.path.join(OUT, "quilt_%d.glb" % i))


def sheet(i):
    sc = mc.reset()
    rng = random.Random(60 + i)
    bed()
    w, l = 0.99, 1.80
    ph = rng.random() * 6.28

    def place(u, v, L):
        # let down with a little too much cloth in the middle: it lies in creases
        k = 0.006
        return (u * 0.985, v * 0.975 - 0.035, 0.012 + k * (1 + math.sin(u * 17 + v * 9 + ph)) + k * (1 + math.sin(v * 15 - u * 8 + ph)))

    ob = panel("sheet", w, l, 0.036, place, 1, rng)
    # tucked in along the wall and at both ends
    ob.vertex_groups["pin"].add([v.index for v in ob.data.vertices if v.co.y > 0.39 or (abs(v.co.x) > 0.87 and v.co.y > -0.38)], 1.0, "REPLACE")
    cloth(ob, 0.12, 15.0, 0.05, grow=0.01, frames=80, selfc=False)
    run(sc, 80)
    d = baked(ob)
    colour(d, deep=0.4)
    export([d], os.path.join(OUT, "sheet_%d.glb" % i))


def pillow(i):
    sc = mc.reset()
    rng = random.Random(80 + i)
    box("top", (0, 0, -0.05), (0.8, 0.8, 0.05))
    pw, pl = (0.45, 0.45) if i == 2 else (0.64, 0.43)
    head = (rng.uniform(-0.02, 0.04), rng.uniform(-0.08, 0.08))

    def place(u, v, L):
        e = max(abs(u) / (pl / 2 - 0.015), abs(v) / (pw / 2 - 0.01))
        t = 0.055 * math.sqrt(max(0.0, 1 - e ** 3))
        return (u, v, 0.06 + (t if L == 0 else -t))

    ob = panel("pillow", pw, pl, 0.022, place, 2, rng)
    cloth(ob, 0.10, 12.0, 0.15, pressure=1.6, grow=0.02, frames=70, self_d=0.004)
    run(sc, 70)
    d = baked(ob)
    zt = max(v.co.z for v in d.data.vertices)
    for v in d.data.vertices:
        q = ((v.co.x - head[0]) / 0.10) ** 2 + ((v.co.y - head[1]) / 0.13) ** 2
        up = max(0.0, v.co.z / zt)
        v.co.z -= 0.036 * up * math.exp(-q)
        v.co.z += 0.003 * up * math.sin(8 * math.atan2(v.co.y - head[1], v.co.x - head[0])) * math.exp(-(math.sqrt(q) - 1.3) ** 2 * 3)
    colour(d)
    export([d], os.path.join(OUT, "pillow_%d.glb" % i))


def stuffed(name, c, h, res, rng, core=0.02, hollow=0.0, grow=0.035, pin=None, bevel=0.05):
    """A stuffed block with a loose cover: a fine box of cloth, a little too big, round a solid core."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    n = [max(3, int(round(2 * a / res))) for a in h]
    seen = {}

    def vert(p):
        q = np.array(p)
        # rounded box
        inner = np.clip(q, -(np.array(h) - bevel), np.array(h) - bevel)
        d = q - inner
        ln = np.linalg.norm(d)
        if ln > 1e-9:
            q = inner + d / ln * min(ln, bevel)
        key = tuple(np.round(p, 5))
        if key not in seen:
            if hollow and p[2] > 0:
                q[2] -= hollow * math.exp(-((q[0] / (h[0] * 0.62)) ** 2 + ((q[1] + 0.03) / (h[1] * 0.62)) ** 2))
            seen[key] = bm.verts.new(tuple(q + np.array(c)))
        return seen[key]

    for ax in range(3):
        a, b = [(1, 2), (2, 0), (0, 1)][ax]
        for sg in (-1, 1):
            for i in range(n[a]):
                for j in range(n[b]):
                    ps = []
                    for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        p = [0.0, 0.0, 0.0]
                        p[ax] = sg * h[ax]
                        p[a] = -h[a] + 2 * h[a] * (i + di) / n[a]
                        p[b] = -h[b] + 2 * h[b] * (j + dj) / n[b]
                        ps.append(p)
                    if sg < 0:
                        ps.reverse()
                    f = bm.faces.new([vert(p) for p in ps])
                    for loop, p in zip(f.loops, ps):
                        loop[uv].uv = (p[a] + c[a], p[b] + c[b]) if ax != 0 else (p[b] + c[b], p[a] + c[a])
    ob = finish(name, bm, 1)
    if pin:
        ids = [v.index for v in ob.data.vertices if pin(v.co)]
        ob.vertex_groups["pin"].add(ids, 1.0, "REPLACE")
    co = box(name + "_core", c if not hollow else (c[0], c[1], c[2] - hollow * 0.7), [x - core - (hollow * 0.3 if (hollow and k == 2) else 0) for k, x in enumerate(h)], max(0.01, bevel - core), friction=5.0)
    cloth(ob, 0.25, 16.0, 0.5, pressure=0.25, grow=grow, frames=60, selfc=False)
    return ob


def sofa(i):
    sc = mc.reset()
    rng = random.Random(7 + i)
    W, D = 1.88, 0.82
    parts = []
    low = lambda z: (lambda co: co.z < z)
    parts.append(stuffed("base", (0, 0.02, 0.21), (W / 2 - 0.13, D / 2 - 0.05, 0.10), 0.035, rng, grow=0.02, pin=low(0.13)))
    parts.append(stuffed("back", (0, D / 2 - 0.12, 0.50), (W / 2 - 0.10, 0.10, 0.36), 0.035, rng, grow=0.03, pin=low(0.17), bevel=0.085))
    for sd in (-1, 1):
        parts.append(stuffed("arm%d" % sd, (sd * (W / 2 - 0.095), 0.0, 0.345), (0.095, D / 2 - 0.02, 0.235), 0.030, rng, grow=0.035, pin=low(0.15), bevel=0.085))
    cw = (W - 0.38) / 6
    for k in range(3):
        x = (k - 1) * cw * 2
        parts.append(stuffed("seat%d" % k, (x, -0.075, 0.385), (cw - 0.006, 0.325, 0.080), 0.026, rng, core=0.022, hollow=(0.050, 0.022, 0.036)[k], grow=0.05, bevel=0.055))
        b = stuffed("lean%d" % k, (x, 0.165, 0.625), (cw - 0.010, 0.085, 0.195), 0.026, rng, core=0.03, grow=0.06, bevel=0.075)
        parts.append(b)
    run(sc, 60)
    done = [baked(p) for p in parts]
    for p, d in zip(parts, done):
        nm = p.name
        if nm.startswith("lean"):             # the back cushions slump back and sideways
            a = -0.17
            s2 = rng.uniform(-0.05, 0.05)
            for v in d.data.vertices:
                y, z = v.co.y - 0.165, v.co.z - 0.43
                x = v.co.x
                v.co.y = 0.165 + y * math.cos(a) - z * math.sin(a) - 0.045
                v.co.z = 0.435 + y * math.sin(a) + z * math.cos(a)
                v.co.x = x + z * s2

        def wear(co, k, nm=nm):
            n = min(1.0, max(0.0, 0.5 + 0.55 * noise.noise(co * 7.0) + 0.45 * noise.noise(co * 19.0)))
            w = 0.0
            if nm.startswith("arm"):
                w = max(0, 1 - abs(co.z - 0.57) / 0.09) * max(0, min(1, (0.1 - co.y) / 0.35))
            elif nm.startswith("seat"):
                w = max(0, 1 - ((co.y + 0.36) / 0.09) ** 2) * 0.9 + (0.45 if co.z > 0.42 else 0)
            elif nm.startswith("lean"):
                w = max(0, 1 - abs(co.z - 0.80) / 0.09) * 0.7
            elif nm == "back":
                w = max(0, 1 - abs(co.z - 0.85) / 0.05) * 0.6
            return min(1.0, max(0.0, w * (0.45 + 0.75 * n) - max(0, k)))
        colour(d, wear)
    bpy.ops.object.select_all(action="DESELECT")
    for d in done:
        d.select_set(True)
    bpy.context.view_layer.objects.active = done[0]
    bpy.ops.object.join()
    export([done[0]], os.path.join(OUT, "sofa_%d.glb" % i), 0)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    first = int(sys.argv[2]) if len(sys.argv) > 2 else 0
    for key, fn, n in [("quilt", quilt, 4), ("sheet", sheet, 2), ("pillow", pillow, 3), ("sofa", sofa, 1)]:
        if only and only != key:
            continue
        for i in range(first, n):
            fn(i)
