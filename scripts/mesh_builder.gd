class_name MeshBuilder
extends RefCounted
## Collects boxes, quads, cylinders and spheres per material and per collision layer,
## then turns them into one mesh per material and one collision shape per layer.
## Everything is in Godot space (metres, Y up).

var lib: MatLib
var surf := {}   # "key|cell" -> { key, v, n, t, uv }
## Geometry is split into cells so each mesh only gets the lights near it
## (the mobile renderer caps lights per mesh) and so far-away cells can be culled.
const CELL_H := 8.0
const CELL_V := 6.2
var col := {}    # collision layer bits -> PackedVector3Array (triangles)

func _init(material_library: MatLib) -> void:
	lib = material_library

## Something small built round its own origin (a wardrobe, a ball): one mesh per material, not one
## per cell corner that happens to meet there.
var whole := false

func _s(key: String, at: Vector3 = Vector3.ZERO) -> Dictionary:
	if whole:
		at = Vector3(0.1, 0.1, 0.1)
	elif moved:
		at = xf * at
	var id := "%s|%d|%d|%d" % [key, floori(at.x / CELL_H), floori(at.y / CELL_V), floori(at.z / CELL_H)]
	if not surf.has(id):
		surf[id] = {"key": key, "v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "uv": PackedVector2Array()}
	return surf[id]

## Where what is drawn next goes: small_things.gd models a thing round its own origin, and place()
## sets it down somewhere in the building.
var xf := Transform3D.IDENTITY
var moved := false
func place(t: Transform3D) -> void:
	xf = t
	moved = t != Transform3D.IDENTITY

func _vert(s: Dictionary, p: Vector3, n: Vector3, t: Vector3, uv: Vector2) -> void:
	if moved:
		p = xf * p
		n = xf.basis * n
		t = xf.basis * t
	s.v.append(p)
	s.n.append(n)
	s.t.append_array([t.x, t.y, t.z, 1.0])
	s.uv.append(uv)

## Quad a-b-c-d (any winding; fixed up so the front faces along n).
func face(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, t: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var s := _s(key, (a + c) * 0.5)
	# Godot treats clockwise triangles (seen from the front) as front faces.
	if (b - a).cross(c - a).dot(n) > 0.0:
		_vert(s, a, n, t, ua); _vert(s, c, n, t, uc); _vert(s, b, n, t, ub)
		_vert(s, a, n, t, ua); _vert(s, d, n, t, ud); _vert(s, c, n, t, uc)
	else:
		_vert(s, a, n, t, ua); _vert(s, b, n, t, ub); _vert(s, c, n, t, uc)
		_vert(s, a, n, t, ua); _vert(s, c, n, t, uc); _vert(s, d, n, t, ud)

## The same quad with a normal of its own at each corner (round things shade smoothly).
func face_n(key: String, p: Array, n: Array, t: Vector3, uv: Array) -> void:
	var a: Vector3 = p[0]; var b: Vector3 = p[1]; var c: Vector3 = p[2]; var d: Vector3 = p[3]
	var s := _s(key, (a + c) * 0.5)
	var fn: Vector3 = (n[0] as Vector3) + (n[1] as Vector3) + (n[2] as Vector3) + (n[3] as Vector3)
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 1e-16:
		cr = (c - a).cross(d - a)
	var order := [0, 2, 1, 0, 3, 2] if cr.dot(fn) > 0.0 else [0, 1, 2, 0, 2, 3]
	for i: int in order:
		_vert(s, p[i], n[i], t, uv[i])

func tri(key: String, a: Vector3, b: Vector3, c: Vector3, n: Vector3, t: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var s := _s(key, (a + b + c) / 3.0)
	if (b - a).cross(c - a).dot(n) > 0.0:
		_vert(s, a, n, t, ua); _vert(s, c, n, t, uc); _vert(s, b, n, t, ub)
	else:
		_vert(s, a, n, t, ua); _vert(s, b, n, t, ub); _vert(s, c, n, t, uc)

func col_quad(layer: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if layer == 0:
		return
	if not col.has(layer):
		col[layer] = PackedVector3Array()
	col[layer].append_array([a, b, c, a, c, d])

## Axis-aligned box with world-aligned texture coordinates (so stretched boxes keep their tile size).
func box(key: String, lo: Vector3, hi: Vector3, layer: int = 1) -> void:
	var sz := hi - lo
	if sz.x < 0.004 or sz.y < 0.004 or sz.z < 0.004:
		# a sheet (paper, a stamp, a brass plate) is kept: only the thin side is made up to 2 mm,
		# grown away from lo so it still lies on what it was put on. Only a box that is thin two
		# ways (or has no thickness at all) is left out.
		var mn := minf(sz.x, minf(sz.y, sz.z))
		var mid := sz.x + sz.y + sz.z - mn - maxf(sz.x, maxf(sz.y, sz.z))
		if mn < 0.0003 or mid < 0.004:
			return
		hi = Vector3(maxf(hi.x, lo.x + 0.002), maxf(hi.y, lo.y + 0.002), maxf(hi.z, lo.z + 0.002))
		sz = hi - lo
	var k := 1.0 / lib.tile(key)
	var x0 := lo.x; var y0 := lo.y; var z0 := lo.z
	var x1 := hi.x; var y1 := hi.y; var z1 := hi.z
	var p := [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0),
		Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)]
	# +Z / -Z faces: u = x, v = -y
	face(key, p[4], p[5], p[6], p[7], Vector3(0, 0, 1), Vector3(1, 0, 0),
		Vector2(x0, -y0) * k, Vector2(x1, -y0) * k, Vector2(x1, -y1) * k, Vector2(x0, -y1) * k)
	face(key, p[1], p[0], p[3], p[2], Vector3(0, 0, -1), Vector3(-1, 0, 0),
		Vector2(-x1, -y0) * k, Vector2(-x0, -y0) * k, Vector2(-x0, -y1) * k, Vector2(-x1, -y1) * k)
	# +X / -X faces: u = -z, v = -y
	face(key, p[5], p[1], p[2], p[6], Vector3(1, 0, 0), Vector3(0, 0, -1),
		Vector2(-z1, -y0) * k, Vector2(-z0, -y0) * k, Vector2(-z0, -y1) * k, Vector2(-z1, -y1) * k)
	face(key, p[0], p[4], p[7], p[3], Vector3(-1, 0, 0), Vector3(0, 0, 1),
		Vector2(z0, -y0) * k, Vector2(z1, -y0) * k, Vector2(z1, -y1) * k, Vector2(z0, -y1) * k)
	# +Y / -Y faces: u = x, v = z
	face(key, p[7], p[6], p[2], p[3], Vector3(0, 1, 0), Vector3(1, 0, 0),
		Vector2(x0, z1) * k, Vector2(x1, z1) * k, Vector2(x1, z0) * k, Vector2(x0, z0) * k)
	face(key, p[0], p[1], p[5], p[4], Vector3(0, -1, 0), Vector3(1, 0, 0),
		Vector2(x0, z0) * k, Vector2(x1, z0) * k, Vector2(x1, z1) * k, Vector2(x0, z1) * k)
	if layer != 0:
		if not col.has(layer):
			col[layer] = PackedVector3Array()
		var c: PackedVector3Array = col[layer]
		for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]]:
			c.append_array([p[f[0]], p[f[1]], p[f[2]], p[f[0]], p[f[2]], p[f[3]]])
		col[layer] = c

