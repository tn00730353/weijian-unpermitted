extends RefCounted
## The small things of the flats no free model gets right, modelled here: each function draws one
## into a MeshBuilder in its own space (metres, standing on y = 0, front at +Z), and
## building.gd _built() stands it in a room as something 互動 can pick up or look at.

## 皮球: the striped rubber ball every child had, r metres.
static func ball(b: MeshBuilder, r: float = 0.045) -> void:
	b.ball(["PaintRed", "PaintWhite", "CurtainBlue", "PaintWhite", "PlasticYellow", "PaintWhite", "PaintWhite"], Vector3(0, r, 0), r, 6)
	b.cyl("Rubber", Vector3(0, 2.0 * r - 0.0015, 0), Vector3(0, 2.0 * r + 0.0008, 0), 0.0035, 10)   # the valve

static func _rb(b: MeshBuilder, key: String, lo: Vector3, hi: Vector3, r: float) -> void:
	# a box with its four upright corners and its top edges rounded, for toys and tins
	var c := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
	var hx := (hi.x - lo.x) * 0.5
	var hz := (hi.z - lo.z) * 0.5
	var P: Array = []
	var h := hi.y - lo.y
	for sec: Array in [[0.0, 0.0], [h - r, 0.0], [h - r * 0.3, r * 0.3], [h, r]]:
		P.append(_ring(c + Vector3(0, sec[0], 0), hx - sec[1], hz - sec[1], r, 6))
	b._grid_uv(key, P, c + Vector3(0, h * 0.5, 0), Vector3.RIGHT, Vector3.BACK, 1.0 / b.lib.tile(key))
	b.cap(key, P[-1], Vector3.UP)
	b.cap(key, P[0], Vector3.DOWN)

## A rectangle's outline with round corners, sub points a corner.
static func _ring(c: Vector3, hx: float, hz: float, r: float, sub: int) -> Array:
	r = minf(r, minf(hx, hz))
	var out: Array = []
	for q in 4:
		var sx := 1.0 if q in [0, 3] else -1.0
		var sz := 1.0 if q in [0, 1] else -1.0
		for i in sub:
			var a := (q + float(i) / (sub - 1)) * PI * 0.5
			out.append(c + Vector3(sx * (hx - r) + cos(a) * r, 0, sz * (hz - r) + sin(a) * r))
	return out

## 鐵皮玩具車: a pressed-tin lorry, blue cab, red tipper body, on black rubber wheels, facing +Z.
static func toy_truck(b: MeshBuilder) -> void:
	b.box("Black", Vector3(-0.036, 0.022, -0.1), Vector3(0.036, 0.034, 0.1))                     # the chassis
	# the cab: bonnet, cabin, roof
	_rb(b, "PlasticBlue", Vector3(-0.042, 0.032, 0.058), Vector3(0.042, 0.062, 0.108), 0.012)
	_rb(b, "PlasticBlue", Vector3(-0.044, 0.032, 0.014), Vector3(0.044, 0.1, 0.064), 0.012)
	# glass: the windscreen, a window in each door, a back window
	b.quad("Glass", Vector3(0, 0.077, 0.0646), 0.068, 0.026, Vector3.BACK)
	b.box("PaintWhite", Vector3(-0.036, 0.0635, 0.0640), Vector3(0.036, 0.0905, 0.0645))
	b.box("Black", Vector3(-0.033, 0.066, 0.0642), Vector3(0.033, 0.088, 0.0652))
	for sx: float in [-1.0, 1.0]:
		b.box("Black", Vector3(minf(sx * 0.0438, sx * 0.0446), 0.066, 0.024), Vector3(maxf(sx * 0.0438, sx * 0.0446), 0.088, 0.054))
		b.lathe("Chrome", Vector3(sx * 0.028, 0.048, 0.107), Vector3.BACK, [[0.0, 0.0], [0.008, 0.0], [0.008, 0.003], [0.006, 0.0045], [0.0, 0.005]], 12)
	b.box("Chrome", Vector3(-0.016, 0.04, 0.108), Vector3(0.016, 0.054, 0.1095))                 # the grille
	for k in 3:
		b.box("Black", Vector3(-0.014, 0.0425 + k * 0.004, 0.1094), Vector3(0.014, 0.0445 + k * 0.004, 0.11))
	b.box("Chrome", Vector3(-0.045, 0.028, 0.108), Vector3(0.045, 0.036, 0.113))                  # the bumper
	# the tipper: a floor and four walls you can see into, ribs down its sides
	b.box("PlasticRed", Vector3(-0.047, 0.038, -0.112), Vector3(0.047, 0.043, 0.006))
	for sx: float in [-1.0, 1.0]:
		b.box("PlasticRed", Vector3(sx * 0.0455 - 0.0015, 0.043, -0.112), Vector3(sx * 0.0455 + 0.0015, 0.08, 0.006))
		for k in 4:
			b.box("PlasticYellow", Vector3(sx * 0.048 - 0.0012, 0.043, -0.104 + k * 0.032), Vector3(sx * 0.048 + 0.0012, 0.08, -0.100 + k * 0.032))
	b.box("PlasticRed", Vector3(-0.047, 0.043, -0.112), Vector3(0.047, 0.08, -0.109))
	b.box("PlasticRed", Vector3(-0.047, 0.043, 0.003), Vector3(0.047, 0.092, 0.006))
	# wheels: tyre, hub, axle
	for z: float in [-0.082, -0.05, 0.07]:
		b.cyl("Steel", Vector3(-0.044, 0.02, z), Vector3(0.044, 0.02, z), 0.002, 6)
		for sx: float in [-1.0, 1.0]:
			b.lathe("Rubber", Vector3(sx * 0.03, 0.02, z), Vector3(sx, 0, 0), [[0.0, 0.0], [0.018, 0.0], [0.02, 0.003], [0.02, 0.013], [0.018, 0.016], [0.012, 0.016], [0.0, 0.014]], 18)
			b.lathe("PaintWhite", Vector3(sx * 0.0445, 0.02, z), Vector3(sx, 0, 0), [[0.0, 0.0], [0.011, 0.0], [0.01, 0.002], [0.004, 0.0035], [0.0, 0.0038]], 14)

