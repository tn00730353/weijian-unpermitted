extends RefCounted
## A parked electric scooter, the kind now lined up under every arcade in Taiwan:
## a boxy body with flat side panels over the battery, a long flat bench seat resting on it,
## a broad flat-faced front apron with a wide pill-shaped LED headlight, an exposed fork and
## disc brake, black multi-spoke wheels, round mirrors, and no exhaust. One mesh per paint
## colour, shared by every scooter.
##
## Built in a plan frame, centimetres: fx forward, ly to the rider's left, uz up.
## Godot local space: forward is -Z.

const PAINTS := [
	[Color(0.36, 0.37, 0.38), 0.48, 0.25],   # matte grey
	[Color(0.84, 0.84, 0.82), 0.22, 0.15],   # pearl white
	[Color(0.02, 0.02, 0.022), 0.55, 0.0],   # matte black
	[Color(0.48, 0.025, 0.03), 0.2, 0.2],    # cherry red
	[Color(0.42, 0.58, 0.7), 0.24, 0.15],    # baby blue
	[Color(0.16, 0.17, 0.18), 0.45, 0.4],    # matte gunmetal
	[Color(0.78, 0.56, 0.06), 0.24, 0.1],    # mustard
]

static var _meshes := {}
static var _mats := {}

static func P(fx: float, ly: float, uz: float) -> Vector3:
	return Vector3(ly, uz, -fx) * 0.01

static func _mat(key: String, lib) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = "Scooter" + key
	if key.begins_with("Paint"):
		var p: Array = PAINTS[int(key.substr(5))]
		m.albedo_color = p[0]
		m.roughness = p[1]
		m.metallic = p[2]
		if p[1] < 0.4:
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.08
	else:
		match key:
			"Trim":       # textured black plastic
				m.albedo_color = Color(0.025, 0.025, 0.027); m.roughness = 0.7
			"Seat":
				m.albedo_color = Color(0.03, 0.028, 0.027); m.roughness = 0.5
			"Rubber":
				m.albedo_color = Color(0.03, 0.03, 0.03); m.roughness = 0.9
			"Alloy":
				m.albedo_color = Color(0.55, 0.56, 0.58); m.roughness = 0.32; m.metallic = 0.9
			"Chrome":
				m.albedo_color = Color(0.85, 0.85, 0.86); m.roughness = 0.12; m.metallic = 1.0
			"DarkMetal":
				m.albedo_color = Color(0.12, 0.12, 0.13); m.roughness = 0.45; m.metallic = 0.7
			"Lens":       # headlight under clear plastic
				m.albedo_color = Color(0.75, 0.78, 0.8); m.roughness = 0.05; m.metallic = 0.8
				m.emission_enabled = true; m.emission = Color(0.9, 0.95, 1.0); m.emission_energy_multiplier = 0.06
			"Tail":
				m.albedo_color = Color(0.35, 0.0, 0.0); m.roughness = 0.1
				m.emission_enabled = true; m.emission = Color(1.0, 0.05, 0.02); m.emission_energy_multiplier = 0.35
			"Amber":
				m.albedo_color = Color(0.7, 0.35, 0.0); m.roughness = 0.1
			"Plate":
				m.albedo_color = Color(0.82, 0.82, 0.8); m.roughness = 0.6
			"PlateInk":
				m.albedo_color = Color(0.02, 0.02, 0.02); m.roughness = 0.6
			"Glass":
				m.albedo_color = Color(0.02, 0.02, 0.025); m.roughness = 0.05; m.metallic = 0.2
			"LED":        # the headlight ring, lit
				m.albedo_color = Color(0.9, 0.95, 1.0); m.roughness = 0.2
				m.emission_enabled = true; m.emission = Color(0.85, 0.92, 1.0); m.emission_energy_multiplier = 2.2
			"Wheel":      # black painted alloy
				m.albedo_color = Color(0.03, 0.03, 0.032); m.roughness = 0.35; m.metallic = 0.6
			"Spring":
				m.albedo_color = Color(0.5, 0.06, 0.04); m.roughness = 0.35; m.metallic = 0.5
			"Disc":
				m.albedo_color = Color(0.6, 0.6, 0.62); m.roughness = 0.28; m.metallic = 1.0
			"Caliper":
				m.albedo_color = Color(0.12, 0.12, 0.13); m.roughness = 0.4; m.metallic = 0.7
	_mats[key] = m
	return m

## The shared mesh for one paint colour.
static func mesh(paint: int, lib = null) -> ArrayMesh:
	paint = paint % PAINTS.size()
	if _meshes.has(paint):
		return _meshes[paint]
	var b := new()
	b._build("Paint%d" % paint)
	var am := ArrayMesh.new()
	for key in b.parts:
		var st: SurfaceTool = b.parts[key]
		st.generate_normals()
		st.set_material(_mat(key, lib))
		st.commit(am)
	_meshes[paint] = am
	return am

var parts := {}       # material key -> SurfaceTool
var _count := {}      # material key -> vertex count so far

func _st(key: String) -> SurfaceTool:
	if not parts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts[key] = st
		_count[key] = 0
	return parts[key]

