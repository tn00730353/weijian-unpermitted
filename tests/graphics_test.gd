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
		check(st.mode() == m, "快速設定 %s is recognised again" % m)
	st.set_mode("best")
	check(st.v.fps == 30 and st.v.shadow_q == 3 and st.v.lights == 2 and st.v.scale == 1.0, "最高畫質: everything on, 30 frames")
	st.set_mode("smooth")
	st.apply(main)
	check(st.v.fps == 0 and not st.v.shadows and st.v.scale < 0.8 and not main.player.flash.shadow_enabled, "流暢: plain, shadows off, no frame cap")
	var plain: float = st.v.scale
	st.set_mode("fast")
	st.apply(main)
	check(st.v.fps == 0 and st.v.scale < plain and st.v.scale >= 0.4 and main.get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "極速: fewer dots still, as fast as the screen")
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
	check(not C.wrap("圖上沒有的就是違建。", f, 18, 18.0 * 9.4).split("\n")[-1] in ["建。", "違建。"], "no word is left alone on the last line")

	# 穩定影格率: a step down when frames drop, back when that did not help, never under 80 %
	var vp: Viewport = root
	st.v.scale = 1.0
	st._dyn_now = 1.0; st._dyn_wait = 0.0; st._dyn_base = -1.0
	for i in 60: st.hold_rate(vp, 1.0 / 30.0, 60.0)
	check(st._dyn_now < 0.95, "the picture gets a step smaller when frames drop")
	for i in 60: st.hold_rate(vp, 1.0 / 30.0, 60.0)
	check(st._dyn_now > 0.95, "and comes back when that made nothing faster")
	st._dyn_wait = 0.0; st._dyn_base = -1.0
	var rate := 30.0
	for i in 600:
		st.hold_rate(vp, 1.0 / rate, 60.0)
		rate = 30.0 / (st._dyn_now * st._dyn_now)
	check(st._dyn_now >= 0.79 and st._dyn_now <= 0.81, "never under four fifths")
	for i in 3000: st.hold_rate(vp, 1.0 / 60.0, 60.0)
	check(st._dyn_now > 0.99, "sharp again once there is room")
	# 165 chosen on a phone: the shadows and edges go first, then the picture; back with room
	var was_mobile: bool = st.mobile
	st.mobile = true
	st.v.fps = 165
	st._dyn_now = 1.0; st._dyn_wait = 0.0; st._dyn_base = -1.0; st.rush = 0
	for i in 900: st.hold_rate(vp, 1.0 / 30.0, 165.0)
	check(st.rush == 3, "the costly things go when 165 is asked for and not reached (%d)" % st.rush)
	for i in 14000: st.hold_rate(vp, 1.0 / 60.0, 165.0)
	check(st.rush == 0 and st._dyn_now > 0.99, "and come back with room (%d, %.1f)" % [st.rush, st._dyn_now])
	st.v.fps = 0
	for i in 900: st.hold_rate(vp, 1.0 / 30.0, 60.0)
	check(st.rush == 0, "跟螢幕 never takes the shadows away")
	st.mobile = was_mobile
	st._dyn_set(vp, 1.0)
	check(st.aa_for(2, 0, 1440) == Viewport.MSAA_2X and st.aa_for(2, 0, 1080) == Viewport.MSAA_4X and st.aa_for(3, 0, 1440) == Viewport.MSAA_4X and st.aa_for(2, 4, 1440) == Viewport.MSAA_4X, "edge smoothing by the screen, or as chosen")
	# a Mac's chip by its name, and how much of a Retina screen it draws before MetalFX
	check(D.apple_chip("Apple M4") == [4, 0] and D.apple_chip("Apple M5 Pro") == [5, 1] and D.apple_chip("Apple M6 Max") == [6, 2] and D.apple_chip("Apple M10 Ultra") == [10, 3] and D.apple_chip("Intel(R) Core(TM) i7")[0] == 0, "Apple chips told apart")
	check(st.fx_share(4, 0, 1964) < 0.7 and st.fx_share(4, 0, 1964) >= 0.55 and st.fx_share(6, 0, 1964) > st.fx_share(4, 0, 1964) and st.fx_share(6, 2, 1964) == 1.0 and st.fx_share(4, 0, 1080) == 1.0 and st.fx_share(0, 0, 2160) == 1.0, "a plain M4 draws two thirds of a Retina screen, a 1080 screen in full")
	check(D.tier_of_gpu("Apple M4", false) == 5 and D.tier_of_gpu("Apple M1", false) == 4 and st.metalfx() == 0, "and none of it anywhere else")
	var vest = main.building.eggs._me.find_child("Vest", true, false)
	check(vest != null and (vest as MeshInstance3D).mesh.surface_get_array_index_len(0) > 600 and not (vest as MeshInstance3D).skeleton.is_empty(), "you wear the inspector's vest in the mirror")
	st.v = keep
	st.apply(main)

	# no strobing: a tired tube never jumps from one frame to the next, even in a scare
	var b0 = main.building
	b0.light_budget_on = false
	b0.disturb(main.player.global_position, 60.0, 1.0)
	var worst := 0.0
	var last := {}
	for i in 400:
		b0._process(1.0 / 60.0)
		for fl in b0.flickers:
			var l: Light3D = fl.light
			if is_instance_valid(l) and fl.base > 0.0:
				if last.has(l):
					worst = maxf(worst, absf(l.light_energy - last[l]) / fl.base)
				last[l] = l.light_energy
	check(worst < 0.06 and not last.is_empty(), "lamps change smoothly (worst step %.3f)" % worst)
	b0.light_budget_on = true
	var fr := 0
	for it: Dictionary in b0.things.items:
		fr += int(it.name == "Fridge")
	check(fr >= 6, "every kitchen has a fridge to look at (%d)" % fr)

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
			var own_vest := p._lap.find_child("Vest", true, false) as MeshInstance3D
			check(own_vest != null and own_vest.visible and p._lap.find_child("Belly", true, false) == null, "looking down you see your own vest, not a ball")
			var tris := 0
			for mi in p._lap.find_children("*", "MeshInstance3D", true, false):
				if mi.visible and mi.mesh:
					for si in mi.mesh.get_surface_count():
						check(not (mi.mesh.surface_get_name(si) in ["m008_head", "m008_opacity"]), "no head under your own eyes")
						tris += mi.mesh.surface_get_array_index_len(si) / 3
			check(tris > 3000, "a whole body, legs and chest (%d triangles)" % tris)
			p.yaw += 3.0
			p._apply_look()
			check(absf(wrapf(p.yaw - p._seat_yaw, -PI, PI)) <= p.SEAT_TURN + 0.001, "nobody's head turns right round on a chair with a back")
			p.yaw = p._seat_yaw
			var sk: Skeleton3D = p._lap_sk
			var foot: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 R Foot")).origin
			check(absf(foot.y - bb.position.y - 0.08) < 0.07, "your soles are on the floor (%.2f)" % (foot.y - bb.position.y))
			p.stand_up()
			for i in 45: await physics_frame
			check(not p._lap.visible, "and are gone when you stand up")
			break

	# the dressing tables' looking glasses are real mirrors
	var egm = main.building.eggs.mirrors
	check(main.building.dressers.size() > 0, "there are dressing tables (%d)" % main.building.dressers.size())
	for mq in main.building.eggs.find_children("DresserMirror*", "MeshInstance3D", true, false):
		for m: Dictionary in egm._list:
			if m.mi == mq:
				p.frozen = true
				p.global_position = m.c + m.n * 1.3 - Vector3.UP * 1.4
				p.yaw = atan2((m.n as Vector3).x, (m.n as Vector3).z)
				p.pitch = -0.1
				p._apply_look(); p.snap()
				await physics_frame
				egm.update(p.cam)
				check(egm.live_one() == m, "the dressing table shows you yourself")
				# and from behind a wall no mirror is drawn
				check(not egm.in_sight(m.c - m.n * 1.2, m), "a mirror behind a wall is not drawn")
				p.frozen = false

	# so is the full-length glass on a wardrobe's door, shut or swung open
	var doors := 0
	for m: Dictionary in egm._list:
		if not m.has("moving"):
			continue
		doors += 1
		var hinge: Node3D = (m.mi as Node3D).get_parent()
		var shut := hinge.rotation.y
		for open in [0.0, 1.2]:
			hinge.rotation.y = shut + open
			egm._follow(m)
			var mn: Vector3 = m.n
			p.frozen = true
			p.global_position = m.c + mn * 0.7 - Vector3.UP * 1.4
			p.yaw = atan2(mn.x, mn.z)
			p.pitch = -0.1
			p._apply_look(); p.snap()
			for i in 4:
				await physics_frame
			egm.update(p.cam)
			if doors == 1:
				check(egm.live_one() == m and m.w > 0.2 and m.h > 0.8, "a wardrobe's glass shows you yourself (%.2f x %.2f m, door at %.1f)" % [m.w, m.h, open])
		hinge.rotation.y = shut
		p.frozen = false
	check(doors > 0, "wardrobe doors with a real mirror: %d" % doors)

	# the radio-cassette recorder: on, through the songs, off
	var ra = main.building.radio
	var sets: Array = []
	for it: Dictionary in th.items:
		if it.name == "Cassette":
			sets.append(it)
	check(sets.size() >= 2, "recorders to switch on (%d)" % sets.size())
	check(th.hint(sets[0]) == "打開收錄音機", "the hint says it switches on")
	for i in ra.SONGS.size():
		th.use(sets[0])
		check(ra.song == i and ra._pl.playing and ra._pl.stream.get_length() > 40.0, "song %d plays" % (i + 1))
	check(th.hint(sets[0]) == "關掉收錄音機", "after the last one it can be switched off")
	th.use(sets[1])
	check(ra.song == 3 and ra._pl.global_position.distance_to((sets[1].bb as AABB).get_center()) < 0.1, "another set takes the music over")
	th.use(sets[1])
	check(ra.song == -1 and not ra._pl.playing, "and it is off")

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