## 書包: the khaki canvas satchel of a 國小, its flap buckled down, the strap fallen beside it.
static func satchel(b: MeshBuilder) -> void:
	# the body: a soft canvas box, fuller at the bottom, slumped a little
	var P: Array = []
	for sec: Array in [[0.0, 0.145, 0.04], [0.012, 0.155, 0.052], [0.08, 0.158, 0.056], [0.17, 0.153, 0.046], [0.225, 0.148, 0.034], [0.24, 0.142, 0.026]]:
		P.append(_ring(Vector3(0.0, sec[0], 0.0), sec[1], sec[2], 0.024, 6))
	b._grid_uv("Canvas", P, Vector3(0, 0.12, 0), Vector3.RIGHT, Vector3.BACK, 1.0 / b.lib.tile("Canvas"))
	b.cap("Canvas", P[-1], Vector3.UP)
	# the flap over the front: from the back edge, over the top, down to a hand from the bottom
	var prof := [[0.236, -0.03], [0.247, -0.012], [0.248, 0.014], [0.238, 0.036], [0.2, 0.0455], [0.15, 0.054], [0.105, 0.0605], [0.075, 0.0625]]
	for layer: Array in [["Canvas", 0.0, 0.0], ["CurtainRed", 0.0012, 0.0]]:
		if layer[0] == "CurtainRed":
			continue
		var F: Array = []
		for q: Array in prof:
			var row: Array = []
			var taper := 0.0 if float(q[0]) > 0.1 else (0.1 - float(q[0])) * 0.9     # the round corners of the flap
			for i in 13:
				var u := float(i) / 12.0 * 2.0 - 1.0
				row.append(Vector3(u * (0.157 - taper), float(q[0]) + 0.0015 * sin(u * 9.0), float(q[1]) + 0.004 * (1.0 - u * u)))
			F.append(row)
		b.grid_surface(str(layer[0]), F, false, false)
		b.grid_surface(str(layer[0]), F, false, true)
	# the bound edge, two straps with buckles, the badge
	for i in 12:
		var u0 := float(i) / 12.0 * 2.0 - 1.0
		var u1 := float(i + 1) / 12.0 * 2.0 - 1.0
		b.cyl("WoodDark", Vector3(u0 * 0.1345, 0.075 + 0.0015 * sin(u0 * 9.0), 0.0625 + 0.004 * (1.0 - u0 * u0)), Vector3(u1 * 0.1345, 0.075 + 0.0015 * sin(u1 * 9.0), 0.0625 + 0.004 * (1.0 - u1 * u1)), 0.0022, 6)
	for sx: float in [-1.0, 1.0]:
		var x := sx * 0.085
		b.box("RedWood", Vector3(x - 0.011, 0.035, 0.058), Vector3(x + 0.011, 0.135, 0.0665))
		b.box("Chrome", Vector3(x - 0.015, 0.082, 0.0665), Vector3(x + 0.015, 0.087, 0.069))
		b.box("Chrome", Vector3(x - 0.015, 0.058, 0.0665), Vector3(x + 0.015, 0.063, 0.069))
		b.box("Chrome", Vector3(x - 0.015, 0.058, 0.0665), Vector3(x - 0.012, 0.087, 0.069))
		b.box("Chrome", Vector3(x + 0.012, 0.058, 0.0665), Vector3(x + 0.015, 0.087, 0.069))
		b.cyl("Chrome", Vector3(x, 0.06, 0.069), Vector3(x, 0.086, 0.0695), 0.0012, 5)
	b.lathe("PaintWhite", Vector3(0, 0.165, 0.0545), Vector3(0, 0.16, 1.0), [[0.0, 0.0], [0.026, 0.0], [0.026, 0.0012], [0.0, 0.0014]], 20)
	b.lathe("PaintRed", Vector3(0, 0.1652, 0.0558), Vector3(0, 0.16, 1.0), [[0.0, 0.0], [0.019, 0.0], [0.019, 0.0008], [0.0, 0.001]], 5)
	# the shoulder strap: up from one side, slack over the top and down to the floor on the other
	var path := [Vector3(-0.153, 0.2, 0.0), Vector3(-0.17, 0.26, -0.01), Vector3(-0.12, 0.292, -0.03), Vector3(-0.02, 0.27, -0.045),
		Vector3(0.09, 0.262, -0.035), Vector3(0.166, 0.23, -0.01), Vector3(0.176, 0.13, 0.012), Vector3(0.19, 0.03, 0.035), Vector3(0.2, 0.005, 0.09),
		Vector3(0.178, 0.004, 0.13)]
	var curve := Curve3D.new()
	for i in path.size():
		var tan: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) / 6.0
		curve.add_point(path[i], -tan, tan)
	var soft_path: Array = []
	for i in path.size() - 1:
		for q in 5:
			soft_path.append(curve.sample(i, q / 5.0))
	soft_path.append(path[-1])
	for i in soft_path.size() - 1:
		var a: Vector3 = soft_path[i]
		var c: Vector3 = soft_path[i + 1]
		var d := (c - a).normalized()
		var sd := d.cross(Vector3.UP if absf(d.y) < 0.8 else Vector3.BACK).normalized() * 0.013
		if absf(d.y) >= 0.8:
			sd = Vector3(0, 0, 0.013)
		var n := sd.cross(d).normalized()
		b.face("Canvas", a - sd, a + sd, c + sd, c - sd, n, d, Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.5), Vector2(0, 0.5))
		b.face("Canvas", a - sd, a + sd, c + sd, c - sd, -n, d, Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.5), Vector2(0, 0.5))

## 作業簿: an exercise book lying open (the page is T_Homework_D), a pencil across it.
static func homework(b: MeshBuilder, page: String = "Homework") -> void:
	b.box("CurtainBeige", Vector3(-0.187, 0.0, -0.132), Vector3(0.187, 0.002, 0.132))
	# the two leaves rise from the edges and dip into the gutter
	var P: Array = []
	var cols := 24
	for j in 2:
		var row: Array = []
		for i in cols + 1:
			var u := float(i) / cols * 2.0 - 1.0
			var y := 0.0035 + 0.007 * sin(PI * minf(1.0, absf(u) * 1.02)) * (0.6 + 0.4 * absf(u)) if absf(u) > 0.01 else 0.003
			row.append(Vector3(u * 0.183, y, -0.129 + j * 0.258))
		P.append(row)
	for i in cols:
		var a: Vector3 = P[0][i]; var c: Vector3 = P[0][i + 1]; var d: Vector3 = P[1][i + 1]; var e: Vector3 = P[1][i]
		var n := (e - a).cross(c - a).normalized()
		if n.y < 0.0:
			n = -n
		b.face(page, a, c, d, e, n, Vector3.RIGHT, Vector2(float(i) / cols, 0), Vector2(float(i + 1) / cols, 0), Vector2(float(i + 1) / cols, 1), Vector2(float(i) / cols, 1))
		b.face("Paper", Vector3(e.x, 0.002, e.z), Vector3(d.x, 0.002, d.z), d, e, Vector3.BACK, Vector3.RIGHT, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN)
	pencil(b, Vector3(0.03, 0.0135, 0.09), Vector3(0.17, 0.0135, 0.02))
	_rb(b, "PaintWhite", Vector3(0.205, 0.0, -0.03), Vector3(0.245, 0.012, -0.008), 0.003)      # the rubber

static func pencil(b: MeshBuilder, a: Vector3, c: Vector3) -> void:
	var d := (c - a).normalized()
	b.cyl("PaintYellow", a + d * 0.016, c - d * 0.012, 0.0036, 6)
	b.lathe("Straw", a + d * 0.016, -d, [[0.0036, 0.0], [0.001, 0.013]], 6)
	b.lathe("Black", a + d * 0.003, -d, [[0.001, 0.0], [0.0, 0.003]], 6)
	b.cyl("Chrome", c - d * 0.012, c - d * 0.006, 0.0039, 8)
	b.cyl("PlasticPink", c - d * 0.006, c, 0.0036, 8)

## A pair of slippers side by side, toes toward -Z (scares.gd: the red ones that come after you).
static func slipper_pair(b: MeshBuilder, sole: String, bed: String, strap: String) -> void:
	for sd: float in [-1.0, 1.0]:
		slipper(b, Vector3(sd * 0.062, 0, 0), sd, sole, bed, strap)

## One 拖鞋: a shaped sole, thicker at the heel, a footbed worn in the middle, a broad padded band
## over the instep with an open toe. side: +1 the right foot.
static func slipper(b: MeshBuilder, at: Vector3, side: float, sole: String, bed: String, strap: String) -> void:
	var N := 26
	var L := 0.262
	var hw := func(t: float, outer: bool) -> float:
		# half widths from heel (0) to toe (1); the inside of the foot is straighter
		var w := 0.036 + 0.012 * smoothstep(0.3, 0.72, t) - (0.0 if outer else 0.006) * smoothstep(0.2, 0.42, t) * (1.0 - smoothstep(0.42, 0.7, t))
		var tip := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (t - 0.76) / 0.24), 2.0)))
		var heel := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (0.14 - t) / 0.14), 2.0)))
		return w * minf(tip, heel)
	var ring := func(y: Callable, inset: float) -> Array:
		var out: Array = []
		for i in N:
			var t := 0.5 - 0.5 * cos(PI * i / (N - 1))      # closer together round the heel and the toe
			out.append(at + Vector3(side * maxf(0.0, hw.call(t, true) - inset), y.call(t), (0.5 - t) * (L - inset * 2.0)))
		for i in range(N - 1, -1, -1):
			var t := 0.5 - 0.5 * cos(PI * i / (N - 1))
			out.append(at + Vector3(-side * maxf(0.0, hw.call(t, false) - inset), y.call(t), (0.5 - t) * (L - inset * 2.0)))
		return out
	var top := func(t: float) -> float: return 0.026 - 0.011 * smoothstep(0.12, 0.6, t) + 0.004 * smoothstep(0.86, 1.0, t)
	var P := [ring.call(func(_t: float) -> float: return 0.0, 0.004), ring.call(func(_t: float) -> float: return 0.003, 0.0),
		ring.call(func(t: float) -> float: return top.call(t) - 0.003, 0.0), ring.call(top, 0.003)]
	b._grid_uv(sole, P, at + Vector3(0, 0.01, 0), Vector3.RIGHT, Vector3.BACK, 1.0)
	# the footbed, dished under the heel and the ball of the foot
	var R: Array = [P[-1]]
	for q: float in [0.7, 0.35, 0.0]:
		var row: Array = []
		for i in 2 * N:
			var p0: Vector3 = (P[-1][i] as Vector3) - at
			row.append(at + Vector3(p0.x * q, p0.y - 0.0035 * (1.0 - q), p0.z))
		R.append(row)
	b._grid_uv(bed, R, at - Vector3(0, 0.2, 0), Vector3.RIGHT, Vector3.BACK, 1.0)
	# the band over the instep: an arch from one edge of the sole to the other
	var A: Array = []
	var inner: Array = []
	for j in 7:
		var v := float(j) / 6.0
		var t := lerpf(0.42, 0.74, v)
		var arch := lerpf(0.052, 0.036, v)
		var row: Array = []
		var row2: Array = []
		for i in 15:
			var u := float(i) / 14.0
			var ex := lerpf(hw.call(t, true) + 0.0015, -hw.call(t, false) - 0.0015, u)
			var y: float = 0.006 + (top.call(t) + arch - 0.006) * pow(sin(PI * u), 0.62)
			var z := (0.5 - t) * L + 0.012 * sin(PI * u) * (0.5 - v) * 2.0 * -1.0
			row.append(at + Vector3(side * ex, y, z))
			row2.append(at + Vector3(side * ex * 0.95, y - 0.004, z))
		A.append(row)
		inner.append(row2)
	b.grid_surface(strap, A, false, false)
	b.grid_surface(bed, inner, false, true)
	for e in [0, 6]:                 # the rolled edges of the band
		for i in 14:
			b.cyl(strap, (A[e][i] as Vector3).lerp(inner[e][i], 0.5), (A[e][i + 1] as Vector3).lerp(inner[e][i + 1], 0.5), 0.0032, 8, 0, false)

