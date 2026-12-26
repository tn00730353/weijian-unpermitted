extends SceneTree
## The game in the four languages: the fonts have every character of the translations, every
## screen fits its place, the language changes while the game runs, papers get their translation
## beside them, and the dubbed voices are found. (Whether every text is translated:
## tools/check_lang.py.) Pictures go to $SHOT_DIR.   -- --code en   for one language

const L := preload("res://scripts/lang.gd")
var fails := 0
var main: Node

func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name_: String) -> void:
	var out := OS.get_environment("SHOT_DIR")
	if out == "":
		return
	await frames(3)
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, L.code, name_])

func missing(c: String) -> String:
	var font: Font = load(L.FONTS[c])
	var zh: Font = load(L.FONTS.zh)
	var words := FileAccess.get_file_as_string("res://lang/%s.json" % c)
	var d: Dictionary = JSON.parse_string(words)
	var papers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/papers.json"))
	var text := "".join(d.values())
	for doc in papers:
		text += "".join(papers[doc][c])
	var out := {}
	for i in text.length():
		var u := text.unicode_at(i)
		if u > 0x20 and u != 0x3000 and not font.has_char(u) and not zh.has_char(u):
			out[String.chr(u)] = true
	return "".join(out.keys())

## Every label and button that shows: inside the screen, and its words inside it.
func fits(where: String, under: Node) -> void:
	var screen := root.get_visible_rect().grow(2.0)
	var bad: Array = []
	for c: Control in under.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or not (c is Label or c is Button) or c.text.strip_edges() == "":
			continue
		var inside := c.get_parent()
		var scrolled := false
		while inside != null:
			scrolled = scrolled or inside is ScrollContainer
			inside = inside.get_parent()
		var r := c.get_global_rect()
		if scrolled:
			if r.position.x < 0.0 or r.end.x > screen.end.x:
				bad.append("%s runs off the side" % c.text.left(24))
			continue
		var font := c.get_theme_font("font")
		var fs := c.get_theme_font_size("font_size")
		if c is Button:
			if font.get_multiline_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > c.size.x + 2.0:
				bad.append("button %s wider than itself" % c.text.left(24))
		elif c.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var need := font.get_multiline_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			if need.x > screen.size.x:
				bad.append("%s wider than the screen" % c.text.left(24))
		if not screen.encloses(r) and r.size.x < screen.size.x:
			bad.append("%s off the screen %s" % [c.text.left(24), r])
	check(bad.is_empty(), "%s: %s fits %s" % [L.code, where, "" if bad.is_empty() else "; ".join(bad.slice(0, 6))])

## As hud.set_language does, but nothing is written into the settings the other tests read.
func change(c: String) -> void:
	L.use(c)
	main.hud._relang()

## The button that the subtitle lies on, "" for none.
func _on_button(hud: Node) -> String:
	var l: Label = hud.sub_label
	var fs := l.get_theme_font_size("font_size")
	var f := l.get_theme_font("font")
	var y := l.position.y
	for line in l.text.split("\n"):
		var w := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := Rect2(l.position.x + l.size.x * 0.5 - w * 0.5, y, w, f.get_height(fs))
		for b in hud.touch._buttons():
			if Vector2(clampf(b.c.x, r.position.x, r.end.x), clampf(b.c.y, r.position.y, r.end.y)).distance_to(b.c) < b.r:
				return str(b.id)
		y += f.get_height(fs) + 3.0
	return ""

