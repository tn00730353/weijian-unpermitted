extends SceneTree
## What the supervisor talks about is really there (spoken.gd), and the toilets flush (toilet.gd).

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	var b = main.building
	var p = main.player
	var sp = b.spoken
	var heard: Array = []
	b.did.connect(func(w: String) -> void: heard.append(w))

	# the wire: from the back rooms of 4F to the switch by the 3F stairs, always close to something
	var lo := INF
	var hi := -INF
	for q: Vector3 in sp._wire:
		lo = minf(lo, q.z)
		hi = maxf(hi, q.z)
	check(lo < b.FH * 3 and hi > b.FH * 3 + 200, "the wire comes down from 4F to 3F")
	var names := {}
	for it in b.things.items:
		names[it.name] = int(names.get(it.name, 0)) + 1
	check(int(names.get("Wire", 0)) >= 8, "%d places to look at the wire" % int(names.get("Wire", 0)))
	for w: String in ["RedDress", "Excavator", "Toilet"]:
		check(names.has(w), w + " can be looked at")
	check(b.sewing_at.size() == 2, "two sewing machines")

	# the toilets: water in them, a flush that ends, the third one not clean
	check(b.toilets.size() == b.toilets.filter(func(t): return t._water != null).size() and b.toilets.size() >= 6, "%d toilets with water" % b.toilets.size())
	var t = b.toilets[0]
	for k in 3:
		var line: String = t.press()
		check(line != "", "flush %d says: %s" % [k + 1, line.replace("\n", " ")])
		for i in 24:
			t._process(0.5)
	check(heard.count("flush") == 3, "each flush is reported")
	check(not t.busy(), "the tank is full again")

	# knuckles on the walls: hollow where the drawing has no wall
	var a: Dictionary = b.anomalies[0]
	var fine := 0
	for c: Dictionary in b.anomalies:
		if not c.final:
			fine += c.node.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh is QuadMesh and m.mesh.size.y < 0.01).size()
	check(fine >= 5, "%d lines of light under the false walls" % fine)
	check("空" in sp.knock({"collider": a.bodies[0], "normal": Vector3(0, 0, 1), "position": a.center}), "a false wall is hollow")
	var solid: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(b.G(300, -300, b.FH + 140), b.G(300, -10, b.FH + 140), 2))
	check(not solid.is_empty() and "實" in sp.knock(solid), "a lawful one is solid")

	# the shack's bulb: dark until the fourth wall is down
	check(is_equal_approx(sp._shack.base, 0.0), "the bulb on the roof is dark at first")
	b.story.emit("clear_4")
	await create_timer(5.4).timeout
	check(sp._shack.base > 0.5, "and lights by itself after the fourth wall")
	sp.hurt(b.G(300, -12, b.FH + 140), Vector3(1, 0, 0))
	for i in 12:
		sp._process(1.0)
	check(sp._hurts.size() == 1 and sp._hurts[0][0].modulate.a > 0.5, "a lawful wall bleeds where you painted it")

	check(sp._asleep != null, "somebody sleeps under the quilt on 2F")
	p.global_position = sp._asleep.global_position + Vector3(0, 0.1, 1.0)
	p.frozen = false
	p._last_floor = 1
	var tall := 0.0
	for i in 40:
		sp._process(0.1)
		tall = maxf(tall, sp._asleep.basis.y.length() / sp._asleep_b.y.length())
	check(tall > 1.08, "it breathes")

	# every one of the supervisor's new lines has its voice
	for id: String in ["r_flush", "r_knock", "r_wire", "r_dig", "r_tax"]:
		check(ResourceLoader.exists("res://voice/%s.wav" % id) or FileAccess.file_exists("res://voice_fish/%s.wav" % id), id + " is spoken")
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
