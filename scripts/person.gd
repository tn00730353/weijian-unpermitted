extends RefCounted
## The people of 違建, from the MakeHuman human model (CC0; built by tools/make_person.py): the
## inspector you see in the mirrors, and the old man in the altar portrait. Real body and face
## proportions, skinned and posed with MakeHuman's skeleton, clothes cut from the body, short
## hair, a baked skin texture, MakeHuman's eyes. Feet at the origin, facing -Z. Every mesh goes
## on `layer`.

const DIR := "res://assets/person/"

static var _cache := {}

static func points(who: String = "inspector") -> Dictionary:
	if not _cache.has(who):
		var f := FileAccess.open(DIR + who + ".json", FileAccess.READ)
		_cache[who] = JSON.parse_string(f.get_as_text()) if f else {}
	return _cache[who]

static func _v(a) -> Vector3:
	return Vector3(a[0], a[1], a[2])

static func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func _mat(c: Color, rough: float, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if tex:
		m.albedo_texture = tex
	return m

static func _cloth(c: Color, rough: float, scale: float) -> StandardMaterial3D:
	var m := _mat(c, rough, _tex(DIR + "weave.png"))
	# the weave is tiny; triplanar keeps it the same size all over the garment
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func materials(who: String, shirt_col: Color = Color(0.72, 0.66, 0.5)) -> Dictionary:
	var skin := _mat(Color.WHITE, 0.52, _tex(DIR + who + "_skin.jpg"))
	skin.subsurf_scatter_enabled = true
	skin.subsurf_scatter_strength = 0.32
	skin.subsurf_scatter_skin_mode = true
	skin.metallic_specular = 0.42
	var sn := _tex(DIR + who + "_skin_n.png")
	if sn:
		skin.normal_enabled = true
		skin.normal_texture = sn
		skin.normal_scale = 0.6
	var hair := _mat(Color.WHITE, 0.86, _tex(DIR + who + "_hair.jpg"))
	hair.metallic_specular = 0.45
	hair.roughness = 0.58
	var hn := _tex(DIR + who + "_hair_n.png")
	if hn:
		hair.normal_enabled = true
		hair.normal_texture = hn
		hair.normal_scale = 0.7
	var eyes := _mat(Color.WHITE, 0.12, _tex(DIR + "eye.png"))
	# the eye's outer shell is the clear cornea: the texture is transparent there
	eyes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	eyes.alpha_scissor_threshold = 0.5
	eyes.metallic_specular = 0.7
	var vest := _mat(Color.WHITE, 0.7, _tex(DIR + who + "_vest.jpg"))
	vest.emission_enabled = true
	vest.emission = Color(0.16, 0.2, 0.0)
	vest.cull_mode = BaseMaterial3D.CULL_DISABLED
	return {
		"Skin": skin, "Hair": hair, "Eyes": eyes, "Vest": vest,
		"Shirt": _cloth(shirt_col, 0.92, 90.0),
		"Jacket": _cloth(Color(0.1, 0.1, 0.11), 0.9, 70.0),
		"Trousers": _cloth(Color(0.14, 0.14, 0.16), 0.88, 80.0),
		"Shoes": _mat(Color(0.05, 0.032, 0.022), 0.32),
	}

## Puts the person under parent and returns a node at the head (the 拆 on the forehead hangs on it).
static func build(parent: Node3D, layer: int, who: String = "inspector", shirt_col: Color = Color(0.72, 0.66, 0.5)) -> Node3D:
	var mesh := load(DIR + who + ".obj") as Mesh
	var mi := MeshInstance3D.new()
	mi.name = "Person"
	mi.mesh = mesh
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mats := materials(who, shirt_col)
	if mesh:
		for i in mesh.get_surface_count():
			var nm: String = mesh.surface_get_name(i)
			if mats.has(nm):
				mi.set_surface_override_material(i, mats[nm])
	parent.add_child(mi)
	var pts := points(who)
	var head := Node3D.new()
	head.name = "Head"
	parent.add_child(head)
	if pts.has("vest_back"):
		var lb := Label3D.new()
		lb.text = "違建稽查"
		lb.font_size = 48
		lb.pixel_size = 0.0016
		lb.modulate = Color(0.06, 0.06, 0.06)
		lb.outline_size = 0
		lb.layers = layer
		lb.position = _v(pts["vest_back"]) + Vector3(0, 0, 0.006)
		parent.add_child(lb)
		var lf := Label3D.new()
		lf.text = "市政府"
		lf.font_size = 32
		lf.pixel_size = 0.0011
		lf.modulate = Color(0.06, 0.06, 0.06)
		lf.outline_size = 0
		lf.layers = layer
		lf.rotation.y = PI
		lf.position = _v(pts["vest_front"]) + Vector3(-0.08, 0.03, -0.006)
		parent.add_child(lf)
	return head

## Where the 拆 goes on the forehead (in the person's own space), and which way it faces.
static func forehead() -> Array:
	var pts := points("inspector")
	if pts.has("forehead"):
		return [_v(pts["forehead"]), _v(pts["forehead_normal"])]
	return [Vector3(0, 1.62, -0.1), Vector3(0, 0, -1)]

## Where the right hand holds the torch.
static func grip() -> Vector3:
	var pts := points("inspector")
	return _v(pts["grip"]) if pts.has("grip") else Vector3(0.22, 1.11, -0.47)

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