## Triangle with the front face pointing along `out` (Godot: clockwise from the front).
func _tri(st: SurfaceTool, pts: PackedVector3Array, base: int, a: int, b: int, c: int, out: Vector3) -> void:
	if (pts[b] - pts[a]).cross(pts[c] - pts[a]).dot(out) > 0.0:
		st.add_index(base + a); st.add_index(base + c); st.add_index(base + b)
	else:
		st.add_index(base + a); st.add_index(base + b); st.add_index(base + c)

## Superellipse cross-sections swept along a path. centers are plan cm; wa is the plan axis the
## width w runs along (kept perpendicular to the path); h runs across both. Ends are closed.
func loft(key: String, centers: Array, wa: Vector3, ws: Array, hs: Array, ex: float = 2.0, segs: int = 18) -> void:
	var st := _st(key)
	var base: int = _count[key]
	var c := []
	for p in centers:
		c.append(P(p.x, p.y, p.z))
	var wg := P(wa.x, wa.y, wa.z).normalized()
	var pts := PackedVector3Array()
	var n := c.size()
	for i in n:
		var t: Vector3 = (c[mini(i + 1, n - 1)] - c[maxi(i - 1, 0)]).normalized()
		var nn := wg.cross(t).normalized()
		var ww := t.cross(nn).normalized()
		if ww.dot(wg) < 0.0:
			ww = -ww
		for j in segs:
			var th := TAU * j / segs
			var cx := cos(th); var sz := sin(th)
			var e := 2.0 / ex
			var px := signf(cx) * pow(absf(cx), e)
			var pz := signf(sz) * pow(absf(sz), e)
			pts.append(c[i] + ww * (ws[i] * 0.01 * px) + nn * (hs[i] * 0.01 * pz))
	pts.append(c[0])
	pts.append(c[n - 1])
	for p in pts:
		st.set_uv(Vector2.ZERO)
		st.add_vertex(p)
	for i in n - 1:
		for j in segs:
			var a := i * segs + j
			var b := i * segs + (j + 1) % segs
			var d := (i + 1) * segs + j
			var e2 := (i + 1) * segs + (j + 1) % segs
			var mid: Vector3 = (c[i] + c[i + 1]) * 0.5
			_tri(st, pts, base, a, b, e2, (pts[a] + pts[e2]) * 0.5 - mid)
			_tri(st, pts, base, a, e2, d, (pts[a] + pts[e2]) * 0.5 - mid)
	var c0 := n * segs
	var c1 := n * segs + 1
	var t0: Vector3 = (c[0] - c[1]).normalized()
	var t1: Vector3 = (c[n - 1] - c[n - 2]).normalized()
	for j in segs:
		_tri(st, pts, base, c0, j, (j + 1) % segs, t0)
		_tri(st, pts, base, c1, (n - 1) * segs + j, (n - 1) * segs + (j + 1) % segs, t1)
	_count[key] = base + pts.size()

## A plain round rod from a to b (plan cm).
func rod(key: String, a: Vector3, b: Vector3, r: float, segs: int = 10) -> void:
	var d := (b - a)
	var e := d.normalized() * minf(r * 0.25, d.length() * 0.1)
	var side := Vector3(0, 0, 1) if absf(d.normalized().z) < 0.9 else Vector3(1, 0, 0)
	loft(key, [a, a + e, b - e, b], side, [r * 0.6, r, r, r * 0.6], [r * 0.6, r, r, r * 0.6], 2.0, segs)

## A wheel: tyre (torus), five-spoke alloy rim, hub and brake disc, on an axle across ly.
func wheel(fx: float, uz: float, r_out: float, width: float, front: bool) -> void:
	var st := _st("Rubber")
	var base: int = _count["Rubber"]
	var tube := width * 0.5
	var R := r_out - tube
	var center := P(fx, 0, uz)
	var ax := Vector3(1, 0, 0)     # the axle runs along Godot X (plan ly)
	var nu := 28; var nv := 12
	var pts := PackedVector3Array()
	for i in nu:
		var a := TAU * i / nu
		var radial := Vector3(0, sin(a), cos(a))
		for j in nv:
			var b := TAU * j / nv
			# flatten the tread a little
			var sx := cos(b) * 1.0
			var sy := sin(b)
			var rr := tube * 0.01
			pts.append(center + radial * (R * 0.01 + rr * sy * (1.0 if sy < 0.0 else 0.92)) + ax * (rr * sx * 0.95))
	for p in pts:
		st.set_uv(Vector2.ZERO)
		st.add_vertex(p)
	for i in nu:
		for j in nv:
			var a := i * nv + j
			var b := i * nv + (j + 1) % nv
			var c := ((i + 1) % nu) * nv + j
			var d := ((i + 1) % nu) * nv + (j + 1) % nv
			var ring := center + (pts[a] - center).slide(ax).normalized() * R * 0.01
			_tri(st, pts, base, a, b, d, pts[a] - ring)
			_tri(st, pts, base, a, d, c, pts[a] - ring)
	_count["Rubber"] = base + pts.size()
	# rim barrel, spokes, hub
	var rim := R - tube * 0.55
	loft("Wheel", [Vector3(fx, -width * 0.46, uz), Vector3(fx, -width * 0.42, uz), Vector3(fx, width * 0.42, uz), Vector3(fx, width * 0.46, uz)],
		Vector3(1, 0, 0), [rim - 1.0, rim, rim, rim - 1.0], [rim - 1.0, rim, rim, rim - 1.0], 2.0, 32)
	for s in [-1.0, 1.0]:
		loft("Alloy", [Vector3(fx, s * width * 0.47, uz), Vector3(fx, s * width * 0.48, uz)], Vector3(1, 0, 0), [rim - 0.3, rim - 0.3], [rim - 0.3, rim - 0.3], 2.0, 32)
	loft("DarkMetal", [Vector3(fx, -width * 0.47, uz), Vector3(fx, width * 0.47, uz)], Vector3(1, 0, 0),
		[rim - 2.2, rim - 2.2], [rim - 2.2, rim - 2.2], 2.0, 28)
	# ten thin black spokes in pairs, a machined edge on the rim
	for k in 5:
		for d in [-0.16, 0.16]:
			var a: float = TAU * k / 5.0 + 0.3 + d
			for s in [-1.0, 1.0]:
				var ly: float = s * width * 0.36
				var p0 := Vector3(fx + cos(a - d * 1.6) * 4.0, ly, uz + sin(a - d * 1.6) * 4.0)
				var p1 := Vector3(fx + cos(a) * (rim - 2.0), ly, uz + sin(a) * (rim - 2.0))
				rod("Wheel", p0, p1, 0.9, 6)
	rod("Wheel", Vector3(fx, -width * 0.5, uz), Vector3(fx, width * 0.5, uz), 4.5, 14)
	if front:
		# brake disc on the left, calliper behind it
		loft("Disc", [Vector3(fx, -width * 0.55, uz), Vector3(fx, -width * 0.59, uz)], Vector3(1, 0, 0), [12.5, 12.5], [12.5, 12.5], 2.0, 32)
		loft("Trim", [Vector3(fx, -width * 0.54, uz), Vector3(fx, -width * 0.6, uz)], Vector3(1, 0, 0), [5.0, 5.0], [5.0, 5.0], 2.0, 16)
		loft("Caliper", [Vector3(fx - 8, -width * 0.66, uz + 8), Vector3(fx - 11.5, -width * 0.66, uz + 2)], Vector3(0, 1, 0), [2.2, 2.2], [4.0, 4.0], 3.0, 12)

