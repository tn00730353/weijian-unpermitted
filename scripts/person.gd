extends RefCounted
## The people of 違建. The inspector you see in the mirrors is Business_Male_02 of the Microsoft
## Rocketbox avatar library (MIT; assets/rocketbox): a rigged, photo-textured man in shirt, tie
## and suit, posed here with his own skeleton so he holds the torch at his chest in his right
## hand. The old man in the altar portrait is built from the MakeHuman model (CC0,
## tools/make_person.py). Feet at the origin, facing -Z. Every mesh goes on `layer`.

const DIR := "res://assets/person/"
const RB := "res://assets/rocketbox/"
const RB_HEIGHT := 1.823
const HEIGHT := 1.71
const HIP := 0.88               # the hip joints above the soles, standing

static var _rb_pts := {}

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
	if who == "inspector" and ResourceLoader.exists(RB + "inspector.fbx"):
		return _build_rocketbox(parent, layer)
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

static func _rb_mat(part: String, sss: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(RB + "m008_%s_color.jpg" % part)
	m.normal_enabled = true
	m.normal_texture = _tex(RB + "m008_%s_normal.png" % part)
	m.roughness_texture = _tex(RB + "m008_%s_rough.jpg" % part)
	m.roughness = 1.0
	m.metallic_specular = 0.45
	if sss > 0.0:
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = sss
		m.subsurf_scatter_skin_mode = true
	return m

## Only the lap: the hips and legs of a person built by build(), for looking down at yourself on a
## chair. Seen from its own eyes the whole body is seen from inside (the chest is open at the neck
## and its lining is not drawn), so what is above the waist is left out and a shirt front closes it.
static func lap_only(root: Node3D, layer: int) -> void:
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk == null or mi.mesh == null or mi.skin == null or mi.name == "Vest":      # (the belly below has its colour)
			mi.visible = false
			continue
		var keep := {}
		for i in mi.skin.get_bind_count():
			var nm := str(mi.skin.get_bind_name(i))
			if nm == "" and mi.skin.get_bind_bone(i) >= 0:
				nm = sk.get_bone_name(mi.skin.get_bind_bone(i))
			for w: String in ["Pelvis", "Thigh", "Calf", "Foot", "Toe"]:
				if nm.contains(w):
					keep[i] = true
			if nm.ends_with("Spine"):
				keep[i] = true
		var out := ArrayMesh.new()
		var mats: Array = []
		for si in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(si)
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var wts: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var vn: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var per := bones.size() / maxi(vn, 1)
			var ok := PackedByteArray()
			ok.resize(vn)
			for v in vn:
				var s := 0.0
				for k in per:
					if keep.has(bones[v * per + k]):
						s += wts[v * per + k]
				ok[v] = 1 if s > 0.5 else 0
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var nx := PackedInt32Array()
			for t in range(0, ix.size(), 3):
				if ok[ix[t]] and ok[ix[t + 1]] and ok[ix[t + 2]]:
					nx.append_array([ix[t], ix[t + 1], ix[t + 2]])
			if nx.is_empty():
				continue
			a[Mesh.ARRAY_INDEX] = nx
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
			mats.append(mi.get_active_material(si))
		mi.mesh = out
		for i in mats.size():
			mi.set_surface_override_material(i, mats[i])
		mi.layers = layer
	# the shirt front: it closes the waist and is what you see of your own belly
	for c in root.find_children("*", "Skeleton3D", true, false):
		var sk := c as Skeleton3D
		if sk.find_bone("Bip01 Spine") < 0:
			continue
		var at := BoneAttachment3D.new()
		at.name = "ShirtFront"
		at.bone_name = "Bip01 Spine"
		sk.add_child(at)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 40
		sm.rings = 20
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.42, 0.59, 0.03)        # the vest, as in the mirror
		m.roughness = 0.95
		m.metallic_specular = 0.2
		m.normal_enabled = true
		m.normal_texture = _tex(DIR + "weave.png")
		m.normal_scale = 0.35
		m.uv1_scale = Vector3(26, 13, 1)
		var bm := MeshInstance3D.new()
		bm.name = "Belly"
		bm.mesh = sm
		bm.material_override = m
		bm.layers = layer
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bm.top_level = true
		at.add_child(bm)
		# the zip down the front
		var strip := MeshInstance3D.new()
		strip.mesh = sm
		var zip := StandardMaterial3D.new()
		zip.albedo_color = Color(0.05, 0.05, 0.05)
		zip.roughness = 0.9
		zip.metallic_specular = 0.1
		strip.material_override = zip
		strip.scale = Vector3(0.03, 1.012, 1.018)
		strip.layers = layer
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bm.add_child(strip)

