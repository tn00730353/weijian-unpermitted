extends SceneTree
## Phone controls: real finger taps (touch events) on the title, the settings menu,
## the opening story and the pause button. Run with: -s tests/touch_test.gd -- --touch

var fails := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func tap(vp: Vector2, idx: int = 0) -> void:
	# touch positions are in window pixels; the game draws at 1600x900 and is scaled
	var p: Vector2 = root.get_final_transform() * vp
	var d := InputEventScreenTouch.new()
	d.index = idx
	d.position = p
	d.pressed = true
	Input.parse_input_event(d)
	await process_frame
	await process_frame
	var u := InputEventScreenTouch.new()
	u.index = idx
	u.position = p
	u.pressed = false
	Input.parse_input_event(u)
	for i in 3:
		await process_frame

func key(kc: int) -> void:
	for down in [true, false]:
		var k := InputEventKey.new()
		k.keycode = kc
		k.physical_keycode = kc
		k.pressed = down
		Input.parse_input_event(k)
		for i in 3:
			await process_frame

func btn(pad, id: String) -> Dictionary:
	for x in pad._buttons():
		if x.id == id:
			return x
	return {}

func centre(c: Control) -> Vector2:
	return c.get_global_rect().get_center()

func find_button(n: Node, text: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			return b
	return null

func wait(s: float) -> void:
	await create_timer(s, true).timeout

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var hud = main.hud
	print("window ", DisplayServer.window_get_size(), " final ", root.get_final_transform())
	check(hud.touch_ui, "touch controls on")
	check(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch"), "taps work as clicks")

	# 設定 on the title
	var b := find_button(hud.root, "設定")
	check(b != null, "title has 設定")
	await tap(centre(b))
	check(hud.menu.visible, "tapping 設定 opens the menu")
	check(not hud.started and hud._intro_i < 0, "tapping 設定 does not start the game")
	# change something in the menu with a tap
	var low := find_button(hud.menu, "低")
	check(low != null, "menu has 畫質 低")
	await tap(centre(low))
	check(main.settings.v.quality == 0, "tapping 低 sets low quality")
	var mid := find_button(hud.menu, "中")
	await tap(centre(mid))
	var back := find_button(hud.menu, "返回")
	await wait(0.5)
	await tap(centre(back))
	check(not hud.menu.visible, "tapping 返回 closes the menu")

	# volume keys on the title do nothing
	for kc in [KEY_VOLUMEUP, KEY_VOLUMEDOWN]:
		await key(kc)
	check(not hud.started and hud._intro_i < 0, "volume keys do not start the game")
	await wait(8.0)
	check(not hud.started and hud._intro_i < 0, "the title waits for a tap")

	# 開始 plays the story
	await tap(centre(find_button(hud.root, "開始")))
	check(hud._intro_i == 0 and hud.intro_layer.visible, "tapping 開始 starts the story")
	check(hud._intro_text.text.begins_with("民國一一五年"), "first card: " + hud._intro_text.text)
	check(main.player.frozen, "player waits during the story")
	await tap(Vector2(800, 450))
	check(hud._intro_i == 1, "a tap shows the next card")
	await wait(14.0)
	check(hud._intro_i == 1, "cards wait for a tap (still %d)" % hud._intro_i)
	for kc in [KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_SPACE]:
		await key(kc)
	check(hud._intro_i == 1, "volume keys do not turn the page (still %d)" % hud._intro_i)
	await tap(centre(find_button(hud.intro_layer, "跳過")))
	check(hud.started and hud._intro_i < 0, "跳過 starts the game")
	check(not main.player.frozen, "player can move")
	for i in 5:
		await process_frame

	# a tap on the look side must not spray or range
	var sprays: int = main.building.remaining_total(false)
	await tap(Vector2(1200, 500))
	check(main.building.remaining_total(false) == sprays, "a look tap does nothing else")

	# the pad: 跳, 蹲 (a tap toggles), 噴漆 without the rangefinder
	var pad0 = hud.touch
	var pl = main.player
	await wait(1.0)
	var y0: float = pl.global_position.y
	await tap(pad0.get_global_transform() * btn(pad0, "jump").c, 2)
	var top := y0
	for i in 20:
		await process_frame
		top = maxf(top, pl.global_position.y)
	check(top > y0 + 0.15, "跳 jumps (%.2f m)" % (top - y0))
	await wait(1.0)
	await tap(pad0.get_global_transform() * btn(pad0, "crouch").c, 2)
	await wait(0.3)
	check(pl.crouching, "one tap on 蹲 crouches and stays down")
	await tap(pad0.get_global_transform() * btn(pad0, "crouch").c, 2)
	await wait(0.1)
	check(not pl.crouching, "a second tap stands up")
	check(not pl.ranging, "rangefinder is down")
	await tap(pad0.get_global_transform() * btn(pad0, "range").c, 2)
	await wait(0.3)
	check(pl.ranging, "a tap on 測距 raises the rangefinder and it stays up")
	await tap(Vector2(1200, 500))
	check(pl.ranging, "aiming with the other thumb keeps it up")
	await tap(pad0.get_global_transform() * btn(pad0, "range").c, 2)
	await wait(0.1)
	check(not pl.ranging, "a second tap lowers it")
	var msgs := []
	var cb := func(t, _s = 0.0): msgs.append(t)
	main.building.message.connect(cb)
	hud.msg_label.text = ""
	await tap(pad0.get_global_transform() * btn(pad0, "spray").c, 2)
	var sprayed: bool = hud.msg_label.text != "" or main.building.find_children("*", "Decal", true, false).size() > 0
	check(sprayed, "噴漆 works without the rangefinder ('%s')" % hud.msg_label.text)

	# 暫停 on the touch pad, with the same finger landing where 繼續 appears
	var pad = hud.touch
	var pb: Dictionary = {}
	for x in pad._buttons():
		if x.id == "menu":
			pb = x
	check(not pb.is_empty(), "touch pad has 暫停")
	await tap(pad.get_global_transform() * pb.c, 1)
	check(hud.menu.visible and paused, "暫停 pauses and opens the menu")
	await wait(0.6)
	await tap(centre(find_button(hud.menu, "繼續")))
	check(not hud.menu.visible and not paused, "繼續 resumes")

	# Android back button
	var k := InputEventKey.new()
	k.keycode = KEY_BACK
	k.pressed = true
	Input.parse_input_event(k)
	for i in 3:
		await process_frame
	var ku := InputEventKey.new()
	ku.keycode = KEY_BACK
	ku.pressed = false
	Input.parse_input_event(ku)
	for i in 3:
		await process_frame
	check(hud.menu.visible, "back button opens the pause menu")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