## Rear body sections: plan x (cm), centre height, half width, half height. Boxy superellipse:
## flat side panels with rounded edges, the electric kind (battery under the seat, no exhaust).
const BODY := [
	[-98.0, 62.0, 7.0, 5.0],
	[-95.0, 61.5, 13.0, 9.0],
	[-88.0, 60.5, 16.5, 11.5],
	[-74.0, 58.0, 18.0, 14.0],
	[-58.0, 54.5, 18.5, 17.5],
	[-42.0, 50.5, 18.5, 21.0],
	[-28.0, 47.5, 18.0, 24.0],
	[-16.0, 47.0, 17.5, 24.0],
	[-10.0, 46.5, 15.5, 22.0],
	[-6.5, 46.0, 9.0, 17.0],
]
const BODY_EX := 5.0
const WB_R := -62.0
const WB_F := 66.0
const RW := 26.0

## [centre height, half height, half width] of the rear body at plan x.
static func body_at(fx: float) -> Array:
	for i in BODY.size() - 1:
		var a: Array = BODY[i]
		var b: Array = BODY[i + 1]
		if fx >= a[0] and fx <= b[0]:
			var t: float = (fx - a[0]) / (b[0] - a[0])
			return [lerpf(a[1], b[1], t), lerpf(a[3], b[3], t), lerpf(a[2], b[2], t)]
	var e: Array = BODY[0] if fx < BODY[0][0] else BODY[BODY.size() - 1]
	return [e[1], e[3], e[2]]

static func body_top(fx: float) -> float:
	var b := body_at(fx)
	return b[0] + b[1]

## Half width of the body at plan x, dz above its centre line.
static func body_half_width(fx: float, dz: float) -> float:
	var b := body_at(fx)
	var k := clampf(absf(dz) / b[1], 0.0, 1.0)
	return b[2] * pow(maxf(1.0 - pow(k, BODY_EX), 0.0), 1.0 / BODY_EX)

const SEAT_X := [-97.0, -95.0, -89.0, -76.0, -60.0, -44.0, -30.0, -20.0, -13.5, -9.5]
const SEAT_LIFT := [3.0, 4.6, 5.4, 5.6, 5.4, 5.0, 5.0, 5.4, 5.6, 4.0]
const SEAT_W := [8.0, 14.0, 17.0, 18.0, 18.4, 18.4, 18.2, 17.8, 15.5, 9.0]

## Height of the seat's top at plan x (cm): where a helmet or a bag is set down.
static func seat_top(fx: float) -> float:
	for i in SEAT_X.size() - 1:
		if fx >= SEAT_X[i] and fx <= SEAT_X[i + 1]:
			var t: float = (fx - SEAT_X[i]) / (SEAT_X[i + 1] - SEAT_X[i])
			return body_top(fx) - 1.0 + 2.0 * lerpf(SEAT_LIFT[i], SEAT_LIFT[i + 1], t)
	return body_top(fx) + 8.0

