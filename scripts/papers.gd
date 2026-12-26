extends Node3D
## The papers of 永泰街77號: newspapers, magazine pages, posters, bills and forms that lie on the
## tables and hang on the walls (tools/make_papers.py lays them out). 互動 brings one up close:
## first the whole sheet, then its upper half, its lower half, the next sheet, and back it goes.
## What you have read is remembered (save_game.gd), and the supervisor has something to say to
## some of it (dialogue/lines.json, events read_<id>).

const L := preload("res://scripts/lang.gd")
const DIR := "res://textures/papers/"
const CJK := preload("res://scripts/cjk.gd")
const HAND := preload("res://fonts/WeijianHand.ttf")      # the inspector's hand, and everyone who filled in a form

## id -> [title, width in metres, steps]. A step is [sheet, view]: 0 the whole of it, 1 its upper
## half, 2 its lower half, 3 its left half, 4 its right half.
const DOCS := {
	"hearing": ["公聽會簽到簿", 0.21, [["hearing", 0], ["hearing", 1], ["hearing", 2]]],
	"builder_ad": ["建商廣告", 0.36, [["builder_ad", 0], ["builder_ad_2", 1], ["builder_ad_2", 2]]],
	"missing": ["尋人啟事", 0.3, [["missing", 0], ["missing", 1], ["missing", 2]]],
	"doorman": ["小廣告", 0.2, [["doorman", 0]]],
	"typhoon": ["六十六年的晚報", 0.4, [["typhoon", 0], ["typhoon", 1], ["typhoon", 2]]],
	"calendar": ["日曆", 0.2, [["calendar_3", 0], ["calendar_2", 0], ["calendar_1", 0]]],
	"contact_book": ["家庭聯絡簿", 0.3, [["contact_book", 0], ["contact_book", 3], ["contact_book", 4]]],
	"fan_ad": ["電扇廣告", 0.24, [["fan_ad", 0], ["fan_ad", 2]]],
	"photo": ["全家福", 0.0, [["family", 0], ["photo_back", 0]]],
	"mahjong": ["麻將帳單", 0.14, [["mahjong", 0], ["mahjong", 2]]],
	"piecework": ["代工單", 0.19, [["piecework", 0], ["piecework", 2]]],
	"pattern": ["裁縫雜誌", 0.22, [["pattern", 0], ["pattern", 1], ["pattern", 2]]],
	"exam": ["聯考講義", 0.19, [["exam", 0], ["exam", 1], ["exam", 2]]],
	"rent": ["租屋紅單", 0.24, [["rent", 0], ["rent", 1]]],
	"law87": ["八十七年的報紙", 0.4, [["law87", 0], ["law87", 1], ["law87", 2]]],
	"meeting_poster": ["說明會海報", 0.4, [["meeting_poster", 0], ["meeting_poster", 2]]],
	"lane_house": ["一〇一年的報紙", 0.4, [["lane_house", 0], ["lane_house", 1], ["lane_house", 2]]],
	"j709": ["號外", 0.36, [["j709", 0], ["j709", 1], ["j709", 2]]],
	"amend": ["修法海報", 0.38, [["amend", 0], ["amend", 1], ["amend", 2]]],
	"roster": ["自救會名單", 0.32, [["roster", 0], ["roster", 1], ["roster", 2]]],
	"news": ["舊報紙", 0.4, [["news105", 0], ["news105", 1], ["news105", 2], ["news65", 0], ["news65", 1], ["news65", 2]]],
	"phonebill": ["電話帳單", 0.2, [["phonebill", 0], ["phonebill", 1], ["phonebill", 2]]],
	"house_tax": ["房屋稅單", 0.2, [["house_tax", 0], ["house_tax", 1], ["house_tax", 2]]],
	"weekly": ["八卦週刊", 0.21, [["weekly", 0], ["weekly", 1], ["weekly", 2]]],
	"inspector_note": ["稽查員的筆記", 0.16, [["inspector_note", 0], ["inspector_note", 1], ["inspector_note", 2]]],
	"household": ["戶口名簿", 0.26, [["household", 0], ["household", 3], ["household", 4]]],
	"punchcard": ["打卡單", 0.09, [["punchcard", 0], ["punchcard", 2]]],
	"diary65": ["施工日誌", 0.21, [["diary65", 0], ["diary65", 1], ["diary65", 2]]],
	"plan_room": ["頂樓隔間圖", 0.42, [["plan_room", 0], ["plan_room", 4]]],
	"homework": ["作業簿", 0.0, [["T_Homework", 0], ["T_Homework", 4]]],
	"letter": ["沒寫完的信", 0.0, [["T_Letter", 0], ["T_Letter", 3], ["T_Letter", 4]]],
	"mail": ["拆除通知單", 0.0, []],
}
const INK_BLUE := Color(0.13, 0.2, 0.46)

