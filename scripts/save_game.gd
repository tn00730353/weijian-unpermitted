extends Node
## Saving the night's work. On every floor landing a 稽查日誌 (the inspector's logbook) hangs on a
## nail: 互動 on it writes down where you are. The game also writes it by itself each time a wall
## comes down. The title's 「繼續」 builds the same building again (it is always built from the
## same seed), takes down the walls you had already marked, puts back what you had found and
## heard, and stands you where you last wrote in the book. After an ending the save stays, so a
## different ending is one 「繼續」 away instead of the whole night again.

const L := preload("res://scripts/lang.gd")
const PATH := "user://save.json"
const VERSION := 1

var building: Node3D
var player: Node3D
var hud: Node
var dialogue: Node
var books: Array = []           # [StaticBody3D, floor]
var loading := false

static func has_save() -> bool:
	return FileAccess.file_exists(PATH)

static func info() -> Dictionary:
	if not has_save():
		return {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary and int(d.get("ver", 0)) == VERSION else {}

## One logbook per landing, on the stairwell wall nearest the landing.
func build_books() -> void:
	var space: PhysicsDirectSpaceState3D = building.get_world_3d().direct_space_state
	for f in range(0, building.floors + 1):
		var best: Dictionary = {}
		var at := Vector3.ZERO
		# a wall near the landing at eye height first; then farther off, a narrower flat patch,
		# lower or higher on the wall
		var passes := [[1.8, 0.2, 1.35, Vector3.ZERO], [3.2, 0.2, 1.35, Vector3.ZERO], [3.2, 0.1, 1.35, Vector3.ZERO]]
		for o in [Vector3(-0.8, 0, 0), Vector3(0, 0, -0.8), Vector3(0, 0, 0.8), Vector3(0.8, 0, 0), Vector3(-1.6, 0, 0), Vector3(0, 0, -1.6), Vector3(0, 0, 1.6), Vector3(1.6, 0, 0), Vector3(2.4, 0, 0), Vector3(0, 0, -2.4), Vector3(0, 0, 2.4), Vector3(3.2, 0, 0)]:
			passes.append([2.4, 0.2, 1.35, o])         # stepped off the landing (the roof landing is all gates)
		for pass_ in passes:
			if not best.is_empty():
				break
			var reach: float = pass_[0]
			var w: float = pass_[1]
			at = building.landing(f) + Vector3.UP * float(pass_[2]) + (pass_[3] as Vector3)
			for k in 16:
				var dir := Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0))
				var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + dir * reach, 1))
				if h.is_empty() or absf(h.normal.y) > 0.2 or _moves(h.collider):
					continue
				# a solid, flat stretch of wall: rays a hand's width round the spot meet it at the same
				# depth (not a window grille, a door edge or a pipe)
				var side := Vector3.UP.cross(h.normal).normalized()
				var flat := true
				var d0: float = at.distance_to(h.position)
				for off in [side * w, -side * w, Vector3.UP * 0.2, Vector3.DOWN * 0.22]:
					var h2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + off, at + off + dir * reach, 1))
					if h2.is_empty() or h2.collider != h.collider and _moves(h2.collider) or absf((at + off).distance_to(h2.position) - d0) > 0.03:
						flat = false
						break
				if flat and not _reachable(space, h, building.landing(f).y):
					flat = false
				if flat and (best.is_empty() or d0 < at.distance_to(best.position)):
					best = h
		if best.is_empty():
			continue
		books.append([_book(best.position, best.normal, f), f])

## Somewhere to stand in front of it: floor at the landing's height half a metre out, room for a
## body, nothing between the eye and the book.
func _reachable(space: PhysicsDirectSpaceState3D, h: Dictionary, floor_y: float) -> bool:
	var out: Vector3 = h.position + (h.normal as Vector3) * 0.6
	var q := PhysicsRayQueryParameters3D.create(Vector3(out.x, floor_y + 0.5, out.z), Vector3(out.x, floor_y - 0.6, out.z), 1 | 2)
	var fl := space.intersect_ray(q)
	if fl.is_empty() or (fl.normal as Vector3).y < 0.7:
		return false
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.6
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.transform = Transform3D(Basis(), (fl.position as Vector3) + Vector3.UP * 0.9)
	sq.collision_mask = 1 | 2
	if not space.intersect_shape(sq, 1).is_empty():
		return false
	var eye: Vector3 = (fl.position as Vector3) + Vector3.UP * 1.6
	var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, (h.position as Vector3) + (h.normal as Vector3) * 0.02, 1 | 2))
	return r.is_empty()

## A door, a gate or anything that swings: a book nailed to it would hang in the air once it opened
## and stand in the doorway.
func _moves(o: Object) -> bool:
	var n := o as Node
	while n and n != building:
		if n.has_meta("door") or n.name.begins_with("Cavity") or n is RigidBody3D or n is AnimatableBody3D:
			return true
		n = n.get_parent()
	return false

