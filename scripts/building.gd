extends Node3D
## 違建 Unpermitted — a 1970s Kaohsiung walk-up (四樓公寓) built entirely in code.
##
## Layout is written in centimetres in a "plan" frame: X = depth from the street facade,
## Y = across the building (stairwell in the middle), Z = up. G() turns that into Godot space.
## Unit B is +Y, unit A is -Y. "off" is the distance from the stairwell wall into a unit.

const L := preload("res://scripts/lang.gd")
signal message(text: String, seconds: float)
signal ending_started
signal story(event_name: String)   # for the spoken lines (scripts/dialogue.gd)
signal did(what: String)            # small things you do, which 主任 may have something to say about

const FH := 310.0          # floor height
const UW := 450.0          # unit width
const DEPTH := 1800.0      # building depth
const SH := 150.0          # half width of the stairwell
const L_WORLD := 1
const L_WALL := 2          # what the rangefinder reads
const L_RESIDENT := 4

@export var floors := 4
@export var seed_value := 1977
@export var neighbourhood := true

var lib: MatLib
var world: MeshBuilder
var rng := RandomNumberGenerator.new()
var mobile := false

var plan: Array = []        # [floor, Vector2 a, Vector2 b] in Godot XZ metres
var plan_sills: Array = []     # the same, for the walls under windows: measured, drawn as windows
var anomalies: Array = []
var doors: Array = []
var flickers: Array = []
var growth: Array = []      # Node3D per rooftop module, revealed one per cleared anomaly
var growth_shown := 0
var cleared_count := 0
var finished := false
var dawn := 0.0
var resident: Node3D = null
var player: Node3D = null
var sounds := {}
var scares: Node = null
var saver: Node = null             # the 稽查日誌 save points (save_game.gd)
var things: Node = null            # every other thing in the flats answers 互動 (things.gd)
var eggs: Node = null              # easter eggs, memory fragments and the five endings (eggs.gd)
var shrines: Array = []            # {host, burner, right, fwd, idx}: burner in host space
var growth_rects: Array = []       # [x0, x1, o0, o1, side] per rooftop module
var dawn_hold := false
var dawn_rate := 1.0 / 14.0
var debris: Array = []
var _shadow_budget := 18
## On phones the room lights near you get their shadows as you walk (the two nearest), so a lamp
## lights its own room and not the one through the wall. Settings can switch it off (safe mode
## after a crash, or shadows off), and it changes a light's shadow only when the pick really moves.
var near_shadows := 2          # 極致 on a phone: 3
var near_shadows_on := true
var _ultra := false
var _near_shadow: Array = []
var _near_t := 0.0
## The phone and web renderers light each mesh with at most 8 omni lights and drop the rest, so a
## room could stay dark under its own lamp while lights two floors away took the slots. Only the 8
## that matter most to where you stand stay switched on (dark ones count as nothing).
const LIGHT_BUDGET := 7       # (the eighth is the torch's own light coming back off the wall, player.gd)
var _lights: Array = []
var _lights_hooked := false
var _budget_t := 0.0
var light_budget_on := true    # tests compare with it off
var _spray_tex: Texture2D = null
var mahjong_at := Vector3.INF     # where the tiles are heard (3F); the dialogue fires once when you get close
var _mahjong_said := false
var tv_at := Vector3.INF
var dressers: Array = []   # the looking glass of every dressing table, plan cm: {x, o, s, z, w, h}
var papers: Node3D         # the newspapers, posters and forms you can read (papers.gd)
var stand_fans: Array = []       # stand_fan.gd, one in every living room
var dead_phone := Vector3.INF      # the telephone on 4F whose line was cut
var radio: Node3D          # what the radio-cassette recorders play (radio.gd)
var tvs: Array = []        # every flat's CRT screen, plan cm: {f, s, x, o, z, w, h}
var _tv_said := false
var _amb_t := 14.0

# ------------------------------------------------------------------------------------------
# helpers
# ------------------------------------------------------------------------------------------

static func G(x: float, y: float, z: float) -> Vector3:
	return Vector3(y, z, -x) * 0.01

static func yaw_dir(yaw_deg: float) -> Vector3:
	var r := deg_to_rad(yaw_deg)
	return Vector3(sin(r), 0.0, -cos(r))

func UY(side: int, off: float) -> float:
	return side * (SH + off)

func bx(key: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, layer: int = L_WORLD, b: MeshBuilder = null) -> void:
	var a := G(x0, y0, z0)
	var c := G(x1, y1, z1)
	(b if b else world).box(key, a.min(c), a.max(c), layer)
	# big solid pieces of the building hide what is behind them (_build_occluders). Only what
	# never moves: a wall that can come down is built with a builder of its own.
	if b == null and layer != 0 and (key.begins_with("Plaster") or key == "Concrete"):
		var lo := a.min(c); var hi := a.max(c); var sz := hi - lo
		var thin := minf(sz.x, minf(sz.y, sz.z))
		if thin >= 0.018 and sz.x * sz.y * sz.z / thin > 0.9:
			_occ.append(AABB(lo, sz))

var _occ: Array[AABB] = []

## Room by room the walls and slabs hide most of the building: with them given to the engine as
## occluders, what stands behind them is not drawn at all (the picture is the same).
func _build_occluders() -> void:
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for bb in _occ:
		var g := bb.grow(-0.004)
		var n := v.size()
		for i in 8:
			v.append(g.get_endpoint(i))
		for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
			ix.append_array([n + q[0], n + q[1], n + q[2], n + q[0], n + q[2], n + q[3]])
	var oc := ArrayOccluder3D.new()
	oc.set_arrays(v, ix)
	var oi := OccluderInstance3D.new()
	oi.name = "Occluder"
	oi.occluder = oc
	add_child(oi)
	print("違建: %d walls and slabs as occluders" % _occ.size())
	_occ.clear()

func ubx(key: String, side: int, x0: float, x1: float, o0: float, o1: float, z0: float, z1: float, layer: int = L_WORLD, b: MeshBuilder = null) -> void:
	bx(key, x0, x1, UY(side, o0), UY(side, o1), z0, z1, layer, b)

func qd(key: String, x: float, y: float, z: float, w: float, h: float, yaw: float, b: MeshBuilder = null) -> void:
	(b if b else world).quad(key, G(x, y, z), w * 0.01, h * 0.01, yaw_dir(yaw))

func cy(key: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, r: float, layer: int = 0, b: MeshBuilder = null, segs: int = 12) -> void:
	(b if b else world).cyl(key, G(x0, y0, z0), G(x1, y1, z1), r * 0.01, segs, layer)

func sp(key: String, x: float, y: float, z: float, r: float, b: MeshBuilder = null) -> void:
	(b if b else world).sphere(key, G(x, y, z), r * 0.01)

## Plan-space quad with planar UVs; out is a plan-space hint for the side the face shows.
func pface(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, bld: MeshBuilder = null) -> void:
	var A := G(a.x, a.y, a.z); var B := G(b.x, b.y, b.z); var C := G(c.x, c.y, c.z); var D := G(d.x, d.y, d.z)
	var n := (B - A).cross(C - A).normalized()
	var o := G(out.x, out.y, out.z)
	if n.dot(o) < 0.0:
		n = -n
	var k := 1.0 / lib.tile(key)
	var an := n.abs()
	var uvf := func(p: Vector3) -> Vector2:
		if an.y >= an.x and an.y >= an.z:
			return Vector2(p.x, p.z) * k
		elif an.x >= an.z:
			return Vector2(-p.z, -p.y) * k
		return Vector2(p.x, -p.y) * k
	var t := (B - A).normalized()
	(bld if bld else world).face(key, A, B, C, D, n, t, uvf.call(A), uvf.call(B), uvf.call(C), uvf.call(D))

## Sloped prism across y0..y1: bottom edge runs zb0 -> zb1 and top edge zt0 -> zt1 as x goes x0 -> x1.
func slope_prism(key: String, x0: float, x1: float, y0: float, y1: float, zb0: float, zb1: float, zt0: float, zt1: float, bld: MeshBuilder = null) -> void:
	var b00 := Vector3(x0, y0, zb0); var b01 := Vector3(x0, y1, zb0)
	var b10 := Vector3(x1, y0, zb1); var b11 := Vector3(x1, y1, zb1)
	var t00 := Vector3(x0, y0, zt0); var t01 := Vector3(x0, y1, zt0)
	var t10 := Vector3(x1, y0, zt1); var t11 := Vector3(x1, y1, zt1)
	pface(key, b00, b10, b11, b01, Vector3(0, 0, -1), bld)               # underside
	pface(key, t00, t10, t11, t01, Vector3(0, 0, 1), bld)                # top
	pface(key, b00, b10, t10, t00, Vector3(0, -1, 0), bld)               # side y0
	pface(key, b01, b11, t11, t01, Vector3(0, 1, 0), bld)                # side y1
	pface(key, b00, b01, t01, t00, Vector3(-signf(x1 - x0), 0, 0), bld)  # end x0
	pface(key, b10, b11, t11, t10, Vector3(signf(x1 - x0), 0, 0), bld)   # end x1

## Box with rounded vertical and top edges (cushions, mattresses, old TVs). Sizes in cm, plan space.
func rbox(key: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, r: float, layer: int = 0, bld: MeshBuilder = null) -> void:
	var lx := minf(x0, x1); var hx := maxf(x0, x1)
	var ly := minf(y0, y1); var hy := maxf(y0, y1)
	r = minf(r, minf((hx - lx) * 0.5, minf((hy - ly) * 0.5, (z1 - z0) * 0.5)))
	var zt := z1 - r
	bx(key, lx + r, hx - r, ly, hy, z0, zt, layer, bld)
	bx(key, lx, hx, ly + r, hy - r, z0, zt, 0, bld)
	bx(key, lx + r, hx - r, ly + r, hy - r, zt, z1, 0, bld)
	for cx in [lx + r, hx - r]:
		for cyy in [ly + r, hy - r]:
			cy(key, cx, cyy, z0, cx, cyy, zt, r, 0, bld, 8)
			sp(key, cx, cyy, zt, r, bld)
	for cyy in [ly + r, hy - r]:
		cy(key, lx + r, cyy, zt, hx - r, cyy, zt, r, 0, bld, 8)
	for cx in [lx + r, hx - r]:
		cy(key, cx, ly + r, zt, cx, hy - r, zt, r, 0, bld, 8)

func urbox(key: String, side: int, x0: float, x1: float, o0: float, o1: float, z0: float, z1: float, r: float, layer: int = 0) -> void:
	rbox(key, x0, x1, UY(side, o0), UY(side, o1), z0, z1, r, layer)

## A Poly Haven model (fetched at build time into res://hd/), fitted into a plan box in cm.
## face is the plan direction (x = depth, y = across) its front looks to. Returns false when
## this build has no such model, so the caller can build its own furniture instead.
var props_placed := 0
var placed_props: Array = []    # {name, bb} for every imported prop (tests/layout_test.gd checks them)
func prop(name: String, x0: float, x1: float, y0: float, y1: float, z0: float, face: Vector2,
		h: float = 0.0, collide: bool = true, grow: float = 1.15) -> Node3D:
	var ps := lib.hd_scene(name)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	var d := Vector3(face.y, 0.0, -face.x)
	inst.rotation = Vector3(0.0, atan2(d.x, d.z), 0.0)
	var bb := _scene_aabb(inst, inst.transform)
	if bb.size.x < 0.001 or bb.size.y < 0.001 or bb.size.z < 0.001:
		inst.free()
		return null
	var tx := absf(y1 - y0) * 0.01
	var tz := absf(x1 - x0) * 0.01
	var sc := minf(tx / bb.size.x, tz / bb.size.z)
	if h > 0.0:
		sc = minf(sc, h * 0.01 / bb.size.y)
	# a model far bigger than its spot (some are authored in cm) is shrunk all the way to fit
	if sc < 0.25:
		print("違建: %s is oversized, shrunk to %.3f" % [name, sc])
	sc = clampf(sc, 0.002, grow)
	inst.scale = Vector3.ONE * sc
	bb = _scene_aabb(inst, inst.transform)
	var c := (G(x0, y0, z0) + G(x1, y1, z0)) * 0.5
	inst.position += Vector3(c.x - bb.get_center().x, z0 * 0.01 - bb.position.y, c.z - bb.get_center().z)
	add_child(inst)
	bb.position += Vector3(c.x - bb.get_center().x, z0 * 0.01 - bb.position.y, c.z - bb.get_center().z)
	if collide and bb.size.y > 0.25:
		world.col_box(L_WORLD, bb.position + Vector3(0.02, 0.0, 0.02), bb.end - Vector3(0.02, 0.0, 0.02))
	inst.set_meta("top", bb.end.y * 100.0)
	placed_props.append({"name": name, "bb": bb, "node": inst})
	if things:
		things.add(name, bb, inst)
	var small := bb.size.length() < 0.8
	for mi in inst.find_children("*", "GeometryInstance3D", true, false):
		var g := mi as GeometryInstance3D
		g.visibility_range_end = (14.0 if small else 30.0) if mobile else (40.0 if small else 0.0)
		if mobile and small:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props_placed += 1
	return inst

## Move a placed prop up or down so its top meets top_cm (plan cm): ceiling fans, lamps.
func hang(inst: Node3D, top_cm: float) -> void:
	if inst == null:
		return
	for e in placed_props:
		if e.node == inst:
			var dy: float = top_cm * 0.01 - (e.bb as AABB).end.y
			inst.position.y += dy
			var bb: AABB = e.bb
			bb.position.y += dy
			e.bb = bb
			inst.set_meta("top", bb.end.y * 100.0)
			return

## Give a low prop (placed without collision) a solid box, for something stacked on top of it.
func _solid(inst: Node3D) -> void:
	for e in placed_props:
		if e.node == inst:
			var bb: AABB = e.bb
			world.col_box(L_WORLD, bb.position + Vector3(0.02, 0.0, 0.02), bb.end - Vector3(0.02, 0.0, 0.02))
			return

## Something built here in code (not a model) that 互動 still answers: two plan-space corners.
func _thing(kind: String, a: Vector3, b: Vector3) -> void:
	if things:
		things.add(kind, AABB(a.min(b), (a - b).abs()))

const Small := preload("res://scripts/small_things.gd")
const Chun := preload("res://scripts/chunlian.gd")

## Where a thing standing at plan (x, o) on side s goes, its front toward (fx, fo).
func _spot(s: int, x: float, o: float, z: float, fx: float, fo: float) -> Transform3D:
	var d := Vector3(fo * s, 0.0, -fx)
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), G(x, UY(s, o), z))

## Draws one of small_things.gd into the level itself (no node of its own: it never moves).
func _put(s: int, x: float, o: float, z: float, fx: float, fo: float, fn: Callable) -> void:
	world.place(_spot(s, x, o, z, fx, fo))
	fn.call(world)
	world.place(Transform3D.IDENTITY)

## One of small_things.gd as a thing of its own that 互動 can pick up; kind is its name in things.gd.
func _built(kind: String, s: int, x: float, o: float, z: float, fx: float, fo: float, fn: Callable) -> Node3D:
	var n := Node3D.new()
	n.name = kind
	var b := MeshBuilder.new(lib)
	b.whole = true
	fn.call(b)
	for body in b.finalize(n):
		(body as Node).free()
	n.transform = _spot(s, x, o, z, fx, fo)
	add_child(n)
	var bb := _scene_aabb(n, n.transform)
	n.set_meta("top", bb.end.y * 100.0)
	placed_props.append({"name": kind, "bb": bb, "node": n})
	if things:
		things.add(kind, bb, n)
	for mi in n.get_children():
		var g := mi as GeometryInstance3D
		g.visibility_range_end = 14.0 if mobile else 40.0
		if mobile:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

## Where to set something down on a placed prop: its top, or fallback when it wasn't placed.
func top_of(inst: Node3D, fallback: float) -> float:
	return float(inst.get_meta("top")) if inst != null and inst.has_meta("top") else fallback

func uprop(name: String, s: int, x0: float, x1: float, o0: float, o1: float, z0: float, face_x: float, face_o: float,
		h: float = 0.0, collide: bool = true, grow: float = 1.15) -> Node3D:
	return prop(name, x0, x1, UY(s, o0), UY(s, o1), z0, Vector2(face_x, face_o * s), h, collide, grow)

## A piece of furniture built in code whose drawers and doors really open (furniture.gd
## case_scene), fitted into a plan box like a fetched model; kind is what 互動 calls it (things.gd).
const Furniture := preload("res://scripts/furniture.gd")
func case_prop(kind: String, o: Dictionary, s: int, x0: float, x1: float, o0: float, o1: float, z0: float,
		face_x: float, face_o: float) -> Node3D:
	var key := "%s@%d" % [kind, hash(o)]
	if not lib.has_scene(key):
		lib.add_scene(key, Furniture.case_scene(lib, o))
	var inst := uprop(key, s, x0, x1, o0, o1, z0, face_x, face_o, float(o.h) * 100.0 + 0.5, true, 1.0)
	if inst and things:
		things.add(kind, _placed_bb(inst), inst)
	return inst

## What each family kept in the chest of drawers in the back bedroom, top drawer first.
func _chest_spec(hh: int) -> Dictionary:
	var o := {"name": "Chest", "w": 1.02, "h": 0.8, "d": 0.33, "base": 0.09,
		"rows": [[1.0, ["drawer"]], [1.0, ["drawer"]], [1.0, ["drawer"]], [0.75, ["drawer", "drawer"]]]}
	match hh:
		HH_ELDERLY:
			o.merge({"wood": "RedWood", "trim": "WoodDark", "legs": true, "base": 0.12,
				"fill": ["tooth", "linen", "bills", "key", "buttons"],
				"says": [["最上層放著一把鑰匙，綁著紅線，不知道開哪一扇門。"], ["一抽屜的鈕扣，大大小小，按顏色排好了。"],
					["抽屜裡是一疊繳費單，台電、自來水，都蓋了「催繳」。"], ["阿公的汗衫摺得四四方方，每一件的領口都補過。"],
					["最下層的抽屜卡住了。用力一拉，紅紙包裡滾出一顆乳牙。"]]})
		HH_FAMILY:
			o.merge({"wood": "Wood", "trim": "WoodDark", "knob": "Chrome",
				"fill": ["linen", "linen", "bills", "medicine", "crayons"],
				"says": [["一罐綠油精，還有一張小兒科的藥單，病人的名字被塗掉了。"], ["一盒用剩的蠟筆。黑色的那支用得最短。"],
					["繳費單底下壓著一張成績單，國語一百分，家長簽章的地方空著。"], ["小孩的衣服摺得很小，最上面那件的胸口繡著學號。"],
					["最下層全是摺好的尿布，一片一片疊得很整齊。這戶已經很久沒有嬰兒了。"]]})
		HH_PIECEWORK:
			o.merge({"wood": "WoodDark", "trim": "Wood", "legs": true,
				"fill": ["tooth", "key", "linen", "bills", "buttons"],
				"says": [["一抽屜的鈕扣，按顏色排好了。代工剩下的，捨不得丟。"], ["工錢單一張一張疊好，最後一張沒有簽名。"],
					["車好的布片，一片一片疊整齊，還沒交貨。"], ["抽屜裡一把鑰匙綁著紅線，不知道開哪一扇門。"],
					["抽屜卡住了。用力一拉，裡面滾出一顆乳牙。"]]})
		_:
			o.merge({"wood": "RedWood", "trim": "Wood", "knob": "Iron",
				"fill": ["tooth", "linen", "calendars", "bills", "joss"],
				"says": [["一包一包的冥紙，用橡皮筋綁好，好像還要用。"], ["收據、發票、繳費單，連民國五十幾年的都留著。"],
					["舊月曆疊得整整齊齊，每一本的十二月都被撕掉了。"], ["毛衣塞得滿滿的，樟腦丸的味道嗆得眼睛發酸。"],
					["抽屜卡住了。用力一拉，裡面滾出一顆乳牙。"]]})
	return o

## The bedside cabinet by the head of the bed: a drawer over a cupboard.
func _nightstand_spec(hh: int) -> Dictionary:
	var o := {"name": "Nightstand", "w": 0.44, "h": 0.56, "d": 0.4, "base": 0.07,
		"rows": [[1.4, ["door_l"]], [0.6, ["drawer"]]]}
	match hh:
		HH_ELDERLY:
			o.merge({"wood": "RedWood", "trim": "WoodDark", "legs": true, "fill": ["almanac", "glasses"],
				"says": [["床頭櫃的抽屜裡放著一副老花眼鏡，鏡片上有指紋。"], ["一本農民曆，翻開的那一頁寫著「忌：動土、修造」。"]]})
		HH_MAHJONG:
			o.merge({"wood": "Wood", "trim": "RedWood", "fill": ["almanac", "medicine"],
				"says": [["抽屜裡有一罐綠油精，還有一張摺好的藥單，上面寫著「失眠」。"], ["櫃子裡是一本農民曆，每個月的初一、十五都用紅筆圈起來。"]]})
		HH_PIECEWORK:
			o.merge({"wood": "WoodDark", "trim": "Wood", "legs": true, "fill": ["bills", "medicine"],
				"says": [["抽屜裡有一罐綠油精和一張藥單。車衣服車到眼睛都壞了。"], ["櫃子裡是一疊工錢單，用橡皮筋綁好，一張都沒丟。"]]})
		_:
			o.merge({"wood": "RedWood", "trim": "Wood", "knob": "Iron", "fill": ["joss", "key"],
				"says": [["抽屜裡是一串鑰匙，沒有一把開得了這間的門。"], ["床頭櫃裡塞滿了冥紙，最下面那包的封條上，寫著今天的日期。"]]})
	return o

## The cabinet under the television: two doors, two drawers over them. Each flat kept its own.
func _tv_cabinet_spec(hh: int) -> Dictionary:
	var woods := ["RedWood", "Wood", "RedWood", "WoodDark", "Wood", "RedWood"]
	var knobs := ["Brass", "Chrome", "Brass", "Brass", "Iron", "Iron"]
	var fills := [["tapes", "warranty", "medicine"], ["tapes", "crayons", "warranty"], ["tapes", "tools", "bills"],
		["calendars", "warranty", "buttons"], ["tapes", "homework", "tools"], ["joss", "bills", "warranty"]]
	var says := [
		[["一疊黃色的保證書，電扇、電鍋、黑白電視。"], ["抽屜裡是阿嬤的藥，一包一包寫著「早」「晚」。"], ["電視櫃裡是錄音帶，標籤寫著「鄧麗君」，有一卷什麼都沒寫。"]],
		[["抽屜裡是一盒蠟筆，還有一張畫：一家四口，旁邊多畫了一個沒有臉的人。"], ["一疊保證書，電視那張寫著：保固一年，民國六十六年。"], ["電視櫃裡是兒歌的錄音帶，有一卷的標籤上只寫著「不要聽」。"]],
		[["抽屜裡有一支螺絲起子，專門拿來轉電視那顆少掉的旋鈕。"], ["一疊繳費單，背面記著麻將的帳，誰欠誰多少。"], ["電視櫃裡是錄音帶，都是牌桌上放的台語歌。"]],
		[["抽屜裡全是鈕扣和線頭，大小分好了。"], ["一疊黃色的保證書，最下面那張是一台縫紉機。"], ["電視櫃裡是舊月曆，每一本的十二月都被撕掉了。"]],
		[["抽屜裡是一本借來的講義，還書的日期是三年前。"], ["一支螺絲起子和一捲電線。房東說電視壞了不要找他。"], ["電視櫃裡是錄音帶，英文歌，標籤上寫著「聯考加油」。"]],
		[["抽屜裡是一疊收據，日期一張比一張早，最上面那張是明天的。"], ["一疊保證書，有一台電視的保證書，這戶有三台電視。"], ["電視櫃裡塞滿了冥紙，一包一包用橡皮筋綁好。"]],
	]
	var k := clampi(hh, 0, 5)
	return {"name": "TVCabinet", "w": 1.4, "h": 0.66, "d": 0.42, "base": 0.1, "legs": true,
		"wood": woods[k], "trim": "WoodDark" if woods[k] != "WoodDark" else "Wood", "knob": knobs[k],
		"rows": [[1.0, ["doors"]], [0.42, ["drawer", "drawer"]]], "fill": fills[k], "says": says[k]}

func _scene_aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	if n is VisualInstance3D:
		out = xf * (n as VisualInstance3D).get_aabb()
		first = false
	for ch in n.get_children():
		if ch is Node3D:
			var b := _scene_aabb(ch, xf * (ch as Node3D).transform)
			if b.size != Vector3.ZERO:
				out = b if first else out.merge(b)
				first = false
	return out

## Projected grime: a Decal stuck to a surface. pos and out are plan-space (cm); w/h in cm.
var _decals := 0
func decal(tex_name: String, x: float, y: float, z: float, out: Vector3, w: float, h: float, alpha: float = 1.0, always: bool = false) -> void:
	if mobile and _decals >= 40 and not always:
		return
	var t := lib.decal_tex(tex_name)
	if t == null:
		return
	var d := Decal.new()
	d.texture_albedo = t
	d.albedo_mix = 1.0
	d.modulate = Color(1, 1, 1, alpha)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.cull_mask = 1
	var n := G(out.x, out.y, out.z).normalized()
	var down := Vector3.DOWN if absf(n.y) < 0.9 else Vector3(0, 0, 1)
	down = (down - n * down.dot(n)).normalized()
	var xa := n.cross(down).normalized()
	d.transform = Transform3D(Basis(xa, n, down), G(x, y, z))
	d.size = Vector3(w * 0.01, 0.3, h * 0.01)
	d.distance_fade_enabled = true
	d.distance_fade_begin = 14.0
	d.distance_fade_length = 4.0
	add_child(d)
	_decals += 1

## A pair of 藍白拖 (or plastic slippers, or rubber boots) left by a door: real footbed outlines,
## a sole and a footbed layer, a strap arched over the instep. Its own RNG, so the level's
## layout draws stay the same.
func slippers(x: float, y: float, z: float, yaw: float) -> void:
	_thing("slippers", G(x - 20, y - 20, z), G(x + 20, y + 20, z + 8))
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3(x, y, z))
	var style := r.randi() % 4
	# 藍白拖 most of all; a red-and-white pair, a navy pair with a blue footbed
	var sole: String = ["PlasticBlue", "PlasticRed", "Black", "PlasticBlue"][style]
	var bed: String = ["White", "White", "PlasticBlue", "White"][style]
	var strap: String = ["PlasticBlue", "PlasticRed", "Black", "PlasticBlue"][style]
	var base := yaw + r.randf_range(-0.35, 0.35)
	for k in [-1.0, 1.0]:
		var a := base + r.randf_range(-0.25, 0.25)
		var c: Vector2 = Vector2(x, y) + Vector2(-sin(base), cos(base)) * k * 7.5 + Vector2(cos(base), sin(base)) * r.randf_range(-3, 3)
		if r.randf() < 0.12:
			a += PI * r.randf_range(0.6, 1.0)   # one kicked round
		_slipper(c, a, z, k, sole, bed, strap)

func _slipper(c: Vector2, a: float, z: float, side: float, sole: String, bed: String, strap: String) -> void:
	var L := 25.5
	var fw := Vector2(cos(a), sin(a))
	var rt := Vector2(-sin(a), cos(a))
	# outline: half widths along the foot (heel .. toe), the big toe side a little fuller
	var N := 14
	var outer: Array = []
	var inner: Array = []
	for i in N + 1:
		var t := float(i) / N
		var w := 4.1 + 0.9 * smoothstep(0.35, 0.72, t) - 0.5 * smoothstep(0.15, 0.4, t) * (1.0 - smoothstep(0.4, 0.7, t))
		var cap := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (t - 0.8) / 0.2), 2.0)))
		var heel := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (0.12 - t) / 0.12), 2.0)))
		var hw := w * minf(cap, heel)
		var along := (t - 0.5) * L
		outer.append(c + fw * along + rt * side * hw * 1.06)
		inner.append(c + fw * along - rt * side * hw * 0.94)
	var ring: Array = []
	for i in N + 1:
		ring.append(outer[i])
	for i in range(N, -1, -1):
		ring.append(inner[i])
	_extrude(sole, ring, c, z, z + 1.1)
	_extrude(bed, ring, c, z + 1.1, z + 1.7)
	# the strap: a band over the instep, front edge at 62 %, back edge at 40 %
	var segs := 8
	for e in 2:
		var t0 := 0.4 if e == 0 else 0.5
		var t1 := 0.5 if e == 0 else 0.66
		for j in segs:
			var u0 := float(j) / segs
			var u1 := float(j + 1) / segs
			var pts: Array = []
			for q in [[t0, u0], [t0, u1], [t1, u1], [t1, u0]]:
				var tt: float = q[0]; var uu: float = q[1]
				var ii := clampi(roundi(tt * N), 0, N)
				var pa: Vector2 = outer[ii]; var pb: Vector2 = inner[ii]
				var p2: Vector2 = pa.lerp(pb, uu)
				var hz := z + 1.7 + 4.2 * sin(PI * uu)
				pts.append(G(p2.x, p2.y, hz))
			var nrm: Vector3 = ((pts[1] - pts[0]).cross(pts[3] - pts[0])).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			var tg: Vector3 = (pts[1] - pts[0]).normalized()
			world.face(strap, pts[0], pts[1], pts[2], pts[3], nrm, tg, Vector2(u0, t0), Vector2(u1, t0), Vector2(u1, t1), Vector2(u0, t1))
			world.face(strap, pts[0], pts[1], pts[2], pts[3], -nrm, tg, Vector2(u0, t0), Vector2(u1, t0), Vector2(u1, t1), Vector2(u0, t1))

## A plan-space outline (Vector2 cm, in order round the shape) pulled up from z0 to z1: top and sides.
func _extrude(key: String, ring: Array, c: Vector2, z0: float, z1: float) -> void:
	var n := ring.size()
	var top := G(c.x, c.y, z1)
	for i in n:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[(i + 1) % n]
		if p.distance_to(q) < 0.01:
			continue
		var a0 := G(p.x, p.y, z0); var b0 := G(q.x, q.y, z0)
		var a1 := G(p.x, p.y, z1); var b1 := G(q.x, q.y, z1)
		var mid := (p + q) * 0.5 - c
		var out := G(mid.x, mid.y, 0.0).normalized()
		world.face(key, a0, b0, b1, a1, out, (b0 - a0).normalized(), Vector2(0, 0), Vector2(0.05, 0), Vector2(0.05, 0.02), Vector2(0, 0.02))
		world.tri(key, top, a1, b1, Vector3.UP, (b1 - a1).normalized(), Vector2(c.x, c.y) * 0.02, p * 0.02, q * 0.02)

## Potted plant in a cut-down plastic bucket, the stairwell kind.
func pot_plant(x: float, y: float, z: float) -> void:
	_thing("plant", G(x - 18, y - 18, z), G(x + 18, y + 18, z + 80))
	# a tapered plastic pot with a rim, soil, and a 虎尾蘭 (snake plant): stiff flat blades,
	# the plant every stairwell in Taiwan has
	var pk: String = ["PlasticRed", "PlasticBlue", "White"][rng.randi() % 3]
	world.lathe(pk, G(x, y, z), Vector3.UP, [[0.0, 0.0], [0.1, 0.0], [0.13, 0.24], [0.145, 0.25], [0.145, 0.28], [0.128, 0.28], [0.118, 0.26], [0.0, 0.26]], 18)
	world.col_box(L_WORLD, G(x, y, z) - Vector3(0.14, 0, 0.14), G(x, y, z) + Vector3(0.14, 0.28, 0.14))
	cy("Black", x, y, z + 25.5, x, y, z + 26.2, 11.8, 0, null, 16)
	var n := 7 + rng.randi() % 4
	for k in n:
		var a := k * TAU / n + rng.randf_range(-0.3, 0.3)
		var rr := rng.randf_range(1.5, 7.0)
		var base := G(x + cos(a) * rr, y + sin(a) * rr, z + 26)
		var out := Vector3(G(cos(a), sin(a), 0) - G(0, 0, 0)).normalized()
		var lean := rng.randf_range(0.05, 0.3)
		_blade(base, (Vector3.UP + out * lean).normalized(), out.cross(Vector3.UP).normalized().rotated(Vector3.UP, rng.randf_range(-0.6, 0.6)), rng.randf_range(0.32, 0.58), rng.randf_range(0.04, 0.06))

## One flat, tapering blade of leaf, curving outward a little as it rises (both faces).
func _blade(base: Vector3, up: Vector3, side: Vector3, length: float, width: float) -> void:
	var pts: Array = []
	var segs := 4
	for i in segs + 1:
		var t := float(i) / segs
		var bend := up.lerp((up + (up.cross(side)).normalized() * 0.25).normalized(), t)
		var c: Vector3 = base + bend * length * t
		var w := width * (0.55 + 0.6 * sin(minf(t * 1.3, 1.0) * PI * 0.5)) * (1.0 - smoothstep(0.7, 1.0, t)) * 0.5
		pts.append([c - side * w, c + side * w])
	var nrm := side.cross(up).normalized()
	for i in segs:
		var a: Vector3 = pts[i][0]; var b: Vector3 = pts[i][1]
		var c2: Vector3 = pts[i + 1][1]; var d: Vector3 = pts[i + 1][0]
		var v0 := float(i) / segs; var v1 := float(i + 1) / segs
		for f in [1.0, -1.0]:
			if f > 0.0:
				world.tri("Leaf", a, b, c2, nrm, side, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1))
				world.tri("Leaf", a, c2, d, nrm, side, Vector2(0, v0), Vector2(1, v1), Vector2(0, v1))
			else:
				world.tri("Leaf", a, c2, b, -nrm, side, Vector2(0, v0), Vector2(1, v1), Vector2(1, v0))
				world.tri("Leaf", a, d, c2, -nrm, side, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1))