var building: Node
var read := {}               # id -> true
var doc := ""                # what is being read now
var step := 0
var _steps: Array = []
var _notices: Array = []     # rows of the mailbox notices (eggs.gd)
var _from := Vector3.ZERO
var _tap := {}               # finger -> [where, when]
var _layer: CanvasLayer
var _dim: ColorRect
var _sheet: TextureRect
var _marks: Control
var _cap: Label
var _strip: ColorRect
var _said: Panel             # what stands on the sheet, for a reader in another language
var _said_l: Label
const SAID_W := 470.0
# the translation is only shown when it is asked for: 譯文, or T (never there in Chinese)
static var said_on := false
var _ask: Panel
var _ask_l: Label
var _tw: Tween
var _tape: StandardMaterial3D

static func N(x: float, y: float, z: float) -> Vector3:
	return Vector3(y, z, -x)

func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 9         # under the HUD, so the buttons and the subtitles stay in reach
	add_child(_layer)
	_dim = ColorRect.new()
	_dim.color = Color(0.015, 0.012, 0.01, 0.86)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.clip_contents = true
	_layer.add_child(_dim)
	_sheet = TextureRect.new()
	_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sheet.stretch_mode = TextureRect.STRETCH_SCALE
	_sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.add_child(_sheet)
	_marks = Control.new()       # what is written on the sheet tonight, in the sheet's own pixels
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_marks)
	_strip = ColorRect.new()     # what is said about it, and its title, never lie on the sheet itself
	_strip.color = Color(0.015, 0.012, 0.01, 0.92)
	_strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_top = -46
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.add_child(_strip)
	_cap = Label.new()
	_cap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_cap.offset_left = -420
	_cap.offset_right = 420
	_cap.offset_top = -40
	_cap.offset_bottom = -10
	_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap.add_theme_font_size_override("font_size", 20)
	_cap.add_theme_color_override("font_color", Color(1, 0.95, 0.82))
	_cap.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_cap.add_theme_constant_override("outline_size", 6)
	_dim.add_child(_cap)
	_said = Panel.new()
	_said.add_theme_stylebox_override("panel", FolkUI.lacquer())
	_said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_said.visible = false
	_dim.add_child(_said)
	_said_l = Label.new()
	_said_l.add_theme_color_override("font_color", Color(0.97, 0.95, 0.88))
	_said_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	_said.add_child(_said_l)
	_ask = Panel.new()
	_ask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask.visible = false
	_dim.add_child(_ask)
	_ask_l = Label.new()
	_ask_l.add_theme_font_size_override("font_size", 20)
	_ask_l.add_theme_color_override("font_color", Color(0.97, 0.95, 0.88))
	_ask_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ask_l.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(_ask_l)
	_layer.visible = false
	set_process(false)

# ---------------- the sheets in the rooms ----------------