func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _book(p: Vector3, n: Vector3, f: int) -> StaticBody3D:
	var root := Node3D.new()
	building.add_child(root)
	root.global_position = p + n * 0.006
	root.global_basis = Basis.looking_at(-n, Vector3.UP)
	# a hardboard clipboard on a nail, a steel clip, a ruled form, a pen on a string
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.33, 0.008)
	board.mesh = bm
	board.material_override = _mat(Color(0.42, 0.3, 0.18), 0.8)
	root.add_child(board)
	var sheet := MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(0.2, 0.27)
	sheet.mesh = sq
	var sm := _mat(Color(0.86, 0.85, 0.8), 0.95)
	sheet.material_override = sm
	sheet.position = Vector3(0, -0.02, 0.0045)
	root.add_child(sheet)
	var clip := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.09, 0.035, 0.016)
	clip.mesh = cb
	clip.material_override = _mat(Color(0.7, 0.7, 0.72), 0.3)
	(clip.material_override as StandardMaterial3D).metallic = 0.9
	clip.position = Vector3(0, 0.14, 0.008)
	root.add_child(clip)
	var title := Label3D.new()
	title.text = "稽查日誌"     # zh only
	title.font_size = 48
	title.pixel_size = 0.0011
	title.modulate = Color(0.12, 0.14, 0.3)
	title.outline_size = 0
	title.position = Vector3(0, 0.08, 0.0055)
	root.add_child(title)
	var lines := Label3D.new()
	lines.text = "%s\n日期＿＿　時間＿＿\n樓層＿＿　簽名＿＿" % ("一樓" if f == 0 else ("頂樓" if f >= building.floors else "%d 樓" % (f + 1)))     # zh only
	lines.font_size = 32
	lines.pixel_size = 0.0007
	lines.modulate = Color(0.2, 0.2, 0.25)
	lines.outline_size = 0
	lines.position = Vector3(0, -0.04, 0.0055)
	root.add_child(lines)
	var pen := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.004; pm.bottom_radius = 0.004; pm.height = 0.13
	pen.mesh = pm
	pen.material_override = _mat(Color(0.1, 0.2, 0.6), 0.4)
	pen.position = Vector3(0.135, -0.1, 0.01)
	pen.rotation.z = 0.12
	root.add_child(pen)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("save", f)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.34, 0.42, 0.08)
	cs.shape = bs
	body.add_child(cs)
	root.add_child(body)
	return body

## 互動 on a logbook.
func use_book(body: Node) -> String:
	if building.eggs and building.eggs.ending != "":
		return ""
	save()
	building.play_at("Click", (body as Node3D).global_position, -10.0, 0.8)
	return "你在稽查日誌上簽了名，寫下時間。\n（已存檔。標題畫面點「繼續」就會從這裡開始。）"

func save() -> void:
	if loading or building == null or player == null:
		return
	if building.eggs and building.eggs.ending != "":
		return
	var cleared: Array = []
	for i in building.anomalies.size():
		if building.anomalies[i].cleared:
			cleared.append(i)
	var e = building.eggs
	var sc = building.scares
	var p: Vector3 = player.global_position
	var d := {
		"ver": VERSION,
		"time": Time.get_datetime_string_from_system(false, true),
		"floor": player.current_floor(),
		"pos": [p.x, p.y, p.z],
		"yaw": player.yaw,
		"cleared": cleared,
		"flags": e.flags.duplicate() if e else {},
		"cursed": e.cursed if e else false,
		"true_route": e.true_route if e else false,
		"visited_4f": e._visited_4f if e else false,
		"scares_done": sc.done.duplicate() if sc else {},
		"unease": sc.unease if sc else 0.0,
		"read": building.papers.read.duplicate(),
		"played": dialogue.played.duplicate() if dialogue else {},
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

## Bring the night back to where it was written down; true if there was a save to load.
func restore() -> bool:
	var d := info()
	if d.is_empty():
		return false
	loading = true
	for i in d.get("cleared", []):
		building.restore_cleared(int(i))
	var e = building.eggs
	if e:
		for k in d.get("flags", {}):
			if e.flags.has(k):
				e.flags[k] = bool(d.flags[k])
		e.cursed = bool(d.get("cursed", false))
		e.true_route = bool(d.get("true_route", false))
		e._visited_4f = bool(d.get("visited_4f", false))
	var sc = building.scares
	if sc:
		for k in d.get("scares_done", {}):
			sc.done[k] = d.scares_done[k]
		sc.unease = float(d.get("unease", 0.0))
		if building.cleared_count >= 1 and sc.has_method("wake"):
			sc.wake()
	for k in d.get("read", {}):
		building.papers.read[k] = true
	if dialogue:
		for k in d.get("played", {}):
			dialogue.played[k] = true
		dialogue._cleared_seen = building.cleared_count
	var pos: Array = d.get("pos", [])
	if pos.size() == 3:
		var t := Transform3D(Basis(Vector3.UP, float(d.get("yaw", 0.0))), Vector3(pos[0], pos[1], pos[2]))
		player.place(t)
	loading = false
	return true
