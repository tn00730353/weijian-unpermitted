extends RefCounted
## A parked 125 cc scooter, the kind lined up under every arcade in Taiwan:
## round rear body over the back wheel, a step-through floor, a tall front apron with the
## headlight in the handlebar cover, alloy wheels, a chrome exhaust on the right and the
## engine and swing arm on the left. One mesh per paint colour, shared by every scooter.
##
## Built in a plan frame, centimetres: fx forward, ly to the rider's left, uz up.
## Godot local space: forward is -Z.

const PAINTS := [
	[Color(0.84, 0.84, 0.82), 0.22, 0.15],   # pearl white
	[Color(0.46, 0.47, 0.49), 0.25, 0.55],   # silver
	[Color(0.02, 0.02, 0.022), 0.55, 0.0],   # matte black
	[Color(0.48, 0.025, 0.03), 0.2, 0.2],    # cherry red
	[Color(0.42, 0.58, 0.7), 0.24, 0.15],    # baby blue
	[Color(0.16, 0.17, 0.18), 0.3, 0.4],     # gunmetal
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
	loft("Alloy", [Vector3(fx, -width * 0.46, uz), Vector3(fx, -width * 0.42, uz), Vector3(fx, width * 0.42, uz), Vector3(fx, width * 0.46, uz)],
		Vector3(1, 0, 0), [rim - 1.0, rim, rim, rim - 1.0], [rim - 1.0, rim, rim, rim - 1.0], 2.0, 28)
	loft("DarkMetal", [Vector3(fx, -width * 0.47, uz), Vector3(fx, width * 0.47, uz)], Vector3(1, 0, 0),
		[rim - 2.2, rim - 2.2], [rim - 2.2, rim - 2.2], 2.0, 28)
	for k in 5:
		var a := TAU * k / 5.0 + 0.3
		for s in [-1.0, 1.0]:
			var ly: float = s * width * 0.38
			var p0 := Vector3(fx + cos(a) * 3.0, ly, uz + sin(a) * 3.0)
			var p1 := Vector3(fx + cos(a) * (rim - 2.0), ly, uz + sin(a) * (rim - 2.0))
			rod("Alloy", p0, p1, 1.5, 6)
	rod("Alloy", Vector3(fx, -width * 0.5, uz), Vector3(fx, width * 0.5, uz), 3.8, 12)
	if front:
		# brake disc on the left, calliper behind it
		loft("Chrome", [Vector3(fx, -width * 0.52, uz), Vector3(fx, -width * 0.56, uz)], Vector3(1, 0, 0), [10.5, 10.5], [10.5, 10.5], 2.0, 24)
		loft("DarkMetal", [Vector3(fx - 7, -width * 0.62, uz + 6), Vector3(fx - 10, -width * 0.62, uz + 1)], Vector3(0, 1, 0), [2.0, 2.0], [3.5, 3.5], 3.0, 10)

func _build(paint: String) -> void:
	var WB_R := -62.0
	var WB_F := 66.0
	var RW := 25.0
	wheel(WB_R, RW, RW, 11.0, false)
	wheel(WB_F, RW, RW, 10.0, true)

	# rear body: round tail over the back wheel, tapering forward under the seat
	loft(paint, [Vector3(-104, 0, 66), Vector3(-99, 0, 64), Vector3(-90, 0, 63), Vector3(-72, 0, 62), Vector3(-50, 0, 60),
			Vector3(-30, 0, 57), Vector3(-16, 0, 52), Vector3(-8, 0, 46)],
		Vector3(0, 1, 0), [3, 11, 16, 18.5, 18.5, 17, 14.5, 10], [3, 10, 14.5, 16, 16, 15, 13, 9], 2.6, 22)
	# side vents / trim line along the body
	loft("Trim", [Vector3(-86, 0, 53), Vector3(-80, 0, 52.5), Vector3(-40, 0, 50.5), Vector3(-26, 0, 48)],
		Vector3(0, 1, 0), [1, 18.9, 18.4, 1], [0.8, 1.4, 1.4, 0.8], 2.0, 18)
	# side covers under the seat, down to the floorboard, as on every real scooter
	loft(paint, [Vector3(-48, 0, 41), Vector3(-40, 0, 40), Vector3(-24, 0, 37), Vector3(-12, 0, 34.5), Vector3(-5, 0, 33)],
		Vector3(0, 1, 0), [12, 15.5, 16.5, 16, 14], [6, 9, 9.5, 7.5, 4], 3.0, 20)
	# a thin pinstripe along the side panel
	loft("Trim", [Vector3(-96, 0, 58.5), Vector3(-80, 0, 57.5), Vector3(-50, 0, 55.5), Vector3(-26, 0, 51)],
		Vector3(0, 1, 0), [1, 18.7, 18.5, 1], [0.4, 0.5, 0.5, 0.4], 2.0, 18)
	# two-step seat
	loft("Seat", [Vector3(-98, 0, 79), Vector3(-94, 0, 81.5), Vector3(-80, 0, 82.5), Vector3(-60, 0, 81), Vector3(-44, 0, 78.5),
			Vector3(-28, 0, 78), Vector3(-17, 0, 76.5), Vector3(-12, 0, 74)],
		Vector3(0, 1, 0), [6, 12, 14.5, 15.5, 16.5, 16.5, 14, 8], [2, 4.2, 4.8, 4.6, 4.5, 4.5, 4.0, 2.5], 3.2, 22)
	# chrome grab rail around the back of the seat
	for s in [-1.0, 1.0]:
		rod("Trim", Vector3(-66, s * 16.5, 74), Vector3(-92, s * 13.5, 76), 1.6)
	rod("Trim", Vector3(-92, -13.5, 76), Vector3(-92, 13.5, 76), 1.6)
	# tail light and indicators
	loft("Tail", [Vector3(-104.5, 0, 66), Vector3(-104, 0, 66), Vector3(-101.5, 0, 66)], Vector3(0, 1, 0), [2, 9, 9], [1, 2.6, 2.6], 3.0, 16)
	for s in [-1.0, 1.0]:
		loft("Amber", [Vector3(-101, s * 11, 61), Vector3(-99, s * 13, 61)], Vector3(0, 0, 1), [1.6, 1.6], [2.2, 2.2], 2.5, 10)
	# rear fender and number plate (Taiwan: white plate, black letters, under the tail)
	loft("Trim", [Vector3(-80, 0, 52), Vector3(-92, 0, 47), Vector3(-101, 0, 40), Vector3(-106, 0, 33)], Vector3(0, 1, 0),
		[7, 7, 7, 7], [1, 1, 1, 1], 4.0, 12)
	loft("Plate", [Vector3(-106.5, 0, 38), Vector3(-106.8, 0, 26)], Vector3(0, 1, 0), [10.5, 10.5], [0.3, 0.3], 6.0, 12)
	for k in 6:
		var ly := -7.5 + k * 3.0 + (1.0 if k >= 3 else 0.0)
		loft("PlateInk", [Vector3(-107.0, ly, 35.5), Vector3(-107.0, ly, 28.5)], Vector3(0, 1, 0), [0.9, 0.9], [0.15, 0.15], 4.0, 8)

	# floorboard with its dark rubber mat, and the frame cover underneath
	loft("Trim", [Vector3(-14, 0, 31), Vector3(-10, 0, 32), Vector3(30, 0, 32), Vector3(38, 0, 31)], Vector3(0, 1, 0),
		[16, 17.5, 17.5, 16], [2.5, 3.2, 3.2, 2.5], 4.0, 18)
	loft(paint, [Vector3(-18, 0, 25), Vector3(-12, 0, 25), Vector3(28, 0, 24), Vector3(36, 0, 25)], Vector3(0, 1, 0),
		[14, 16.5, 16.5, 14], [3, 5, 5, 3], 3.0, 18)
	loft("Trim", [Vector3(-10, 0, 17), Vector3(26, 0, 16)], Vector3(0, 1, 0), [9, 9], [3, 3], 3.0, 14)

	# front apron and the black inner leg shield behind it, up to the handlebar
	loft(paint, [Vector3(38, 0, 26), Vector3(41, 0, 32), Vector3(44, 0, 50), Vector3(47, 0, 70), Vector3(50, 0, 88), Vector3(52, 0, 98), Vector3(52.5, 0, 102)],
		Vector3(0, 1, 0), [16, 19, 21.5, 22, 20, 16, 10], [6, 9, 10.5, 11, 10, 8.5, 5], 2.4, 22)
	loft("Trim", [Vector3(33, 0, 30), Vector3(34, 0, 50), Vector3(37, 0, 72), Vector3(40, 0, 90), Vector3(42, 0, 96)],
		Vector3(0, 1, 0), [17, 20.5, 21, 19, 14], [3, 4, 4, 4, 3], 3.0, 20)
	# steering neck: the apron runs up into the handlebar cover, no gap
	loft(paint, [Vector3(51, 0, 96), Vector3(50, 0, 103), Vector3(48.5, 0, 108), Vector3(47.5, 0, 111)],
		Vector3(0, 1, 0), [11, 9.5, 8.5, 8], [7, 6.5, 6, 6], 2.6, 16)
	# daytime running light, a shallow V on the face of the apron, and the maker's badge
	loft("Lens", [Vector3(60.0, -14, 92), Vector3(59.5, -7, 86.5), Vector3(59.2, 0, 83.5), Vector3(59.5, 7, 86.5), Vector3(60.0, 14, 92)],
		Vector3(1, 0, 0), [0.5, 0.6, 0.6, 0.6, 0.5], [0.8, 1.4, 1.5, 1.4, 0.8], 2.0, 10)
	loft("Chrome", [Vector3(59.2, -4.5, 74), Vector3(59.3, 0, 74.3), Vector3(59.2, 4.5, 74)], Vector3(1, 0, 0), [0.4, 0.5, 0.4], [1.0, 1.4, 1.0], 2.0, 10)
	# glovebox hook
	rod("Trim", Vector3(37, -2, 82), Vector3(33, 2, 80), 0.8, 6)

	# fork legs down to the axle, front mudguard over the wheel
	for s in [-1.0, 1.0]:
		rod("DarkMetal", Vector3(54, s * 7.5, 90), Vector3(WB_F, s * 7.5, RW), 2.4, 10)
	var fender := []
	var fw := []
	var fh := []
	for k in 7:
		var a := deg_to_rad(lerpf(30.0, 150.0, k / 6.0))
		fender.append(Vector3(WB_F + cos(a) * 30.0, 0, RW + sin(a) * 30.0))
		fw.append(7.5 if k > 0 and k < 6 else 6.0)
		fh.append(1.3)
	loft(paint, fender, Vector3(0, 1, 0), fw, fh, 3.0, 14)

	# handlebar cover with the headlight in front and the speedo facing you
	loft(paint, [Vector3(48, -30, 110), Vector3(48, -26, 111), Vector3(47, -12, 113), Vector3(47, 0, 113.5),
			Vector3(47, 12, 113), Vector3(48, 26, 111), Vector3(48, 30, 110)],
		Vector3(1, 0, 0), [3, 6, 10, 12, 10, 6, 3], [3, 5, 7.5, 8.5, 7.5, 5, 3], 2.4, 18)
	loft("Lens", [Vector3(55.5, -16, 109), Vector3(58.5, -12, 109.8), Vector3(59.8, 0, 110.5), Vector3(58.5, 12, 109.8), Vector3(55.5, 16, 109)],
		Vector3(1, 0, 0), [0.6, 2.4, 2.8, 2.4, 0.6], [2.0, 4.6, 5.6, 4.6, 2.0], 2.2, 16)
	loft("Chrome", [Vector3(55.0, -16.5, 109), Vector3(58.0, -12.5, 109.8), Vector3(59.3, 0, 110.5), Vector3(58.0, 12.5, 109.8), Vector3(55.0, 16.5, 109)],
		Vector3(1, 0, 0), [0.4, 2.2, 2.6, 2.2, 0.4], [2.4, 5.2, 6.2, 5.2, 2.4], 2.2, 16)
	loft("Glass", [Vector3(41, -8, 119), Vector3(41.5, 0, 120), Vector3(41, 8, 119)], Vector3(1, 0, 0), [2, 4, 2], [1.5, 3, 1.5], 3.0, 12)
	for s in [-1.0, 1.0]:
		# grips, levers, bar ends
		rod("Rubber", Vector3(46, s * 27, 112), Vector3(46, s * 36, 112.5), 2.0, 10)
		rod("Chrome", Vector3(46, s * 36, 112.5), Vector3(46, s * 37.5, 112.5), 1.8, 8)
		rod("DarkMetal", Vector3(50, s * 26, 113), Vector3(51, s * 35, 112), 0.6, 6)
		# brake fluid cup and switch housings by the grips
		loft("Trim", [Vector3(46, s * 24.5, 112), Vector3(46, s * 27, 112)], Vector3(1, 0, 0), [3.0, 3.0], [2.6, 2.6], 2.8, 10)
		# mirror stalks and heads
		rod("Chrome", Vector3(44, s * 21, 116), Vector3(42, s * 26, 128), 0.6, 6)
		loft("Trim", [Vector3(42, s * 21, 129), Vector3(42, s * 27, 130), Vector3(42, s * 33, 129.5)], Vector3(1, 0, 0),
			[1.0, 2.2, 1.0], [2.5, 4.5, 3], 2.5, 12)
		loft("Chrome", [Vector3(40.7, s * 22, 129), Vector3(40.6, s * 27, 130), Vector3(40.7, s * 32, 129.5)], Vector3(1, 0, 0),
			[0.2, 0.3, 0.2], [2.0, 3.8, 2.4], 2.5, 12)
		# passenger footpegs, folded up against the body
		loft("Trim", [Vector3(-26, s * 17.5, 31), Vector3(-34, s * 18, 31.5)], Vector3(0, 0, 1), [2.4, 2.4], [1.2, 1.2], 3.0, 8)
		# front indicators on the apron
		loft("Amber", [Vector3(52, s * 17, 98), Vector3(53, s * 20, 97)], Vector3(1, 0, 0), [1.2, 1.2], [2.0, 2.0], 2.5, 10)

	# engine and swing arm on the left, CVT cover, rear shock
	loft("DarkMetal", [Vector3(-70, -11, 26), Vector3(-62, -12, 26), Vector3(-40, -13, 28), Vector3(-22, -12, 30), Vector3(-15, -10, 31)],
		Vector3(0, 0, 1), [3, 7, 9, 8, 4], [3, 4, 5, 5, 3], 2.5, 14)
	# the big CVT cover from the front pulley back to the rear axle, and the air box above it
	loft("Alloy", [Vector3(-68, -15, 26), Vector3(-62, -16.5, 27.5), Vector3(-44, -17.5, 30), Vector3(-26, -16.5, 31.5), Vector3(-14, -14.5, 30)],
		Vector3(0, 0, 1), [5, 9.5, 10.5, 9, 5], [1.5, 2.6, 3.0, 2.6, 1.5], 2.8, 16)
	loft("Trim", [Vector3(-56, -12, 39), Vector3(-44, -13, 40), Vector3(-30, -12, 39)], Vector3(0, 0, 1), [3, 4.5, 3], [3, 4, 3], 3.0, 12)
	# rear brake drum on the right, behind the exhaust
	loft("DarkMetal", [Vector3(WB_R, 5.6, RW), Vector3(WB_R, 7.4, RW)], Vector3(1, 0, 0), [8.5, 8.5], [8.5, 8.5], 2.0, 20)
	rod("Chrome", Vector3(-70, -12, 30), Vector3(-76, -12, 52), 1.6, 8)
	rod("Rubber", Vector3(-70.5, -12, 34), Vector3(-75, -12, 48), 2.4, 10)
	# exhaust on the right with its heat shield
	rod("DarkMetal", Vector3(-22, 6, 20), Vector3(-40, 13, 22), 2.2, 8)
	loft("Chrome", [Vector3(-40, 14, 23), Vector3(-44, 15, 24.5), Vector3(-80, 15.5, 33), Vector3(-90, 15, 36), Vector3(-91, 15, 36.2)],
		Vector3(0, 0, 1), [2, 5, 5.2, 4, 2], [2, 5, 5.2, 4, 2], 2.0, 14)
	loft("Trim", [Vector3(-50, 20, 28), Vector3(-75, 20.8, 33)], Vector3(0, 0, 1), [4.5, 4.5], [0.6, 0.6], 3.0, 10)
	# side stand on the left, centre stand tucked up
	rod("DarkMetal", Vector3(-14, -12, 20), Vector3(-20, -24, 1), 1.2, 8)
	rod("DarkMetal", Vector3(-30, -10, 18), Vector3(-34, 10, 18), 1.0, 8)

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