## 電風扇: a round base, a pole, the motor, three blades in a wire cage, turned a little toward the room.
func _standing_fan(f: int, s: int, x: float, o: float, z0: float) -> void:
	var body := "PlasticBlue" if (f + s) % 2 == 0 else "PaintWhite"
	var c := G(x, UY(s, o), z0)
	# the foot, the piano-key switches on it, the pole
	world.lathe("White", c, Vector3.UP, [[0.175, 0.0], [0.178, 0.008], [0.17, 0.024], [0.1, 0.036], [0.04, 0.05], [0.026, 0.09], [0.018, 0.1]], 32)
	world.lathe("Chrome", c, Vector3.UP, [[0.0135, 0.09], [0.0135, 0.72], [0.02, 0.725], [0.02, 0.76], [0.0105, 0.765], [0.0105, 1.1]], 16)
	world.lathe(body, c, Vector3.UP, [[0.02, 0.715], [0.026, 0.72], [0.026, 0.768], [0.012, 0.775]], 18)
	world.place(_spot(s, x, o, z0, 0.42, 0.9))
	world.box("White", Vector3(-0.05, 0.028, 0.075), Vector3(0.05, 0.05, 0.13), 0)
	for k in 4:
		world.box("PlasticRed" if k == 0 else "PaintWhite", Vector3(-0.043 + k * 0.022, 0.05, 0.088), Vector3(-0.025 + k * 0.022, 0.056 - (0.003 if k == 3 else 0.0), 0.118), 0)
	world.place(Transform3D.IDENTITY)
	world.col_box(L_WORLD, c - Vector3(0.1, 0, 0.1), c + Vector3(0.1, 1.3, 0.1))
	var kind := ""
	if f == 1:
		kind = "look"
	elif f == 2 and s > 0:
		kind = "ribbon"
	elif f == 3:
		kind = "breath"
	var fan: Node3D = preload("res://scripts/stand_fan.gd").new()
	fan.name = "StandFan_%d_%d" % [f, s]
	add_child(fan)
	fan.position = c
	fan.make(self, body, "PlasticBlue" if body != "PlasticBlue" else "PaintWhite", kind, atan2(s * 0.9, -0.42))
	stand_fans.append(fan)
	if mobile:
		# its head and blades turn all the time: their shadow would have the lamp near it drawn anew,
		# with the whole room, for every picture
		for g in fan.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# its cord: along the skirting to the socket, or, on 4F, lying on the floor with the plug in view
	var pts: Array = [[x - 12, o - 6, 1.0], [x - 26, o - 16, 0.5], [x - 40, o - 24, 0.5], [x - 52, 13.5, 0.5], [x - 52, 12.6, 30.0]]
	if kind == "breath":
		pts = [[x + 12, o + 8, 1.0], [x + 26, o + 26, 0.5], [x + 18, o + 44, 0.5], [x + 34, o + 58, 0.5], [x + 50, o + 52, 0.8]]
	var prev := Vector3.INF
	var cv := Curve3D.new()
	for i in pts.size():
		var a: Array = pts[maxi(i - 1, 0)]
		var d: Array = pts[mini(i + 1, pts.size() - 1)]
		var tan := (G(d[0], UY(s, d[1]), z0 + float(d[2])) - G(a[0], UY(s, a[1]), z0 + float(a[2]))) / 6.0
		if kind != "breath" and i >= 3:
			tan = Vector3.ZERO
		cv.add_point(G(pts[i][0], UY(s, pts[i][1]), z0 + float(pts[i][2])), -tan, tan)
	for i in (pts.size() - 1) * 5 + 1:
		var q := cv.sample(mini(i / 5, pts.size() - 2), (i - mini(i / 5, pts.size() - 2) * 5) / 5.0)
		if prev != Vector3.INF:
			world.cyl("Rubber", prev, q, 0.0035, 6, 0)
		prev = q
	if kind == "breath":
		var pd := (prev - cv.sample(pts.size() - 2, 0.7)).normalized()
		pd.y = 0.0
		pd = pd.normalized()
		var sd := pd.cross(Vector3.UP)
		world.cyl("Rubber", prev, prev + pd * 0.032, 0.0115, 12, 0)
		for q2: float in [-1.0, 1.0]:
			world.cyl("Brass", prev + pd * 0.032 + sd * q2 * 0.006, prev + pd * 0.05 + sd * q2 * 0.006, 0.0018, 5, 0)
	else:
		ubx("PaintWhite", s, x - 56, x - 48, 12, 12.8, z0 + 26, z0 + 38, 0)
		ubx("Rubber", s, x - 54, x - 50, 12.8, 15.4, z0 + 28.5, z0 + 32.5, 0)
	if things:
		things.add("fan", AABB(c - Vector3(0.2, 0, 0.2), Vector3(0.4, 1.4, 0.4)), fan)

## Real laundry: garments cut from pattern pieces and hung with Blender's cloth simulation
## (tools/make_clothes.py), each in its own fabric (Poly Haven, CC0). at is the support point in
## world space (a hanger's apex, the middle of its bar, the line), along the direction of the bar
## or line.
const FABRICS := {
	"jersey": ["cotton_jersey", 0.264],
	"denim": ["denim_fabric_03", 0.271],
	"slacks": ["poly_wool_herringbone", 0.27],
	"terry": ["terry_cloth", 0.367],
}
var _fabric_mats := {}