static func _build_rocketbox(parent: Node3D, layer: int) -> Node3D:
	var sc: PackedScene = load(RB + "inspector.fbx")
	var who: Node3D = sc.instantiate()
	who.name = "Person"
	who.scale = Vector3.ONE * (HEIGHT / RB_HEIGHT)
	who.rotation.y = PI                       # the model looks along +z; the player along -z
	parent.add_child(who)
	var hair := StandardMaterial3D.new()
	hair.albedo_texture = _tex(RB + "m008_opacity_color.png")
	hair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	hair.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair.roughness = 0.85
	hair.metallic_specular = 0.2
	hair.albedo_color = Color(1.25, 1.2, 1.15)
	var mats := {"m008_body": _rb_mat("body", 0.0), "m008_head": _rb_mat("head", 0.3), "m008_opacity": hair}
	var sk: Skeleton3D = null
	for c in who.find_children("*", "", true, false):
		if c is Skeleton3D:
			sk = c
		elif c is MeshInstance3D:
			var mi: MeshInstance3D = c
			mi.layers = layer
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mi.mesh.get_surface_count():
				var nm: String = mi.mesh.surface_get_name(i)
				if mats.has(nm):
					mi.set_surface_override_material(i, mats[nm])
	if sk:
		_rb_vest(sk, layer)
	for c in who.find_children("*", "AnimationPlayer", true, false):
		c.queue_free()
	var head := Node3D.new()
	head.name = "Head"
	parent.add_child(head)
	if sk:
		var g := _rb_pose(sk)
		if not sk.is_inside_tree():
			# a skeleton posed before it is in the tree forgets it: pose it again once it is
			sk.tree_entered.connect(func() -> void: _rb_pose.call_deferred(sk), CONNECT_ONE_SHOT)
		var to_parent: Transform3D = who.transform
		var brow: Transform3D = g[sk.find_bone("Bip01 MMiddleEyebrow")]
		var hd: Transform3D = g[sk.find_bone("Bip01 Head")]
		var fore: Vector3 = brow.origin + Vector3(0, 0.032, -0.012)
		_rb_pts["forehead"] = to_parent * fore
		_rb_pts["forehead_normal"] = (to_parent.basis * Vector3(0, 0.25, 1)).normalized()
		var hand: Transform3D = g[sk.find_bone("Bip01 R Hand")]
		var mid: Vector3 = g[sk.find_bone("Bip01 R Finger2")].origin
		_rb_pts["grip"] = to_parent * (hand.origin.lerp(mid, 0.75) + Vector3(0.015, -0.01, 0.0))
	return head