## 米缸: a brown-glazed stoneware rice jar with a wooden lid, a bowl for a scoop on it.
static func rice_jar(b: MeshBuilder) -> void:
	b.lathe("Glaze", Vector3.ZERO, Vector3.UP, [[0.0, 0.0], [0.115, 0.0], [0.12, 0.012], [0.15, 0.09], [0.185, 0.2], [0.195, 0.3], [0.182, 0.4], [0.155, 0.46], [0.15, 0.475],
		[0.163, 0.485], [0.165, 0.5], [0.15, 0.506], [0.14, 0.5], [0.138, 0.45], [0.0, 0.42]], 32)
	for y: float in [0.33, 0.35]:
		b.lathe("Glaze", Vector3(0, y, 0), Vector3.UP, [[0.187, -0.006], [0.197, 0.0], [0.187, 0.006]], 32)
	b.cyl("Wood", Vector3(0, 0.506, 0), Vector3(0, 0.526, 0), 0.173, 32)
	b.box("Wood", Vector3(-0.13, 0.526, -0.018), Vector3(0.13, 0.55, 0.018))
	b.quad("PaintRed", Vector3(0, 0.27, 0.1965), 0.105, 0.105, Vector3(0, 0.05, 1))      # 滿: the red paper, turned on its point

## 瓦斯桶: a 20 kg gas cylinder: foot ring, welded belly, the collar round the valve.
static func gas_cylinder(b: MeshBuilder) -> void:
	b.lathe("Iron", Vector3.ZERO, Vector3.UP, [[0.12, 0.0], [0.128, 0.0], [0.128, 0.05], [0.12, 0.05]], 28)
	b.lathe("GasGrey", Vector3(0, 0.03, 0), Vector3.UP, [[0.0, 0.0], [0.08, 0.008], [0.125, 0.035], [0.15, 0.085], [0.155, 0.12], [0.155, 0.235], [0.1575, 0.24], [0.1575, 0.25],
		[0.155, 0.255], [0.155, 0.4], [0.148, 0.44], [0.12, 0.485], [0.08, 0.51], [0.03, 0.52], [0.0, 0.52]], 32)
	b.lathe("PaintRed", Vector3(0, 0.35, 0), Vector3.UP, [[0.155, 0.0], [0.1558, 0.001], [0.1558, 0.034], [0.155, 0.035]], 32)
	# the collar: a ring open toward the front, three posts under it
	for i in 26:
		var a0 := PI * 0.5 + 0.7 + (TAU - 1.4) * i / 26.0
		var a1 := PI * 0.5 + 0.7 + (TAU - 1.4) * (i + 1) / 26.0
		var p0 := Vector3(cos(a0), 0, sin(a0)) * 0.098
		var p1 := Vector3(cos(a1), 0, sin(a1)) * 0.098
		var nm := (p0 + p1).normalized()
		var up := Vector3.UP
		for sd: float in [1.0, -1.0]:
			b.face("GasGrey", p0 + up * 0.585, p1 + up * 0.585, p1 + up * 0.66, p0 + up * 0.66, nm * sd, (p1 - p0).normalized(), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN)
		b.cyl("GasGrey", p0 + up * 0.66, p1 + up * 0.66, 0.005, 6, 0, false)
	for a: float in [PI, 0.0, PI * 1.5]:
		var p := Vector3(cos(a), 0, sin(a)) * 0.098
		b.box("GasGrey", p + Vector3(-0.014, 0.5, -0.003 if a != PI * 1.5 else -0.003), p + Vector3(0.014, 0.59, 0.003))
	b.lathe("Brass", Vector3(0, 0.545, 0), Vector3.UP, [[0.0, 0.0], [0.018, 0.0], [0.018, 0.02], [0.012, 0.025], [0.012, 0.05], [0.0, 0.05]], 14)
	b.cyl("Brass", Vector3(0, 0.572, 0), Vector3(0, 0.572, 0.045), 0.009, 10)
	b.lathe("PlasticRed", Vector3(0, 0.595, 0), Vector3.UP, [[0.0, 0.0], [0.022, 0.0], [0.026, 0.005], [0.026, 0.014], [0.02, 0.018], [0.0, 0.018]], 8)

## A bowl turned hollow: r the rim's radius, h how deep.
static func bowl(b: MeshBuilder, key: String, at: Vector3, r: float, h: float) -> void:
	b.lathe(key, at, Vector3.UP, [[0.0, 0.0], [r * 0.42, 0.0], [r * 0.45, h * 0.12], [r * 0.4, h * 0.14], [r * 0.7, h * 0.42], [r * 0.92, h * 0.78], [r, h], [r * 0.965, h],
		[r * 0.87, h * 0.76], [r * 0.62, h * 0.4], [r * 0.2, h * 0.22], [0.0, h * 0.2]], 24)

## A small tea cup with tea in it.
static func tea_cup(b: MeshBuilder, at: Vector3, r: float = 0.024, key: String = "White") -> void:
	var h := r * 1.55
	b.lathe(key, at, Vector3.UP, [[0.0, 0.0], [r * 0.55, 0.0], [r * 0.55, h * 0.06], [r * 0.82, h * 0.4], [r, h], [r * 0.93, h], [r * 0.76, h * 0.42], [r * 0.4, h * 0.14], [0.0, h * 0.12]], 18)
	b.lathe("Tea", at + Vector3(0, h * 0.78, 0), Vector3.UP, [[r * 0.885, -0.0001], [0.0, 0.0]], 18)

## A plastic washing-up tub or bucket: hollow, a rolled rim; water: how full (0 empty).
static func tub(b: MeshBuilder, key: String, at: Vector3, r0: float, r1: float, h: float, water: float = 0.0) -> void:
	b.lathe(key, at, Vector3.UP, [[0.0, 0.0], [r0, 0.0], [r0 + (r1 - r0) * 0.5, h * 0.5], [r1, h - 0.008], [r1 + 0.008, h - 0.006], [r1 + 0.008, h], [r1 - 0.004, h],
		[r1 - 0.006, h - 0.01], [r0 - 0.004, 0.006], [0.0, 0.006]], 28)
	if water > 0.0:
		b.lathe("Water", at + Vector3(0, h * water, 0), Vector3.UP, [[lerpf(r0, r1, water) - 0.005, -0.0001], [0.0, 0.0]], 28)

## 浴缸小鴨: a yellow rubber duck.
static func duck(b: MeshBuilder, at: Vector3, s: float) -> void:
	var P: Array = []
	for sec: Array in [[0.0, 0.6, 0.7, 0.0], [0.12, 0.88, 1.0, 0.0], [0.4, 1.0, 1.15, 0.0], [0.7, 0.86, 1.05, -0.04], [0.95, 0.5, 0.75, -0.1], [1.05, 0.12, 0.3, -0.14]]:
		var row: Array = []
		for i in 20:
			var a := TAU * i / 20.0
			var tail := 0.35 * pow(maxf(0.0, -sin(a)), 6.0) * float(sec[0])
			row.append(at + Vector3(cos(a) * 0.62 * sec[1], sec[0] * 0.75, sin(a) * 0.85 * sec[2] - tail + float(sec[3])) * s)
		P.append(row)
	b._grid_uv("PlasticYellow", P, at + Vector3(0, 0.4, 0) * s, Vector3.RIGHT, Vector3.BACK, 1.0)
	b.sphere("PlasticYellow", at + Vector3(0, 1.12, 0.42) * s, 0.46 * s, 10, 18)
	b.lathe("PaintYellow", at + Vector3(0, 1.05, 0.8) * s, Vector3(0, -0.1, 1), [[0.2 * s, 0.0], [0.16 * s, 0.14 * s], [0.07 * s, 0.24 * s], [0.0, 0.26 * s]], 12)
	for sx: float in [-1.0, 1.0]:
		b.sphere("Black", at + Vector3(sx * 0.22, 1.25, 0.8) * s, 0.055 * s, 6, 8)