func _build(paint: String) -> void:
	wheel(WB_R, RW, RW, 12.0, false)
	wheel(WB_F, RW, RW, 10.5, true)

	# --- rear body: one boxy shell from the floorboard back over the wheel --------------
	var BX := []; var BW := []; var BH := []
	for sec in BODY:
		BX.append(Vector3(sec[0], 0, sec[1])); BW.append(sec[2]); BH.append(sec[3])
	loft(paint, BX, Vector3(0, 1, 0), BW, BH, BODY_EX, 28)
	# the black battery cover on each side, under the front of the seat, set into the panel
	for s in [-1.0, 1.0]:
		var pc := []; var pw := []; var ph := []
		for fx in [-44.0, -38.0, -26.0, -15.0, -10.5]:
			var sec := body_at(fx)
			var zc: float = sec[0] - sec[1] * 0.12
			pc.append(Vector3(fx, s * (body_half_width(fx, zc - sec[0]) + 0.05), zc))
			pw.append(sec[1] * 0.62)
			ph.append(0.35)
		pw[0] = sec_round(pw[0]); pw[pw.size() - 1] = sec_round(pw[pw.size() - 1])
		loft("Trim", pc, Vector3(0, 0, 1), pw, ph, 6.0, 16)
		# a small chrome badge strip behind it, low on the panel
		var bxp := -52.0
		var bs := body_at(bxp)
		loft("Chrome", [Vector3(bxp - 4, s * (body_half_width(bxp, -bs[1] * 0.45) + 0.15), bs[0] - bs[1] * 0.45),
				Vector3(bxp + 4, s * (body_half_width(bxp, -bs[1] * 0.45) + 0.15), bs[0] - bs[1] * 0.45)],
			Vector3(0, 0, 1), [0.5, 0.5], [0.2, 0.2], 3.0, 8)
	# long flat bench seat, resting right on the body, its nose rolling down at the front
	var seat_c := []; var seat_w := []; var seat_h := []
	for i in SEAT_X.size():
		var top: float = body_top(SEAT_X[i])
		seat_c.append(Vector3(SEAT_X[i], 0, top - 1.0 + SEAT_LIFT[i]))
		seat_w.append(SEAT_W[i])
		seat_h.append(SEAT_LIFT[i])
	loft("Seat", seat_c, Vector3(0, 1, 0), seat_w, seat_h, 4.0, 28)
	# seat nose drops over the front of the body
	loft("Seat", [Vector3(-12.0, 0, body_top(-12.0) + 4.0), Vector3(-8.5, 0, body_top(-12.0) - 3.0), Vector3(-6.8, 0, body_top(-12.0) - 9.0)],
		Vector3(0, 1, 0), [15.0, 13.0, 8.0], [4.5, 4.0, 2.5], 4.0, 20)
	# black grab handle looping behind the seat
	var gt := seat_top(-80.0) - 3.0
	for s in [-1.0, 1.0]:
		rod("Trim", Vector3(-74, s * 16.5, gt - 1.0), Vector3(-90, s * 14.0, gt + 3.0), 1.7)
		rod("Trim", Vector3(-90, s * 14.0, gt + 3.0), Vector3(-97, s * 8.0, gt + 3.5), 1.7)
	rod("Trim", Vector3(-97, -8.0, gt + 3.5), Vector3(-97, 8.0, gt + 3.5), 1.7)
	# slim tail light under the seat's end, indicators either side
	var tl := body_at(-97.0)
	loft("Tail", [Vector3(-99.0, 0, tl[0] + 1.0), Vector3(-98.6, 0, tl[0] + 1.0), Vector3(-96.5, 0, tl[0] + 1.0)], Vector3(0, 1, 0), [2.0, 7.5, 8.0], [0.5, 1.3, 1.4], 4.0, 16)
	for s in [-1.0, 1.0]:
		loft("Amber", [Vector3(-96.0, s * 9.5, tl[0] - 2.5), Vector3(-94.0, s * 12.0, tl[0] - 2.5)], Vector3(0, 0, 1), [1.2, 1.2], [1.6, 1.6], 3.0, 10)
	# plate holder arm and the number plate (Taiwan: white plate, black letters)
	loft("Trim", [Vector3(-88, 0, body_top(-88.0) - 22.0), Vector3(-97, 0, 46), Vector3(-103, 0, 40)], Vector3(0, 1, 0),
		[6, 6, 5], [1.2, 1.2, 1.2], 4.0, 12)
	loft("Plate", [Vector3(-104.5, 0, 42), Vector3(-104.8, 0, 30)], Vector3(0, 1, 0), [10.5, 10.5], [0.3, 0.3], 6.0, 12)
	for k in 6:
		var ly := -7.5 + k * 3.0 + (1.0 if k >= 3 else 0.0)
		loft("PlateInk", [Vector3(-105.0, ly, 39.5), Vector3(-105.0, ly, 32.5)], Vector3(0, 1, 0), [0.9, 0.9], [0.15, 0.15], 4.0, 8)
	# hugger over the back wheel
	var hug := []
	for k in 6:
		var an := deg_to_rad(lerpf(60.0, 150.0, k / 5.0))
		hug.append(Vector3(WB_R + cos(an) * (RW + 4.0), 0, RW + sin(an) * (RW + 4.0)))
	loft("Trim", hug, Vector3(0, 1, 0), [6, 7, 7, 7, 7, 6], [0.8, 0.8, 0.8, 0.8, 0.8, 0.8], 4.0, 12)

	# --- floorboard: flat and low, dark rubber mat on a painted frame --------------------
	loft(paint, [Vector3(-12, 0, 25), Vector3(-8, 0, 25.5), Vector3(32, 0, 25.5), Vector3(38, 0, 26.5)], Vector3(0, 1, 0),
		[15, 17.5, 17.5, 15], [3, 5, 5, 3], 4.0, 18)
	loft("Trim", [Vector3(-9, 0, 30.2), Vector3(-6, 0, 31), Vector3(33, 0, 31), Vector3(36, 0, 30.5)], Vector3(0, 1, 0),
		[15, 16.5, 16.5, 14], [0.8, 1.2, 1.2, 0.8], 5.0, 18)
	loft("Trim", [Vector3(-8, 0, 17), Vector3(28, 0, 16)], Vector3(0, 1, 0), [10, 10], [3.5, 3.5], 4.0, 14)

	# --- front: a broad flat-faced apron, leaning back, and the leg shield behind it -----
	var ap := [Vector3(37, 0, 27), Vector3(40, 0, 34), Vector3(44, 0, 50), Vector3(48, 0, 68), Vector3(51.5, 0, 86), Vector3(54, 0, 98), Vector3(54.8, 0, 103)]
	loft(paint, ap, Vector3(0, 1, 0), [17, 20, 21.5, 21.5, 20.5, 18, 12], [6, 8.5, 9.5, 9.5, 9, 7.5, 4], 5.0, 28)
	loft("Trim", [Vector3(32, 0, 31), Vector3(35, 0, 50), Vector3(39, 0, 70), Vector3(42.5, 0, 88), Vector3(45, 0, 97)],
		Vector3(0, 1, 0), [17, 19.5, 19.5, 18, 13], [3, 3.5, 3.5, 3.5, 2.5], 5.0, 22)
	# the face plane of the apron at a height: plan x of its front surface
	var face_x := func(z: float) -> float:
		for i in ap.size() - 1:
			if z >= ap[i].z and z <= ap[i + 1].z:
				var t: float = (z - ap[i].z) / (ap[i + 1].z - ap[i].z)
				var hh: float = lerpf([6, 8.5, 9.5, 9.5, 9, 7.5, 4][i], [6, 8.5, 9.5, 9.5, 9, 7.5, 4][i + 1], t)
				return lerpf(ap[i].x, ap[i + 1].x, t) + hh
		return ap[ap.size() - 1].x
	# wide pill-shaped LED headlight: a glowing ring round a dark lens, set into the face
	var hz := 70.0
	var hx: float = face_x.call(hz)
	loft("Trim", [Vector3(hx - 2.0, 0, hz), Vector3(hx + 0.6, 0, hz)], Vector3(0, 1, 0), [13.6, 13.6], [5.6, 5.6], 3.4, 32)
	loft("LED", [Vector3(hx - 1.0, 0, hz), Vector3(hx + 1.2, 0, hz)], Vector3(0, 1, 0), [12.5, 12.5], [4.6, 4.6], 3.4, 32)
	loft("Glass", [Vector3(hx + 0.6, 0, hz), Vector3(hx + 1.5, 0, hz)], Vector3(0, 1, 0), [11.0, 11.0], [3.3, 3.3], 3.4, 32)
	for k in 4:
		var ly := -7.5 + k * 5.0
		loft("LED", [Vector3(hx + 1.6, ly - 1.4, hz), Vector3(hx + 1.6, ly + 1.4, hz)], Vector3(0, 0, 1), [1.7, 1.7], [0.25, 0.25], 3.0, 10)
	# the dark slot above it
	var sz := 89.0
	var sxp: float = face_x.call(sz)
	loft("Glass", [Vector3(sxp - 1.0, 0, sz), Vector3(sxp + 0.9, 0, sz)], Vector3(0, 1, 0), [3.2, 3.2], [7.0, 7.0], 2.4, 20)
	# indicators at the apron's corners
	for s in [-1.0, 1.0]:
		var iz := 60.0
		loft("Amber", [Vector3(face_x.call(iz) - 2.0, s * 19.5, iz), Vector3(face_x.call(iz) - 0.5, s * 20.5, iz)], Vector3(1, 0, 0), [0.8, 0.8], [1.2, 1.2], 2.5, 10)
	# steering neck up to the bars
	loft(paint, [Vector3(53.5, 0, 100), Vector3(51.5, 0, 106), Vector3(49.5, 0, 110)], Vector3(0, 1, 0), [10, 8.5, 7.5], [5.5, 5, 4.5], 3.0, 16)

	# --- fork, disc brake and a chunky mudguard ------------------------------------------
	for s in [-1.0, 1.0]:
		rod("DarkMetal", Vector3(54, s * 7.5, 92), Vector3(61, s * 7.5, 55), 2.4, 12)
		rod("Trim", Vector3(61, s * 7.5, 57), Vector3(WB_F, s * 7.5, RW), 3.0, 12)
	var fender := []; var fw := []; var fh := []
	for k in 7:
		var an := deg_to_rad(lerpf(25.0, 150.0, k / 6.0))
		fender.append(Vector3(WB_F + cos(an) * (RW + 4.5), 0, RW + sin(an) * (RW + 4.5)))
		fw.append(8.5 if k > 0 and k < 6 else 7.0)
		fh.append(1.6)
	loft(paint, fender, Vector3(0, 1, 0), fw, fh, 4.0, 16)

	# --- handlebar: exposed black bar on a small cover, round mirrors ------------------
	loft("Trim", [Vector3(49, -11, 112), Vector3(48.5, 0, 114.5), Vector3(49, 11, 112)], Vector3(1, 0, 0), [4.0, 7.0, 4.0], [3.0, 4.5, 3.0], 3.0, 16)
	loft("Glass", [Vector3(46.5, -6, 117), Vector3(46.5, 6, 117)], Vector3(1, 0, 0), [3.5, 3.5], [0.4, 0.4], 4.0, 12)
	rod("Trim", Vector3(47, -30, 114), Vector3(47, 30, 114), 1.6, 10)
	for s in [-1.0, 1.0]:
		rod("Rubber", Vector3(47, s * 27, 114), Vector3(47, s * 37, 114.5), 2.1, 12)
		rod("Chrome", Vector3(47, s * 37, 114.5), Vector3(47, s * 38.5, 114.5), 1.9, 10)
		rod("Chrome", Vector3(51, s * 25, 115), Vector3(52, s * 35, 113.5), 0.7, 6)
		loft("Trim", [Vector3(47, s * 23.5, 114), Vector3(47, s * 27, 114)], Vector3(1, 0, 0), [3.2, 3.2], [2.8, 2.8], 3.0, 10)
		rod("Trim", Vector3(46, s * 19, 116), Vector3(44, s * 23, 126), 0.7, 8)
		rod("Trim", Vector3(44, s * 23, 126), Vector3(42.5, s * 27.5, 130.5), 0.7, 8)
		loft("Trim", [Vector3(43.2, s * 29, 135), Vector3(42.0, s * 29, 135)], Vector3(0, 1, 0), [6.3, 6.3], [6.3, 6.3], 2.0, 24)
		loft("Chrome", [Vector3(41.7, s * 29, 135), Vector3(41.5, s * 29, 135)], Vector3(0, 1, 0), [5.6, 5.6], [5.6, 5.6], 2.0, 24)
		# folding passenger pegs
		loft("Trim", [Vector3(-28, s * 18.0, 33), Vector3(-36, s * 18.5, 33.5)], Vector3(0, 0, 1), [2.4, 2.4], [1.2, 1.2], 3.0, 8)

	# --- drive: black swing arm with the belt cover on the left, rear shock, hub ----------
	loft("Trim", [Vector3(-66, -12.5, RW), Vector3(-58, -13.5, RW + 1.0), Vector3(-36, -14.0, RW + 3.0), Vector3(-18, -12.5, RW + 4.0), Vector3(-12, -10.5, RW + 4.0)],
		Vector3(0, 0, 1), [4, 7.5, 8.5, 7.5, 4], [2.2, 3.0, 3.2, 3.0, 2.2], 4.0, 16)
	loft("DarkMetal", [Vector3(WB_R, 5.5, RW), Vector3(WB_R, 7.5, RW)], Vector3(1, 0, 0), [10.0, 10.0], [10.0, 10.0], 2.0, 24)
	for s in [-1.0, 1.0]:
		rod("Chrome", Vector3(-68, s * 13.0, RW + 5.0), Vector3(-76, s * 13.0, 50), 1.0, 8)
		rod("Spring", Vector3(-68.8, s * 13.0, RW + 8.0), Vector3(-75, s * 13.0, 46), 1.9, 10)
	# side stand on the left, centre stand tucked up
	rod("DarkMetal", Vector3(-14, -12, 20), Vector3(-20, -24, 1), 1.2, 8)
	rod("DarkMetal", Vector3(-30, -10, 18), Vector3(-34, 10, 18), 1.0, 8)

