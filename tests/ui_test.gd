extends SceneTree
## Title screen, settings menu, subtitles and dialogue events. Saves screenshots to $SHOT_DIR if set.

var fails := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func shot(name: String) -> void:
	var out := OS.get_environment("SHOT_DIR")
	if out == "":
		return
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var hud = main.hud
	check(hud.menu != null, "settings menu exists")
	check(AudioServer.get_bus_index("Radio") > 0 and AudioServer.get_bus_index("Voice") > 0, "audio buses made")
	check(main.dialogue.by_event.has("start"), "dialogue lines loaded")
	await shot("title")
	hud._open_menu_title()
	check(hud.menu.visible, "menu opens from title")
	await shot("menu")
	hud.menu._on_preset(0)
	main.settings.apply(main)
	check(main.settings.v.gi == false and main.get_viewport().scaling_3d_scale < 0.9, "low preset applied")
	hud.menu._on_preset(2)
	main.settings.v.fov = 90.0
	main.settings.apply(main)
	check(is_equal_approx(main.player.cam.fov, 90.0), "fov applied")
	main.settings.v.brightness = 1.0
	main.settings.apply(main)
	check(main.env.tonemap_exposure > 1.2, "brightness applied")
	main.settings.v = main.settings.defaults()
	main.settings.apply(main)
	hud.menu._close()
	check(not hud.menu.visible, "menu closes")
	hud._start()
	await process_frame
	hud.open_pause()
	check(paused and hud.menu.visible, "pause menu pauses the game")
	check(hud.menu._home.visible, "the pause menu has 回主畫面")
	await shot("pause")
	hud.menu._opened_ms -= 1000
	hud.menu._home_pressed()
	check(hud.menu._home.text == "再按一次確定" and hud.menu.visible, "回主畫面 asks once more before leaving")
	hud.menu._close()
	check(not paused, "closing resumes")
	var vr: Rect2 = root.get_visible_rect()
	for n in ["msg_label", "sub_label", "range_label", "hint_label", "crosshair"]:
		var c: Control = hud.get(n)
		check(vr.encloses(c.get_global_rect()), n + " is on screen")
	main.building.story.emit("start")
	for i in 10:
		await process_frame
	check(hud.sub_label.text.begins_with("主任"), "subtitle shows the supervisor: " + hud.sub_label.text)
	await shot("subtitle")
	var n_before: int = main.dialogue.queue.size()
	main.building.story.emit("start")
	check(main.dialogue.queue.size() == n_before, "lines play once")
	main.building.story.emit("near")
	check(main.dialogue.queue.size() == n_before + 1, "near whisper queued")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
