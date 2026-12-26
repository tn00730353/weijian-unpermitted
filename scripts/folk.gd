extends Node3D
## More of the building's bad luck, all of it things people here were told as children:
##   - 腳尾飯: a bowl of rice with the chopsticks standing in it, on a landing you just left
##   - the 符 over the last door on 4F, one of them pasted upside down: not to keep it out
##   - the wall clock in 2B keeps your own time, and its second hand goes the other way
##   - the stool lying on its side in 2A is standing when you come back (關椅仔姑)
##   - the stairs have twenty steps; you hear twenty-one
##   - someone calls you from behind in the corridor: don't turn round (three flames on your shoulders)
##   - the headlamp of a scooter in the arcade comes on by itself as you come down

const L := preload("res://scripts/lang.gd")
var building: Node3D
var eggs: Node3D
var done := {}
var rice: Node3D
var clock: Node3D
var _hands: Array = []         # hour, minute, second
var _rice_looks := 0
var _clock_looks := 0
var _been := {}                # floors you have stood on
var _last_f := -1
var _t := 0.0
var _flat_t := 0.0             # how long in one flat
var _flat := Vector2i(-9, 0)
var _call_t := -1.0
var _call_yaw := 0.0
var _stool_far := 0.0
var _steps_t := -1.0
var _lamp: SpotLight3D
var _lamp_t := 0.0

func G(x: float, y: float, z: float) -> Vector3:
	return building.G(x, y, z)

func N(x: float, y: float, z: float) -> Vector3:
	return eggs.N(x, y, z)

func _ready() -> void:
	_build_charms()
	_build_clock()
	_build_rice()

# ---------------- 符 over the door ----------------

func _build_charms() -> void:
	var z0: float = 3 * building.FH
	var y: float = building.SH - 0.7
	for k in 3:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://textures/T_Fu_%d.png" % [0, 1, 3][k])
		m.roughness = 0.95
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var tilt: float = [0.05, PI - 0.03, -0.07][k]
		eggs._quad(self, m, G(327 + k * 23, y - 0.05 * k, z0 + 231 + [0, 1, -1][k]), 0.125, 0.362, N(0, -1, 0), tilt)
	eggs._body(self, 1, 310, 390, y - 2, y, z0 + 211, z0 + 246, "charms")

# ---------------- the clock ----------------

func _build_clock() -> void:
	clock = Node3D.new()
	clock.name = "WallClock"
	add_child(clock)
	var z0: float = building.FH
	clock.position = G(185, building.UY(1, building.UW - 12) - 0.3, z0 + 208)
	clock.basis = eggs._face_basis(N(0, -1, 0))        # its own +z out of the wall
	var red: StandardMaterial3D = eggs._mat(Color(0.42, 0.04, 0.03), 0.35)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.142; rim.outer_radius = 0.17; rim.rings = 40; rim.ring_segments = 12
	eggs._mi(rim, red, Vector3(0, 0, 0.018), clock).rotation.x = PI * 0.5
	var back := CylinderMesh.new()
	back.top_radius = 0.15; back.bottom_radius = 0.155; back.height = 0.022; back.radial_segments = 40
	eggs._mi(back, eggs._mat(Color(0.82, 0.78, 0.66), 0.7), Vector3(0, 0, 0.011), clock).rotation.x = PI * 0.5
	var ink: StandardMaterial3D = eggs._mat(Color(0.05, 0.045, 0.04), 0.6)
	for k in 60:
		var a := k * TAU / 60.0
		var bm := BoxMesh.new()
		bm.size = Vector3(0.005, 0.016, 0.001) if k % 5 == 0 else Vector3(0.0018, 0.007, 0.001)
		eggs._mi(bm, ink, Vector3(sin(a), cos(a), 0) * 0.13 + Vector3(0, 0, 0.0225), clock).rotation.z = -a
	for k in 12:
		var a := (k + 1) * TAU / 12.0
		var l := Label3D.new()
		l.text = str(k + 1)
		l.font = eggs.font
		l.font_size = 64
		l.pixel_size = 0.00036
		l.modulate = Color(0.06, 0.05, 0.05)
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.position = Vector3(sin(a), cos(a), 0) * 0.106 + Vector3(0, 0, 0.0228)
		clock.add_child(l)
	for h: Array in [[0.066, 0.008, 0.0245, ink], [0.1, 0.0055, 0.026, ink], [0.112, 0.002, 0.0275, eggs._mat(Color(0.7, 0.05, 0.03), 0.5)]]:
		var piv := Node3D.new()
		piv.position.z = h[2]
		clock.add_child(piv)
		var bm := BoxMesh.new()
		bm.size = Vector3(h[1], h[0] + 0.02, 0.001)
		eggs._mi(bm, h[3], Vector3(0, h[0] * 0.5 - 0.01, 0), piv)
		_hands.append(piv)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.006; cap.bottom_radius = 0.007; cap.height = 0.008
	eggs._mi(cap, ink, Vector3(0, 0, 0.026), clock).rotation.x = PI * 0.5
	var u: float = building.UY(1, building.UW - 12)
	eggs._body(self, 1, 168, 202, u - 4, u, z0 + 191, z0 + 225, "wallclock")
	_set_clock()

