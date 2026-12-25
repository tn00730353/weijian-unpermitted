extends Node3D
## 立扇: a standing fan with a head that turns and blades that spin, and three that are not right.
##  2F: switched off, it waits, and then turns its head back to look at you.
##  3F: the red ribbon tied to its cage blows the wrong way: toward the wall that was bricked up.
##  4F: it is not plugged in. It turns slowly, in step with your own breathing.

var building: Node
var kind := ""                # "", "look", "ribbon", "breath"
var on := false
var home := 0.0               # which way the head points at rest (radians, about up)
var head: Node3D
var blades: Node3D
var ribbon: Node3D
var ribbon_to := Vector3.INF  # what the ribbon points at (world)
var _spin := 0.0
var _swing := 0.0
var _want := INF              # the head is turning to this by itself
var _wait := -1.0
var _tick := 0.0
var _ribbon_mat: ShaderMaterial
var _hum: AudioStreamPlayer3D
var _said := false

const RADIUS := 0.18

func make(b: Node, body: String, blade: String, kind_: String, home_: float) -> void:
	building = b
	kind = kind_
	home = home_
	head = Node3D.new()
	head.position = Vector3(0, 1.2, 0)
	head.rotation.y = home
	add_child(head)
	# the head, facing +z: motor housing, wire cage, badge
	var m := MeshBuilder.new(b.lib)
	m.whole = true
	m.lathe(body, Vector3(0, 0, -0.15), Vector3.BACK, [[0.0, 0.0], [0.045, 0.004], [0.066, 0.02], [0.074, 0.05], [0.074, 0.1], [0.06, 0.13], [0.03, 0.14], [0.0, 0.14]], 24)
	m.cyl(body, Vector3(0, -0.13, -0.07), Vector3(0, -0.05, -0.07), 0.022, 14)
	m.cyl("Chrome", Vector3(0, 0.07, -0.09), Vector3(0, 0.095, -0.09), 0.005, 10)      # the knob that stops it turning
	m.sphere("Black", Vector3(0, 0.098, -0.09), 0.009)
	for q: Array in [[-0.035, RADIUS], [0.045, RADIUS], [0.005, RADIUS + 0.006], [0.075, 0.11], [0.082, 0.055], [-0.05, 0.11]]:
		_hoop(m, q[0], q[1], 0.0026 if float(q[1]) > 0.17 else 0.0014)
	for i in 28:
		var t := i * TAU / 28.0
		var d := Vector3(cos(t), sin(t), 0)
		var pts := [d * 0.05 + Vector3(0, 0, -0.052), d * 0.11 + Vector3(0, 0, -0.05), d * RADIUS + Vector3(0, 0, -0.035)]
		var ptf := [d * RADIUS + Vector3(0, 0, 0.045), d * 0.11 + Vector3(0, 0, 0.075), d * 0.03 + Vector3(0, 0, 0.083)]
		for w: Array in [pts, ptf]:
			for k in 2:
				m.cyl("Chrome", w[k], w[k + 1], 0.0011, 4)
	m.lathe(body, Vector3(0, 0, 0.081), Vector3.BACK, [[0.0, 0.006], [0.026, 0.005], [0.032, 0.0], [0.03, -0.003]], 20)
	_done(m, head)
	# the blades: three broad petals with a twist
	blades = Node3D.new()
	head.add_child(blades)
	var bm := MeshBuilder.new(b.lib)
	bm.whole = true
	bm.lathe(blade, Vector3(0, 0, -0.018), Vector3.BACK, [[0.0, 0.0], [0.03, 0.0], [0.034, 0.01], [0.03, 0.04], [0.0, 0.046]], 18)
	for k in 3:
		var a0 := k * TAU / 3.0
		var rows: Array = []
		for j in 9:
			var r := lerpf(0.026, 0.158, j / 8.0)
			var half := 0.18 + 0.42 * sin(PI * clampf(j / 8.0 * 0.86 + 0.08, 0.0, 1.0))
			var row: Array = []
			for i in 9:
				var u := i / 8.0 * 2.0 - 1.0
				var a := a0 + u * half + 0.1 * j / 8.0
				row.append(Vector3(cos(a) * r, sin(a) * r, u * 0.018 * (1.0 - 0.3 * j / 8.0)))
			rows.append(row)
		bm.grid_surface(blade, rows, false, false)
		bm.grid_surface(blade, rows, false, true)
	_done(bm, blades)
	if kind == "ribbon":
		_make_ribbon()
	if building.sounds.has("FanHum"):
		_hum = AudioStreamPlayer3D.new()
		_hum.stream = building.sounds["FanHum"]
		_hum.bus = "SFX"
		_hum.max_distance = 7.0
		_hum.unit_size = 1.2
		_hum.volume_db = -60.0
		head.add_child(_hum)
	_spin = 0.0
	set_process(kind == "ribbon" or kind == "breath")