static func sec_round(w: float) -> float:
	return w * 0.55

# ==========================================================================================
# 3/4 open-face helmet (半罩/四分之三罩): a shell over the top, back and sides down past the ears,
# open at the face, a padded liner inside, a rubber edge round the opening, a smoked flip-up
# shield on two side pivots, and the chin strap hanging loose. Sizes in cm, local frame:
# forward = -Z (Godot), up = +Y, origin at the bottom of the shell's centre.
# ==========================================================================================

const HELMET_PAINTS := [
	[Color(0.86, 0.86, 0.84), 0.18],   # white
	[Color(0.03, 0.03, 0.035), 0.5],   # matte black
	[Color(0.55, 0.04, 0.04), 0.15],   # red
	[Color(0.85, 0.65, 0.08), 0.2],    # yellow
	[Color(0.25, 0.33, 0.42), 0.3],    # slate blue
]
static var _helmets := {}

## Lowest elevation (degrees) the shell reaches at an azimuth (0 = straight ahead, 180 = back).
static func _helmet_edge(az: float) -> float:
	var a := absf(wrapf(az, -180.0, 180.0))
	if a < 55.0:
		return 12.0 + 4.0 * cos(deg_to_rad(a * 3.2))          # the brow over the face opening
	if a < 92.0:
		var t := smoothstep(55.0, 92.0, a)
		return lerpf(11.5, -40.0, sqrt(t))                     # down the cheek, over the ear to the jaw
	return lerpf(-36.0, -30.0, smoothstep(98.0, 180.0, a))    # the back, down to the nape

