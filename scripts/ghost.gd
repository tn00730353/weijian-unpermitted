extends RefCounted
## 紅衣女, the woman in red: the dead bride (tools/make_ghost.py repaints Microsoft Rocketbox's
## Female_Adult_11, MIT). Stands with her arms hanging, her head dropped to one side.
## Built on any layer: on eggs.L_ME she is only in the mirrors.

const DIR := "res://assets/ghost/"
const HEIGHT := 1.62

static func available() -> bool:
	return ResourceLoader.exists(DIR + "bride.fbx")

static func _tex(p: String) -> Texture2D:
	return load(p) as Texture2D if ResourceLoader.exists(p) else null

static func _mat(part: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(DIR + "bride_%s.jpg" % part)
	var n := _tex(DIR + "bride_%s_normal.png" % part)
	if n:
		m.normal_enabled = true
		m.normal_texture = n
	m.roughness = 0.75 if part == "body" else 0.55
	if part == "body":
		m.albedo_color = Color(0.62, 0.3, 0.3)   # deep red under a warm torch: not pink, not brown
	if part == "head":
		m.subsurf_scatter_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"      # the only renderer that has it
		m.subsurf_scatter_strength = 0.15
	return m

## Returns her root (feet at its origin, facing its -Z), or null when the model is not there.
static func build(parent: Node3D, layer: int) -> Node3D:
	if not available():
		return null
	var who: Node3D = (load(DIR + "bride.fbx") as PackedScene).instantiate()
	var root := Node3D.new()
	root.name = "WomanInRed"
	parent.add_child(root)
	root.add_child(who)
	who.scale = Vector3.ONE * (HEIGHT / 1.66)
	who.rotation.y = PI                     # the model looks along +z
	var hair := StandardMaterial3D.new()
	hair.albedo_texture = _tex(DIR + "bride_hair.png")
	hair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	hair.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair.roughness = 0.8
	var mats := {"body": _mat("body"), "head": _mat("head"), "opacity": hair}
	var sk: Skeleton3D = null
	for c in who.find_children("*", "", true, false):
		if c is Skeleton3D:
			sk = c
		elif c is MeshInstance3D:
			var mi: MeshInstance3D = c
			mi.layers = layer
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			for i in mi.mesh.get_surface_count():
				var nm: String = mi.mesh.surface_get_name(i)
				for part: String in mats:
					if nm.ends_with(part):
						mi.set_surface_override_material(i, mats[part])
	for c in who.find_children("*", "AnimationPlayer", true, false):
		c.queue_free()
	if sk:
		_pose(sk)
		if not sk.is_inside_tree():
			sk.tree_entered.connect(func() -> void: _pose.call_deferred(sk), CONNECT_ONE_SHOT)
	# a cold light from below her chin, off until she is in your face (the torch, held low and to
	# the right, misses a face that close)
	var lamp := OmniLight3D.new()
	lamp.name = "FaceLight"
	lamp.light_color = Color(0.78, 0.86, 0.95)
	lamp.light_energy = 0.0
	lamp.omni_range = 1.8
	lamp.omni_attenuation = 1.6
	lamp.light_cull_mask = layer
	lamp.position = Vector3(0.0, HEIGHT - 0.6, -0.3)
	root.add_child(lamp)
	return root

static func light_face(root: Node3D, energy: float) -> void:
	var l := root.get_node_or_null("FaceLight") as OmniLight3D
	if l:
		l.light_energy = energy

static func _pose(sk: Skeleton3D, bowed: bool = true) -> void:
	var person: GDScript = load("res://scripts/person.gd")
	person._rb_pose(sk, true)
	if not bowed:
		sk.force_update_all_bone_transforms()
		return
	# the head dropped forward and to one side, the way a hanged neck lets it go
	for nm in ["Bip01 Neck", "Bip01 Head"]:
		var b := sk.find_bone(nm)
		if b < 0:
			continue
		var q: Quaternion = sk.get_bone_pose_rotation(b)
		var tilt := Quaternion(Vector3(1, 0, 0), 0.32 if nm == "Bip01 Head" else 0.18) * Quaternion(Vector3(0, 0, 1), 0.38 if nm == "Bip01 Head" else 0.0)
		sk.set_bone_pose_rotation(b, q * tilt)
	sk.force_update_all_bone_transforms()

## Head hanging (standing far off) or lifted, looking straight at you (up close).
static func bow(root: Node3D, bowed: bool) -> void:
	for c in root.find_children("*", "Skeleton3D", true, false):
		_pose(c, bowed)

## Where her face is, in world space (for putting her right in front of a camera).
static func face(root: Node3D) -> Vector3:
	for c in root.find_children("*", "Skeleton3D", true, false):
		var sk: Skeleton3D = c
		var b := sk.find_bone("Bip01 Head")
		if b >= 0:
			return (sk.global_transform * sk.get_bone_global_pose(b)).origin + Vector3.UP * 0.08
	return root.global_position + Vector3.UP * (HEIGHT - 0.12)