func garment(file: String, at: Vector3, along: Vector3, fabric: String, tint: Color) -> Node3D:
	var path := "res://assets/clothes/%s.glb" % file
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	var x := along.normalized()
	inst.transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), at)
	var key := "%s %s" % [fabric, tint.to_html()]
	if not _fabric_mats.has(key):
		var f: Array = FABRICS[fabric]
		var m := StandardMaterial3D.new()
		var base := "res://assets/clothes/tex/%s_" % f[0]
		m.albedo_texture = load(base + "diff.jpg")
		m.albedo_color = tint
		m.normal_enabled = true
		m.normal_texture = load(base + "nor.jpg")
		m.roughness_texture = load(base + "rough.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.uv1_scale = Vector3.ONE / float(f[1])
		m.cull_mode = BaseMaterial3D.CULL_DISABLED   # the inside of a sleeve or a towel's back
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_fabric_mats[key] = m
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		g.material_override = _fabric_mats[key]
		g.visibility_range_end = 18.0 if mobile else 40.0
	add_child(inst)
	if things:
		var gb := _scene_aabb(inst, inst.transform)
		if gb.size != Vector3.ZERO:
			things.add("garment", gb, inst)
	return inst

## Soft furnishings: quilts, sheets, pillows and sofas made with the same cloth simulation
## (tools/make_bedding.py) in cloth of the time (tools/make_fabrics.py: 花布 is drawn for the game,
## corduroy, imitation leather and fleece are Poly Haven scans). [picture, bumps, roughness map,
## metres a repeat, tint, how much the bumps show, the colour underneath where it is worn through]
const SOFTS := {
	"huabu": ["huabu_diff", "weave_nor", "", 0.78, Color(0.92, 0.88, 0.84), 2.0, Color(0.7, 0.62, 0.55)],
	"huabu_blue": ["huabu_blue_diff", "weave_nor", "", 0.78, Color(0.9, 0.9, 0.88), 2.0, Color(0.6, 0.6, 0.6)],
	"stripe": ["stripe_diff", "weave_nor", "", 0.78, Color(0.88, 0.86, 0.82), 2.0, Color(0.7, 0.68, 0.62)],
	"check": ["check_diff", "weave_nor", "", 0.78, Color(0.95, 0.93, 0.9), 2.0, Color(0.6, 0.6, 0.6)],
	"lining": ["fleece_diff", "weave_nor", "", 0.78, Color(1.05, 1.12, 1.2), 2.0, Color(0.7, 0.66, 0.6)],
	"fleece": ["fleece_diff", "fleece_nor", "fleece_rough", 0.27, Color(0.5, 0.19, 0.16), 1.4, Color(0.6, 0.5, 0.4)],
	"corduroy": ["corduroy_diff", "corduroy_nor", "corduroy_rough", 0.27, Color(0.62, 0.44, 0.27), 1.3, Color(0.56, 0.47, 0.35)],
	"corduroy_green": ["corduroy_diff", "corduroy_nor", "corduroy_rough", 0.27, Color(0.5, 0.56, 0.4), 1.3, Color(0.56, 0.54, 0.42)],
	"leather": ["leather_diff", "leather_nor", "leather_rough", 0.4, Color(1.15, 1.0, 0.9), 1.0, Color(0.58, 0.45, 0.32)],
}
const SOFT_DIR := "res://assets/bedding/"

func soft_mat(key: String) -> ShaderMaterial:
	var id := "soft " + key
	if not _fabric_mats.has(id):
		var f: Array = SOFTS[key]
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/soft_cloth.gdshader")
		m.set_shader_parameter("cloth", load(SOFT_DIR + "tex/%s.jpg" % f[0]))
		m.set_shader_parameter("bumps", load(SOFT_DIR + "tex/%s.jpg" % f[1]))
		if f[2] != "":
			m.set_shader_parameter("rough_map", load(SOFT_DIR + "tex/%s.jpg" % f[2]))
		m.set_shader_parameter("per_metre", 1.0 / float(f[3]))
		m.set_shader_parameter("tint", f[4])
		m.set_shader_parameter("bump", f[5])
		m.set_shader_parameter("worn", f[6])
		m.set_shader_parameter("fuzz", 0.0 if key == "leather" else 0.35)
		_fabric_mats[id] = m
	return _fabric_mats[id]

## One soft thing at a place; mats: a cloth for each of its surfaces (a quilt's face and lining).
func soft_prop(file: String, xf: Transform3D, mats: Array, parent: Node3D = null) -> Node3D:
	var path := SOFT_DIR + file + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.transform = xf
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		for k in g.mesh.get_surface_count():
			g.set_surface_override_material(k, soft_mat(mats[mini(k, mats.size() - 1)]))
		g.visibility_range_end = 20.0 if mobile else 40.0
	(parent if parent else self).add_child(inst)
	return inst

## What is on a bed whose mattress top is at z (cm), half as long as mhx and half as wide as hw,
## its head toward the back of the house: sheet, pillows, quilt. kind: which quilt (3: on the floor).
func bedding(s: int, cx: float, co: float, z: float, mhx: float, hw: float, quilt: String, sheet: String, kind: int, r: RandomNumberGenerator, head_x1: bool = true, wall_o1: bool = true) -> void:
	var hd := 1.0 if head_x1 else -1.0
	var wl := (1.0 if wall_o1 else -1.0) * s
	var bas := Basis(Vector3(0, 0, hd), Vector3.UP, Vector3(-wl, 0, 0))
	var k := Vector3(mhx / 90.5, 1.0, hw / 43.5)
	var at := G(cx, UY(s, co), z)
	if kind != 3:
		soft_prop("sheet_%d" % (r.randi() % 2), Transform3D(bas * Basis.from_scale(k * Vector3(0.985, 0.9, 0.965)), at - Vector3.UP * 0.002), [sheet])
	var two := hw > 60.0
	for n in (2 if two else 1):
		var pb := bas * Basis(Vector3.UP, r.randf_range(-0.14, 0.14)) * Basis.from_scale(Vector3(1, 1, minf(1.0, hw / 40.0)))
		var off := bas * Vector3(-(mhx - 25.0) * 0.01, 0.009, ((n - 0.5) * hw * 0.01 if two else r.randf_range(-0.02, 0.02)))
		soft_prop("pillow_%d" % (r.randi() % 2), Transform3D(pb, at + off), [sheet if r.randf() < 0.6 else "lining"])
	quilts.append(soft_prop("quilt_%d" % kind, Transform3D(bas * Basis.from_scale(k), at + Vector3.UP * 0.004), [quilt, "lining"]))

## Colours that were on Kaohsiung washing lines: white vests, faded blues, a pink, an olive.
func _cloth_tint(r: RandomNumberGenerator, trousers: bool) -> Color:
	if trousers:
		return [Color(1, 1, 1), Color(0.78, 0.8, 0.85), Color(0.55, 0.55, 0.6), Color(0.9, 0.86, 0.78)][r.randi() % 4]
	return [Color(1, 1, 1), Color(0.6, 0.75, 1.0), Color(1.0, 0.7, 0.75), Color(0.72, 0.8, 0.55),
			Color(0.95, 0.9, 0.7), Color(0.45, 0.5, 0.7)][r.randi() % 6]

## An opening that starts above the floor is a window: under the sill there is wall, and the
## rangefinder must know it (it used to call every windowed wall 不符). One above eye height is
## drawn as plain wall.
func _plan_op(f: int, ax: float, ay: float, bxx: float, byy: float, sill: float) -> void:
	if f < 0 or sill < 30.0:
		return
	if sill > 170.0:
		add_plan(f, ax, ay, bxx, byy)
	else:
		plan_sills.append([f, Vector2(ay, -ax) * 0.01, Vector2(byy, -bxx) * 0.01])

func add_plan(f: int, ax: float, ay: float, bxx: float, byy: float) -> void:
	if f < 0:
		return
	var a := Vector2(ay, -ax) * 0.01
	var b := Vector2(byy, -bxx) * 0.01
	if a.distance_to(b) < 0.1:
		return
	plan.append([f, a, b])

## Wall running along X (constant Y band). ops = [[a, b, bottom, top], ...] in X.
func wall_x(key: String, y0: float, y1: float, x0: float, x1: float, z0: float, z1: float, ops: Array, pf: int, layer: int = L_WALL, b: MeshBuilder = null) -> void:
	var list: Array = []
	for o in ops:
		var a: float = maxf(o[0], x0)
		var c: float = minf(o[1], x1)
		if c > a + 1.0:
			list.append([a, c, o[2], o[3]])
	list.sort_custom(func(p, q): return p[0] < q[0])
	var ym := (y0 + y1) * 0.5
	var cur := x0
	for o in list:
		if o[0] > cur:
			bx(key, cur, o[0], y0, y1, z0, z1, layer, b)
			add_plan(pf, cur, ym, o[0], ym)
		if o[2] > z0:
			bx(key, o[0], o[1], y0, y1, z0, o[2], layer, b)
		_plan_op(pf, o[0], ym, o[1], ym, o[2] - z0)
		if o[3] < z1:
			bx(key, o[0], o[1], y0, y1, o[3], z1, layer, b)
		cur = maxf(cur, o[1])
	if x1 > cur:
		bx(key, cur, x1, y0, y1, z0, z1, layer, b)
		add_plan(pf, cur, ym, x1, ym)

## Wall running along Y (constant X band). ops in Y (either order).
func wall_y(key: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, ops: Array, pf: int, layer: int = L_WALL, b: MeshBuilder = null) -> void:
	var lo := minf(y0, y1)
	var hi := maxf(y0, y1)
	var list: Array = []
	for o in ops:
		var a: float = maxf(minf(o[0], o[1]), lo)
		var c: float = minf(maxf(o[0], o[1]), hi)
		if c > a + 1.0:
			list.append([a, c, o[2], o[3]])
	list.sort_custom(func(p, q): return p[0] < q[0])
	var xm := (x0 + x1) * 0.5
	var cur := lo
	for o in list:
		if o[0] > cur:
			bx(key, x0, x1, cur, o[0], z0, z1, layer, b)
			add_plan(pf, xm, cur, xm, o[0])
		if o[2] > z0:
			bx(key, x0, x1, o[0], o[1], z0, o[2], layer, b)
		_plan_op(pf, xm, o[0], xm, o[1], o[2] - z0)
		if o[3] < z1:
			bx(key, x0, x1, o[0], o[1], o[3], z1, layer, b)
		cur = maxf(cur, o[1])
	if hi > cur:
		bx(key, x0, x1, cur, hi, z0, z1, layer, b)
		add_plan(pf, xm, cur, xm, hi)

## 鐵窗 bars: rods every 12 cm plus three rails.
func bars(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, along_x: bool, b: MeshBuilder = null) -> void:
	var l0 := x0 if along_x else y0
	var l1 := x1 if along_x else y1
	if l1 < l0:
		var t := l0; l0 = l1; l1 = t
	var c := (y0 + y1) * 0.5 if along_x else (x0 + x1) * 0.5
	var p := l0 + 6.0
	while p < l1 - 3.0:
		if along_x:
			bx("Iron", p - 1.1, p + 1.1, c - 1.1, c + 1.1, z0, z1, L_WORLD, b)
		else:
			bx("Iron", c - 1.1, c + 1.1, p - 1.1, p + 1.1, z0, z1, L_WORLD, b)
		p += 12.0
	for z in [z0 + 3.0, (z0 + z1) * 0.5, z1 - 3.0]:
		if along_x:
			bx("Iron", l0, l1, c - 1.5, c + 1.5, z - 2.0, z + 2.0, L_WORLD, b)
		else:
			bx("Iron", c - 1.5, c + 1.5, l0, l1, z - 2.0, z + 2.0, L_WORLD, b)

# ------------------------------------------------------------------------------------------
# lights and sound
# ------------------------------------------------------------------------------------------

func _shadow_ok(want: bool) -> bool:
	if not want or mobile:
		return false
	if _shadow_budget <= 0:
		return false
	_shadow_budget -= 1
	return true

func omni(pos: Vector3, color: Color, energy: float, rng_m: float, shadows: bool, chaos: float = 0.0, glow_mat: StandardMaterial3D = null, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.2
	l.shadow_enabled = _shadow_ok(shadows)
	if not l.shadow_enabled:
		# lights without shadows shine through walls: keep them tight so they stay in their room
		l.omni_range = rng_m * 0.8
		l.omni_attenuation = 1.8
	l.set_meta("shadow_wanted", shadows)
	l.set_meta("range_full", rng_m)
	if shadows and mobile:
		_near_shadow.append(l)
	l.light_volumetric_fog_energy = 1.5
	(parent if parent else self).add_child(l)
	if chaos > 0.0 or glow_mat:
		flickers.append({"light": l, "base": energy, "chaos": chaos, "boost": 0.0, "timer": rng.randf_range(2.0, 14.0), "on": true, "k": 1.0, "goal": 1.0,
			"glow": glow_mat, "glow_base": glow_mat.emission_energy_multiplier if glow_mat else 1.0})
	return l

## The bare 20 W fluorescent tube every Taiwanese stairwell has.
func tube(x: float, y: float, z: float, chaos: float, along_y: bool = true, energy: float = 1.4) -> void:
	var gm := lib.unique_glow("GlowTube")
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.016; cm.bottom_radius = 0.016; cm.height = 1.2; cm.radial_segments = 8; cm.rings = 1
	mi.mesh = cm
	mi.material_override = gm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = G(x, y, z + 2.0)
	mi.rotation = Vector3(0, 0, PI * 0.5) if along_y else Vector3(PI * 0.5, 0, 0)
	add_child(mi)
	if along_y:
		bx("Steel", x - 4, x + 4, y - 63, y + 63, z + 4, z + 9)
	else:
		bx("Steel", x - 63, x + 63, y - 4, y + 4, z + 4, z + 9)
	omni(G(x, y, z - 6.0), Color(0.86, 0.98, 0.92), energy, 7.5, true, chaos, gm)
	if not mobile:
		sound3d("Fluorescent", G(x, y, z), -22.0, 6.0)

const Bed := preload("res://scripts/bed.gd")
## How long a sound that was recorded to go on (a breath, whispering, chanting) is heard when it
## is played once: a stretch from somewhere in it, faded in and out.
const ONCE := {"Breath": 3.0, "Whisper": 3.4, "Chant": 19.0, "Drip": 1.6, "Wind": 6.0, "TVStatic": 1.2}
## Music and machines keep their pitch; everything else is never quite the same twice.
const STEADY := ["Garbage", "Suona", "Phone", "Chant", "Song"]
var variants := {}          # key -> [streams], for the sounds there are several recordings of
var _last_take := {}

func _loops(st: AudioStream) -> bool:
	return st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED

## A sound that stays where it is and goes on (scripts/bed.gd).
func sound3d(key: String, pos: Vector3, db: float, max_d: float, parent: Node3D = null) -> Node3D:
	if not sounds.has(key):
		return null
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = sounds[key]
	p.max_distance = max_d
	p.unit_size = max_d * 0.25
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	var bed := Bed.new()
	bed.name = "Bed" + key
	bed.position = pos
	if key in ["Fluorescent", "FanHum", "Pump"]:
		bed.drift = 0.003
	bed.start(p, db)
	(parent if parent else self).add_child(bed)
	return bed

## Another recording of the same thing than last time, when there are several.
func _take(key: String) -> AudioStream:
	if not variants.has(key):
		return sounds[key]
	var all: Array = variants[key]
	var i := randi() % all.size()
	if i == int(_last_take.get(key, -1)):
		i = (i + 1 + randi() % (all.size() - 1)) % all.size()
	_last_take[key] = i
	return all[i]

func _play_once(p: Node, key: String, db: float, pitch: float) -> void:
	p.bus = "SFX"
	p.stream = _take(key)
	p.volume_db = db
	p.pitch_scale = pitch if key in STEADY else pitch * randf_range(0.97, 1.03)
	add_child(p)
	p.finished.connect(p.queue_free)
	if not _loops(p.stream):
		p.play()
		return
	# it would never end: a stretch of it
	p.volume_db = -50.0
	p.play(_loud_spot(key, p.stream, ONCE.get(key, 3.0)))
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", db, 0.06 if key == "Drip" else 0.22)
	tw.tween_interval(ONCE.get(key, 3.0))
	tw.tween_property(p, "volume_db", -50.0, 1.4)
	tw.tween_callback(p.queue_free)

var _loud := {}

## Where to come in: one of the places in the recording where something is to be heard.
func _loud_spot(key: String, st: AudioStreamWAV, secs: float) -> float:
	if not _loud.has(key):
		var at := []
		if st.format == AudioStreamWAV.FORMAT_16_BITS and not st.stereo:
			var d := st.data
			var step := int(st.mix_rate * 0.25)
			var lv := PackedFloat32Array()
			for i in range(0, int(d.size() / 2.0) - step, step):
				var e := 0.0
				for k in range(0, step, 48):
					e += absf(d.decode_s16((i + k) * 2))
				lv.append(e)
			var top := 0.0
			for v in lv:
				top = maxf(top, v)
			for i in lv.size():
				if lv[i] > top * 0.4 and i * 0.25 + minf(secs, 2.0) < st.get_length():
					at.append(maxf(0.0, i * 0.25 - 0.1))
		_loud[key] = at
	var a: Array = _loud[key]
	return 0.0 if a.is_empty() else a[randi() % a.size()]

func play_at(key: String, pos: Vector3, db: float = 0.0, pitch: float = 1.0) -> void:
	if not sounds.has(key):
		return
	var p := AudioStreamPlayer3D.new()
	p.max_distance = 40.0
	p.unit_size = 6.0
	p.position = pos
	_play_once(p, key, db, pitch)

func play_2d(key: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if sounds.has(key):
		_play_once(AudioStreamPlayer.new(), key, db, pitch)

const Scooter := preload("res://scripts/scooter.gd")

const SOUND_KEYS := ["Ambience", "Fluorescent", "Heartbeat", "Footstep", "Spray", "Collapse", "Stinger", "Whisper", "Gate",
	"Click", "Creak", "Garbage", "Drip", "FanHum", "TVStatic", "Mahjong", "Tiles", "Pump", "Wind", "Scooter", "Dog", "Knock",
	"Knock2", "DoorSlam", "Thud", "Debris1", "Debris2", "Debris3", "Footsteps_Run", "Scream", "Breath", "PowerDown", "Phone", "Chant", "Suona", "Paper", "WoodDrop",
	"DoorOpen", "DoorClose", "Howl", "Muyu", "Bell", "Firecracker", "Burning", "Flush", "Sewing", "TinRattle", "HollowKnock", "Drop", "Squelch",
	"Step_Concrete_0", "Step_Concrete_1", "Step_Concrete_2", "Step_Concrete_3", "Step_Concrete_4",
	"Step_Wood_0", "Step_Wood_1", "Step_Wood_2", "Step_Wood_3", "Step_Wood_4"]
## When a recorded sound couldn't be fetched, which synthesised one stands in.
const SOUND_FALLBACK := {"DoorSlam": "Gate", "Scream": "Stinger", "PowerDown": "Click", "Knock2": "Knock", "Thud": "Knock",
	"Breath": "Whisper", "Chant": "Whisper", "WoodDrop": "Knock", "Phone": "", "Suona": "", "Paper": "", "Footsteps_Run": "", "Debris1": "", "Debris2": "", "Debris3": "",
	"DoorOpen": "Creak", "DoorClose": "Knock", "Howl": "Dog", "Muyu": "Knock", "Bell": "", "Firecracker": "", "Burning": ""}
var real_sounds := 0
var step_variants := {"Concrete": 0, "Wood": 0}

## Recorded sounds (audio/real, fetched at build time) win over the synthesised ones in audio/.
func _load_sounds() -> void:
	for n in SOUND_KEYS:
		var real := "res://audio/real/S_%s.wav" % n
		var synth := "res://audio/S_%s.wav" % n
		if ResourceLoader.exists(real):
			sounds[n] = load(real)
			real_sounds += 1
		elif ResourceLoader.exists(synth):
			sounds[n] = load(synth)
		# more recordings of the same thing: S_Dog_1, S_Dog_2 ...
		var more := []
		for i in range(1, 6):
			var f: String = (real if ResourceLoader.exists(real) else synth).replace(".wav", "_%d.wav" % i)
			if ResourceLoader.exists(f):
				more.append(load(f))
		if not more.is_empty() and sounds.has(n):
			variants[n] = [sounds[n]] + more
	for n in SOUND_FALLBACK:
		var alt: String = SOUND_FALLBACK[n]
		if not sounds.has(n) and alt != "" and sounds.has(alt):
			sounds[n] = sounds[alt]
	for kind in step_variants:
		var k := 0
		while sounds.has("Step_%s_%d" % [kind, k]):
			k += 1
		step_variants[kind] = k

## Footstep for where you're standing: wood inside the flats, concrete on the stairs, street and roof.
func step_key(pos: Vector3) -> String:
	var lat := absf(pos.x * 100.0)
	var depth := -pos.z * 100.0
	var f := floor_at(pos.y + 0.3)
	var kind := "Wood" if (f >= 1 and f < floors and lat > SH + 10.0 and depth > 0.0 and depth < DEPTH) else "Concrete"
	var n: int = step_variants[kind]
	if n == 0:
		kind = "Concrete" if kind == "Wood" else "Wood"
		n = step_variants[kind]
	if n == 0:
		return "Footstep"
	var i := rng.randi() % n
	if n > 1 and i == _last_step:
		i = (i + 1 + rng.randi() % (n - 1)) % n
	_last_step = i
	return "Step_%s_%d" % [kind, i]

var _last_step := -1

## 喇叭鎖: the round cylinder knob lock every 1970s flat door has, rose and knob turned on a lathe,
## a keyhole in the outside knob; old brass or tarnished chrome. A deadbolt above it on most doors.
func _knob_lock(b: MeshBuilder, door_key: String, x: float, thick: float, h: int) -> void:
	var metal := "Brass" if h % 3 != 0 else "Steel"
	var rose := [[0.0, 0.0], [0.031, 0.0], [0.031, 0.002], [0.029, 0.005], [0.022, 0.0075], [0.011, 0.009],
		[0.0095, 0.012], [0.0095, 0.026], [0.014, 0.03], [0.022, 0.037], [0.026, 0.045], [0.0265, 0.052],
		[0.024, 0.058], [0.016, 0.0615], [0.0, 0.062]]
	var bolt := [[0.0, 0.0], [0.024, 0.0], [0.024, 0.002], [0.019, 0.006], [0.0175, 0.016], [0.015, 0.019], [0.0, 0.0195]]
	for sgn in [1.0, -1.0]:
		var a := G(x, sgn * thick * 0.5, 100)
		var ax := G(0, sgn, 0).normalized()
		b.lathe(metal, a, ax, rose, 22)
		if sgn > 0.0:
			b.quad("Black", a + ax * 0.0622, 0.0028, 0.009, ax)
		if h % 4 != 1:
			var d := G(x, sgn * thick * 0.5, 122)
			b.lathe(metal, d, ax, bolt, 18)
			if sgn > 0.0:
				b.quad("Black", d + ax * 0.0197, 0.0026, 0.011, ax)
			else:
				b.box(metal, d + ax * 0.019 - Vector3(0.004, 0.012, 0.004) + Vector3(0.0, 0.0, 0.0), d + ax * 0.028 + Vector3(0.004, 0.012, 0.004), 0)
	# the latch plate on the edge of the leaf
	bx(metal, x + 6.2, x + 7.6, -thick * 0.5 + 0.3, thick * 0.5 - 0.3, 96, 104, 0, b)

## A brass padlock hanging from a hasp on a locked gate.
func _padlock(b: MeshBuilder, x: float, z: float) -> void:
	bx("Iron", x - 6, x + 1, -2.8, -1.6, z - 2, z + 2, 0, b)                      # hasp
	var c := G(x - 3, -4.4, z - 6.5)
	for k in 7:
		var a0 := PI * k / 7.0
		var a1 := PI * (k + 1) / 7.0
		var p0 := G(x - 3 + cos(a0) * 2.2, -4.4, z - 3 + sin(a0) * 2.6)
		var p1 := G(x - 3 + cos(a1) * 2.2, -4.4, z - 3 + sin(a1) * 2.6)
		b.cyl("Steel", p0, p1, 0.0045, 8, 0, false)
	b.cyl("Steel", G(x - 0.8, -4.4, z - 5), G(x - 0.8, -4.4, z - 3), 0.0045, 8, 0, false)
	b.cyl("Steel", G(x - 5.2, -4.4, z - 5), G(x - 5.2, -4.4, z - 3), 0.0045, 8, 0, false)
	rbox("Brass", x - 6.4, x + 0.4, -6.0, -2.8, z - 11.5, z - 5, 0.9, 0, b)
	b.quad("Black", c + Vector3(0, -0.035, -0.0321), 0.003, 0.008, Vector3(0, 0, -1))

## A Poly Haven model set into a parent's own space: bottom centre at pos, front toward fwd,
## scaled to fit size_m (across, height, depth). Null when this build has no such model.
func local_prop(parent: Node3D, name: String, pos: Vector3, fwd: Vector3, size_m: Vector3, grow: float = 1.3) -> Node3D:
	var ps := lib.hd_scene(name)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.rotation = Vector3(0.0, atan2(fwd.x, fwd.z), 0.0)
	var bb := _scene_aabb(inst, inst.transform)
	if bb.size.y < 0.001:
		inst.free()
		return null
	var hor := maxf(bb.size.x, bb.size.z)
	var sc := minf(size_m.y / bb.size.y, maxf(size_m.x, size_m.z) / maxf(hor, 0.001))
	sc = clampf(sc, 0.002, grow)
	inst.scale = Vector3.ONE * sc
	bb = _scene_aabb(inst, inst.transform)
	inst.position += Vector3(pos.x - bb.get_center().x, pos.y - bb.position.y, pos.z - bb.get_center().z)
	parent.add_child(inst)
	inst.set_meta("top", pos.y + bb.size.y)
	for mi in inst.find_children("*", "GeometryInstance3D", true, false):
		var g := mi as GeometryInstance3D
		g.visibility_range_end = 14.0 if mobile else 40.0
		# phones: the models cast no shadows (the shadow passes of hundreds of detailed models were
		# too much for a phone's GPU); the room itself still does
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	props_placed += 1
	return inst

## Offerings on an altar top (plan cm, world space), side by side along it, nothing touching:
## a candlestick at each end, fruit on a plate, 香爐 in the middle, three cups of tea, a brass vase.
func offerings(s: int, xc: float, o: float, z: float, face_x: float, face_o: float, span: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3(xc, o, z))
	# laid out along the altar, whichever wall it stands against: al runs along it, bk toward the wall
	var al := Vector2(absf(face_o), absf(face_x))
	var bk := Vector2(-face_x, -face_o)
	var c0 := Vector2(xc, o)
	if not uprop("Censer", s, xc - 8.5, xc + 8.5, o - 8.5, o + 8.5, z, face_x, face_o, 12, false, 1.3):
		world.lathe("Brass", G(xc, UY(s, o), z), Vector3.UP, [[0.0, 0.0], [0.05, 0.0], [0.07, 0.03], [0.075, 0.07], [0.08, 0.085], [0.07, 0.09], [0.0, 0.09]], 20)
	# its ash, and three sticks standing in it
	world.lathe("Linen", G(xc, UY(s, o), z + 4.5), Vector3.UP, [[0.058, -0.001], [0.03, 0.004], [0.0, 0.006]], 18)
	for k in 3:
		var p0 := c0 + al * r.randf_range(-1, 1) + bk * ((k - 1) * 1.6)
		var p1 := c0 + al * r.randf_range(-2, 2) + bk * ((k - 1) * 1.6)
		cy("PaintRed", p0.x, UY(s, p0.y), z + 4.6, p0.lerp(p1, 0.3).x, UY(s, p0.lerp(p1, 0.3).y), z + 12, 0.16, 0, null, 5)
		cy("Straw", p0.lerp(p1, 0.3).x, UY(s, p0.lerp(p1, 0.3).y), z + 12, p1.x, UY(s, p1.y), z + 33, 0.2, 0, null, 5)
		cy("GlowRedDim", p1.x, UY(s, p1.y), z + 32.5, p1.x, UY(s, p1.y), z + 33.4, 0.24, 0, null, 5)
	var half := span * 0.5 - 6.0
	for k in [-1.0, 1.0]:
		var pc: Vector2 = c0 + al * (k * half)
		var cx := pc.x
		var co := pc.y
		if not uprop("Candles", s, cx - 5, cx + 5, co - 5, co + 5, z, face_x, face_o, 26, false, 1.3):
			world.lathe("Brass", G(cx, UY(s, co), z), Vector3.UP, [[0.0, 0.0], [0.045, 0.0], [0.045, 0.008], [0.012, 0.02], [0.009, 0.16], [0.03, 0.17], [0.03, 0.175], [0.0, 0.175]], 16)
			world.lathe("PaintRed", G(cx, UY(s, co), z + 17.5), Vector3.UP, [[0.0, 0.0], [0.012, 0.0], [0.0125, 0.07], [0.011, 0.084], [0.006, 0.082], [0.0, 0.08]], 14)
			cy("Black", cx, UY(s, co), z + 25.4, cx + 0.2, UY(s, co), z + 26.8, 0.07, 0, null, 4)
	# fruit: a plate with apples, Asian pears or a hand of bananas
	var pf := c0 - al * 27.0
	fruit_plate(s, pf.x, pf.y, z, 12.0, face_x, face_o, r)
	# three cups of tea in a row
	for k in 3:
		var pcup := c0 + al * (15.0 + k * 6.0) - bk * 4.0
		_put(s, pcup.x, pcup.y, z, face_x, face_o, func(b: MeshBuilder) -> void: Small.tea_cup(b, Vector3.ZERO))
	_thing("TeaCups", G((c0 + al * 12.0).x - bk.x * 7.0, UY(s, (c0 + al * 12.0).y - bk.y * 7.0), z), G((c0 + al * 30.0).x - bk.x * 1.0, UY(s, (c0 + al * 30.0).y - bk.y * 1.0), z + 5))
	var pv := c0 + al * (half - 13.0) + bk * 3.0
	uprop("AltarVase", s, pv.x - 5.5, pv.x + 5.5, pv.y - 5.5, pv.y + 5.5, z, face_x, face_o, 24, false, 1.3)

## A plate of fruit, r across the plate's half: three and one on top, or one hand of bananas.
func fruit_plate(s: int, fx: float, fo: float, z: float, rad: float, face_x: float, face_o: float, r: RandomNumberGenerator, only: String = "") -> void:
	var plate := uprop("FruitPlate", s, fx - rad, fx + rad, fo - rad, fo + rad, z, face_x, face_o, 5, false, 1.5)
	var fz := top_of(plate, z + 1.5) - 1.2
	if plate == null:
		world.lathe("White", G(fx, UY(s, fo), z), Vector3.UP, [[0.0, 0.0], [0.07, 0.0], [0.12, 0.018], [0.125, 0.02], [0.0, 0.02]], 20)
	var kind: String = only if only != "" else ["Apple", "Pear", "Bananas", "Apple"][r.randi() % 4]
	if kind == "Bananas":
		if uprop("Bananas", s, fx - rad + 1, fx + rad - 1, fo - rad + 1, fo + rad - 1, fz, face_x, face_o, 17, false, 1.1):
			return
		kind = "Apple"
	var turn := r.randf() * TAU
	for k in 4:
		var top := k == 3
		var a := turn + k * TAU / 3.0
		var px := fx + (0.0 if top else cos(a) * 4.7)
		var po := fo + (0.0 if top else sin(a) * 4.7)
		var pz := fz + (4.0 if top else 0.0)
		var b := r.randf_range(-PI, PI)
		if not uprop(kind, s, px - 4.0, px + 4.0, po - 4.0, po + 4.0, pz, cos(b), sin(b), 9.0 if kind == "Pear" else 8.0, false, 2.4):
			sp("PlasticRed" if kind == "Apple" else "PaintYellow", px, UY(s, po), pz + 4, 4.0)

# ------------------------------------------------------------------------------------------
# doors
# ------------------------------------------------------------------------------------------

## Hinged door or iron gate. Yaw is in the plan frame (0 = leaf runs along +X).
func add_door(key: String, hx: float, hy: float, hz: float, closed_yaw: float, width: float, height: float,
		thick: float, swing: float, start_open: bool, lock_floor: int, gate: bool) -> int:
	var hinge := Node3D.new()
	hinge.position = G(hx, hy, hz)
	hinge.rotation.y = -deg_to_rad(closed_yaw + (swing if start_open else 0.0))
	add_child(hinge)
	var b := MeshBuilder.new(lib)
	if not gate:
		bx(key, 1, width - 1, -thick * 0.5, thick * 0.5, 0, height, L_WORLD, b)
		_knob_lock(b, key, width - 7.5, thick, hash(Vector3(hx, hy, hz)))
	else:
		var p := 6.0
		while p < width - 3.0:
			bx("Iron", p - 1.2, p + 1.2, -1.2, 1.2, 0, height, L_WORLD, b)
			p += 11.0
		for z in [4.0, height * 0.5, height - 4.0]:
			bx("Iron", 0, width, -1.5, 1.5, z - 2.5, z + 2.5, L_WORLD, b)
		bx("Iron", width - 4, width, -2, 2, 0, height, L_WORLD, b)
		bx("Iron", 0, 4, -2, 2, 0, height, L_WORLD, b)
		if lock_floor >= 1:
			_padlock(b, width - 2.0, 104.0)
	var bodies := b.finalize(hinge, true)
	var idx := doors.size()
	for body in bodies:
		body.set_meta("door", idx)
	doors.append({"hinge": hinge, "closed": closed_yaw, "swing": swing, "alpha": 1.0 if start_open else 0.0,
		"open": start_open, "lock": lock_floor, "gate": gate})
	return idx

# ------------------------------------------------------------------------------------------
# build
# ------------------------------------------------------------------------------------------

func build(is_mobile: bool) -> void:
	things = preload("res://scripts/things.gd").new()
	things.building = self
	add_child(things)
	papers = preload("res://scripts/papers.gd").new()
	papers.name = "Papers"
	papers.building = self
	add_child(papers)
	mobile = is_mobile
	# Doors and lights animate every frame; only the debris (rigid bodies) is interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_shadow_budget = 0 if mobile else 18
	rng.seed = seed_value
	lib = MatLib.new(mobile)
	world = MeshBuilder.new(lib)
	_load_sounds()
	if neighbourhood:
		build_street()
	build_facade_and_arcade()
	build_stairwell()
	for f in range(1, floors):
		build_floor(f)
	build_roof()
	papers.place_all()
	for fan: Node3D in stand_fans:
		if fan.kind == "ribbon":
			for a in anomalies:
				if a.floor == 2 and signf(a.center.x) == signf(fan.global_position.x):
					fan.ribbon_to = a.center
	world.finalize(self)
	_build_occluders()
	_contact_shadows()
	sound_2d_loop("Ambience", -6.0)
	radio = preload("res://scripts/radio.gd").new()
	radio.name = "Radio"
	radio.building = self
	add_child(radio)
	scares = preload("res://scripts/scares.gd").new()
	scares.building = self
	add_child(scares)
	eggs = preload("res://scripts/eggs.gd").new()
	eggs.name = "Eggs"
	eggs.building = self
	add_child(eggs)
	spoken = preload("res://scripts/spoken.gd").new()
	spoken.name = "Spoken"
	spoken.building = self
	add_child(spoken)
	print("違建: building ready, %d anomalies, %d plan lines, %d HD props, %d HD assets, %d recorded sounds" % [anomalies.size(), plan.size(), props_placed, lib.hd_count(), real_sounds])

func sound_2d_loop(key: String, db: float) -> void:
	if not sounds.has(key):
		return
	var p := AudioStreamPlayer.new()
	p.bus = "SFX"
	p.stream = sounds[key]
	var bed := Bed.new()
	bed.name = "Bed" + key
	bed.start(p, db)
	add_child(bed)

## The night outside, nearer or further away.
func night(db: float, secs: float = 0.8) -> void:
	var bed := get_node_or_null("BedAmbience")
	if bed:
		create_tween().tween_property(bed, "level", db, secs)

# ---------------- street ----------------

func build_street() -> void:
	# road, red kerbs (紅線) and the yellow centre line
	bx("Asphalt", -1000, -12, -3400, 3400, -45, -15)
	bx("PaintRed", -12, 0, -3400, 3400, -15, 0)
	bx("Concrete", -12, 0, -3400, 3400, -45, -15)
	bx("PaintRed", -1000, -988, -3400, 3400, -15, 0)
	var y := -3400.0
	while y < 3400.0:
		bx("PaintYellow", -506, -494, y, y + 300, -15, -14.4, 0)
		y += 600.0
	# back alley behind our building
	bx("Asphalt", DEPTH, DEPTH + 320, -3400, 3400, -40, -10)

	# rows of neighbours: ours (both sides), across the road and behind the alley
	_row(0.0, -1.0, 600.0, 3400.0, 1)
	_row(0.0, -1.0, -3400.0, -600.0, 2)
	_row(-1000.0, 1.0, -3400.0, 3400.0, 3)
	_row(DEPTH + 320.0, -1.0, -3400.0, 3400.0, 4)

	# sodium street lamps
	for l in [[-40.0, -380.0, 0.0, true], [-40.0, 2200.0, 0.0, true], [-40.0, -2700.0, 0.55, false], [-960.0, 900.0, 0.0, false], [-960.0, -1500.0, 0.0, false]]:
		var lx: float = l[0]
		var ly: float = l[1]
		var dir := -1.0 if lx > -500.0 else 1.0
		cy("Iron", lx, ly, 0, lx, ly, 760, 7, L_WORLD)
		cy("Iron", lx, ly, 750, lx + dir * 170, ly, 770, 3)
		var gm := lib.unique_glow("GlowSodium")
		var head := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.06, 0.45)
		head.mesh = bm
		head.material_override = gm
		head.position = G(lx + dir * 175, ly, 764)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(head)
		omni(G(lx + dir * 175, ly, 745), Color(1.0, 0.56, 0.22), 6.0, 24.0, l[3], l[2], gm)

	# concrete utility pole (電線桿) with its tangle of wires
	cy("Concrete", -70, 470, 0, -70, 470, 1150, 16, L_WORLD)
	bx("Concrete", -80, -60, 400, 540, 1080, 1092)
	cy("Steel", -95, 470, 900, -95, 470, 990, 22)
	for k in 4:
		var t := float(k)
		wire(G(-70, 410 + t * 40, 1090), G(0, 300 + t * 90, 2 * FH + 40), 0.35)
		wire(G(-70, 410 + t * 40, 1090), G(-1000, 500 + t * 60, 900), 0.9)
		wire(G(-70, 410 + t * 40, 1090), G(-70, 3400, 1090), 1.6)
		wire(G(-70, 410 + t * 40, 1090), G(-70, -3400, 1090), 1.6)

	# parked scooters along the kerb
	for s in [[-60.0, -900.0], [-60.0, -830.0], [-60.0, 760.0], [-60.0, 830.0], [-60.0, 1450.0], [-940.0, -200.0], [-940.0, -130.0]]:
		scooter(s[0], s[1], 1.0 if s[0] > -500 else -1.0)
	# trash bags waiting for the truck: tied plastic bags, not black balls
	for t in 5:
		var bx_ := -40.0 + rng.randf_range(-15, 15)
		var by_ := -260.0 - t * 34.0
		var br := rng.randf_range(16, 22) + 4.0
		var ya := t * 1.7 + 0.4
		# on the road by the kerb: its top is 15 cm under the arcade floor
		if not prop("TrashBag", bx_ - br, bx_ + br, by_ - br, by_ + br, -15, Vector2(cos(ya), sin(ya)), br * 2.6, false, 1.3):
			_trash_bag(G(bx_, by_, -15), br * 0.01, "TrashPlastic" if t != 2 else "PlasticRed")

	# 檳榔攤 betel-nut stand under the neighbour's arcade
	var kx := 60.0
	var ky := -1250.0
	bx("Steel", kx, kx + 180, ky - 110, ky + 110, 0, 4)
	bx("Glass", kx + 10, kx + 170, ky - 100, ky + 100, 90, 92, 0)
	bx("Wood", kx + 20, kx + 160, ky - 95, ky + 95, 0, 90)
	for k in 4:
		bx("Steel", kx + (0 if k < 2 else 176), kx + (4 if k < 2 else 180), ky - 110 + (k % 2) * 216, ky - 106 + (k % 2) * 216, 0, 250)
	bx("Steel", kx, kx + 180, ky - 110, ky + 110, 250, 256)
	var sm := lib.unique_glow("SignBetel")
	var sign := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.2, 0.82)
	sign.mesh = qm
	sign.material_override = sm
	sign.position = G(kx - 2, ky, 300)
	sign.rotation.y = 0.0   # QuadMesh faces +Z = the street
	add_child(sign)
	bx("Black", kx, kx + 6, ky - 112, ky + 112, 256, 344)
	var pink := lib.unique_glow("GlowPink")
	var strip := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(2.2, 0.03, 0.03)
	strip.mesh = sb
	strip.material_override = pink
	strip.position = G(kx - 4, ky, 246)
	add_child(strip)
	omni(G(kx - 60, ky, 260), Color(1.0, 0.35, 0.7), 3.0, 9.0, false, 0.08, pink)
	omni(G(kx - 30, ky, 320), Color(0.5, 1.0, 0.6), 2.0, 7.0, false, 0.0, sm)

func wire(a: Vector3, b: Vector3, sag: float) -> void:
	var n := 10
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		world.cyl("Rubber", prev, p, 0.008, 5, 0, false)
		prev = p

var scooter_nodes: Array = []

## The way a parked scooter faces.
func scooter_front(n: Node3D) -> Vector3:
	return Vector3(-n.global_basis.z.x, 0, -n.global_basis.z.z).normalized()

func scooter(x: float, y: float, dir: float) -> void:
	var X := func(o: float) -> float: return x + o * dir
	var side_stand := rng.randf() < 0.55
	var paint := rng.randi() % 7
	var node := Scooter.place(self, G(x, y, -0.8 if side_stand else 0.0), dir, paint, side_stand)
	scooter_nodes.append(node)
	# something to bump into
	var a := G(X.call(-106), y - 20, 0)
	var c := G(X.call(62), y + 20, 95)
	world.col_box(L_WORLD, Vector3(minf(a.x, c.x), minf(a.y, c.y), minf(a.z, c.z)), Vector3(maxf(a.x, c.x), maxf(a.y, c.y), maxf(a.z, c.z)))
	# sometimes a 3/4 helmet sits on the seat or hangs off the mirror
	var r := rng.randf()
	var hr := RandomNumberGenerator.new()
	hr.seed = hash(Vector2(x, y))
	if r < 0.35:
		Scooter.place_helmet(node, hr.randi(), true, hr)
	elif r < 0.6:
		Scooter.place_helmet(node, hr.randi(), false, hr)

func _row(face_x: float, dir: float, y0: float, y1: float, salt: int) -> void:
	var y := y0
	var k := 0
	while y < y1 - 300.0:
		var w := minf(rng.randf_range(700.0, 1200.0), y1 - y)
		if y1 - (y + w) < 400.0:
			w = y1 - y
		var nf := rng.randi_range(3, 5)
		build_neighbour(face_x, dir, y, y + w, nf, salt * 7 + k)
		y += w
		k += 1

func build_neighbour(face_x: float, dir: float, y0: float, y1: float, nf: int, variant: int) -> void:
	var inn := -dir
	var xf := face_x
	var xb := face_x + inn * 1500.0
	var xa := face_x + inn * 300.0
	var h := nf * FH
	var skins := ["Tile2", "Plaster", "PlasterGreen", "Mosaic", "Concrete", "PlasterBlue", "Tile2"]
	var skin: String = skins[variant % skins.size()]
	var facing := 180.0 if dir < 0 else 0.0
	var gap := 6.0
	var ya := y0 + gap
	var yb := y1 - gap
	# masses
	bx(skin, xf, xb, ya, yb, FH - 15, h)
	bx("Concrete", xa, xb, ya, yb, 0, FH - 15)
	bx("Terrazzo", xf, xa, ya, yb, -15, 0)
	bx("Concrete", xf + dir * 8, xf, ya, yb, FH - 20, FH + 4)
	# arcade columns
	var c := ya
	while c <= yb - 40.0:
		bx(skin, xf, xf + inn * 45, c, c + 40, 0, FH - 15)
		c += maxf(160.0, (yb - ya - 40.0) / 2.0)
	bx(skin, xf, xf + inn * 45, yb - 40, yb, 0, FH - 15)
	# shopfront: shutters, sometimes one open and lit
	var lit_shop := rng.randf() < 0.3
	bx("Shutter", xa - inn * 4, xa, ya + 20, yb - 20, 30 if lit_shop else 0, FH - 45, L_WORLD)
	bx("Iron", xa - inn * 10, xa, ya + 15, yb - 15, FH - 45, FH - 15)
	if lit_shop:
		world.quad("WindowWarm", G(xa - inn * 1.0, (ya + yb) * 0.5, 15), (yb - ya - 40) * 0.01, 0.3, yaw_dir(facing))
	# windows, cages and air conditioners on every upper floor
	for f in range(1, nf):
		var wy := ya + 150.0
		while wy < yb - 100.0:
			var r := rng.randf()
			var key := "WindowWarm" if r < 0.22 else ("WindowCool" if r < 0.3 else ("WindowDim" if r < 0.38 else "Glass"))
			var zc := f * FH + 155.0
			var caged := rng.randf() < 0.55
			facade_window(xf, dir, wy, zc, 150.0, 120.0, key, not caged)
			if caged:
				build_cage(xf, dir, wy - 85, wy + 85, f * FH + 85, 150)
			if rng.randf() < 0.5:
				window_ac(xf, dir, wy + (125.0 if rng.randf() < 0.5 else -125.0), f * FH + 70.0)
			wy += rng.randf_range(260.0, 340.0)
		bx("Concrete", xf + dir * 8, xf, ya, yb, (f + 1) * FH - 20, (f + 1) * FH + 4)
	# parapet, water tanks and the odd rooftop addition
	bx(skin, xf, xf + inn * 14, ya, yb, h, h + 100)
	if rng.randf() < 0.6:
		var tin := "TinBlue" if rng.randf() < 0.6 else "TinGreen"
		bx(tin, xf + inn * 250, xf + inn * 1000, ya + 60, yb - 60, h, h + 230)
		bx(tin, xf + inn * 230, xf + inn * 1020, ya + 40, yb - 40, h + 230, h + 236)
		if rng.randf() < 0.5:
			world.quad("WindowDim", G(xf + inn * 249, (ya + yb) * 0.5, h + 140), 0.9, 0.6, yaw_dir(facing))
	for t in rng.randi_range(1, 2):
		var ty := ya + 120 + t * 160
		cy("Steel", xf + inn * 1150, ty, h, xf + inn * 1150, ty, h + 130, 50, 0, null, 14)
	# a vertical signboard on some blocks
	if variant % 3 == 0:
		var sy := yb - 60.0
		bx("Black", xf + dir * 120, xf, sy - 6, sy + 6, FH + 40, FH + 360)
		world.quad("WindowCool" if variant % 2 == 0 else "WindowWarm", G(xf + dir * 60, sy - 7, FH + 200), 1.0, 3.0, Vector3(0, 0, 0) + yaw_dir(-90.0))

## A real window on a neighbour's tiled face: aluminium sliding frame with a centre mullion,
## glass (lit or dark), half-drawn curtains when lit, a concrete sill, and the small cast
## rain hood (雨遮) over it, stained where the water runs off.
func facade_window(xf: float, dir: float, wy: float, zc: float, w: float, h: float, key: String, hood: bool) -> void:
	var facing := 180.0 if dir < 0 else 0.0
	var n := yaw_dir(facing)
	var hw := w * 0.5
	var hh := h * 0.5
	# glass or the lit room behind it
	world.quad("Black" if key == "Glass" else key, G(xf + dir * 0.6, wy, zc), w * 0.01, h * 0.01, n)
	if key != "Glass":
		# curtains part-drawn from both sides
		var cl := rng.randf_range(0.15, 0.4) * w
		var cr := rng.randf_range(0.1, 0.35) * w
		var ck: String = ["Quilt", "Fabric", "PaintWhite", "PlasticBlue"][rng.randi() % 4]
		world.quad(ck, G(xf + dir * 1.0, wy - hw + cl * 0.5, zc), cl * 0.01, h * 0.01, n)
		world.quad(ck, G(xf + dir * 1.0, wy + hw - cr * 0.5, zc), cr * 0.01, h * 0.01, n)
	# aluminium frame: outer frame, mullion, the two sashes overlapping
	var al := "Steel"
	bx(al, xf, xf + dir * 5, wy - hw - 4, wy - hw, zc - hh - 4, zc + hh + 4, 0)
	bx(al, xf, xf + dir * 5, wy + hw, wy + hw + 4, zc - hh - 4, zc + hh + 4, 0)
	bx(al, xf, xf + dir * 5, wy - hw - 4, wy + hw + 4, zc + hh, zc + hh + 4, 0)
	bx(al, xf, xf + dir * 5, wy - hw - 4, wy + hw + 4, zc - hh - 4, zc - hh, 0)
	bx(al, xf, xf + dir * 3, wy - 2, wy + 2, zc - hh, zc + hh, 0)
	bx(al, xf + dir * 2, xf + dir * 4, wy - 4, wy - 1, zc - hh, zc + hh, 0)
	# sill
	bx("Concrete", xf, xf + dir * 9, wy - hw - 10, wy + hw + 10, zc - hh - 10, zc - hh - 4, 0)
	if hood:
		# 雨遮: a thin slab sloping out, with a drip edge, and a rust-dark streak under each end
		slope_prism("Concrete", minf(xf, xf + dir * 42), maxf(xf, xf + dir * 42), wy - hw - 18, wy + hw + 18,
			zc + hh + 12, zc + hh + 12, (zc + hh + 22) if dir > 0 else (zc + hh + 17), (zc + hh + 17) if dir > 0 else (zc + hh + 22))
		bx("Concrete", xf + dir * 38, xf + dir * 42, wy - hw - 18, wy + hw + 18, zc + hh + 7, zc + hh + 12, 0)
		if rng.randf() < 0.35:
			decal("T_Grime_D.png", xf, wy + (hw + 8) * (1.0 if rng.randf() < 0.5 else -1.0), zc - 30, Vector3(dir, 0, 0), 40, h + 60, 0.75)

## 窗型冷氣: a window air conditioner on an angle-iron bracket, louvred grille, drip line below.
func window_ac(xf: float, dir: float, wy: float, z0: float) -> void:
	var out := dir * 46.0
	bx("PaintWhite", xf, xf + out, wy - 33, wy + 33, z0, z0 + 42, 0)
	for k in 6:
		var zz := z0 + 6 + k * 6
		bx("Iron", xf + out, xf + out + dir * 1.2, wy - 28, wy + 28, zz, zz + 2.5, 0)
	# bracket and the rusty drip stain on the wall under it
	for e in [-1.0, 1.0]:
		bx("Iron", xf, xf + out, wy + e * 28 - 1.5, wy + e * 28 + 1.5, z0 - 4, z0, 0)
		cy("Iron", xf, wy + e * 28, z0 - 40, xf + out * 0.9, wy + e * 28, z0 - 2, 1.0)
	if rng.randf() < 0.4:
		decal("T_Mould_D.png", xf, wy + 20, z0 - 50, Vector3(dir, 0, 0), 30, 90, 0.7)

func build_cage(face_x: float, dir: float, y0: float, y1: float, z0: float, h: float, b: MeshBuilder = null) -> void:
	var out := face_x + dir * 50.0      # (「四樓的鐵窗都往外推了五十公分」)
	bars(out - 1.0, out + 1.0, y0, y1, z0, z0 + h, false, b)
	bars(minf(face_x, out), maxf(face_x, out), y0 - 1, y0 + 1, z0, z0 + h, true, b)
	bars(minf(face_x, out), maxf(face_x, out), y1 - 1, y1 + 1, z0, z0 + h, true, b)
	bx("Iron", face_x, out, y0, y1, z0 - 3, z0, L_WORLD, b)
	bx("TinGreen" if rng.randf() < 0.5 else "TinBlue", face_x, out + dir * 10, y0 - 6, y1 + 6, z0 + h, z0 + h + 4, L_WORLD, b)
	if rng.randf() < 0.45:
		var py := lerpf(y0 + 20, y1 - 20, rng.randf())
		var px := face_x + dir * 24
		cy("PlasticRed", px, py, z0, px, py, z0 + 22, 11, 0, b)
		sp("Leaf", px, py, z0 + 34, 18, b)

# ---------------- facade, arcade (騎樓) and the ground floor ----------------

func build_facade_and_arcade() -> void:
	# ground slabs
	bx("Terrazzo", 0, 300, -SH - UW, SH + UW, -15, 0)
	bx("Terrazzo", 300, 812, -SH, SH, -15, 0)
	bx("Concrete", 812, DEPTH, -SH, SH, -15, 0)
	for s in [-1, 1]:
		# shop shells: stairwell face, solid shop, shutter
		ubx("PlasterGreen", s, 300, 812, 0, 4, 0, FH - 15)
		wall_x("Plaster", UY(s, 4), UY(s, 12), 300, 812, 0, FH - 15, [], 0)
		ubx("Concrete", s, 812, DEPTH, 0, 12, 0, FH - 15)
		ubx("Concrete", s, 306, DEPTH, 12, UW, 0, FH - 15)
		wall_y("Shutter", 300, 306, UY(s, 12), UY(s, UW), 25.0 if s > 0 else 0.0, FH - 45, [], 0)
		ubx("Iron", s, 294, 306, 12, UW, FH - 45, FH - 15)
		# arcade columns
		ubx("Tile2", s, 0, 50, -25, 25, 0, FH - 15)
		ubx("Tile2", s, 0, 50, UW - 50, UW, 0, FH - 15)
	# 機車行 lightbox over unit B and the light leaking under its half-shut shutter
	var sm := lib.unique_glow("SignScooter")
	var sign := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(3.0, 1.12)
	sign.mesh = qm
	sign.material_override = sm
	sign.position = G(292, UY(1, 231), FH - 90)
	sign.rotation.y = 0.0
	add_child(sign)
	ubx("Black", 1, 293, 296, 75, 387, FH - 150, FH - 32)
	omni(G(230, UY(1, 231), FH - 100), Color(1.0, 0.95, 0.85), 1.2, 6.0, false, 0.04, sm)
	world.quad("GlowWarm", G(305.5, UY(1, 231), 12), 4.2, 0.24, yaw_dir(180.0))
	omni(G(270, UY(1, 231), 8), Color(1.0, 0.7, 0.4), 0.5, 2.5, false)
	# door plate and a 抓漏 sticker on the entrance columns
	qd("Doorplate", -0.6, UY(1, 0), 190, 40, 20, 180)
	qd("PosterLeak", -0.6, UY(-1, 0), 150, 40, 15, 180)
	# electricity meters on the stairwell front wall: two old kWh meters one above the other on a
	# wooden board fixed to the solid pier beside the stair door (the door is y -110..110), a black
	# conduit from each up the wall into the arcade ceiling
	bx("Wood", 285, 288, -147, -113, 112, 238)
	for k in 2:
		var zb := 120.0 + k * 58.0
		var yc := -130.0
		bx("Iron", 279, 285, yc - 14, yc + 14, zb, zb + 46)
		qd("Meter", 278.8, yc, zb + 23, 26, 44, 180)
		bx("Glass", 277.6, 278.2, yc - 11, yc + 11, zb + 15, zb + 40, 0)
		# the lower meter's conduit runs up beside the upper one
		var yk := yc + (11.0 if k == 0 else -6.0)
		cy("Black", 282 if k == 1 else 286.5, yk, zb + 46, 282 if k == 1 else 286.5, yk, FH - 15, 1.3)
		cy("Black", 282, yc - 6, zb, 282, yc - 6, zb - 8, 0.6)
		cy("Black", 282, yc + 6, zb, 282, yc + 6, zb - 8, 0.6)
	tube(150, 0, FH - 27, 0.2)
	# scooters parked in the arcade
	for sy in [UY(1, 110), UY(1, 190), UY(1, 270), UY(-1, 330)]:
		scooter(150, sy, 1.0)

	# upper facade: slab edges, window cages, air conditioners, grille over the front light well
	for f in range(1, floors + 1):
		bx("Concrete", -8, 0, -SH - UW, SH + UW, f * FH - 18, f * FH + 4)
	for f in range(1, floors):
		for s in [-1, 1]:
			var a := UY(s, 70)
			var b := UY(s, 390)
			build_cage(0.0, -1.0, minf(a, b), maxf(a, b), f * FH + 80, 165)
			if rng.randf() < 0.7:
				ubx("White", s, -48, -4, 396, 444, f * FH + 30, f * FH + 82)
				bx("Black", -49, -48, UY(s, 400), UY(s, 440), f * FH + 34, f * FH + 78, 0)
		bars(2, 10, -SH, SH, f * FH, (f + 1) * FH - 15, false)

# ---------------- stairwell (樓梯間) ----------------

func build_stairwell() -> void:
	var chaos_by_floor := [0.05, 0.35, 0.0, 0.75, 0.3, 0.15]
	for f in floors:
		var z0 := f * FH
		# flight 1: lane -Y, up along +X; flight 2: lane +Y, back along -X
		for i in 10:
			var top := z0 + 15.5 * (i + 1)
			bx("Terrazzo", 400 + 30 * i, 400 + 30 * (i + 1), -SH + 8, -6, top - 16, top, 0)
			var top2 := z0 + 155.0 + 15.5 * (i + 1)
			bx("Terrazzo", 700 - 30 * (i + 1), 700 - 30 * i, 6, SH - 8, top2 - 16, top2, 0)
		# one continuous sloped slab under each flight, and a concrete stringer on the open side,
		# so the flights read as poured concrete from below instead of floating steps. No two of these
		# faces may lie in one plane, or they flicker through each other: each stops a little short
		slope_prism("Plaster", 400.5, 699.5, -SH, -6, z0 - 18, z0 + 137, z0 - 4, z0 + 151)
		slope_prism("Concrete", 400.2, 699.8, -SH, -SH + 8, z0 - 17, z0 + 138, z0 + 19, z0 + 174)
		slope_prism("Plaster", 699.5, 400.5, 6, SH, z0 + 137, z0 + 292, z0 + 151, z0 + 306)
		slope_prism("Concrete", 699.8, 400.2, SH - 8, SH, z0 + 138, z0 + 293, z0 + 174, z0 + 329)
		world.col_quad(L_WORLD, G(400, -SH, z0 + 3), G(400, -6, z0 + 3), G(700, -6, z0 + 158), G(700, -SH, z0 + 158))
		world.col_quad(L_WORLD, G(700, 6, z0 + 158), G(700, SH, z0 + 158), G(400, SH, z0 + FH + 3), G(400, 6, z0 + FH + 3))
		# terrazzo nosings: a darker strip on every step
		for i in 10:
			bx("Black", 400 + 30 * (i + 1) - 3, 400 + 30 * (i + 1), -SH + 4, -10, z0 + 15.5 * (i + 1) - 0.4, z0 + 15.5 * (i + 1) + 0.2, 0)
		# mid landing
		bx("Plaster", 700, 800, -SH, SH, z0 + 140, z0 + 153)
		bx("Terrazzo", 700, 800, -SH, SH, z0 + 153, z0 + 155)
		# centre wall between the flights
		wall_x("Plaster", -6, 6, 400, 700, z0, z0 + FH, [], f)
		# handrail on the open side of each flight
		cy("Wood", 400, -SH + 6, z0 + 90, 700, -SH + 6, z0 + 245, 2.5)
		cy("Wood", 700, SH - 6, z0 + 245, 400, SH - 6, z0 + 400, 2.5)
		# front wall (toward the light well) and rear wall (toward the back light well)
		if f == 0:
			wall_y("Plaster", 288, 300, -SH, SH, 0, FH - 15, [[-110.0, 110.0, 0.0, 240.0]], 0)
		else:
			wall_y("PlasterGreen", 288, 300, -SH, SH, z0 - 15, z0 + FH - 15, [[-90.0, 90.0, z0 + 100, z0 + 230]], f)
			bars(292, 296, -90, 90, z0 + 100, z0 + 230, false)
			qd("PosterLeak", 300.6, 118, z0 + 150, 52, 19.5, 0)
		wall_y("PlasterGreen", 800, 812, -SH, SH, z0 - 15 if f > 0 else 0.0, z0 + FH - 15, [[-100.0, 100.0, z0 + 245, z0 + 355]], f)
		bars(804, 808, -100, 100, z0 + 245, minf(z0 + 355, z0 + FH - 15), false)
		# landing slab at the next floor
		var zn := (f + 1) * FH
		bx("Plaster", 300, 400, -SH, SH, zn - 15, zn - 2)
		bx("Terrazzo", 300, 400, -SH, SH, zn - 2, zn)
		# iron gates across flight 1, locked until this floor is surveyed
		var lock := f if f >= 1 else -1
		add_door("Iron", 401, -SH, z0, 90.0, 72, 190, 3, -85.0, f == 0, lock, true)
		add_door("Iron", 401, -6, z0, -90.0, 72, 190, 3, 85.0, f == 0, lock, true)
		# the tube on each landing
		tube(350, 0, zn - 27, chaos_by_floor[f % chaos_by_floor.size()])
		# damp running down from the landing ceilings, rising damp at the foot of the walls
		for sy in [-1.0, 1.0]:
			decal("T_Grime_D.png", 560 + 60 * sy, sy * SH, z0 + FH - 85, Vector3(0, -sy, 0), 120, 150, 0.85)
			decal("T_Mould_D.png", 520 - 70 * sy, sy * SH, z0 + 18, Vector3(0, -sy, 0), 90, 50, 0.7)
		decal("T_Grime_D.png", 802, 0, z0 + FH - 70, Vector3(-1, 0, 0), 180, 130, 0.9)
		decal("T_Mould_D.png", 350, 0, zn - 15, Vector3(0, 0, -1), 120, 120, 0.6)
		if f >= 1:
			# notices on the wall beside the first flight, flyers by the second
			qd("NoticeWater" if f % 2 == 1 else "NoticeSurvey", 470, -SH + 0.6, z0 + 150, 36, 48, 90)
			qd("Flyers", 620, SH - 0.6, z0 + 285, 60, 30, -90)
			# shoes and 藍白拖 outside each flat's door, a plant on the mid landing
			for sy in [-1.0, 1.0]:
				if rng.randf() < 0.8:
					slippers(330 + rng.randf_range(0, 40), sy * (SH - 22), z0, 0)
				if rng.randf() < 0.5:
					slippers(360 + rng.randf_range(0, 20), sy * (SH - 52), z0, 0)
			if f % 2 == 0:
				pot_plant(780, SH - 25, z0 + 155)
			var lr := RandomNumberGenerator.new()
			lr.seed = hash(Vector2i(f, 31))
			if lr.randf() < 0.55:
				var sy2 := -1.0 if lr.randf() < 0.5 else 1.0
				var a2 := lr.randf_range(-PI, PI)
				prop("TrashBag", 302, 336, sy2 * (SH - 6) - 34 * maxf(sy2, 0.0), sy2 * (SH - 6) + 34 * maxf(-sy2, 0.0), z0, Vector2(cos(a2), sin(a2)), 48, false, 1.2)
	# ground floor clutter: mailboxes under flight 2, the permit notice
	bx("Steel", 450, 610, SH - 30, SH, 95, 150)
	for k in 6:
		bx("Black", 455 + k * 26, 475 + k * 26, SH - 31, SH - 30, 135, 138, 0)
	qd("Permit", 350, -SH + 0.6, 165, 64, 48, 90)
	# and a little sticker above the mailboxes
	decal("T_Mark_Sticker.png", 530, SH, 178, Vector3(0, -1, 0), 22, 11, 1.0, true)
	qd("PosterLeak", 350, SH - 0.6, 150, 80, 30, -90)

# ---------------- one floor: two flats ----------------

static func anomaly_type(f: int, side: int) -> int:
	# rows: floor index; columns: unit A, unit B; -1 = none.
	# 0 corridor bricked off, 1 false back in the living room, 2 bedroom split, 3 back bedroom halved
	var table := [[-1, -1], [-1, 0], [1, 2], [0, 3], [2, 1], [3, 0]]
	if f < 1 or f >= table.size():
		return -1
	return table[f][1 if side > 0 else 0]

const NOTES := [
	"走廊在圖上一路通到後面的房間。\n砌死的那一段，日曆停在民國六十六年。",
	"客廳少了一角。\n裡面供著一張沒有名字的照片。",
	"這間房間比圖上短了一米六。\n神明燈還亮著，香是新的。",
	"後面的房間被砌掉一半。\n棉被摺得很整齊，像有人剛起床。",
]

func build_floor(f: int) -> void:
	if f == 1:
		# bottom of the front light well = the arcade ceiling over the stair entrance
		bx("Plaster", 0, 288, -SH, SH, FH - 15, FH - 2)
		bx("Concrete", 0, 288, -SH, SH, FH - 2, FH)
		bx("Concrete", 812, DEPTH, -SH, SH, FH - 15, FH)
	for s in [-1, 1]:
		build_unit(f, s)

func build_unit(f: int, s: int) -> void:
	var z0 := f * FH
	var zc := z0 + FH - 15.0
	var t := anomaly_type(f, s)
	# every flat was done up by a different family: its own wall paint, floors and curtains
	var st := RandomNumberGenerator.new()
	st.seed = hash(Vector3i(f, s, 99))
	var walls := ["Plaster", "PlasterCream", "PlasterBlue", "PlasterPink", "PlasterMint", "PlasterGreen"]
	var wk: String = walls[(f * 2 + (s + 1) / 2 + st.randi() % 2) % walls.size()]
	var front_floor: String = ["Terrazzo", "TerrazzoWarm", "TerrazzoGreen", "FloorTile"][st.randi() % 4]
	var room_wood: String = ["Wood", "WoodDark"][st.randi() % 2]
	var kitchen_floor: String = ["Terrazzo", "FloorTile", "Mosaic"][st.randi() % 3]
	# slab and floor finishes
	ubx("Plaster", s, 0, DEPTH, 0, UW, z0 - 15, z0 - 2)
	ubx(front_floor, s, 0, 606, 0, UW, z0 - 2, z0)
	ubx(front_floor, s, 606, DEPTH, 0, 126, z0 - 2, z0)
	ubx(room_wood, s, 606, 1006, 126, UW, z0 - 2, z0)
	ubx("Mosaic", s, 1006, 1256, 126, UW, z0 - 2, z0)
	ubx(kitchen_floor, s, 1256, 1506, 126, UW, z0 - 2, z0)
	ubx(room_wood if st.randf() < 0.6 else front_floor, s, 1506, DEPTH, 126, UW, z0 - 2, z0)
	# skirting tiles in the living room
	ubx("Tile2", s, 12, 600, UW - 13, UW - 12, z0, z0 + 10, 0)

	# facade: tile skin + plaster inside, one wide window
	var win := [[UY(s, 80), UY(s, 380), z0 + 90, z0 + 230]]
	wall_y("Tile2", 0, 4, UY(s, 0), UY(s, UW), z0, zc, win, -1, L_WORLD)
	wall_y(wk, 4, 12, UY(s, 12), UY(s, UW - 12), z0, zc, win, f)
	ubx("Concrete", s, -6, 12.6, 78, 382, z0 + 84, z0 + 91)
	ubx("Steel", s, 2, 10, 80, 382, z0 + 226, z0 + 230)
	ubx("Steel", s, 2, 10, 228, 232, z0 + 90, z0 + 230)
	ubx("Glass", s, 6, 7, 80, 230, z0 + 92, z0 + 228, 0)
	# back wall with the back bedroom window
	var bwin := [[UY(s, 200), UY(s, 380), z0 + 90, z0 + 220]]
	wall_y(wk, DEPTH - 12, DEPTH - 4, UY(s, 12), UY(s, UW - 12), z0, zc, bwin, f)
	wall_y("Concrete", DEPTH - 4, DEPTH, UY(s, 0), UY(s, UW), z0, zc, bwin, -1, L_WORLD)
	var ba := UY(s, 200)
	var bb := UY(s, 380)
	bars(DEPTH + 2, DEPTH + 6, minf(ba, bb), maxf(ba, bb), z0 + 90, z0 + 220, false)
	# party wall with the neighbour
	wall_x(wk, UY(s, UW - 12), UY(s, UW - 4), 12, DEPTH - 12, z0, zc, [], f)
	wall_x("Concrete", UY(s, UW - 4), UY(s, UW), 4, DEPTH - 4, z0, zc, [], -1, L_WORLD)
	# stairwell / light-well wall: green paint toward the stairs, concrete toward the wells
	var ops := [[80.0, 220.0, z0 + 90, z0 + 220], [310.0, 390.0, z0, z0 + 210],
		[1060.0, 1140.0, z0 + 150, z0 + 210], [1300.0, 1440.0, z0 + 100, z0 + 210], [1600.0, 1700.0, z0 + 100, z0 + 210]]
	wall_x("Concrete", UY(s, 0), UY(s, 4), 4, 288, z0, zc, ops, -1, L_WORLD)
	wall_x("PlasterGreen", UY(s, 0), UY(s, 4), 288, 812, z0, zc, ops, -1, L_WORLD)
	wall_x("Concrete", UY(s, 0), UY(s, 4), 812, DEPTH - 4, z0, zc, ops, -1, L_WORLD)
	wall_x(wk, UY(s, 4), UY(s, 12), 4, DEPTH - 4, z0, zc, ops, f)
	for o in [ops[0], ops[2], ops[3], ops[4]]:
		bars(o[0], o[1], UY(s, 1), UY(s, 3), o[2], o[3], true)
	# living room / corridor wall, corridor wall with four doors, room dividers
	wall_y(wk, 600, 612, UY(s, 12), UY(s, UW - 12), z0, zc, [[UY(s, 20), UY(s, 100), z0, z0 + 210]], f)
	var rooms := [612.0, 1012.0, 1262.0, 1512.0]
	var dops: Array = []
	for r in rooms:
		dops.append([r + 30.0, r + 110.0, z0, z0 + 208])
	wall_x(wk, UY(s, 120), UY(s, 132), 612, DEPTH - 12, z0, zc, dops, f)
	for dx in [1000.0, 1250.0, 1500.0]:
		wall_y(wk, dx, dx + 12, UY(s, 132), UY(s, UW - 12), z0, zc, [], f)
	curtains(s, z0, ["CurtainRed", "CurtainGreen", "CurtainBeige", "CurtainBlue"][st.randi() % 4], st)
	# ceiling cornice
	ubx("PaintWhite", s, 12, 600, UW - 18, UW - 12, zc - 8, zc, 0)

	# doors: the flat's red front door with its 斗方, then the room doors
	var di := add_door("RedWood", 310, UY(s, 8), z0, 0.0, 80, 208, 5, 85.0 * s, rng.randf() < 0.3, -1, false)
	var hinge: Node3D = doors[di].hinge
	var cb := MeshBuilder.new(lib)
	var fk: int = (f * 2 + (0 if s < 0 else 1)) % Chun.DOOR_PAIRS
	# last New Year's pair down the two edges of the leaf, a 斗方 between, the 橫批 over the door
	var ck := "Chunlian" if fk % 2 == 0 else "ChunlianOld"
	Chun.pair(cb, ck, fk, G(40, -s * 3.2, 163), 0.6, 0.105, yaw_dir(-90.0 * s))
	Chun.diamond(cb, ck, fk, G(40, -s * 3.2, 162), 0.235, yaw_dir(-90.0 * s))
	cb.finalize(hinge)
	Chun.paste(world, ck, Chun.piece(fk, 2), G(350, UY(s, -0.35), z0 + 226), 0.62, 0.153, yaw_dir(-90.0 * s), 0.005)
	for r in rooms:
		add_door("Wood", r + 30.0, UY(s, 126), z0, 0.0, 80, 206, 4, 88.0 * s, rng.randf() < 0.55, -1, false)

	# what the permit drawing doesn't show
	if t >= 0:
		_anomaly(f, s, t, z0, zc)
	build_furniture(f, s, t)
	# water stains: under the front window, over the stove, the bathroom ceiling
	decal("T_Grime_D.png", 14, UY(s, 300), z0 + 60, Vector3(1, 0, 0), 140, 80, 0.6)
	decal("T_Grime_D.png", 1330, UY(s, UW - 12), z0 + 190, Vector3(0, -s, 0), 160, 110, 0.8)
	decal("T_Mould_D.png", 1130, UY(s, 290), zc, Vector3(0, 0, -1), 150, 150, 0.8)
	# the flat's own light: a tired tube, most of them barely working
	tube(300, UY(s, 225), zc - 8, clampf(0.3 + 0.2 * ((f + s + 3) % 3), 0.0, 0.85), false, 1.0)

func _anomaly(f: int, s: int, t: int, z0: float, zc: float) -> void:
	var a := {"floor": f, "type": t, "note": NOTES[t], "marked": false, "cleared": false, "final": false}
	var node := Node3D.new()
	node.name = "Anomaly_%d_%d" % [f, s]
	add_child(node)
	var b := MeshBuilder.new(lib)
	var center := Vector3.ZERO
	match t:
		0:
			ubx("Plaster", s, 1265, 1277, 12, 120, z0, zc, L_WALL, b)
			center = G(1271, UY(s, 66), z0 + 130)
		1:
			ubx("Plaster", s, 440, 452, 150, UW - 12, z0, zc, L_WALL, b)
			ubx("Plaster", s, 452, 600, 150, 162, z0, zc, L_WALL, b)
			center = G(446, UY(s, 294), z0 + 130)
		2:
			ubx("Plaster", s, 830, 842, 132, UW - 12, z0, zc, L_WALL, b)
			center = G(836, UY(s, 285), z0 + 130)
		3:
			ubx("Plaster", s, 1512, DEPTH - 12, 300, 312, z0, zc, L_WALL, b)
			center = G(1650, UY(s, 306), z0 + 130)
	var bodies := b.finalize(node)
	var idx := anomalies.size()
	for body in bodies:
		body.set_meta("anomaly", idx)
	a["node"] = node
	a["bodies"] = bodies
	a["center"] = center
	anomalies.append(a)
	# the sealed room behind it
	match t:
		0:
			_board_up(s, z0)
			build_shrine(idx, G(1757, UY(s, 285), z0), 180.0, true, 100.0 * s)
		1: build_shrine(idx, G(572, UY(s, 300), z0), 180.0, false, 0.0)
		2: build_shrine(idx, G(975, UY(s, 285), z0), 180.0, false, 0.0)
		3:
			_board_up(s, z0)
			build_shrine(idx, G(1757, UY(s, 375), z0), 180.0, true, 0.0, null, 0.86)

## The back window of a sealed room, planked over from the inside so nobody would see the light:
## boards nailed across two uprights, none of them quite straight, one with a gap under it.
func _board_up(s: int, z0: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2(s, z0))
	var xw := DEPTH - 12.0
	for o: float in [206.0, 290.0, 374.0]:
		ubx("WoodDark", s, xw - 2.4, xw, o - 4, o + 4, z0 + 80, z0 + 232, 0)
	var z := z0 + 82.0
	var k := 0
	while z < z0 + 226.0:
		var w := r.randf_range(15.0, 20.0)
		var tilt := r.randf_range(-0.9, 0.9)
		var a := 190.0 + r.randf_range(0, 5)
		var c := 390.0 - r.randf_range(0, 5)
		var x0 := xw - 4.6
		var x1 := xw - 2.4
		var key := "Wood" if k % 3 != 1 else "WoodDark"
		var ya := UY(s, a)
		var yc := UY(s, c)
		pface(key, Vector3(x0, ya, z - tilt), Vector3(x0, yc, z + tilt), Vector3(x0, yc, z + tilt + w), Vector3(x0, ya, z - tilt + w), Vector3(-1, 0, 0))
		pface(key, Vector3(x0, ya, z - tilt + w), Vector3(x0, yc, z + tilt + w), Vector3(x1, yc, z + tilt + w), Vector3(x1, ya, z - tilt + w), Vector3(0, 0, 1))
		pface(key, Vector3(x0, ya, z - tilt), Vector3(x0, yc, z + tilt), Vector3(x1, yc, z + tilt), Vector3(x1, ya, z - tilt), Vector3(0, 0, -1))
		pface(key, Vector3(x1, ya, z - tilt), Vector3(x1, yc, z + tilt), Vector3(x1, yc, z + tilt + w), Vector3(x1, ya, z - tilt + w), Vector3(1, 0, 0))
		for e: float in [ya, yc]:
			var sg := 1.0 if e == yc else -1.0
			pface(key, Vector3(x0, e, z + sg * tilt), Vector3(x1, e, z + sg * tilt), Vector3(x1, e, z + sg * tilt + w), Vector3(x0, e, z + sg * tilt + w), Vector3(0, sg * s, 0))
		for o: float in [206.0, 290.0, 374.0]:
			var t := (o - a) / (c - a) * 2.0 - 1.0
			for q: float in [0.28, 0.72]:
				cy("Iron", x0 - 0.25, UY(s, o), z + tilt * t + w * q, x0, UY(s, o), z + tilt * t + w * q, 0.55, 0, null, 8)
		z += w + r.randf_range(0.6, 1.6)
		k += 1

const PORTRAITS := ["Portrait", "Portrait2", "Portrait3", "Portrait4", "Portrait5", "Portrait6"]
var _shrines := 0                             # each altar has a different dead man on it

## 神明桌 with red lamps, a portrait, and sometimes a bed that was slept in.
func build_shrine(idx: int, center: Vector3, facing: float, with_bed: bool, bed_out_cm: float, parent: Node3D = null, gap: float = 1.42) -> void:
	var host: Node3D = parent if parent else self
	var b := MeshBuilder.new(lib)
	var fwd := yaw_dir(facing)
	var right := Vector3.UP.cross(fwd).normalized()
	var P := func(f_cm: float, r_cm: float, u_cm: float) -> Vector3:
		return center + fwd * f_cm * 0.01 + right * r_cm * 0.01 + Vector3.UP * u_cm * 0.01
	# altar table and its upper shelf
	_obox(b, "RedWood", P.call(0, 0, 45), fwd, right, 50, 112, 90, L_WORLD)
	_obox(b, "RedWood", P.call(-12, 0, 112), fwd, right, 26, 100, 44, L_WORLD)
	_obox(b, "PaintRed", P.call(26, 0, 70), fwd, right, 1, 104, 30, 0)
	# incense burner, sticks, fruit
	if not local_prop(host, "Censer", P.call(12, 0, 90), fwd, Vector3(0.17, 0.11, 0.17)):
		b.lathe("Brass", P.call(12, 0, 90), Vector3.UP, [[0.0, 0.0], [0.05, 0.0], [0.068, 0.03], [0.072, 0.075], [0.078, 0.09], [0.066, 0.096], [0.0, 0.096]], 20)
	for k in 3:
		b.cyl("PaintRed", P.call(12, -2 + k * 2, 95), P.call(12, -2 + k * 2, 102), 0.0016, 5, 0, false)
		b.cyl("Straw", P.call(12, -2 + k * 2, 102), P.call(12, -2 + k * 2, 124), 0.002, 5, 0, false)
	b.lathe("Linen", P.call(12, 0, 94.5), Vector3.UP, [[0.058, -0.001], [0.03, 0.004], [0.0, 0.006]], 18)
	var plate := local_prop(host, "FruitPlate", P.call(13, -25, 90), fwd, Vector3(0.23, 0.05, 0.23))
	var fy: float = float(plate.get_meta("top")) - 0.012 if plate else P.call(0, 0, 91.5).y
	for k in 4:
		var fa := k * TAU / 3.0 + 0.5
		var at: Vector3 = P.call(13 + (0.0 if k == 3 else cos(fa) * 4.7), -25 + (0.0 if k == 3 else sin(fa) * 4.7), 0)
		at.y = fy + (0.04 if k == 3 else 0.0)
		var fk := "Pear" if _shrines % 3 == 1 else "Apple"
		if not local_prop(host, fk, at, fwd.rotated(Vector3.UP, fa), Vector3(0.08, 0.09 if fk == "Pear" else 0.08, 0.08), 2.4):
			b.sphere("PlasticRed" if fk == "Apple" else "PaintYellow", at + Vector3.UP * 0.04, 0.04)
	for k in [-1.0, 1.0]:
		b.lathe("Brass", P.call(18, 50 * k, 90), Vector3.UP, [[0.0, 0.0], [0.045, 0.0], [0.045, 0.008], [0.012, 0.02], [0.009, 0.16], [0.03, 0.17], [0.03, 0.175], [0.0, 0.175]], 16)
		b.cyl("PaintRed", P.call(18, 50 * k, 107.5), P.call(18, 50 * k, 116), 0.012, 10)
	for k in 3:
		Small.tea_cup(b, P.call(18, 17 + k * 6.5, 90))
	# portrait with no name, couplets either side
	_obox(b, "Black", P.call(-25.4, 0, 168), fwd, right, 2.0, 42, 54, 0)
	b.quad("Ivory", P.call(-24.3, 0, 168), 0.385, 0.505, fwd)
	b.quad(PORTRAITS[_shrines % PORTRAITS.size()], P.call(-24, 0, 168), 0.36, 0.48, fwd)
	_shrines += 1
	var wall_ := -26.1 if with_bed else -24.5      # pasted on the boards, or on the wall itself
	Chun.pair(b, "ChunlianOld", Chun.ALTAR, P.call(wall_, 0, 156 if gap > 1.0 else 173), gap, 0.17 if gap > 1.0 else 0.105, fwd)
	Chun.paste(b, "ChunlianOld", Chun.piece(Chun.ALTAR, 2), P.call(wall_, 0, 214 if gap > 1.0 else 220), 0.72, 0.178, fwd, -0.01)
	b.quad("Calendar", P.call(-30.6 if with_bed else -24.5, 122, 150), 0.3, 0.43, fwd)   # stopped in 1977
	# 神明燈: a pair of red glass tulip lamps on brass stems, a small bulb glowing inside
	var gm := lib.unique_glow("GlowRedDim")
	for k in [-1.0, 1.0]:
		b.lathe("Brass", P.call(4, 40 * k, 90), Vector3.UP, [[0.0, 0.0], [0.038, 0.0], [0.04, 0.006], [0.02, 0.016], [0.008, 0.024], [0.007, 0.1], [0.016, 0.106], [0.0, 0.108]], 16)
		var shade := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.042; cm.bottom_radius = 0.016; cm.height = 0.075; cm.radial_segments = 16; cm.rings = 2
		shade.mesh = cm
		var gl := StandardMaterial3D.new()
		gl.albedo_color = Color(0.5, 0.03, 0.02, 0.82)
		gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gl.roughness = 0.15
		gl.emission_enabled = true
		gl.emission = Color(0.9, 0.06, 0.02)
		gl.emission_energy_multiplier = 0.9
		shade.material_override = gl
		shade.position = P.call(4, 40 * k, 90 + 14.5)
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(shade)
		var bulb := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.013; bm.height = 0.026
		bulb.mesh = bm
		bulb.material_override = gm
		bulb.position = P.call(4, 40 * k, 90 + 12.8)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(bulb)
	var lamp := omni(P.call(30, 0, 120), Color(1.0, 0.32, 0.18), 0.16, 2.4, true, 0.12, gm, host)
	lamp.omni_attenuation = 2.2
	lamp.set_meta("att_full", 2.2)
	lamp.light_volumetric_fog_energy = 0.35
	# a candle-warm fill so the room isn't one flat red
	omni(P.call(60, 0, 60), Color(1.0, 0.62, 0.4), 0.12, 2.6, false, 0.0, null, host)
	if with_bed:
		# the bed she slept in, made up the way she left it, its head toward the altar
		var bc := center + fwd * 1.4 + Vector3(bed_out_cm * 0.01, 0, 0)
		var py := bc.x * 100.0
		var bs_ := 1 if py > 0 else -1
		var bo := absf(py) - SH
		var bx_ := -bc.z * 100.0
		_bed(bs_, bx_ - 96, bx_ + 96, bo - 47, bo + 47, center.y * 100.0, "huabu")
		if absf(bed_out_cm) > 1.0:      # her slippers by its side, toes to the room
			var sg := signf(bed_out_cm)
			b.place(Transform3D(Basis(Vector3.UP, atan2(right.x * sg, right.z * sg)), bc - right * (sg * 0.66) - fwd * 0.3))
			Small.slipper_pair(b, "PaintRed", "Quilt", "PlasticRed")
			b.place(Transform3D.IDENTITY)
	b.finalize(host)
	# press use at the altar to throw the moon blocks (scares.gd)
	var ask := StaticBody3D.new()
	ask.collision_layer = L_WORLD
	ask.set_meta("scare", "shrine")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	# the whole front and top of the table, so a person standing in front of it can reach it
	bs.size = Vector3(absf(right.x) * 1.12 + absf(fwd.x) * 0.26, 0.64, absf(right.z) * 1.12 + absf(fwd.z) * 0.26)
	cs.shape = bs
	ask.add_child(cs)
	host.add_child(ask)
	ask.position = P.call(14, 0, 62)
	ask.set_meta("drop_local", P.call(70, 0, 0.5))
	shrines.append({"host": host, "burner": P.call(12, 0, 100), "right": right, "fwd": fwd, "idx": idx})
	# the ancestor tablet and the portrait on the shelf: things you must not paint on
	var tab := StaticBody3D.new()
	tab.collision_layer = L_WORLD
	tab.set_meta("egg", "tablet")
	var tcs := CollisionShape3D.new()
	var tbs := BoxShape3D.new()
	tbs.size = Vector3(absf(right.x) * 0.5 + absf(fwd.x) * 0.06, 0.6, absf(right.z) * 0.5 + absf(fwd.z) * 0.06)
	tcs.shape = tbs
	tab.add_child(tcs)
	host.add_child(tab)
	tab.position = P.call(-21, 0, 160)
	if idx >= 0 and idx < anomalies.size():
		anomalies[idx]["lamp"] = lamp
	if not mobile:
		sound3d("Whisper", center + Vector3.UP, -18.0, 7.0, host)

## Box oriented by fwd/right (sizes in cm: along fwd, along right, height).
func _obox(b: MeshBuilder, key: String, c: Vector3, fwd: Vector3, right: Vector3, lf: float, lr: float, h: float, layer: int) -> void:
	# All our shrines face along the plan X axis, so the box stays axis-aligned.
	var hx := absf(fwd.x) * lf * 0.005 + absf(right.x) * lr * 0.005
	var hz := absf(fwd.z) * lf * 0.005 + absf(right.z) * lr * 0.005
	var hy := h * 0.005
	b.box(key, c - Vector3(hx, hy, hz), c + Vector3(hx, hy, hz), layer)

## Pleated curtains on a rod across the front window, drawn back by a different amount in each flat.
func curtains(s: int, z0: float, key: String, r: RandomNumberGenerator) -> void:
	var x := 16.0
	cy("Steel", x, UY(s, 70), z0 + 242, x, UY(s, 390), z0 + 242, 1.0, 0, null, 8)
	var gap := r.randf_range(0.15, 0.8)
	var spans := [[70.0, 70.0 + 160.0 * (1.0 - gap)], [390.0 - 160.0 * (1.0 - gap) * r.randf_range(0.6, 1.2), 390.0]]
	for sp2 in spans:
		var o0: float = sp2[0]; var o1: float = sp2[1]
		if o1 - o0 < 12.0:
			o1 = o0 + 12.0
		var n := maxi(4, int((o1 - o0) / 7.0))
		for i in n:
			var oa := lerpf(o0, o1, float(i) / n)
			var ob := lerpf(o0, o1, float(i + 1) / n)
			var xa := x + (2.5 if i % 2 == 0 else -2.5)
			var xb := x + (-2.5 if i % 2 == 0 else 2.5)
			var a0 := G(xa, UY(s, oa), z0 + 8); var b0 := G(xb, UY(s, ob), z0 + 8)
			var a1 := G(xa, UY(s, oa), z0 + 240); var b1 := G(xb, UY(s, ob), z0 + 240)
			var nrm := (b0 - a0).cross(Vector3.UP).normalized()
			world.face(key, a0, b0, b1, a1, nrm, (b0 - a0).normalized(), Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 1), Vector2(0, 1))
			world.face(key, a0, b0, b1, a1, -nrm, (b0 - a0).normalized(), Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 1), Vector2(0, 1))