static func _shell(st: SurfaceTool, rx: float, ry: float, rz: float, inside: bool, edge_lift: float) -> void:
	var nu := 48
	var nv := 16
	var pts := []
	for i in nu + 1:
		var az := 360.0 * i / nu
		var e0 := _helmet_edge(az) + edge_lift
		var row := []
		for j in nv + 1:
			var el := deg_to_rad(lerpf(e0, 90.0, float(j) / nv))
			var a := deg_to_rad(az)
			# slightly egg-shaped: longer at the back, fuller at the crown
			var back := 1.0 + 0.06 * maxf(-cos(a), 0.0)
			var p := Vector3(sin(a) * cos(el) * ry, sin(el) * rz, -cos(a) * cos(el) * rx * back) * 0.01
			row.append(p)
		pts.append(row)
	for i in nu:
		for j in nv:
			var q := [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1]]
			var c: Vector3 = (q[0] + q[2]) * 0.5
			var q0: Vector3 = q[0]
			var n: Vector3 = (q[1] - q0).cross(q[3] - q0)
			var flip: bool = (n.dot(c) > 0.0) != inside
			for tri in ([[0, 1, 2], [0, 2, 3]] if not flip else [[0, 2, 1], [0, 3, 2]]):
				for k in tri:
					var v: Vector3 = q[k]
					var nn := Vector3(v.x / (rx * rx), v.y / (rz * rz), v.z / (rx * rx)).normalized()
					st.set_normal(-nn if inside else nn)
					st.set_uv(Vector2.ZERO)
					st.add_vertex(v)

