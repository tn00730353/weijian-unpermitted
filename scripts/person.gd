extends RefCounted
## A person built from sculpted meshes instead of primitives: a head deformed from an ellipsoid
## (jaw, cheekbones, eye sockets, brow, nose, lips, ears) with eyes, brows and a 1970s short haircut,
## a lofted torso in a short-sleeved uniform shirt with collar, buttons and pocket, the inspector's
## fluorescent vest, shaped arms and hands, belted trousers and leather shoes.
## Feet at the origin, facing -Z. Every mesh goes on `layer`.

const SKIN := Color(0.66, 0.49, 0.39)

static func _mat(c: Color, rough: float, metal: float = 0.0, vcol: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if vcol:
		m.vertex_color_use_as_albedo = true
	return m

static func _put(parent: Node3D, mesh: Mesh, mat: Material, layer: int, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## A tube through rings: each ring is [center: Vector3, rx: float, rz: float, power: float]
## (power 2 = ellipse, higher = squarer). Rings lie in horizontal planes unless `axis` rings are given
## as [center, radius] along a path (see _limb). Ends are capped.
static func _loft(rings: Array, seg: int = 28, cap0: bool = true, cap1: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for r in rings:
		var c: Vector3 = r[0]
		var rx: float = r[1]
		var rz: float = r[2]
		var pw: float = r[3] if r.size() > 3 else 2.0
		var row: Array = []
		for k in seg + 1:
			var a := TAU * k / seg
			var ca := cos(a)
			var sa := sin(a)
			var ex := 2.0 / pw
			var x := signf(ca) * pow(absf(ca), ex) * rx
			var z := signf(sa) * pow(absf(sa), ex) * rz
			row.append(c + Vector3(x, 0, z))
		pts.append(row)
	for i in pts.size() - 1:
		for k in seg:
			var a: Vector3 = pts[i][k]
			var b: Vector3 = pts[i][k + 1]
			var c2: Vector3 = pts[i + 1][k + 1]
			var d: Vector3 = pts[i + 1][k]
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(c2)
			st.add_vertex(a); st.add_vertex(c2); st.add_vertex(d)
	if cap0:
		var c0: Vector3 = rings[0][0]
		for k in seg:
			st.add_vertex(c0); st.add_vertex(pts[0][k + 1]); st.add_vertex(pts[0][k])
	if cap1:
		var c1: Vector3 = rings[rings.size() - 1][0]
		var last: Array = pts[pts.size() - 1]
		for k in seg:
			st.add_vertex(c1); st.add_vertex(last[k]); st.add_vertex(last[k + 1])
	st.index()
	st.generate_normals()
	return st.commit()

## A limb through joints [point, radius]: round rings perpendicular to the path, smooth caps.
static func _limb(joints: Array, seg: int = 16, sub: int = 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path: Array = []   # [point, radius]
	for i in joints.size() - 1:
		var p0: Vector3 = joints[i][0]
		var p1: Vector3 = joints[i + 1][0]
		var r0: float = joints[i][1]
		var r1: float = joints[i + 1][1]
		for s in sub:
			var t := float(s) / sub
			# a slight swell in the middle of each segment: muscle, not a cone
			var sw := sin(t * PI) * 0.12 * minf(r0, r1)
			path.append([p0.lerp(p1, t), lerpf(r0, r1, t) + sw])
	path.append(joints[joints.size() - 1])
	var rows: Array = []
	var up := Vector3.UP
	for i in path.size():
		var p: Vector3 = path[i][0]
		var dir: Vector3
		if i == 0:
			dir = (path[1][0] - p).normalized()
		elif i == path.size() - 1:
			dir = (p - path[i - 1][0]).normalized()
		else:
			dir = (path[i + 1][0] - path[i - 1][0]).normalized()
		if absf(dir.dot(up)) > 0.95:
			up = Vector3.FORWARD
		var u := dir.cross(up).normalized()
		var v := u.cross(dir).normalized()
		var row: Array = []
		var r: float = path[i][1]
		for k in seg + 1:
			var a := TAU * k / seg
			row.append(p + (u * cos(a) + v * sin(a)) * r)
		rows.append(row)
	for i in rows.size() - 1:
		for k in seg:
			st.add_vertex(rows[i][k]); st.add_vertex(rows[i][k + 1]); st.add_vertex(rows[i + 1][k + 1])
			st.add_vertex(rows[i][k]); st.add_vertex(rows[i + 1][k + 1]); st.add_vertex(rows[i + 1][k])
	# domed caps
	for e in [0, rows.size() - 1]:
		var p: Vector3 = path[e][0]
		var r: float = path[e][1]
		var dir: Vector3 = ((path[1][0] - path[0][0]) * -1.0 if e == 0 else (path[e][0] - path[e - 1][0])).normalized()
		var tip := p + dir * r * 0.8
		for k in seg:
			if e == 0:
				st.add_vertex(tip); st.add_vertex(rows[e][k]); st.add_vertex(rows[e][k + 1])
			else:
				st.add_vertex(tip); st.add_vertex(rows[e][k + 1]); st.add_vertex(rows[e][k])
	st.index()
	st.generate_normals()
	return st.commit()

static func _g(d: float, s: float) -> float:
	return exp(-(d * d) / (2.0 * s * s))

## The head's surface: a point on the unit sphere (x right, y up, z back) to a point in metres,
## centred at the middle of the skull. Front is -z.
static func head_point(n: Vector3) -> Vector3:
	var p := Vector3(n.x * 0.08, n.y * 0.109, n.z * 0.096)
	var front := clampf(-n.z, 0.0, 1.0)
	var y := p.y
	# the jaw narrows toward the chin, the back of the skull is full
	if y < -0.02:
		var t := clampf((-0.02 - y) / 0.09, 0.0, 1.0)
		p.x *= lerpf(1.0, 0.62, t * t)
		p.z *= lerpf(1.0, 0.82 if n.z > 0.0 else 0.99, t)
	# the neck side is cut back under the jaw
	if y < -0.06 and n.z > 0.0:
		p.z *= 0.8
	# flat face: pull the front in, slope the forehead back, then sculpt it
	p.z += front * 0.01
	p.z += front * clampf((y - 0.045) / 0.07, 0.0, 1.0) * 0.006
	if n.z > 0.0:
		p.z *= 0.93
	var fx := p.x
	var out := 0.0
	out += 0.012 * _g(y - 0.036, 0.011) * _g(fx, 0.045)                       # brow ridge
	out -= 0.013 * _g(y - 0.013, 0.011) * (_g(fx - 0.032, 0.013) + _g(fx + 0.032, 0.013))   # sockets
	out += 0.006 * _g(y + 0.004, 0.014) * (_g(fx - 0.05, 0.013) + _g(fx + 0.05, 0.013))     # cheekbones
	out -= 0.004 * _g(y + 0.035, 0.016) * (_g(fx - 0.042, 0.012) + _g(fx + 0.042, 0.012))   # under the cheekbones
	# the nose: a bridge from between the eyes down to a rounded tip, nostril wings either side
	var nz := clampf((0.022 - y) / 0.052, 0.0, 1.0)
	var bridge := (0.008 + 0.022 * nz * nz) * _g(fx, 0.006 + 0.005 * nz)
	out += bridge * (1.0 if y > -0.03 and y < 0.025 else _g(y - clampf(y, -0.03, 0.025), 0.005))
	out += 0.008 * _g(y + 0.031, 0.006) * (_g(fx - 0.013, 0.006) + _g(fx + 0.013, 0.006))
	out -= 0.002 * _g(y + 0.039, 0.003) * _g(fx, 0.014)                       # under the nose
	# philtrum, lips and the line between them, the chin
	out += 0.004 * _g(y + 0.046, 0.005) * _g(fx, 0.007)
	out += 0.009 * _g(y + 0.055, 0.0045) * _g(fx, 0.019)
	out += 0.007 * _g(y + 0.066, 0.004) * _g(fx, 0.017)
	out -= 0.004 * _g(y + 0.0605, 0.0012) * _g(fx, 0.02)
	out -= 0.003 * _g(y + 0.077, 0.004) * _g(fx, 0.02)
	out += 0.014 * _g(y + 0.09, 0.011) * _g(fx, 0.024)
	p.z -= out * front
	return p

## Skin tone by place on the face: warmer cheeks and lips, shadow round the eyes, the brows.
static func _head_color(n: Vector3, p: Vector3) -> Color:
	var c := SKIN
	var front := clampf(-n.z, 0.0, 1.0)
	var y := p.y
	var fx := p.x
	var lip := _g(y + 0.06, 0.0065) * _g(fx, 0.017) * front
	c = c.lerp(Color(0.58, 0.3, 0.28), lip * 0.9)
	var cheek := _g(y + 0.012, 0.016) * (_g(fx - 0.042, 0.016) + _g(fx + 0.042, 0.016)) * front
	c = c.lerp(Color(0.72, 0.44, 0.38), cheek * 0.35)
	var mline := _g(y + 0.0605, 0.0016) * _g(fx, 0.02) * front
	c = c.lerp(Color(0.25, 0.12, 0.1), clampf(mline * 1.2, 0.0, 0.85))
	var socket := _g(y - 0.012, 0.012) * (_g(fx - 0.032, 0.016) + _g(fx + 0.032, 0.016)) * front
	c = c.darkened(socket * 0.25)
	var brow := _g(y - 0.029 - 0.004 * _g(absf(fx) - 0.03, 0.01), 0.0042) * (_g(fx - 0.034, 0.017) + _g(fx + 0.034, 0.017)) * front
	c = c.lerp(Color(0.06, 0.045, 0.035), clampf(brow * 1.4, 0.0, 0.92))
	# a day's stubble on the jaw and upper lip
	var jaw := clampf((-0.035 - y) / 0.04, 0.0, 1.0) * (1.0 - lip * 2.0)
	c = c.lerp(Color(0.42, 0.36, 0.33), clampf(jaw, 0.0, 1.0) * 0.18)
	return c

static func _sphere_mesh(fn: Callable, colfn: Callable, lat: int, lon: int, keep: Callable = Callable()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var V: Array = []
	var C: Array = []
	var N: Array = []
	for i in lat + 1:
		var th := PI * i / lat
		var rowv: Array = []
		var rowc: Array = []
		var rown: Array = []
		for k in lon + 1:
			var ph := TAU * k / lon
			var n := Vector3(sin(th) * sin(ph), cos(th), sin(th) * cos(ph))
			var p: Vector3 = fn.call(n)
			rowv.append(p)
			rown.append(n)
			rowc.append(colfn.call(n, p) if colfn.is_valid() else Color.WHITE)
		V.append(rowv); C.append(rowc); N.append(rown)
	for i in lat:
		for k in lon:
			var q := [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]
			if keep.is_valid() and not keep.call(N[i][k]) and not keep.call(N[i + 1][k + 1]):
				continue
			for t in [[0, 2, 1], [0, 3, 2]]:
				for j in t:
					var ij: Array = q[j]
					st.set_color(C[ij[0]][ij[1]])
					st.add_vertex(V[ij[0]][ij[1]])
	st.index()
	st.generate_normals()
	return st.commit()

## The height (in unit-sphere y) of the hairline in the direction n: a short side-parted cut,
## high on the forehead, receding a little at the temples, over the ears, low at the nape.
static func hair_limit(n: Vector3) -> float:
	var front := -n.z
	var side := absf(n.x)
	var lim := lerpf(-0.5, 0.45, clampf((front + 0.25) / 0.85, 0.0, 1.0))
	lim += 0.12 * side * clampf(front * 2.0, 0.0, 1.0)
	if front > 0.2:
		lim -= 0.05 * n.x
	# the ear: hair stops above it
	lim = maxf(lim, -0.05 + 0.3 * _g(n.z - 0.12, 0.18) * smoothstep(0.75, 0.95, side))
	return lim

## Build the whole person under parent. Returns the head node (for marks on the forehead).
static func build(parent: Node3D, layer: int, shirt_col: Color = Color(0.72, 0.66, 0.5), vest_on: bool = true,
		hair_col: Color = Color(0.035, 0.03, 0.026)) -> Node3D:
	var skin := _mat(SKIN, 0.62)
	var face := _mat(Color.WHITE, 0.58, 0.0, true)
	face.vertex_color_is_srgb = true
	face.subsurf_scatter_enabled = true
	face.subsurf_scatter_strength = 0.25
	var hair := _mat(hair_col, 0.82)
	var shirt := _mat(shirt_col, 0.88)
	var pants := _mat(Color(0.13, 0.13, 0.15), 0.85)
	var leather := _mat(Color(0.06, 0.035, 0.022), 0.35)
	var fluo := _mat(Color(0.72, 0.86, 0.08), 0.75)
	fluo.emission_enabled = true
	fluo.emission = Color(0.18, 0.22, 0.0)
	var strip := _mat(Color(0.78, 0.79, 0.8), 0.25, 0.7)

	# --- head ---
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.588, 0.008)
	head.rotation.x = 0.05
	parent.add_child(head)
	_put(head, _sphere_mesh(head_point, _head_color, 40, 48), face, layer)
	# hair: a shell over the skull that sinks under the skin below the hairline, so the edge is smooth
	var hm := _sphere_mesh(func(n: Vector3) -> Vector3:
		var p := head_point(n)
		var m := smoothstep(hair_limit(n) - 0.05, hair_limit(n) + 0.03, n.y)
		return p + n * lerpf(-0.004, 0.005 + 0.006 * clampf(n.y, 0.0, 1.0) * (1.0 - 0.5 * n.y * n.y) + 0.003 * absf(n.x), m), Callable(), 64, 96)
	_put(head, hm, hair, layer)
	# eyes: white, a dark iris, set into the sockets
	var white := _mat(Color(0.86, 0.84, 0.8), 0.15)
	var iris := _mat(Color(0.08, 0.05, 0.035), 0.1)
	for sx in [-1.0, 1.0]:
		var surf := head_point(Vector3(sx * 0.42, 0.11, -0.9).normalized())
		var ec := Vector3(sx * 0.032, 0.012, surf.z + 0.0085)
		var em := SphereMesh.new()
		em.radius = 0.0118; em.height = 0.0236; em.radial_segments = 16; em.rings = 8
		_put(head, em, white, layer, ec)
		var im := SphereMesh.new()
		im.radius = 0.0062; im.height = 0.006; im.radial_segments = 14; im.rings = 6
		_put(head, im, iris, layer, ec + Vector3(0, 0, -0.0098))
		# the upper lid: a skin shell over the top of the eye
		var lid := SphereMesh.new()
		lid.radius = 0.0128; lid.height = 0.013; lid.is_hemisphere = true; lid.radial_segments = 16; lid.rings = 5
		var li := _put(head, lid, skin, layer, ec + Vector3(0, 0.0022, 0.001))
		li.rotation.x = -0.1
		# ears
		var ear := SphereMesh.new()
		ear.radius = 0.018; ear.height = 0.06; ear.radial_segments = 12; ear.rings = 8
		var eo := _put(head, ear, skin, layer, Vector3(sx * 0.073, 0.004, 0.016))
		eo.scale = Vector3(0.42, 1.0, 0.72)
		eo.rotation = Vector3(0.0, sx * 0.45, sx * -0.12)

	# --- neck and torso (shirt) ---
	var neck := _loft([[Vector3(0, 1.43, 0.012), 0.066, 0.058], [Vector3(0, 1.49, 0.014), 0.057, 0.052], [Vector3(0, 1.55, 0.024), 0.052, 0.05]], 20)
	_put(parent, neck, skin, layer)
	var torso := [
		[Vector3(0, 0.86, 0.0), 0.165, 0.11, 2.4],
		[Vector3(0, 0.95, 0.0), 0.158, 0.105, 2.4],
		[Vector3(0, 1.04, -0.004), 0.16, 0.108, 2.4],
		[Vector3(0, 1.14, -0.01), 0.172, 0.118, 2.5],
		[Vector3(0, 1.24, -0.008), 0.182, 0.115, 2.6],
		[Vector3(0, 1.33, 0.0), 0.19, 0.105, 2.8],
		[Vector3(0, 1.39, 0.006), 0.178, 0.092, 2.6],
		[Vector3(0, 1.43, 0.01), 0.135, 0.078, 2.2],
		[Vector3(0, 1.45, 0.012), 0.065, 0.058, 2.0],
	]
	_put(parent, _loft(torso, 32), shirt, layer)
	# collar: a band round the neck, the top button undone
	_put(parent, _loft([[Vector3(0, 1.415, 0.008), 0.072, 0.066, 2.0], [Vector3(0, 1.462, 0.014), 0.064, 0.06, 2.0]], 24, false, false), shirt, layer)
	var btn := _mat(Color(0.85, 0.83, 0.76), 0.3)
	for k in 4:
		var bm := CylinderMesh.new()
		bm.top_radius = 0.0055; bm.bottom_radius = 0.0055; bm.height = 0.003; bm.radial_segments = 10
		var b := _put(parent, bm, btn, layer, Vector3(0, 1.33 - k * 0.11, -_torso_z(torso, 1.33 - k * 0.11) - 0.012))
		b.rotation.x = PI * 0.5

	# --- the inspector's vest: a loose shell over the shirt, open at the arms, reflective bands ---
	if vest_on:
		var vest: Array = []
		for r in torso.slice(1, 7):
			vest.append([r[0] + Vector3(0, 0, 0), r[1] + 0.012, r[2] + 0.014, r[3]])
		_put(parent, _loft(vest, 32, false, false), fluo, layer)
		for zb in [1.02, 1.12]:
			var band: Array = []
			for r in [[zb, 0.0], [zb + 0.035, 0.0]]:
				var rr := _torso_ring(torso, r[0])
				band.append([rr[0], rr[1] + 0.0145, rr[2] + 0.0165, rr[3]])
			_put(parent, _loft(band, 32, false, false), strip, layer)
		var lb := Label3D.new()
		lb.text = "違建稽查"
		lb.font_size = 48
		lb.pixel_size = 0.0016
		lb.modulate = Color(0.06, 0.06, 0.06)
		lb.outline_size = 0
		lb.layers = layer
		lb.position = Vector3(0, 1.27, _torso_z(torso, 1.27, true) + 0.016)
		parent.add_child(lb)
		var lf := Label3D.new()
		lf.text = "市政府"
		lf.font_size = 32
		lf.pixel_size = 0.0011
		lf.modulate = Color(0.06, 0.06, 0.06)
		lf.outline_size = 0
		lf.layers = layer
		lf.rotation.y = PI
		lf.position = Vector3(-0.08, 1.3, -_torso_z(torso, 1.3) - 0.016)
		parent.add_child(lf)

	# --- belt and trousers ---
	var belt := _loft([[Vector3(0, 0.845, 0.0), 0.168, 0.113, 2.4], [Vector3(0, 0.885, 0.0), 0.168, 0.113, 2.4]], 32, false, false)
	_put(parent, belt, leather, layer)
	var bk := BoxMesh.new()
	bk.size = Vector3(0.05, 0.035, 0.008)
	_put(parent, bk, _mat(Color(0.7, 0.66, 0.5), 0.25, 0.9), layer, Vector3(0, 0.865, -0.117))
	_put(parent, _loft([[Vector3(0, 0.74, 0.0), 0.16, 0.105, 2.2], [Vector3(0, 0.86, 0.0), 0.164, 0.108, 2.3]], 32, true, false), pants, layer)
	for sx in [-1.0, 1.0]:
		var leg := _limb([[Vector3(sx * 0.085, 0.8, 0.0), 0.083], [Vector3(sx * 0.095, 0.48, -0.01), 0.06], [Vector3(sx * 0.095, 0.1, 0.01), 0.05]], 18)
		_put(parent, leg, pants, layer)
		# shoes: a rounded upper on a sole, toe forward
		var sh := _loft([
			[Vector3(sx * 0.095, 0.012, -0.03), 0.048, 0.13, 2.6],
			[Vector3(sx * 0.095, 0.05, -0.02), 0.047, 0.125, 2.4],
			[Vector3(sx * 0.095, 0.085, 0.015), 0.04, 0.075, 2.2],
			[Vector3(sx * 0.095, 0.105, 0.015), 0.045, 0.05, 2.0]], 24)
		_put(parent, sh, leather, layer)
		var sole := BoxMesh.new()
		sole.size = Vector3(0.1, 0.014, 0.27)
		_put(parent, sole, _mat(Color(0.03, 0.03, 0.03), 0.8), layer, Vector3(sx * 0.095, 0.007, -0.03))

	# --- arms: short sleeves, then bare forearms. The left hangs, the right holds the torch out ---
	var arms := {
		-1.0: [Vector3(-0.192, 1.345, 0.0), Vector3(-0.232, 1.1, 0.025), Vector3(-0.24, 0.85, -0.005)],
		1.0: [Vector3(0.192, 1.345, 0.0), Vector3(0.23, 1.14, -0.06), Vector3(0.22, 1.115, -0.32)],
	}
	for sx in arms:
		var a: Array = arms[sx]
		var mid: Vector3 = a[0].lerp(a[1], 0.55)
		var dl := SphereMesh.new()
		dl.radius = 0.068; dl.height = 0.12; dl.radial_segments = 20; dl.rings = 10
		var dlt := _put(parent, dl, shirt, layer, a[0] + Vector3(-sx * 0.012, 0.0, 0.0))
		dlt.scale = Vector3(0.95, 0.85, 0.9)
		_put(parent, _limb([[a[0], 0.06], [mid, 0.051]], 18), shirt, layer)    # sleeve
		_put(parent, _limb([[a[0].lerp(a[1], 0.45), 0.042], [a[1], 0.036], [a[2], 0.026]], 16), skin, layer)
		_hand(parent, a[1], a[2], sx, skin, layer, sx > 0.0)
	return head

static func _hand(parent: Node3D, elbow: Vector3, wrist: Vector3, sx: float, skin: Material, layer: int, grip: bool) -> void:
	var dir := (wrist - elbow).normalized()
	var side := Vector3(sx, 0, 0)
	var palm_c := wrist + dir * 0.045
	var pm := _loft([
		[Vector3(0, -0.04, 0), 0.03, 0.013, 2.6],
		[Vector3(0, 0.0, 0), 0.042, 0.016, 2.8],
		[Vector3(0, 0.035, 0), 0.04, 0.014, 2.6]], 16)
	var palm := _put(parent, pm, skin, layer, palm_c)
	# orient: the palm's +Y along the forearm, its flat face toward the body's side
	var y := dir
	var x := side.cross(y).normalized() if absf(side.dot(y)) < 0.9 else Vector3.FORWARD
	var z := x.cross(y).normalized()
	palm.basis = Basis(z, y, x)
	if grip:
		# fingers wrapped round the torch body, the thumb over them
		for k in 4:
			var f0 := palm_c + dir * 0.03 + Vector3(0, 0.022 - k * 0.0145, 0).rotated(dir, 0.0)
			var f := _limb([[f0, 0.0095], [f0 + Vector3(-sx * 0.018, -0.012, 0), 0.009], [f0 + Vector3(-sx * 0.022, -0.03, 0.006), 0.008]], 8, 2)
			_put(parent, f, skin, layer)
		_put(parent, _limb([[palm_c + Vector3(-sx * 0.02, 0.02, 0.01), 0.011], [palm_c + Vector3(-sx * 0.03, 0.02, -0.035), 0.009]], 8, 2), skin, layer)
	else:
		# relaxed: fingers hang slightly curled
		for k in 4:
			var f0 := palm_c + dir * 0.035 + z * (0.022 - k * 0.0145)
			var f := _limb([[f0, 0.0095], [f0 + dir * 0.03 + x * 0.006, 0.0088], [f0 + dir * 0.052 + x * 0.016, 0.0078]], 8, 2)
			_put(parent, f, skin, layer)
		_put(parent, _limb([[palm_c + z * 0.03 + x * 0.008, 0.011], [palm_c + z * 0.042 + dir * 0.035 + x * 0.014, 0.009]], 8, 2), skin, layer)

static func _torso_ring(rings: Array, y: float) -> Array:
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		if y >= a[0].y and y <= b[0].y:
			var t: float = (y - a[0].y) / (b[0].y - a[0].y)
			return [a[0].lerp(b[0], t), lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t)]
	return rings[0]

## Half-depth of the torso at height y (front if not back), from its centre line, plus the centre offset.
static func _torso_z(rings: Array, y: float, back: bool = false) -> float:
	var r := _torso_ring(rings, y)
	return (r[2] + r[0].z) if back else (r[2] - r[0].z)
