extends Node3D
## 馬桶: the white sit-down toilet of a 1970s flat, with water standing in it, that can be flushed.
## Its own space: the origin on the floor at the wall, +Z out from the wall, +X to the right.
##
## The china is one unbroken skin that runs up the foot, over the rolled rim and down into the bowl
## to the trap, so there is no seam to see through and no two faces in one plane. Pressing 互動
## pushes the lever: water runs down from under the rim, turns, drains away and comes back.

const SEG := 40
const LEVEL := 0.222            # the standing water, metres over the floor
const LOW := 0.150              # as far as it sinks
const BOWL_Z := 0.42

static var _mesh := {}          # the parts, made once: every flat has the same model

var building: Node3D
var seat_key := "White"
var flushes := 0
var _t := -1.0                  # seconds into the flush, -1 at rest
var _water: MeshInstance3D
var _run: MeshInstance3D
var _wm: ShaderMaterial
var _rm: ShaderMaterial
var _lever: Node3D
var _again := -1.0              # until the one upstairs is heard

const WATER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
uniform float swirl = 0.0;
uniform float foam = 0.0;
uniform vec3 tint : source_color = vec3(0.30, 0.36, 0.35);
uniform float murk = 0.0;
varying vec2 p;
float h(vec2 q) { return fract(sin(dot(q, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float surf(vec2 q) {
	float r = length(q);
	float a = atan(q.y, q.x);
	float still = (n(q * 5.0 + TIME * 0.15) - 0.5) * 0.10;
	float arms = sin(a * 3.0 + r * 9.0 + TIME * 11.0) * 0.5 + n(vec2(a * 2.0, r * 7.0 + TIME * 5.0)) * 0.8;
	return still + swirl * (arms * 0.35 - (1.0 - r) * 0.8);
}
void vertex() { p = UV * 2.0 - 1.0; }
void fragment() {
	float e = 0.03;
	float a = surf(p);
	vec3 nm = normalize(vec3((a - surf(p + vec2(e, 0.0))) * 1.4, (a - surf(p + vec2(0.0, e))) * 1.4, 0.3));
	NORMAL = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	float r = length(p);
	float f = foam * smoothstep(0.52, 0.8, n(p * 9.0 + vec2(TIME * 2.3, -TIME)) + 0.25 * r);
	ALBEDO = mix(tint, vec3(0.82, 0.86, 0.85), f);
	ROUGHNESS = mix(0.04, 0.5, f);
	METALLIC = 0.0;
	SPECULAR = 0.75;
	ALPHA = clamp(0.42 + murk * 0.5 + f * 0.5 + (1.0 - r) * 0.18, 0.0, 0.97);
}
"""
const RUN := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform float pour = 0.0;
uniform vec3 tint : source_color = vec3(0.75, 0.80, 0.80);
float h(vec2 q) { return fract(sin(dot(q, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	// streaks that lean as they fall, the way the holes under the rim are drilled
	vec2 q = vec2(UV.x * 46.0 + UV.y * 5.0, UV.y * 3.0 - TIME * 6.5);
	float s = n(q) * 0.65 + n(q * vec2(2.1, 1.7)) * 0.35;
	ALBEDO = tint;
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	ALPHA = pour * smoothstep(0.36, 0.72, s) * 0.8;
}
"""

## A ring of a rounded, squared-off oval: e 2 is an ellipse, more is squarer.
static func _ring(y: float, z: float, ax: float, az: float, e: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in SEG:
		var a := TAU * i / SEG
		var c := cos(a)
		var s := sin(a)
		out.append(Vector3(ax * signf(c) * pow(absf(c), 2.0 / e), y, z + az * signf(s) * pow(absf(s), 2.0 / e)))
	return out

## A skin over rings in the order given, its outside to the left of the way the profile runs
## (up the outside, over the top, down the inside). ends: close the first and the last ring.
static func _skin(st: SurfaceTool, rows: Array, close0 := false, close1 := false, loop := false) -> void:
	var R: Array = []
	for q: Array in rows:
		R.append(_ring(q[0], q[1], q[2], q[3], q[4]))
	var m := R.size()
	var N: Array = []
	for j in m:
		var jn := (j + 1) % m if loop else mini(j + 1, m - 1)
		var jp := (j - 1 + m) % m if loop else maxi(j - 1, 0)
		var row := PackedVector3Array()
		for i in SEG:
			var du: Vector3 = R[j][(i + 1) % SEG] - R[j][(i - 1 + SEG) % SEG]
			var dv: Vector3 = R[jn][i] - R[jp][i]
			row.append(dv.cross(du).normalized())
		N.append(row)
	for j in (m if loop else m - 1):
		var k := (j + 1) % m
		for i in SEG:
			var i1 := (i + 1) % SEG
			for t: Array in [[[j, i], [j, i1], [k, i1]], [[j, i], [k, i1], [k, i]]]:
				_tri(st, t, R, N, m)
	for e: Array in [[close0, 0, -1.0], [close1, m - 1, 1.0]]:
		if e[0]:
			var ring: PackedVector3Array = R[e[1]]
			var mid := Vector3.ZERO
			for q in ring:
				mid += q / SEG
			# up or down, whichever way the skin was going when it stopped
			var up := Vector3.UP * (1.0 if (N[e[1]][0] as Vector3).y * 0.0 + float(e[2]) > 0.0 else -1.0)
			for i in SEG:
				var a: Vector3 = ring[i]
				var b: Vector3 = ring[(i + 1) % SEG]
				var w := [mid, a, b] if (b - mid).cross(a - mid).dot(up) > 0.0 else [mid, b, a]
				for q: Vector3 in w:
					st.set_normal(up)
					st.set_uv(Vector2(q.x, q.z) + Vector2(0.5, 0.5))
					st.add_vertex(q)

static func _tri(st: SurfaceTool, t: Array, R: Array, N: Array, m: int) -> void:
	var a: Vector3 = R[t[0][0]][t[0][1]]
	var b: Vector3 = R[t[1][0]][t[1][1]]
	var c: Vector3 = R[t[2][0]][t[2][1]]
	var nm: Vector3 = N[t[0][0]][t[0][1]] + N[t[1][0]][t[1][1]] + N[t[2][0]][t[2][1]]
	var g := (c - a).cross(b - a)
	if g.length_squared() < 1e-16:
		return
	var o := [0, 1, 2] if g.dot(nm) >= 0.0 else [0, 2, 1]
	for k: int in o:
		st.set_normal(N[t[k][0]][t[k][1]])
		st.set_uv(Vector2(float(t[k][1] if t[k][1] != 0 or t[(k + 1) % 3][1] < SEG / 2 else SEG) / SEG, float(t[k][0]) / m))
		st.add_vertex(R[t[k][0]][t[k][1]])

static func _done(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()

static func _parts() -> Dictionary:
	if not _mesh.is_empty():
		return _mesh
	var st := SurfaceTool.new()
	var z := BOWL_Z
	# ---- the china: foot, bowl, rolled rim, inside, trap ----
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_skin(st, [
		[0.0, z - 0.05, 0.118, 0.182, 2.9], [0.012, z - 0.05, 0.118, 0.182, 2.9], [0.022, z - 0.05, 0.110, 0.172, 2.8],
		[0.08, z - 0.055, 0.100, 0.155, 2.6], [0.15, z - 0.05, 0.104, 0.160, 2.5], [0.21, z - 0.035, 0.122, 0.182, 2.4],
		[0.27, z - 0.018, 0.150, 0.212, 2.3], [0.32, z - 0.006, 0.172, 0.236, 2.25], [0.355, z, 0.184, 0.250, 2.2],
		[0.378, z, 0.187, 0.253, 2.2], [0.389, z, 0.185, 0.251, 2.2], [0.396, z, 0.179, 0.245, 2.2], [0.399, z, 0.169, 0.235, 2.2],
		[0.398, z, 0.158, 0.224, 2.2], [0.393, z, 0.150, 0.216, 2.2], [0.383, z, 0.147, 0.212, 2.2], [0.366, z, 0.147, 0.212, 2.2],
		[0.360, z, 0.151, 0.216, 2.2],                       # the lip the water comes from under
		[0.345, z, 0.153, 0.217, 2.2], [0.315, z + 0.002, 0.142, 0.200, 2.15], [0.28, z + 0.004, 0.122, 0.170, 2.1],
		[0.25, z + 0.006, 0.100, 0.138, 2.05], [0.225, z + 0.008, 0.080, 0.108, 2.0], [0.20, z + 0.008, 0.066, 0.086, 2.0],
		[0.16, z + 0.004, 0.056, 0.068, 2.0], [0.12, z - 0.006, 0.050, 0.056, 2.0], [0.09, z - 0.02, 0.046, 0.048, 2.0]], false, true)
	# the shelf the tank stands on, joined to the back of the bowl
	_skin(st, [[0.255, 0.115, 0.095, 0.105, 4.5], [0.30, 0.115, 0.128, 0.108, 4.5], [0.35, 0.115, 0.150, 0.110, 4.5],
		[0.383, 0.115, 0.153, 0.111, 4.5], [0.391, 0.115, 0.150, 0.108, 4.5], [0.394, 0.115, 0.142, 0.100, 4.5]], true, true)
	# the tank, a little wider at the top
	_skin(st, [[0.396, 0.100, 0.186, 0.078, 6.0], [0.402, 0.100, 0.193, 0.085, 6.0], [0.55, 0.100, 0.199, 0.088, 6.0],
		[0.735, 0.100, 0.205, 0.090, 6.0]], true, true)
	# its lid: overhanging, soft edges
	_skin(st, [[0.738, 0.101, 0.207, 0.092, 6.0], [0.741, 0.101, 0.215, 0.098, 6.0], [0.760, 0.101, 0.217, 0.100, 6.0],
		[0.769, 0.101, 0.213, 0.096, 6.0], [0.773, 0.101, 0.203, 0.086, 5.5], [0.775, 0.101, 0.17, 0.06, 5.0]], true, true)
	_mesh.china = _done(st)
	# ---- the seat: a rounded ring lying on the rim, its underside a little off it ----
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_skin(st, [[0.4035, z, 0.186, 0.252, 2.2], [0.408, z, 0.191, 0.257, 2.2], [0.415, z, 0.191, 0.257, 2.2], [0.4205, z, 0.185, 0.251, 2.2],
		[0.4225, z, 0.172, 0.237, 2.2], [0.4215, z, 0.150, 0.214, 2.2], [0.4175, z, 0.130, 0.193, 2.15], [0.411, z, 0.122, 0.185, 2.15],
		[0.405, z, 0.124, 0.187, 2.15], [0.4035, z, 0.134, 0.197, 2.15]], false, false, true)
	_mesh.seat = _done(st)
	# ---- the lid: a shallow dish, lying flat here; it is stood up against the tank below ----
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_skin(st, [[0.004, 0.247, 0.160, 0.225, 2.2], [0.0, 0.247, 0.182, 0.247, 2.2], [0.003, 0.247, 0.188, 0.253, 2.2], [0.010, 0.247, 0.189, 0.254, 2.2],
		[0.016, 0.247, 0.184, 0.249, 2.2], [0.020, 0.247, 0.168, 0.233, 2.2], [0.024, 0.247, 0.10, 0.15, 2.1]], true, true)
	_mesh.lid = _done(st)
	# ---- the water: a disc, its rim against the china ----
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := _ring(0.0, 0.0, 1.0, 1.0, 2.0)
	for i in SEG:
		for q: Vector3 in [Vector3.ZERO, ring[i], ring[(i + 1) % SEG]]:
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(1, 0, 0, 1))
			st.set_uv(Vector2(q.x, q.z) * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex(q)
	_mesh.water = _done(st)
	# ---- the sheet that runs down inside while it flushes, a hair off the china ----
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_skin(st, [[0.358, z, 0.1495, 0.2145, 2.2], [0.345, z, 0.1505, 0.2145, 2.2], [0.315, z + 0.002, 0.1395, 0.1975, 2.15], [0.28, z + 0.004, 0.1195, 0.1675, 2.1],
		[0.25, z + 0.006, 0.0975, 0.1355, 2.05], [0.225, z + 0.008, 0.0775, 0.1055, 2.0], [0.20, z + 0.008, 0.0635, 0.0835, 2.0], [0.16, z + 0.004, 0.0535, 0.0655, 2.0]])
	_mesh.run = _done(st)
	return _mesh

## How wide the bowl is at a height, half (across, along) and where its middle is.
static func _at(y: float) -> Vector3:
	var P := [[0.09, 0.046, 0.048, -0.02], [0.12, 0.050, 0.056, -0.006], [0.16, 0.056, 0.068, 0.004], [0.20, 0.066, 0.086, 0.008],
		[0.225, 0.080, 0.108, 0.008], [0.25, 0.100, 0.138, 0.006], [0.28, 0.122, 0.170, 0.004]]
	for i in P.size() - 1:
		if y <= P[i + 1][0]:
			var k := clampf((y - P[i][0]) / (P[i + 1][0] - P[i][0]), 0.0, 1.0)
			return Vector3(lerpf(P[i][1], P[i + 1][1], k), lerpf(P[i][2], P[i + 1][2], k), lerpf(P[i][3], P[i + 1][3], k))
	return Vector3(0.122, 0.170, 0.004)

func _put(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.visibility_range_end = 16.0       # never seen from another flat
	add_child(mi)
	return mi

func _ready() -> void:
	var p := _parts()
	var china := StandardMaterial3D.new()
	china.albedo_color = Color(0.8, 0.8, 0.76)
	china.roughness = 0.14
	china.metallic_specular = 0.6
	_put(p.china, china)
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.74, 0.73, 0.68) if seat_key == "White" else Color(0.035, 0.034, 0.033)
	plastic.roughness = 0.32
	_put(p.seat, plastic)
	var lid := _put(p.lid, plastic)
	lid.transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(94.0)), Vector3(0, 0.424, 0.219))
	# the hinge pins, the lever, the supply pipe with its stop valve
	var b := MeshBuilder.new(building.lib)
	for sx: float in [-0.072, 0.072]:
		b.lathe("Steel", Vector3(sx, 0.394, 0.212), Vector3.UP, [[0.0, 0.0], [0.011, 0.0], [0.011, 0.012], [0.007, 0.014], [0.007, 0.026], [0.0, 0.028]], 14)
	b.cyl("Steel", Vector3(-0.10, 0.4215, 0.212), Vector3(0.10, 0.4215, 0.212), 0.0055, 10)
	b.lathe("Steel", Vector3(0.145, 0.075, 0.0), Vector3.BACK, [[0.0, 0.0], [0.021, 0.0], [0.019, 0.004], [0.008, 0.006], [0.008, 0.03], [0.012, 0.031], [0.012, 0.05], [0.0, 0.052]], 14)
	b.lathe("Steel", Vector3(0.145, 0.082, 0.040), Vector3.UP, [[0.0065, 0.0], [0.009, 0.008], [0.009, 0.018], [0.0048, 0.021], [0.0048, 0.318], [0.0, 0.32]], 12)
	b.lathe("Steel", Vector3(0.145, 0.075, 0.052), Vector3.BACK, [[0.004, 0.0], [0.004, 0.008], [0.016, 0.009], [0.017, 0.016], [0.013, 0.02], [0.0, 0.021]], 8)
	b.finalize(self)
	_lever = Node3D.new()
	_lever.position = Vector3(-0.135, 0.69, 0.1895)
	add_child(_lever)
	var lb := MeshBuilder.new(building.lib)
	lb.lathe("Steel", Vector3.ZERO, Vector3.BACK, [[0.0, 0.0], [0.016, 0.0], [0.016, 0.004], [0.009, 0.007], [0.009, 0.018], [0.0, 0.019]], 16)
	lb.cyl("Steel", Vector3(0, 0, 0.014), Vector3(-0.058, -0.006, 0.017), 0.0048, 10)
	lb.sphere("Steel", Vector3(-0.060, -0.0062, 0.017), 0.0075)
	lb.finalize(_lever)
	# the water
	_wm = ShaderMaterial.new()
	_wm.shader = _shader(WATER)
	_water = _put(p.water, _wm)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rm = ShaderMaterial.new()
	_rm.shader = _shader(RUN)
	_run = _put(p.run, _rm)
	_run.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_run.visible = false
	_level(LEVEL)
	set_process(false)

static var _sh := {}
static func _shader(code: String) -> Shader:
	if not _sh.has(code):
		var s := Shader.new()
		s.code = code
		_sh[code] = s
	return _sh[code]

func level() -> float:
	return _water.position.y

func _level(y: float) -> void:
	var a := _at(y)
	_water.position = Vector3(0, y, BOWL_Z + a.z)
	_water.scale = Vector3(a.x + 0.002, 1.0, a.y + 0.002)

func busy() -> bool:
	return _t >= 0.0

## 互動: the lever goes down. Returns the line to show.
func press() -> String:
	if busy():
		return "水箱還沒滿。壓柄鬆鬆的，壓下去沒有反應。"
	flushes += 1
	_t = 0.0
	set_process(true)
	building.play_at("Click", _lever.global_position, -8.0, 0.8)
	building.play_at("Flush", global_position + Vector3.UP * 0.4, -5.0, 1.0)
	building.did.emit("flush")
	if flushes == 2:
		_again = 9.5
	return ["水嘩啦一聲沖下去，轉了好幾圈。這棟樓早就停水了。",
		"沖得很乾淨。水聲停下來以後，樓上也沖了一次。",
		"沖上來的水是鐵鏽色的，慢慢才變清。水面上漂著一根很長的頭髮。"][mini(flushes - 1, 2)]

const SPAN := 9.0

func _process(dt: float) -> void:
	if _again > 0.0:
		_again -= dt
		if _again <= 0.0:
			building.play_at("Flush", global_position + Vector3.UP * 3.4, -17.0, 0.86)
	if _t < 0.0:
		if _again <= 0.0:
			set_process(false)
		return
	_t += dt
	var t := _t
	# the lever: down at once, held a moment, back
	_lever.rotation.z = 0.5 * (smoothstep(0.0, 0.12, t) - smoothstep(0.7, 1.1, t))
	# the sheet off the rim, 0.15 to 3.6 s, then a thin run while the tank fills
	var pour := smoothstep(0.15, 0.5, t) * (1.0 - smoothstep(2.8, 3.8, t)) + 0.16 * smoothstep(3.6, 4.2, t) * (1.0 - smoothstep(7.4, 8.4, t))
	_run.visible = pour > 0.01
	_rm.set_shader_parameter("pour", pour)
	# up a little, round, down with a gulp, and slowly back
	var y := LEVEL + 0.026 * smoothstep(0.2, 1.0, t) * (1.0 - smoothstep(1.1, 1.6, t))
	y = lerpf(y, LOW, smoothstep(1.2, 2.9, t))
	y = lerpf(y, LEVEL, smoothstep(3.6, 8.6, t))
	_level(y)
	_wm.set_shader_parameter("swirl", smoothstep(0.3, 1.0, t) * (1.0 - smoothstep(3.0, 5.0, t)))
	_wm.set_shader_parameter("foam", smoothstep(0.2, 0.8, t) * (1.0 - smoothstep(3.0, 6.0, t)))
	if flushes >= 3:
		var rust := smoothstep(3.4, 5.0, t) * (1.0 - 0.85 * smoothstep(7.0, SPAN, t))
		_wm.set_shader_parameter("tint", Vector3(0.30, 0.36, 0.35).lerp(Vector3(0.20, 0.055, 0.02), rust))
		_wm.set_shader_parameter("murk", rust)
	if t >= SPAN:
		_t = -1.0
		_level(LEVEL)
		_run.visible = false
		_lever.rotation.z = 0.0
