extends SceneTree
## 《入贅》 in pictures: the slippers, the red hem past them, her face (SHOT_DIR=..., under xvfb).
func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	var b = main.building
	var s = b.scares
	var out := OS.get_environment("SHOT_DIR")
	for i in 30:
		await physics_frame
	b.eggs.bad_envelope()
	var t := 0.0
	for at in [3.6, 6.0, 8.6, 10.2, 11.4]:
		while t < at:
			await physics_frame
			t += 1.0 / 60.0
		root.get_texture().get_image().save_png("%s/be1_%.1f.png" % [out, at])
		print("shot ", at)
	quit(0)