## A strip of the shell between two azimuths, from the edge over the crown (decals, stripes).
static func _band(st: SurfaceTool, rx: float, ry: float, rz: float, az0: float, az1: float) -> void:
	var nv := 18
	for j in nv:
		for pair in [[az0, az1]]:
			var e0a := _helmet_edge(pair[0]) + 2.0
			var e0b := _helmet_edge(pair[1]) + 2.0
			var q := []
			for c in [[pair[0], e0a, j], [pair[1], e0b, j], [pair[1], e0b, j + 1], [pair[0], e0a, j + 1]]:
				var a := deg_to_rad(c[0])
				var el := deg_to_rad(lerpf(c[1], 88.0, float(c[2]) / nv))
				var back := 1.0 + 0.06 * maxf(-cos(a), 0.0)
				q.append(Vector3(sin(a) * cos(el) * ry, sin(el) * rz, -cos(a) * cos(el) * rx * back) * 0.01)
			var q0: Vector3 = q[0]
			var n: Vector3 = (q[1] - q0).cross(q[3] - q0)
			var order := [0, 2, 1, 0, 3, 2] if n.dot(q0) > 0.0 else [0, 1, 2, 0, 2, 3]
			for k in order:
				var v: Vector3 = q[k]
				st.set_normal(v.normalized())
				st.set_uv(Vector2.ZERO)
				st.add_vertex(v)

static func _rim(st: SurfaceTool, rx: float, ry: float, rz: float, t: float) -> void:
	# the rubber edge: a tube following the shell's lower edge
	var nu := 64
	var ring := []
	for i in nu + 1:
		var az := 360.0 * i / nu
		var el := deg_to_rad(_helmet_edge(az))
		var a := deg_to_rad(az)
		var back := 1.0 + 0.06 * maxf(-cos(a), 0.0)
		ring.append(Vector3(sin(a) * cos(el) * (ry - t * 0.5), sin(el) * (rz - t * 0.5), -cos(a) * cos(el) * (rx - t * 0.5) * back) * 0.01)
	var r := t * 0.6 * 0.01
	for i in nu:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[i + 1]
		var d := (b - a).normalized()
		var s1 := d.cross(a.normalized()).normalized()
		var s2 := d.cross(s1).normalized()
		for k in 8:
			var t0 := TAU * k / 8.0
			var t1 := TAU * (k + 1) / 8.0
			var o0 := s1 * cos(t0) + s2 * sin(t0)
			var o1 := s1 * cos(t1) + s2 * sin(t1)
			for v in [[a, o0], [b, o0], [b, o1], [a, o0], [b, o1], [a, o1]]:
				st.set_normal(v[1])
				st.set_uv(Vector2.ZERO)
				st.add_vertex(v[0] + v[1] * r)

