extends SceneTree
## The woman in red (scares.gd, ghost.gd), played by a script: she comes nearer down the 2F
## corridor each time the torch dies and ends screaming in your face; in the bathroom mirror she
## stands behind you, and when you look back she is at your shoulder; in the second room opened
## she stands facing the wall. SHOT_DIR=... saves what the player sees at each moment.

var main: Node
var b: Node3D
var p: CharacterBody3D
var sc: Node3D
var fails := 0
var out := ""

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func shot(name: String) -> void:
	if out == "":
		return
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])

func stand(at: Vector3, look: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d: Vector3 = look - (at + Vector3.UP * p.EYE)
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._apply_look()
	p.snap()

func _initialize() -> void:
	out = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	b = main.building
	p = main.player
	sc = b.scares
	await frames(10)
	check(load("res://scripts/ghost.gd").available(), "the woman in red is in the build")
	# 1. the corridor: one wall down, 2F, looking down the long corridor
	var first := -1
	for i in b.anomalies.size():
		if not b.anomalies[i].final and b.floor_at(b.anomalies[i].center.y) == 1:
			first = i
			break
	b._clear(first)
	await frames(30)
	sc.done["slam"] = true
	sc.done["blackout"] = true
	var z: float = b.FH
	stand(b.G(660, b.UY(-1, 70), z + 5), b.G(1500, b.UY(-1, 70), z + 140))
	sc._floor = 1
	sc._floor_time = 20.0
	var t := 0
	while sc.bride == null and t < 120:
		await frames(1)
		stand(b.G(660, b.UY(-1, 70), z + 5), b.G(1500, b.UY(-1, 70), z + 140))
		t += 1
	check(sc.bride != null, "she appears at the far end of the corridor")
	if sc.bride:
		check(sc.bride.global_position.distance_to(p.global_position) > 5.5, "far off (%.1f m)" % sc.bride.global_position.distance_to(p.global_position))
	await frames(30)
	await shot("bride_far")
	var dists: Array = []
	var ev_seen := {}
	b.story.connect(func(ev: String) -> void: ev_seen[ev] = true)
	t = 0
	while not ev_seen.has("bride") and t < 900:
		await frames(1)
		t += 1
		if sc.bride and not sc._bride_busy:
			var d: float = sc.bride.global_position.distance_to(p.global_position)
			if dists.is_empty() or absf(dists[-1] - d) > 0.3:
				dists.append(d)
				if dists.size() == 2:
					await frames(20)
					await shot("bride_mid")
		# keep looking at her
		if sc.bride:
			stand(p.global_position, sc.bride.global_position + Vector3.UP * 1.3)
	check(dists.size() >= 2 and dists[-1] < dists[0], "she is nearer each time the torch dies %s" % str(dists))
	check(ev_seen.has("bride"), "and then she is in your face, screaming")
	await frames(9)
	await shot("bride_jump")
	if sc.bride:
		var f: Vector3 = load("res://scripts/ghost.gd").face(sc.bride)
		check(f.distance_to(p.cam.global_position) < 0.8, "her face right at yours (%.2f m)" % f.distance_to(p.cam.global_position))
	await frames(150)
	check(sc.bride == null, "then she is gone")
	# 2. the mirror
	var mlist: Array = b.eggs.mirrors._list
	check(mlist.size() > 0, "there are mirrors")
	var m: Dictionary = mlist[0]
	var c: Vector3 = m.c
	var n: Vector3 = m.n
	var at := c + n * 1.0
	at.y = b.scares._ground(at + Vector3.UP * 0.3)
	stand(at, c)
	t = 0
	while sc._mirror_stage < 1 and t < 300:
		await frames(1)
		stand(at, c)
		t += 1
	check(sc._mirror_stage == 1, "in the mirror, someone stands behind you")
	await frames(10)
	await shot("mirror_behind")
	var her: Node3D = sc._mirror_her
	if her:
		var off: Vector3 = her.global_position - p.global_position
		check(Vector2(off.x, off.z).length() < 1.8 and off.dot(n) > 0.3, "behind you, not in front")
	# turn round: nobody
	stand(at, at - n * -3.0 + Vector3.UP * 1.5)
	await frames(10)
	await shot("mirror_turned")
	check(sc._mirror_stage == 2, "turn round and there is nobody")
	stand(at, c)
	var stage3 := false
	t = 0
	while not stage3 and t < 200:
		await frames(1)
		stand(at, c)
		stage3 = sc._mirror_stage == 3
		t += 1
	check(stage3, "look back: she is at your shoulder")
	await frames(3)
	await shot("mirror_shoulder")
	# 3. the second room
	for i in b.anomalies.size():
		if not b.anomalies[i].final and not b.anomalies[i].cleared:
			b._clear(i)
			break
	await frames(20)
	check(sc._room_her != null, "someone is standing in the second room opened")
	# the heartbeat: silent while nothing happens, loud for a few seconds after a scare, then gone
	await frames(60 * 10)
	check(not p.spiking(), "after a while with nothing happening, no heartbeat")
	sc._bump(0.6)
	await frames(30)
	check(p.spiking() and (p.heart == null or p.heart.playing), "a scare: the heart pounds")
	await frames(60 * 10)
	check(not p.spiking() and (p.heart == null or not p.heart.playing), "and it lets go again")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