## One of a slot's model variants (Sofa, Sofa2, ...) that this build has, different flat to flat.
func vary(base: String, f: int, s: int) -> String:
	var have: Array = []
	for n in [base, base + "2", base + "3"]:
		if lib.hd_scene(n) != null:
			have.append(n)
	if have.is_empty():
		return base
	return have[absi(hash(Vector3i(f, s, base.length()))) % have.size()]

## Who lived in each flat. Every flat had its own family, and their rooms show it.
enum { HH_ELDERLY, HH_FAMILY, HH_MAHJONG, HH_PIECEWORK, HH_STUDENTS, HH_HOARDER }
func household(f: int, s: int) -> int:
	# 2F A the old couple (their TV is still on), 2F B a young family, 3F A the mahjong family,
	# 3F B home piecework, 4F A students renting, 4F B someone who kept everything
	var order := [HH_ELDERLY, HH_FAMILY, HH_MAHJONG, HH_PIECEWORK, HH_STUDENTS, HH_HOARDER]
	return order[clampi((f - 1) * 2 + (0 if s < 0 else 1), 0, order.size() - 1)]

func build_furniture(f: int, s: int, t: int) -> void:
	var z0 := f * FH
	var abandoned := (f + s) % 2 == 0
	var hh := household(f, s)
	var hr := RandomNumberGenerator.new()
	hr.seed = hash(Vector3i(f, s, 4242))
	_living_room(f, s, t, z0, hh, hr, abandoned)
	# calendar and moving boxes (都更 is coming)
	if f != 1:       # (2F: the papers.gd calendar in one flat, the fan advertisement in the other)
		qd("CalendarNew", 13, UY(s, 42), z0 + 160, 30, 43, 0)   # on the wall beside the window, not in it
	# packed for the move, stacked under the window: out of the way between the front door and the hall
	var nbox := 0 if hh == HH_HOARDER or hh == HH_FAMILY else (3 if abandoned else 1)
	for k in nbox:
		var bo := 130.0 + k * 58.0
		var hgt := rng.randf_range(30, 50)
		var yaw := rng.randf_range(-0.08, 0.08)
		if not uprop("Box", s, 16, 62, bo, bo + 50, z0, cos(yaw), sin(yaw), hgt, true, 2.0):
			ubx("Cardboard", s, 16, 62, bo, bo + 50, z0, z0 + hgt)
	if abandoned:
		for k in 5:
			var px := rng.randf_range(60, 560)
			var po := rng.randf_range(80, 380)
			world.quad("Newspaper", G(px, UY(s, po), z0 + 0.4), 0.4, 0.55, Vector3.UP)

	# --- front bedroom ---
	var xe := 830.0 if t == 2 else 1000.0
	match hh:
		HH_FAMILY:
			_bunk(s, xe - 200, xe - 12, UW - 100, UW - 12, z0)
		HH_STUDENTS:
			_floor_mattress(s, xe - 200, xe - 14, UW - 100, UW - 16, z0)
			_school_desk(s, xe - 330, xe - 250, UW - 62, UW - 14, z0, 0, 1)
		_:
			_bed(s, xe - 205, xe - 12, UW - 105, UW - 12, z0, ["huabu", "huabu_blue", "fleece"][(f + (1 if s > 0 else 0)) % 3])
			# the bedside cabinet by the head of the bed, against the end wall
			case_prop("Nightstand", _nightstand_spec(hh), s, xe - 58, xe - 14, 292, 340, z0, -1, 0)
	# (the room door swings over x 642..722, o 126..206: nothing goes there)
	if t != 2 and (hh == HH_PIECEWORK or hh == HH_HOARDER):
		_box_wall(s, xe - 235, xe - 125, 138, 188, z0, 2 if hh == HH_PIECEWORK else 3, hr)
	if hh == HH_HOARDER and t != 2:
		_box_wall(s, xe - 370, xe - 230, UW - 62, UW - 14, z0, 2, hr)
	if hh == HH_MAHJONG and t != 2:
		# her dressing table against the far wall, a jar of cream on it
		_dresser(s, xe - 300, xe - 210, z0)
	var wr := uprop(vary("Wardrobe", f, s), s, xe - 112, xe - 14, 136, 196, z0, 0, 1, 200)
	if not wr:
		ubx("Wood", s, xe - 112, xe - 14, 136, 196, z0, z0 + 200)
		bx("Black", xe - 63, xe - 61, UY(s, 196.2), UY(s, 196.6), z0 + 10, z0 + 190, 0)
	if top_of(wr, z0 + 200) > z0 + 150:
		uprop("Clock", s, xe - 100, xe - 80, 150, 180, top_of(wr, z0 + 200), 0, 1, 14, false, 1.0)

	# --- bathroom ---
	if s > 0:
		_tile_tank(s, z0)   # the B flats never had a tub put in: the old tiled tank and a scoop
	else:
		_bathtub(s, z0)
	_toilet(s, z0)
	_basin(s, z0)
	ubx("Mosaic", s, 1013, 1249, UW - 13, UW - 12, z0, z0 + 150, 0)
	# what each household keeps in the corner by the toilet
	match hh:
		HH_ELDERLY:
			# a low wooden stool to sit on while washing, the bleach behind it
			_wood_stool(s, 1106, UW - 36, z0, 22, 14, "Wood")
			uprop("Bleach", s, 1150, 1170, UW - 36, UW - 16, z0, -1, 0, 32, false, 1.0)
		HH_FAMILY:
			# the children's red basin with a yellow toy in it
			_put(s, 1122, UW - 40, z0, 0, -1, func(b: MeshBuilder) -> void:
				Small.tub(b, "PlasticRed", Vector3.ZERO, 0.16, 0.21, 0.14, 0.62)
				b.place(b.xf * Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.05, 0.078, 0.03)))
				Small.duck(b, Vector3.ZERO, 0.04))
			_thing("ToyDuck", G(1101, UY(s, UW - 61), z0), G(1143, UY(s, UW - 19), z0 + 17))
			uprop("Dustpan", s, 1160, 1190, UW - 36, UW - 14, z0, -1, 0, 30, false, 1.0)
		HH_PIECEWORK:
			# a bucket of cloth left soaking, the dustpan
			uprop("Bucket", s, 1096, 1130, UW - 46, UW - 14, z0, -1, 0, 30, false, 1.0)
			uprop("Dustpan", s, 1150, 1180, UW - 36, UW - 14, z0, -1, 0, 30, false, 1.0)
		HH_STUDENTS:
			# a gallon of water for when the supply is cut, a plastic basket of toiletries
			uprop("Gallon", s, 1096, 1131, UW - 46, UW - 14, z0, -1, 0, 32, false, 1.0)
			_put(s, 1168, UW - 29, z0, 0, -1, func(b: MeshBuilder) -> void:
				Small.tub(b, "PlasticBlue", Vector3.ZERO, 0.11, 0.135, 0.11)
				for q: Array in [["White", -0.045, 0.02, 0.028, 0.18, "PlasticBlue"], ["PlasticGreen", 0.03, -0.035, 0.026, 0.2, "PaintWhite"], ["PlasticPink", 0.045, 0.045, 0.022, 0.15, "PaintWhite"]]:
					b.lathe(q[0], Vector3(q[1], 0.007, q[2]), Vector3.UP, [[0.0, 0.0], [q[3], 0.0], [q[3], q[4] * 0.72], [q[3] * 0.45, q[4] * 0.84], [0.0, q[4] * 0.84]], 18)
					b.lathe(q[5], Vector3(q[1], 0.007 + float(q[4]) * 0.83, q[2]), Vector3.UP, [[0.0, 0.0], [q[3] * 0.5, 0.0], [q[3] * 0.46, q[4] * 0.16], [0.0, q[4] * 0.17]], 14))
		HH_HOARDER:
			# buckets stacked in buckets, a crate of empty bottles
			for k in 3:
				_put(s, 1114, UW - 34, z0 + k * 7.0, 0, -1, func(b: MeshBuilder) -> void:
					Small.tub(b, "PlasticBlue" if k % 2 == 0 else "PlasticRed", Vector3.ZERO, 0.115, 0.155, 0.27))
			_thing("Bucket", G(1098, UY(s, UW - 50), z0), G(1130, UY(s, UW - 18), z0 + 41))
			uprop("Bleach", s, 1150, 1170, UW - 36, UW - 16, z0, -1, 0, 32, false, 1.0)
			uprop("Dustpan", s, 1176, 1206, UW - 36, UW - 14, z0, -1, 0, 30, false, 1.0)
		_:
			uprop("Bleach", s, 1096, 1116, UW - 40, UW - 18, z0, -1, 0, 32, false, 1.0)
			uprop("Dustpan", s, 1150, 1180, UW - 36, UW - 14, z0, -1, 0, 30, false, 1.0)

	# --- kitchen ---
	_kitchen(s, z0, hh, hr)
	# by the fridge: the 米缸, or the blue drum that is kept full for when the water is cut
	if hh in [HH_ELDERLY, HH_PIECEWORK, HH_HOARDER]:
		_put(s, 1408, 160, z0, 0, 1, Small.rice_jar)
		_thing("RiceJar", G(1388, UY(s, 140), z0), G(1428, UY(s, 180), z0 + 55))
		world.col_box(L_WORLD, G(1390, UY(s, 142), z0).min(G(1426, UY(s, 178), z0 + 53)), G(1390, UY(s, 142), z0).max(G(1426, UY(s, 178), z0 + 53)))
	else:
		var wd := uprop("Drum", s, 1388, 1428, 140, 180, z0, 0, 1, 72)
		if wd and things:
			things.relabel(wd, "WaterDrum")
	ubx("Mosaic", s, 1263, 1499, UW - 13, UW - 12, z0 + 86, z0 + 150, 0)
	uprop("Cleaner", s, 1370, 1396, UW - 56, UW - 26, z0 + 86, 0, -1, 30, false, 1.0)
	if (f + s) % 2 == 0:
		uprop("MetalStool", s, 1330, 1370, 230, 270, z0, 0, 1, 50)

	# --- back bedroom ---
	if t == 0:
		pass   # it is the sealed room: see build_shrine
	elif t == 3:
		# her bed is behind the new wall (build_shrine): this side keeps only her wardrobe and a stool
		if not uprop(vary("Wardrobe", f, s), s, 1690, 1776, 136, 184, z0, 0, 1, 190):
			ubx("Wood", s, 1690, 1776, 136, 180, z0, z0 + 190)
		uprop("MetalStool", s, 1600, 1640, 240, 280, z0, 0, 1, 50)
	elif hh == HH_MAHJONG:
		# the back room was the mahjong room: you can still hear the game behind the wall
		_mahjong_table(s, 1660, 300, z0, hr)
		if not uprop(vary("Wardrobe", f, s), s, 1690, 1776, 136, 184, z0, 0, 1, 190):
			ubx("Wood", s, 1690, 1776, 136, 180, z0, z0 + 190)
	elif hh == HH_STUDENTS:
		_floor_mattress(s, 1586, 1776, UW - 100, UW - 16, z0)
		_school_desk(s, 1520, 1578, UW - 60, UW - 14, z0, 0, 1)
		var shelf := uprop("Bookshelf", s, 1700, 1776, 136, 170, z0, 0, 1, 150)
		if shelf:
			_fill_shelves(shelf, f * 13 + s)
		else:
			ubx("Wood", s, 1700, 1776, 136, 166, z0, z0 + 150)
	else:
		_bed(s, 1570, 1770, UW - 108, UW - 14, z0, "huabu_blue" if (f + s) % 2 == 0 else "huabu")
		# the chest stands against the kitchen wall, clear of the door's swing and of the foot of the bed
		var drawers := case_prop("Drawers", _chest_spec(hh), s, 1513, 1549, 222, 332, z0, 1, 0)
		if not drawers:
			ubx("Wood", s, 1513, 1549, 222, 332, z0, z0 + 76)
		if not uprop(vary("Wardrobe", f, s), s, 1660, 1770, 136, 184, z0, 0, 1, 190):
			ubx("Wood", s, 1660, 1770, 136, 180, z0, z0 + 190)
		if hh == HH_ELDERLY:
			# the white-painted wooden 醫藥箱 of the time, a red cross on its door
			case_prop("MedBox", {"name": "MedBox", "w": 0.3, "h": 0.25, "d": 0.15, "base": 0.0, "top": 0.004,
				"wood": "PaintWhite", "trim": "PaintWhite", "inside": "Wood", "knob": "Chrome", "cross": true,
				"rows": [[1.0, ["door_l"]]], "fill": ["medicine"],
				"says": [["紅藥水、面速力達母、一包「斯斯」，還有一罐綠油精。都過期很久了。", "醫藥箱裡有一張紙條：「三餐飯後，不要讓阿嬤知道」。"]]},
				s, 1515, 1540, 284, 324, top_of(drawers, z0 + 76), 1, 0)
		else:
			_book_row(s, 1516, 1538, 262, 326, top_of(drawers, z0 + 76), f * 7 + s)
		if hh == HH_HOARDER or hh == HH_PIECEWORK:
			_box_wall(s, 1726, 1776, 196, 300, z0, 3 if hh == HH_HOARDER else 2, hr)
	_floor_items(f, s, t, z0, hh)
	_unit_sounds(f, s, t, z0)