## Collision only (for imported models that bring their own mesh).
func col_box(layer: int, lo: Vector3, hi: Vector3) -> void:
	var x0 := lo.x; var y0 := lo.y; var z0 := lo.z
	var x1 := hi.x; var y1 := hi.y; var z1 := hi.z
	var p := [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0),
		Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)]
	for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]]:
		col_quad(layer, p[f[0]], p[f[1]], p[f[2]], p[f[3]])

## Upright (or flat) textured quad. The texture reads correctly when seen from the side n points to.
func quad(key: String, center: Vector3, w: float, h: float, n: Vector3, layer: int = 0) -> void:
	n = n.normalized()
	var up := Vector3.UP
	if absf(n.y) > 0.9:
		up = Vector3(0, 0, -1)
	var right := (-n).cross(up).normalized()   # the viewer's right-hand side
	up = n.cross(right).normalized()
	var hw := right * (w * 0.5)
	var hh := up * (h * 0.5)
	var tl := center - hw + hh
	var tr := center + hw + hh
	var br := center + hw - hh
	var bl := center - hw - hh
	face(key, tl, tr, br, bl, n, right, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	if layer != 0:
		col_quad(layer, tl, tr, br, bl)

func _basis_for(axis: Vector3) -> Array:
	var d := axis.normalized()
	var ref := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var u := d.cross(ref).normalized()
	var v := d.cross(u).normalized()
	return [d, u, v]

## Cylinder from a to b.
func cyl(key: String, a: Vector3, b: Vector3, r: float, segs: int = 12, layer: int = 0, caps: bool = true) -> void:
	var axis := b - a
	var L := axis.length()
	if L < 0.002:
		return
	var bs := _basis_for(axis)
	var d: Vector3 = bs[0]; var u: Vector3 = bs[1]; var v: Vector3 = bs[2]
	var k := 1.0 / lib.tile(key)
	var circ := TAU * r
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var n0 := u * cos(a0) + v * sin(a0)
		var n1 := u * cos(a1) + v * sin(a1)
		var nm := (n0 + n1).normalized()
		var t := (n1 - n0).normalized()
		var u0 := circ * i / segs * k
		var u1 := circ * (i + 1) / segs * k
		if segs >= 8:
			face_n(key, [a + n0 * r, a + n1 * r, b + n1 * r, b + n0 * r], [n0, n1, n1, n0], t,
				[Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, -L * k), Vector2(u0, -L * k)])
		else:
			face(key, a + n0 * r, a + n1 * r, b + n1 * r, b + n0 * r, nm, t,
				Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, -L * k), Vector2(u0, -L * k))
		if caps:
			tri(key, b, b + n0 * r, b + n1 * r, d, u, Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5))
			tri(key, a, a + n1 * r, a + n0 * r, -d, u, Vector2(0.5, 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5))
	if layer != 0:
		var h := Vector3.ONE * r
		var lo := a.min(b) - h
		var hi := a.max(b) + h
		# collide as the bounding box: good enough for poles, tanks and legs
		var p := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
			Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
		for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]]:
			col_quad(layer, p[f[0]], p[f[1]], p[f[2]], p[f[3]])