## A sheet of paper: a grid that is not quite flat. Lying, its corners lift; hanging, its foot
## stands off the wall a little. Local space: x right, y up the page, z out of it.
static func sheet_mesh(w: float, h: float, hang: bool, seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var cx := r.randf_range(-0.3, 0.3)
	var lift := [r.randf_range(0.3, 1.0), r.randf_range(0.2, 0.9), r.randf_range(0.1, 0.8), r.randf_range(0.3, 1.0)]
	var amp := minf(w, h) * (0.05 if hang else 0.045)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	for j in n + 1:
		for i in n + 1:
			var u := float(i) / n
			var v := float(j) / n
			var z := 0.0
			if hang:
				z = amp * (pow(v, 2.6) * (0.55 + 0.45 * cos((u - 0.5 - cx) * 4.0)) + 0.05 * sin(u * 7.0 + v * 3.0))
			else:
				var k := 0
				for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
					z += amp * float(lift[k]) * pow(maxf(0.0, 1.0 - Vector2(u, v).distance_to(c) / 0.55), 2.0)
					k += 1
				z += amp * 0.12 * (0.5 + 0.5 * sin(u * 5.0 + cx * 9.0))
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3((u - 0.5) * w, (0.5 - v) * h, z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for q: int in [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]:
				st.add_index(q)
	st.generate_normals()
	return st.commit()

func _sheet_node(id: String, w: float, hang: bool, parent: Node3D) -> MeshInstance3D:
	var tex: Texture2D = load(DIR + id + "_s.jpg")
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.92
	m.metallic_specular = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Paper_" + id
	mi.mesh = sheet_mesh(w, w * float(tex.get_height()) / float(tex.get_width()), hang, hash(id))
	mi.material_override = m
	mi.visibility_range_end = 11.0
	parent.add_child(mi)
	return mi

func _add(id: String, mi: MeshInstance3D) -> void:
	building.things.add("paper", mi.global_transform * mi.get_aabb(), mi)
	building.things.items[-1]["doc"] = id

## On a wall: at is the middle of the sheet (world), out the way the wall faces.
func hang(id: String, at: Vector3, out: Vector3, roll: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var w: float = DOCS[id][1]
	var mi := _sheet_node(str(DOCS[id][2][0][0]), w, true, parent if parent else self)
	mi.global_transform = Transform3D(Basis.looking_at(-out, Vector3.UP) * Basis(Vector3.BACK, roll), at + out * 0.0035)
	if _tape == null:
		_tape = StandardMaterial3D.new()
		_tape.albedo_color = Color(0.72, 0.64, 0.42, 0.72)
		_tape.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tape.roughness = 0.35
		_tape.cull_mode = BaseMaterial3D.CULL_DISABLED
	# two strips of yellowed tape across its upper corners
	var h := mi.get_aabb().size.y
	for sx: float in [-1.0, 1.0]:
		var t := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(minf(0.055, w * 0.24), 0.018)
		t.mesh = q
		t.material_override = _tape
		t.position = Vector3(sx * (w * 0.5 - 0.006), h * 0.5 - 0.006, 0.0035)
		t.rotation.z = -sx * 0.75
		t.visibility_range_end = 8.0
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(t)
	_add(id, mi)
	return mi

## Lying on something: at is the middle of the sheet on that surface, toward the way its foot points
## (where someone reading it would sit).
func lay(id: String, at: Vector3, toward: Vector3, turn: float = 0.0) -> MeshInstance3D:
	var mi := _sheet_node(str(DOCS[id][2][0][0]), DOCS[id][1], false, self)
	var up := (-toward).normalized()
	mi.global_transform = Transform3D(Basis(Vector3.UP, turn) * Basis(up.cross(Vector3.UP).normalized(), up, Vector3.UP), at + Vector3.UP * 0.0025)
	_add(id, mi)
	return mi

## Every paper where it belongs. Plan centimetres; s -1 is the A flat (of the even number), 1 the B.
func place_all() -> void:
	var b := building
	var FH: float = b.FH
	var SH: float = b.SH
	var X := N(1, 0, 0)          # toward the back of the house
	var on := func(x: float, s: int, o: float, z: float) -> Vector3: return b.G(x, b.UY(s, o), z)
	var room := func(s: int) -> Vector3: return N(0, s, 0)     # away from the stairwell, on side s
	# 1F: the stair hall under the arcade
	hang("builder_ad", b.G(300, 131, 158), X, 0.02)
	hang("missing", b.G(300, -131, 156), X, -0.03)
	hang("hearing", b.G(424, SH, 146), N(0, -1, 0), 0.015)
	hang("doorman", b.G(482, SH, 170), N(0, -1, 0), 0.06)
	# 2F: the old couple's side, and the family with one child too many
	var z: float = FH
	lay("typhoon", on.call(190, -1, 262, _top(on.call(190, -1, 262, z + 45), z + 47)), room.call(-1), 0.12)
	hang("calendar", on.call(12, -1, 42, z + 162), X, 0.02)
	hang("house_tax", on.call(12, -1, 66, z + 160), X, -0.03)
	lay("contact_book", on.call(224, 1, 282, z + 76), room.call(1) * -1.0, 0.2)
	hang("fan_ad", on.call(12, 1, 42, z + 172), X, -0.02)
	# 3F: the mahjong flat, and the one that sews
	z = FH * 2
	lay("mahjong", on.call(1629, -1, 331, z + 76.4), room.call(-1), 0.5)
	lay("piecework", on.call(172, 1, 262, z + 75), room.call(1) * -1.0, -0.15)
	lay("pattern", on.call(522, 1, 419, z + 46), room.call(1) * -1.0, 0.1)
	# 4F: the lodgers, and the one who kept everything
	z = FH * 3
	hang("rent", b.G(300, -118, z + 156), X, 0.03)
	lay("exam", on.call(738, -1, 416, z + 70), room.call(-1) * -1.0, -0.12)
	lay("inspector_note", on.call(498, -1, 291, z + 35), room.call(-1), 1.45)
	lay("phonebill", on.call(376, 1, 419, z + 46), room.call(1) * -1.0, 0.08)
	lay("weekly", on.call(408, 1, 419, z + 46), room.call(1) * -1.0, -0.14)
	var st: Vector3 = on.call(1350, 1, 250, z + 50)
	lay("household", st + Vector3.UP * (_top(st, z + 50) - (z + 50)) * 0.01, room.call(1) * -1.0, 0.1)
	# the roof: his table in the old tin shack
	z = FH * float(b.floors)
	lay("plan_room", on.call(1140, 1, 318, z + 76), room.call(1) * -1.0, 0.04)
	lay("diary65", on.call(1100, 1, 318, z + 76.6), room.call(1) * -1.0, -0.12)
	hang("punchcard", on.call(1168, 1, 416, z + 136), room.call(1) * -1.0)

## The papers of the floor that is not there (eggs.gd shows and hides them with it).
func place_f35(root: Node3D, z0: float) -> void:
	var b := building
	# in front of the layers of newspaper the walls are covered with
	var put := func(id: String, at: Vector3, out: Vector3, roll: float) -> void:
		hang(id, at + out * 0.022, out, roll, root)
	put.call("law87", b.G(730, -150, z0 + 150), N(0, 1, 0), 0.02)
	put.call("meeting_poster", b.G(774, -150, z0 + 146), N(0, 1, 0), -0.03)
	put.call("lane_house", b.G(726, 150, z0 + 148), N(0, -1, 0), -0.02)
	put.call("j709", b.G(770, 150, z0 + 152), N(0, -1, 0), 0.03)
	put.call("amend", b.G(800, -124, z0 + 148), N(-1, 0, 0), 0.02)
	put.call("roster", b.G(800, 124, z0 + 146), N(-1, 0, 0), -0.02)

## How high the thing under a point really is (plan cm), from what was placed there.
func _top(at: Vector3, want: float) -> float:
	for pp: Dictionary in building.placed_props:
		var bb: AABB = pp.bb
		if at.x > bb.position.x and at.x < bb.end.x and at.z > bb.position.z and at.z < bb.end.z and absf(bb.end.y * 100.0 - want) < 14.0:
			return bb.end.y * 100.0
	return want

# ---------------- reading ----------------

const F35 := ["news", "law87", "meeting_poster", "lane_house", "j709", "amend", "roster"]

## Is there still something on the walls of 3.5F that has not been read?
func f35_left() -> bool:
	for k: String in F35:
		if not read.has(k):
			return true
	return false

func reading() -> bool:
	return doc != ""

func title(id: String) -> String:
	return str(DOCS[id][0])

## Bring a paper up; the same one again turns it on.
func open(id: String) -> void:
	if doc == id:
		next()
		return
	doc = id
	step = 0
	_steps = DOCS[id][2]
	if id == "mail":
		_steps = []
		for k in _notices.size():
			_steps.append(["notice_form", 0])
	_from = building.player.global_position if building.player else Vector3.ZERO
	_layer.visible = true
	_dim.modulate.a = 0.0
	set_process(true)
	_show(true)

func next() -> void:
	if doc == "":
		return
	step += 1
	if step >= _steps.size():
		close()
		return
	_show(false)

func close() -> void:
	if doc == "":
		return
	var was := doc
	doc = ""
	_layer.visible = false
	_sheet.texture = null           # the big picture is let go of again
	set_process(false)
	_sound(0.85)
	if was not in ["mail", "photo", "homework", "letter"] and building.story:
		building.story.emit("read_" + was)

## The words on the notice being read (the mailbox), or the sheet's name: for the tests.
func page_text() -> String:
	if doc == "mail" and step < _notices.size():
		return "\n".join(_notices[step])
	return str(_steps[step][0]) if doc != "" else ""

## The strip along the bottom, taller while somebody is speaking (hud.gd).
## (words of two lines need the caption's place too)
func strip(tall: bool, lines := 1, below := 0.0) -> void:
	_strip.offset_top = (-96.0 if tall else -46.0) - below
	_cap.visible = not tall or lines < 2

func _sound(pitch: float) -> void:
	building.play_2d("Paper" if building.sounds.has("Paper") else "Click", -10.0, pitch * randf_range(0.95, 1.08))

func _tex_of(id: String) -> Texture2D:
	if id == "family":
		return load("res://textures/T_Family1_D.jpg")
	if id.begins_with("T_"):
		return load("res://textures/%s_D.jpg" % id)
	return load(DIR + id + ".jpg")

func _show(first: bool) -> void:
	var id: String = _steps[step][0]
	var t := _tex_of(id)
	var turned: bool = _sheet.texture != t
	_sheet.texture = t
	# (the notices in the mailbox are the same printed form, filled in differently on each sheet)
	if turned or first or doc == "mail":
		_write_marks(id, t)
	_sound(1.0 if turned else 1.25)
	read[doc] = true
	if building.eggs:
		building.eggs.paper_read(doc, step, _steps.size())
	var touch: bool = building.player and building.player.hud and building.player.hud.touch_ui
	var key := L.t("互動") if touch else "E"
	var what := L.t("放回去")
	if step < _steps.size() - 1:
		var nx: Array = _steps[step + 1]
		what = L.t("靠近看") if str(nx[0]).begins_with(id) and _steps[step][1] == 0 else (L.t("看下半張") if nx[1] == 2 else (L.t("看右半邊") if nx[1] == 4 else L.t("翻過來") if doc == "photo" else L.t("下一張")))
	var n := 0
	for k in read:
		if k in DOCS:
			n += 1
	_cap.text = L.t("《%s》　%s：%s　　已讀 %d／%d") % [L.t(title(doc)), key, what, n, DOCS.size()]
	_translate()
	var to := _rect(int(_steps[step][1]))
	if _tw:
		_tw.kill()
	if turned:
		# it comes up from below, tilted a little, like a sheet lifted off a table
		_place(Rect2(to.position + Vector2(0, 60), to.size))
		_sheet.rotation = 0.03
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(_dim, "modulate:a", 1.0, 0.22 if first else 0.05)
	_tw.tween_property(_sheet, "position", to.position, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_sheet, "size", to.size, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_sheet, "rotation", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_method(func(_v: float) -> void: _fit_marks(), 0.0, 1.0, 0.34)

func _place(r: Rect2) -> void:
	_sheet.position = r.position
	_sheet.size = r.size
	_fit_marks()

func _fit_marks() -> void:
	if _sheet.texture:
		_marks.scale = Vector2.ONE * _sheet.size.x / float(_sheet.texture.get_width())

## The words of this look at the sheet, in the player's language, beside it.
func _translate() -> void:
	var t := _translation()
	_show_ask(t != "")
	_said.visible = t != "" and said_on
	if not _said.visible:
		return
	var vp := _dim.get_viewport_rect().size
	var w := SAID_W - 46.0
	var top := _ask.position.y + _ask.size.y + 8.0
	var room := vp.y - 62.0 - top - 30.0
	var font := _said_l.get_theme_font("font")
	var fs := 23
	var s := ""
	while fs >= 13:
		s = CJK.wrap(t, font, fs, w)
		if (s.count("\n") + 1) * font.get_height(fs) <= room:
			break
		fs -= 1
	_said_l.text = s
	_said_l.add_theme_font_size_override("font_size", fs)
	_said_l.add_theme_constant_override("line_spacing", 0)
	var h := (s.count("\n") + 1) * font.get_height(fs)
	_said_l.position = Vector2(20, 14)
	_said_l.size = Vector2(w, h)
	_said.size = Vector2(SAID_W - 6.0, h + 30.0)
	_said.position = Vector2(_left(), top + maxf(0.0, (vp.y - 62.0 - top - _said.size.y) * 0.4))

func _show_ask(on: bool) -> void:
	_ask.visible = on
	if not on:
		return
	var touch: bool = building.player and building.player.hud and building.player.hud.touch_ui
	_ask_l.text = L.t("譯文") + ("" if touch else "  T")
	var w := _ask_l.get_theme_font("font").get_string_size(_ask_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_ask.size = Vector2(maxf(w + 44.0, 120.0), 56.0 if touch else 40.0)
	_ask.position = Vector2(_left(), 12.0)
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0.36, 0.09, 0.07, 0.92) if said_on else Color(0.05, 0.045, 0.04, 0.85)
	f.border_color = Color(0.85, 0.66, 0.36, 0.9 if said_on else 0.5)
	f.set_border_width_all(2)
	f.set_corner_radius_all(8)
	_ask.add_theme_stylebox_override("panel", f)

func toggle_words() -> void:
	if doc == "" or not _ask.visible:
		return
	said_on = not said_on
	_translate()
	var to := _rect(int(_steps[step][1]))
	if _tw:
		_tw.kill()
	_dim.modulate.a = 1.0
	_sheet.rotation = 0.0
	_place(to)

func _left() -> float:
	var hud = building.player.hud if building.player else null
	return 12.0 + (hud.safe_margins.x if hud else 0.0)

func _translation() -> String:
	if L.code == "zh":
		return ""
	if doc == "mail":
		var r: Array = _notices[step]
		return "\n".join([L.t("違章建築拆除通知單"), "", L.t("文號：%s") % str(r[0]).get_slice(" ", 1), L.t("查報日期：%s") % L.date_of(str(r[1])),
			L.t("違建地點：%s") % L.t(str(r[2]).get_slice("　", 1)), L.t("違建情形：%s") % L.t(str(r[3])),
			L.t("稽查員簽名：%s") % L.t(L.date_of(str(r[4]))), L.t("備註：%s") % L.t(str(r[5]))])
	return L.paper(doc, step)

## Where the sheet goes for a view of it, in the screen's own units.
func _rect(view: int) -> Rect2:
	var vp := _dim.get_viewport_rect().size
	var ts := _sheet.texture.get_size()
	var room := Rect2(16, 14, vp.x - 32, vp.y - 62)
	if _said.visible:
		room.position.x = _left() + SAID_W + 6.0
		room.size.x = vp.x - room.position.x - 16.0
	var whole := minf(room.size.x / ts.x, room.size.y / ts.y)
	var k := whole
	if view in [1, 2]:
		k = clampf(room.size.y / (ts.y * 0.54), whole, room.size.x * 0.74 / ts.x)
	elif view in [3, 4]:
		k = clampf(room.size.x * 0.72 / (ts.x * 0.52), whole, room.size.y / ts.y * 1.3)
	var sz := ts * maxf(k, whole)
	var p := room.position + (room.size - sz) * 0.5
	match view:
		1: p.y = room.position.y
		2: p.y = room.end.y - sz.y
		3: p.x = room.get_center().x - sz.x * 0.26
		4: p.x = room.get_center().x - sz.x * 0.74
	return Rect2(p, sz)

## Tonight's writing: the notices are filled in, and the last line of the household register is
## dated with today's date.
func _write_marks(id: String, _t: Texture2D) -> void:
	for c in _marks.get_children():
		c.queue_free()
	if doc == "mail":
		var rows: Array = _notices[step]
		for i in rows.size():
			_mark(str(rows[i]), Vector2(306, 190 + 150 * i), Vector2(620, 150), 40)
		_mark("第 %d／%d 張" % [step + 1, _notices.size()], Vector2(640, 1330), Vector2(300, 50), 30)     # zh only
	elif id == "household":
		var d := Time.get_datetime_dict_from_system()
		_mark("民國%d年%d月%d日遷入" % [int(d.year) - 1911, int(d.month), int(d.day)], Vector2(812, 672), Vector2(560, 110), 40, Color(0.55, 0.1, 0.08))     # zh only

func _mark(s: String, at: Vector2, size_: Vector2, fs: int, c: Color = INK_BLUE) -> void:
	var l := Label.new()
	l.text = s
	l.position = at
	l.size = size_
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", HAND)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.add_child(l)

func _process(_dt: float) -> void:
	var p = building.player
	if p == null:
		return
	# walking off, being caught, an ending: the paper goes back by itself
	if p.global_position.distance_to(_from) > 0.7 or (building.eggs and building.eggs.ending != "") or building.finished:
		close()

## A tap on the paper itself turns it on as well (the buttons keep working); Esc puts it back.
func _input(e: InputEvent) -> void:
	if doc == "":
		return
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_T:
		toggle_words()
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenTouch and e.pressed and _ask.visible and _ask.get_global_rect().grow(10.0).has_point(e.position):
		toggle_words()
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenTouch:
		if e.pressed:
			_tap[e.index] = [e.position, Time.get_ticks_msec()]
		elif _tap.has(e.index):
			var a: Array = _tap[e.index]
			_tap.erase(e.index)
			var w := get_viewport().get_visible_rect().size.x
			if (a[0] as Vector2).distance_to(e.position) < 24.0 and Time.get_ticks_msec() - int(a[1]) < 350 \
					and e.position.x > w * 0.3 and e.position.x < w * 0.68:
				next()