## The living room. The walls, doors and windows are the same in every flat (they are on the permit
## drawing), but each family set the room up its own way: where the altar stands, where they sit,
## what the middle of the room is for. The CRT stays on the stairwell wall in every flat (its eggs).
## Kept clear in all of them: the way from the front door (x 310..390) to the hall door (o 20..100).
func _living_room(f: int, s: int, t: int, z0: float, hh: int, hr: RandomNumberGenerator, abandoned: bool) -> void:
	match hh:
		HH_FAMILY:
			# the altar against the back wall, looking at the front window; the sofa along the party
			# wall in front of it; the children's table and homework by the window
			_altar_back(s, 300, z0)
			_sofa(f, s, 300, z0)
			_tea_table(f, s, 345, 455, z0)
			_square_table(s, 200, 300, z0, hr)
			_jug_and_cups(s, 200, 300, z0 + 76)
			_school_desk(s, 24, 84, 300, 372, z0, -1, 0)
			_toys(s, 250, 170, z0, hr)
		HH_MAHJONG:
			# the false back wall took the corner where the altar stood (t 1): a sideboard by the
			# window instead, the sofa moved up, and the round table where they eat by the window
			_sideboard(s, 14, 58, 312, 432, z0, 82)
			uprop("Vase", s, 24, 44, 400, 420, z0 + 82, 1, 0, 30, false)
			uprop("Clock", s, 22, 46, 330, 356, z0 + 82, 1, 0, 16, false, 1.0)
			_sofa(f, s, 200, z0)
			_tea_table(f, s, 245, 355, z0)
			_jug_and_cups(s, 150, 290, _round_table(f, s, 150, 290, z0, abandoned))
		HH_PIECEWORK:
			# the work table took the middle of the room by the light; no sofa, a long bench at the back
			_altar_party(s, 360, z0)
			_work_table(s, 100, 255, 236, 306, z0, hr)
			_bench(s, 452, 590, z0)
		HH_STUDENTS:
			# rented out: the landlord took the gods with him; a bookshelf where the altar was,
			# floor cushions round a low table, clothes on a rail
			var shelf := uprop("Bookshelf", s, 300, 420, UW - 44, UW - 12, z0, 0, -1, 160)
			if shelf:
				_fill_shelves(shelf, f * 11 + s)
			else:
				ubx("Wood", s, 300, 420, UW - 42, UW - 12, z0, z0 + 160)
			qd("PosterFolk", 230, UY(s, UW - 12.4), z0 + 152, 46, 65, -90.0 * s)   # a poster, sun-faded
			for k in 3:
				soft_prop("pillow_2", Transform3D(Basis(Vector3.UP, hr.randf_range(-0.4, 0.4)), G(455 + k * 46, UY(s, 330 + (k % 2) * 6), z0)), [["huabu", "corduroy_green", "huabu_blue"][k]])
			# the guitar, leaning back on the wall under the poster
			world.place(_spot(s, 230, UW - 36, z0, 0, -1) * Transform3D(Basis(Vector3.RIGHT, -0.17), Vector3(0, 0.012, 0)))
			Small.guitar(world)
			world.place(Transform3D.IDENTITY)
			_thing("Guitar", G(208, UY(s, UW - 42), z0), G(252, UY(s, UW - 12), z0 + 100))
			_low_table(s, 500, 270, z0, hr)
			_clothes_rack(s, 470, 590, 405, z0, hr)
			_plastic_drawers(s, 548, 592, 318, 362, z0)
		HH_HOARDER:
			# someone who kept everything: boxes three high where a sofa would stand, the altar
			# pushed to the back of the room, the tea table buried in newspaper, a bench to sit on,
			# and one path from the door through it all
			_altar_party(s, 510, z0)
			_box_wall(s, 90, 300, UW - 62, UW - 14, z0, 3, hr)
			_box_wall(s, 16, 70, 90, 380, z0, 2, hr)
			_tea_table(f, s, 320, 430, z0)
			_newspaper_bundles(s, 330, 420, 235, 295, z0 + 48, hr)
			_bench(s, 330, 430, z0)
			_put(s, 344, UW - 31, z0 + 46, 0, -1, Small.telephone)
			_thing("Telephone", G(333, UY(s, UW - 42), z0 + 46), G(355, UY(s, UW - 20), z0 + 60))
			dead_phone = G(344, UY(s, UW - 31), z0 + 52)
			_newspaper_bundles(s, 140, 220, 250, 330, z0, hr)
		_:
			# the old couple: the altar in the middle of the party wall facing the front door, the
			# sofa beside it, the round table and the red stools at the back
			if t != 1:
				_altar_party(s, 360, z0)
			else:
				ubx("RedWood", s, 250, 370, UW - 62, UW - 12, z0, z0 + 92)
			_sofa(f, s, 90, z0, true)
			_tea_table(f, s, 135, 245, z0)
			if t != 1:
				_jug_and_cups(s, 500, 270, _round_table(f, s, 500, 270, z0, abandoned))
	_tv_set(f, s, z0)
	hang(uprop("CeilingFan", s, 260, 340, 190, 270, z0 + FH - 62, 0, -1, 45, false), z0 + FH - 15.0)
	_standing_fan(f, s, 80, 40, z0)

## 神明桌 against the party wall at xc, facing the front door: the table, its upper shelf, a
## couplet each side, the offerings, a vase.
func _altar_party(s: int, xc: float, z0: float) -> void:
	ubx("RedWood", s, xc - 60, xc + 60, UW - 62, UW - 12, z0, z0 + 92)
	ubx("RedWood", s, xc - 50, xc + 50, UW - 40, UW - 12, z0 + 92, z0 + 132)
	Chun.pair(world, "Chunlian", 4 + ((roundi(z0 / FH) + (1 if s > 0 else 0)) % 2), G(xc, UY(s, UW - 12.6), z0 + 158), 1.4, 0.18, yaw_dir(-90.0 * s))
	offerings(s, xc, UW - 50, z0 + 92, 0, -1, 112)
	_put(s, xc, UW - 26, z0 + 132, 0, -1, Small.tablet)
	_thing("tablet", G(xc - 12, UY(s, UW - 31), z0 + 132), G(xc + 12, UY(s, UW - 21), z0 + 173))
	uprop("Vase", s, xc + 22, xc + 38, UW - 35, UW - 17, z0 + 132, -1, 0, 28, false)

## The same altar against the back wall (x 600), facing the front window, centred on o = oc.
func _altar_back(s: int, oc: float, z0: float) -> void:
	ubx("RedWood", s, 538, 588, oc - 60, oc + 60, z0, z0 + 92)
	ubx("RedWood", s, 560, 588, oc - 50, oc + 50, z0 + 92, z0 + 132)
	Chun.pair(world, "Chunlian", 4 + ((roundi(z0 / FH) + (1 if s > 0 else 0)) % 2), G(587.4, UY(s, oc), z0 + 158), 1.42, 0.18, yaw_dir(180.0))
	offerings(s, 550, oc, z0 + 92, -1, 0, 112)
	_put(s, 574, oc, z0 + 132, -1, 0, Small.tablet)
	_thing("tablet", G(569, UY(s, oc - 12), z0 + 132), G(579, UY(s, oc + 12), z0 + 173))
	uprop("Vase", s, 565, 583, oc + 22, oc + 38, z0 + 132, -1, 0, 28, false)

## The height of a placed model's upper side straight above a point: where a cushion lies on it.
func _top_at(inst: Node3D, at: Vector3) -> float:
	var best := at.y
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var xf := (mi as Node3D).transform
		var p := mi.get_parent()
		while p != inst and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		xf = inst.transform * xf
		var fs: PackedVector3Array = (mi as MeshInstance3D).mesh.get_faces()
		for i in range(0, fs.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(at + Vector3.UP * 3.0, at, xf * fs[i], xf * fs[i + 1], xf * fs[i + 2])
			if hit != null:
				best = maxf(best, (hit as Vector3).y)
	return best

## 1980s three-seater against the party wall from x0 (190 long), facing into the room. The old couple
## still have the wooden one, with cushions on it; the others a soft one, worn where people sat.
func _sofa(f: int, s: int, x0: float, z0: float, wooden: bool = false) -> void:
	var bench: Node3D = uprop(vary("Sofa", f, s), s, x0, x0 + 190, UW - 100, UW - 16, z0, 0, -1, 100) if wooden else null
	if bench:
		for k in 3:
			var cx := x0 + 38.0 + k * 57.0
			soft_prop("pillow_2", Transform3D(Basis(Vector3.UP, 0.06 * (k - 1)), Vector3(UY(s, UW - 58) * 0.01, _top_at(bench, G(cx, UY(s, UW - 58), z0)) - 0.004, -cx * 0.01)), ["huabu" if k != 1 else "huabu_blue"])
		return
	var cloth: String = ["corduroy", "leather", "corduroy_green"][(f * 2 + (1 if s > 0 else 0)) % 3]
	var key := "SoftSofa@" + cloth
	if not lib.has_scene(key):
		var tmp := soft_prop("sofa_0", Transform3D.IDENTITY, [cloth])
		remove_child(tmp)
		for c in tmp.find_children("*", "", true, false):
			c.owner = tmp
		tmp.scene_file_path = ""
		var ps := PackedScene.new()
		ps.pack(tmp)
		tmp.free()
		lib.add_scene(key, ps)
	var inst := uprop(key, s, x0, x0 + 190, UW - 100, UW - 14, z0, 0, -1, 100, true, 1.0)
	if inst == null:
		return
	if things:
		things.add("SoftSofa", _placed_bb(inst), inst)
	# stub feet, a throw cushion in the corner
	for lx: float in [x0 + 14.0, x0 + 172.0]:
		for lo: float in [UW - 88.0, UW - 26.0]:
			ubx("WoodDark", s, lx, lx + 5, lo, lo + 5, z0, z0 + 12, 0)
	soft_prop("pillow_2", Transform3D(Basis(Vector3.UP, atan2(-s, 0.0)) * Basis(Vector3.UP, 0.35) * Basis(Vector3.RIGHT, 1.15), G(x0 + 40, UY(s, UW - 56), z0 + 48)), ["huabu"])

## A low red-wood sideboard against the front wall (x0 at the wall, the doors facing +x): plinth,
## carcass, two doors with a shadow gap and brass knobs, a drawer over them, a lace runner on top.
func _sideboard(s: int, x0: float, x1: float, o0: float, o1: float, z0: float, h: float) -> void:
	case_prop("Console", {"name": "Sideboard", "w": (o1 - o0) * 0.01 - 0.02, "h": h * 0.01, "d": (x1 - x0) * 0.01 - 0.02,
		"base": 0.08, "wood": "RedWood", "trim": "WoodDark", "rows": [[1.6, ["doors"]], [0.55, ["drawer", "drawer"]]],
		"fill": ["tapes", "warranty", ""],
		"says": [["一疊黃色的保證書，電扇、電鍋、黑白電視。"], ["抽屜裡空空的，只有灰塵上一個手掌印。"],
			["矮櫃裡是錄音帶，標籤寫著「鄧麗君」，有一卷什麼都沒寫。"]]}, s, x0, x1, o0, o1, z0, 1, 0)
	ubx("PaintWhite", s, x0 + 6, x1 - 6, o0 + 14, o1 - 14, z0 + h, z0 + h + 0.3, 0)   # the lace runner

## Her dressing table against the party wall, x0..x1: a drawer pedestal, the top, a tall mirror in a
## wooden frame on the wall, a jar of cream and a comb, a stool tucked under.
func _dresser(s: int, x0: float, x1: float, z0: float) -> void:
	var o1 := UW - 12.0
	var o0 := o1 - 42.0
	ubx("RedWood", s, x0, x1, o0, o1, z0 + 70, z0 + 74)
	# the drawer pedestal under one end: three drawers that open
	case_prop("Dresser", {"name": "Pedestal", "w": 0.33, "h": 0.7, "d": 0.38, "base": 0.05, "top": 0.0,
		"wood": "RedWood", "trim": "WoodDark", "rows": [[1.0, ["drawer"]], [1.0, ["drawer"]], [1.0, ["drawer"]]],
		"fill": ["comb", "letters", "hair"],
		"says": [["抽屜裡是一盒髮夾和一支口紅，口紅的蓋子不見了。"], ["一疊信，用紅布條綁著，最上面那封沒有拆。"],
			["最下面的抽屜裡只有一把梳子，梳子上纏著長頭髮。"]]}, s, x0, x0 + 34, o0 + 2, o1, z0, 0, -1)
	ubx("RedWood", s, x1 - 5, x1, o0 + 4, o1, z0, z0 + 70)
	ubx("RedWood", s, x0 + 36, x1 - 5, o1 - 4, o1, z0 + 50, z0 + 70, 0)
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), z0 + 74)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), z0 + 74)))
	# the mirror: a frame standing on the back of the top, the glass a little tarnished
	var mx0 := x0 + 14.0
	var mx1 := x1 - 14.0
	ubx("RedWood", s, mx0, mx1, o1 - 5, o1, z0 + 74, z0 + 188, 0)
	# (the glass itself is a real mirror: eggs.gd puts it there)
	dressers.append({"x": (mx0 + mx1) * 0.5, "o": o1 - 5.3, "s": s, "z": z0 + 131.0, "w": mx1 - mx0 - 8.0, "h": 102.0})
	cy("PaintWhite", x1 - 26, UY(s, o0 + 18), z0 + 74, x1 - 26, UY(s, o0 + 18), z0 + 80, 3.5, 0, null, 12)   # cream
	cy("PaintRed", x1 - 26, UY(s, o0 + 18), z0 + 80, x1 - 26, UY(s, o0 + 18), z0 + 81.5, 3.7, 0, null, 12)
	ubx("Black", s, x0 + 40, x0 + 56, o0 + 10, o0 + 13, z0 + 74, z0 + 74.6, 0)          # a comb
	# her stool, pulled out from under it
	var cx := (x0 + 34 + x1 - 5) * 0.5
	_wood_stool(s, cx, o0 - 4, z0, 44.0, 14.0, "RedWood")

## The low tea table in front of the sofa, x0..x1 (110 long).
func _tea_table(f: int, s: int, x0: float, x1: float, z0: float) -> void:
	if uprop(vary("TeaTable", f, s), s, x0, x1, 225, 305, z0, 0, -1, 48):
		return
	ubx("Wood", s, x0 + 5, x1 - 5, 230, 300, z0 + 38, z0 + 42)
	ubx("Glass", s, x0 + 5, x1 - 5, 230, 300, z0 + 42, z0 + 43, 0)
	for k in 4:
		var lx := x0 + 9.0 + (k % 2) * (x1 - x0 - 22.0)
		var lo := 234.0 + floorf(k / 2.0) * 62.0
		ubx("Wood", s, lx, lx + 4, lo, lo + 4, z0, z0 + 38)

## Round folding table (摺疊桌) and four red plastic stools, one knocked over in an empty flat.
func _round_table(f: int, s: int, cx: float, co: float, z0: float, abandoned: bool) -> float:
	var tb := uprop("DiningTable", s, cx - 55, cx + 55, co - 55, co + 55, z0, -1, 0, 76)
	if not tb:
		cy("Wood", cx, UY(s, co), z0 + 72, cx, UY(s, co), z0 + 75, 55, L_WORLD, null, 16)
		cy("Steel", cx, UY(s, co), z0, cx, UY(s, co), z0 + 72, 3)
	for k in 4:
		var ang := k * PI * 0.5 + 0.4
		_plastic_stool(s, cx + cos(ang) * 75.0, co + sin(ang) * 75.0, z0, abandoned and k == 2)
	return top_of(tb, z0 + 75)

## What stands on the table where they eat: the water jug and two glasses, one with water in it.
func _jug_and_cups(s: int, cx: float, co: float, z: float) -> void:
	uprop("Jug", s, cx - 12, cx + 10, co - 11, co + 11, z, 0.6, -0.8, 21, false, 1.0)
	for k in 2:
		_put(s, cx + 4 + k * 13, co + (17 if k == 0 else 11), z, 0, 1, func(b: MeshBuilder) -> void:
			b.lathe("Glass", Vector3.ZERO, Vector3.UP, [[0.0, 0.003], [0.028, 0.0], [0.034, 0.09], [0.032, 0.09], [0.027, 0.006], [0.0, 0.006]], 18)
			if k == 0:
				b.lathe("Water", Vector3(0, 0.05, 0), Vector3.UP, [[0.0295, -0.0001], [0.0, 0.0]], 18))

## A long plain wooden bench (長板凳) against the party wall, x0..x1.
func _bench(s: int, x0: float, x1: float, z0: float) -> void:
	ubx("Wood", s, x0, x1, UW - 46, UW - 16, z0 + 42, z0 + 46)
	for lx: float in [x0 + 8.0, x1 - 12.0]:
		ubx("Wood", s, lx, lx + 4, UW - 44, UW - 18, z0, z0 + 42, 0)
		ubx("Wood", s, lx, lx + 4, UW - 44, UW - 18, z0 + 8, z0 + 11, 0)
	ubx("Wood", s, x0 + 12, x1 - 12, UW - 33, UW - 29, z0 + 9, z0 + 12, 0)
	world.col_box(L_WORLD, G(x0, UY(s, UW - 46), z0).min(G(x1, UY(s, UW - 16), z0 + 46)), G(x0, UY(s, UW - 46), z0).max(G(x1, UY(s, UW - 16), z0 + 46)))

## The CRT on its cabinet against the stairwell wall, square to it, the screen a real surface the
## TV eggs can switch on (the fetched models sat crooked on 2F).
func _tv_set(f: int, s: int, z0: float) -> void:
	var tv_z := z0 + 66.0
	case_prop("TVCabinet", _tv_cabinet_spec(household(f, s)), s, 118, 262, 14, 61, z0, 0, 1)
	ubx("PaintWhite", s, 146, 219, 18, 57, z0 + 66, z0 + 66.4, 0)   # lace doily under the set
	urbox("PlasticBlue" if (f + s) % 3 == 0 else "Fabric", s, 148, 217, 14, 54, tv_z, tv_z + 54, 7, L_WORLD)
	urbox("Black", s, 154, 211, 52, 57, tv_z + 6, tv_z + 48, 4)
	ubx("Glass", s, 156, 209, 57, 57.6, tv_z + 8, tv_z + 46, 0)
	for k in 2:
		cy("Brass", 213 - k * 0.0, UY(s, 55), tv_z + 18 + k * 12, 213, UY(s, 57.5), tv_z + 18 + k * 12, 1.6, 0, null, 8)
	cy("Steel", 182, UY(s, 30), tv_z + 54, 168, UY(s, 30), tv_z + 90, 0.5)   # rabbit-ear aerial
	cy("Steel", 182, UY(s, 30), tv_z + 54, 196, UY(s, 30), tv_z + 92, 0.5)
	world.col_box(L_WORLD, G(118, UY(s, 14), z0).min(G(262, UY(s, 60), z0 + 66)), G(118, UY(s, 14), z0).max(G(262, UY(s, 60), z0 + 66)))
	tvs.append({"f": f, "s": s, "x": 182.5, "o": 57.9, "z": tv_z + 27.0, "w": 53.0, "h": 38.0})
	if (f + s) % 2 == 1:
		# on the cabinet top beside the set (not on the floor under it: the cabinet is solid there)
		_radio(s, 222, 24, tv_z)

## A radio-cassette recorder (收錄音機) lying on the cabinet: the case, two speaker grilles, the
## tape door between them, the dial strip, piano keys and a carrying handle.
func _radio(s: int, x0: float, o0: float, z: float) -> void:
	_thing("Cassette", G(x0, UY(s, o0), z), G(x0 + 34, UY(s, o0 + 11), z + 22))
	urbox("Black", s, x0, x0 + 34, o0, o0 + 11, z, z + 19, 1.5)
	for k: float in [0.0, 22.0]:
		cy("Steel", x0 + 6 + k, UY(s, o0 + 11), z + 8, x0 + 6 + k, UY(s, o0 + 11.4), z + 8, 4.6, 0, null, 18)
		cy("Black", x0 + 6 + k, UY(s, o0 + 11.3), z + 8, x0 + 6 + k, UY(s, o0 + 11.6), z + 8, 1.4, 0, null, 10)
	ubx("Glass", s, x0 + 12.5, x0 + 21.5, o0 + 10.8, o0 + 11.3, z + 4, z + 12, 0)
	ubx("PaintWhite", s, x0 + 3, x0 + 31, o0 + 10.8, o0 + 11.2, z + 14, z + 17, 0)
	for k in 5:
		ubx("Steel", s, x0 + 11 + k * 2.6, x0 + 13 + k * 2.6, o0 + 3, o0 + 8, z + 19, z + 20.2, 0)
	for hx: float in [x0 + 4.0, x0 + 30.0]:
		cy("Steel", hx, UY(s, o0 + 5.5), z + 19, hx, UY(s, o0 + 5.5), z + 24, 0.5, 0, null, 6)
	cy("Black", x0 + 4, UY(s, o0 + 5.5), z + 24, x0 + 30, UY(s, o0 + 5.5), z + 24, 0.9, 0, null, 8)

## Where a placed prop ended up (empty if it was not placed).
func _placed_bb(n: Node3D) -> AABB:
	if n == null:
		return AABB()
	for e in placed_props:
		if e.node == n:
			return e.bb
	return AABB()

## A row of upright books between two ends, square to the wall, with a brick of a dictionary lying flat.
## Books on every shelf of a fetched bookcase, each row inside the case's sides and under the
## board above it: the shelf heights are read off the model itself (its upward faces), so nothing
## sticks out of the case or into the shelf over it, whatever size the model was fitted to.
func _fill_shelves(inst: Node3D, seed_: int) -> void:
	var bb := _placed_bb(inst)
	if inst == null or bb.size == Vector3.ZERO:
		return
	var bins := {}
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := mi.global_transform
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var n := idx.size() if idx.size() > 0 else vs.size()
			var t := 0
			while t + 2 < n:
				var a := xf * vs[idx[t] if idx.size() > 0 else t]
				var b2 := xf * vs[idx[t + 1] if idx.size() > 0 else t + 1]
				var c := xf * vs[idx[t + 2] if idx.size() > 0 else t + 2]
				t += 3
				var cr := (b2 - a).cross(c - a)
				var area := cr.length() * 0.5
				if area < 1e-6 or absf(cr.normalized().y) < 0.97:
					continue
				var y := (a.y + b2.y + c.y) / 3.0
				var k := roundi(y * 100.0)
				bins[k] = float(bins.get(k, 0.0)) + area
	var foot := bb.size.x * bb.size.z
	var levels: Array = []
	var ks := bins.keys()
	ks.sort()
	for k: int in ks:
		if float(bins[k]) < foot * 0.25:
			continue
		var y := k * 0.01
		if levels.is_empty() or y - float(levels[-1][0]) > 0.04:
			levels.append([y, k])
		else:
			levels[-1] = [y, k]    # the upper face of the same board
	if levels.size() < 2:
		return
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 17 + 3
	var keys := ["RedWood", "CurtainBlue", "PaintRed", "CurtainGreen", "Paper", "WoodDark", "Linen", "Straw", "Felt", "Quilt", "CurtainBeige"]
	var along_x := bb.size.x >= bb.size.z
	var L0 := (bb.position.x if along_x else bb.position.z)
	var L1 := (bb.end.x if along_x else bb.end.z)
	var inset := maxf(0.035, (L1 - L0) * 0.05)
	L0 += inset
	L1 -= inset
	var D0 := (bb.position.z if along_x else bb.position.x) + 0.03
	var D1 := (bb.end.z if along_x else bb.end.x) - 0.03
	var mk := func(key: String, a0: float, a1: float, y0: float, y1: float, d0: float, d1: float) -> void:
		if along_x:
			world.box(key, Vector3(a0, y0, d0), Vector3(a1, y1, d1), 0)
		else:
			world.box(key, Vector3(d0, y0, a0), Vector3(d1, y1, a1), 0)
	for li in levels.size() - 1:
		var y0: float = levels[li][0] + 0.001
		var room: float = float(levels[li + 1][0]) - 0.025 - y0   # the next board is about 2 cm thick
		if room < 0.12:
			continue
		var a := L0
		while a < L1 - 0.03:
			var roll := r.randf()
			if roll < 0.08:
				a += r.randf_range(0.04, 0.12)      # a gap where a book was taken out
				continue
			if roll < 0.16 and L1 - a > 0.24:
				# a few lying flat, one on another
				var w := r.randf_range(0.17, 0.23)
				var hh := 0.0
				for j in r.randi_range(2, 4):
					var th := r.randf_range(0.02, 0.04)
					if hh + th > room - 0.01:
						break
					mk.call(keys[r.randi() % keys.size()], a, a + w, y0 + hh, y0 + hh + th, D1 - r.randf_range(0.14, minf(0.2, D1 - D0)), D1)
					hh += th
				a += w + 0.01
				continue
			var bw := r.randf_range(0.018, 0.045)
			if a + bw > L1:
				break
			var bh := minf(r.randf_range(0.15, 0.27), room - 0.012)
			var bd := r.randf_range(0.13, minf(0.21, D1 - D0))
			mk.call(keys[r.randi() % keys.size()], a, a + bw, y0, y0 + bh, D1 - bd, D1)
			# the pages, seen at the top edge
			mk.call("Paper", a + 0.002, a + bw - 0.002, y0 + bh, y0 + bh + 0.004, D1 - bd + 0.004, D1 - 0.003)
			a += bw + 0.002

## Books standing on a chest top, o0..o1 along it, their backs to the wall at x0 and their spines to
## the room (x1): boards, a rounded spine with its bands, the pages a little in from the boards; the
## last one leans, and a thick one lies flat at the end to hold them up.
func _book_row(s: int, x0: float, x1: float, o0: float, o1: float, z: float, seed_: int) -> void:
	_thing("books", G(x0, UY(s, o0), z), G(x1, UY(s, o1), z + 26))
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 31 + 5
	var keys := ["RedWood", "CurtainBlue", "PaintRed", "CurtainGreen", "Caipo", "WoodDark", "CurtainBeige", "Quilt"]
	var o := o0 + 21.0
	var last := -1
	while o < o1 - 5.0:
		var w := r.randf_range(2.2, 4.2)
		var hgt := r.randf_range(17.0, 24.0)
		var d := r.randf_range(12.5, 17.0)
		var c := r.randi() % keys.size()
		if c == last:
			c = (c + 1) % keys.size()
		last = c
		_put(s, x1, o + w * 0.5, z, 1, 0, book.bind(keys[c], w * 0.01, hgt * 0.01, d * 0.01, r.randi()))
		o += w + 0.12
	# the flat one: a dictionary lying across the end of the row, its spine to the room too
	world.place(_spot(s, x1, o0 + 10, z, 1, 0) * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.095, 0.031, 0.0)))
	book(world, "WoodDark", 0.062, 0.19, 0.14, 3)
	world.place(Transform3D.IDENTITY)

## One book in its own space: standing on y = 0, w thick (x), the spine at z = 0 facing +Z, d deep.
func book(b: MeshBuilder, key: String, w: float, h: float, d: float, seed_: int) -> void:
	var hw := w * 0.5
	var bt := 0.0022
	b.box(key, Vector3(-hw, 0, -d), Vector3(-hw + bt, h, -0.004))
	b.box(key, Vector3(hw - bt, 0, -d), Vector3(hw, h, -0.004))
	b.box("Paper", Vector3(-hw + bt, 0.003, -d + 0.004), Vector3(hw - bt, h - 0.003, -0.003))
	# the spine, rounded
	var P: Array = []
	for y: float in [0.0, h]:
		var row: Array = []
		for i in 7:
			var u := float(i) / 6.0 * 2.0 - 1.0
			row.append(Vector3(u * hw, y, -0.004 + 0.004 * sqrt(1.0 - u * u * 0.98)))
		P.append(row)
	for i in 6:
		var a: Vector3 = P[0][i]; var c: Vector3 = P[0][i + 1]; var e: Vector3 = P[1][i + 1]; var g: Vector3 = P[1][i]
		var n := Vector3((a.x + c.x) * 0.5 / hw * 0.6, 0, 1).normalized()
		b.face(key, a, c, e, g, n, Vector3.RIGHT, Vector2(a.x, 0), Vector2(c.x, 0), Vector2(c.x, h), Vector2(a.x, h))
	b.face("Paper", Vector3(-hw + bt, h - 0.003, -d + 0.004), Vector3(hw - bt, h - 0.003, -d + 0.004), Vector3(hw - bt, h - 0.003, -0.003), Vector3(-hw + bt, h - 0.003, -0.003), Vector3.UP, Vector3.RIGHT, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN)
	# a label or two gilt bands on the spine
	var iw := hw * 0.62
	if seed_ % 3 == 0:
		b.box("Ivory", Vector3(-iw, h * 0.52, -0.002), Vector3(iw, h * 0.84, 0.0006))
		for k in 3:
			b.box("Black", Vector3(-iw * 0.4, h * (0.58 + k * 0.08), 0.0004), Vector3(iw * 0.4, h * (0.63 + k * 0.08), 0.0011))
	else:
		for q: float in [0.12, 0.8, 0.86]:
			b.box("Brass", Vector3(-iw, h * q, -0.002), Vector3(iw, h * q + 0.0025, 0.0004))
		for k in 3:
			b.box("Brass", Vector3(-iw * 0.35, h * (0.52 + k * 0.075), -0.002), Vector3(iw * 0.35, h * (0.57 + k * 0.075), 0.0005))

## What people leave on the floor and the counters, different in every flat: a broom in the corridor,
## a water gallon, a basket, the rubbish bag by the back door, a bucket by the bath, tins and a kettle
## on the counter. Its own RNG, so the level's other draws are unchanged.
func _floor_items(f: int, s: int, t: int, z0: float, hh: int = -1) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3i(f, s, t + 7))
	var spots := [
		["Broom", 640.0, 676.0, 16.0, 44.0, 0.0, 135.0, 0.55],
		["Gallon", 880.0, 915.0, 16.0, 46.0, 0.0, 32.0, 0.5],
		["Basket", 1090.0, 1140.0, 16.0, 60.0, 0.0, 30.0, 0.45],
		["TrashBag", 1545.0, 1600.0, 16.0, 70.0, 0.0, 55.0, 0.6],
		["Bucket", 1030.0, 1064.0, 140.0, 174.0, 0.0, 30.0, 0.55],
		["Bucket", 1272.0, 1306.0, 142.0, 176.0, 0.0, 30.0, 0.35],
		["Tins", 1452.0, 1486.0, UW - 62.0, UW - 22.0, 86.0, 14.0, 0.6],
		["Kettle", 1274.0, 1298.0, UW - 60.0, UW - 26.0, 86.0, 26.0, 0.5],
		["SprayCans", 22.0, 48.0, 100.0, 126.0, 0.0, 22.0, 0.15],
	]
	for q in spots:
		if r.randf() > float(q[7]):
			continue
		if q[0] == "Tins" and hh in [HH_FAMILY, HH_MAHJONG, HH_STUDENTS]:
			continue   # the rice cooker, the tea tray, the noodles stand there
		var x0: float = q[1]; var x1: float = q[2]
		var dx := r.randf_range(-6, 6)
		var a := r.randf_range(-PI, PI)
		var it := uprop(q[0], s, x0 + dx, x1 + dx, q[3], q[4], z0 + float(q[5]), cos(a), sin(a), q[6], false, 1.2)
		if q[0] == "Basket" and it:
			_caipo(s, it, r)

## 菜脯 drying in a shallow bamboo basket: strips of salted radish, amber and wrinkled, lying
## every which way inside its rim.
func _caipo(s: int, bk: Node3D, r: RandomNumberGenerator) -> void:
	var bb := _placed_bb(bk)
	if bb.size == Vector3.ZERO:
		return
	var px0 := -bb.end.z * 100.0
	var px1 := -bb.position.z * 100.0
	var oa := s * bb.position.x * 100.0 - SH
	var ob := s * bb.end.x * 100.0 - SH
	var po0 := minf(oa, ob)
	var po1 := maxf(oa, ob)
	var cx := (px0 + px1) * 0.5
	var co := (po0 + po1) * 0.5
	var rx := (px1 - px0) * 0.28
	var ro := (po1 - po0) * 0.28
	var z := bb.end.y * 100.0 - minf(4.0, bb.size.y * 100.0 * 0.35)
	# each strip a shrivelled, slightly bent piece: three short thin segments in a wandering line
	for k in 22:
		var x := cx + r.randf_range(-rx, rx)
		var o := co + r.randf_range(-ro, ro)
		var a := r.randf_range(-PI, PI)
		var seg := r.randf_range(2.2, 3.4)
		var rad := r.randf_range(0.55, 0.85)
		var zk := z + (k % 4) * 0.45
		var p := Vector3(x, UY(s, o), zk)
		for n in 3:
			a += r.randf_range(-0.6, 0.6)
			var q := p + Vector3(cos(a) * seg, sin(a) * seg, r.randf_range(-0.3, 0.3))
			cy("Caipo", p.x, p.y, p.z, q.x, q.y, q.z, rad, 0, null, 5)
			p = q