func sphere(key: String, c: Vector3, r: float, rings: int = 0, segs: int = 0) -> void:
	if rings <= 0:
		rings = 6 if r < 0.025 else 10
		segs = 10 if r < 0.025 else 20
	for j in rings:
		var t0 := PI * j / rings - PI * 0.5
		var t1 := PI * (j + 1) / rings - PI * 0.5
		for i in segs:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			var p00 := Vector3(cos(t0) * cos(a0), sin(t0), cos(t0) * sin(a0))
			var p10 := Vector3(cos(t0) * cos(a1), sin(t0), cos(t0) * sin(a1))
			var p11 := Vector3(cos(t1) * cos(a1), sin(t1), cos(t1) * sin(a1))
			var p01 := Vector3(cos(t1) * cos(a0), sin(t1), cos(t1) * sin(a0))
			var t := Vector3(-sin(a0), 0, cos(a0))
			face_n(key, [c + p00 * r, c + p10 * r, c + p11 * r, c + p01 * r], [p00, p10, p11, p01], t,
				[Vector2(float(i) / segs, 1.0 - float(j) / rings), Vector2(float(i + 1) / segs, 1.0 - float(j) / rings),
				Vector2(float(i + 1) / segs, 1.0 - float(j + 1) / rings), Vector2(float(i) / segs, 1.0 - float(j + 1) / rings)])

## Surface of revolution round the axis from a toward a + axis: profile is [[radius_m, along_m], ...]
## from one end to the other (knobs, roses, brass pots). Smooth normals from the profile's slope.
func lathe(key: String, a: Vector3, axis: Vector3, profile: Array, segs: int = 20) -> void:
	var bs := _basis_for(axis)
	var d: Vector3 = bs[0]; var u: Vector3 = bs[1]; var v: Vector3 = bs[2]
	var n_p := profile.size()
	for j in n_p - 1:
		var r0: float = profile[j][0]; var t0: float = profile[j][1]
		var r1: float = profile[j + 1][0]; var t1: float = profile[j + 1][1]
		if absf(r0) + absf(r1) < 1e-5:
			continue
		var dr := r1 - r0
		var dt := t1 - t0
		var pn := Vector2(dt, -dr).normalized()   # (radial, axial) of the outward normal
		for i in segs:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			var e0 := u * cos(a0) + v * sin(a0)
			var e1 := u * cos(a1) + v * sin(a1)
			var em := (e0 + e1).normalized()
			var n := (em * pn.x + d * pn.y).normalized()
			var m0 := (e0 * pn.x + d * pn.y).normalized()
			var m1 := (e1 * pn.x + d * pn.y).normalized()
			var p00 := a + d * t0 + e0 * r0
			var p01 := a + d * t0 + e1 * r0
			var p11 := a + d * t1 + e1 * r1
			var p10 := a + d * t1 + e0 * r1
			var uv0 := float(i) / segs
			var uv1 := float(i + 1) / segs
			if r0 < 1e-5:
				tri(key, p00, p11, p10, n, (e1 - e0).normalized(), Vector2(uv0, t0 * 8), Vector2(uv1, t1 * 8), Vector2(uv0, t1 * 8))
			elif r1 < 1e-5:
				tri(key, p00, p01, p10, n, (e1 - e0).normalized(), Vector2(uv0, t0 * 8), Vector2(uv1, t0 * 8), Vector2(uv0, t1 * 8))
			else:
				face_n(key, [p00, p01, p11, p10], [m0, m1, m1, m0], (e1 - e0).normalized(),
					[Vector2(uv0, t0 * 8), Vector2(uv1, t0 * 8), Vector2(uv1, t1 * 8), Vector2(uv0, t1 * 8)])

