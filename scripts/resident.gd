extends Node3D
## 未遷戶 — the resident who never moved out. Invisible, walks through walls,
## and comes toward light. The rangefinder can read it; sometimes, in a flicker, you see it.

var building: Node3D
var player: Node3D
var area: Area3D
var body_mesh: MeshInstance3D
var whisper: AudioStreamPlayer3D
var target := Vector3.ZERO
var provoked := 0.0
var wander_t := 0.0
var leaving := false
var _mat: StandardMaterial3D
var _seen := 0.0
var _disturb_t := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # it moves every frame, not on ticks
	area = Area3D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	area.add_child(cs)
	add_child(area)

	# a thin, tall figure that only shows for an instant when a light drops out near it
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.2
	cm.height = 1.85
	body_mesh.mesh = cm
	body_mesh.material_override = _mat
	body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body_mesh)
	var headm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.3
	headm.mesh = sm
	headm.material_override = _mat
	headm.position.y = 1.0
	headm.scale = Vector3(1, 1.25, 1)   # a head a little too long
	body_mesh.add_child(headm)

	if building and building.sounds.has("Whisper"):
		whisper = AudioStreamPlayer3D.new()
		whisper.bus = "SFX"
		whisper.stream = building.sounds["Whisper"]
		whisper.volume_db = -4.0
		whisper.max_distance = 14.0
		whisper.unit_size = 2.5
		whisper.autoplay = true
		add_child(whisper)
	target = global_position

func provoke(at: Vector3) -> void:
	target = at
	provoked = 8.0

func banish() -> void:
	leaving = true

## Pushed away after it catches you, so the player gets a moment.
func push_away(floor_index: int) -> void:
	global_position = building.far_point(floor_index)
	provoked = 0.0
	target = global_position

func _process(dt: float) -> void:
	if building == null or player == null:
		return
	if leaving:
		_mat.albedo_color.a = move_toward(_mat.albedo_color.a, 0.0, dt)
		if whisper:
			whisper.volume_db -= dt * 12.0
		global_position.y += dt * 0.3
		if whisper == null or whisper.volume_db < -60.0:
			queue_free()
		return

	var pp: Vector3 = player.global_position + Vector3(0, 0.9, 0)
	var lit: bool = player.flashlight_on
	var speed := 0.5
	if provoked > 0.0:
		provoked -= dt
		speed = 1.9
	elif lit:
		target = pp
		speed = 1.6
	else:
		# without light it drifts toward where you last were, and wanders
		wander_t -= dt
		if wander_t <= 0.0:
			wander_t = randf_range(2.0, 5.0)
			target = target.lerp(pp, 0.6) + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		speed = 0.5
	var to := target - global_position
	var flat := Vector3(to.x, 0, to.z)
	var step := flat.limit_length(speed * dt)
	global_position += step
	# changes floor slower than it walks: you can outrun it on the stairs
	global_position.y = move_toward(global_position.y, target.y, dt * 0.55)
	if flat.length() > 0.05:
		look_at(global_position + flat, Vector3.UP)

	var d := global_position.distance_to(pp)
	# the building notices it: lights near it stutter
	_disturb_t -= dt
	if _disturb_t <= 0.0:
		_disturb_t = 0.4
		building.disturb(global_position, 5.0, 0.45)
	# a glimpse: when a light near it is out and you're close enough to see
	var glimpse := 0.0
	if d < 7.0 and building.flickering_near(global_position, 4.5):
		glimpse = 0.85
	if player.ranging and player.range_info.get("ghost", false):
		glimpse = maxf(glimpse, 0.5)
	_seen = move_toward(_seen, glimpse, dt * (12.0 if glimpse > _seen else 3.0))
	_mat.albedo_color.a = _seen
	body_mesh.visible = _seen > 0.01

	var dy := absf(global_position.y - pp.y)
	var reach := 1.3 if lit else 1.0
	if Vector2(to.x, to.z).length() < 99.0 and Vector2(global_position.x - pp.x, global_position.z - pp.z).length() < reach and dy < 1.4:
		if player.can_be_caught():
			player.caught()
			push_away(player.current_floor())