## 吉他: a steel-string guitar standing on its end, its back leaning on -Z.
static func guitar(b: MeshBuilder) -> void:
	var half := func(t: float) -> float:
		# the outline from the tail (0) to the heel (1): lower bout, waist, upper bout
		var end := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (0.2 - t) / 0.2), 2.0))) * sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (t - 0.85) / 0.15), 2.2) * 0.82))
		return (0.2 - 0.075 * exp(-pow((t - 0.6) / 0.14, 2.0)) - 0.055 * smoothstep(0.45, 0.8, t)) * end
	var H := 0.48
	var N := 26
	var ring := func(z: float, inset: float) -> Array:
		var out: Array = []
		for i in N:
			var t := float(i) / (N - 1)
			out.append(Vector3(maxf(0.0, half.call(t) - inset), 0.004 + t * H, z))
		for i in range(N - 1, -1, -1):
			var t := float(i) / (N - 1)
			out.append(Vector3(-maxf(0.0, half.call(t) - inset), 0.004 + t * H, z))
		return out
	var front: Array = ring.call(0.05, 0.004)
	var back: Array = ring.call(-0.05, 0.004)
	b.grid_surface("RedWood", [back, ring.call(-0.046, 0.0), ring.call(0.046, 0.0), front], true)
	# face and back, drawn in strips between the two sides so the waist stays a waist
	for i in N - 1:
		var j := 2 * N - 1 - i
		for q: Array in [[front, "GuitarWood", Vector3.BACK], [back, "RedWood", Vector3.FORWARD]]:
			var R: Array = q[0]
			b.face(q[1], R[i], R[i + 1], R[j - 1], R[j], q[2], Vector3.RIGHT, Vector2(1, i * 0.04), Vector2(1, i * 0.04 + 0.04), Vector2(0, i * 0.04 + 0.04), Vector2(0, i * 0.04))
	b.lathe("Black", Vector3(0, 0.325, 0.0502), Vector3.BACK, [[0.05, 0.0], [0.0, 0.0004]], 28)
	b.lathe("PaintWhite", Vector3(0, 0.325, 0.0501), Vector3.BACK, [[0.058, 0.0], [0.057, 0.0008], [0.051, 0.0008], [0.05, 0.0]], 28)
	b.box("WoodDark", Vector3(-0.07, 0.155, 0.05), Vector3(0.07, 0.18, 0.058))                 # the bridge
	b.box("Ivory", Vector3(-0.04, 0.17, 0.058), Vector3(0.04, 0.173, 0.062))
	b.box("RedWood", Vector3(-0.026, 0.44, 0.026), Vector3(0.026, 0.86, 0.052))                 # the neck
	b.box("Black", Vector3(-0.026, 0.372, 0.052), Vector3(0.026, 0.86, 0.058))                  # the fingerboard
	for k in 14:
		var y := 0.86 - 0.43 * (1.0 - pow(2.0, -(k + 1) / 9.0))
		b.box("Chrome", Vector3(-0.025, y - 0.0008, 0.058), Vector3(0.025, y + 0.0012, 0.0592))
	b.box("RedWood", Vector3(-0.036, 0.86, 0.022), Vector3(0.036, 0.99, 0.042))                 # the head and its pegs
	for sx: float in [-1.0, 1.0]:
		for k in 3:
			var y := 0.885 + k * 0.036
			b.cyl("Chrome", Vector3(sx * 0.036, y, 0.032), Vector3(sx * 0.052, y, 0.032), 0.0025, 8)
			b.box("Ivory", Vector3(sx * 0.058 - 0.006, y - 0.008, 0.028), Vector3(sx * 0.058 + 0.006, y + 0.008, 0.036))
	for k in 6:
		if k == 4:
			continue             # one string is gone
		var x := -0.02 + k * 0.008
		b.cyl("Steel", Vector3(x * 1.4, 0.172, 0.0625), Vector3(x, 0.865, 0.0605), 0.0006, 4, 0, false)

## 電鍋: the 1970s rice cooker: an enamelled drum on a foot, two ears, a steel lid with a black knob.
static func rice_cooker(b: MeshBuilder) -> void:
	b.lathe("Black", Vector3.ZERO, Vector3.UP, [[0.0, 0.0], [0.105, 0.0], [0.105, 0.012], [0.0, 0.012]], 28)
	b.lathe("TileGreen", Vector3(0, 0.012, 0), Vector3.UP, [[0.0, 0.0], [0.115, 0.0], [0.122, 0.01], [0.122, 0.17], [0.126, 0.176], [0.126, 0.182], [0.0, 0.182]], 32)
	b.lathe("Chrome", Vector3(0, 0.194, 0), Vector3.UP, [[0.123, 0.0], [0.12, 0.006], [0.095, 0.024], [0.05, 0.036], [0.0, 0.039]], 32)
	b.lathe("Black", Vector3(0, 0.232, 0), Vector3.UP, [[0.0, 0.0], [0.01, 0.0], [0.01, 0.01], [0.021, 0.014], [0.021, 0.024], [0.016, 0.028], [0.0, 0.029]], 16)
	for sx: float in [-1.0, 1.0]:
		b.box("Black", Vector3(minf(sx * 0.12, sx * 0.15), 0.142, -0.03), Vector3(maxf(sx * 0.12, sx * 0.15), 0.156, 0.03))
	b.box("Chrome", Vector3(-0.026, 0.03, 0.119), Vector3(0.026, 0.066, 0.1245))
	b.box("Black", Vector3(-0.007, 0.038, 0.1245), Vector3(0.007, 0.058, 0.136))                  # the switch
	b.lathe("PaintRed", Vector3(0.04, 0.05, 0.1155), Vector3(0.33, 0, 1), [[0.0, 0.0], [0.005, 0.0], [0.004, 0.003], [0.0, 0.004]], 10)

## 熱水瓶: a big red thermos with a cup for a lid, a handle and a band of flowers' colour.
static func thermos(b: MeshBuilder) -> void:
	b.lathe("PlasticRed", Vector3.ZERO, Vector3.UP, [[0.0, 0.0], [0.058, 0.0], [0.06, 0.006], [0.06, 0.225], [0.054, 0.245], [0.04, 0.26], [0.0, 0.262]], 28)
	b.lathe("Chrome", Vector3(0, 0.02, 0), Vector3.UP, [[0.06, 0.0], [0.062, 0.002], [0.062, 0.008], [0.06, 0.01]], 28)
	b.lathe("Chrome", Vector3(0, 0.215, 0), Vector3.UP, [[0.06, 0.0], [0.062, 0.002], [0.062, 0.008], [0.06, 0.01]], 28)
	b.lathe("PaintWhite", Vector3(0, 0.25, 0), Vector3.UP, [[0.0, 0.0], [0.043, 0.0], [0.043, 0.05], [0.038, 0.058], [0.0, 0.06]], 24)
	var hx: Array = [Vector3(0.058, 0.2, 0), Vector3(0.085, 0.205, 0), Vector3(0.096, 0.18, 0), Vector3(0.096, 0.12, 0), Vector3(0.085, 0.095, 0), Vector3(0.058, 0.1, 0)]
	for i in hx.size() - 1:
		b.cyl("PaintWhite", hx[i], hx[i + 1], 0.0065, 8)

## 藥壺: the clay pot herbs are boiled in: round belly, a short spout, a stick of a handle, its lid.
static func medicine_pot(b: MeshBuilder) -> void:
	b.lathe("Glaze", Vector3.ZERO, Vector3.UP, [[0.0, 0.0], [0.045, 0.0], [0.07, 0.03], [0.078, 0.062], [0.068, 0.095], [0.05, 0.108], [0.052, 0.114], [0.0, 0.114]], 26)
	b.lathe("Glaze", Vector3(0, 0.114, 0), Vector3.UP, [[0.049, 0.0], [0.04, 0.01], [0.012, 0.017], [0.01, 0.026], [0.014, 0.03], [0.0, 0.034]], 22)
	b.lathe("Glaze", Vector3(0.062, 0.07, 0), Vector3(1.0, 0.75, 0), [[0.017, 0.0], [0.011, 0.03], [0.009, 0.045], [0.006, 0.045], [0.0, 0.03]], 12)
	b.lathe("Glaze", Vector3(0, 0.066, 0.07), Vector3(0, 0.35, 1.0), [[0.013, 0.0], [0.011, 0.04], [0.014, 0.085], [0.0, 0.088]], 12)