## A ball sewn (or moulded) in gores: keys go round it in turn, caps in the last key.
func ball(keys: Array, c: Vector3, r: float, gores: int = 8) -> void:
	var rings := 14
	var sub := 4
	var segs := gores * sub
	for j in rings:
		var t0 := PI * j / rings - PI * 0.5
		var t1 := PI * (j + 1) / rings - PI * 0.5
		for i in segs:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			var key: String = keys[-1] if (j == 0 or j == rings - 1) else keys[int(float(i) / sub) % (keys.size() - 1)]
			var q := [Vector3(cos(t0) * cos(a0), sin(t0), cos(t0) * sin(a0)), Vector3(cos(t0) * cos(a1), sin(t0), cos(t0) * sin(a1)),
				Vector3(cos(t1) * cos(a1), sin(t1), cos(t1) * sin(a1)), Vector3(cos(t1) * cos(a0), sin(t1), cos(t1) * sin(a0))]
			face_n(key, [c + q[0] * r, c + q[1] * r, c + q[2] * r, c + q[3] * r], q, Vector3(-sin(a0), 0, cos(a0)),
				[Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])

## A soft slab of cloth or paper lying on c (the middle of its underside): ux and uz are its half
## width and half depth as vectors, h how thick. The edges are rounded over and wander a little,
## the top sags and ripples (rough, 0..1), so it reads as something folded, never as a brick.
func soft(key: String, c: Vector3, ux: Vector3, uz: Vector3, h: float, seed_: int, rough: float = 0.5) -> void:
	var up := Vector3.UP
	var hx := ux.length()
	var hz := uz.length()
	var ex := ux / hx
	var ez := uz / hz
	var k := 1.0 / lib.tile(key)
	var n := 32
	var ph := float(seed_ % 97) * 0.37
	var e := minf(h * 0.5, minf(hx, hz) * 0.4)
	var ripple := func(x: float, z: float) -> float:
		return rough * minf(0.006, h * 0.3) * (sin(x * 41.0 + ph) * cos(z * 33.0 + ph * 1.7) + 0.6 * sin(x * 17.0 + z * 23.0 + ph * 2.3))
	var P: Array = []
	for sec: Array in [[0.0, e * 0.6], [h * 0.22, e * 0.12], [h * 0.5, 0.0], [h * 0.8, e * 0.12], [h * 0.97, e * 0.6], [h, e * 1.6]]:
		var row: Array = []
		for i in n:
			var a := TAU * i / n
			var cs := cos(a)
			var sn := sin(a)
			var wob := rough * minf(0.004, h * 0.18) * sin(a * 5.0 + ph + float(sec[0]) * 90.0)
			var x := (hx - float(sec[1]) + wob) * signf(cs) * pow(absf(cs), 0.22)
			var z := (hz - float(sec[1]) + wob) * signf(sn) * pow(absf(sn), 0.22)
			var y: float = sec[0]
			if y > h * 0.7:
				y += ripple.call(x, z)
			row.append(c + ex * x + ez * z + up * y)
		P.append(row)
	_grid_uv(key, P, c, ex, ez, k)
	# the top: rings in to the middle, sagging and rippling
	var T: Array = [P[-1]]
	for q: float in [0.66, 0.33, 0.02]:
		var row2: Array = []
		for i in n:
			var o: Vector3 = (P[-1][i] as Vector3) - c
			var x2 := o.dot(ex) * q
			var z2 := o.dot(ez) * q
			row2.append(c + ex * x2 + ez * z2 + up * (h + ripple.call(x2, z2)))
		T.append(row2)
	_grid_uv(key, T, c, ex, ez, k)

