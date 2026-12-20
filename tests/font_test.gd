extends SceneTree
## Every character the game can show is in the UI font (a missing glyph is drawn as a box).
## After adding text with new characters: python3 tools/make_font.py

func _initialize() -> void:
	var font: Font = load("res://fonts/WeijianSans.ttf")
	var files: Array = ["res://dialogue/lines.json"]
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			files.append("res://scripts/" + f)
	var missing := {}
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		for i in text.length():
			var c := text.unicode_at(i)
			# whitespace (the full-width space) draws as a gap either way
			if c > 0x2000 and c != 0x3000 and not font.has_char(c):
				missing[String.chr(c)] = path.get_file()
	for ch in missing:
		print("  missing: ", ch, "  (", missing[ch], ")")
	print("FAILS: %d" % missing.size())
	quit(1 if missing.size() > 0 else 0)