## A glass jar with a lid and something in it.
static func jar(b: MeshBuilder, at: Vector3, r: float, h: float, what: String, lid: String) -> void:
	b.lathe(what, at + Vector3(0, 0.003, 0), Vector3.UP, [[0.0, 0.0], [r * 0.9, 0.0], [r * 0.9, h * 0.6], [r * 0.5, h * 0.64], [0.0, h * 0.62]], 18)
	b.lathe("Glass", at, Vector3.UP, [[r * 0.95, 0.0], [r, 0.004], [r, h * 0.82], [r * 0.82, h * 0.93]], 20)
	b.lathe(lid, at + Vector3(0, h * 0.92, 0), Vector3.UP, [[r * 0.86, 0.0], [r * 0.88, 0.0], [r * 0.88, h * 0.1], [r * 0.82, h * 0.12], [0.0, h * 0.12]], 20)

static func baby_bottle(b: MeshBuilder, at: Vector3) -> void:
	b.lathe("Ivory", at + Vector3(0, 0.002, 0), Vector3.UP, [[0.0, 0.0], [0.024, 0.0], [0.024, 0.05], [0.0, 0.05]], 16)
	b.lathe("Glass", at, Vector3.UP, [[0.0, 0.0], [0.027, 0.0], [0.028, 0.004], [0.028, 0.105], [0.022, 0.12]], 18)
	b.lathe("PlasticBlue", at + Vector3(0, 0.118, 0), Vector3.UP, [[0.0, 0.0], [0.024, 0.0], [0.024, 0.016], [0.018, 0.018], [0.0, 0.018]], 16)
	b.lathe("Caipo", at + Vector3(0, 0.136, 0), Vector3.UP, [[0.017, 0.0], [0.014, 0.008], [0.007, 0.014], [0.0055, 0.024], [0.0, 0.028]], 14)

## 泡麵碗: a paper bowl of instant noodles, its lid half peeled, chopsticks across it.
static func noodle_cup(b: MeshBuilder, at: Vector3, band: String, open: bool) -> void:
	b.lathe("PaintWhite", at, Vector3.UP, [[0.0, 0.0], [0.04, 0.0], [0.052, 0.082], [0.056, 0.084], [0.056, 0.088], [0.05, 0.088], [0.046, 0.05], [0.0, 0.045]], 24)
	b.lathe(band, at + Vector3(0, 0.02, 0), Vector3.UP, [[0.0435, 0.0], [0.0502, 0.045]], 24)
	if open:
		b.lathe("Tea", at + Vector3(0, 0.066, 0), Vector3.UP, [[0.049, -0.0001], [0.0, 0.0]], 20)
		b.cyl("Straw", at + Vector3(-0.075, 0.0905, 0.012), at + Vector3(0.11, 0.0905, 0.03), 0.0025, 6)
		b.cyl("Straw", at + Vector3(-0.075, 0.0905, 0.02), at + Vector3(0.11, 0.0905, 0.018), 0.0025, 6)
	else:
		b.lathe(band, at + Vector3(0, 0.088, 0), Vector3.UP, [[0.057, 0.0], [0.057, 0.0015], [0.0, 0.002]], 24)

## A cone of thread off a sewing machine.
static func thread_cone(b: MeshBuilder, at: Vector3, key: String, axis: Vector3 = Vector3.UP) -> void:
	b.lathe("PaintWhite", at, axis, [[0.0, 0.0], [0.03, 0.0], [0.03, 0.004], [0.0, 0.004]], 16)
	b.lathe(key, at + axis.normalized() * 0.004, axis, [[0.028, 0.0], [0.03, 0.008], [0.019, 0.105], [0.016, 0.112], [0.0, 0.112]], 18)
	b.lathe("PaintWhite", at + axis.normalized() * 0.116, axis, [[0.012, 0.0], [0.009, 0.014], [0.0, 0.014]], 12)

## 公媽牌: the ancestors' tablet, about a foot and a half high. The carved and gilded front
## (T_Tablet_D, tools/make_couplets.py) on a board cut to the same line, between two turned posts, on
## a waisted stand with a lotus moulding and a step.
const TABLET_LINE := [[0.03, 0.0], [0.036, 0.07], [0.06, 0.125], [0.10, 0.16], [0.135, 0.22], [0.165, 0.31], [0.19, 0.39], [0.21, 0.445], [0.25, 0.475], [0.30, 0.49], [1.0, 0.49]]

static func tablet(b: MeshBuilder) -> void:
	var W := 0.165
	var H := 0.33
	var y0 := 0.078
	# the stand: a step, a waist with gilded edges, a shelf the board is let into
	b.box("RedWood", Vector3(-0.115, 0.0, -0.05), Vector3(0.115, 0.014, 0.05))
	b.box("Brass", Vector3(-0.108, 0.014, -0.045), Vector3(0.108, 0.019, 0.045))
	b.box("RedWood", Vector3(-0.094, 0.019, -0.034), Vector3(0.094, 0.05, 0.034))
	for k in 5:                                # little panels cut in the waist
		var x := (k - 2) * 0.036
		b.box("Brass", Vector3(x - 0.0145, 0.026, 0.034), Vector3(x + 0.0145, 0.043, 0.0352))
		b.box("PaintRed", Vector3(x - 0.0115, 0.029, 0.0352), Vector3(x + 0.0115, 0.040, 0.0358))
	b.box("Brass", Vector3(-0.104, 0.05, -0.042), Vector3(0.104, 0.056, 0.042))
	b.box("RedWood", Vector3(-0.112, 0.056, -0.047), Vector3(0.112, 0.07, 0.047))
	b.box("Brass", Vector3(-0.1, 0.07, -0.036), Vector3(0.1, y0, 0.036))
	# the board
	var zf := 0.012
	var zb := -0.012
	for i in TABLET_LINE.size() - 1:
		var v0: float = TABLET_LINE[i][0]; var v1: float = TABLET_LINE[i + 1][0]
		var h0: float = TABLET_LINE[i][1]; var h1: float = TABLET_LINE[i + 1][1]
		var ya := y0 + (1.0 - v0) * H
		var yc := y0 + (1.0 - v1) * H
		b.face("Tablet", Vector3(-h0 * W, ya, zf), Vector3(h0 * W, ya, zf), Vector3(h1 * W, yc, zf), Vector3(-h1 * W, yc, zf), Vector3.BACK, Vector3.RIGHT,
			Vector2(0.5 - h0, v0), Vector2(0.5 + h0, v0), Vector2(0.5 + h1, v1), Vector2(0.5 - h1, v1))
		b.face("RedWood", Vector3(h0 * W, ya, zb), Vector3(-h0 * W, ya, zb), Vector3(-h1 * W, yc, zb), Vector3(h1 * W, yc, zb), Vector3.FORWARD, Vector3.LEFT,
			Vector2(0.5 - h0, v0), Vector2(0.5 + h0, v0), Vector2(0.5 + h1, v1), Vector2(0.5 - h1, v1))
		for sx: float in [-1.0, 1.0]:
			var e := Vector3(sx * (ya - yc), (h1 - h0) * W, 0.0).normalized()
			b.face("Brass", Vector3(sx * h0 * W, ya, zb), Vector3(sx * h0 * W, ya, zf), Vector3(sx * h1 * W, yc, zf), Vector3(sx * h1 * W, yc, zb), e, Vector3.BACK,
				Vector2(0, v0), Vector2(0.07, v0), Vector2(0.07, v1), Vector2(0, v1))
	# the two posts either side, a lotus bud on each
	for sx: float in [-1.0, 1.0]:
		b.lathe("Brass", Vector3(sx * 0.0925, y0, 0.0), Vector3.UP, [[0.0095, 0.0], [0.0095, 0.006], [0.006, 0.011], [0.0052, 0.05], [0.0068, 0.058], [0.0052, 0.066], [0.0052, 0.128], [0.0068, 0.136], [0.0052, 0.144],
			[0.0052, 0.196], [0.009, 0.202], [0.009, 0.207], [0.0055, 0.211], [0.0085, 0.222], [0.006, 0.233], [0.0, 0.243]], 14)

