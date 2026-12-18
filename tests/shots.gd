extends SceneTree
## Renders a few views to PNG (run under xvfb with a software Vulkan driver).

var main: Node
var b: Node3D
var p: CharacterBody3D

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	b = main.building
	p = main.player
	main.hud._start()
	main.hud.title_layer.hide()
	main.hud.msg_label.text = ""
	p.frozen = true
	var out: String = OS.get_environment("SHOT_DIR")
	var only: String = OS.get_environment("SHOT_ONLY")
	var views := [
		["street", Vector3(-850, 150, 0), Vector3(300, 0, 650), false],
		["arcade", Vector3(60, -200, 0), Vector3(400, 0, 130), true],
		["stair2f", Vector3(330, 80, 310), Vector3(800, -60, 430), true],
		["living2f", Vector3(120, 300, 310), Vector3(380, 560, 380), true],
		["sealed2f", Vector3(1560, 390, 310), Vector3(1790, 420, 420), false],
		["roof", Vector3(330, 260, 1240), Vector3(1500, 420, 1300), true],
		["understair", Vector3(345, 30, 310), Vector3(560, 90, 540), true],
		["landing3f", Vector3(380, 0, 620), Vector3(330, -140, 660), true],
		["corridor3f", Vector3(640, 210, 930), Vector3(1700, 210, 1050), true],
		["sofa2f", Vector3(420, 330, 310), Vector3(150, 560, 360), true],
		["tv2fA", Vector3(420, -420, 310), Vector3(180, -190, 400), true],
		["roofA", Vector3(330, -250, 1240), Vector3(60, -540, 1260), true],
	]
	for v in views:
		if only != "" and only != v[0]:
			continue
		var feet: Vector3 = b.G(v[1].x, v[1].y, v[1].z + 2)
		var tgt: Vector3 = b.G(v[2].x, v[2].y, v[2].z)
		p.global_position = feet
		var eye := feet + Vector3(0, 1.6, 0)
		var d := tgt - eye
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		p._apply_look()
		p.flashlight_on = v[3]
		for i in 90:
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png(out + "/" + v[0] + ".png")
		print("saved ", v[0])
	quit(0)