static func helmet_mesh(paint: int) -> ArrayMesh:
	paint = paint % HELMET_PAINTS.size()
	if _helmets.has(paint):
		return _helmets[paint]
	var am := ArrayMesh.new()
	var RX := 15.4
	var RY := 12.5
	var RZ := 13.6
	var mats := {}
	var shell := StandardMaterial3D.new()
	shell.albedo_color = HELMET_PAINTS[paint][0]
	shell.roughness = HELMET_PAINTS[paint][1]
	shell.clearcoat_enabled = HELMET_PAINTS[paint][1] < 0.3
	shell.clearcoat = 1.0
	shell.clearcoat_roughness = 0.06
	var liner := StandardMaterial3D.new()
	liner.albedo_color = Color(0.05, 0.05, 0.055)
	liner.roughness = 0.95
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.02, 0.02, 0.02)
	rubber.roughness = 0.75
	var visor := StandardMaterial3D.new()
	visor.albedo_color = Color(0.12, 0.12, 0.14, 0.55)
	visor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visor.roughness = 0.02
	visor.metallic = 0.3
	visor.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.7, 0.7, 0.72)
	metal.metallic = 1.0
	metal.roughness = 0.25
	# shell outside, liner inside
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell(st, RX, RY, RZ, false, 0.0)
	st.set_material(shell)
	st.commit(am)
	# a contrasting stripe over the crown, front to back
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.04, 0.04, 0.045) if paint != 1 else Color(0.8, 0.8, 0.78)
	stripe.roughness = 0.3
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for half in [[0.0, 1.0], [180.0, -1.0]]:
		for side in [-1.0, 1.0]:
			_band(st, RX + 0.12, RY + 0.12, RZ + 0.12, half[0] + side * 4.0, half[0] + side * 9.0)
	st.set_material(stripe)
	st.commit(am)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell(st, RX - 1.6, RY - 1.6, RZ - 1.6, true, 0.0)
	st.set_material(liner)
	st.commit(am)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rim(st, RX, RY, RZ, 1.6)
	st.set_material(rubber)
	st.commit(am)
	# smoked shield over the face opening, pivoting at the temples, flipped half up
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tilt := deg_to_rad(-22.0)
	var vr := [RX + 1.4, RY + 1.4, RZ + 1.4]
	var nu := 24
	var nv := 8
	var grid := []
	for i in nu + 1:
		var az := deg_to_rad(lerpf(-86.0, 86.0, float(i) / nu))
		var row := []
		for j in nv + 1:
			var el := deg_to_rad(lerpf(-34.0, 22.0, float(j) / nv))
			var p := Vector3(sin(az) * cos(el) * vr[1], sin(el) * vr[2], -cos(az) * cos(el) * vr[0]) * 0.01
			p = Basis(Vector3.RIGHT, tilt) * p
			row.append(p)
		grid.append(row)
	for i in nu:
		for j in nv:
			for k in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var v: Vector3 = grid[k[0]][k[1]]
				st.set_normal(v.normalized())
				st.set_uv(Vector2.ZERO)
				st.add_vertex(v)
	st.set_material(visor)
	st.commit(am)
	# pivots, and the strap with its D-rings
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		var c := Vector3(s * (RY + 1.5) * 0.01, 0.0, -0.02)
		_disc(st, c, Vector3(s, 0, 0), 0.016, 0.006)
	st.set_material(metal)
	st.commit(am)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		var top := Vector3(s * (RY - 1.0) * 0.01, -0.045, 0.01)
		var bot := Vector3(s * 0.05, -0.17, 0.03)
		_strap(st, top, bot, 0.011)
	st.set_material(rubber)
	st.commit(am)
	_helmets[paint] = am
	return am

static func _disc(st: SurfaceTool, c: Vector3, n: Vector3, r: float, h: float) -> void:
	var u := n.cross(Vector3.UP).normalized()
	var v := n.cross(u).normalized()
	for k in 16:
		var a0 := TAU * k / 16.0
		var a1 := TAU * (k + 1) / 16.0
		var p0 := c + (u * cos(a0) + v * sin(a0)) * r
		var p1 := c + (u * cos(a1) + v * sin(a1)) * r
		for p in [c + n * h, p0 + n * h, p1 + n * h]:
			st.set_normal(n); st.set_uv(Vector2.ZERO); st.add_vertex(p)
		for p in [p0, p0 + n * h, p1 + n * h, p0, p1 + n * h, p1]:
			st.set_normal((p - c).slide(n).normalized()); st.set_uv(Vector2.ZERO); st.add_vertex(p)

static func _strap(st: SurfaceTool, a: Vector3, b: Vector3, w: float) -> void:
	var d := (b - a)
	var side := d.cross(Vector3.FORWARD).normalized() * w * 0.5
	if side.length() < 0.001:
		side = Vector3(w * 0.5, 0, 0)
	var n := d.cross(side).normalized()
	for p in [a - side, b - side, b + side, a - side, b + side, a + side]:
		st.set_normal(n); st.set_uv(Vector2.ZERO); st.add_vertex(p)
	for p in [a - side, b + side, b - side, a - side, a + side, b + side]:
		st.set_normal(-n); st.set_uv(Vector2.ZERO); st.add_vertex(p)

## A helmet left with a parked scooter: on the seat, or hooked on the mirror by its strap.
## Position in the scooter's own plan cm; returns the node.
static func place_helmet(scooter_node: Node3D, paint: int, on_seat: bool, rng: RandomNumberGenerator) -> MeshInstance3D:
	var h := MeshInstance3D.new()
	h.mesh = helmet_mesh(paint)
	scooter_node.add_child(h)
	if on_seat:
		var fx := rng.randf_range(-62.0, -38.0)
		# the shell's lowest point is the nape, 30 degrees below its widest; sitting upright it rests on its edge
		h.position = P(fx, rng.randf_range(-3.0, 3.0), seat_top(fx) + 12.4 * sin(deg_to_rad(36.0)) - 0.3)
		h.rotation = Vector3(0, rng.randf_range(-PI, PI), 0)
	else:
		# hanging from the right mirror stalk by its strap, face down a little
		h.position = P(42.5, -24.0, 112.0)
		h.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(80.0), deg_to_rad(8.0))
	return h

## A parked scooter node: plan position (cm), facing +plan x when dir > 0.
static func place(parent: Node3D, pos: Vector3, dir: float, paint: int, on_side_stand: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(paint)
	mi.position = pos
	mi.rotation.y = 0.0 if dir > 0.0 else PI
	if on_side_stand:
		# leaning on the stand, front wheel turned a little
		mi.rotation.z = deg_to_rad(5.5) * (1.0 if dir > 0.0 else 1.0)
		mi.rotation.y += deg_to_rad(4.0)
	parent.add_child(mi)
	return mi
