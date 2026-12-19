extends SceneTree
## The 稽查日誌: a logbook on every landing, 互動 on it saves, a wall coming down saves by itself,
## and the title's 繼續 brings back the cleared walls, the open gates, what was found and heard,
## and where you stood.

var fails := 0

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	var path := ProjectSettings.globalize_path("user://save.json")
	var backup := ""
	if FileAccess.file_exists("user://save.json"):
		backup = FileAccess.get_file_as_string("user://save.json")
	DirAccess.remove_absolute(path)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await frames(5)
	check(main.saver.books.size() == main.building.floors + 1, "a logbook on every landing (%d)" % main.saver.books.size())
	# none hangs on a door: it would float in the doorway once the door opened
	var sp: PhysicsDirectSpaceState3D = main.building.get_world_3d().direct_space_state
	for bk in main.saver.books:
		var rt: Node3D = (bk[0] as Node3D).get_parent()
		var n: Vector3 = rt.global_basis.z
		var q := PhysicsRayQueryParameters3D.create(rt.global_position + n * 0.15, rt.global_position - n * 0.05, 1)
		q.exclude = [(bk[0] as StaticBody3D).get_rid()]
		var h := sp.intersect_ray(q)
		check(not h.is_empty() and not main.saver._moves(h.collider), "the %dF logbook hangs on a wall, not a door" % [int(bk[1]) + 1])
	main.hud._start()
	var b = main.building
	var p = main.player
	# clear every wall on 2F, the way the game does
	var cleared := []
	for i in b.anomalies.size():
		if b.anomalies[i].floor == 1 and not b.anomalies[i].final:
			b.anomalies[i].marked = true
			b._clear(i)
			cleared.append(i)
	await frames(10)
	check(FileAccess.file_exists("user://save.json"), "a wall coming down saves by itself")
	# stand by the 3F book and sign it
	var book: Node3D = null
	for bk in main.saver.books:
		if bk[1] == 2:
			book = bk[0]
	p.global_position = b.landing(2)
	p.yaw = 1.0
	p.snap()
	await frames(3)
	var msg: String = str(b.interact(book))
	check(msg.contains("存檔"), "互動 on the logbook saves: " + msg.replace("\n", " "))
	var saved_at: Vector3 = p.global_position
	b.eggs.flags.mail = true
	main.dialogue.played["r_2f"] = true
	main.saver.save()
	main.queue_free()
	await frames(5)

	# a new night: 繼續
	var m2: Node = load("res://main.tscn").instantiate()
	root.add_child(m2)
	await process_frame
	await frames(5)
	var found := false
	for c in m2.hud.title_layer.find_children("*", "Button", true, false):
		if c.text == "繼續":
			found = true
	check(found, "the title has 繼續")
	m2.hud._continue()
	await frames(5)
	var b2 = m2.building
	var all_back := true
	for i in cleared:
		all_back = all_back and b2.anomalies[i].cleared and not b2.anomalies[i].node.visible
	check(all_back, "the walls taken down are still down (%d)" % cleared.size())
	check(b2.cleared_count == cleared.size(), "cleared count %d" % b2.cleared_count)
	var gate_open := false
	for d in b2.doors:
		if d.gate and d.lock == 1:
			gate_open = d.open
	check(gate_open, "the 2F gate stands open")
	check(m2.player.global_position.distance_to(saved_at) < 0.3, "back where the book was signed (%.2f m)" % m2.player.global_position.distance_to(saved_at))
	check(b2.eggs.flags.mail, "the mailbox fragment is remembered")
	check(m2.dialogue.played.get("r_2f", false), "lines already heard are not played again")
	check(not m2.player.frozen and m2.hud.started, "playing straight away, no opening story")
	DirAccess.remove_absolute(path)
	if backup != "":
		var f := FileAccess.open("user://save.json", FileAccess.WRITE)
		f.store_string(backup)
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