const VEST_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D words : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 at;      // where this bit of cloth is on the standing figure, metres
varying float arm;    // how much of it belongs to the arm
void vertex() { at = vec3(UV, UV2.x); arm = UV2.y; }
void fragment() {
	float ax = abs(at.x);
	bool front = at.z > 0.0;
	if (at.y < 0.93 || at.y > 1.505 || arm > 0.30) discard;
	float neck = (at.y - 1.27) * 0.52;                       // the open V at the neck
	if (front && neck > 0.0 && ax < neck) discard;
	vec3 c = vec3(0.50, 0.70, 0.03);
	float rough = 0.78;
	float glow = 0.05;
	bool band = abs(at.y - 1.005) < 0.024 || abs(at.y - 1.125) < 0.024 || (at.y > 1.12 && abs(ax - 0.112) < 0.022);
	if (band) { c = vec3(0.60, 0.62, 0.64) * (0.94 + 0.06 * sin(at.x * 900.0) * sin(at.y * 900.0)); rough = 0.32; glow = 0.0; }
	else c *= 0.95 + 0.05 * sin(at.x * 1500.0) * sin(at.y * 1500.0);
	if (at.y < 0.942 || arm > 0.24 || (front && neck > 0.0 && ax < neck + 0.009)) c = vec3(0.34, 0.47, 0.03);     // the hem
	if (front && ax < 0.004) c = vec3(0.06);                    // the zip
	float w = 0.0;
	if (!front) {
		vec2 u = vec2(0.5 - at.x / 0.20, (1.335 - at.y) / 0.0875);
		if (u.x > 0.0 && u.x < 1.0 && u.y > 0.0 && u.y < 1.0) w = texture(words, vec2(u.x, u.y * 0.7)).r;
	} else {
		vec2 u = vec2(0.5 + (at.x - 0.052) / 0.088, (1.225 - at.y) / 0.0165);
		if (u.x > 0.0 && u.x < 1.0 && u.y > 0.0 && u.y < 1.0) w = texture(words, vec2(u.x, 0.775 + u.y * 0.2)).r;
	}
	ALBEDO = mix(c, vec3(0.03), w);
	EMISSION = c * glow * (1.0 - w);
	ROUGHNESS = rough;
	SPECULAR = band ? 0.8 : 0.3;
	if (!FRONT_FACING) ALBEDO *= 0.5;
}
"""

## The inspector's vest over the jacket: the cloth of the body's own chest and back, let out a
## finger's breadth, so it bends with every pose; the shader cuts it to shape (hem, armholes, neck).
static func _rb_vest(sk: Skeleton3D, layer: int) -> void:
	var src: MeshInstance3D = null
	var si := -1
	for c in sk.find_children("*", "MeshInstance3D", true, false):
		for i in (c as MeshInstance3D).mesh.get_surface_count():
			if (c as MeshInstance3D).mesh.surface_get_name(i) == "m008_body":
				src = c
				si = i
	if src == null or src.skin == null:
		return
	if not _cache.has("rb_vest"):
		var a := src.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vs.size()
		var to: Array = []
		var arm := {}
		for b in src.skin.get_bind_count():
			var bi := src.skin.get_bind_bone(b)
			if bi < 0:
				bi = sk.find_bone(src.skin.get_bind_name(b))
			to.append(sk.get_bone_global_rest(bi) * src.skin.get_bind_pose(b))
			var nm := sk.get_bone_name(bi)
			if nm.contains("UpperArm") or nm.contains("Forearm") or nm.contains("Hand") or nm.contains("Finger"):
				arm[b] = true
		# one normal for every vertex at the same place, or the cloth comes apart at the seams
		var sum := {}
		for v in vs.size():
			var key := Vector3i((vs[v] * 2000.0).round())
			sum[key] = (sum.get(key, Vector3.ZERO) as Vector3) + ns[v]
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var out_v := PackedVector3Array()
		var out_n := PackedVector3Array()
		for v in vs.size():
			var p := Vector3.ZERO
			var aw := 0.0
			for k in per:
				var w := wts[v * per + k]
				if w > 0.0:
					p += (to[bones[v * per + k]] as Transform3D) * vs[v] * w
					if arm.has(bones[v * per + k]):
						aw += w
			var n: Vector3 = (sum[Vector3i((vs[v] * 2000.0).round())] as Vector3).normalized()
			out_v.append(vs[v] + n * 0.016)
			out_n.append(n)
			uv.append(Vector2(p.x, p.y))
			uv2.append(Vector2(p.z, aw))
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			var on := false
			for k in 3:
				var q := ix[t + k]
				on = on or (uv[q].y > 0.93 and uv[q].y < 1.51 and uv2[q].y < 0.42)
			if on:
				keep.append_array([ix[t], ix[t + 1], ix[t + 2]])
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = out_v
		arr[Mesh.ARRAY_NORMAL] = out_n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = wts
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		var sh := Shader.new()
		sh.code = VEST_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("words", load("res://textures/T_VestText.png"))
		am.surface_set_material(0, mat)
		_cache["rb_vest"] = am
	var vest := MeshInstance3D.new()
	vest.name = "Vest"
	vest.mesh = _cache["rb_vest"]
	vest.skin = src.skin
	vest.layers = layer
	vest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	src.get_parent().add_child(vest)
	vest.transform = src.transform
	vest.skeleton = vest.get_path_to(sk)

## Poses the Rocketbox skeleton (it comes in a T-pose): the left arm hangs, the right holds the
## torch ahead at the chest, its fingers round the grip. Returns each bone's posed transform in
## the skeleton's space.
static func _rb_pose(sk: Skeleton3D, relaxed: bool = false, live: Dictionary = {}) -> Array:
	var n := sk.get_bone_count()
	var rest_g: Array = []
	for b in n:
		rest_g.append(sk.get_bone_global_rest(b))
	var id := func(nm: String) -> int: return sk.find_bone(nm)
	var aims := {}                              # bone -> [child bone, target direction]
	aims[id.call("Bip01 L UpperArm")] = [id.call("Bip01 L Forearm"), Vector3(0.16, -1.0, 0.04)]
	aims[id.call("Bip01 L Forearm")] = [id.call("Bip01 L Hand"), Vector3(0.07, -1.0, 0.2)]
	aims[id.call("Bip01 L Hand")] = [id.call("Bip01 L Finger2"), Vector3(0.03, -1.0, 0.12)]
	# the right arm: two-bone IK to put the wrist ahead of the chest
	var k := RB_HEIGHT / HEIGHT
	var sh: Vector3 = rest_g[id.call("Bip01 R UpperArm")].origin
	var el: Vector3 = rest_g[id.call("Bip01 R Forearm")].origin
	var wr: Vector3 = rest_g[id.call("Bip01 R Hand")].origin
	var l1 := sh.distance_to(el)
	var l2 := el.distance_to(wr)
	var target := Vector3(-0.17, 1.075, 0.3) * k
	var t := target - sh
	var dist := minf(t.length(), (l1 + l2) * 0.995)
	var td := t.normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var pole := Vector3(-0.35, -0.6, -0.25)
	pole = (pole - td * pole.dot(td)).normalized()
	var elbow := sh + l1 * (cos(acos(ca)) * td + sin(acos(ca)) * pole)
	var wrist := sh + td * dist
	aims[id.call("Bip01 R UpperArm")] = [id.call("Bip01 R Forearm"), elbow - sh]
	aims[id.call("Bip01 R Forearm")] = [id.call("Bip01 R Hand"), wrist - elbow]
	aims[id.call("Bip01 R Hand")] = [id.call("Bip01 R Finger2"), Vector3(0.04, -0.06, 1.0)]
	# the reflection in a live mirror: each wrist where the player's own hand is right now
	# (skeleton space), the fingers along dir; a hand without a target keeps the pose above
	for sd in ["r", "l"]:
		if not live.has(sd + "_wrist"):
			continue
		var pre := "Bip01 R " if sd == "r" else "Bip01 L "
		var a0: Vector3 = rest_g[id.call(pre + "UpperArm")].origin
		var a1: Vector3 = rest_g[id.call(pre + "Forearm")].origin
		var a2: Vector3 = rest_g[id.call(pre + "Hand")].origin
		var la := a0.distance_to(a1)
		var lb := a1.distance_to(a2)
		var tt: Vector3 = (live[sd + "_wrist"] as Vector3) - a0
		var dd := clampf(tt.length(), absf(la - lb) + 0.01, (la + lb) * 0.995)
		var dn := tt.normalized()
		var cc := clampf((la * la + dd * dd - lb * lb) / (2.0 * la * dd), -1.0, 1.0)
		var pl := Vector3(-0.35 if sd == "r" else 0.35, -0.6, -0.25)
		pl = (pl - dn * pl.dot(dn)).normalized()
		var elb := a0 + la * (cc * dn + sqrt(1.0 - cc * cc) * pl)
		var wri := a0 + dn * dd
		aims[id.call(pre + "UpperArm")] = [id.call(pre + "Forearm"), elb - a0]
		aims[id.call(pre + "Forearm")] = [id.call(pre + "Hand"), wri - elb]
		aims[id.call(pre + "Hand")] = [id.call(pre + "Finger2"), live.get(sd + "_dir", wri - elb)]
	if relaxed or live.has("r_down"):           # both arms at the sides (the altar portraits)
		aims[id.call("Bip01 R UpperArm")] = [id.call("Bip01 R Forearm"), Vector3(-0.16, -1.0, 0.04)]
		aims[id.call("Bip01 R Forearm")] = [id.call("Bip01 R Hand"), Vector3(-0.07, -1.0, 0.2)]
		aims[id.call("Bip01 R Hand")] = [id.call("Bip01 R Finger2"), Vector3(-0.03, -1.0, 0.12)]
	if live.has("sit"):
		# sitting: the thighs come forward to level (the model faces +z), the shins hang to the floor
		var ks: float = live["sit"]
		for sd in ["R", "L"]:
			var x := -0.05 if sd == "R" else 0.05
			# a low seat puts the feet further out, a high one lets the knees drop, so the soles are
			# on the floor either way
			var thigh := (rest_g[id.call("Bip01 %s Thigh" % sd)] as Transform3D).origin
			var knee := (rest_g[id.call("Bip01 %s Calf" % sd)] as Transform3D).origin
			var ankle := (rest_g[id.call("Bip01 %s Foot" % sd)] as Transform3D).origin
			var lt := thigh.distance_to(knee)
			var ls := knee.distance_to(ankle)
			var up_: float = float(live.get("hip", 0.55)) * k - ankle.y      # hip above the ankle, in the model's units
			var fall := clampf((up_ - ls) / lt, -0.25, 0.9)
			var reach := sqrt(maxf(0.0, 1.0 - pow(clampf((up_ - fall * lt) / ls, -1.0, 1.0), 2.0)))
			aims[id.call("Bip01 %s Thigh" % sd)] = [id.call("Bip01 %s Calf" % sd), Vector3(x * 2.0 * ks, -1.0, 0.0).lerp(Vector3(x * 2.0, -fall, sqrt(1.0 - fall * fall)), ks)]
			aims[id.call("Bip01 %s Calf" % sd)] = [id.call("Bip01 %s Foot" % sd), Vector3(x * 0.5 * ks, -sqrt(1.0 - reach * reach * ks * ks), maxf(0.06, reach) * ks)]
			var toe: int = id.call("Bip01 %s Toe0" % sd)
			if toe >= 0:
				aims[id.call("Bip01 %s Foot" % sd)] = [toe, (rest_g[toe] as Transform3D).origin - ankle]
	var curls := {}
	for f in [1, 2, 3, 4]:
		for seg in ["", "1", "2"]:
			curls[id.call("Bip01 R Finger%d%s" % [f, seg])] = [-1.0, ([0.25, 0.35, 0.25] if (relaxed or live.has("r_down")) else [1.25, 1.35, 0.9])[["", "1", "2"].find(seg)]]
			curls[id.call("Bip01 L Finger%d%s" % [f, seg])] = [1.0, [0.25, 0.35, 0.25][["", "1", "2"].find(seg)]]
			if live.has("r_curl"):
				curls[id.call("Bip01 R Finger%d%s" % [f, seg])][1] *= float(live["r_curl"])
			if live.has("l_curl"):
				curls[id.call("Bip01 L Finger%d%s" % [f, seg])][1] = [1.25, 1.35, 0.9][["", "1", "2"].find(seg)] * float(live["l_curl"])
	curls[id.call("Bip01 R Finger01")] = [-1.0, 0.5]
	curls[id.call("Bip01 R Finger02")] = [-1.0, 0.4]
	var g: Array = []
	for b in n:
		var p := sk.get_bone_parent(b)
		var gp: Transform3D = g[p] if p >= 0 else Transform3D.IDENTITY
		var cur: Transform3D = gp * sk.get_bone_rest(b)
		if aims.has(b):
			var child: int = aims[b][0]
			var now: Vector3 = cur.basis * sk.get_bone_rest(child).origin
			var want: Vector3 = (aims[b][1] as Vector3).normalized()
			var q := Quaternion(now.normalized(), want)
			cur.basis = Basis(q) * cur.basis
			if b == id.call("Bip01 R Hand") or (b == id.call("Bip01 L Hand") and live.has("l_wrist")):
				# turn the hand about its length so the thumb is on top, the palm toward the body
				var thumb: Vector3 = cur.basis * sk.get_bone_rest(sk.find_bone(sk.get_bone_name(b).replace("Hand", "Finger0"))).origin
				var along := want
				var tp := (thumb - along * thumb.dot(along)).normalized()
				var up := (Vector3.UP - along * Vector3.UP.dot(along)).normalized()
				var ang := tp.signed_angle_to(up, along)
				cur.basis = Basis(along, ang) * cur.basis
		elif curls.has(b) and p >= 0:
			# bend toward the palm, about the hand's side-to-side axis (index knuckle to little finger)
			var right: bool = sk.get_bone_name(b).contains(" R ")
			var pre: String = "Bip01 R " if right else "Bip01 L "
			var hand_t: Transform3D = g[sk.find_bone(pre + "Hand")]
			var i1: Vector3 = hand_t * sk.get_bone_rest(sk.find_bone(pre + "Finger1")).origin
			var i4: Vector3 = hand_t * sk.get_bone_rest(sk.find_bone(pre + "Finger4")).origin
			var side: Vector3 = (i1 - i4).normalized()
			var child_dir: Vector3 = cur.basis * Vector3(0.02, 0, 0)
			var palm_dir := Vector3(1, 0, 0) if right else Vector3(-1, 0, 0)
			var a: float = curls[b][1]
			var R := Basis(side, a)
			if (R * child_dir - child_dir).dot(palm_dir) < 0.0:
				R = Basis(side, -a)
			cur.basis = R * cur.basis
		if live.has("pitch") and sk.get_bone_name(b) == "Bip01 Head":
			# the head follows where the player looks (the model faces +z: up is a turn about -x)
			cur.basis = Basis(Vector3.RIGHT, -float(live["pitch"])) * cur.basis
		g.append(cur)
		var local: Transform3D = gp.affine_inverse() * cur
		sk.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
	sk.force_update_all_bone_transforms()
	return g

## The reflection's pose for this frame (see _rb_pose): live holds r_wrist / l_wrist (skeleton
## space), r_dir / l_dir, r_curl / l_curl. Returns the posed bone transforms.
static func pose_live(sk: Skeleton3D, live: Dictionary) -> Array:
	return _rb_pose(sk, false, live)

## Where the 拆 goes on the forehead (in the person's own space), and which way it faces.
static func forehead() -> Array:
	if _rb_pts.has("forehead"):
		return [_rb_pts["forehead"], _rb_pts["forehead_normal"]]
	var pts := points("inspector")
	if pts.has("forehead"):
		return [_v(pts["forehead"]), _v(pts["forehead_normal"])]
	return [Vector3(0, 1.62, -0.1), Vector3(0, 0, -1)]

## Where the right hand holds the torch.
static func grip() -> Vector3:
	if _rb_pts.has("grip"):
		return _rb_pts["grip"]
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
