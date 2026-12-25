extends SceneTree
## The papers (scripts/papers.gd), the standing fans, and what 主任 says about what you do:
## every sheet opens, turns, and goes back; what has been read is counted; every paper is lying or
## hanging somewhere; the supervisor's remarks come once each and never over one another.

var fails := 0

func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	var b: Node3D = main.building
	var p: CharacterBody3D = main.player
	var d: Node = main.dialogue
	p.frozen = false
	await frames(10)
	var papers: Node3D = b.papers
	var placed := {}
	for it: Dictionary in b.things.items:
		if it.name == "paper":
			placed[it.doc] = it
	for id: String in papers.DOCS:
		if not id in ["photo", "news", "homework", "letter", "mail"]:
			check(placed.has(id), "%s is somewhere in the building" % id)
		papers.open(id)
		var n: int = papers._steps.size()
		var fine: bool = papers.reading() and n > 0
		for k in n:
			fine = fine and papers.reading() and papers._sheet.texture != null and papers._cap.text != ""
			papers.next()
		check(fine and not papers.reading(), "%s: %d views, and back it goes" % [id, n])
	# each notice in the mailbox is filled in with its own number, date and place
	papers.open("mail")
	var own := true
	for k in papers._steps.size():
		await frames(2)
		var on: Array = papers._marks.get_children().map(func(l): return l.text)
		for row in papers.page_text().split("\n"):
			own = own and row in on
		papers.next()
	check(own, "every notice in the mailbox shows its own words")
	check(papers.read.size() == papers.DOCS.size(), "all %d counted as read" % papers.DOCS.size())
	check(not papers.f35_left(), "nothing left on 3.5F")
	# walking off puts it back
	papers.open("hearing")
	p.global_position += Vector3(1.0, 0, 0)
	await frames(3)
	check(not papers.reading(), "walking off puts it back")
	# every paper with a line of his has a voice for it
	for ev: String in d.by_event:
		if ev.begins_with("read_") or ev.begins_with("do_") or ev.begins_with("idle_") or ev == "f35":
			for l: Dictionary in d.by_event[ev]:
				if not FileAccess.file_exists("res://voice_fish/%s.wav" % l.id):
					check(false, "no voice for %s" % l.id)
			if ev.begins_with("read_"):
				check(papers.DOCS.has(ev.substr(5)), "%s is a paper" % ev)
	# remarks: once each, not two at a time
	d.queue.clear()
	d._busy = 0.0
	d._last_remark = -100.0
	check(d.remark("do_sit") and d.queue.size() == 1, "sitting down is remarked on")
	check(not d.remark("do_bed"), "not two at once")
	d.queue.clear()
	d._last_remark = -100.0
	d._busy = 0.0
	check(not d.remark("do_sit"), "and never the same again")
	check(d.remark("idle_1", 0.0), "idle on 2F")
	d.queue.clear()
	d._last_remark = -100.0
	d._busy = 0.0
	for k in 8:
		b.did.emit("open")
	check(d.queue.size() == 1, "going through eight cupboards")
	# the fans
	var kinds: Array = b.stand_fans.map(func(f): return f.kind)
	check("look" in kinds and "ribbon" in kinds and "breath" in kinds, "%d standing fans, three of them not right" % kinds.size())
	for f: Node3D in b.stand_fans:
		var a: String = f.press()
		await frames(30)
		var c: String = f.press()
		check(a != "" and c != "" and a != c, "%s fan: %s / %s" % [f.kind, a.replace("\n", " "), c.replace("\n", " ")])
		if f.kind == "look":
			var y: float = f.head.rotation.y
			for k in 60 * 9:
				await physics_frame
			check(absf(angle_difference(y, f.head.rotation.y)) > 0.15, "switched off, it turns its head (%.2f rad)" % absf(angle_difference(y, f.head.rotation.y)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
