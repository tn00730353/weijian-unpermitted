extends SceneTree
## Sounds that go on must have no seam and no hole where they start over, sounds played once must
## end, and none of the ones heard again and again may be the same twice running.
const Bed := preload("res://scripts/bed.gd")
var fails := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _level(d: PackedByteArray, from: int, n: int) -> float:
	var e := 0.0
	var k := 0
	for i in range(from, mini(from + n, int(d.size() / 2.0)), 3):
		var v := d.decode_s16(i * 2) / 32768.0
		e += v * v
		k += 1
	return 10.0 * log(e / maxi(k, 1) + 1e-10) / log(10.0)

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	await process_frame
	var b = main.building
	print("%d recorded sounds" % b.real_sounds)

	check(not "/real/" in b.sounds["Whisper"].resource_path, "the whispering is the residents' own")
	# where a loop joins it is no quieter than the quiet stretches of the recording itself
	for key: String in ["Ambience", "Wind", "Drip", "FanHum", "Pump", "Fluorescent", "Mahjong", "Chant", "Whisper", "Breath", "TVStatic"]:
		var st = b.sounds.get(key)
		if not st is AudioStreamWAV or not b._loops(st) or not ("/real/" in st.resource_path or key == "Whisper"):
			continue                # the stand-ins made by hand are not what ships
		var n := int(st.mix_rate * 0.3)
		var size := int(st.data.size() / 2.0)
		var all: Array = []
		for i in range(0, size - n, n):
			all.append(_level(st.data, i, n))
		all.sort()
		var join := minf(_level(st.data, 0, n), _level(st.data, size - n, n))
		check(join > float(all[int(all.size() * 0.1)]) - 6.0, "%s goes round without a hole (%.0f dB at the join, %.0f in its quiet stretches)" % [key, join, all[int(all.size() * 0.1)]])
		check(absi(st.data.decode_s16(0) - st.data.decode_s16(size * 2 - 2)) < 3300, "%s has no click at the join" % key)
	# and what is played once dies away instead of being cut off
	for key: String in b.SOUND_KEYS:
		var st = b.sounds.get(key)
		if not st is AudioStreamWAV or b._loops(st) or not "/real/" in st.resource_path:
			continue
		var n := int(st.mix_rate * 0.02)
		var size := int(st.data.size() / 2.0)
		var top := -99.0
		for i in range(0, size - n, n):
			top = maxf(top, _level(st.data, i, n))
		check(_level(st.data, size - n, n) < top - 22.0, "%s dies away at the end" % key)

	# everything that goes on is a bed of two players taking turns
	var beds: Array = b.find_children("Bed*", "Node3D", true, false).filter(func(x): return x is Bed)
	check(beds.size() >= 6 and b.get_node_or_null("BedAmbience") != null, "%d places have a sound that goes on" % beds.size())
	for n in b.find_children("*", "AudioStreamPlayer3D", true, false):
		if n.playing and b._loops(n.stream) and not n.get_parent() is Bed and n.get_parent().name != "Eggs" and not n.get_parent() is AudioStreamPlayer3D:
			check(false, "%s loops on its own under %s" % [n.stream.resource_path, n.get_parent().name])
	var night = b.get_node("BedAmbience")
	var turned := 0
	var was: int = night._on
	var least := 0.0
	for i in 400:
		night._left = minf(night._left, 0.05)
		night._process(0.1)
		var p0 := db_to_linear(night._pl[0].volume_db - night.level) if night._pl[0].playing else 0.0
		var p1 := db_to_linear(night._pl[1].volume_db - night.level) if night._pl[1].playing else 0.0
		least = minf(least, linear_to_db(maxf(sqrt(p0 * p0 + p1 * p1), 0.0001)))
		if night._on != was:
			turned += 1
			was = night._on
	check(turned > 5 and least > -1.0, "the night changes over %d times and never drops (%.1f dB at most)" % [turned, least])
	b.night(-15.0, 0.1)
	for i in 30:
		await process_frame
	check(absf(night.level + 15.0) < 0.1, "and it steps back when told")

	# a sound recorded to go on, played once, ends by itself
	var before: int = b.get_child_count()
	for key: String in ["Breath", "Whisper", "Drip"]:
		b.play_2d(key)
		b.play_at(key, Vector3.ZERO)
	check(b.get_child_count() == before + 6, "six started")
	var t0 := Time.get_ticks_msec()
	while b.get_child_count() > before and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	check(b.get_child_count() <= before, "six ended")

	for key: String in b.variants:
		var last = null
		var same := false
		for i in 40:
			var s = b._take(key)
			same = same or s == last
			last = s
		check(not same, "%s: %d of them, never the same twice running" % [key, b.variants[key].size()])
	var step := ""
	var twice := false
	for i in 60:
		var s: String = b.step_key(Vector3.ZERO)
		twice = twice or (s == step and s != "Footstep")
		step = s
	check(not twice, "no two steps alike")

	# the radio: the song ends, the tape runs on, the next one starts
	var ra = b.radio
	ra._play(0)
	ra._pl.stop()
	ra._gap = 0.05
	ra._process(0.1)
	check(ra.song == 1 and ra._pl.playing, "after a song comes the next one, not the same again")
	ra._play(3)
	ra._gap = 0.05
	ra._process(0.1)
	check(ra.song == -1 and not ra._pl.playing, "after the blank tape it clicks off")

	# how the lines are played
	var act: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://dialogue/acting.json"))
	var none: Array = []
	for ev in main.dialogue.by_event:
		for l in main.dialogue.by_event[ev]:
			if not act.lines.has(l.id):
				none.append(l.id)
	check(none.is_empty(), "every line has its direction " + ", ".join(none))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