func _initialize() -> void:
	var only := ""
	var args := OS.get_cmdline_user_args()
	if "--code" in args:
		only = args[args.find("--code") + 1]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	if "--size" in args:      # --size 1600x1000
		var wh := args[args.find("--size") + 1].split("x")
		root.size = Vector2i(int(wh[0]), int(wh[1]))
		await frames(4)
	var hud: Node = main.hud
	root.disable_3d = OS.get_environment("SHOT_DIR") != ""      # pictures of the words only, quick to draw
	main.settings.v.lang = ""          # the other tests keep their Chinese
	L.use("zh")
	hud._relang()
	for c in ["ja", "en", "ko"]:
		var m := missing(c)
		check(m == "", "%s: every character has a shape %s" % [c, m])
	for c in L.CODES:
		if only != "" and c != only:
			continue
		change(c)
		await frames(4)
		check(L.code == c, "changed to %s on the title" % c)
		fits("title", hud)
		await shot("title")
		hud._open_menu_title()
		await frames(3)
		check(hud.menu.visible and hud.menu._title.text == L.t("設定"), "%s: settings titled %s" % [c, hud.menu._title.text])
		fits("settings", hud.menu)
		await shot("settings")
		hud.menu._opened_ms -= 1000
		hud.menu._close()
	change(L.CODES[0] if only == "" else only)
	await frames(4)
	hud._start()
	main.player.frozen = false
	await frames(6)
	var b: Node3D = main.building
	for c in L.CODES:
		if only != "" and c != only:
			continue
		change(c)
		await frames(5)
		check(L.code == c, "%s while playing" % c)
		# every line of the dialogue as a subtitle, every message, on the screen
		var worst := 0
		var hit: Array = []
		for ev in main.dialogue.by_event:
			for l in main.dialogue.by_event[ev]:
				hud.subtitle(L.t(l.speaker), L.t(l.text), 3.0)
				worst = maxi(worst, hud.sub_label.get_line_count())
				if hud.touch and ev != "intro":      # (the opening has a page of its own)
					var why := _on_button(hud)
					if why != "":
						hit.append("%s: %s" % [why, l.text])
		check(worst <= (4 if hud.touch else 3), "%s: subtitles take at most %d lines" % [c, worst])
		check(hit.is_empty(), "%s: no subtitle lies on a button %s" % [c, str(hit.slice(0, 3))])
		hud.show_message(L.t("月琴，彈的人很慢。\n唱到一半，有個女人跟著哼了起來。"), 5.0)
		fits("game", hud)
		await shot("game")
		hud.toggle_plan()
		await frames(4)
		await shot("plan")
		hud.toggle_plan()
		var papers: Node3D = b.papers
		for id: String in papers.DOCS:
			papers.said_on = false
			papers.open(id)
			var fine: bool = not papers._said.visible and papers._ask.visible == (c != "zh")
			if id == "typhoon":
				await shot("paper_plain")
			papers.toggle_words()
			for k in papers._steps.size():
				await process_frame
				if c != "zh":
					var fs: int = papers._said_l.get_theme_font_size("font_size")
					var r: Rect2 = papers._said.get_global_rect()
					fine = fine and papers._said.visible and papers._said_l.text.length() > 10 and fs >= 14 and root.get_visible_rect().encloses(r) and papers._cap.text != ""
				else:
					fine = fine and not papers._said.visible
				if id in ["news", "typhoon", "homework", "mail"] and k == papers._steps.size() - (3 if id == "news" else 1):
					await shot("paper_" + id)
				papers.next()
			check(fine and not papers.reading(), "%s: %s opens plain, and has its words when asked" % [c, id])
	# the voices: in another language everyone in the building speaks it
	L.use("en")
	for c in ["", "ja", "en", "ko"]:
		L.voice = c
		var lost: Array = []
		for ev in main.dialogue.by_event:
			for l in main.dialogue.by_event[ev]:
				var f: String = L.voice_file(l.id)
				if c != "" and not f.begins_with("res://voice_%s/" % c):
					lost.append(l.id)
		check(lost.is_empty(), "voices %s %s" % [c if c != "" else "original", ", ".join(lost)])
	# every year is 民國, with the western one behind it for readers of the other languages
	var day := {"year": 2026, "month": 12, "day": 18}
	var plain := RegEx.create_from_string("(?<![0-9(（])(19|20)[0-9]{2}(?![0-9)）]|s\\)|년\\)|年）)|(?<!（)[一二][〇一二三四五六七八九]{3}年")
	for c in L.CODES:
		L.use(c)
		check("115" in L.date(day) and ("2026" in L.date(day)) == (c != "zh"), "%s: %s" % [c, L.date(day)])
		var bare: Array = []
		var texts: Array = [] if c == "zh" else (JSON.parse_string(FileAccess.get_file_as_string("res://lang/%s.json" % c)) as Dictionary).values()
		if c != "zh":
			for doc in (JSON.parse_string(FileAccess.get_file_as_string("res://lang/papers.json")) as Dictionary).values():
				texts.append_array(doc[c])
		for s: String in texts:
			var m := plain.search(s)
			if m:
				bare.append(m.get_string() + " in " + s.left(30))
		check(bare.is_empty(), "%s: no western year without 民國 %s" % [c, str(bare)])
	L.use("en")
	print("screen ", root.get_visible_rect().size)
	check(Node.get_orphan_node_ids().is_empty(), "nothing is left lying outside the scene (%d; the game crashed when it closed)" % Node.get_orphan_node_ids().size())
	# An endless tween has to be the thing's own that it moves. Otherwise it outlives it, and a release
	# build (which lacks the editor's guard) never comes back from it: changing the language froze.
	var stray: Array = []
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			for line in FileAccess.get_file_as_string("res://scripts/" + f).split("\n"):
				if "set_loops(" in line and not ".create_tween()" in line:
					stray.append("%s: %s" % [f, line.strip_edges()])
	check(stray.is_empty(), "endless tweens end with what they move %s" % str(stray))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