## The kitchen: a counter with cupboard doors and an inset steel sink, a two-ring table-top gas stove
## on a hose to its cylinder, a rounded fridge, a shelf. What stands on it is the household's.
func _kitchen(s: int, z0: float, hh: int, r: RandomNumberGenerator) -> void:
	var carcass: String = ["Wood", "PaintWhite", "RedWood", "TileGreen", "Wood", "WoodDark"][hh]
	var top := "Terrazzo" if hh == HH_PIECEWORK or hh == HH_ELDERLY else "Steel"
	var o0 := UW - 70.0
	var o1 := UW - 12.0
	var zt := z0 + 82.0
	# carcass below the sink bowl, then around the hole; plinth set back
	# the cupboard under the worktop (碗櫃): two pairs of doors that open on the bowls
	var cw := carcass if carcass != "TileGreen" else "PaintWhite"
	case_prop("Cupboard", {"name": "Cupboard", "w": 2.18, "h": 0.62, "d": 0.56, "base": 0.08, "top": 0.0,
		"wood": cw, "trim": "WoodDark" if cw != "WoodDark" else "Wood", "inside": "Wood",
		"rows": [[1.0, ["doors", "doors"]]], "fill": ["bowls", "rice"],
		"says": [["碗櫃裡是過年才拿出來的碗，用報紙一個一個包著。上面一層是洗乾淨的米酒瓶。"]
			if hh != HH_STUDENTS else ["碗櫃裡只有幾個泡麵碗，洗過了，倒扣著。"],
			["流理台下面是一袋米和一個水桶。米袋上的字被老鼠咬掉了一半。"]]}, s, 1270, 1490, o0, o1, z0, 0, -1)
	ubx(carcass, s, 1270, 1402, o0 + 2, o1, z0 + 62, zt)
	ubx(carcass, s, 1450, 1490, o0 + 2, o1, z0 + 62, zt)
	ubx(carcass, s, 1402, 1450, o0 + 2, o0 + 12, z0 + 62, zt, 0)
	ubx(carcass, s, 1402, 1450, o1 - 10, o1, z0 + 62, zt, 0)
	world.col_box(L_WORLD, G(1270, UY(s, o0), z0).min(G(1490, UY(s, o1), zt + 4)), G(1270, UY(s, o0), z0).max(G(1490, UY(s, o1), zt + 4)))
	# worktop with the sink hole
	ubx(top, s, 1270, 1404, o0, o1, zt, zt + 4, 0)
	ubx(top, s, 1448, 1490, o0, o1, zt, zt + 4, 0)
	ubx(top, s, 1404, 1448, o0, o0 + 12, zt, zt + 4, 0)
	ubx(top, s, 1404, 1448, o1 - 14, o1, zt, zt + 4, 0)
	# the bowl
	ubx("Steel", s, 1406, 1446, o0 + 14, o1 - 16, z0 + 64, z0 + 65, 0)
	ubx("Steel", s, 1404, 1406, o0 + 12, o1 - 14, z0 + 64, zt + 4, 0)
	ubx("Steel", s, 1446, 1448, o0 + 12, o1 - 14, z0 + 64, zt + 4, 0)
	ubx("Steel", s, 1404, 1448, o0 + 12, o0 + 14, z0 + 64, zt + 4, 0)
	ubx("Steel", s, 1404, 1448, o1 - 16, o1 - 14, z0 + 64, zt + 4, 0)
	cy("Black", 1426, UY(s, o1 - 34), z0 + 65.1, 1426, UY(s, o1 - 34), z0 + 65.4, 2.5, 0, null, 10)
	# faucet off the wall
	cy("Chrome", 1426, UY(s, o1), z0 + 112, 1426, UY(s, o1 - 6), z0 + 112, 1.4)
	cy("Chrome", 1426, UY(s, o1 - 6), z0 + 112, 1426, UY(s, o1 - 22), z0 + 108, 1.1)
	cy("Chrome", 1426, UY(s, o1 - 22), z0 + 108, 1426, UY(s, o1 - 22), z0 + 103, 1.0)
	cy("Chrome", 1426, UY(s, o1 - 4), z0 + 119, 1426, UY(s, o1 - 4), z0 + 113, 0.9)
	cy("Chrome", 1420, UY(s, o1 - 4), z0 + 119, 1432, UY(s, o1 - 4), z0 + 119, 0.7)
	# cupboard doors with knobs, a drawer row under the worktop
	var x := 1272.0
	var w := 216.0 / 4.0
	for k in 4:
		ubx(carcass, s, x + 1, x + w - 1, o0, o0 + 2, z0 + 63, zt - 2, 0)
		sp("Brass", x + w * 0.5, UY(s, o0 - 0.6), zt - 9, 1.2)
		x += w
	# the stove (students cook on a hot plate)
	if hh == HH_STUDENTS:
		urbox("Black", s, 1312, 1346, o0 + 16, o0 + 46, zt + 4, zt + 11, 2)
		cy("Iron", 1329, UY(s, o0 + 31), zt + 11, 1329, UY(s, o0 + 31), zt + 11.6, 10, 0, null, 18)
		for k in 4:   # instant noodle cups
			_put(s, 1462 + (k % 2) * 13, o1 - 22 - (k / 2) * 14, zt + 4, 0, -1, Small.noodle_cup.bind(Vector3.ZERO, "PlasticYellow" if k % 2 == 0 else "PlasticRed", false))
	else:
		urbox("Enamel", s, 1300, 1366, o0 + 14, o1 - 18, zt + 4, zt + 14, 2.5, L_WORLD)
		for bx_ in [1316.0, 1350.0]:
			cy("Black", bx_, UY(s, o0 + 33), zt + 14, bx_, UY(s, o0 + 33), zt + 15, 9, 0, null, 18)
			cy("Iron", bx_, UY(s, o0 + 33), zt + 15, bx_, UY(s, o0 + 33), zt + 16.5, 4.5, 0, null, 14)
			for g in 3:
				var a := g * TAU / 3.0 + 0.4
				ubx("Iron", s, bx_ + cos(a) * 3 - 0.6, bx_ + cos(a) * 10 + 0.6, o0 + 33 + sin(a) * 3 - 0.6, o0 + 33 + sin(a) * 10 + 0.6, zt + 16, zt + 17.5, 0)
			cy("Black", bx_, UY(s, o0 + 14), zt + 8, bx_, UY(s, o0 + 11), zt + 8, 2.2, 0, null, 10)
		# hose down the side of the counter to the cylinder on the floor
		cy("Rubber", 1300, UY(s, o0 + 30), zt + 8, 1290, UY(s, o0 + 6), zt - 10, 0.9)
		cy("Rubber", 1290, UY(s, o0 + 6), zt - 10, 1288, UY(s, o0 - 8), z0 + 60, 0.9)
		cy("Rubber", 1288, UY(s, o0 - 8), z0 + 60, 1288, UY(s, o0 - 18), z0 + 57.4, 0.9)
		_put(s, 1288, o0 - 22, z0, 0, 1, Small.gas_cylinder)
		_thing("GasBottle", G(1272, UY(s, o0 - 38), z0), G(1304, UY(s, o0 - 6), z0 + 67))
		world.col_box(L_WORLD, G(1273, UY(s, o0 - 37), z0).min(G(1303, UY(s, o0 - 7), z0 + 62)), G(1273, UY(s, o0 - 37), z0).max(G(1303, UY(s, o0 - 7), z0 + 62)))
		if hh != HH_PIECEWORK:   # the wok on the front ring
			world.lathe("Wok", G(1316, UY(s, o0 + 33), zt + 17.5), Vector3.UP, [[0.0, 0.0], [0.05, 0.004], [0.1, 0.028], [0.14, 0.066], [0.152, 0.086], [0.155, 0.086], [0.155, 0.083],
				[0.15, 0.082], [0.136, 0.062], [0.096, 0.026], [0.045, 0.006], [0.0, 0.003]], 30)
			cy("Wok", 1316, UY(s, o0 + 19), zt + 25, 1316, UY(s, o0 + 14), zt + 26.5, 0.8, 0, null, 10)
			cy("WoodDark", 1316, UY(s, o0 + 14), zt + 26.5, 1316, UY(s, o0), zt + 30, 1.4, 0, null, 12)
	# the fridge: rounded corners, a chrome handle, the freezer seam
	var fk: String = ["Enamel", "FridgeBlue", "Enamel", "FridgeGreen", "FridgeRed", "Enamel"][hh]
	# its back to the wall, its doors to the room (it used to stand the other way round)
	_put(s, 1466, 168, z0, 0, 1, Small.fridge.bind(fk))
	_thing("Fridge", G(1436, UY(s, 137), z0), G(1496, UY(s, 206), z0 + 165))
	world.col_box(L_WORLD, G(1436, UY(s, 137), z0).min(G(1496, UY(s, 200), z0 + 162)), G(1436, UY(s, 137), z0).max(G(1496, UY(s, 200), z0 + 162)))
	if hh == HH_HOARDER:
		_put(s, 1466, 168, z0 + 162, -1, 0, func(b: MeshBuilder) -> void: Small.carton(b, 0.54, 0.33, 0.5, 5))
	# wall shelf with bowls and jars
	ubx("Wood", s, 1280, 1400, o1 - 24, o1, z0 + 168, z0 + 171)
	for k in 2:
		ubx("Iron", s, 1290 + k * 96, 1292 + k * 96, o1 - 20, o1, z0 + 156, z0 + 168, 0)
	var nb := r.randi_range(2, 4)
	for k in nb:
		_put(s, 1294, o1 - 12, z0 + 171 + k * 2.2, 0, -1, Small.bowl.bind("White", Vector3.ZERO, 0.07, 0.058))
	for k in r.randi_range(1, 3):
		_put(s, 1318 + k * 13, o1 - 12, z0 + 171, 0, -1, Small.jar.bind(Vector3.ZERO, 0.05, 0.17, ["Rice", "Caipo", "PaintRed"][k], "PlasticRed" if k % 2 else "Brass"))
	match hh:
		HH_ELDERLY:   # the clay pot for herbal medicine
			_put(s, 1382, o1 - 13, z0 + 171, 0, -1, Small.medicine_pot)
		HH_FAMILY:   # baby bottles, a rice cooker on the worktop
			for k in 2:
				_put(s, 1370 + k * 9, o1 - 12, z0 + 171, 0, -1, Small.baby_bottle.bind(Vector3.ZERO))
			_put(s, 1470, o1 - 24, zt + 4, 0, -1, Small.rice_cooker)
			_thing("RiceCooker", G(1457, UY(s, o1 - 38), zt + 4), G(1484, UY(s, o1 - 10), zt + 31))
		HH_MAHJONG:   # a tray of tea cups and the big thermos for the players
			ubx("RedWood", s, 1456, 1488, o0 + 16, o0 + 40, zt + 4, zt + 5.5, 0)
			for k in 4:
				_put(s, 1465 + (k % 2) * 14, o0 + 22 + (k / 2) * 12, zt + 5.5, 0, -1, Small.tea_cup.bind(Vector3.ZERO, 0.027))
			_put(s, 1380, o1 - 12, z0 + 171, 0, -1, Small.thermos)
		HH_PIECEWORK:   # stacked steel lunch boxes
			for k in 3:
				urbox("Steel", s, 1366, 1392, o1 - 22, o1 - 4, z0 + 171 + k * 6.2, z0 + 177 + k * 6.2, 2)
		HH_HOARDER:   # plastic bags of plastic bags
			for k in 3:
				_trash_bag(G(1450 + k * 17, UY(s, o0 - 16 - (k % 2) * 24), z0), 0.105 + 0.012 * (k % 2), ["PlasticPink", "PlasticRed", "White"][k])

# ---------------- households: what each family left behind ----------------

## A square dining table on four legs with four wooden chairs (the young family).
func _square_table(s: int, cx: float, co: float, z0: float, r: RandomNumberGenerator) -> void:
	var h := 37.0
	ubx("Wood", s, cx - h, cx + h, co - h, co + h, z0 + 72, z0 + 76)
	ubx("Wood", s, cx - h + 3, cx + h - 3, co - h + 3, co + h - 3, z0 + 66, z0 + 72, 0)
	for k in 4:
		var lx := cx + (h - 5.0) * (1.0 if k % 2 == 0 else -1.0)
		var lo := co + (h - 5.0) * (1.0 if k < 2 else -1.0)
		ubx("Wood", s, lx - 2.5, lx + 2.5, lo - 2.5, lo + 2.5, z0, z0 + 72, 0)
	world.col_box(L_WORLD, G(cx - h, UY(s, co - h), z0).min(G(cx + h, UY(s, co + h), z0 + 76)), G(cx - h, UY(s, co - h), z0).max(G(cx + h, UY(s, co + h), z0 + 76)))
	for k in 4:
		var a := k * PI * 0.5
		var d := Vector2(cos(a), sin(a))
		var px := cx + d.x * 52.0 + r.randf_range(-4, 4)
		var po := co + d.y * 52.0 + r.randf_range(-4, 4)
		if not uprop("PlasticChair", s, px - 21, px + 21, po - 21, po + 21, z0, -d.x, -d.y, 82):
			_chair(s, px, po, z0, -d)

## A full plastic rubbish bag tied at the neck, standing where it was put down (r: its half width,
## metres): a sagging body, the gathered neck, the knot and its two ears.
func _trash_bag(at: Vector3, r: float, key: String) -> void:
	var H := r * 2.5
	world.lathe(key, at, Vector3.UP, [[0.0, 0.0], [r * 0.72, 0.0], [r * 0.95, H * 0.08], [r, H * 0.3], [r * 0.93, H * 0.52],
		[r * 0.72, H * 0.72], [r * 0.36, H * 0.86], [r * 0.12, H * 0.93], [r * 0.09, H], [0.0, H]], 16)
	world.sphere(key, at + Vector3.UP * (H + r * 0.06), r * 0.14)
	for k: float in [-1.0, 1.0]:
		var e := Vector3(k * r * 0.32, r * 0.42, k * r * 0.1)
		world.cyl(key, at + Vector3.UP * (H + r * 0.05), at + Vector3.UP * (H + r * 0.05) + e, r * 0.06, 6)
	world.col_box(L_WORLD, at - Vector3(r * 0.8, 0, r * 0.8), at + Vector3(r * 0.8, H, r * 0.8))
	if things:
		things.add("TrashBag", AABB(at - Vector3(r, 0, r), Vector3(r * 2, H, r * 2)))

## A square wooden stool (四腳椅凳) centred on cx, co: a seat with its edges eased, an apron under
## it, four square legs and stretchers low down. h: the seat height, r: half its width (cm).
func _wood_stool(s: int, cx: float, co: float, z0: float, h: float, r: float, wood: String) -> void:
	urbox(wood, s, cx - r, cx + r, co - r, co + r, z0 + h - 3.0, z0 + h, 0.8, L_WORLD)
	var a := r - 2.0
	for k: float in [-1.0, 1.0]:
		ubx(wood, s, cx - a, cx + a, co + k * a - 1.0, co + k * a + 1.0, z0 + h - 8.0, z0 + h - 3.0, 0)
		ubx(wood, s, cx + k * a - 1.0, cx + k * a + 1.0, co - a, co + a, z0 + h - 8.0, z0 + h - 3.0, 0)
	for k in 4:
		var lx := cx + (a - 0.6) * (1.0 if k % 2 == 0 else -1.0)
		var lo := co + (a - 0.6) * (1.0 if k < 2 else -1.0)
		ubx(wood, s, lx - 1.6, lx + 1.6, lo - 1.6, lo + 1.6, z0, z0 + h - 3.0, 0)
	for k: float in [-1.0, 1.0]:
		ubx(wood, s, cx - a, cx + a, co + k * (a - 0.6) - 0.8, co + k * (a - 0.6) + 0.8, z0 + 12.0, z0 + 14.5, 0)
		ubx(wood, s, cx + k * (a - 0.6) - 0.8, cx + k * (a - 0.6) + 0.8, co - a, co + a, z0 + 17.0, z0 + 19.5, 0)
	world.col_box(L_WORLD, G(cx - r, UY(s, co - r), z0).min(G(cx + r, UY(s, co + r), z0 + h)), G(cx - r, UY(s, co - r), z0).max(G(cx + r, UY(s, co + r), z0 + h)))
	_thing("Stool", G(cx - r, UY(s, co - r), z0), G(cx + r, UY(s, co + r), z0 + h))

## A plain wooden chair facing dir (plan x, o).
## The red plastic stool every Taiwanese kitchen has: a square seat with a hole in it, four legs
## splayed out, a ring of stretchers low down. tipped: knocked over, lying on its side.
## The stool on its side in 2A, and the same stool standing (folk.gd: it gets up by itself).
var tipped_stool := {}

func stand_stool() -> void:
	for k in 2:
		(tipped_stool.nodes[k] as Node3D).visible = k == 1
		for b in tipped_stool.bodies[k]:
			(b as CollisionObject3D).collision_layer = L_WORLD if k == 1 else 0

func _plastic_stool(s: int, sx: float, so: float, z0: float, tipped: bool) -> void:
	if tipped and tipped_stool.is_empty() and z0 == FH and s == -1:
		tipped_stool = {"at": G(sx, UY(s, so), z0), "floor": 1, "nodes": [], "bodies": []}
		var whole := world
		for k in 2:
			world = MeshBuilder.new(lib)
			_plastic_stool(s, sx, so, z0, k == 0)
			var n := Node3D.new()
			n.name = "Stool%d" % k
			add_child(n)
			tipped_stool.nodes.append(n)
			tipped_stool.bodies.append(world.finalize(n))
			n.visible = k == 0
			if k == 1:
				for b in tipped_stool.bodies[1]:
					(b as CollisionObject3D).collision_layer = 0
		world = whole
		return
	if not tipped:
		urbox("PlasticRed", s, sx - 15, sx + 15, so - 15, so + 15, z0 + 41, z0 + 45, 2.0, L_WORLD)
		cy("Black", sx, UY(s, so), z0 + 45, sx, UY(s, so), z0 + 45.3, 2.6, 0, null, 12)   # the grip hole
		for cx in [-1.0, 1.0]:
			for co in [-1.0, 1.0]:
				cy("PlasticRed", sx + cx * 11, UY(s, so + co * 11), z0 + 41, sx + cx * 15.5, UY(s, so + co * 15.5), z0, 2.0, 0, null, 8)
		var ring := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
		for k in 4:
			var p0: Vector2 = ring[k] * 14.6
			var p1: Vector2 = ring[(k + 1) % 4] * 14.6
			cy("PlasticRed", sx + p0.x, UY(s, so + p0.y), z0 + 12, sx + p1.x, UY(s, so + p1.y), z0 + 12, 1.1, 0, null, 6)
		return
	# on its side: the seat stands up on one edge, the legs lie toward the room
	urbox("PlasticRed", s, sx + 18, sx + 22, so - 15, so + 15, z0, z0 + 30, 2.0, L_WORLD)
	for co in [-1.0, 1.0]:
		cy("PlasticRed", sx + 18, UY(s, so + co * 11), z0 + 4, sx - 23, UY(s, so + co * 15.5), z0 + 2.0, 2.0, 0, null, 8)
		cy("PlasticRed", sx + 18, UY(s, so + co * 11), z0 + 26, sx - 23, UY(s, so + co * 15.5), z0 + 30, 2.0, 0, null, 8)

func _chair(s: int, px: float, po: float, z0: float, dir: Vector2) -> void:
	ubx("Wood", s, px - 20, px + 20, po - 20, po + 20, z0 + 42, z0 + 45)
	for k in 4:
		var lx := px + 16.0 * (1.0 if k % 2 == 0 else -1.0)
		var lo := po + 16.0 * (1.0 if k < 2 else -1.0)
		ubx("Wood", s, lx - 1.8, lx + 1.8, lo - 1.8, lo + 1.8, z0, z0 + 42, 0)
	var bxp := px - dir.x * 18.0
	var bop := po - dir.y * 18.0
	var wx := 20.0 if absf(dir.x) < 0.5 else 2.0
	var wo := 20.0 if absf(dir.x) >= 0.5 else 2.0
	ubx("Wood", s, bxp - wx, bxp + wx, bop - wo, bop + wo, z0 + 62, z0 + 84, 0)
	for k in [-1.0, 1.0]:
		var sx: float = bxp + (k * 17.0 if absf(dir.x) < 0.5 else 0.0)
		var so: float = bop + (k * 17.0 if absf(dir.x) >= 0.5 else 0.0)
		ubx("Wood", s, sx - 1.8, sx + 1.8, so - 1.8, so + 1.8, z0 + 45, z0 + 84, 0)

## A child's school desk and chair against a wall, a schoolbag, homework.
func _school_desk(s: int, x0: float, x1: float, o0: float, o1: float, z0: float, fx: float, fo: float) -> void:
	# a student's desk: two drawers under the top, on four legs; the drawers face the chair
	var across := (o1 - o0) if absf(fx) > 0.5 else (x1 - x0)
	var deep := (x1 - x0) if absf(fx) > 0.5 else (o1 - o0)
	var kid := household(floor_at(z0 * 0.01 + 0.5), s) != HH_STUDENTS
	case_prop("Desk", {"name": "Desk", "w": across * 0.01 - 0.03, "h": 0.7, "d": deep * 0.01 - 0.025, "base": 0.58,
		"legs": true, "top": 0.02, "wood": "Wood", "trim": "WoodDark", "knob": "Chrome",
		"rows": [[1.0, ["drawer", "drawer"]]], "fill": ["homework", "crayons"] if kid else ["homework", "tools"],
		"says": [["抽屜裡是一本作業簿，名字的地方被橡皮擦擦破了。"], ["一盒用剩的蠟筆。黑色的那支用得最短。"]] if kid else
			[["抽屜裡是一疊講義，空白的地方寫滿了「聯考」兩個字。"], ["一支螺絲起子和一捲電線。還有一張寫給家裡的信，只寫了「爸媽：」。"]]},
		s, x0, x1, o0, o1, z0, -fx, -fo)
	var cxm := (x0 + x1) * 0.5 - fx * 45.0
	var com := (o0 + o1) * 0.5 - fo * 45.0
	if not uprop("DeskChair", s, cxm - 20, cxm + 20, com - 20, com + 20, z0, fx, fo, 80):
		_chair(s, cxm, com, z0, Vector2(fx, fo))
	var child := absf(fx) > 0.5      # the family's; the others are lodgers', a letter home half written
	# homework lying open on the desk, read from the chair
	_put(s, (x0 + x1) * 0.5 - fx * 6.0, (o0 + o1) * 0.5 - fo * 6.0, z0 + 70.0, -fx, -fo, Small.homework.bind("Homework" if child else "Letter"))
	_thing("homework" if child else "letter", G((x0 + x1) * 0.5 - 20, UY(s, (o0 + o1) * 0.5 - 20), z0 + 69), G((x0 + x1) * 0.5 + 20, UY(s, (o0 + o1) * 0.5 + 20), z0 + 73))
	# the satchel dropped beside the desk, clear of the chair and the drawers
	if absf(fx) > 0.5:
		_built("Schoolbag", s, x1 - 16, o1 + 13, z0, -fx, 0.25, Small.satchel)
	else:
		_built("Schoolbag", s, x1 + 20, o1 - 16, z0, 0.2, -fo, Small.satchel)

## A rubber ball and a tin lorry where a child left them.
func _toys(s: int, x: float, o: float, z0: float, r: RandomNumberGenerator) -> void:
	_built("ToyBall", s, x + r.randf_range(-20, 20), o + r.randf_range(-8, 8), z0, 1, r.randf_range(-1, 1), Small.ball)
	_built("ToyTruck", s, x + 46, o + 2, z0, 0.8, 0.55, Small.toy_truck)

## 家庭代工: a long table with two sewing machines, baskets of pieces, sacks of finished work.
func _work_table(s: int, x0: float, x1: float, o0: float, o1: float, z0: float, r: RandomNumberGenerator) -> void:
	ubx("Wood", s, x0, x1, o0, o1, z0 + 72, z0 + 75)
	for lx in [x0 + 3, x1 - 7]:
		for lo in [o0 + 3, o1 - 7]:
			ubx("Steel", s, lx, lx + 4, lo, lo + 4, z0, z0 + 72, 0)
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), z0 + 75)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), z0 + 75)))
	for k in 2:
		_sewing_machine(s, x0 + 35 + k * 75, (o0 + o1) * 0.5, z0 + 75)
		var sx := x0 + 35 + k * 75
		if not uprop("PlasticChair", s, sx - 21, sx + 21, o0 - 52, o0 - 10, z0, 0, 1, 80):
			cy("PlasticRed", sx, UY(s, o0 - 30), z0, sx, UY(s, o0 - 30), z0 + 45, 15, L_WORLD, null, 10)
	for k in 3:
		var bxp := x0 + 8 + k * 48.0
		var bk := uprop("Basket", s, bxp, bxp + 40, o1 + 10, o1 + 50, z0, 0, -1, 30, true, 1.3)
		if not bk:
			urbox("PlasticBlue", s, bxp, bxp + 40, o1 + 10, o1 + 46, z0, z0 + 28, 3, L_WORLD)
		# what is in it: finished shirts folded and stacked; cut cloth in a heap; cones of thread
		var at := _spot(s, bxp + 20, o1 + (30 if bk else 28), z0, 0, -1)
		if bk:
			var bb := _placed_bb(bk)
			at.origin = Vector3(bb.get_center().x, bb.position.y + 0.012, bb.get_center().z)
		world.place(at)
		var hb := (_placed_bb(bk).size.y if bk else 0.28)
		var hw := (minf(_placed_bb(bk).size.x, _placed_bb(bk).size.z) * 0.5 if bk else 0.17)
		match k:
			0:
				for q in 6:
					var fh := hb / 5.4
					world.folded(["ClothWhite", "ClothBlue", "ClothWhite", "ClothRose", "ClothBlue", "ClothWhite"][q], Vector3(0.004 * (q % 3), q * fh, 0.004 * ((q + 1) % 3)),
						Vector3(hw * 0.6, 0, 0), Vector3(0, 0, hw * 0.66), fh, q + 3, q == 5)
			1:
				for q in 6:
					var a := q * 2.1
					world.crumple(["ClothRed", "ClothBlue", "ClothCream", "ClothGreen", "ClothRose", "ClothWhite"][q],
						Vector3(cos(a) * hw * 0.27, hb * (0.42 if q < 3 else 0.62), sin(a) * hw * 0.27) if q < 5 else Vector3(0, hb * 0.72, 0), hw * 0.45, hb * 0.36, q * 11 + 2)
				world.soft("ClothCream", Vector3(0, 0, 0), Vector3(hw * 0.68, 0, 0), Vector3(0, 0, hw * 0.68), hb * 0.6, 4, 0.6)
			_:
				world.soft("ClothOlive", Vector3(0, 0, 0), Vector3(hw * 0.68, 0, 0), Vector3(0, 0, hw * 0.68), hb * 0.45, 9, 0.6)
				for q in 5:
					var a2 := q * TAU / 5.0 + 0.3
					Small.thread_cone(world, Vector3(cos(a2) * hw * 0.4, hb * 0.47, sin(a2) * hw * 0.4), ["PaintRed", "CurtainBlue", "PlasticYellow", "PaintWhite", "PlasticGreen"][q])
				Small.thread_cone(world, Vector3(-hw * 0.3, hb * 0.47 + 0.135, 0.0), "Black", Vector3(1, 0.05, 0.25))
		world.place(Transform3D.IDENTITY)
		if things and bk:
			things.relabel(bk, ["BasketCloth", "BasketScraps", "BasketThread"][k])
	# sacks of finished pieces waiting for the boss's scooter: in the corner past the altar,
	# off the path from the front door
	for k in 2:
		var px := x1 - 35.0 - k * 60.0
		if not uprop("TrashBag", s, px - 25, px + 25, UW - 60, UW - 14, z0, 0, -1, 60, true, 1.3):
			urbox("PaintWhite", s, px - 22, px + 22, UW - 58, UW - 16, z0, z0 + 55, 14, L_WORLD)

var quilts: Array = []         # the quilt of every bed, in the order they were made
var sewing_at: Array = []      # {at: Vector3, s, z0}
var shack_light: OmniLight3D
var spoken: Node3D             # spoken.gd: the things people talk about

## An old black sewing machine on the table top at z, its needle toward whoever sits there.
func _sewing_machine(s: int, x: float, o: float, z: float) -> void:
	_put(s, x, o, z, 0, -1, Small.sewing_machine)
	sewing_at.append({"at": G(x, UY(s, o), z), "s": s, "z0": z - 75.0})

## Students' room: a low folding table with instant noodles and a cup.
func _low_table(s: int, cx: float, co: float, z0: float, r: RandomNumberGenerator) -> void:
	ubx("Wood", s, cx - 32, cx + 32, co - 30, co + 30, z0 + 32, z0 + 35)
	for k in 4:
		var lx := cx + 27.0 * (1.0 if k % 2 == 0 else -1.0)
		var lo := co + 25.0 * (1.0 if k < 2 else -1.0)
		ubx("Steel", s, lx - 1.2, lx + 1.2, lo - 1.2, lo + 1.2, z0, z0 + 32, 0)
	world.col_box(L_WORLD, G(cx - 32, UY(s, co - 30), z0).min(G(cx + 32, UY(s, co + 30), z0 + 35)), G(cx - 32, UY(s, co - 30), z0).max(G(cx + 32, UY(s, co + 30), z0 + 35)))
	for k in 2:
		var nx := cx - 14 + k * 22 + r.randf_range(-3, 3)
		var no := co + r.randf_range(-10, 10)
		_put(s, nx, no, z0 + 35, 0.3, 1, Small.noodle_cup.bind(Vector3.ZERO, "PaintRed", k == 0))
	# floor cushions to sit on
	for k in 3:
		var a := k * 2.1 + 0.4
		urbox(["CurtainBlue", "Fabric", "CurtainGreen"][k], s, cx + cos(a) * 58 - 20, cx + cos(a) * 58 + 20, co + sin(a) * 58 - 20, co + sin(a) * 58 + 20, z0, z0 + 8, 3)

## A steel clothes rail with shirts on hangers.
func _clothes_rack(s: int, x0: float, x1: float, o: float, z0: float, r: RandomNumberGenerator) -> void:
	for x in [x0, x1]:
		cy("Chrome", x, UY(s, o), z0, x, UY(s, o), z0 + 150, 1.2, 0, null, 8)
		cy("Chrome", x, UY(s, o - 22), z0 + 1, x, UY(s, o + 22), z0 + 1, 1.2, 0, null, 8)
	cy("Chrome", x0, UY(s, o), z0 + 150, x1, UY(s, o), z0 + 150, 1.0, 0, null, 8)
	var n := 5 + r.randi() % 3
	for k in n:
		var x := x0 + 12 + (x1 - x0 - 24) * k / float(n - 1)
		# a wire hanger: hook over the rail, two shoulders, the bottom bar
		var zh := z0 + 140.0
		cy("Steel", x, UY(s, o), z0 + 150, x, UY(s, o), zh + 6, 0.35, 0, null, 4)
		cy("Steel", x, UY(s, o), zh + 6, x, UY(s, o - 20), zh, 0.35, 0, null, 4)
		cy("Steel", x, UY(s, o), zh + 6, x, UY(s, o + 20), zh, 0.35, 0, null, 4)
		cy("Steel", x, UY(s, o - 20), zh, x, UY(s, o + 20), zh, 0.35, 0, null, 4)
		var along := G(0, s, 0).normalized()   # the hanger spans across the rail
		if k % 3 == 2:
			# trousers folded over the hanger's bottom bar, both halves hanging
			garment("trousers_bar_%d" % (k % 2), G(x, UY(s, o), zh), along, ["denim", "slacks"][r.randi() % 2], _cloth_tint(r, true))
		else:
			garment("shirt_hanger_%d" % (r.randi() % 2), G(x, UY(s, o), zh + 6), along, "jersey", _cloth_tint(r, false))
	world.col_box(L_WORLD, G(x0, UY(s, o - 25), z0).min(G(x1, UY(s, o + 25), z0 + 150)), G(x0, UY(s, o - 25), z0).max(G(x1, UY(s, o + 25), z0 + 150)))

## A tower of see-through plastic drawers.
func _plastic_drawers(s: int, x0: float, x1: float, o0: float, o1: float, z0: float) -> void:
	for k in 4:
		var zb := z0 + k * 24.0
		urbox("PlasticBlue" if k % 2 == 0 else "PaintWhite", s, x0, x1, o0, o1, zb, zb + 23, 2, L_WORLD if k == 0 else 0)
		ubx("PaintWhite", s, x0 - 0.6, x0, o0 + 14, o1 - 14, zb + 10, zb + 14, 0)
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), z0 + 96)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), z0 + 96)))

## Boxes stacked along a wall, levels high, a little out of line like real stacks.
func _box_wall(s: int, x0: float, x1: float, o0: float, o1: float, z0: float, levels: int, r: RandomNumberGenerator) -> void:
	var along_o := (o1 - o0) > (x1 - x0)
	var L := (o1 - o0) if along_o else (x1 - x0)
	var n := int(L / 52.0)
	# their labels to the room: away from the wall they stand against
	var front := (1.0 if x0 < 100.0 else -1.0) if along_o else (1.0 if o0 < 225.0 else -1.0)
	for k in n:
		var z := z0
		for lv in levels:
			if lv > 0 and r.randf() < 0.3:
				break
			var hgt := r.randf_range(28, 44)
			var j := r.randf_range(-3, 3)
			var a0 := (o0 if along_o else x0) + k * 52.0 + j + 1
			if along_o:
				_put(s, (x0 + x1) * 0.5 + j * 0.5, a0 + 24, z, front, 0, Small.carton.bind(0.48, hgt * 0.01, (x1 - x0 - 2.0) * 0.01, k * 5 + lv + int(x0)))
			else:
				_put(s, a0 + 24, (o0 + o1) * 0.5 + j * 0.5, z, 0, front, Small.carton.bind(0.48, hgt * 0.01, (o1 - o0 - 2.0) * 0.01, k * 5 + lv + int(x0)))
			z += hgt
		if along_o:
			_thing("Box", G(x0, UY(s, o0 + k * 52.0), z0), G(x1, UY(s, o0 + k * 52.0 + 50), z))
		else:
			_thing("Box", G(x0 + k * 52.0, UY(s, o0), z0), G(x0 + k * 52.0 + 50, UY(s, o1), z))
		if along_o:
			world.col_box(L_WORLD, G(x0, UY(s, o0 + k * 52.0), z0).min(G(x1, UY(s, o0 + k * 52.0 + 50), z)), G(x0, UY(s, o0 + k * 52.0), z0).max(G(x1, UY(s, o0 + k * 52.0 + 50), z)))
		else:
			world.col_box(L_WORLD, G(x0 + k * 52.0, UY(s, o0), z0).min(G(x0 + k * 52.0 + 50, UY(s, o1), z)), G(x0 + k * 52.0, UY(s, o0), z0).max(G(x0 + k * 52.0 + 50, UY(s, o1), z)))

## Bundles of old newspapers tied with string, piled.
func _newspaper_bundles(s: int, x0: float, x1: float, o0: float, o1: float, z0: float, r: RandomNumberGenerator) -> void:
	var z := z0
	for k in 5:
		var j := r.randf_range(-5, 5)
		var bx0 := x0 + 5 + j
		var bo0 := o0 + 10 - j
		for q in 9:      # the folded edges of the papers, no two quite in line
			var e := r.randf_range(-0.6, 0.6)
			ubx("Paper" if q % 2 == 0 else "Linen", s, bx0 + e, bx0 + 40 + e, bo0 - e, bo0 + 56 - e * 0.5, z + q * 1.2222, z + (q + 1) * 1.2222 - 0.12, 0)
		ubx("Newspaper", s, bx0 + 0.5, bx0 + 39.5, bo0 + 0.5, bo0 + 55.5, z + 11, z + 11.2, 0)
		ubx("PaintWhite", s, bx0 + 18, bx0 + 20, bo0 - 0.3, bo0 + 56.3, z - 0.2, z + 11.4, 0)   # the string
		z += 11.0
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x0 + 52, UY(s, o0 + 72), z)), G(x0, UY(s, o0), z0).max(G(x0 + 52, UY(s, o0 + 72), z)))

## A steel bunk bed for two children: ladder at the foot, thin mattresses, a quilt each.
func _bunk(s: int, x0: float, x1: float, o0: float, o1: float, z0: float) -> void:
	for px in [x0 + 2, x1 - 2]:
		for po in [o0 + 2, o1 - 2]:
			cy("PlasticBlue", px, UY(s, po), z0, px, UY(s, po), z0 + 160, 2.2, 0, null, 10)
	for zz in [z0 + 28, z0 + 122]:
		for po in [o0 + 2, o1 - 2]:
			cy("PlasticBlue", x0 + 2, UY(s, po), zz, x1 - 2, UY(s, po), zz, 1.6, 0, null, 8)
		for px in [x0 + 2, x1 - 2]:
			cy("PlasticBlue", px, UY(s, o0 + 2), zz, px, UY(s, o1 - 2), zz, 1.6, 0, null, 8)
		ubx("Wood", s, x0 + 3, x1 - 3, o0 + 3, o1 - 3, zz, zz + 2, 0)
		var mcx := (x0 + x1) * 0.5
		var cyy := UY(s, (o0 + o1) * 0.5)
		sloft("Linen", [[zz + 2, mcx, cyy, (x1 - x0) * 0.5 - 5, (o1 - o0) * 0.5 - 5, 8.0], [zz + 11, mcx, cyy, (x1 - x0) * 0.5 - 5, (o1 - o0) * 0.5 - 5, 8.0], [zz + 12.5, mcx, cyy, (x1 - x0) * 0.5 - 8, (o1 - o0) * 0.5 - 8, 6.0]], false, 32)
		world.cap("Linen", pring(mcx, cyy, (x1 - x0) * 0.5 - 8, (o1 - o0) * 0.5 - 8, 6.0, zz + 12.5, 32), Vector3.UP)
		_thing("BedFrame", G(x0, UY(s, o0), zz), G(x1, UY(s, o1), zz + 30))
		var br := RandomNumberGenerator.new()
		br.seed = int(zz) + s
		bedding(s, mcx, (o0 + o1) * 0.5, zz + 12.9, (x1 - x0) * 0.5 - 5, (o1 - o0) * 0.5 - 5, "check" if zz > z0 + 100 else "huabu_blue", "stripe", 0 if zz > z0 + 100 else 1, br, false)
	# guard rail on the top bunk and the ladder at the foot
	for po in [o0 + 2, o1 - 2]:
		cy("PlasticBlue", x0 + 2, UY(s, po), z0 + 150, x1 - 40, UY(s, po), z0 + 150, 1.6, 0, null, 8)
	for k in 4:
		cy("PlasticBlue", x1 - 2, UY(s, o0 + 8), z0 + 40 + k * 26, x1 - 2, UY(s, o0 + 40), z0 + 40 + k * 26, 1.3, 0, null, 8)
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), z0 + 42)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), z0 + 42)))
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0 + 122).min(G(x1, UY(s, o1), z0 + 160)), G(x0, UY(s, o0), z0 + 122).max(G(x1, UY(s, o1), z0 + 160)))

## A mattress straight on the floor, with a straw mat and a pillow (students).
func _floor_mattress(s: int, x0: float, x1: float, o0: float, o1: float, z0: float) -> void:
	var mcx := (x0 + x1) * 0.5
	var cyy := UY(s, (o0 + o1) * 0.5)
	var ax := (x1 - x0) * 0.5
	var ay := (o1 - o0) * 0.5
	sloft("Linen", [[z0, mcx, cyy, ax, ay, 10.0], [z0 + 14, mcx, cyy, ax, ay, 10.0], [z0 + 16, mcx, cyy, ax - 2.5, ay - 2.5, 8.0]], false, 36)
	world.cap("Linen", pring(mcx, cyy, ax - 2.5, ay - 2.5, 8.0, z0 + 16, 36), Vector3.UP)
	world.cap("Straw", pring(mcx, cyy, ax - 6, ay - 6, 12.0, z0 + 16.3, 36), Vector3.UP)
	var fr := RandomNumberGenerator.new()
	fr.seed = int(z0) + s
	_thing("BedFrame", G(x0, UY(s, o0), z0), G(x1, UY(s, o1), z0 + 32))
	bedding(s, mcx, (o0 + o1) * 0.5, z0 + 16.2, ax, ay, "check", "stripe", 3, fr)
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), z0 + 16)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), z0 + 16)))