## A moving box: slightly bulged sides, the flaps meeting under a strip of tape, a label. Size w, h, d.
static func carton(b: MeshBuilder, w: float, h: float, d: float, seed_: int) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var P: Array = []
	for sec: Array in [[0.0, -0.002], [0.006, 0.0], [h * 0.5, 0.006], [h - 0.006, 0.0], [h, -0.003]]:
		P.append(_ring(Vector3(0, sec[0], 0), hx - 0.006 + sec[1], hz - 0.006 + sec[1], 0.005, 4))
	b._grid_uv("Cardboard", P, Vector3(0, h * 0.5, 0), Vector3.RIGHT, Vector3.BACK, 1.0 / b.lib.tile("Cardboard"))
	# the four flaps: the long two meet in the middle, a gap between them, one lifting a little
	var sag := 0.004 + 0.002 * (seed_ % 3)
	for sd: float in [-1.0, 1.0]:
		var e := sd * (hz - 0.008)
		b.face("Cardboard", Vector3(-hx + 0.008, h, e), Vector3(hx - 0.008, h, e), Vector3(hx - 0.008, h - sag * (0.4 if sd > 0 else 1.0), sd * 0.0015), Vector3(-hx + 0.008, h - sag * (0.4 if sd > 0 else 1.0), sd * 0.0015),
			Vector3.UP, Vector3.RIGHT, Vector2(0, 0), Vector2(w, 0) * 2.5, Vector2(w, hz) * 2.5, Vector2(0, hz) * 2.5)
	b.box("Black", Vector3(-hx + 0.01, h - 0.012, -0.0015), Vector3(hx - 0.01, h - 0.0065, 0.0015))
	if seed_ % 4 != 0:
		b.box("Caipo", Vector3(-hx + 0.003, h - 0.0035, -0.026), Vector3(hx - 0.003, h + 0.0008, 0.026))        # brown parcel tape
		for sd: float in [-1.0, 1.0]:
			b.box("Caipo", Vector3(sd * hx - 0.0012, h * 0.76, -0.026), Vector3(sd * hx + 0.0012, h + 0.0006, 0.026))
	else:
		for z: float in [-hz * 0.45, hz * 0.45]:         # or tied with red string
			b.box("PlasticRed", Vector3(-hx - 0.002, -0.0005, z - 0.004), Vector3(hx + 0.002, h + 0.002, z + 0.004))
	if seed_ % 3 == 1:
		b.quad("Paper", Vector3(hx * 0.3, h * 0.6, hz + 0.0075), 0.13, 0.085, Vector3.BACK)
		for k in 3:
			b.quad("Black", Vector3(hx * 0.3 - 0.01, h * 0.6 + 0.02 - k * 0.02, hz + 0.0082), 0.085 - k * 0.018, 0.0045, Vector3.BACK)

## A two-door fridge of the seventies, its front to +z: a rounded steel cabinet on a dark plinth,
## a small freezer door over the long one, each a pressed panel standing proud of its rubber seal,
## chrome pull handles on the left, the hinges on the right, the coil at the back.
static func fridge(b: MeshBuilder, key: String = "Enamel") -> void:
	var w := 0.29
	_rb(b, "Black", Vector3(-w + 0.02, 0.0, -0.28), Vector3(w - 0.02, 0.07, 0.26), 0.01)
	_rb(b, key, Vector3(-w, 0.06, -0.29), Vector3(w, 1.62, 0.25), 0.035)
	for d: Array in [[0.1, 1.09], [1.115, 1.59]]:
		var y0: float = d[0]
		var y1: float = d[1]
		b.box("Rubber", Vector3(-w + 0.012, y0 + 0.008, 0.245), Vector3(w - 0.012, y1 - 0.008, 0.268), 0)
		_door_panel(b, key, Vector3(0, (y0 + y1) * 0.5, 0.266), w - 0.002, (y1 - y0) * 0.5, 0.045, 0.04)
		# the handle: two chrome feet and a bar, near the opening edge
		var hy := y1 - 0.1 if y0 < 0.5 else y0 + 0.08
		var hl := -0.3 if y0 < 0.5 else 0.2
		var hx := -w + 0.055
		for k in 2:
			var yy := hy + hl * k
			b.cyl("Chrome", Vector3(hx, yy, 0.305), Vector3(hx, yy, 0.345), 0.008, 12)
			b.sphere("Chrome", Vector3(hx, yy, 0.345), 0.011)
		b.cyl("Chrome", Vector3(hx, hy, 0.345), Vector3(hx, hy + hl, 0.345), 0.011, 14)
		# hinges
		for yy: float in [y0 + 0.012, y1 - 0.012]:
			b.cyl("Chrome", Vector3(w - 0.02, yy - 0.012, 0.29), Vector3(w - 0.02, yy + 0.012, 0.29), 0.009, 10)
	# a chrome strip along the freezer door, and a slip of paper under a magnet
	b.box("Chrome", Vector3(-0.09, 1.3, 0.3105), Vector3(0.17, 1.312, 0.3135), 0)
	b.box("PaintWhite", Vector3(0.06, 0.83, 0.3105), Vector3(0.15, 0.95, 0.3125), 0)
	b.cyl("PlasticRed", Vector3(0.105, 0.937, 0.312), Vector3(0.105, 0.937, 0.319), 0.011, 14)
	for k in 9:
		b.cyl("Black", Vector3(-0.22, 0.3 + k * 0.11, -0.3), Vector3(0.22, 0.3 + k * 0.11, -0.3), 0.004, 6)

## A pressed door: a flat panel with round corners and a rolled edge, its front to +z.
static func _door_panel(b: MeshBuilder, key: String, c: Vector3, hx: float, hy: float, d: float, r: float) -> void:
	var P: Array = []
	var roll := 0.014
	for sec: Array in [[0.0, 0.0], [d - roll, 0.0], [d - roll * 0.62, roll * 0.08], [d - roll * 0.29, roll * 0.29], [d - roll * 0.08, roll * 0.62], [d, roll]]:
		var ring: Array = []
		for p: Vector3 in _ring(Vector3.ZERO, hx - sec[1], hy - sec[1], maxf(r - sec[1], 0.006), 7):
			ring.append(c + Vector3(p.x, p.z, sec[0]))
		P.append(ring)
	b._grid_uv(key, P, c + Vector3(0, 0, d * 0.5), Vector3.RIGHT, Vector3.UP, 1.0 / b.lib.tile(key))
	b.cap(key, P[-1], Vector3.BACK)

## The black dial telephone of the time: a moulded body rising to the cradle, the handset across
## it, the dial with its ten finger holes, and a cord that ends in a cut.
static func telephone(b: MeshBuilder) -> void:
	var P: Array = []
	for sec: Array in [[0.004, 0.092, 0.098, 0.0], [0.02, 0.094, 0.1, 0.0], [0.04, 0.086, 0.086, -0.008], [0.065, 0.07, 0.064, -0.02], [0.088, 0.058, 0.044, -0.03], [0.096, 0.05, 0.036, -0.031]]:
		P.append(_ring(Vector3(0, sec[0], sec[3]), sec[1], sec[2], 0.026, 6))
	b._grid_uv("Black", P, Vector3(0, 0.05, 0), Vector3.RIGHT, Vector3.BACK, 1.0 / b.lib.tile("Black"))
	b.cap("Black", P[-1], Vector3.UP)
	# the dial lies on the sloping front
	var n := Vector3(0, 0.82, 0.57).normalized()
	var c := Vector3(0, 0.062, 0.048)
	b.lathe("PaintWhite", c, n, [[0.0, 0.0], [0.046, 0.0], [0.046, 0.004], [0.0, 0.0045]], 28)
	b.lathe("Chrome", c + n * 0.004, n, [[0.0, 0.003], [0.019, 0.003], [0.021, 0.001], [0.021, 0.0]], 24)
	b.lathe("Chrome", c + n * 0.0045, n, [[0.043, 0.0], [0.043, 0.003], [0.046, 0.003], [0.047, 0.0]], 28)
	var u := Vector3.RIGHT
	var v := n.cross(u).normalized()
	for k in 10:
		var a := deg_to_rad(-50.0 + k * 30.0)
		b.lathe("Black", c + n * 0.0046 + (u * cos(a) - v * sin(a)) * 0.032, n, [[0.0, 0.0004], [0.0062, 0.0004], [0.0064, 0.0]], 12)
	# two horns of the cradle and the handset lying in it
	for sx: float in [-1.0, 1.0]:
		b.cyl("Black", Vector3(sx * 0.034, 0.09, -0.044), Vector3(sx * 0.036, 0.112, -0.05), 0.006, 10)
		b.cyl("Black", Vector3(sx * 0.034, 0.09, -0.016), Vector3(sx * 0.036, 0.112, -0.01), 0.006, 10)
	var hy := 0.118
	var hz := -0.03
	var path := [Vector3(-0.088, hy - 0.004, hz), Vector3(-0.06, hy + 0.01, hz), Vector3(0, hy + 0.015, hz), Vector3(0.06, hy + 0.01, hz), Vector3(0.088, hy - 0.004, hz)]
	for i in 4:
		b.cyl("Black", path[i], path[i + 1], 0.0105, 12)
		b.sphere("Black", path[i + 1], 0.0106)
	for sx: float in [-1.0, 1.0]:
		b.lathe("Black", Vector3(sx * 0.09, hy + 0.012, hz), Vector3.DOWN, [[0.0, 0.0], [0.014, 0.001], [0.021, 0.01], [0.024, 0.026], [0.023, 0.031], [0.0, 0.032]], 20)
	# the cord: out of the back, over the edge of what it stands on, cut through
	var cord := [Vector3(0.05, 0.014, -0.09), Vector3(0.1, 0.006, -0.08), Vector3(0.15, 0.005, -0.03), Vector3(0.165, 0.005, 0.05), Vector3(0.15, 0.005, 0.1)]
	for i in 4:
		b.cyl("Rubber", cord[i], cord[i + 1], 0.0028, 7)
		b.sphere("Rubber", cord[i + 1], 0.0029)
	for k in 3:
		b.cyl("Brass", cord[4], cord[4] + Vector3(-0.004 + k * 0.004, 0.001 * k, 0.012), 0.0006, 4)

