extends SceneTree
## The loading page: on screen at once, the bar fills, then the game's title appears.
var fails := 0
func check(c: bool, what: String) -> void:
	print(("  ok   " if c else "  FAIL ") + what)
	if not c:
		fails += 1

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	change_scene_to_file("res://loading.tscn")
	await process_frame
	await process_frame
	var ld = current_scene
	check(ld != null and ld.name == "Loading", "the loading page is up straight away")
	var seen_pct := false
	var k := 0
	while k < 6000 and (current_scene == null or current_scene.name == "Loading"):
		await process_frame
		if current_scene and current_scene.name == "Loading" and current_scene._pct.text.contains("%"):
			seen_pct = true
		k += 1
	check(seen_pct, "it counts up while it reads (%d files)" % (ld._total if is_instance_valid(ld) else -1))
	await process_frame
	check(current_scene != null and current_scene.name == "Main", "then the game (%d ms)" % (Time.get_ticks_msec() - t0))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
