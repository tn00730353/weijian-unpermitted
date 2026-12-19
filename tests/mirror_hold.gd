extends SceneTree
## The reflection holds what you hold: the torch, the rangefinder, the can, the drawing
## (SHOT_DIR=..., under xvfb).
var p
func stand(at: Vector3, look: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d: Vector3 = look - (at + Vector3.UP * p.EYE)
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._apply_look()
	p.snap()

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	var b = main.building
	var e = b.eggs
	p = main.player
	var out := OS.get_environment("SHOT_DIR")
	var fh: float = b.FH
	var at: Vector3 = b.G(750, 30, fh + 155)
	var look: Vector3 = b.G(750, 147, fh + 155 + 140)
	stand(at, look)
	var fails := 0
	for k in ["idle", "range", "spray", "plan", "look_down"]:
		main.hud.touch_range = k == "range"
		main.hud.plan_view.visible = k == "plan"
		if k == "spray":
			p.hands.spray()
		if k == "look_down":
			stand(at, look + Vector3(0, -0.9, 0))
		if k == "spray":
			var w := 0
			while w < 90 and not p.hands.can.visible:
				await process_frame
				w += 1
			for i in 6:
				await process_frame
		else:
			for i in 50:
				await process_frame
		var copies: Array = e._me_items.values()
		var shown := 0
		for c in copies:
			if c.visible:
				shown += 1
		print(k, " live=", e.mirrors.live(), " copies shown=", shown, " torch=", e._me_torch.visible)
		if k in ["range", "spray", "plan"] and shown != 1:
			print("  FAIL ", k, ": the reflection should hold one thing")
			fails += 1
		root.get_texture().get_image().save_png("%s/hold_%s.png" % [out, k])
	print("FAILS: %d" % fails)
	quit(0)