## The time clock of a site hut, on a wall: a grey steel case, the dial, the slot the card goes in,
## a tin rack beside it.  Its back at z 0, its middle at y 0.
static func time_clock(b: MeshBuilder) -> void:
	_rb(b, "Steel", Vector3(-0.11, -0.15, 0.0), Vector3(0.11, 0.16, 0.1), 0.014)
	b.lathe("Chrome", Vector3(0, 0.055, 0.1), Vector3.BACK, [[0.0, 0.0], [0.082, 0.0], [0.082, 0.008], [0.076, 0.01], [0.075, 0.004], [0.0, 0.004]], 32)
	b.lathe("PaintWhite", Vector3(0, 0.055, 0.104), Vector3.BACK, [[0.0, 0.0008], [0.075, 0.0008], [0.075, 0.0]], 32)
	for k in 12:
		var a := k * TAU / 12.0
		var d := Vector3(sin(a), cos(a), 0)
		b.cyl("Black", Vector3(0, 0.055, 0.1053) + d * (0.06 if k % 3 else 0.055), Vector3(0, 0.055, 0.1053) + d * 0.07, 0.0014 if k % 3 else 0.0024, 5)
	# a quarter past one
	for q: Array in [[1.25 / 12.0, 0.036, 0.0028], [0.25, 0.056, 0.002]]:
		var a: float = float(q[0]) * TAU
		b.cyl("Black", Vector3(0, 0.055, 0.107), Vector3(0, 0.055, 0.107) + Vector3(sin(a), cos(a), 0) * float(q[1]), q[2], 6)
	b.lathe("Brass", Vector3(0, 0.055, 0.106), Vector3.BACK, [[0.0, 0.003], [0.005, 0.002], [0.005, 0.0]], 12)
	b.box("Black", Vector3(-0.055, -0.075, 0.098), Vector3(0.055, -0.062, 0.1015))
	b.box("Chrome", Vector3(-0.062, -0.082, 0.098), Vector3(0.062, -0.077, 0.108))
	b.cyl("PlasticRed", Vector3(0.0, -0.115, 0.098), Vector3(0.0, -0.115, 0.108), 0.011, 14)

## A skin over rings of points, first to last, closed round; both ends capped if asked. Every ring
## has the same number of points and runs the same way.
static func _hull(b: MeshBuilder, key: String, P: Array, caps: bool = true) -> void:
	b.grid_surface(key, P, true, false)
	if caps:
		for e: Array in [[P[0], P[1]], [P[-1], P[-2]]]:
			var m0 := Vector3.ZERO
			var m1 := Vector3.ZERO
			for q: Vector3 in e[0]:
				m0 += q / e[0].size()
			for q: Vector3 in e[1]:
				m1 += q / e[1].size()
			b.cap(key, e[0], (m0 - m1).normalized())

## A rounded section standing across X at x: middle (y, z), half height, half depth.
static func _sec_x(x: float, y: float, z: float, hy: float, hz: float, e: float = 3.2, n: int = 20) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * i / n
		out.append(Vector3(x, y + hy * signf(sin(a)) * pow(absf(sin(a)), 2.0 / e), z + hz * signf(cos(a)) * pow(absf(cos(a)), 2.0 / e)))
	return out

static func _sec_y(y: float, x: float, z: float, hx: float, hz: float, e: float = 3.2, n: int = 20) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * i / n
		out.append(Vector3(x + hx * signf(cos(a)) * pow(absf(cos(a)), 2.0 / e), y, z + hz * signf(sin(a)) * pow(absf(sin(a)), 2.0 / e)))
	return out

## 裁縫車: the black cast-iron head with gold lines on it, on its wooden base. The needle end is at
## -X, the handwheel at +X, the sewer sits at +Z.
static func sewing_machine(b: MeshBuilder) -> void:
	_rb(b, "WoodDark", Vector3(-0.215, 0.0, -0.095), Vector3(0.215, 0.034, 0.095), 0.012)
	_rb(b, "Black", Vector3(-0.2, 0.034, -0.082), Vector3(0.2, 0.052, 0.082), 0.01)
	b.box("Chrome", Vector3(-0.178, 0.052, -0.03), Vector3(-0.12, 0.0532, 0.045))        # needle plate and slide
	b.box("Black", Vector3(-0.1502, 0.0532, -0.012), Vector3(-0.1488, 0.0536, 0.012))
	# the pillar grows out of the bed and turns into the arm in one casting
	_hull(b, "Black", [_sec_y(0.05, 0.128, 0.0, 0.062, 0.05), _sec_y(0.064, 0.13, 0.0, 0.05, 0.042), _sec_y(0.1, 0.134, 0.0, 0.036, 0.034), _sec_y(0.15, 0.134, 0.0, 0.033, 0.031),
		_sec_y(0.2, 0.13, 0.0, 0.036, 0.032), _sec_y(0.232, 0.126, 0.0, 0.042, 0.034), _sec_y(0.254, 0.124, 0.0, 0.042, 0.033), _sec_y(0.264, 0.122, 0.0, 0.034, 0.026), _sec_y(0.268, 0.12, 0.0, 0.02, 0.014)])
	_hull(b, "Black", [_sec_x(0.13, 0.226, 0.0, 0.038, 0.032), _sec_x(0.09, 0.224, 0.0, 0.034, 0.03), _sec_x(0.03, 0.222, 0.0, 0.027, 0.026), _sec_x(-0.06, 0.223, 0.0, 0.026, 0.025),
		_sec_x(-0.115, 0.222, 0.0, 0.029, 0.027), _sec_x(-0.135, 0.218, 0.0, 0.034, 0.028)])
	# the head: a deep nose, a plated face plate on its end
	_hull(b, "Black", [_sec_y(0.128, -0.155, 0.0, 0.02, 0.021), _sec_y(0.136, -0.155, 0.0, 0.026, 0.026), _sec_y(0.18, -0.154, 0.0, 0.028, 0.028), _sec_y(0.228, -0.153, 0.0, 0.028, 0.028),
		_sec_y(0.248, -0.152, 0.0, 0.024, 0.024), _sec_y(0.254, -0.151, 0.0, 0.014, 0.014)])
	b.box("Chrome", Vector3(-0.1845, 0.142, -0.017), Vector3(-0.181, 0.232, 0.017))
	# needle bar, needle, presser bar and foot, the lever that lifts it
	b.cyl("Chrome", Vector3(-0.15, 0.09, 0.006), Vector3(-0.15, 0.13, 0.006), 0.0038, 10)
	b.cyl("Chrome", Vector3(-0.15, 0.056, 0.006), Vector3(-0.15, 0.092, 0.006), 0.0011, 6)
	b.lathe("Chrome", Vector3(-0.15, 0.086, 0.006), Vector3.UP, [[0.0, 0.0], [0.006, 0.001], [0.006, 0.009], [0.0, 0.01]], 10)
	b.cyl("Chrome", Vector3(-0.15, 0.064, -0.010), Vector3(-0.15, 0.13, -0.010), 0.0032, 10)
	b.box("Chrome", Vector3(-0.158, 0.054, -0.014), Vector3(-0.1525, 0.0565, 0.02))
	b.box("Chrome", Vector3(-0.1475, 0.054, -0.014), Vector3(-0.142, 0.0565, 0.02))
	b.box("Chrome", Vector3(-0.155, 0.0565, -0.0135), Vector3(-0.145, 0.066, -0.0065))
	b.cyl("Chrome", Vector3(-0.15, 0.142, -0.024), Vector3(-0.142, 0.135, -0.05), 0.0028, 8)
	# thread tension: two discs, a spring, a knurled nut
	b.lathe("Chrome", Vector3(-0.142, 0.172, 0.0265), Vector3.BACK, [[0.0, 0.0], [0.013, 0.001], [0.014, 0.003], [0.009, 0.0045], [0.014, 0.006], [0.013, 0.008], [0.006, 0.009], [0.006, 0.018], [0.009, 0.0185], [0.009, 0.025], [0.0, 0.026]], 18)
	# handwheel: a rim, a hub and spokes, the bright clutch nut
	var c := Vector3(0.182, 0.222, 0.0)
	b.cyl("Chrome", c - Vector3(0.022, 0, 0), c, 0.009, 12)
	b.lathe("Chrome", c, Vector3.RIGHT, [[0.053, 0.002], [0.056, 0.0], [0.062, 0.002], [0.064, 0.009], [0.062, 0.016], [0.056, 0.018], [0.053, 0.016], [0.053, 0.002]], 32)
	for k in 5:
		var a := TAU * k / 5.0
		var d := Vector3(0, cos(a), sin(a))
		b.cyl("Black", c + Vector3(0.009, 0, 0) + d * 0.012, c + Vector3(0.009, 0, 0) + d * 0.055, 0.0052, 8, 0, false)
	b.lathe("Chrome", c - Vector3(0.002, 0, 0), Vector3.RIGHT, [[0.0, 0.0], [0.018, 0.0], [0.018, 0.018], [0.013, 0.02], [0.013, 0.027], [0.011, 0.029], [0.0, 0.03]], 20)
	# spool pins and a cone of red thread, the thread down to the needle
	b.cyl("Chrome", Vector3(0.07, 0.248, 0.0), Vector3(0.07, 0.3, 0.0), 0.0016, 6)
	b.lathe("PaintRed", Vector3(0.07, 0.2525, 0.0), Vector3.UP, [[0.0, 0.0], [0.013, 0.0], [0.013, 0.003], [0.010, 0.005], [0.010, 0.031], [0.013, 0.033], [0.013, 0.036], [0.0, 0.036]], 16)
	b.cyl("PaintRed", Vector3(0.062, 0.268, 0.004), Vector3(-0.142, 0.176, 0.034), 0.0005, 4, 0, false)
	b.cyl("PaintRed", Vector3(-0.142, 0.176, 0.034), Vector3(-0.15, 0.066, 0.0075), 0.0005, 4, 0, false)
	# the gold: lines along the arm and the bed, the maker's scroll on the pillar
	b.box("Brass", Vector3(-0.10, 0.2085, 0.0262), Vector3(0.05, 0.2095, 0.0268))
	b.box("Brass", Vector3(-0.10, 0.2355, 0.0252), Vector3(0.05, 0.2365, 0.0258))
	for q: Array in [[-0.185, 0.185, 0.0695, 0.0705], [-0.185, 0.185, -0.0705, -0.0695]]:
		b.box("Brass", Vector3(q[0], 0.052, q[2]), Vector3(q[1], 0.0523, q[3]))
	b.lathe("Brass", Vector3(0.134, 0.155, 0.0305), Vector3.BACK, [[0.0, 0.0012], [0.013, 0.0012], [0.015, 0.0008], [0.015, 0.0]], 20)
	# a shirt sleeve left under the foot
	b.soft("ClothWhite", Vector3(-0.13, 0.0535, 0.03), Vector3(0.05, 0, 0.01), Vector3(0, 0, 0.075), 0.006, 9, 0.5)

