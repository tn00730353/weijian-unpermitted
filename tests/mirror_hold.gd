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
	for k in ["idle", "range", "spray", "plan", "plan_range", "look_down", "off", "off_spray", "off_plan"]:
		p.flashlight_on = not k.begins_with("off")
		main.hud.touch_range = k.ends_with("range")
		main.hud.plan_view.visible = k.ends_with("plan") or k == "plan_range"
		if k.ends_with("spray"):
			p.hands.spray()
		if k == "look_down":
			stand(at, look + Vector3(0, -0.9, 0))
		elif k == "off":
			stand(at, look)
		if k.ends_with("spray"):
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
		# right-handed: one thing is in the right hand; the torch goes left when the right takes
		# something else, into the shirt pocket with two other things or when it is off
		var want_torch: String = {"idle": "R", "look_down": "R", "range": "L", "spray": "L", "plan": "L", "plan_range": "vest"}.get(k, "vest")
		print("  torch in ", p.hands.torch_hand, " drawing in ", p.hands.plan_hand, " right holds '", p.hands._item, "'")
		if p.hands.torch_hand != want_torch:
			print("  FAIL ", k, ": the torch should be in ", want_torch)
			fails += 1
		if k in ["plan", "off_plan"] and p.hands.plan_hand != "R":
			print("  FAIL ", k, ": the drawing alone goes in the right hand")
			fails += 1
		# the torch's copy is always there (in a hand, or in the shirt pocket) plus what you hold
		if k in ["range", "spray", "plan", "off_spray", "off_plan"] and shown != 2:
			print("  FAIL ", k, ": the reflection should hold the torch and one thing")
			fails += 1
		if k.begins_with("off") and p.hands.torch_hand != "vest":
			print("  FAIL ", k, ": a torch switched off should be put away, not held")
			fails += 1
		if k.begins_with("off") and e._me_bounce.visible:
			print("  FAIL ", k, ": the reflection is lit by a torch that is off")
			fails += 1
		root.get_texture().get_image().save_png("%s/hold_%s.png" % [out, k])
	print("FAILS: %d" % fails)
	quit(0)