func _set_clock() -> void:
	var now := Time.get_time_dict_from_system()
	var s: float = float(now.second)
	_hands[0].rotation.z = -TAU * (float(now.hour % 12) + now.minute / 60.0) / 12.0
	_hands[1].rotation.z = -TAU * (float(now.minute) + s / 60.0) / 60.0
	_hands[2].rotation.z = TAU * s / 60.0          # (backwards)

# ---------------- 腳尾飯 ----------------

func _lathe(rows: Array, mat: Material, seg: int = 28) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rows.size() - 1:
		for k in seg:
			var a0 := k * TAU / seg
			var a1 := (k + 1) * TAU / seg
			var p := func(r: Vector2, a: float) -> Vector3: return Vector3(cos(a) * r.x, r.y, sin(a) * r.x)
			var q := [p.call(rows[i], a0), p.call(rows[i], a1), p.call(rows[i + 1], a1), p.call(rows[i + 1], a0)]
			for j: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[j])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi

func _build_rice() -> void:
	rice = Node3D.new()
	rice.name = "Rice"
	add_child(rice)
	rice.position = G(322, 66, 2 * building.FH)
	# yellow joss paper under the bowl
	for k in 3:
		var pm: StandardMaterial3D = eggs._mat(Color(0.72, 0.55, 0.2).darkened(0.08 * k), 1.0)
		eggs._quad(rice, pm, Vector3(-0.02 + 0.02 * k, 0.002 + 0.0012 * k, 0.012 * k), 0.24, 0.19, Vector3.UP, 0.25 * k - 0.3)
	var china := StandardMaterial3D.new()
	china.albedo_color = Color(0.86, 0.87, 0.84)
	china.roughness = 0.18
	china.cull_mode = BaseMaterial3D.CULL_DISABLED
	rice.add_child(_lathe([Vector2(0.0, 0.008), Vector2(0.03, 0.008), Vector2(0.032, 0.002), Vector2(0.034, 0.016), Vector2(0.052, 0.034), Vector2(0.066, 0.06), Vector2(0.071, 0.074), Vector2(0.069, 0.075), Vector2(0.062, 0.06)], china))
	var blue: StandardMaterial3D = eggs._mat(Color(0.08, 0.14, 0.42), 0.25)
	rice.add_child(_lathe([Vector2(0.0668, 0.0605), Vector2(0.0692, 0.0665)], blue))
	# the rice: a mound, and grains all over it
	var grain := StandardMaterial3D.new()
	grain.albedo_color = Color(0.9, 0.89, 0.83)
	grain.roughness = 0.5
	var mound: Array = []
	for i in 9:
		var a := i / 8.0 * PI * 0.5
		mound.append(Vector2(cos(a) * 0.066, 0.066 + sin(a) * 0.045))
	rice.add_child(_lathe(mound, grain))
	var gm := CapsuleMesh.new()
	gm.radius = 0.0016; gm.height = 0.0075; gm.radial_segments = 6; gm.rings = 2
	gm.material = grain
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = gm
	mm.instance_count = 620
	var r := RandomNumberGenerator.new()
	r.seed = 49
	for i in mm.instance_count:
		var a := r.randf() * TAU
		var e := asin(r.randf())
		var n := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
		var at := Vector3(n.x * 0.0665, 0.066 + n.y * 0.0455, n.z * 0.0665)
		mm.set_instance_transform(i, Transform3D(Basis(Quaternion(Vector3.UP, (n.cross(Vector3(r.randfn(), r.randfn(), r.randfn())).normalized() + n * 0.35).normalized())), at))
	var gi := MultiMeshInstance3D.new()
	gi.multimesh = mm
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rice.add_child(gi)
	# the chopsticks, standing in it, and a duck's egg between them
	var wood: StandardMaterial3D = eggs._mat(Color(0.66, 0.52, 0.33), 0.6)      # plain bamboo: nothing red at a funeral
	for s: float in [-1.0, 1.0]:
		var c := CylinderMesh.new()
		c.top_radius = 0.0036; c.bottom_radius = 0.0022; c.height = 0.21; c.radial_segments = 8
		var mi: MeshInstance3D = eggs._mi(c, wood, Vector3(s * 0.009, 0.19, -0.018), rice)
		mi.rotation = Vector3(0.03 * s, 0, -0.035 * s)
	var egg := SphereMesh.new()
	egg.radius = 0.021; egg.height = 0.056
	var em: MeshInstance3D = eggs._mi(egg, eggs._mat(Color(0.79, 0.86, 0.83), 0.35), Vector3(0.018, 0.112, 0.028), rice)
	em.rotation = Vector3(1.2, 0.5, 0.3)
	# still warm
	var smoke := CPUParticles3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(0.07, 0.07)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_texture = eggs._glow_tex()
	sm.albedo_color = Color(0.6, 0.6, 0.6, 0.1)
	sq.material = sm
	smoke.mesh = sq
	smoke.amount = 9
	smoke.lifetime = 2.6
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.gravity = Vector3(0, 0.05, 0)
	smoke.initial_velocity_min = 0.05
	smoke.initial_velocity_max = 0.09
	smoke.position.y = 0.11
	rice.add_child(smoke)
	var b: StaticBody3D = eggs._body(self, 0, 311, 333, 55, 77, 2 * building.FH, 2 * building.FH + 32, "rice")
	b.name = "RiceBody"
	rice.visible = false

