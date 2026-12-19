extends SceneTree
## The anti-copy marks in place (SHOT_DIR=..., under xvfb).
func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	var b = main.building
	var p = main.player
	var out := OS.get_environment("SHOT_DIR")
	var rz: float = b.floors * b.FH
	var views := {"mark_roof": [b.G(620, 40, rz + 2), b.G(800, -60, rz + 150)], "mark_sticker": [b.G(530, 0, 2), b.G(530, b.SH, 178)]}
	for k in views:
		var at: Vector3 = views[k][0]
		var look: Vector3 = views[k][1]
		for i in 60:
			await process_frame
		p.global_position = at
		var d: Vector3 = look - (at + Vector3.UP * p.EYE)
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		p._apply_look()
		for i in 30:
			p.global_position = at
			p.velocity = Vector3.ZERO
			await process_frame
		print(k, " at ", p.global_position)
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit(0)