## The mahjong table: square, green felt with raised edges, the four walls of tiles, four stools.
func _mahjong_table(s: int, cx: float, co: float, z0: float, r: RandomNumberGenerator) -> void:
	var h := 44.0
	ubx("Wood", s, cx - h, cx + h, co - h, co + h, z0 + 70, z0 + 76)
	ubx("Felt", s, cx - h + 4, cx + h - 4, co - h + 4, co + h - 4, z0 + 76, z0 + 76.4, 0)
	for k in 4:
		var lx := cx + (h - 5.0) * (1.0 if k % 2 == 0 else -1.0)
		var lo := co + (h - 5.0) * (1.0 if k < 2 else -1.0)
		ubx("Wood", s, lx - 3, lx + 3, lo - 3, lo + 3, z0, z0 + 70, 0)
	world.col_box(L_WORLD, G(cx - h, UY(s, co - h), z0).min(G(cx + h, UY(s, co + h), z0 + 77)), G(cx - h, UY(s, co - h), z0).max(G(cx + h, UY(s, co + h), z0 + 77)))
	# a game left half played: four walls of tiles, a few face up in the middle
	for side in 4:
		var a := side * PI * 0.5
		var dv := Vector2(cos(a), sin(a))
		var pv := Vector2(-dv.y, dv.x)
		for k in 9:
			var c := Vector2(cx, co) + dv * 27.0 + pv * (k - 4) * 3.1
			var w := Vector2(1.5, 1.1) if absf(dv.x) > 0.5 else Vector2(1.1, 1.5)
			ubx("Ivory", s, c.x - w.y, c.x + w.y, c.y - w.x, c.y + w.x, z0 + 76.4, z0 + 78.4, 0)
			ubx("TileGreen", s, c.x - w.y, c.x + w.y, c.y - w.x, c.y + w.x, z0 + 78.4, z0 + 80.4, 0)
	for k in 7:
		var c2 := Vector2(cx, co) + Vector2(r.randf_range(-14, 14), r.randf_range(-14, 14))
		ubx("Ivory", s, c2.x - 1.5, c2.x + 1.5, c2.y - 1.1, c2.y + 1.1, z0 + 76.4, z0 + 77.6, 0)
	# at the seat nobody will own up to, a hand laid down face up: every tile of it a 白板, and all
	# the counting sticks of the other three
	for k in 14:
		var tx := cx - 14.0 + k * 2.3 + (1.2 if k == 13 else 0.0)
		ubx("Ivory", s, tx - 1.1, tx + 1.1, co + 32.6, co + 35.6, z0 + 77.2, z0 + 78.4, 0)
		ubx("TileGreen", s, tx - 1.1, tx + 1.1, co + 32.6, co + 35.6, z0 + 76.4, z0 + 77.2, 0)
	for k in 11:
		var hx := cx + 24.0 + (k % 4) * 1.5
		var hz := z0 + 76.4 + floorf(k / 4.0) * 0.5
		ubx(["PaintRed", "PaintWhite", "TileGreen"][k % 3], s, hx, hx + 1.0, co + 25.0 + (k * 7 % 5) * 0.3, co + 33.0 + (k * 7 % 5) * 0.3, hz, hz + 0.5, 0)
	for k in 4:
		var a2 := k * PI * 0.5 + r.randf_range(-0.15, 0.15)
		var sx := cx + cos(a2) * 62.0
		var so := co + sin(a2) * 62.0
		_wood_stool(s, sx, so, z0, 45.0, 16.0, "Wood" if k % 2 == 0 else "WoodDark")
	# a soft pack of 長壽 lying on the table: built to its real size (the model came out 3 cm)
	var px := cx + h - 14.0
	var po := co - h + 6.0
	_thing("Cigarettes", G(px, UY(s, po), z0 + 76), G(px + 8.7, UY(s, po + 5.7), z0 + 78.3))
	ubx("PaintWhite", s, px, px + 8.6, po, po + 5.6, z0 + 76, z0 + 78.2, 0)
	ubx("PaintRed", s, px + 5.6, px + 8.7, po - 0.1, po + 5.7, z0 + 76, z0 + 78.3, 0)

## What you hear in each flat: a dripping tap, a fan nobody switched off, a television, the mahjong table.
func _unit_sounds(f: int, s: int, t: int, z0: float) -> void:
	if (f + s) % 2 == 0 or f == 1:
		sound3d("Drip", G(1120, UY(s, 330), z0 + 60), -13.0, 8.0)
	if f == 2 and s == 1:
		sound3d("FanHum", G(300, UY(s, 230), z0 + FH - 50), -16.0, 8.0)
	if f == 1 and s == -1:
		# the CRT in 2F unit A was left on: snow on the screen, and a drama nobody is watching
		# (the screen, its glow and its hiss are eggs.gd's TV sets)
		tv_at = G(182, UY(s, 60), z0 + 100)
	if f == 2 and s == -1:
		# 3F unit A: behind the back bedroom wall, someone is still playing
		mahjong_at = G(1650, UY(s, 300), z0 + 90)
		sound3d("Mahjong", mahjong_at, -9.0, 11.0)

## Wooden bed frame, mattress, folded quilt and a pillow (sizes in cm, head end at x0).

# ---------------- bathroom fixtures and beds: turned and lofted, not boxes ----------------

## A ring of plan points round (cx, cy) at height z: a superellipse with half sizes ax, ay
## (exponent ex: 2 an ellipse, higher squarer), as Godot points.
func pring(cx: float, cy: float, ax: float, ay: float, ex: float, z: float, n: int = 28) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * i / n
		var c := cos(a); var sn := sin(a)
		var px := cx + ax * signf(c) * pow(absf(c), 2.0 / ex)
		var py := cy + ay * signf(sn) * pow(absf(sn), 2.0 / ex)
		out.append(G(px, py, z))
	return out

## Stack of rings, bottom to top: each section [z, cx, cy, ax, ay, ex].
func sloft(key: String, sections: Array, inward: bool = false, n: int = 28) -> Array:
	var P: Array = []
	for q in sections:
		P.append(pring(q[1], q[2], q[3], q[4], q[5], q[0], n))
	world.grid_surface(key, P, true, inward)
	return P

const Toilet := preload("res://scripts/toilet.gd")
var toilets: Array = []

## The toilet against the party wall (toilet.gd): water in it, and it flushes.
func _toilet(s: int, z0: float) -> void:
	var n := Toilet.new()
	n.name = "Toilet"
	n.building = self
	n.seat_key = "White" if int(absf(z0)) % 2 == 0 else "Black"
	var wall := UY(s, UW - 13.1)
	n.position = G(1205, wall, z0)
	n.rotation.y = atan2(-s, 0.0)
	add_child(n)
	toilets.append(n)
	if things:
		var a := G(1184, wall, z0)
		var c := G(1226, UY(s, UW - 81), z0 + 86)
		things.add("Toilet", AABB(a.min(c), (a - c).abs()), n)
	for q: Array in [[18.0, 0.0, 67.0, 0.0, 40.0], [21.0, 0.0, 20.0, 40.0, 78.0]]:
		var a := G(1205 - q[0], UY(s, UW - 13.0 - q[1]), z0 + q[3])
		var c := G(1205 + q[0], UY(s, UW - 13.0 - q[2]), z0 + q[4])
		world.col_box(L_WORLD, a.min(c), a.max(c))

## An enamelled tub across the end of the bathroom: rounded apron, a rim you could sit on,
## the basin sloping up at the back, chrome taps and spout on the wall, the drain and its chain.
func _bathtub(s: int, z0: float) -> void:
	var cx := 1055.0
	var co := 343.0
	var cyy := UY(s, co)
	sloft("White", [[z0, cx, cyy, 34.0, 92.0, 8.0], [z0 + 52, cx, cyy, 35.0, 93.0, 8.0], [z0 + 55, cx, cyy, 35.0, 93.0, 8.0]])
	var ro := pring(cx, cyy, 35.0, 93.0, 8.0, z0 + 55, 36)
	var ri := pring(cx, cyy, 29.0, 86.0, 5.0, z0 + 55, 36)
	world.grid_surface("White", [ri, ro], true, false)
	# the basin: deeper at the drain end, a sloped back at the other
	var secs := []
	for k in 6:
		var t := float(k) / 5.0
		var z := z0 + 9.0 + 46.0 * t
		var ax := lerpf(20.0, 29.0, pow(t, 0.6))
		var ay := lerpf(66.0, 86.0, pow(t, 0.8))
		var shift := s * lerpf(-12.0, 0.0, pow(t, 0.7))   # bottom sits toward the drain (the far wall)
		secs.append([z, cx, cyy - shift, ax, ay, lerpf(3.2, 5.0, t)])
	sloft("White", secs, true, 36)
	world.cap("White", pring(cx, cyy + s * 12.0, 20.0, 66.0, 3.2, z0 + 9.0, 36), Vector3.UP)
	var dr := UY(s, co + 62.0)
	cy("Steel", cx, dr, z0 + 9.05, cx, dr, z0 + 9.4, 3.2, 0, null, 16)
	cy("Black", cx, dr, z0 + 9.3, cx, dr, z0 + 9.5, 2.2, 0, null, 12)
	for k in 9:
		sp("Steel", cx + 2.0 + k * 1.8, UY(s, co + 62.0 + k * 0.6), z0 + 9.6 + k * 4.6, 0.45)
	# taps and spout on the end wall
	var wo := UY(s, UW - 13.0)
	for k in [-1.0, 1.0]:
		var tx: float = cx + k * 12.0
		cy("Steel", tx, wo, z0 + 72, tx, UY(s, UW - 18.0), z0 + 72, 1.3, 0, null, 12)
		world.lathe("Steel", G(tx, UY(s, UW - 18.0), z0 + 72), G(0, -s, 0).normalized(),
			[[0.0, 0.0], [0.024, 0.0], [0.026, 0.01], [0.018, 0.02], [0.0, 0.022]], 6)
		sp("White" if k < 0.0 else "PlasticRed", tx, UY(s, UW - 20.3), z0 + 72, 0.7)
	cy("Steel", cx, wo, z0 + 64, cx, UY(s, UW - 24.0), z0 + 64, 1.6, 0, null, 14)
	cy("Steel", cx, UY(s, UW - 24.0), z0 + 64, cx, UY(s, UW - 24.0), z0 + 60, 1.4, 0, null, 14)
	world.col_box(L_WORLD, G(cx - 35, UY(s, co - 93), z0).min(G(cx + 35, UY(s, co + 93), z0 + 55)), G(cx - 35, UY(s, co - 93), z0).max(G(cx + 35, UY(s, co + 93), z0 + 55)))

## The tiled bath tank: a cement tank faced with mosaic in the corner of the bathroom, full of still water,
## a red scoop floating on it, the tap over it, a plastic stool and a basin to wash at.
func _tile_tank(s: int, z0: float) -> void:
	var x0 := 1014.0
	var x1 := 1092.0
	var o0 := 334.0
	var o1 := UW - 12.0
	var top := z0 + 72.0
	ubx("Mosaic", s, x0, x1, o0, o0 + 8, z0, top)
	ubx("Mosaic", s, x0, x0 + 8, o0, o1, z0, top)
	ubx("Mosaic", s, x1 - 8, x1, o0, o1, z0, top)
	ubx("Mosaic", s, x0 + 8, x1 - 8, o0 + 8, o1, z0, z0 + 10)
	ubx("Concrete", s, x0 - 1, x1 + 1, o0 - 1, o0 + 9, top, top + 2, 0)        # the worn cement rim
	ubx("Concrete", s, x0 - 1, x0 + 9, o0 - 1, o1, top, top + 2, 0)
	ubx("Concrete", s, x1 - 9, x1 + 1, o0 - 1, o1, top, top + 2, 0)
	ubx("Glass", s, x0 + 8, x1 - 8, o0 + 8, o1, top - 9, top - 8.6, 0)          # the water
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), top + 2)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), top + 2)))
	# the water scoop: a bowl and its handle, floating
	var sx := 1046.0
	var so := 384.0
	world.lathe("PlasticRed", G(sx, UY(s, so), top - 14), Vector3.UP, [[0.0, 0.0], [0.05, 0.0], [0.075, 0.03], [0.08, 0.06], [0.074, 0.06], [0.068, 0.034], [0.0, 0.006]], 18)
	cy("PlasticRed", sx + 7, UY(s, so), top - 8.5, sx + 24, UY(s, so - 4), top - 6.5, 1.3, 0, null, 8)
	# the tap over it on the end wall
	var wo := UY(s, UW - 13.0)
	cy("Steel", 1070, wo, z0 + 100, 1070, UY(s, UW - 24.0), z0 + 100, 1.4, 0, null, 12)
	cy("Steel", 1070, UY(s, UW - 24.0), z0 + 100, 1070, UY(s, UW - 24.0), z0 + 94, 1.2, 0, null, 12)
	sp("PlasticRed", 1070, UY(s, UW - 16.0), z0 + 104, 1.6)
	# where you sat to wash: a low stool and a basin on the floor beside the tank
	urbox("PlasticBlue", s, 1040, 1066, 280, 306, z0 + 22, z0 + 25, 2.0, L_WORLD)
	for cx: float in [1043.0, 1063.0]:
		for co: float in [283.0, 303.0]:
			cy("PlasticBlue", cx, UY(s, co), z0, cx, UY(s, co), z0 + 22, 1.4, 0, null, 6)
	world.lathe("PlasticYellow", G(1082, UY(s, 290), z0), Vector3.UP, [[0.0, 0.0], [0.13, 0.0], [0.2, 0.1], [0.205, 0.11], [0.19, 0.11], [0.0, 0.012]], 20)

## A wall-hung basin under the mirror, on two iron brackets, with one chrome tap.
func _basin(s: int, z0: float) -> void:
	var cx := 1210.0
	var cyy := UY(s, 158.0)
	sloft("White", [[z0 + 70, cx, cyy, 15.0, 11.0, 2.4], [z0 + 78, cx, cyy, 22.0, 17.0, 2.6], [z0 + 85, cx, cyy, 26.0, 21.0, 2.8], [z0 + 88, cx, cyy, 26.0, 21.0, 2.8]])
	world.cap("White", pring(cx, cyy, 15.0, 11.0, 2.4, z0 + 70), Vector3.DOWN)
	world.grid_surface("White", [pring(cx, cyy + s * 1.0, 22.5, 17.5, 2.8, z0 + 88), pring(cx, cyy, 26.0, 21.0, 2.8, z0 + 88)], true, false)
	sloft("White", [[z0 + 74, cx, cyy + s * 2.0, 5.0, 4.0, 2.0], [z0 + 80, cx, cyy + s * 1.5, 15.0, 11.0, 2.2], [z0 + 88, cx, cyy + s * 1.0, 22.5, 17.5, 2.8]], true)
	world.cap("Steel", pring(cx, cyy + s * 2.0, 2.0, 2.0, 2.0, z0 + 74.3, 12), Vector3.UP)
	for k in [-1.0, 1.0]:
		bx("Iron", cx + k * 14 - 1, cx + k * 14 + 1, UY(s, 133), UY(s, 160), z0 + 68, z0 + 70, 0)
	var tb := UY(s, 140.0)
	cy("Steel", cx, UY(s, 132.5), z0 + 96, cx, tb, z0 + 96, 1.2, 0, null, 12)
	cy("Steel", cx, tb, z0 + 96, cx, tb, z0 + 89, 1.0, 0, null, 12)
	cy("Steel", cx, tb, z0 + 96, cx, UY(s, 147.0), z0 + 93, 0.8, 0, null, 10)
	world.lathe("Steel", G(cx, tb, z0 + 99), Vector3.UP, [[0.0, 0.0], [0.022, 0.0], [0.022, 0.008], [0.008, 0.02], [0.0, 0.021]], 6)
	cy("Steel", cx, UY(s, 160.0), z0, cx, UY(s, 160.0), z0 + 70, 1.6, 0, null, 10)   # the trap and waste pipe
	world.col_box(L_WORLD, G(cx - 26, UY(s, 133), z0 + 68).min(G(cx + 26, UY(s, 180), z0 + 89)), G(cx - 26, UY(s, 133), z0 + 68).max(G(cx + 26, UY(s, 180), z0 + 89)))

func _bed(s: int, x0: float, x1: float, o0: float, o1: float, z0: float, quilt: String, wall_o1: bool = true) -> void:
	# drawn head-at-x0 below, then mirrored so the head sits at x1, against the end wall
	var SX := x0 + x1
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3(x0, o0, z0))
	var wood := "RedWood" if r.randf() < 0.5 else "Wood"
	var oc := (o0 + o1) * 0.5
	var hw := (o1 - o0) * 0.5
	# turned posts: tall at the head, short at the foot
	for px in [x0 + 3.5, x1 - 3.5]:
		var tall: bool = px < (x0 + x1) * 0.5
		var top := 96.0 if tall else 58.0
		for po in [o0 + 3.5, o1 - 3.5]:
			world.lathe(wood, G(SX - px, UY(s, po), z0), Vector3.UP, [[0.0, 0.0], [0.034, 0.0], [0.034, 0.05], [0.028, 0.07],
				[0.028, (top - 12.0) * 0.01], [0.034, (top - 9.0) * 0.01], [0.034, (top - 6.0) * 0.01], [0.022, (top - 3.0) * 0.01],
				[0.026, (top - 1.0) * 0.01], [0.0, top * 0.01]], 14)
	# side rails and end rails
	for po in [o0 + 1.5, o1 - 5.5]:
		ubx(wood, s, SX - (x1 - 7), SX - (x0 + 7), po, po + 4, z0 + 16, z0 + 30, 0)
	ubx(wood, s, SX - (x1 - 1.5), SX - (x1 - 5.5), o0 + 7, o1 - 7, z0 + 16, z0 + 30, 0)
	# headboard: two rails and a sunk panel; a lower footboard
	ubx(wood, s, SX - (x0 + 5.5), SX - (x0 + 1.5), o0 + 7, o1 - 7, z0 + 30, z0 + 36, 0)
	ubx(wood, s, SX - (x0 + 5.5), SX - (x0 + 1.5), o0 + 7, o1 - 7, z0 + 84, z0 + 91, 0)
	ubx(wood, s, SX - (x0 + 4.5), SX - (x0 + 2.5), o0 + 7, o1 - 7, z0 + 36, z0 + 84, 0)
	for k in 3:
		var pc := o0 + 7 + (o1 - o0 - 14) * (k + 0.5) / 3.0
		ubx(wood, s, SX - (x0 + 5.3), SX - (x0 + 4.5), pc - (o1 - o0 - 26) / 6.0, pc + (o1 - o0 - 26) / 6.0, z0 + 42, z0 + 78, 0)
	ubx(wood, s, SX - (x1 - 1.5), SX - (x1 - 5.5), o0 + 7, o1 - 7, z0 + 30, z0 + 50, 0)
	# slats under the mattress
	for k in 7:
		var sx := x0 + 14 + (x1 - x0 - 28) * k / 6.0
		ubx("Wood", s, SX - (sx + 4), SX - (sx - 4), o0 + 5, o1 - 5, z0 + 27, z0 + 29, 0)
	# mattress, soft edges
	var mx0 := x0 + 6.0
	var mx1 := x1 - 6.0
	var mcx := SX - (mx0 + mx1) * 0.5
	var mhx := (mx1 - mx0) * 0.5
	var cyy := UY(s, oc)
	sloft("Linen", [[z0 + 29, mcx, cyy, mhx - 1.0, hw - 4.0, 9.0], [z0 + 31, mcx, cyy, mhx, hw - 3.0, 10.0],
		[z0 + 41, mcx, cyy, mhx, hw - 3.0, 10.0], [z0 + 43.0, mcx, cyy, mhx - 1.2, hw - 4.2, 8.0], [z0 + 43.4, mcx, cyy, mhx - 4.0, hw - 7.0, 6.0]], false, 40)
	world.cap("Linen", pring(mcx, cyy, mhx - 4.0, hw - 7.0, 6.0, z0 + 43.4, 40), Vector3.UP)
	bedding(s, mcx, oc, z0 + 43.8, mhx, hw - 3.0, quilt, "stripe" if r.randf() < 0.6 else "check", r.randi() % 3, r, true, wall_o1)
	_thing("BedFrame", G(x0, UY(s, o0), z0 + 20), G(x1, UY(s, o1), z0 + 62))
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x1, UY(s, o1), z0 + 44)), G(x0, UY(s, o0), z0).max(G(x1, UY(s, o1), z0 + 44)))
	world.col_box(L_WORLD, G(x0, UY(s, o0), z0).min(G(x0 + 6, UY(s, o1), z0 + 92)), G(x0, UY(s, o0), z0).max(G(x0 + 6, UY(s, o1), z0 + 92)))

# ---------------- roof: penthouse, water tanks, the additions ----------------

func build_roof() -> void:
	var rz := floors * FH
	for s in [-1, 1]:
		ubx("Plaster", s, 0, DEPTH, 0, UW, rz - 15, rz - 2)
		ubx("Concrete", s, 0, DEPTH, 0, UW, rz - 2, rz)
		# parapets
		wall_y("Concrete", 0, 12, UY(s, 0), UY(s, UW), rz, rz + 110, [], floors)
		wall_y("Concrete", DEPTH - 12, DEPTH, UY(s, 0), UY(s, UW), rz, rz + 110, [], floors)
		wall_x("Concrete", UY(s, UW - 12), UY(s, UW), 12, DEPTH - 12, rz, rz + 110, [], floors)
		wall_x("Concrete", UY(s, 0), UY(s, 12), 12, 288, rz, rz + 110, [], floors)
		wall_x("Concrete", UY(s, 0), UY(s, 12), 812, DEPTH - 12, rz, rz + 110, [], floors)
		# penthouse side walls with doors out onto the roof, in line with the stairwell walls below
		# (they used to stand 12 cm inside the stair void and cut the top off the 4F landing mirror)
		wall_x("PlasterGreen", UY(s, 0), UY(s, 12), 288, 812, rz, rz + 260, [[310.0, 390.0, rz, rz + 210]], floors)
		add_door("Iron", 310, UY(s, 6), rz, 0.0, 80, 208, 4, 85.0 * s, false, -1, false)
	wall_y("PlasterGreen", 288, 300, -SH - 12, SH + 12, rz - 15, rz + 260, [[-80.0, 80.0, rz + 120, rz + 220]], floors)
	bars(292, 296, -80, 80, rz + 120, rz + 220, false)
	# the top flight has no flight above it: a parapet round the stair void, so the roof landing
	# has an edge you can't step off (the walk test found you could, onto the stairs below)
	wall_y("Plaster", 400, 410, -SH, -6, rz - 15, rz + 95, [], floors)
	wall_x("Plaster", -6, 6, 400, 700, rz, rz + 95, [], floors)
	cy("Wood", 405, -SH + 4, rz + 98, 405, -8, rz + 98, 3.0)
	wall_y("PlasterGreen", 800, 812, -SH - 12, SH + 12, rz - 15, rz + 260, [], floors)
	bx("Concrete", 280, 820, -SH - 20, SH + 20, rz + 260, rz + 276)
	tube(350, 0, rz + 248, 0.4)
	# the anti-copy marks (tools/make_marks.py): spray paint on the penthouse wall
	decal("T_Mark_Roof.png", 800, -60, rz + 150, Vector3(-1, 0, 0), 180, 90, 0.9, true)
	# stainless water tanks (不鏽鋼水塔) on the penthouse
	for p in [[420.0, -70.0], [570.0, 70.0], [720.0, -70.0]]:
		for k in 4:
			var lx: float = p[0] + (-40 if k < 2 else 40)
			var ly: float = p[1] + (-40 if k % 2 == 0 else 40)
			bx("Iron", lx - 3, lx + 3, ly - 3, ly + 3, rz + 276, rz + 320)
		cy("Steel", p[0], p[1], rz + 320, p[0], p[1], rz + 450, 55, L_WORLD, null, 18)
		cy("Steel", p[0], p[1], rz + 450, p[0], p[1], rz + 462, 20, 0, null, 12)
	cy("Iron", 760, 100, rz + 276, 760, 100, rz + 520, 2)
	cy("Iron", 740, 60, rz + 500, 780, 140, rz + 500, 1.2)
	cy("Iron", 745, 70, rz + 470, 775, 130, rz + 470, 1.2)
	# unit B side: laundry, plants, the old tin addition that everyone knows about
	var ys := 1
	cy("Iron", 120, UY(ys, 120), rz, 120, UY(ys, 120), rz + 180, 2.5)
	cy("Iron", 520, UY(ys, 120), rz, 520, UY(ys, 120), rz + 180, 2.5)
	cy("Rubber", 120, UY(ys, 120), rz + 178, 520, UY(ys, 120), rz + 178, 0.6)
	# laundry on the line: cloth-simulated towels, shirts pegged by the hem, trousers by the waist
	var yl := UY(ys, 120)
	var lr := RandomNumberGenerator.new()
	lr.seed = 7177
	for k in 6:
		var cx := 160.0 + k * 60.0
		var at := G(cx, yl, rz + 178)
		var peg_x: Array = [-14.0, 14.0]
		if k % 3 == 1:   # a towel folded over the line
			garment("towel_line_%d" % (k % 2), at, G(1, 0, 0).normalized(), "terry", _cloth_tint(lr, false))
			peg_x = [0.0]
		elif k % 3 == 2:
			garment("trousers_peg_%d" % (k % 2), at, G(1, 0, 0).normalized(), ["denim", "slacks"][k % 2], _cloth_tint(lr, true))
			peg_x = [-17.0, 17.0]
		else:
			garment("shirt_peg_%d" % (k % 2), at, G(1, 0, 0).normalized(), "jersey", _cloth_tint(lr, false))
			peg_x = [-15.0, 15.0]
		for px: float in peg_x:
			bx("PlasticRed" if k % 2 == 0 else "PlasticBlue", cx + px - 1, cx + px + 1, UY(ys, 118.6), UY(ys, 121.4), rz + 172, rz + 182, 0)   # clothes pegs
	for k in 5:
		pot_plant(60.0 + k * 55.0, UY(ys, UW - 45), rz)
	# 金爐: the can paper money is burnt in, holes punched round its foot, ash and a sheet left in it
	world.lathe("Iron", G(470, UY(ys, 340), rz), Vector3.UP, [[0.21, 0.0], [0.215, 0.01], [0.215, 0.2], [0.221, 0.205], [0.221, 0.215], [0.215, 0.22], [0.225, 0.6], [0.232, 0.61], [0.232, 0.625],
		[0.222, 0.625], [0.21, 0.24], [0.0, 0.24]], 28)
	for k in 9:
		var ga := k * TAU / 9.0
		var gd := Vector3(cos(ga), 0, sin(ga))
		world.lathe("Black", G(470, UY(ys, 340), rz + 11) + gd * 0.2145, gd, [[0.024, 0.0], [0.024, 0.0012], [0.0, 0.0014]], 14)
	world.lathe("Rubber", G(470, UY(ys, 340), rz + 24.5), Vector3.UP, [[0.208, 0.0], [0.13, 0.03], [0.05, 0.045], [0.0, 0.05]], 20)
	world.soft("PaintYellow", G(476, UY(ys, 336), rz + 28.5), Vector3(0.05, 0.004, 0.02), Vector3(-0.02, 0, 0.05), 0.003, 3, 0.4)
	world.col_box(L_WORLD, G(470, UY(ys, 340), rz) - Vector3(0.22, 0, 0.22), G(470, UY(ys, 340), rz) + Vector3(0.22, 0.62, 0.22))
	_thing("BurnCan", G(446, UY(ys, 316), rz), G(494, UY(ys, 364), rz + 64))
	uprop("PlasticChair", ys, 370, 430, 290, 350, rz, -1, 0, 85)
	uprop("Jerrycan", ys, 560, 590, 380, 420, rz, -1, 0, 45, true, 1.0)
	uprop("WateringCan", ys, 330, 372, UW - 70, UW - 30, rz, 1, 0.3, 32, false, 1.2)
	uprop("Bucket", ys, 430, 462, 380, 414, rz, 0, 1, 30, false, 1.2)
	# unit A side, before the additions start: what the builders left behind
	uprop("Drum", -1, 40, 100, 360, 420, rz, 1, 0, 90)
	uprop("Tyre", -1, 120, 190, 370, 432, rz, 0, -1, 64, false)
	var bag := uprop("CementBag", -1, 205, 265, 380, 430, rz, 1, 0, 20, false)
	if bag:
		_solid(bag)   # the second bag lies on the first, so the first has to be something to lie on
		uprop("CementBag", -1, 205, 265, 380, 430, top_of(bag, rz + 14), 0.9, 0.3, 20, false)
	uprop("Rack", -1, 40, 160, 30, 75, rz, 0, 1, 180)
	sound3d("Pump", G(570, 70, rz + 300), -15.0, 14.0)
	sound3d("Wind", G(1100, UY(1, 225), rz + 160), -9.0, 26.0)
	sound3d("Wind", G(300, UY(-1, 225), rz + 160), -11.0, 22.0)
	var tb := [[600.0, 1700.0, 30.0, 420.0]]
	for r in tb:
		var x0: float = r[0]; var x1: float = r[1]; var o0: float = r[2]; var o1: float = r[3]
		var rng_shack := RandomNumberGenerator.new()
		rng_shack.seed = 41
		wall_y("TinBlue", x0, x0 + 4, UY(ys, o0), UY(ys, o1), rz, rz + 240, [[UY(ys, 150), UY(ys, 230), rz, rz + 205]], -1, L_WORLD)
		wall_y("TinBlue", x1 - 4, x1, UY(ys, o0), UY(ys, o1), rz, rz + 240, [], -1, L_WORLD)
		wall_x("TinBlue", UY(ys, o0), UY(ys, o0 + 4), x0, x1, rz, rz + 240, [], -1, L_WORLD)
		wall_x("TinBlue", UY(ys, o1 - 4), UY(ys, o1), x0, x1, rz, rz + 240, [[900.0, 1000.0, rz + 110, rz + 180]], -1, L_WORLD)
		# its door, a tin sheet on a wooden frame, and a window with bars where the hole was cut
		bx("Wood", x0 - 2, x0 + 6, UY(ys, 144) if ys > 0 else UY(ys, 236), UY(ys, 150.4) if ys > 0 else UY(ys, 229.6), rz, rz + 210)
		bx("Wood", x0 - 2, x0 + 6, UY(ys, 229.6) if ys > 0 else UY(ys, 150.4), UY(ys, 236) if ys > 0 else UY(ys, 144), rz, rz + 210)
		bx("Wood", x0 - 2, x0 + 6, minf(UY(ys, 144), UY(ys, 236)), maxf(UY(ys, 144), UY(ys, 236)), rz + 204.4, rz + 212)
		add_door("TinBlue", x0 - 1, UY(ys, 150), rz, 90.0 * ys, 80, 203, 3, 80.0, false, -1, false)
		var wy := UY(ys, o1 - 2)
		for wz in [rz + 106.0, rz + 179.4]:
			bx("Wood", 896, 1004, wy - 3, wy + 3, wz, wz + 5)
		for wx in [896.0, 999.0]:
			bx("Wood", wx, wx + 5, wy - 3, wy + 3, rz + 106, rz + 185)
		bars(900, 1000, wy, wy, rz + 110, rz + 180, true)
		ubx("TinBlue", ys, x0 - 20, x1 + 20, o0 - 15, o1 + 15, rz + 240, rz + 246)
		_bed(ys, x0 + 60, x0 + 254, o0 + 20, o0 + 114, rz, "huabu", false)
		_box_wall(ys, x1 - 210, x1 - 104, o1 - 60, o1 - 12, rz, 2, rng_shack)
		# where someone sat and wrote: a plank table with his papers on it (papers.gd), chairs, the
		# old time clock from the site hut nailed up behind, one card left in the rack
		_square_table(ys, x0 + 520, 318, rz, rng_shack)
		_put(ys, x0 + 520, o1 - 4, rz + 150, 0, -1, Small.time_clock)
		_thing("TimeClock", G(x0 + 506, UY(ys, o1 - 14), rz + 134), G(x0 + 534, UY(ys, o1 - 4), rz + 172))
		var gm := lib.unique_glow("GlowWarm")
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.045; sm.height = 0.09; sm.radial_segments = 10; sm.rings = 6
		bulb.mesh = sm
		bulb.material_override = gm
		bulb.position = G(x0 + 300, UY(ys, 225), rz + 200)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bulb)
		cy("Rubber", x0 + 300, UY(ys, 225), rz + 205, x0 + 300, UY(ys, 225), rz + 240, 0.4)
		shack_light = omni(G(x0 + 300, UY(ys, 225), rz + 190), Color(1.0, 0.72, 0.45), 0.9, 6.0, true, 0.3, gm)
		if not mobile:
			sound3d("Whisper", G(x0 + 500, UY(ys, 225), rz + 120), -14.0, 8.0)

	# unit A side: the modules that grow one per night. The last one is the newest room.
	var ya := -1
	var n := 0
	for a in anomalies:
		if not a.final:
			n += 1
	n = maxi(n, 1)
	var start := 450.0
	var L := (DEPTH - 40.0 - start) / n
	for m in n:
		var mod := Node3D.new()
		mod.name = "Growth_%d" % m
		add_child(mod)
		var b := MeshBuilder.new(lib)
		var x0 := start + m * L
		var x1 := x0 + L - 12.0
		var o0 := 30.0
		var o1 := 290.0
		var h := 228.0 + m * 7.0
		var last := m == n - 1
		growth_rects.append([x0, x1, o0, o1, ya])
		var skin := "Plaster" if last else ("TinBlue" if m % 2 == 0 else "TinGreen")
		ubx("Concrete", ya, x0 + 0.5, x1 - 0.5, o0 + 0.5, o1 - 0.5, rz, rz + 6, L_WORLD, b)
		wall_y(skin, x0, x0 + 5, UY(ya, o0), UY(ya, o1), rz, rz + h, [], -1, L_WORLD, b)
		wall_y(skin, x1 - 5, x1, UY(ya, o0), UY(ya, o1), rz, rz + h, [], -1, L_WORLD, b)
		wall_x(skin, UY(ya, o0), UY(ya, o0 + 5), x0, x1, rz, rz + h, [], -1, L_WORLD, b)
		ubx("TinBlue" if m % 2 == 0 else "TinGreen", ya, x0 - 15, x1 + 15, o0 - 12, o1 + 25, rz + h, rz + h + 5, L_WORLD, b)
		if not last:
			wall_x(skin, UY(ya, o1 - 5), UY(ya, o1), x0, x1, rz, rz + h, [], -1, L_WORLD, b)
			var mid := (x0 + x1) * 0.5
			# a real door on every add-on: iron frame, the leaf, a knob, a padlocked hasp, a plate
			var df := UY(ya, o1 + 0.5)
			var dk := ("RedWood" if m % 3 == 0 else ("Iron" if m % 3 == 1 else "Wood"))
			bx("Iron", mid - 46, mid - 40, UY(ya, o1 - 1), UY(ya, o1 + 4), rz, rz + 212, L_WORLD, b)
			bx("Iron", mid + 40, mid + 46, UY(ya, o1 - 1), UY(ya, o1 + 4), rz, rz + 212, L_WORLD, b)
			bx("Iron", mid - 46, mid + 46, UY(ya, o1 - 1), UY(ya, o1 + 4), rz + 205, rz + 212, L_WORLD, b)
			bx(dk, mid - 40, mid + 40, df, UY(ya, o1 + 3), rz + 2, rz + 205, L_WORLD, b)
			for zz in [rz + 50.0, rz + 150.0]:
				bx(dk, mid - 36, mid + 36, UY(ya, o1 + 3), UY(ya, o1 + 3.6), zz, zz + 40, 0, b)   # raised panels
			cy("Brass", mid + 30, UY(ya, o1 + 3), rz + 100, mid + 30, UY(ya, o1 + 7), rz + 100, 2.2, 0, b, 10)
			bx("Steel", mid + 22, mid + 28, UY(ya, o1 + 3), UY(ya, o1 + 4.5), rz + 112, rz + 126, 0, b)
			bx("Brass", mid + 21, mid + 29, UY(ya, o1 + 4.5), UY(ya, o1 + 7.5), rz + 104, rz + 112, 0, b)   # the padlock
			b.quad("Doorplate", G(mid, UY(ya, o1 + 3.8), rz + 178), 0.26, 0.13, yaw_dir(-90.0))
			if m % 2 == 0:
				Chun.pair(b, "ChunlianOld", (m / 2) % Chun.DOOR_PAIRS, G(mid, UY(ya, o1 + 0.8), rz + 138), 1.16, 0.15, yaw_dir(-90.0))
			bx("Concrete", mid - 50, mid + 50, UY(ya, o1), UY(ya, o1 + 22), rz, rz + 8, L_WORLD, b)   # door step
			if m % 2 == 1:
				b.quad("WindowDim", G(mid + 70, UY(ya, o1 + 0.8), rz + 150), 0.5, 0.4, yaw_dir(-90.0 * ya * -1.0 + 0.0))
		b.finalize(mod)
		if last:
			# the newest room: plaster, not tin, with a door plate already up. Its street-side wall is the last anomaly.
			var a := {"floor": floors, "type": -1, "note": "", "marked": false, "cleared": false, "final": true}
			var wn := Node3D.new()
			wn.name = "Anomaly_final"
			mod.add_child(wn)
			var wb := MeshBuilder.new(lib)
			ubx("Plaster", ya, x0, x1, o1 - 12, o1, rz, rz + h, L_WALL, wb)
			var mid := (x0 + x1) * 0.5
			wb.quad("Doorplate", G(mid, UY(ya, o1 + 0.6), rz + 175), 0.4, 0.2, yaw_dir(-90.0))
			# a new pair, this year's: somebody is moving in
			Chun.pair(wb, "Chunlian", 3, G(mid, UY(ya, o1 + 0.6), rz + 130), 1.2, 0.16, yaw_dir(-90.0))
			var bodies := wb.finalize(wn)
			var idx := anomalies.size()
			for body in bodies:
				body.set_meta("anomaly", idx)
			a["node"] = wn
			a["bodies"] = bodies
			a["center"] = G(mid, UY(ya, o1), rz + 130)
			anomalies.append(a)
			build_shrine(idx, G(mid, UY(ya, o0 + 32), rz), -90.0, false, 0.0, mod)
			# red light leaks through the gap at the foot of the wall
			mod.add_child(_leak(G(mid, UY(ya, o1 + 2), rz + 1)))
		growth.append(mod)
	if not Engine.is_editor_hint():
		for mod in growth:
			_set_growth(mod, false)