## Rings of points joined into a smooth skin, textured flat from above (sides from the side).
func _grid_uv(key: String, P: Array, c: Vector3, ex: Vector3, ez: Vector3, k: float) -> void:
	var rows := P.size()
	var n: int = (P[0] as Array).size()
	var N: Array = []
	for j in rows:
		var row: Array = []
		for i in n:
			var du: Vector3 = (P[j][(i + 1) % n] as Vector3) - (P[j][(i - 1 + n) % n] as Vector3)
			var dv: Vector3 = (P[mini(j + 1, rows - 1)][i] as Vector3) - (P[maxi(j - 1, 0)][i] as Vector3)
			var nn := du.cross(dv).normalized()
			var out: Vector3 = (P[j][i] as Vector3) - c + Vector3.UP * 0.001
			if nn.length() < 0.5:
				nn = Vector3.UP
			elif nn.dot(out) < 0.0:
				nn = -nn
			row.append(nn)
		N.append(row)
	for j in rows - 1:
		for i in n:
			var i1 := (i + 1) % n
			var q := [P[j][i], P[j][i1], P[j + 1][i1], P[j + 1][i]]
			var uv: Array = []
			var level: bool = absf((N[j][i] as Vector3).y + (N[j + 1][i1] as Vector3).y) > 1.1
			for w: Vector3 in q:
				var o := w - c
				uv.append((Vector2(o.dot(ex), o.dot(ez)) if level else Vector2(o.dot(ex) + o.dot(ez), -o.y)) * k)
			face_n(key, q, [N[j][i], N[j][i1], N[j + 1][i1], N[j + 1][i]], ex, uv)

## A folded garment lying flat, its folded edge toward uz: layers of one cloth, each folded back on
## itself, a collar and a placket on top when it is a shirt.
func folded(key: String, c: Vector3, ux: Vector3, uz: Vector3, h: float, seed_: int, shirt: bool = false) -> void:
	var layers := clampi(roundi(h / 0.012), 2, 4)
	var th := h / layers
	for j in layers:
		var g := 0.004 * float((seed_ + j * 3) % 3)
		soft(key, c + Vector3.UP * th * j * 0.96 + uz.normalized() * (0.002 * ((seed_ + j) % 2) - g * 0.5),
			ux - ux.normalized() * g, uz - uz.normalized() * g, th * 1.12, seed_ * 7 + j, 0.6)
	if shirt:
		var top := c + Vector3.UP * (h + 0.001)
		var ex := ux.normalized()
		var ez := uz.normalized()
		var back := top - uz * 0.62
		for sd: float in [-1.0, 1.0]:
			# the two points of the collar, meeting at the button
			soft(key, back + ex * sd * minf(0.036, ux.length() * 0.3) + ez * 0.012, (ex * 0.034 + ez * 0.016 * -sd), (ez * 0.015 + ex * 0.007 * sd), 0.007, seed_ + int(sd) + 5, 0.3)
		for q in 3:
			var at := top + ez * (0.035 * q - 0.01)
			if (at - top).dot(ez) < uz.length() - 0.02:
				cyl("Ivory", at + Vector3.UP * 0.001, at + Vector3.UP * 0.004, 0.0042, 8)

## A piece of cloth dropped in a heap: a low mound of soft folds.
func crumple(key: String, c: Vector3, r: float, h: float, seed_: int) -> void:
	var ph := float(seed_ % 89) * 0.53
	var n := 30
	var P: Array = []
	for j in 8:
		var t := float(j) / 7.0
		var row: Array = []
		for i in n:
			var a := TAU * i / n
			var lobes := 1.0 + 0.16 * sin(a * 3.0 + ph) + 0.09 * sin(a * 5.0 + ph * 2.0) + 0.05 * sin(a * 9.0 + ph * 3.0 + t * 4.0)
			var rr := r * (1.0 - t) * lobes
			var folds := 0.28 * sin(a * 4.0 + t * 7.0 + ph) + 0.2 * sin(a * 7.0 - t * 9.0 + ph * 1.3)
			var y := h * (1.0 - pow(1.0 - t, 2.2)) * (1.0 + folds * (1.0 - t) * minf(1.0, t * 5.0))
			row.append(c + Vector3(cos(a) * rr, y, sin(a) * rr))
		P.append(row)
	_grid_uv(key, P, c, Vector3.RIGHT, Vector3.BACK, 1.0 / lib.tile(key))