func _show_rice() -> void:
	done.rice = true
	rice.visible = true
	(get_node("RiceBody") as StaticBody3D).collision_layer = 1

# ---------------- using them ----------------

func use(what: String) -> String:
	match what:
		"charms":
			if not done.has("charms"):
				done.charms = true
				building.play_2d("Whisper", -16.0, 0.8)
			return "門楣上貼著三道符。中間那道，是倒著貼的。\n正著貼，是不讓它進來。倒著貼，是不讓它出去。"
		"wallclock":
			_clock_looks += 1
			var now := Time.get_time_dict_from_system()
			if int(now.hour) == 3:
				return "掛鐘走到三點多，跟你那邊一樣。\n這個時間，你怎麼還沒睡？"
			if _clock_looks == 1:
				return L.t("掛鐘的秒針倒著走。\n時間倒是很準：%02d:%02d。是你那邊的時間。") % [now.hour, now.minute]
			return L.t("%02d:%02d。它知道你坐在哪裡、玩了多久。") % [now.hour, now.minute]
		"rice":
			_rice_looks += 1
			if _rice_looks == 1:
				building.play_2d("Whisper", -14.0, 0.9)
				return "一碗腳尾飯。筷子直直插著，壓著一顆鴨蛋。\n飯還在冒煙。你剛剛上樓的時候，這裡沒有東西。"
			return "碗底壓著一張白紙，寫著這碗飯是給誰的。\n……是你的名字。"
	return ""

# ---------------- per frame ----------------

func update(p: Node3D, dt: float) -> void:
	_t += dt
	var f: int = p.current_floor()
	if f != _last_f:
		_arrive(p, f)
		_last_f = f
	_been[f] = true
	if f == 1 and clock != null:
		_set_clock()
	if not done.has("rice") and _been.has(3) and f != 2 and absf(p.global_position.y - rice.global_position.y) > 2.4:
		_show_rice()
	_update_steps(p, dt)
	_update_stool(p, dt)
	_update_call(p, f, dt)
	if _lamp:
		_lamp_t += dt
		# it struggles, catches, burns, and goes out
		var k := 0.0
		if _lamp_t < 0.7:
			k = 0.25 + 0.2 * sin(_lamp_t * 21.0)
		elif _lamp_t < 6.0:
			k = smoothstep(0.7, 1.1, _lamp_t)
		else:
			k = 1.0 - smoothstep(6.0, 7.2, _lamp_t)
		_lamp.light_energy = 7.0 * k
		if _lamp_t > 7.3:
			_lamp.queue_free()
			_lamp = null

func _arrive(p: Node3D, f: int) -> void:
	if f == 3 and _last_f == 2 and not done.has("steps"):
		done.steps = true
		_steps_t = 0.0
	if f == 0 and _been.has(2) and not done.has("lamp"):
		done.lamp = true
		_headlamp(p)