func _leak(pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.8, 0.03)
	mi.mesh = qm
	mi.material_override = lib.get_mat("GlowRed")
	mi.position = pos
	mi.rotation.y = -PI * 0.5   # face the walkway (plan -Y)
	return mi

func _mod_center(mod: Node3D) -> Vector3:
	var i := growth.find(mod)
	var n := maxi(growth.size(), 1)
	var L := (DEPTH - 40.0 - 450.0) / n
	return G(450.0 + i * L + L * 0.5, UY(-1, 160), floors * FH + 120)

func _set_growth(mod: Node3D, on: bool) -> void:
	mod.visible = on
	_set_bodies(mod, on)

func _set_bodies(n: Node, on: bool) -> void:
	for c in n.get_children():
		if c is CollisionObject3D:
			if not c.has_meta("layer"):
				c.set_meta("layer", c.collision_layer)
			c.collision_layer = c.get_meta("layer") if on else 0
		_set_bodies(c, on)

# ------------------------------------------------------------------------------------------
# gameplay
# ------------------------------------------------------------------------------------------

func floor_height_m() -> float:
	return FH * 0.01

## A spot at the far end of a floor, away from the stairs.
func far_point(f: int) -> Vector3:
	var s := -1 if rng.randf() < 0.5 else 1
	return G(DEPTH - 120.0, UY(s, 300.0), f * FH + 100.0)

func spawn_point() -> Transform3D:
	return Transform3D(Basis(), G(120, 0, 5))

func landing(f: int) -> Vector3:
	return G(350, 60, clampi(f, 0, floors) * FH + 5)

func floor_at(y_m: float) -> int:
	return clampi(int(floor((y_m * 100.0 + 60.0) / FH)), 0, floors)

func remaining_on(f: int) -> int:
	var n := 0
	for a in anomalies:
		if a.floor == f and not a.marked and not a.final:
			n += 1
	return n

func remaining_total(include_final: bool) -> int:
	var n := 0
	for a in anomalies:
		if not a.marked and (include_final or not a.final):
			n += 1
	return n

func plan_for(f: int) -> Array:
	var out: Array = []
	for p in plan:
		if p[0] == f:
			out.append(p)
	return out

func objective(pf: int) -> String:
	if finished:
		return "本案結案。"
	var left := remaining_total(false)
	if left == 0:
		return "樓下都量完了。頂樓還有一間，建照圖上沒有。"
	if pf == 0:
		return "上樓。從二樓開始，對照建照圖，一間一間量。"
	if pf >= floors:
		return L.t("樓下還有 %d 處跟建照圖不符。") % left
	var here := remaining_on(pf)
	if here > 0:
		return L.t("%d樓：還有 %d 處跟建照圖不符。拿測距儀量牆，找到就噴「拆」。") % [pf + 1, here]
	return L.t("%d樓清查完畢。往上的鐵門已經開了。") % (pf + 1)

## Door or gate interaction. Returns a message ("" if fine), or null when the body isn't a door.
func interact(body: Object) -> Variant:
	if body != null and body.has_meta("save") and saver:
		return saver.use_book(body)
	if body != null and body.has_meta("egg") and eggs:
		return eggs.use(body.get_meta("egg"), body)
	if body != null and body.has_meta("scare") and scares:
		return scares.use(body.get_meta("scare"), body)
	if body == null or not body.has_meta("door"):
		return null
	var d: Dictionary = doors[body.get_meta("door")]
	if d.lock >= 0 and remaining_on(d.lock) > 0:
		play_at("Gate", d.hinge.global_position, -6.0, 1.6)
		return L.t("鐵門鎖著。這層還有 %d 處違建沒有標記。") % remaining_on(d.lock)
	var now: bool = not d.open
	for o in doors:
		if is_same(o, d) or (d.gate and o.gate and o.lock == d.lock and absf(o.hinge.position.y - d.hinge.position.y) < 0.5):
			o.open = now
	if d.gate:
		play_at("Gate", d.hinge.global_position, -4.0, rng.randf_range(0.85, 1.1))
	else:
		# a real latch and an old wooden door. Opening: the handle and latch as you pull it.
		# Closing: the door swings back by itself and the sound is it meeting the frame, so it
		# waits until the door gets there (it takes 1 / 1.4 s, slowing at the end).
		if now:
			play_at("DoorOpen", d.hinge.global_position, -5.0, rng.randf_range(0.97, 1.03))
		else:
			var at: Vector3 = d.hinge.global_position
			var p := rng.randf_range(0.97, 1.03)
			get_tree().create_timer(0.62).timeout.connect(func() -> void:
				if not d.open:
					play_at("DoorClose", at, -5.0, p))
	return ""

func anomaly_of(body: Object) -> int:
	if body and body.has_meta("anomaly"):
		return body.get_meta("anomaly")
	return -1

## Spray 拆 on a wall. Returns the message for the player.
func spray(hit_pos: Vector3, normal: Vector3, body: Object) -> String:
	var idx := anomaly_of(body)
	if eggs and eggs.ending != "":
		return ""
	if eggs and idx >= 0 and anomalies[idx].final and eggs.final_is_legal():
		play_at("Click", hit_pos, -10.0, 1.4)
		return "對照建照圖……這面牆畫在圖上。是合法的。\n不對的，是別的東西。"
	var decal := Decal.new()
	if _spray_tex == null:
		_spray_tex = load("res://textures/T_Spray_D.png")
	decal.texture_albedo = _spray_tex
	decal.size = Vector3(0.85, 0.3, 0.85)
	decal.upper_fade = 0.0
	decal.lower_fade = 0.0
	var host: Node3D = self
	if idx >= 0:
		host = anomalies[idx].node
	host.add_child(decal)
	decal.global_position = hit_pos
	# Decal projects along its local -Y; point that into the wall.
	var up := normal.normalized()
	var side := Vector3.UP.cross(up)
	if side.length() < 0.1:
		side = Vector3.RIGHT
	side = side.normalized()
	var fwd := side.cross(up).normalized()
	decal.global_transform.basis = Basis(side, up, fwd)
	play_at("Spray", hit_pos, 0.0)
	if eggs and body and body.has_meta("egg") and body.get_meta("egg") == "roofmirror":
		var mm: String = eggs.spray_mirror()
		if mm != "":
			disturb(hit_pos, 15.0, 0.9)
		return mm
	if eggs and eggs.is_sacred(body):
		return eggs.desecrate(body)
	if idx < 0:
		if resident and resident.has_method("provoke"):
			resident.provoke(hit_pos)
		disturb(hit_pos, 15.0, 0.9)
		spoken.hurt(hit_pos, normal)
		did.emit("wrong")
		return "噴錯了，這面牆沒有問題。\n……樓上有東西停下來，轉向你。"
	var a: Dictionary = anomalies[idx]
	if a.marked:
		return ""
	a.marked = true
	get_tree().create_timer(1.6).timeout.connect(func(): _clear(idx))
	return "……最新的一間。" if a.final else "標記完成。"

func _clear(idx: int) -> void:
	var a: Dictionary = anomalies[idx]
	if a.cleared:
		return
	a.cleared = true
	var c: Vector3 = a.center
	_spawn_debris(c)
	a.node.visible = false
	for b in a.bodies:
		b.collision_layer = 0
	play_at("Collapse", c, 2.0)
	for k in 3:
		var key := "Debris%d" % (k + 1)
		if sounds.has(key):
			get_tree().create_timer(0.15 + k * 0.35 + rng.randf() * 0.2).timeout.connect(
				func(): play_at(key, c + Vector3(rng.randf_range(-0.8, 0.8), -0.6, rng.randf_range(-0.8, 0.8)), 0.0, rng.randf_range(0.8, 1.0)))
	if a.has("lamp") and a.lamp:
		get_tree().create_timer(8.0).timeout.connect(_lamp_out.bind(a.lamp))
	if a.final:
		_start_ending()
		if eggs:
			eggs.final_cleared()
		return
	cleared_count += 1
	_reveal_growth(cleared_count)
	story.emit("clear_%d" % cleared_count)
	if remaining_total(false) == 0:
		get_tree().create_timer(9.0).timeout.connect(func(): story.emit("final"))
	var roof := G(900, -380, floors * FH + 120)
	for k in 3:
		get_tree().create_timer(3.0 + k * 0.7).timeout.connect(func(): play_at("Gate", roof, 2.0, 0.45))
	if cleared_count == 1:
		message.emit("牆後面原本有人住。\n床還是溫的，神桌上的香還在燒。\n——這棟樓，開始不對勁了。", 7.0)
		if scares:
			scares.wake()
	else:
		get_tree().create_timer(2.2).timeout.connect(func(): message.emit(a.note, 5.0))
	if scares:
		scares.unease = minf(1.0, scares.unease + 0.2)
	if remaining_on(a.floor) == 0:
		for d in doors:
			if d.gate and d.lock == a.floor:
				d.open = true
		get_tree().create_timer(2.4).timeout.connect(func(): play_at("Gate", landing(a.floor), 4.0))
		var txt := "樓梯間的鐵門自己開了。\n頂樓的鐵皮屋，比你上來時多了好幾間。" if remaining_total(false) == 0 else "樓梯間傳來鐵門打開的聲音。"
		get_tree().create_timer(7.5).timeout.connect(func(): message.emit(txt, 4.5))

## Loading a save (save_game.gd): the wall was taken down earlier in the night. Quietly: no dust,
## no sound, no story; the rooftop grows, the gates of finished floors stand open.
func restore_cleared(idx: int) -> void:
	if idx < 0 or idx >= anomalies.size():
		return
	var a: Dictionary = anomalies[idx]
	if a.cleared or a.final:
		return
	a.marked = true
	a.cleared = true
	a.node.visible = false
	for b in a.bodies:
		b.collision_layer = 0
	if a.has("lamp") and a.lamp:
		_lamp_out(a.lamp)
	cleared_count += 1
	_reveal_growth(cleared_count)
	if scares:
		scares.unease = minf(1.0, scares.unease + 0.2)
	if remaining_on(a.floor) == 0:
		for d in doors:
			if d.gate and d.lock == a.floor:
				d.open = true

func _lamp_out(lamp: OmniLight3D) -> void:
	if not is_instance_valid(lamp):
		return
	lamp.light_energy = 0.0
	for fl in flickers:
		if fl.light == lamp:
			fl.base = 0.0
			fl.chaos = 0.0
			if fl.glow:
				fl.glow.emission_energy_multiplier = 0.0
				fl.glow_base = 0.0

func _spawn_debris(c: Vector3) -> void:
	for i in (10 if mobile else 22):
		var rb := RigidBody3D.new()
		rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		var sz := Vector3(rng.randf_range(0.08, 0.28), rng.randf_range(0.05, 0.2), rng.randf_range(0.08, 0.25))
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = lib.get_mat("Concrete" if i % 4 == 0 else "Plaster")
		rb.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		rb.add_child(cs)
		rb.collision_layer = L_WORLD
		rb.collision_mask = L_WORLD | L_WALL
		add_child(rb)
		rb.global_position = c + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.8, 1.0), rng.randf_range(-0.6, 0.6))
		rb.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		rb.linear_velocity = Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.0, 1.5), rng.randf_range(-1.2, 1.2))
		get_tree().create_timer(12.0).timeout.connect(rb.queue_free)

func _reveal_growth(count: int) -> void:
	for m in range(growth_shown, mini(count, growth.size())):
		_set_growth(growth[m], true)
	growth_shown = maxi(growth_shown, mini(count, growth.size()))

func _start_ending() -> void:
	get_tree().create_timer(4.0).timeout.connect(func(): story.emit("be2" if eggs and eggs.cursed else "ending"))
	finished = true
	if resident and resident.has_method("banish"):
		resident.banish()
	for mod in growth:
		if mod.visible:
			_spawn_debris(_mod_center(mod))
		_set_growth(mod, false)
	play_2d("Collapse", 0.0, 0.7)
	get_tree().create_timer(4.0).timeout.connect(func(): play_2d("Garbage", -2.0))
	ending_started.emit()

func disturb(pos: Vector3, radius: float, amount: float) -> void:
	for fl in flickers:
		var l: Light3D = fl.light
		if is_instance_valid(l) and l.global_position.distance_to(pos) < radius:
			fl.boost = maxf(fl.boost, amount)

func _process(dt: float) -> void:
	# doors and gates
	for d in doors:
		var target := 1.0 if d.open else 0.0
		if absf(d.alpha - target) < 0.001:
			continue
		d.alpha = move_toward(d.alpha, target, dt * (0.8 if d.gate else 1.4))
		var e: float = d.alpha * d.alpha * (3.0 - 2.0 * d.alpha)
		d.hinge.rotation.y = -deg_to_rad(d.closed + d.swing * e)
	# flicker
	for fl in flickers:
		var l: Light3D = fl.light
		if not is_instance_valid(l):
			continue
		var chaos := clampf(fl.chaos + fl.boost, 0.0, 1.0)
		fl.boost = maxf(0.0, fl.boost - dt * 0.35)
		# a tired tube: it sags, stays low for a breath and comes back, eased both ways and with
		# seconds between, never frame to frame (that read as a broken picture, and strobed)
		fl.timer -= dt
		if chaos <= 0.001:
			fl.on = true
			fl.goal = 1.0
		elif fl.timer <= 0.0:
			fl.on = not fl.on
			if fl.on:
				fl.goal = 1.0
				fl.timer = lerpf(16.0, 1.6, chaos) * rng.randf_range(0.7, 1.4)
			else:
				fl.goal = lerpf(0.72, 0.25, clampf(fl.boost, 0.0, 1.0))
				fl.timer = rng.randf_range(0.25, 0.6)
		if fl.k == fl.goal and fl.get("last", -1.0) == fl.base:
			continue
		fl.last = fl.base      # (a blackout and its end change the base)
		fl.k = move_toward(fl.k, fl.goal, dt * 2.6)
		l.light_energy = fl.base * fl.k
		if fl.glow:
			fl.glow.emission_energy_multiplier = fl.glow_base * fl.k
	if not _easing.is_empty():
		_ease_lights(dt)
	if not _cast_gathered and player != null and is_inside_tree():
		_cast_gathered = true
		_gather_casters()
	if cull_far and player != null and is_inside_tree():
		_cull_floors(dt)
	_update_casters()
	if mobile and player != null and light_budget_on:
		_budget_t -= dt
		if _budget_t <= 0.0:
			_budget_t = 0.2
			_update_light_budget(player.global_position)
	if mobile and player != null and not _near_shadow.is_empty():
		_near_t -= dt
		if _near_t <= 0.0:
			_near_t = 0.5
			_update_near_shadows(player.global_position)
	if finished and dawn < 1.0 and not dawn_hold:
		dawn = minf(1.0, dawn + dt * dawn_rate)
	_ambient_events(dt)

## The soft dark a piece of furniture leaves on the floor under and round it, where the room's light
## cannot get in. Without it a sofa or a cabinet looked set down on top of the picture. One soft
## picture, one draw per floor and side: nothing for a phone to do.
var contact: Array = []        # the MultiMeshInstance3D of each floor and side

func _contact_shadows() -> void:
	var n := 64
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var q := Vector2(absf((x + 0.5) / n - 0.5), absf((y + 0.5) / n - 0.5)) * 2.0
			var d := Vector2(maxf(q.x - 0.62, 0.0), maxf(q.y - 0.62, 0.0)).length() / 0.38
			img.set_pixel(x, y, Color(0, 0, 0, 0.62 * pow(clampf(1.0 - d, 0.0, 1.0), 1.7)))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.disable_receive_shadows = true
	m.render_priority = -1
	var qm := PlaneMesh.new()
	qm.size = Vector2.ONE
	qm.material = m
	var lots := {}
	for it: Dictionary in things.items:
		var bb: AABB = it.bb
		var f := floor_at(bb.position.y + 0.2)
		var low := bb.position.y + 0.02 - f * FH * 0.01      # (things.gd grows its boxes by 2 cm)
		if absf(low) > 0.045 or bb.size.y < 0.3 or bb.size.x < 0.24 or bb.size.z < 0.24:
			continue
		if bb.size.x > 3.2 or bb.size.z > 3.2 or things.KINDS[it.name][1] == "lift":
			continue
		var c := bb.get_center()
		var key := Vector2i(f, _side_at(c))
		var size := Vector3(bb.size.x + 0.1, 1.0, bb.size.z + 0.1) + Vector3(0.12, 0, 0.12)
		if not lots.has(key):
			lots[key] = []
		(lots[key] as Array).append(Transform3D(Basis.from_scale(size), Vector3(c.x, f * FH * 0.01 + 0.006 + 0.0004 * ((lots[key] as Array).size() % 9), c.z)))
	for key: Vector2i in lots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = qm
		mm.instance_count = (lots[key] as Array).size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, lots[key][i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Contact_%d_%d" % [key.x, key.y]
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
		contact.append(mi)

## 極致 (the phone's top quality, a choice in 設定): the placed models cast shadows too and one more
## lamp near you gets its shadow. Heavier on the GPU, so it is not the default on a phone.
# ---- what casts a shadow ----
## Only what could throw a shadow you can see: the walls and slabs always, and the smaller things
## of the rooms you are in or can look into. The rest (other floors, the flat across the wall)
## used to be drawn into the torch's and the moon's shadow every frame for nothing, two or three
## times the triangles of the picture itself.
var _casters: Array = []         # [thing, floor, side, plan x, on now]
var _cast_zone := Vector3i(-99, 0, 0)
var _cast_i := -1

const SOLID := ["Plaster", "Concrete", "Shutter", "Tin", "Brick", "Mosaic", "Tile", "Curtain", "RedWood", "Terrazzo"]

func _gather_casters() -> void:
	for c in _casters:
		if is_instance_valid(c[0]) and not c[4]:
			(c[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_casters.clear()
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or not g.is_inside_tree():
			continue
		var bb := g.get_aabb()
		if mobile and g is MeshInstance3D:
			_light_shadow((g as MeshInstance3D).mesh)
		if g.has_meta("mk") and g.get_parent() == self:
			# a piece of the building itself, by its material: what walls and closes a room always
			# casts, the fittings (pipes, rails, frames, tiles' trims) only near you
			var mk := str(g.get_meta("mk"))
			var solid := false
			for w: String in SOLID:
				solid = solid or mk.begins_with(w)
			if not solid:
				_casters.append([g, 0, 0, 0.0, true, g.global_transform * bb])
			continue
		if bb.size.length() * g.global_basis.get_scale().x > 3.2:
			continue
		var c := g.global_transform * bb.get_center()
		_casters.append([g, floor_at(c.y - 0.1), _side_at(c), -c.z * 100.0, true])
	_cast_zone = Vector3i(-99, 0, 0)
	_cast_i = -1

## A shirt of twenty thousand triangles throws the same shadow as one of two thousand: on a phone
## the fine models cast theirs from one of their own coarser levels. (Phones only: the desktop
## renderer also lays down its depth with this mesh.)
var _shadow_done := {}

func _light_shadow(m: Mesh) -> void:
	var am := m as ArrayMesh
	if am == null or _shadow_done.has(am) or am.get_blend_shape_count() > 0:
		return
	_shadow_done[am] = true
	var out := ArrayMesh.new()
	var saved := false
	for i in am.get_surface_count():
		if am.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES or am.surface_get_format(i) & Mesh.ARRAY_FORMAT_BONES:
			return
		var ix := PackedInt32Array()
		if am.surface_get_array_index_len(i) > 9000:
			var s := RenderingServer.mesh_get_surface(am.get_rid(), i)
			var wide: bool = int(s.get("vertex_count", 0)) > 65535
			for lod: Dictionary in s.get("lods", []):
				var data: PackedByteArray = lod["index_data"]
				var n := data.size() / (4 if wide else 2)
				ix.resize(n)
				for k in n:
					ix[k] = data.decode_u32(k * 4) if wide else data.decode_u16(k * 2)
				if n <= 7500:
					break
		var a := am.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if ix.is_empty():
			if a[Mesh.ARRAY_INDEX] == null:
				return
			ix = a[Mesh.ARRAY_INDEX]
		else:
			saved = true
		var to := {}
		var nv := PackedVector3Array()
		var ni := PackedInt32Array()
		ni.resize(ix.size())
		for k in ix.size():
			var o := ix[k]
			if not to.has(o):
				to[o] = nv.size()
				nv.append(v[o])
			ni[k] = to[o]
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = nv
		b[Mesh.ARRAY_INDEX] = ni
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	if saved:
		am.shadow_mesh = out

func _side_at(p: Vector3) -> int:
	return 0 if absf(p.x) < SH * 0.01 else (1 if p.x > 0.0 else -1)

func _update_casters() -> void:
	if player == null or _casters.is_empty():
		return
	var at := player.global_position
	var zone := Vector3i(floor_at(at.y + 0.3), _side_at(at), int(floor(-at.z / 3.0)))
	if zone != _cast_zone:
		_cast_zone = zone
		_cast_i = 0
	if _cast_i < 0:
		return
	var px := -at.z * 100.0
	for k in 220:
		if _cast_i >= _casters.size():
			_cast_i = -1
			return
		var c: Array = _casters[_cast_i]
		_cast_i += 1
		if not is_instance_valid(c[0]):
			continue
		var near: float = absf(c[3] - px)
		var on: bool = c[1] == zone.x and near < 1100.0
		if zone.y != 0 and c[2] == -zone.y:
			on = on and near < 500.0          # across the corridor, through both doors
		elif c[2] == 0 and absi(c[1] - zone.x) <= 1:
			on = on or near < 700.0           # up and down the stairwell
		if c.size() > 5:
			var bb: AABB = c[5]
			var q := at.clamp(bb.position, bb.end)
			on = absf(q.y - at.y - 0.8) < 2.6 and Vector2(q.x - at.x, q.z - at.z).length() < 7.5
			if zone.x <= 0:
				on = on or bb.end.z > -2.0         # the fronts over the street
		elif zone.x <= 0:
			on = on or (c[1] == 1 and c[3] < 200.0)     # the balconies over the street
		if on != c[4]:
			c[4] = on
			(c[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A browser's engine has no occlusion culling, so it drew the furniture of all five floors through
## the slabs. There, the things standing on other floors are left out of the picture altogether
## (by layer, so whatever else shows or hides them is not disturbed).
var cull_far := OS.has_feature("web")
var _far: Array = []           # [instance, floor, distance from the street in cm, its layers]
var _far_f := Vector2i(-9, -9)
var _far_t := 0.0

func _cull_floors(dt: float) -> void:
	_far_t -= dt
	if _far_t > 0.0:
		return
	_far_t = 0.15
	if _far.is_empty():
		for e in placed_props:
			var n = e.node
			if n == null or not is_instance_valid(n):
				continue
			var bb: AABB = e.bb
			for g in (n as Node).find_children("*", "GeometryInstance3D", true, false) + ([n] if n is GeometryInstance3D else []):
				_far.append([g, floor_at(bb.position.y + 0.1), -bb.end.z * 100.0, (g as GeometryInstance3D).layers])
	# both floors while you are between them on the stairs
	var y := player.global_position.y
	var at := Vector2i(floor_at(y - 0.2), floor_at(y + 1.9))
	if at == _far_f:
		return
	_far_f = at
	for c: Array in _far:
		if not is_instance_valid(c[0]):
			continue
		var on: bool = c[1] >= at.x and c[1] <= at.y
		on = on or (at.x <= 0 and c[2] < 200.0)           # the balconies, from the street
		on = on or (at.y >= floors and c[1] >= floors)
		(c[0] as GeometryInstance3D).layers = c[3] if on else 0

func set_ultra(on: bool) -> void:
	_cast_gathered = false
	_ultra_props(on)

var _cast_gathered := false

func _ultra_props(on: bool) -> void:
	near_shadows = 3 if on else 2
	if on == _ultra or not mobile:
		_ultra = on
		return
	_ultra = on
	for e in placed_props:
		var n = e.node
		if n == null or not is_instance_valid(n):
			continue
		# the furniture always casts, the small things only here
		var cast: bool = on or (e.bb as AABB).size.length() >= 0.8
		for g in (n as Node).find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_near_t = 0.0

func _on_node_added(n: Node) -> void:
	if n is OmniLight3D:
		_lights.append(n)

func _update_light_budget(at: Vector3) -> void:
	if not _lights_hooked:
		_lights_hooked = true
		_lights = get_tree().root.find_children("*", "OmniLight3D", true, false)
		get_tree().node_added.connect(_on_node_added)
	var cand: Array = []
	var live: Array = []
	var me := floor_at(at.y + 0.3)
	for l in _lights:
		if not is_instance_valid(l) or not (l as Node).is_inside_tree() or l.has_meta("free"):
			continue
		live.append(l)
		var o: OmniLight3D = l
		var mine := o.has_meta("budget_off")
		var reach: float = o.get_meta("budget_range", o.omni_range) if (mine or _easing.has(o)) else o.omni_range
		if not o.visible and not mine:
			continue    # switched off by the game itself
		var par := o.get_parent() as Node3D
		if par != null and not par.is_visible_in_tree():
			continue
		if o.light_energy < 0.0005:
			_budget_show(o, false)
			continue
		# how far its light falls short of where you are, and another floor's lights count for
		# less: the slab is between
		var d := maxf(0.0, o.global_position.distance_to(at) - reach * 0.6)
		d += 4.0 * absi(floor_at(o.global_position.y) - me)
		if not mine:
			d -= 1.0    # no flapping between two lights at the same distance
		cand.append([d, o])
	_lights = live
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in cand.size():
		_budget_show(cand[i][1], i < LIGHT_BUDGET)

func _budget_show(l: OmniLight3D, on: bool) -> void:
	# in and out by its reach, over a third of a second: switched at once, a wall jumped in
	# brightness as you walked
	if on:
		if l.has_meta("budget_off"):
			l.remove_meta("budget_off")
			l.visible = true
			_ease_to(l, l.get_meta("budget_range", l.omni_range))
	elif l.visible and not l.has_meta("budget_off"):
		l.set_meta("budget_off", true)
		if l.light_energy < 0.0005:
			l.visible = false
			return
		if not l.has_meta("budget_range") or not _easing.has(l):
			l.set_meta("budget_range", l.omni_range)
		_ease_to(l, 0.0)

var _easing := {}      # lamp -> the reach it is on its way to (0: out)

func _ease_to(l: OmniLight3D, range_m: float) -> void:
	_easing[l] = range_m

func _ease_lights(dt: float) -> void:
	for l in _easing.keys():
		if not is_instance_valid(l):
			_easing.erase(l)
			continue
		var o: OmniLight3D = l
		var goal: float = _easing[l]
		var full: float = maxf(goal, o.get_meta("budget_range", o.omni_range))
		o.omni_range = move_toward(o.omni_range, maxf(goal, 0.05), dt * maxf(full, 1.0) * 3.0)
		if absf(o.omni_range - maxf(goal, 0.05)) < 0.001:
			_easing.erase(l)
			if goal <= 0.0:
				o.visible = false

func _update_near_shadows(at: Vector3) -> void:
	var near: Array = []
	if near_shadows_on:
		for l: OmniLight3D in _near_shadow:
			if not is_instance_valid(l) or not l.is_visible_in_tree():
				continue
			var d := l.global_position.distance_to(at)
			# another floor counts as far: the slab is between
			d += absf(l.global_position.y - at.y - 1.2) * 2.0
			# a light that already has its shadow keeps it unless another is clearly nearer
			if l.shadow_enabled:
				d -= 1.0
			if d < l.omni_range + 4.0:
				near.append([d, l])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var on := {}
	for i in mini(near_shadows, near.size()):
		on[near[i][1]] = true
	for l: OmniLight3D in _near_shadow:
		if is_instance_valid(l):
			var want: bool = on.has(l)
			if l.shadow_enabled != want:
				l.shadow_enabled = want
				# with its shadow the light can reach its whole room again (omni() kept it tight
				# only so that, unshadowed, it would not shine through the walls): the stairwell
				# tubes and lamps on a phone were left at the tight, dim range
				var full: float = l.get_meta("range_full", l.omni_range)
				var reach := full if want else full * 0.8
				l.set_meta("budget_range", reach)
				if not l.has_meta("budget_off"):
					_ease_to(l, reach)
				var att: float = l.get_meta("att_full", 1.2)
				l.omni_attenuation = att if want else maxf(att, 1.8)

var _amb_last := ""

## Now and then: a scooter down 永泰街, a dog streets away, a knock from inside the wall.
func _ambient_events(dt: float) -> void:
	if player == null or finished:
		return
	var pp: Vector3 = player.global_position
	if not _mahjong_said and mahjong_at != Vector3.INF and pp.distance_to(mahjong_at) < 5.0:
		_mahjong_said = true
		play_at("Tiles", mahjong_at, -6.0)
		story.emit("mahjong")
	if not _tv_said and tv_at != Vector3.INF and pp.distance_to(tv_at) < 3.5:
		_tv_said = true
		story.emit("tv")
	_amb_t -= dt
	if _amb_t > 0.0:
		return
	_amb_t = rng.randf_range(14.0, 36.0)
	var r := rng.randf()
	var f := floor_at(pp.y + 0.3)
	# the further the survey goes, the more the old neighbourhood answers in its own way
	var folk := clampf(0.15 + cleared_count * 0.09, 0.0, 0.7)
	if rng.randf() < folk and _folk_event(pp, f):
		return
	# never the same twice running
	if (r < 0.45 and _amb_last == "Scooter") or (r >= 0.45 and r < 0.75 and _amb_last == "Dog"):
		r = rng.randf_range(0.45, 0.75) if _amb_last == "Scooter" else rng.randf_range(0.0, 0.45)
	_amb_last = "Scooter" if r < 0.45 else ("Dog" if r < 0.75 else "Knock")
	if r < 0.45:
		play_at("Scooter", G(-560, rng.randf_range(-900, 900), 90), -4.0, rng.randf_range(0.9, 1.12))
	elif r < 0.75:
		play_at("Dog", G(rng.randf_range(-2200, 3000), rng.randf_range(-2000, 2000), 400), -8.0, rng.randf_range(0.85, 1.1))
	elif cleared_count >= 1 and f >= 1:
		# from inside the nearest wall, a little behind you
		var back: Vector3 = player.global_transform.basis.z
		play_at("Knock", pp + back * 1.6 + Vector3(0, 1.3, 0), -6.0, rng.randf_range(0.9, 1.05))

var _folk_last := ""

## Taiwanese night sounds that mean something: 狗吠螺 (dogs howling, they see what we don't),
## 木魚 knocked on the floor above, a Taoist 帝鐘 by an altar, funeral 鞭炮 streets away,
## 燒金紙 crackling in a bucket. Never the same one twice running.
func _folk_event(pp: Vector3, f: int) -> bool:
	var pick := []
	if sounds.has("Howl"):
		pick.append("Howl")
	if sounds.has("Firecracker"):
		pick.append("Firecracker")
	if sounds.has("Muyu") and cleared_count >= 1 and f < floors:
		pick.append("Muyu")
	var near_shrine: Dictionary = {}
	for sh in shrines:
		var host: Node3D = sh.host
		if is_instance_valid(host) and host.is_visible_in_tree():
			var at: Vector3 = host.to_global(sh.burner)
			if at.distance_to(pp) < 9.0:
				near_shrine = {"at": at}
	if not near_shrine.is_empty():
		if sounds.has("Bell"):
			pick.append("Bell")
		if sounds.has("Burning"):
			pick.append("Burning")
	pick.erase(_folk_last)
	if pick.is_empty():
		return false
	var k: String = pick[rng.randi() % pick.size()]
	_folk_last = k
	match k:
		"Howl":
			# two or three dogs streets away, starting one after another
			for i in rng.randi_range(1, 2):
				var at := G(rng.randf_range(-2600, 3200), rng.randf_range(-2400, 2400), 300)
				get_tree().create_timer(i * rng.randf_range(0.6, 1.8)).timeout.connect(
					func(): play_at("Howl", at, -10.0, rng.randf_range(0.88, 1.08)))
		"Firecracker":
			play_at("Firecracker", G(rng.randf_range(-3000, -1600), rng.randf_range(-2600, 2600), 100), -12.0, rng.randf_range(0.95, 1.05))
		"Muyu":
			# right above you, in the flat upstairs, where no one lives
			play_at("Muyu", pp + Vector3(rng.randf_range(-1.5, 1.5), FH * 0.01 + 0.3, rng.randf_range(-1.5, 1.5)), -6.0, rng.randf_range(0.97, 1.03))
			story.emit("muyu")
		"Bell":
			play_at("Bell", near_shrine.at + Vector3(0, 0.4, 0), -8.0, rng.randf_range(0.98, 1.02))
		"Burning":
			play_at("Burning", near_shrine.at, -10.0, 1.0)
	return true

## How dark it is around a point (0 = lit, 1 = dark).
func flickering_near(pos: Vector3, radius: float) -> bool:
	for fl in flickers:
		var l: Light3D = fl.light
		if is_instance_valid(l) and not fl.on and l.global_position.distance_to(pos) < radius:
			return true
	return false