## 紅洋裝 on a wire hanger: short puffed sleeves, a round collar, a waist, a full skirt in folds.
## The hook is at the origin, the dress hangs down from it, its front at +Z, its back near z = -0.03.
static func red_dress(b: MeshBuilder) -> void:
	var key := "ClothRed"
	var n := 72
	var P: Array = []
	# [y, half width, half depth, how deep the folds are, how far forward]
	for q: Array in [[-0.105, 0.065, 0.045, 0.0, 0.0], [-0.115, 0.105, 0.052, 0.0, 0.0], [-0.14, 0.165, 0.058, 0.0, 0.0], [-0.17, 0.182, 0.064, 0.0, 0.0], [-0.22, 0.176, 0.076, 0.002, 0.004],
		[-0.29, 0.182, 0.086, 0.003, 0.008], [-0.36, 0.160, 0.076, 0.003, 0.006], [-0.42, 0.138, 0.064, 0.002, 0.0], [-0.445, 0.136, 0.062, 0.001, 0.0], [-0.47, 0.142, 0.066, 0.006, 0.0],
		[-0.54, 0.176, 0.082, 0.014, 0.0], [-0.64, 0.208, 0.096, 0.020, 0.0], [-0.76, 0.232, 0.106, 0.024, 0.0], [-0.90, 0.252, 0.114, 0.027, 0.0], [-1.02, 0.264, 0.118, 0.029, 0.0], [-1.035, 0.264, 0.118, 0.029, 0.0]]:
		var row: Array = []
		for i in n:
			var a := TAU * i / n
			var f := 1.0 + float(q[3]) / float(q[2]) * (0.62 * sin(a * 11.0 + q[0] * 1.3) + 0.38 * sin(a * 7.0 - q[0] * 3.0 + 1.0))
			row.append(Vector3(cos(a) * float(q[1]) * (0.5 + 0.5 * f), q[0], maxf(sin(a) * float(q[2]) * f, -0.028 - 0.012 * absf(sin(a * 11.0))) + float(q[4]) * maxf(0.0, sin(a)) + 0.02))
		P.append(row)
	b.grid_surface(key, P, true, false)
	# the inside of the skirt, seen from below, and the turned-up hem
	var In: Array = []
	for j in [13, 14, 15]:
		var row: Array = []
		for v: Vector3 in P[j]:
			row.append(Vector3(v.x * 0.985, v.y + (0.0 if j < 15 else 0.001), (v.z - 0.02) * 0.97 + 0.02))
		In.append(row)
	b.grid_surface(key, In, true, true)
	# sleeves: puffed, gathered in a band
	for sx: float in [-1.0, 1.0]:
		var S: Array = []
		for q: Array in [[0.155, -0.150, 0.03, 0.045], [0.185, -0.165, 0.05, 0.058], [0.215, -0.195, 0.057, 0.062], [0.238, -0.235, 0.052, 0.058], [0.246, -0.262, 0.042, 0.048], [0.249, -0.276, 0.041, 0.047]]:
			var row: Array = []
			var tilt := 0.95
			for i in 24:
				var a := TAU * i / 24.0
				var g := 1.0 + 0.05 * sin(a * 8.0)
				var u := cos(a) * float(q[2]) * g
				row.append(Vector3(sx * (float(q[0]) + u * cos(tilt)), float(q[1]) + u * sin(tilt), sin(a) * float(q[3]) * g + 0.022))
			S.append(row)
		b.grid_surface(key, S, true, false)
		b.cap("Black", S[-1], Vector3(sx * 0.4, -0.9, 0))
	# collar, belt with its buckle, a row of buttons
	for sx: float in [-1.0, 1.0]:
		b.soft("ClothWhite", Vector3(sx * 0.045, -0.126, 0.064), Vector3(sx * 0.044, -0.018, 0.0), Vector3(sx * 0.012, -0.022, 0.012), 0.006, 3, 0.2)
	var B: Array = []
	for q: Array in [[-0.452, 0.0], [-0.448, 0.003], [-0.428, 0.003], [-0.424, 0.0]]:
		var row: Array = []
		for i in 40:
			var a := TAU * i / 40.0
			row.append(Vector3(cos(a) * (0.139 + q[1]), q[0], maxf(sin(a) * (0.0655 + q[1]), -0.030) + 0.02))
		B.append(row)
	b.grid_surface("ClothRed", B, true, false)
	b.box("Brass", Vector3(-0.016, -0.451, 0.088), Vector3(0.016, -0.425, 0.0905))
	for k in 5:
		b.lathe("White", Vector3(0, -0.17 - k * 0.052, 0.0865 + [0.0, 0.0115, 0.022, 0.019, 0.006][k]), Vector3.BACK, [[0.0, 0.004], [0.0055, 0.0035], [0.0065, 0.001], [0.0065, -0.004]], 12)
	# the hanger, its hook, the nail in the wall
	b.cyl("Steel", Vector3(0, -0.1, 0.012), Vector3(0, -0.03, 0.012), 0.0017, 6)
	b.cyl("Steel", Vector3(0, -0.03, 0.012), Vector3(0.012, -0.012, 0.012), 0.0017, 6)
	b.cyl("Steel", Vector3(0.012, -0.012, 0.012), Vector3(0.0, 0.0, 0.012), 0.0017, 6)
	b.cyl("Iron", Vector3(0, -0.004, -0.04), Vector3(0, -0.004, 0.03), 0.0022, 6)
	# the slip of paper pinned on it
	b.quad("Paper", Vector3(0.085, -0.225, 0.1045), 0.05, 0.075, Vector3(0.18, 0.06, 1.0).normalized())