## A smooth surface through a grid of points (rows of columns), normals averaged per vertex.
## closed_u joins each row's last point to its first. inward flips which side is the front
## (the inside of a bowl). One surface per material key.
func grid_surface(key: String, P: Array, closed_u: bool = true, inward: bool = false) -> void:
	var rows := P.size()
	if rows < 2:
		return
	var cols: int = (P[0] as Array).size()
	var nu := cols if closed_u else cols - 1
	var N: Array = []
	for j in rows:
		var row: Array = []
		for i in cols:
			var pa: Vector3 = P[j][(i + 1) % cols] if (closed_u or i + 1 < cols) else P[j][i]
			var pb: Vector3 = P[j][(i - 1 + cols) % cols] if (closed_u or i > 0) else P[j][i]
			var pc: Vector3 = P[mini(j + 1, rows - 1)][i]
			var pd: Vector3 = P[maxi(j - 1, 0)][i]
			var n := (pa - pb).cross(pc - pd)
			if n.length_squared() < 1e-14:
				n = Vector3.UP
			row.append(n.normalized())
		N.append(row)
	# which way is out: compare with the direction from the grid's centre
	var cen := Vector3.ZERO
	for j in rows:
		for i in cols:
			cen += P[j][i]
	cen /= float(rows * cols)
	var probe: Vector3 = P[rows / 2][0]
	var sgn := 1.0 if (N[rows / 2][0] as Vector3).dot(probe - cen) >= 0.0 else -1.0
	if inward:
		sgn = -sgn
	var s := _s(key, cen)
	for j in rows - 1:
		for i in nu:
			var i1 := (i + 1) % cols
			var q := [[j, i], [j, i1], [j + 1, i1], [j + 1, i]]
			var tris := [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
			for t in tris:
				var a: Vector3 = P[t[0][0]][t[0][1]]
				var b: Vector3 = P[t[1][0]][t[1][1]]
				var c: Vector3 = P[t[2][0]][t[2][1]]
				var na: Vector3 = N[t[0][0]][t[0][1]] * sgn
				var nb: Vector3 = N[t[1][0]][t[1][1]] * sgn
				var nc: Vector3 = N[t[2][0]][t[2][1]] * sgn
				var fn := na + nb + nc
				var tg := (b - a).normalized()
				var ua := Vector2(float(t[0][1]) / cols, float(t[0][0]) / rows)
				var ub := Vector2(float(t[1][1]) / cols, float(t[1][0]) / rows)
				var uc := Vector2(float(t[2][1]) / cols, float(t[2][0]) / rows)
				# Godot: clockwise seen from the front
				if (b - a).cross(c - a).dot(fn) > 0.0:
					_vert(s, a, na, tg, ua); _vert(s, c, nc, tg, uc); _vert(s, b, nb, tg, ub)
				else:
					_vert(s, a, na, tg, ua); _vert(s, b, nb, tg, ub); _vert(s, c, nc, tg, uc)

## Flat cap over a closed ring of points (a fan from its centre), facing n.
func cap(key: String, ring: Array, n: Vector3) -> void:
	var c := Vector3.ZERO
	for p in ring:
		c += p
	c /= float(ring.size())
	for i in ring.size():
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % ring.size()]
		tri(key, c, a, b, n, (b - a).normalized(), Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0))

func is_empty() -> bool:
	return surf.is_empty() and col.is_empty()

## Build the meshes and collision bodies under parent. Returns the collision bodies.
func finalize(parent: Node3D, animatable: bool = false, shadows: bool = true) -> Array:
	var bodies: Array = []
	for id in surf.keys():
		var s: Dictionary = surf[id]
		var key: String = s.key
		if s.v.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s.v
		arr[Mesh.ARRAY_NORMAL] = s.n
		arr[Mesh.ARRAY_TANGENT] = s.t
		arr[Mesh.ARRAY_TEX_UV] = s.uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "M_" + key
		mi.mesh = m
		mi.set_meta("mk", key)
		mi.material_override = lib.get_mat(key)
		if lib.is_glow(key) or not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	for layer in col.keys():
		var tris: PackedVector3Array = col[layer]
		if tris.size() == 0:
			continue
		var body: PhysicsBody3D = AnimatableBody3D.new() if animatable else StaticBody3D.new()
		if animatable:
			(body as AnimatableBody3D).sync_to_physics = false
		body.name = "Col_%d" % layer
		body.collision_layer = layer
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(tris)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		parent.add_child(body)
		bodies.append(body)
	surf.clear()
	col.clear()
	return bodies
