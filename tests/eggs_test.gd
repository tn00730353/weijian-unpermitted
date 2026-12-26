extends SceneTree
## The easter eggs, the four memory fragments and the five endings, played by a script.
##   godot --headless -s tests/eggs_test.gd -- --route te|ne|be1|be2|be3|tv|folk
## te (default) walks every egg on the way, then takes the true ending 《結案》.

var main: Node
var b: Node3D
var p: CharacterBody3D
var e: Node3D
var fails := 0

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func secs(s: float) -> void:
	await frames(int(s * 60.0))

func G(x: float, y: float, z: float) -> Vector3:
	return Vector3(y, z, -x) * 0.01

func egg_body(name: String) -> StaticBody3D:
	for n in b.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("egg") and n.get_meta("egg") == name:
			return n
	return null

## Stand at a point (feet) and look at a target.
func stand(at: Vector3, look: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d: Vector3 = look - (at + Vector3.UP * p.EYE)
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._apply_look()
	p.snap()

func clear_all_but_final() -> void:
	for i in b.anomalies.size():
		if not b.anomalies[i].final:
			b._clear(i)
	await secs(1.0)

func final_idx() -> int:
	for i in b.anomalies.size():
		if b.anomalies[i].final:
			return i
	return -1

func wait_title(want: String, limit: float) -> void:
	var t := 0.0
	while t < limit and not (e._end_title.text == want and e._end_box.modulate.a > 0.95):
		await secs(0.5)
		t += 0.5
	check(e._end_title.text == want and e._end_box.modulate.a > 0.95, "ending card reads %s (%s)" % [want, e._end_kind.text])
	# a tap on the card goes back to the title, on a phone too
	var t2 := 0.0
	while t2 < 10.0 and not e._end_ready:
		await secs(0.5)
		t2 += 0.5
	var d := InputEventScreenTouch.new()
	d.index = 0
	d.position = Vector2(600, 400)
	d.pressed = true
	Input.parse_input_event(d)
	await frames(3)
	check(e.leaving and e._end_hint.text.begins_with("回到標題"), "a tap on the card: back to the title (%s)" % e._end_hint.text.replace("\n", " "))

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var route := "te"
	for i in args.size():
		if args[i] == "--route" and i + 1 < args.size():
			route = args[i + 1]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	b = main.building
	p = main.player
	e = b.eggs
	main.hud._start()
	await frames(20)
	check(e != null, "eggs are in the building")
	print("  route: %s" % route)
	match route:
		"te": await _route_te()
		"ne": await _route_ne()
		"be1": await _route_be1()
		"be2": await _route_be2()
		"be3": await _route_be3()
		"tv": await _route_tv()
		"folk": await _route_folk()
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------------------------------

func _route_te() -> void:
	check(e.numbers.size() == b.floors + 1, "a sprayed number on every landing")
	check(e.surfaces.size() >= 10, "%d reflective surfaces" % e.surfaces.size())
	await clear_all_but_final()
	var FH: float = b.FH
	# 2F: the mailbox, down to the last notice
	var mb := egg_body("mailbox")
	check(mb != null, "2F mailbox")
	stand(b.landing(1), mb.global_position)
	await frames(10)
	for k in e._notices.size():
		b.interact(mb)
		await frames(3)
	check("屋主不願配合，已就地封牆" in b.papers.page_text(), "the last notice: 已就地封牆")
	check(e.flags.mail, "fragment: mailbox")
	b.interact(mb)
	check(not b.papers.reading(), "after the last notice the papers go back")
	# 3F: the intercom before and after the blackout
	var ic := egg_body("intercom")
	stand(b.landing(2), ic.global_position)
	var r0: Variant = b.interact(ic)
	check(r0 is String and "沒有反應" in r0, "intercom is dead before the blackout")
	await secs(9.0)
	check(b.scares.done.has("blackout") and e._buzzing, "the blackout, and the intercom buzzes")
	b.interact(ic)
	check(e.flags.intercom, "fragment: intercom answered")
	await secs(9.0)
	# 3F mid landing: the meters and the footprints
	var z0: float = 2 * FH + 155.0
	stand(G(745, -40, z0 + 2), G(750, -140, z0 + 100))
	await secs(14.0)
	check(e._meter_on and e._feet.size() >= 7, "the bricked-up flat's meter spins, %d wet footprints" % e._feet.size())
	check(e.flags.meter, "fragment: the meter")
	# 2F mid landing: the peephole
	var pd := egg_body("peephole")
	stand(G(745, 0, FH + 157), pd.global_position + Vector3.UP * 0.4)
	b.interact(pd)
	await secs(3.5)
	check(e._peep_view.visible and e._sub.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "the peephole lights up, the camera behind you renders")
	await secs(3.5)
	check(not e._peep_view.visible and not p.frozen, "the peephole lets you go")
	# 4F, then back down: 3.5F
	stand(b.landing(3), b.landing(3) + Vector3(0, 1.6, -2.0))
	await frames(20)
	check(e._f35_on and e.numbers[2].text == "3.5F", "going down from 4F: 3.5F")
	var nw := egg_body("newspaper")
	check(nw != null and nw.collision_layer == 1, "a wall of newspapers where the stairs were")
	stand(G(750, -60, z0 + 2), G(700, -78, z0 + 160))
	await frames(10)
	check(e.floor_text(p.global_position.y) == "3.5 樓", "the HUD says 3.5 樓")
	b.interact(nw)
	check(e.flags.newspaper and b.papers.page_text() == "news105", "fragment: the newspaper")
	for k in 12:
		if b.papers.reading():
			b.papers.next()
	check(b.papers.f35_left(), "the posters of 3.5F are still to be read")
	stand(b.landing(3), b.landing(3) + Vector3(0, 1.6, -2.0))
	await frames(20)
	check(not e._f35_on and nw.collision_layer == 0, "back up: 4F is normal again")
	# 4F: stare at an uncovered altar
	var sh = null
	for s in b.shrines:
		var h: Node3D = s.host
		if b.floor_at(h.to_global(s.burner).y) == 3 and e._uncovered(s):
			sh = s
			break
	check(sh != null, "an uncovered altar on 4F")
	if sh:
		var burner: Vector3 = (sh.host as Node3D).to_global(sh.burner)
		var front: Vector3 = burner + (sh.fwd as Vector3) * 1.3
		front.y = 3 * FH * 0.01 + 0.02
		stand(front, burner)
		await secs(17.5)
		check(e._ash[b.shrines.find(sh)].state == 3, "the ash grows up to the ceiling, the sticks are rebar")
	check(e.flags.rebar, "fragment: rebar")
	# 4F: the rangefinder reads 0.15 m down the corridor
	stand(b.landing(3), b.landing(3) + Vector3(0, 1.6, -3.0))
	e.range_released()
	var fake: float = e.range_hook({}, 8.0, 3, 0.016)
	check(absf(fake - 0.15) < 0.001 and e.flags.range, "the rangefinder reads 0.15 m on 4F")
	e.range_released()
	await frames(4)
	# the red figure on the drawing
	e._stay_floor = p.current_floor()
	e._stay = 101.0
	await frames(4)
	check(not e.plan_mark_for(3).is_empty(), "the permit drawing has a red 待拆 figure")
	# pause next to the effigies, and leave it
	var ef: Node3D = b.scares.effigies[0][0] if b.scares.effigies.size() > 0 else null
	check(ef != null, "the paper effigies are on 4F")
	if ef:
		stand(ef.global_position + (b.landing(3) - ef.global_position).normalized() * 1.6, ef.global_position + Vector3.UP * 1.2)
		await frames(10)
		main.hud.open_pause()
		await secs(32.0)
		check(e._pause_fig != null, "after 30 s paused, something comes closer")
		main.hud.menu._close()
		await frames(10)
		check(e._pause_fig == null and e.ash_piles == 1, "unpaused: a pile of fresh joss-paper ash at your feet")
	check(e.fragments() == 4 and not e.cursed, "four fragments, nothing desecrated")
	# the roof
	stand(b.landing(b.floors), b.landing(b.floors) + Vector3(0, 1.6, 2.0))
	await frames(20)
	check(e.true_route and b.scares.silenced, "the roof goes quiet: the true route")
	var fi := final_idx()
	var fb: Object = b.anomalies[fi].bodies[0]
	var fm: String = b.spray((b.anomalies[fi].center as Vector3), Vector3(1, 0, 0), fb)
	check("合法" in fm and not b.anomalies[fi].marked, "the newest room is on the drawing now")
	var rm := egg_body("roofmirror")
	var rr: float = e.range_hook({"collider": rm}, 0.6, b.floors, 0.016)
	check(absf(rr - 0.15) < 0.001, "the mirror by the water tanks reads 0.15 m")
	stand(e._roof_mirror_c + Vector3(1.2, -1.45, 0), e._roof_mirror_c)
	b.spray(e._roof_mirror_c, Vector3(1, 0, 0), rm)
	check(e.ending == "TE", "spraying the mirror: 《結案》")
	await secs(3.0)
	check(e._skel.visible and not e._cav_front.visible, "behind it: the 15 cm cavity and the remains")
	await wait_title("《結案》", 60.0)

func _route_ne() -> void:
	await clear_all_but_final()
	var fi := final_idx()
	b._clear(fi)
	await frames(10)
	check(e.ending == "NE", "the newest room comes down: 《拆除完畢》 route")
	await secs(5.0)
	var rz: float = b.floors * b.FH
	stand(G(750, 60, rz - 155 + 2), G(300, 0, rz - 310 + 262))
	await secs(1.0)
	check(e.numbers[b.floors - 1].text == "2F", "round the corner, the wall says 2F again")
	await secs(3.0)
	check(e._end_box.modulate.a < 0.1, "no card yet: you get to walk down first")
	# stopping at any landing whose wall says 2F is enough: no waiting about for the card
	stand(b.landing(2), b.landing(2) + Vector3(0, 1.5, -1))
	await wait_title("《拆除完畢》", 9.0)

func _route_be1() -> void:
	var s = b.scares
	if s.envelope:
		b.interact(s.envelope)
		b.interact(s.envelope)
	await frames(5)
	check(e.ending == "BE1", "the red envelope: 《入贅》")
	await secs(3.0)
	check(s.slippers and s.slippers.visible and s.slippers.global_position.distance_to(p.global_position) < 0.8, "red slippers at your feet")
	await secs(5.5)
	check(e.be1_bride != null and e.be1_bride.visible, "past the slippers: the bride in red, standing there")
	await wait_title("《入贅》", 20.0)

func _route_be2() -> void:
	await clear_all_but_final()
	var ask = null
	for n in b.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("scare") and n.get_meta("scare") == "shrine":
			ask = n
			break
	var m: String = b.spray((ask as Node3D).global_position, Vector3(1, 0, 0), ask)
	check(e.cursed and "什麼事都沒有發生" in m, "拆 on the altar: nothing happens")
	# the mirror on the 2F mid landing now shows it on your forehead
	var s0: Dictionary = e.surfaces[1]
	stand((s0.c as Vector3) + (s0.n as Vector3) * 1.2 - Vector3.UP * 1.6, s0.c)
	await frames(5)
	var live_mark: bool = e.mirrors.live_one() != null and e._me_mark.visible
	check((e._refl.visible and e._refl_mark.visible) or live_mark, "every reflection wears a dripping 拆")
	b._clear(final_idx())
	await frames(5)
	check(e.ending == "BE2", "the last wall: 《業障》 route")
	await wait_title("《業障》", 30.0)

func _route_be3() -> void:
	await clear_all_but_final()
	var ask = null
	for n in b.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("scare") and n.get_meta("scare") == "shrine":
			ask = n
			break
	seed(3)
	var k := 0
	while e.ending == "" and k < 800:
		b.interact(ask)
		k += 1
		if k % 20 == 0:
			await frames(1)
	check(e.ending == "BE3", "three 陰筊 in a row (%d throws): 《大凶》" % k)
	await wait_title("《大凶》", 25.0)

## Every flat's CRT switches on; the sixth tunes them all to the altar and tells the hidden story.
func _route_tv() -> void:
	check(e.tv_sets.size() == 6, "six TV sets, one per flat (%d)" % e.tv_sets.size())
	var bodies: Array = []
	for n in b.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("egg") and n.get_meta("egg") == "tv":
			bodies.append(n)
	check(bodies.size() == 6, "each set can be used")
	# the player's own 互動 reaches the first one: stand in front of it, look at the screen
	var t0: Dictionary = b.tvs[0]
	var scr: Vector3 = b.G(t0.x, b.UY(t0.s, t0.o), t0.z)
	var out: Vector3 = b.G(t0.x, b.UY(t0.s, t0.o + 120.0), t0.f * b.FH)
	stand(out, scr)
	await frames(4)
	check(p.use_hint().find("電視") >= 0, "the hint under the crosshair names the TV (%s)" % p.use_hint())
	p.open()
	await frames(4)
	check(e.tv_sets[0].on and e.tv_sets[0].seen, "互動 switches it on")
	for bd in bodies:
		e.use("tv", bd)
		await secs(0.3)
	check(e.tvs_seen() == 6 and e.tv_all, "all six seen: the hidden story starts")
	await secs(4.5)
	var all_on := true
	for tv in e.tv_sets:
		all_on = all_on and tv.on
	check(all_on, "every set tuned to the altar")
	await secs(20.0)
	var any_on := false
	for tv in e.tv_sets:
		any_on = any_on or tv.on
	check(not any_on and e._tv_story < 0.0, "then they all go dark")

## The things in scripts/folk.gd, one after another, and the permit drawing the right way round.
func _route_folk() -> void:
	var F: Node3D = e.folk
	var FH: float = b.FH
	var said: Array = []
	b.message.connect(func(m: String, _s: float) -> void: said.append(m))
	var heard := func(bit: String) -> bool:
		return said.any(func(m: String) -> bool: return bit in m)
	b.scares.done["blackout"] = true
	b.scares.done["phone"] = true
	b.scares.done["bride"] = true
	# facing into the building, flat B (+y) is on your right: so it is on the drawing
	stand(G(150, 0, 2), G(900, 0, 150))
	await secs(1.0)
	main.hud.toggle_plan()
	await frames(4)
	var pv: Control = main.hud.plan_view
	pv.queue_redraw()
	await frames(4)
	if pv._centre != Vector2.ZERO:
		check(pv._c(900, 400).x > pv._c(900, -400).x and pv._c(1500, 0).y < pv._c(100, 0).y, "the drawing is not mirrored: right is right, ahead is up")
	else:
		var at := func(v: Vector2, yaw: float) -> Vector2: return Vector2(v.x, v.y + 9.0).rotated(-PI * 0.5 - atan2(-cos(yaw), -sin(yaw)))
		check((at.call(Vector2(4, -9), p.yaw) as Vector2).x > 0.0, "the drawing is not mirrored (worked out)")
	main.hud.toggle_plan()
	# 2A: the stool on its side
	var st: Dictionary = b.tipped_stool
	check(not st.is_empty() and st.nodes[0].visible and not st.nodes[1].visible, "2A: a stool lies on its side")
	stand(G(360, b.UY(-1, 60), FH + 2), st.at)
	await secs(1.5)
	stand(G(1650, b.UY(-1, 200), FH + 2), G(1500, b.UY(-1, 200), FH + 100))
	await secs(9.5)
	check(st.nodes[1].visible and not st.nodes[0].visible, "it stands up while you are away")
	stand(st.at + Vector3(0.0, 0.02, 1.6), st.at + Vector3.UP * 0.25)
	await secs(1.0)
	check(heard.call("自己站起來了"), "and you notice when you come back")
	# 2B: the clock
	var ck := egg_body("wallclock")
	check(ck != null and "%02d:" % Time.get_time_dict_from_system().hour in str(b.interact(ck)) or Time.get_time_dict_from_system().hour == 3, "2B: the clock keeps your own time")
	var z1: float = F._hands[2].rotation.z
	stand(G(200, b.UY(1, 300), FH + 2), ck.global_position)
	await secs(2.2)
	check(angle_difference(z1, F._hands[2].rotation.z) > 0.0, "its second hand goes backwards")
	# 3F to 4F: one step too many, and the rice on the landing you left
	check(not F.rice.visible, "3F landing: nothing there yet")
	stand(b.landing(2), G(700, 0, 2 * FH + 150))
	await secs(1.0)
	stand(b.landing(3), G(700, 0, 3 * FH + 150))
	await secs(3.5)
	check(heard.call("多聽到了一階"), "the twenty-first step")
	check(F.rice.visible, "a bowl of rice on the landing below")
	var ch := egg_body("charms")
	check("倒著貼" in str(b.interact(ch)), "4F: the 符 pasted upside down")
	stand(b.landing(2), F.rice.global_position)
	await secs(0.5)
	var rb := egg_body("rice")
	check(rb.collision_layer == 1 and "腳尾飯" in str(b.interact(rb)) and "你的名字" in str(b.interact(rb)), "the rice, and whose it is")
	# called from behind: once turning round, once not
	b.cleared_count = 2
	for turn: bool in [true, false]:
		F.done.erase("call")
		F._flat_t = 0.0
		stand(G(800, b.UY(1, 66), FH + 2), G(1700, b.UY(1, 66), FH + 150))
		await secs(0.5)
		F._flat_t = 20.0
		p.velocity = -p.global_basis.z * 2.0
		F._update_call(p, 1, 0.016)
		check(F._call_t >= 0.0, "someone calls you in the corridor")
		if turn:
			p.yaw += PI
			p._apply_look()
			await secs(0.5)
			check(heard.call("你回頭了"), "you turned round: a flame goes out")
		else:
			await secs(7.5)
			check(heard.call("你沒有回頭"), "you walked on: it stops")
	# down to the arcade: a headlamp
	stand(b.landing(0), G(0, 0, 100))
	await secs(1.5)
	check(F._lamp != null and F._lamp.light_energy > 1.0, "a scooter's headlamp comes on")
	await secs(7.0)
	check(F._lamp == null, "and goes out")
