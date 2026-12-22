extends SceneTree
## Every screen shape: 4:3 tablets, 16:9, 20:9 and 21:9 phones, with a fake notch.
## Checks that buttons, text and the touch pad stay inside the safe area and on screen.
## Run with: -s tests/screens_test.gd -- --touch   (saves pictures to $SHOT_DIR if set)

var fails := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var hud = main.hud
	var out := OS.get_environment("SHOT_DIR")
	var shapes := [["4x3", Vector2i(1200, 900)], ["16x9", Vector2i(1600, 900)], ["20x9", Vector2i(2000, 900)], ["21x9", Vector2i(2100, 900)]]
	for phase in ["title", "intro", "play", "menu"]:
		if phase == "intro":
			hud._start_intro()
		elif phase == "play":
			hud._end_intro()
			await create_timer(1.2, true).timeout
			main.player.frozen = true
		elif phase == "menu":
			hud.menu.open(true) if hud.menu.has_method("open") else hud.menu.show()
		for sh in shapes:
			root.size = sh[1]
			await process_frame
			hud.safe_override = Vector4(110, 0, 40, 30)   # notch on the left, rounded corners, gesture bar
			hud.update_safe_area()
			for i in 4:
				await process_frame
			var vr: Rect2 = root.get_visible_rect()
			var m: Vector4 = hud.safe_margins
			var safe := Rect2(vr.position + Vector2(m.x, m.y), vr.size - Vector2(m.x + m.z, m.y + m.w)).grow(1.0)
			var bad := []
			for c in hud.root.find_children("*", "Control", true, false):
				var ctl := c as Control
				if not ctl.is_visible_in_tree():
					continue
				var is_text: bool = ctl is FolkUI.Couplet or (ctl is Label and (ctl as Label).text != "") or ctl is Button
				if not is_text:
					continue
				if ctl is Label and (ctl as Label).modulate.a < 0.05:
					continue
				var r := ctl.get_global_rect()
				if phase == "menu" and hud.menu.is_ancestor_of(ctl):
					# the list scrolls: only its sides can meet the camera
					if ctl.get_parent().get_parent() is VBoxContainer:
						r.position.y = safe.get_center().y; r.size.y = 1.0
					elif not hud.menu.is_ancestor_of(ctl) or r.position.y > safe.end.y - 80.0:
						r.position.y = safe.get_center().y; r.size.y = 1.0
				# a label may be wider than its text: check the text itself
				if ctl is Label:
					var lab := ctl as Label
					var font := lab.get_theme_font("font")
					var fs := lab.get_theme_font_size("font_size")
					var w := 0.0
					for line in lab.text.split("\n"):
						w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
					if lab.autowrap_mode == TextServer.AUTOWRAP_OFF and lab.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
						r = Rect2(r.get_center().x - w * 0.5, r.position.y, w, r.size.y)
					elif lab.autowrap_mode == TextServer.AUTOWRAP_OFF:
						r.size.x = minf(r.size.x, w)
				if not safe.encloses(r):
					bad.append("%s '%s' %s" % [ctl.get_class(), (ctl.text if "text" in ctl else "").substr(0, 12), r])
			if phase == "play" and hud.touch:
				var t: Control = hud.touch
				for b in t._buttons():
					var rr := Rect2(t.global_position + b.c - Vector2(b.r, b.r), Vector2(b.r, b.r) * 2.0)
					if not safe.encloses(rr):
						bad.append("pad %s %s" % [b.id, rr])
				var bs: Array = t._buttons()
				for i in bs.size():
					if bs[i].r < 44.0:
						bad.append("pad %s too small (%.0f)" % [bs[i].id, bs[i].r])
					for j in range(i + 1, bs.size()):
						if bs[i].c.distance_to(bs[j].c) < bs[i].r + bs[j].r + 6.0:
							bad.append("pad %s overlaps %s" % [bs[i].id, bs[j].id])
			check(bad.is_empty(), "%s %s inside the safe area %s" % [phase, sh[0], "" if bad.is_empty() else str(bad)])
			if out != "":
				root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, phase, sh[0]])
	# a tap on the pause button still lands with the pad moved in from the notch
	if hud.touch:
		var t: Control = hud.touch
		var pb: Dictionary = {}
		for b in t._buttons():
			if b.id == "menu":
				pb = b
		var vp_pos: Vector2 = t.global_position + pb.c
		var wp: Vector2 = root.get_final_transform() * vp_pos
		for down in [true, false]:
			var e := InputEventScreenTouch.new()
			e.position = wp
			e.pressed = down
			Input.parse_input_event(e)
			for i in 3:
				await process_frame
		check(hud.menu.visible, "pause button works inside the safe area")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