## One more step than there are stairs, just behind you, after you have stopped.
func _update_steps(p: Node3D, dt: float) -> void:
	if _steps_t < 0.0:
		return
	var v: Vector3 = p.velocity
	_steps_t = _steps_t + dt if Vector2(v.x, v.z).length() < 0.4 else 0.0
	if _steps_t > 0.7:
		_steps_t = -1.0
		var behind: Vector3 = p.global_position + p.global_basis.z * 1.3
		building.play_at(building.step_key(p.global_position), behind, 2.0, 0.86)
		get_tree().create_timer(1.1).timeout.connect(func() -> void:
			if eggs.ending == "":
				eggs._say("這段樓梯一共二十階。\n你停下來之後，又多聽到了一階。", 5.0))

## 椅仔姑: the stool that lay on its side gets up while you are not in the flat.
func _update_stool(p: Node3D, dt: float) -> void:
	var st: Dictionary = building.tipped_stool
	if st.is_empty():
		return
	var d: float = p.global_position.distance_to(st.at)
	if not done.has("stool"):
		var here: bool = d < 4.0 and p.current_floor() == st.floor
		if here:
			done["stool_seen"] = true
		_stool_far = _stool_far + dt if done.has("stool_seen") and d > 6.5 else 0.0
		if _stool_far > 8.0:
			done.stool = true
			building.stand_stool()
	elif not done.has("stool_told") and d < 3.4 and p.current_floor() == st.floor and eggs._seen_pt(p, st.at + Vector3.UP * 0.3, 0.82):
		done.stool_told = true
		building.play_at("Creak", st.at, -10.0, 1.3)
		eggs._say("剛才倒在地上的紅椅子，自己站起來了。\n小時候聽過請椅仔姑：椅子自己動，就是她來了。", 6.0)

## Called from behind in a corridor. Turn round and your torch goes out; walk on and it stops.
func _update_call(p: Node3D, f: int, dt: float) -> void:
	if _call_t >= 0.0:
		_call_t += dt
		if absf(angle_difference(_call_yaw, p.yaw)) > 1.9:
			_call_t = -1.0
			p.flash_out(1.6)
			building.play_at("Whisper", p.global_position + p.global_basis.z * 0.6 + Vector3.UP * 1.5, 0.0, 0.9)
			eggs._say("你回頭了。後面沒有人。\n阿嬤說過，人的頭頂和兩邊肩膀有三把火，回一次頭，滅一把。", 6.5)
		elif _call_t > 7.0:
			_call_t = -1.0
			eggs._say("你沒有回頭。\n那個腳步聲跟了你三步，停住了。", 5.0)
		return
	if done.has("call") or building.cleared_count < 2 or f < 1 or f >= building.floors:
		return
	var at: Vector3 = p.global_position
	var x := -at.z * 100.0
	var side: int = building._side_at(at)
	var here := Vector2i(f, side)
	if here != _flat:
		_flat = here
		_flat_t = 0.0
	_flat_t += dt
	var v: Vector3 = p.velocity
	# in the long corridor of a flat, walking on into it
	if side != 0 and _flat_t > 10.0 and x > 660.0 and x < 1500.0 and Vector2(v.x, v.z).length() > 0.6 and not p.seated:
		done.call = true
		_call_t = 0.0
		_call_yaw = p.yaw
		var back := Vector3(v.x, 0, v.z).normalized() * -2.2
		building.story.emit("call")
		building.play_at(building.step_key(at), at + back, -2.0, 0.9)

func _headlamp(p: Node3D) -> void:
	var best: Node3D = null
	for n in building.scooter_nodes:
		if is_instance_valid(n) and (best == null or p.global_position.distance_to(n.global_position) < p.global_position.distance_to(best.global_position)):
			best = n
	if best == null:
		return
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.86, 0.62)
	_lamp.light_energy = 0.0
	_lamp.spot_range = 9.0
	_lamp.spot_angle = 34.0
	_lamp.spot_angle_attenuation = 1.4
	add_child(_lamp)
	# the headlight sits at the front of the handlebar cover, over the front wheel
	var front: Vector3 = building.scooter_front(best)
	_lamp.global_position = best.global_position + front * 0.62 + Vector3.UP * 0.9
	_lamp.look_at(_lamp.global_position + front * 3.0 - Vector3.UP * 0.35)
	building.play_at("Click", _lamp.global_position, -4.0, 0.7)
	eggs._say("騎樓那台機車的大燈自己亮了。\n鑰匙孔是空的。", 5.0)