func _hoop(m: MeshBuilder, z: float, r: float, w: float) -> void:
	for i in 32:
		var a := i * TAU / 32.0
		var c := (i + 1) * TAU / 32.0
		m.cyl("Chrome", Vector3(cos(a) * r, sin(a) * r, z), Vector3(cos(c) * r, sin(c) * r, z), w, 5, 0, false)

func _done(m: MeshBuilder, to: Node3D) -> void:
	for b in m.finalize(to):
		(b as Node).free()

func _make_ribbon() -> void:
	ribbon = Node3D.new()
	add_child(ribbon)
	ribbon.position = Vector3(0, 1.2 + RADIUS + 0.004, 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 25:
		var u := i / 24.0
		for s: float in [-1.0, 1.0]:
			st.set_uv(Vector2(u, s * 0.5 + 0.5))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(0, s * 0.0075, u * 0.42))
	for i in 24:
		for q: int in [0, 1, 3, 0, 3, 2]:
			st.add_index(i * 2 + q)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.custom_aabb = AABB(Vector3(-0.2, -0.3, -0.1), Vector3(0.4, 0.5, 0.6))
	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = load("res://shaders/ribbon.gdshader")
	mi.material_override = _ribbon_mat
	ribbon.add_child(mi)
	# the knot it is tied with
	var k := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.008; sm.height = 0.013; sm.radial_segments = 10; sm.rings = 5
	k.mesh = sm
	var km := StandardMaterial3D.new()
	km.albedo_color = Color(0.62, 0.03, 0.04)
	km.roughness = 0.6
	k.material_override = km
	ribbon.add_child(k)

## 互動 with it.
func press() -> String:
	building.play_at("Click", global_position + Vector3.UP * 1.1, -4.0, 1.2)
	if kind == "breath":
		return "你按了「停」。插頭明明掉在地上。\n它還在轉。你吸一口氣，它快一點；你吐一口氣，它慢下來。" if not _said_once() else "你憋住氣。扇葉慢慢停了，在等你。"
	on = not on
	set_process(true)
	if on:
		_wait = -1.0
		_want = INF
		if kind == "ribbon":
			return "電扇轉起來了。\n扇頭朝著你，綁在上面的紅緞帶，卻往後面飄。"
		return "電扇嗡嗡地轉起來，吹過來的風有一股霉味。"
	if kind == "look":
		_wait = 3.4
	return "你把電扇關掉。扇葉多轉了好幾圈才停。"

func _said_once() -> bool:
	var was := _said
	_said = true
	return was

func hint() -> String:
	return "關掉電扇" if on or kind == "breath" else "打開電扇"

func _process(dt: float) -> void:
	var p: Node3D = building.player
	var d := INF if p == null else p.global_position.distance_to(global_position)
	var goal := 26.0 if on else 0.0
	if kind == "breath":
		# in step with the breath you hear when you are frightened, or a calm one: about four seconds
		_tick += dt
		var ph := 0.5 - 0.5 * cos(_tick * TAU / 4.2)
		if p and p._spike_level > 0.05:
			ph = 1.0 if p._breath_in else 0.15
		goal = lerpf(1.2, 6.5, ph)
		_spin = lerpf(_spin, goal, 1.0 - exp(-dt * 3.0))
		if d > 9.0:
			return
	else:
		_spin = move_toward(_spin, goal, dt * (11.0 if on else 5.5))
	blades.rotate_z(-_spin * dt)
	if _hum:
		var lv := clampf(_spin / 26.0, 0.0, 1.0)
		if lv > 0.04 and d < 9.0:
			if not _hum.playing:
				_hum.play(randf() * _hum.stream.get_length() * 0.95)
			_hum.volume_db = lerpf(-34.0, -13.0, lv)
			_hum.pitch_scale = lerpf(0.6, 1.0, lv)
		elif _hum.playing:
			_hum.stop()
	if on:
		_swing += dt * 0.45
		head.rotation.y = lerp_angle(head.rotation.y, home + sin(_swing) * 0.6, 1.0 - exp(-dt * 2.5))
	elif kind == "look" and p:
		# it has stopped. A moment later the head goes on turning, by itself, until it faces you.
		if _wait > 0.0:
			_wait -= dt
			if _wait <= 0.0:
				building.play_at("Creak", head.global_position, -12.0, 1.5)
				var to := p.global_position - global_position
				_want = atan2(to.x, to.z)
				if building.scares:
					building.scares._bump(0.2)
		elif _want != INF:
			head.rotation.y = rotate_toward(head.rotation.y, _want, dt * 0.55)
			if absf(angle_difference(head.rotation.y, _want)) < 0.01:
				_want = INF
	if ribbon:
		var to2 := ribbon_to - global_position
		var yaw := atan2(to2.x, to2.z)
		ribbon.rotation.y = lerp_angle(ribbon.rotation.y, yaw, 1.0 - exp(-dt * 2.0))
		var blow := lerpf(0.42, 1.0, clampf(_spin / 26.0, 0.0, 1.0))      # a little even with the fan off
		_ribbon_mat.set_shader_parameter("blow", blow)
		return
	if not on and _spin <= 0.0 and _wait <= 0.0 and _want == INF and kind != "breath":
		set_process(false)
