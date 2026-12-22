extends SceneTree
## Graphics choices, the device load, sitting down in your own body, and the broken mirror on the roof.
var fails := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	var st = main.settings
	var keep: Dictionary = st.v.duplicate()
	for m: String in st.MODES:
		st.set_mode(m)
		st.apply(main)
		check(st.mode() == m, "一鍵模式 %s is recognised again" % m)
	st.set_mode("best")
	check(st.v.fps == 30 and st.v.shadow_q == 3 and st.v.lights == 2 and st.v.scale == 1.0, "最高畫質: everything on, 30 frames")
	st.set_mode("smooth")
	st.apply(main)
	check(st.v.fps == 0 and not st.v.shadows and st.v.scale < 0.8 and not main.player.flash.shadow_enabled, "流暢: plain, shadows off, no frame cap")
	st.v.shadow_q = 2
	check(st.mode() == "", "a mix of one's own is no preset")
	var D = load("res://scripts/device_info.gd")
	check(D.tier_of_gpu("Adreno (TM) 840", true) == 4 and D.tier_of_gpu("Adreno (TM) 619", true) == 2 and D.tier_of_gpu("Mali-G57 MC2", true) == 1 and D.tier_of_gpu("Immortalis-G925", true) == 4, "graphics cores sorted by class")
	st.set_mode("best")
	var heavy: float = D.load_of(st.v, 2, true)
	st.set_mode("smooth")
	st.v.fps = 30
	check(D.load_of(st.v, 2, true) < heavy * 0.6 and is_finite(heavy) and D.load_of(st.v, 4, true) < D.load_of(st.v, 1, true), "the load estimate follows the settings and the chip")
	var C = load("res://scripts/cjk.gd")
	var f: Font = main.hud.msg_label.get_theme_font("font")
	var ok := true
	for w in range(90, 400, 7):
		for line: String in C.wrap("打開建照圖（「建照圖」）。圖上畫的是合法的牆，圖上沒有的就是違建。", f, 18, w).split("\n"):
			ok = ok and line != "" and not "。，」）".contains(line[0]) and not "「（".contains(line[line.length() - 1])
	check(ok, "no line starts with 。 or ends with 「")
	st.v = keep
	st.apply(main)

	# sitting down: facing the way the chair does, your own lap under you, gone when you stand
	var p = main.player
	var th = main.building.things
	p.frozen = false
	for it: Dictionary in th.items:
		if it.name == "PlasticChair" and it.node:
			var bb: AABB = it.bb
			p.global_position = bb.get_center() - Vector3(0, bb.size.y * 0.5, 0) + Vector3(0.7, 0.02, 0.3)
			p.sit_on(bb, it.node, it.name)
			for i in 45: await physics_frame
			var look := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
			check(look.dot((it.node as Node3D).global_basis.z.normalized()) > 0.95, "on a chair with a back you face out from it")
			check(p._lap != null and p._lap.visible, "your own legs are on the chair")
			var sk: Skeleton3D = p._lap_sk
			var foot: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 R Foot")).origin
			check(absf(foot.y - bb.position.y - 0.08) < 0.07, "your soles are on the floor (%.2f)" % (foot.y - bb.position.y))
			p.stand_up()
			for i in 45: await physics_frame
			check(not p._lap.visible, "and are gone when you stand up")
			break

	# the mirror on the roof
	var e = main.building.eggs
	var c: Vector3 = e._roof_mirror_c
	p.global_position = c + Vector3(1.0, -1.45, 0.05)
	p.yaw = PI * 0.5
	p.pitch = 0.0
	p.velocity = Vector3.ZERO
	p.snap()
	for i in 15: await physics_frame
	check(e.mirrors.live() and e.mirrors.live_one().c.is_equal_approx(c), "the broken mirror shows a live reflection")
	e._look_roof_mirror()
	check(e._twelfth == null, "the first look only counts you")
	e._look_roof_mirror()
	check(e._twelfth.visible and e._twelfth.global_position.x > p.global_position.x, "the twelfth stands behind you")
	p.yaw += PI
	for i in 3: await process_frame
	check(not e._twelfth.visible, "turn round and nobody is there")
	e._look_roof_mirror()
	check(e._roof_palm.visible, "a palm on the glass from the inside")
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)
