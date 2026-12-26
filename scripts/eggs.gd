extends Node3D
## Easter eggs, the four hidden memory fragments, and the five endings.
##
##  The tools turn on you:
##   - the rangefinder reads 0.15 m down an empty corridor, with a breath at your ear
##   - stay on a floor too long and the permit drawing grows a red figure marked 待拆
##   - spray 拆 on an altar, a tablet or a family photo and every reflection after that
##     wears it on its forehead (and the building settles the account on the roof: 《業障》)
##  The old walk-up:
##   - a water meter for a flat that was bricked up years ago, spinning; rusty drips make footprints
##   - the intercom: a polite auntie asking whether the one behind you is from the city too
##   - the 2F mailbox, stuffed with demolition notices from the 1990s to yesterday
##  Folk taboo, space out of joint:
##   - the peephole of a door that won't open: someone looks back, and in their pupil, the back of your head
##   - incense ash that grows upward until the sticks turn out to be rusty rebar
##   - go back down from 4F and the landing is 3.5F, papered over with old news
##   - pause near the effigies or an altar and leave it: something comes closer in the blurred background
##
##  Memory fragments (silent flags): mailbox to the last notice / intercom + the meter /
##  the newspaper at 3.5F / the rebar + 0.15 m on 4F. All four, nothing desecrated, and the roof
##  goes quiet: the mirror by the water tanks reads 0.15 m, and spraying it ends in 《結案》.

const Bed := preload("res://scripts/bed.gd")
const L := preload("res://scripts/lang.gd")
const L_ME := 1 << 19          # the player's own body: only the peephole camera sees it
const FRAG := ["mail", "intercom", "meter", "newspaper", "rebar", "range"]

var building: Node3D
var font: Font
var flags := {"mail": false, "intercom": false, "meter": false, "newspaper": false, "rebar": false, "range": false}
var cursed := false
var true_route := false
var ending := ""               # "", "BE1", "BE2", "BE3", "NE", "TE"
var numbers: Array = []        # Label3D per floor landing (index = floor)
var surfaces: Array = []       # reflective surfaces
var ui: CanvasLayer
var _t := 0.0
var folk: Node3D               # more of them (folk.gd)

# reflection
var _refl: MeshInstance3D
var _refl_mark: MeshInstance3D
var _refl_mat: ShaderMaterial
var _mark_mat: ShaderMaterial
var _sil_tex: ImageTexture
var _sil_fog: ImageTexture
var _spray_tex: Texture2D

# player body for the peephole camera
const Mirrors := preload("res://scripts/mirrors.gd")
var _me: Node3D
var _me_mark: MeshInstance3D
var _me_torch: Node3D
var _me_lens: StandardMaterial3D
var _me_bounce: OmniLight3D
var _me_head: Node3D
var _me_sk: Skeleton3D
var _me_mats: Array = []      # [first-person material, the mirror copy's]
var _me_items := {}           # first-person item -> its copy on L_ME, for the mirror
var mirrors: Mirrors
var _cull_done := false

# mailbox / paper UI
var _notices: Array = []

# intercom
var _intercom: Node3D
var _buzz_t := 0.0
var _buzzing := false
var _intercom_led: StandardMaterial3D
var _static_wav: AudioStreamWAV
var _beep_wav: AudioStreamWAV
var _tick_wav: AudioStreamWAV

# meters
var _meters: Node3D
var _needles: Array = []
var _meter_on := false
var _meter_t := 0.0
var _drops: Array = []         # [mesh, target_y, velocity, foot_index]
var _feet: Array = []          # placed footprint meshes
var _foot_mat: StandardMaterial3D
var _next_drop := 0.0
var _tick: AudioStreamPlayer3D

# 3.5F
var _f35: Node3D
var _f35_normal: Array = []
var _f35_on := false
var _f35_read := false
var _visited_4f := false

# peephole
var _peep_view: Control
var _peep_t := -1.0
var _sub: SubViewport
var _sub_cam: Camera3D
var _sub_light: OmniLight3D
var _peep_door: Node3D

# incense
var _ash: Array = []           # per shrine: {t, state, nodes}

# rangefinder
var _was_ranging := false
var _fake_t := 0.0
var _fake_floors := {}
var _beep_t := 0.0

# plan mark
var _stay := 0.0
var _stay_floor := -1
var mark := {}                 # {floor, pos (Vector2, Godot xz), state}
var _trail: Array = []
var _trail_t := 0.0

# pause
var _pause_on := false
var _pause_t := 0.0
var _pause_fig: MeshInstance3D = null
var _pause_armed := false
var ash_piles := 0

# ---------------- the CRTs: every flat's set can be switched on ----------------
const TV_LINES := [
	"新聞快報：苓雅區一名稽查員夜間勘查失聯。\n新聞上的日期……是明天。",
	"地方戲曲。每個人的臉都打了馬賽克。\n唱到一半，字幕多出一句：「伊佇你後壁。」",
	"神將遶境的實況轉播。\n字幕寫著：隊伍繞過永泰街。今年也沒有進來。",
	"家庭代工的廣告：在家輕鬆賺。\n材料那一欄，寫著「頭髮」。",
	"收播了。滿天的天燈往上飄，沒有一盞寫著名字。\n字幕慢慢浮出來：「晚安，阿測。」",
	"監視器畫面，四樓走廊。一個拿手電筒的人背對鏡頭。\n每跳一格，走廊那頭的女人就近一步。……那個人，是你。",
]
var tv_sets: Array = []        # {screen, mat, light, hum, on, seen, ch}
var tv_all := false
var _tv_t := 0.0
var _tv_story := -1.0

# roof
var _cav_front: Node3D
var _cav_body: StaticBody3D
var _skel: Node3D
var _cav_light: OmniLight3D
var _roof_mirror_c := Vector3.ZERO
var _roof_glass: ShaderMaterial
var _roof_palm: MeshInstance3D       # the hand from the other side of the glass
var _roof_looks := 0                 # how often the mirror has been looked into on purpose
var _twelfth: Node3D                 # the one among your reflections that is not you
var _twelfth_t := -1.0
var _twelfth_yaw := 0.0

# ending
var _end_layer: ColorRect
var _end_box: VBoxContainer
var _end_card: Control
var _end_seal: Control
var _end_kind: Label
var _end_title: Label
var _end_line: Label
var _end_hint: Label
var _end_ready := false
var be1_bride: Node3D = null   # 《入贅》: the bride standing past the slippers
var leaving := false            # the player tapped the ending card: back to the title
var _ne_out := false
var _ne_flipped := false
var _ne_t := 0.0
var _ne_still := 0.0        # how long you have stood by one of those numbers
var _shake := 0.0

func _player() -> Node3D:
	return building.player if building else null

func G(x: float, y: float, z: float) -> Vector3:
	return Vector3(y, z, -x) * 0.01

func N(x: float, y: float, z: float) -> Vector3:
	return Vector3(y, z, -x)

func UY(s: int, off: float) -> float:
	return s * (building.SH + off)

# ==========================================================================================
# setup
# ==========================================================================================

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if building == null:
		return
	font = load("res://fonts/WeijianSans.ttf")
	_spray_tex = load("res://textures/T_Spray_D.png")
	_static_wav = _make_static(1.3)
	_beep_wav = _make_beep()
	_tick_wav = _make_tick()
	_build_ui()
	_build_numbers()
	mirrors = Mirrors.new()
	mirrors.name = "Mirrors"
	mirrors.mobile = building.mobile
	mirrors.res = 480 if building.mobile else 720
	add_child(mirrors)
	_build_mid_mirrors()
	_build_bath_mirrors()
	_build_dresser_mirrors()
	_build_door_mirrors()
	_build_unit_glass()
	_build_reflection()
	_build_me()
	_build_mailbox()
	_build_intercom()
	_build_meters()
	_build_sealed_door()
	_build_peephole_door()
	_build_f35()
	_build_photos()
	_build_roof_cavity()
	_build_city_lights()
	_build_tvs()
	folk = preload("res://scripts/folk.gd").new()
	folk.name = "Folk"
	folk.building = building
	folk.eggs = self
	add_child(folk)
	_notices = _make_notices()
	building.papers._notices = _notices

func _mat(c: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _lib(key: String) -> Material:
	return building.lib.get_mat(key)

func _mi(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

## Box in plan centimetres.
func _box(parent: Node3D, mat: Material, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> MeshInstance3D:
	var a := G(x0, y0, z0)
	var b := G(x1, y1, z1)
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var bm := BoxMesh.new()
	bm.size = (hi - lo).max(Vector3(0.002, 0.002, 0.002))
	return _mi(bm, mat, (lo + hi) * 0.5, parent)

func _body(parent: Node3D, layer: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, egg: String) -> StaticBody3D:
	var a := G(x0, y0, z0)
	var b := G(x1, y1, z1)
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	if egg != "":
		sb.set_meta("egg", egg)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (hi - lo).max(Vector3(0.01, 0.01, 0.01))
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	sb.position = (lo + hi) * 0.5
	return sb

static func _face_basis(n: Vector3) -> Basis:
	if absf(n.y) > 0.9:
		return Basis.looking_at(-n, Vector3(0, 0, -1))
	return Basis.looking_at(-n, Vector3.UP)

## Quad at a Godot-space point, facing n.
func _quad(parent: Node3D, mat: Material, at: Vector3, w: float, h: float, n: Vector3, tilt: float = 0.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var mi := _mi(q, mat, at, parent)
	mi.basis = _face_basis(n) * Basis(Vector3(0, 0, 1), tilt)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A piece of 春聯 (chunlian.gd) on a thing of ours.
func _chun(parent: Node3D, key: String, r: Rect2, at: Vector3, w: float, h: float, n: Vector3, turn: float) -> void:
	var b := MeshBuilder.new(building.lib)
	b.whole = true
	building.Chun.paste(b, key, r, at, w, h, n, turn)
	b.finalize(parent)

func _label(parent: Node3D, text: String, at: Vector3, n: Vector3, size: int, px: float, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = size
	l.pixel_size = px
	l.modulate = c
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	parent.add_child(l)
	l.position = at
	l.basis = _face_basis(n)
	return l

func _tex_mat(t: Texture2D, alpha: bool = true, rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.roughness = rough
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

# ---------------- spray-painted floor numbers on every landing ----------------

func _build_numbers() -> void:
	var red := Color(0.5, 0.05, 0.04)
	for f in building.floors + 1:
		var z0: float = f * building.FH
		var zl := 268.0 if f == 0 else z0 + 262.0
		if f == building.floors:
			zl = z0 + 244.0
		var t := "R" if f == building.floors else "%dF" % (f + 1)
		var l := _label(self, t, G(300.7, 0, zl), N(1, 0, 0), 200, 0.0013, red)
		l.rotation.z += randf_range(-0.04, 0.04)
		numbers.append(l)

# ---------------- gift mirrors on the mid landings, the flats' windows ----------------

var _mid_mirrors := {}

func _build_mid_mirrors() -> void:
	var gold := _mat(Color(0.85, 0.66, 0.24), 0.4, 0.8)
	# silvered glass: picks up the flashlight and the dim stairwell, so a dark shape shows in it
	var glass := _mat(Color(0.46, 0.48, 0.5), 0.07, 0.85)
	glass.emission_enabled = true
	glass.emission = Color(0.16, 0.17, 0.19)
	glass.emission_energy_multiplier = 0.35
	for f in building.floors:
		var side := -1 if f % 2 == 0 else 1
		var z0: float = f * building.FH + 155.0
		var n: Vector3 = N(0, -side, 0)
		var wy: float = side * building.SH
		var node := Node3D.new()
		node.name = "GiftMirror_%d" % f
		add_child(node)
		# 賀匾鏡: a red-lacquered frame, the glass, gold characters painted on it. The one over the
		# water meters is a shorter one, hung above them.
		var lo := 108.0 if f == 2 else 78.0
		var mh := (198.0 - lo - 16.0) * 0.01
		var mz := z0 + (lo + 198.0) * 0.5 + 2.0
		_box(node, _lib("RedWood"), 710, 790, wy - side * 3.0, wy, z0 + lo, z0 + 198)
		var mq := _quad(node, glass, G(750, wy - side * 3.1, mz), 0.68, mh, n)
		mirrors.add(mq, G(750, wy - side * 3.1, mz), n, 0.68, mh)
		# the gold characters are painted on the glass: the mirror camera must not see them from behind
		_label(node, "新居誌慶", G(750, wy - side * 3.2, z0 + 182), n, 64, 0.0011, Color(0.95, 0.72, 0.25)).layers = Mirrors.L_MIRROR     # zh only
		_label(node, "鄰長　林○○　敬賀", G(750, wy - side * 3.2, z0 + lo + 18), n, 40, 0.0009, Color(0.95, 0.72, 0.25)).layers = Mirrors.L_MIRROR     # zh only
		var sp := G(750, wy - side * 3.15, mz)
		surfaces.append({"c": sp, "n": n, "w": 0.66, "h": mh - 0.04, "fog": false, "node": node})
		_mid_mirrors[f] = node

## A mirror over every bathroom basin, in a chromed frame with a glass shelf under it.
func _build_bath_mirrors() -> void:
	for f in range(1, building.floors):
		for sd in [-1, 1]:
			var z0: float = f * building.FH
			var node := Node3D.new()
			node.name = "BathMirror_%d_%d" % [f, sd]
			add_child(node)
			var wy: float = UY(sd, 132)
			var n: Vector3 = N(0, sd, 0)
			_box(node, _lib("Steel"), 1180, 1240, wy, wy + sd * 1.2, z0 + 112, z0 + 180)
			_box(node, _mat(Color(0.75, 0.82, 0.8), 0.1, 0.0), 1182, 1238, wy, wy + sd * 12.0, z0 + 106, z0 + 107)
			var c := G(1210, wy + sd * 1.3, z0 + 146)
			var mq := _quad(node, _mat(Color(0.1, 0.1, 0.11), 0.1, 0.9), c, 0.56, 0.64, n)
			mirrors.add(mq, c, n, 0.56, 0.64)
			surfaces.append({"c": c, "n": n, "w": 0.54, "h": 0.62, "fog": false, "node": node})

## The glass of the dressing tables.
func _build_dresser_mirrors() -> void:
	for d: Dictionary in building.dressers:
		var n: Vector3 = N(0, -d.s, 0)
		var c := G(d.x, UY(d.s, d.o), d.z)
		var mq := _quad(self, _mat(Color(0.1, 0.1, 0.11), 0.1, 0.9), c, d.w * 0.01, d.h * 0.01, n)
		mq.name = "DresserMirror"
		mirrors.add(mq, c, n, d.w * 0.01, d.h * 0.01)

## The full-length glass on a wardrobe's door, which swings with it.
func _build_door_mirrors() -> void:
	for q: MeshInstance3D in building.find_children("DoorMirror*", "MeshInstance3D", true, false):
		mirrors.add_moving(q)

func _build_unit_glass() -> void:
	for f in range(1, building.floors):
		for s in [-1, 1]:
			# the front window's glass reflects for real (mirrors.gd): a faint live picture of you
			var c := G(7.4, UY(s, 155), f * building.FH + 160)
			var gq := _quad(self, _mat(Color(0, 0, 0), 1.0, 0.0), c, 1.48, 1.34, N(1, 0, 0))
			mirrors.add(gq, c, N(1, 0, 0), 1.48, 1.34, 0.0, true)
			surfaces.append({"c": c, "n": N(1, 0, 0), "w": 1.46, "h": 1.32, "fog": false, "node": gq})

# ---------------- the reflection itself ----------------

const REFL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 m_c;
uniform vec3 m_u;
uniform vec3 m_v;
uniform vec2 m_half;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 d = wp - m_c;
	if (abs(dot(d, m_u)) > m_half.x || abs(dot(d, m_v)) > m_half.y) discard;
	vec4 t = texture(tex, UV) * tint;
	ALBEDO = t.rgb;
	ALPHA = t.a;
}
"""

func _build_reflection() -> void:
	_sil_tex = _silhouette(0.05)
	_sil_fog = _silhouette(0.35)
	var sh := Shader.new()
	sh.code = REFL_SHADER
	_refl_mat = ShaderMaterial.new()
	_refl_mat.shader = sh
	_refl_mat.set_shader_parameter("tex", _sil_tex)
	_refl_mat.set_shader_parameter("tint", Color(1, 1, 1, 0.85))
	_refl_mat.render_priority = 1
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = sh
	_mark_mat.set_shader_parameter("tex", _spray_tex)
	_mark_mat.set_shader_parameter("tint", Color(0.95, 0.08, 0.05, 0.95))
	_mark_mat.render_priority = 2
	var q := QuadMesh.new()
	q.size = Vector2(0.24, 0.3)
	_refl = _mi(q, _refl_mat, Vector3.ZERO, self)
	_refl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refl.visible = false
	var qm := QuadMesh.new()
	qm.size = Vector2(0.11, 0.09)
	_refl_mark = _mi(qm, _mark_mat, Vector3(0, 0.088, 0.001), _refl)
	_refl_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refl_mark.visible = false

## Head and shoulders, from the front, in the dark (eyes at v = 0.31).
func _silhouette(blur: float) -> ImageTexture:
	var w := 96
	var h := 120
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := (x + 0.5) / w
			var v := (y + 0.5) / h
			var dh := Vector2((u - 0.5) / 0.19, (v - 0.3) / 0.23).length() - 1.0
			var ds := Vector2((u - 0.5) / 0.5, (v - 0.98) / 0.38).length() - 1.0
			var dn := maxf(absf(u - 0.5) / 0.09, absf(v - 0.55) / 0.12) - 1.0
			var d := minf(dh, minf(ds, dn))
			var a := clampf(0.5 - d / maxf(blur, 0.02), 0.0, 1.0)
			a *= clampf((1.02 - v) / 0.25, 0.0, 1.0)
			var lum := 0.05
			if dh < 0.0:
				lum = 0.07 + 0.06 * clampf(1.0 - absf(u - 0.5) * 5.0, 0.0, 1.0)
				for ex in [0.43, 0.57]:
					if Vector2((u - ex) / 0.035, (v - 0.31) / 0.018).length() < 1.0:
						lum = 0.015
			img.set_pixel(x, y, Color(lum, lum * 0.95, lum * 0.92, a * 0.9))
	return ImageTexture.create_from_image(img)

func _update_reflection() -> void:
	var p := _player()
	if p == null or not p.cam:
		return
	if mirrors.torch == null:
		mirrors.torch = p.get("flash")
	mirrors.update(p.cam)
	_me_mark.visible = cursed
	# every mirror and window reflects for real (mirrors.gd): your own body (L_ME), with the 拆 on
	# your forehead once you're cursed. The flat drawn silhouette is no longer shown anywhere.
	_refl.visible = false
	_refl_mark.visible = false

# ---------------- your own body, for the peephole ----------------

func _vest(parent: Node3D, center: Vector3, w: float, h: float, d: float, layer: int, front: float = -1.0) -> void:
	# front: the z direction the wearer faces; the big print goes on the back, the small one on the chest
	var fluo := _mat(Color(0.72, 0.86, 0.08), 0.7)
	var strip := _mat(Color(0.75, 0.76, 0.78), 0.3, 0.6)
	for side in [-1.0, 1.0]:
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, 0.012)
		var m := _mi(bm, fluo, center + Vector3(0, 0, side * d * 0.5), parent)
		m.layers = layer
		for k in 2:
			var sm := BoxMesh.new()
			sm.size = Vector3(w * 1.01, 0.035, 0.014)
			var st := _mi(sm, strip, center + Vector3(0, -h * 0.15 - k * h * 0.25, side * d * 0.5), parent)
			st.layers = layer
	var lb := _label(parent, "違建稽查", center + Vector3(0, h * 0.25, -front * (d * 0.5 + 0.009)), Vector3(0, 0, -front), 48, 0.0018, Color(0.08, 0.08, 0.08))     # zh only
	lb.layers = layer
	var lf := _label(parent, "市政府", center + Vector3(w * 0.22 * front, h * 0.3, front * (d * 0.5 + 0.009)), Vector3(0, 0, front), 32, 0.0011, Color(0.08, 0.08, 0.08))     # zh only
	lf.layers = layer

func _build_me() -> void:
	_me = Node3D.new()
	_me.name = "MyBack"
	add_child(_me)
	# a real person, not primitives: sculpted head, uniform shirt, the vest, trousers, shoes
	var person: GDScript = load("res://scripts/person.gd")
	var head: Node3D = person.build(_me, L_ME)
	# the 拆 you painted on yourself (only after the altar)
	var mq := QuadMesh.new()
	mq.size = Vector2(0.075, 0.06)
	var mm := StandardMaterial3D.new()
	mm.albedo_texture = _spray_tex
	mm.albedo_color = Color(0.85, 0.05, 0.03)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fh: Array = person.forehead()
	var fore: Vector3 = fh[0]
	var fn: Vector3 = fh[1]
	_me_mark = _mi(mq, mm, fore + fn * 0.003, head)
	# the quad faces +z: turn it to face out of the forehead
	_me_mark.basis = Basis.looking_at(-fn, Vector3.UP)
	_me_mark.layers = L_ME
	_me_mark.visible = false
	var torch := CylinderMesh.new()
	torch.top_radius = 0.022; torch.bottom_radius = 0.018; torch.height = 0.2
	# the torch in your hand, pointing ahead, its lens just past your fingers; it moves to the
	# other hand while the right one holds the rangefinder or the can (_update_me_pose)
	var grip: Vector3 = person.grip()
	_me_torch = Node3D.new()
	_me_torch.name = "Torch"
	_me.add_child(_me_torch)
	_me_torch.position = grip
	var tm := _mi(torch, _mat(Color(0.08, 0.08, 0.09), 0.35, 0.6), Vector3(0, 0, -0.04), _me_torch)
	tm.rotation.x = PI * 0.5
	tm.layers = L_ME
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lens := CylinderMesh.new()
	lens.top_radius = 0.02; lens.bottom_radius = 0.02; lens.height = 0.004
	_me_lens = StandardMaterial3D.new()
	_me_lens.albedo_color = Color(1.0, 0.95, 0.85)
	_me_lens.emission_enabled = true
	_me_lens.emission = Color(1.0, 0.93, 0.8)
	_me_lens.emission_energy_multiplier = 6.0
	var ln := _mi(lens, _me_lens, Vector3(0, 0, -0.142), _me_torch)
	ln.rotation.x = PI * 0.5
	ln.layers = L_ME
	ln.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_me_head = head
	var sks := _me.find_children("*", "Skeleton3D", true, false)
	_me_sk = sks[0] if sks.size() > 0 else null
	# the torch beam coming back off the wall in front of you lights your own face and chest
	var bounce := OmniLight3D.new()
	bounce.light_cull_mask = L_ME
	bounce.light_color = Color(1.0, 0.9, 0.78)
	bounce.light_energy = 0.55
	bounce.omni_range = 1.6
	bounce.omni_attenuation = 1.4
	bounce.shadow_enabled = false
	bounce.position = Vector3(0.05, 1.35, -0.75)
	_me.add_child(bounce)
	_me_bounce = bounce
	for c in _me.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sub = SubViewport.new()
	_sub.size = Vector2i(256, 256)
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sub)
	_sub_cam = Camera3D.new()
	_sub_cam.fov = 48.0
	_sub_cam.cull_mask = 0xFFFFF & ~(1 << 17)   # not the first-person hands
	_sub_cam.current = true
	_sub.add_child(_sub_cam)
	_sub_light = OmniLight3D.new()
	_sub_light.light_energy = 0.0
	_sub_light.omni_range = 2.2
	_sub_light.light_color = Color(1.0, 0.85, 0.7)
	add_child(_sub_light)

## In a live mirror you see yourself as you are: the head where you look, the rangefinder,
## the can or the drawing in your hands where they are on screen, the torch in the free hand
## (lit only while it is on).
func _update_me_pose(p: Node3D) -> void:
	if _me_sk == null or not mirrors.live() or not ("hands" in p) or p.hands == null:
		return
	var h = p.hands
	if _me_items.is_empty():
		for it in [h.rangefinder, h.can, h.sheet, h.torch]:
			var c: Node3D = it.duplicate()
			add_child(c)
			c.top_level = true
			for g in [c] + c.find_children("*", "", true, false):
				if g is GeometryInstance3D:
					var gi := g as GeometryInstance3D
					gi.layers = L_ME
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					# the hands are drawn squeezed toward the eye so they never sink into a wall;
					# in the mirror they are where they are
					var bm := gi.material_override as BaseMaterial3D
					if bm and bm.use_z_clip_scale:
						var m2 := bm.duplicate() as BaseMaterial3D
						m2.use_z_clip_scale = false
						gi.material_override = m2
						_me_mats.append([bm, m2])
			_me_items[it] = c
	for pair in _me_mats:
		(pair[1] as BaseMaterial3D).albedo_texture = (pair[0] as BaseMaterial3D).albedo_texture
		(pair[1] as BaseMaterial3D).albedo_color = (pair[0] as BaseMaterial3D).albedo_color
	for it in _me_items:
		var c: Node3D = _me_items[it]
		c.visible = (it as Node3D).is_visible_in_tree()
		if c.visible:
			c.global_transform = (it as Node3D).global_transform
	var scr: Label3D = h._screen
	var scr2: Array = (_me_items[h.rangefinder] as Node).find_children("*", "Label3D", true, false)
	if scr2.size() > 0:
		(scr2[0] as Label3D).text = scr.text
	var mist: Array = (_me_items[h.can] as Node).find_children("*", "CPUParticles3D", true, false)
	if mist.size() > 0:
		(mist[0] as CPUParticles3D).emitting = h._mist.emitting
	var item: String = h._item
	var plan: bool = h._plan_w > 0.3
	var inv: Transform3D = _me_sk.global_transform.affine_inverse()
	var live := {"pitch": clampf(p.pitch, -0.9, 0.9) * 0.75}
	var person: GDScript = load("res://scripts/person.gd")
	var th: String = h.torch_hand
	var ph: String = h.plan_hand
	if item != "" or (plan and ph == "R") or th == "R" or h._ho_t >= 0.0:
		live["r_wrist"] = inv * (h.right.global_transform * Vector3(0.005, 0.0096, 0.05))
		live["r_dir"] = (inv.basis * (h.right.global_basis * Vector3(0, 0, -1))).normalized()
		live["r_curl"] = 0.8 if (item != "" or th == "R") else 0.4
	if (plan and ph == "L") or th == "L" or h._ho_t >= 0.0:
		# the torch (or the drawing) in the left hand: it follows the first-person hand
		live["l_wrist"] = inv * (h.left.global_transform * Vector3(-0.005, 0.0096, 0.05))
		live["l_dir"] = (inv.basis * (h.left.global_basis * Vector3(0, 0, -1))).normalized()
		live["l_curl"] = 1.0 if th == "L" else 0.4
	var drop: float = p.seat_drop() if p.has_method("seat_drop") else 0.0
	if drop > 0.01:
		live.merge(p.seat_pose())   # thighs forward, shins down to the floor
	if not live.has("r_wrist"):
		live["r_down"] = true   # nothing in the right hand: it hangs at your side, not held up empty
	# the torch's light on your own face only while it is on
	_me_bounce.visible = p.flash != null and p.flash.visible
	var _g: Array = person.pose_live(_me_sk, live)
	# the torch itself is the first-person one, copied onto the mirror layer with the other items
	_me_torch.visible = false
	# the 拆 on your forehead goes with the head
	var hd: int = _me_sk.find_bone("Bip01 Head")
	var piv: Vector3 = _me_sk.global_transform * _me_sk.get_bone_global_pose(hd).origin
	var ax: Vector3 = (_me_sk.global_basis * Vector3.RIGHT).normalized()
	_me_head.global_transform = Transform3D(Basis(ax, -float(live["pitch"])), piv) * Transform3D(Basis(), -piv) * _me.global_transform

# ---------------- 2F: the rusty mailbox ----------------

func _build_mailbox() -> void:
	var z0: float = building.FH
	var n := Node3D.new()
	n.name = "Mailbox"
	add_child(n)
	var rust := _lib("Iron")
	_box(n, rust, 300, 313, -146, -96, z0 + 104, z0 + 152)
	for k in 2:
		var y0 := -146.0 + k * 25.0
		# each flat has its own little hinged door, with a slot, a name card and a lock
		_box(n, rust, 313, 314, y0 + 1.5, y0 + 23.5, z0 + 107, z0 + 149)
		_box(n, _lib("Black"), 314, 314.5, y0 + 4, y0 + 21, z0 + 140, z0 + 142.5)
		_box(n, _lib("Paper"), 314, 314.3, y0 + 5, y0 + 20, z0 + 126, z0 + 134)
		_label(n, "二樓之一" if k == 0 else "二　樓", G(314.5, y0 + 12.5, z0 + 130), N(1, 0, 0), 48, 0.0011, Color(0.12, 0.08, 0.05))     # zh only
		_box(n, _lib("Steel"), 314, 315, y0 + 18, y0 + 21, z0 + 113, z0 + 119)
		_box(n, _lib("Black"), 315, 315.2, y0 + 19.2, y0 + 19.8, z0 + 114.5, z0 + 117.5)
		# yellowed paper jammed in the slot
		var pm := _lib("Paper")
		var sheet := _quad(n, pm, G(315, y0 + 12.5, z0 + 150), 0.15, 0.07, N(1, 0, 0.6).normalized(), randf_range(-0.2, 0.2))
		sheet.position.y += 0.01
	_body(n, 1, 300, 316, -147, -95, z0 + 103, z0 + 158, "mailbox")
	building.decal("T_Grime_D.png", 300, -121, z0 + 100, Vector3(1, 0, 0), 60, 50, 0.7)

func _roc(d: Dictionary) -> String:
	return "民國%d年%d月%d日" % [int(d.year) - 1911, int(d.month), int(d.day)]     # zh only

func _make_notices() -> Array:
	var today := Time.get_datetime_dict_from_system()
	var tu := Time.get_unix_time_from_datetime_dict(today)
	var yest := Time.get_datetime_dict_from_unix_time(tu - 86400)
	var rows := [
		["民國83年3月2日", "二樓之一", "樓梯間增設隔間牆", "陳○○", "限期三十日內自行拆除。"],
		["民國87年8月14日", "三樓", "後陽台外推加蓋", "林○○", "屋主拒絕簽收。"],
		["民國91年5月20日", "頂樓", "加蓋鐵皮屋一間", "（字跡被水暈開）", "現場無人應門，已張貼公告。"],
		["民國96年11月3日", "四樓之一", "走廊封閉改建房間", "黃○○", "屋主表示：那間本來就有。"],
		["民國101年2月9日", "頂樓", "加蓋鐵皮屋二間", "林○○", "逾期未拆，再行通知。"],
		["民國105年12月18日", "頂樓", "加蓋房間一間（灰泥牆）", "（空白）", "承辦人會勘後未歸，本案暫停。"],
		["民國110年6月30日", "二樓", "客廳加設夾層", "許○○", "屋主表示：裡面住的是家裡的人。"],
		[_roc(yest), "頂樓", "水塔旁畸零牆一面", _roc(today), "屋主不願配合，已就地封牆。"],
	]
	var out: Array = []
	var i := 0
	for r in rows:
		i += 1
		# the six boxes of the form, from the top (tools/make_papers.py notice_form)
		out.append(["高市違拆字第 %07d 號" % (830302 + i * 4117), r[0], "苓雅區永泰街七十七號　%s" % r[1], r[2], r[3], r[4]])     # zh only
	return out

# ---------------- 3F: the intercom ----------------

func _build_intercom() -> void:
	var z0: float = 2 * building.FH
	_intercom = Node3D.new()
	_intercom.name = "Intercom"
	add_child(_intercom)
	var ivory := _mat(Color(0.8, 0.77, 0.66), 0.6)
	_box(_intercom, ivory, 300, 304.5, 115, 130, z0 + 138, z0 + 164)
	for k in 5:
		_box(_intercom, _lib("Black"), 304.5, 305, 118, 127, z0 + 152 + k * 2.0, z0 + 152.8 + k * 2.0)
	_box(_intercom, _mat(Color(0.92, 0.9, 0.84), 0.5), 304.5, 305.6, 119, 126, z0 + 141, z0 + 146)
	_label(_intercom, "通話", G(305.8, 122.5, z0 + 143.5), N(1, 0, 0), 20, 0.0007, Color(0.2, 0.2, 0.2))     # zh only
	_intercom_led = _mat(Color(0.3, 0.02, 0.02), 0.4)
	_intercom_led.emission_enabled = true
	_intercom_led.emission = Color(1, 0.05, 0.02)
	_intercom_led.emission_energy_multiplier = 0.0
	var led := SphereMesh.new()
	led.radius = 0.004; led.height = 0.008
	_mi(led, _intercom_led, G(305, 128, z0 + 160), _intercom)
	_body(_intercom, 1, 300, 307, 113, 132, z0 + 136, z0 + 166, "intercom")
	# its wire, stapled up the wall
	_box(_intercom, ivory, 300, 300.8, 122, 123, z0 + 164, z0 + 290)

func _buzz() -> void:
	var at := G(305, 122, 2 * building.FH + 150)
	_play3d(_static_wav, at, -4.0, 1.0)
	_intercom_led.emission_energy_multiplier = 4.0
	get_tree().create_timer(1.3).timeout.connect(func(): _intercom_led.emission_energy_multiplier = 0.0)

func _play3d(stream: AudioStream, at: Vector3, db: float, pitch: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = 18.0
	p.unit_size = 3.0
	add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
	return p

func _play2d(stream: AudioStream, db: float, pitch: float = 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

# ---------------- 3F mid landing: the meters, the bricked-up flat ----------------

func _build_meters() -> void:
	var z0: float = 2 * building.FH + 155.0
	_meters = Node3D.new()
	_meters.name = "WaterMeters"
	add_child(_meters)
	var iron := _lib("Iron")
	var brass := _mat(Color(0.55, 0.42, 0.2), 0.45, 0.8)
	var dial := _tex_mat(_dial_tex(), true, 0.5)
	var glass := _mat(Color(0.7, 0.75, 0.75), 0.05, 0.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.18
	var red := _mat(Color(0.75, 0.05, 0.03), 0.5)
	# on the bare side wall of the landing at chest height (the back wall is the window): the
	# manifold along the wall, a riser down to each meter, the flat's name painted under it
	var wy: float = -150.0   # -building.SH
	var zb := z0 - 44.0          # low on the wall, the gift mirror hangs above
	_box(_meters, iron, 708, 792, wy, wy + 5, zb + 132, zb + 137)
	var names := ["三　樓", "三樓之一", "四　樓", "四樓之一"]     # zh only
	for k in 4:
		var lx := 717.0 + k * 22.0
		_box(_meters, iron, lx - 1.5, lx + 1.5, wy + 1, wy + 4, zb + 112, zb + 134)
		var body := CylinderMesh.new()
		body.top_radius = 0.08; body.bottom_radius = 0.08; body.height = 0.1; body.radial_segments = 16
		var bmi := _mi(body, brass, G(lx, wy + 5, zb + 100), _meters)
		bmi.rotation.z = PI * 0.5
		_quad(_meters, dial, G(lx, wy + 10.1, zb + 100), 0.14, 0.14, N(0, 1, 0))
		_quad(_meters, glass, G(lx, wy + 10.4, zb + 100), 0.145, 0.145, N(0, 1, 0))
		var pivot := Node3D.new()
		_meters.add_child(pivot)
		pivot.position = G(lx, wy + 10.25, zb + 100)
		pivot.basis = _face_basis(N(0, 1, 0))
		var spin := Node3D.new()     # turns about the dial's face
		pivot.add_child(spin)
		var nb := BoxMesh.new()
		nb.size = Vector3(0.005, 0.055, 0.002)
		_mi(nb, red, Vector3(0, 0.018, 0), spin)
		spin.rotation.z = randf_range(-PI, PI)
		_needles.append(spin)
		_label(_meters, names[k], G(lx, wy + 0.7, zb + 80), N(0, 1, 0), 26, 0.0009, Color(0.9, 0.88, 0.8))
	# painted on the wall above them, so you can tell what they are from the stairs
	_label(_meters, "自來水錶", G(750, wy + 0.7, zb + 144), N(0, 1, 0), 52, 0.0010, Color(0.75, 0.12, 0.08))     # zh only
	_body(_meters, 1, 706, 794, wy, wy + 14, zb + 84, zb + 140, "meter")
	_f35_normal.append(_meters)
	_foot_mat = _tex_mat(_footprint_tex(), true, 0.15)
	_foot_mat.albedo_color = Color(1, 1, 1, 0.9)

func _build_sealed_door() -> void:
	var z0: float = 2 * building.FH + 155.0
	var n := Node3D.new()
	n.name = "SealedFlat"
	add_child(n)
	var wy: float = building.SH
	var wood := _lib("Wood")
	# what's left of the door frame, and the cement poured into it
	_box(n, wood, 708, 714, wy - 4, wy, z0, z0 + 212)
	_box(n, wood, 786, 792, wy - 4, wy, z0, z0 + 212)
	_box(n, wood, 708, 792, wy - 4, wy, z0 + 206, z0 + 212)
	_box(n, _lib("Concrete"), 714, 786, wy - 2.5, wy, z0, z0 + 206)
	var plate := _mat(Color(0.12, 0.25, 0.55), 0.5)
	_box(n, plate, 735, 765, wy - 4.5, wy - 2.5, z0 + 178, z0 + 190)
	_label(n, "永泰街77號3樓之1", G(750, wy - 4.6, z0 + 184), N(0, -1, 0), 22, 0.0008, Color(0.95, 0.95, 0.95))     # zh only
	_chun(n, "ChunlianOld", building.Chun.piece(0, 1), G(726, wy - 2.8, z0 + 128), 0.13, 0.13 * building.Chun.TALL, N(0, -1, 0), 0.05)   # one strip of the pair, coming away
	building.decal("T_Grime_D.png", 750, wy, z0 + 90, Vector3(0, -1, 0), 90, 170, 0.8)
	_f35_normal.append(n)

func _dial_tex() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in s:
		for x in s:
			var d := Vector2(x - 31.5, y - 31.5)
			var r := d.length()
			if r < 31.0:
				var c := Color(0.88, 0.86, 0.78)
				var a := atan2(d.y, d.x)
				if r > 24.0 and r < 29.0 and fmod(a + TAU, TAU / 20.0) < 0.06:
					c = Color(0.1, 0.1, 0.1)
				if y > 38 and y < 46 and absf(x - 31.5) < 12:
					c = Color(0.12, 0.12, 0.12) if (x / 4) % 2 == 0 else Color(0.85, 0.82, 0.7)
				if r > 29.5:
					c = Color(0.3, 0.25, 0.15)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _footprint_tex() -> ImageTexture:
	var w := 48
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var u := (x + 0.5) / w
			var v := (y + 0.5) / h
			var a := 0.0
			# ball and heel of a bare foot, joined along the outer edge
			if Vector2((u - 0.48) / 0.36, (v - 0.36) / 0.2).length() < 1.0: a = 1.0
			if Vector2((u - 0.52) / 0.27, (v - 0.8) / 0.15).length() < 1.0: a = 1.0
			if absf(u - 0.62) < 0.14 and v > 0.4 and v < 0.78: a = 1.0
			var toes := [[0.3, 0.1, 0.1], [0.46, 0.08, 0.08], [0.6, 0.09, 0.07], [0.72, 0.12, 0.06], [0.82, 0.16, 0.055]]
			for t in toes:
				if Vector2(u - t[0], (v - t[1]) * 0.6).length() < t[2] * 0.6: a = 1.0
			if a > 0.0:
				var nz := 0.85 + 0.15 * sin(x * 1.7 + y * 2.3)
				img.set_pixel(x, y, Color(0.2 * nz, 0.11 * nz, 0.07 * nz, 0.82))
	return ImageTexture.create_from_image(img)

const FOOT_PATH := [[752.0, 128.0], [738.0, 98.0], [756.0, 66.0], [741.0, 34.0], [758.0, 2.0], [743.0, -30.0], [760.0, -62.0], [748.0, -96.0]]

func _update_meters(p: Node3D, dt: float) -> void:
	var z0: float = 2 * building.FH + 155.0
	var board := G(750, -140.0, z0 + 100)   # the third flat's meter, on the landing's side wall
	if not _meter_on and not _f35_on and p.global_position.distance_to(board) < 2.4 and _seen_pt(p, board, 0.8):
		_meter_on = true
		_next_drop = 1.5
		_tick = AudioStreamPlayer3D.new()
		_tick.stream = _tick_wav
		_tick.bus = "SFX"
		_tick.volume_db = -8.0
		_tick.max_distance = 10.0
		add_child(_tick)
		_tick.global_position = board
		_tick.play()
		building.disturb(board, 5.0, 0.6)
	if not _meter_on:
		return
	(_needles[1] as Node3D).rotation.z -= dt * TAU * 7.0
	(_needles[0] as Node3D).rotation.z -= dt * 0.02
	if _tick and not _tick.playing and _feet.size() < FOOT_PATH.size():
		_tick.play()
	if p.global_position.distance_to(board) < 4.0:
		_meter_t += dt
	# rusty water drips from the landing above and gathers into footprints, one after another
	_next_drop -= dt
	var given := _feet.size() + _drops.size()
	if _next_drop <= 0.0 and given < FOOT_PATH.size():
		_next_drop = 1.25
		var fp: Array = FOOT_PATH[given]
		var dm := SphereMesh.new()
		dm.radius = 0.008; dm.height = 0.02
		var wm := _mat(Color(0.35, 0.22, 0.12), 0.1)
		var drop := _mi(dm, wm, G(fp[0], fp[1], 3 * building.FH + 136.0), self)
		_drops.append([drop, G(0, 0, z0 + 0.3).y, 0.0, given])
	for d in _drops.duplicate():
		var mi: MeshInstance3D = d[0]
		d[2] += 9.8 * dt
		mi.position.y -= d[2] * dt
		if mi.position.y <= d[1]:
			var fp2: Array = FOOT_PATH[d[3]]
			building.play_at("Drop", mi.position, -8.0, randf_range(0.9, 1.1))
			mi.queue_free()
			_drops.erase(d)
			var nxt: Array = FOOT_PATH[mini(d[3] + 1, FOOT_PATH.size() - 1)]
			var prv: Array = FOOT_PATH[maxi(d[3] - 1, 0)]
			var dir := Vector2(nxt[0] - prv[0], nxt[1] - prv[1])
			var q := QuadMesh.new()
			q.size = Vector2(0.11, 0.24)
			var foot := _mi(q, _foot_mat, G(fp2[0], fp2[1], z0 + 0.35), self)
			foot.basis = Basis(Vector3.UP, atan2(-dir.y, dir.x)) * Basis(Vector3.RIGHT, -PI * 0.5)
			foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_feet.append(foot)
	if _feet.size() >= FOOT_PATH.size() and not flags.meter and _meter_t > 4.0:
		flags.meter = true
		if _tick:
			_tick.stop()
		_bump(0.2)

# ---------------- 2F mid landing: the door you can't open ----------------

func _build_peephole_door() -> void:
	var z0: float = building.FH + 155.0
	_peep_door = Node3D.new()
	_peep_door.name = "PeepholeDoor"
	add_child(_peep_door)
	var wy: float = -building.SH
	var door := _mat(Color(0.36, 0.12, 0.1), 0.55, 0.4)
	var frame := _lib("Iron")
	_box(_peep_door, frame, 708, 792, wy, wy + 3.5, z0, z0 + 212)
	_box(_peep_door, door, 712, 788, wy + 3.5, wy + 6.0, z0, z0 + 206)
	for k in 3:
		_box(_peep_door, frame, 716, 784, wy + 6.0, wy + 6.6, z0 + 40 + k * 60, z0 + 42 + k * 60)
	var brass := _mat(Color(0.6, 0.45, 0.2), 0.35, 0.85)
	var ph := CylinderMesh.new()
	ph.top_radius = 0.012; ph.bottom_radius = 0.014; ph.height = 0.012
	var pmi := _mi(ph, brass, G(750, wy + 6.6, z0 + 152), _peep_door)
	pmi.rotation.z = PI * 0.5
	var lens := SphereMesh.new()
	lens.radius = 0.007; lens.height = 0.006
	_mi(lens, _mat(Color(0.02, 0.02, 0.03), 0.05, 0.3), G(750, wy + 7.2, z0 + 152), _peep_door)
	_box(_peep_door, _lib("Steel"), 770, 784, wy + 6.0, wy + 9.0, z0 + 96, z0 + 99)
	_quad(_peep_door, _lib("Doorplate"), G(750, wy + 6.7, z0 + 182), 0.2, 0.1, N(0, 1, 0))
	_chun(_peep_door, "Chunlian", building.Chun.square(1), G(750, wy + 6.8, z0 + 122), 0.22, 0.22, N(0, 1, 0), PI * 0.25)
	_body(_peep_door, 1, 708, 792, wy, wy + 10, z0, z0 + 212, "peephole")

func _start_peephole() -> void:
	var p := _player()
	if p == null or _peep_t >= 0.0 or ending != "":
		return
	_peep_t = 0.0
	p.frozen = true
	_peep_view.visible = true
	_peep_view.queue_redraw()
	building.play_at("Click", _peep_door.global_position + Vector3(0, 1.5, 0), -16.0, 1.6)

func _update_peephole(p: Node3D, dt: float) -> void:
	if _peep_t < 0.0:
		return
	var was := _peep_t
	_peep_t += dt
	if was < 3.0 and _peep_t >= 3.0:
		# your own back, seen from behind you
		var head: Vector3 = p.global_position + Vector3.UP * 1.6
		var back: Vector3 = p.global_transform.basis.z
		_sub_cam.global_position = head + back * 0.75 + Vector3.UP * 0.1
		_sub_cam.look_at(head, Vector3.UP)
		_sub_light.global_position = head + back * 0.5 + Vector3.UP * 0.4
		_sub_light.light_energy = 0.5
		_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if building.sounds.has("Breath"):
			building.play_2d("Breath", -6.0, 0.9)
		_bump(0.25)
	if was < 6.4 and _peep_t >= 6.4:
		_peep_t = -1.0
		_peep_view.visible = false
		_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_sub_light.light_energy = 0.0
		if ending == "":
			p.frozen = false
		building.play_at("Knock", _peep_door.global_position + Vector3(0, 1.2, 0), 0.0, 0.9)
		building.disturb(_peep_door.global_position, 6.0, 0.8)
		_say("那隻眼睛的瞳孔裡，映著一個人的後腦勺。\n……是你自己的。", 5.0)
		return
	_peep_view.queue_redraw()

class PeepView extends Control:
	var eggs

	func _draw() -> void:
		var vs := size
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0))
		var t: float = eggs._peep_t
		var c := vs * 0.5
		var R := minf(vs.x, vs.y) * 0.34
		if _eye:
			_eye.visible = t >= 3.0
		if t < 3.0:
			# almost nothing: the curve of the lens, and dark
			draw_arc(c, R, 0, TAU, 64, Color(0.05, 0.05, 0.05), 3.0)
			return
		# a real eye on the other side: scripts/eye_shader.gdshader draws it
		_eye_rect().visible = true
		var m: ShaderMaterial = _eye.material
		var k := clampf((t - 3.0) / 0.25, 0.0, 1.0)
		m.set_shader_parameter("k", k)
		m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
		m.set_shader_parameter("radius", minf(vs.x, vs.y) * 0.34 / vs.y * 1.25)
		m.set_shader_parameter("reflect_tex", eggs._sub.get_texture())
		m.set_shader_parameter("reflect_on", 1.0)
		# it looks around once, finds you, and stays on you; the pupil opens; one slow blink
		var tt := t - 3.0
		var g := Vector2(0.18, 0.05)
		if tt > 0.5:
			g = Vector2(-0.14, -0.02)
		if tt > 1.0:
			g = Vector2(0.02, 0.0) + Vector2(sin(tt * 23.0), cos(tt * 17.0)) * 0.004
		_gaze = _gaze.lerp(g, 0.35)
		m.set_shader_parameter("gaze", _gaze)
		m.set_shader_parameter("dilate", smoothstep(1.0, 2.2, tt))
		var bl := 0.0
		if tt > 2.4 and tt < 2.75:
			bl = sin((tt - 2.4) / 0.35 * PI)
		m.set_shader_parameter("blink", bl)

	var _eye: ColorRect = null
	var _gaze := Vector2(0.18, 0.05)

	func _eye_rect() -> ColorRect:
		if _eye == null:
			_eye = ColorRect.new()
			_eye.set_anchors_preset(Control.PRESET_FULL_RECT)
			_eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var mat := ShaderMaterial.new()
			mat.shader = load("res://scripts/eye_shader.gdshader")
			_eye.material = mat
			add_child(_eye)
		return _eye

# ---------------- 3.5F ----------------

func _build_f35() -> void:
	var z0: float = 2 * building.FH + 155.0
	_f35 = Node3D.new()
	_f35.name = "Floor3_5"
	add_child(_f35)
	_f35.visible = false
	var mats: Array = []
	for id: String in ["typhoon", "news65", "lane_house", "law87", "news105"]:
		var pm := _tex_mat(load("res://textures/papers/%s_s.jpg" % id), false, 1.0)
		pm.albedo_color = Color(0.8, 0.74, 0.6)      # old, and behind the ones put up last
		mats.append(pm)
	# a wall where the stairs down should be
	_box(_f35, _lib("Plaster"), 697, 703, -150, -6, z0 - 2, z0 + 312)
	var rng := RandomNumberGenerator.new()
	rng.seed = 335
	var k := 0
	var cover := func(ax: Vector3, center: Vector3, n: Vector3, w: float, h: float):
		var u := Vector3(-n.z, 0, n.x).normalized()
		var nx := int(ceil(w / 0.36))
		var ny := int(ceil(h / 0.46))
		for i in nx:
			for j in ny:
				var off := u * ((i + 0.5) / nx - 0.5) * w + Vector3.UP * ((j + 0.5) / ny - 0.5) * h
				var jit := u * rng.randf_range(-0.04, 0.04) + Vector3.UP * rng.randf_range(-0.04, 0.04)
				_quad(_f35, mats[k % mats.size()], center + off + jit + n * (0.002 + k * 0.00015), 0.42, 0.55, n, rng.randf_range(-0.08, 0.08))
				k += 1
	cover.call(Vector3.ZERO, G(703.2, -78, z0 + 150), N(1, 0, 0), 1.44, 3.0)
	cover.call(Vector3.ZERO, G(799.4, 0, z0 + 45), N(-1, 0, 0), 2.98, 0.9)
	cover.call(Vector3.ZERO, G(799.4, -125, z0 + 140), N(-1, 0, 0), 0.5, 1.1)
	cover.call(Vector3.ZERO, G(799.4, 125, z0 + 140), N(-1, 0, 0), 0.5, 1.1)
	cover.call(Vector3.ZERO, G(752, -149.4, z0 + 140), N(0, 1, 0), 0.94, 2.8)
	cover.call(Vector3.ZERO, G(752, 149.4, z0 + 140), N(0, -1, 0), 0.94, 2.8)
	# the two front pages, at eye height on the false wall, whole and clean
	for q: Array in [["news105", -100.0, 158.0, 0.52, -0.02], ["news65", -44.0, 150.0, 0.5, 0.04]]:
		var t: Texture2D = load("res://textures/papers/%s_s.jpg" % q[0])
		_quad(_f35, _tex_mat(t, false, 1.0), G(704.0, q[1], z0 + float(q[2])), q[3], float(q[3]) * t.get_height() / t.get_width(), N(1, 0, 0), q[4])
	building.papers.place_f35(_f35, z0)
	# 3.5F, sprayed over the papers
	var red := Color(0.5, 0.05, 0.04)
	_label(_f35, "3.5F", G(799.0, 0, z0 + 60), N(-1, 0, 0), 200, 0.0013, red)
	_label(_f35, "3.5F", G(704.0, -78, z0 + 262), N(1, 0, 0), 160, 0.0013, red)
	var body := _body(_f35, 1, 696, 704, -151, -5, z0, z0 + 312, "newspaper")
	body.collision_layer = 0
	_f35.set_meta("body", body)
	_f35_normal.append(_mid_mirrors.get(2))

func _set_f35(on: bool) -> void:
	if on == _f35_on:
		return
	_f35_on = on
	_f35.visible = on
	(numbers[2] as Label3D).text = "3.5F" if on else "3F"
	(_f35.get_meta("body") as StaticBody3D).collision_layer = 1 if on else 0
	for n in _f35_normal:
		if n:
			(n as Node3D).visible = not on
	for f in _feet:
		(f as Node3D).visible = not on

func _update_f35(p: Node3D) -> void:
	var on_4f: bool = p.current_floor() == 3 and p.global_position.y > (3 * building.FH - 40.0) * 0.01
	if on_4f:
		_visited_4f = true
		if not _f35_read:
			if not _f35_on and ending == "":
				_set_f35(true)
		elif not _was_4f:
			# back up on 4F: the floor that is not there is gone. While something on its walls is
			# still unread, it comes back every other time you go down from here.
			_set_f35(not _f35_on and ending == "" and not true_route and not building.finished and _f35_seen and building.papers.f35_left())
			_f35_seen = true
	_was_4f = on_4f
	if _f35_on and not _f35_told and not on_4f and absf(p.global_position.y - (3 * building.FH - 155.0) * 0.01) < 0.6:
		_f35_told = true
		building.story.emit("f35")

var _was_4f := false
var _f35_told := false
var _f35_seen := false

# ---------------- family photos in the living rooms ----------------

func _build_photos() -> void:
	var frame := _lib("RedWood")
	for f in range(1, building.floors):
		for s in [-1, 1]:
			var z0: float = f * building.FH
			var wy := UY(s, building.UW - 12)
			var n := Node3D.new()
			add_child(n)
			_box(n, frame, 333, 387, wy - s * 2.0, wy, z0 + 196, z0 + 236)
			# an old studio group photo, sepia, one face at the edge scraped off (tools: textures/T_Family*)
			var ph: Texture2D = load("res://textures/T_Family%d_D.jpg" % ((f * 2 + (1 if s > 0 else 0)) % 3 + 1))
			var pm := _tex_mat(ph, false, 0.6)
			_quad(n, pm, G(360, wy - s * 2.1, z0 + 216), 0.48, 0.32, N(0, -s, 0))
			var b := _body(n, 1, 333, 387, wy - s * 3.0, wy, z0 + 195, z0 + 237, "photo")
			b.collision_layer = 1
			b.set_meta("back", f == 1 and s > 0)      # the 2F family's can be turned over (papers.gd)

# ---------------- the roof: the half mirror by the water tanks, and what's behind it ----------------

func _build_roof_cavity() -> void:
	var rz: float = building.floors * building.FH
	var conc := _lib("Concrete")
	var n := Node3D.new()
	n.name = "RoofCavity"
	add_child(n)
	# (it stands against the outside of the penthouse wall, which is y 150 to 162: starting it at 150
	# put its back in the same plane as the stairwell's green wall, and the two flickered through
	# each other)
	_box(n, conc, 440, 452, 161, 178, rz, rz + 220)
	_box(n, conc, 568, 580, 161, 178, rz, rz + 220)
	_box(n, conc, 440, 580, 161, 182, rz + 220, rz + 230)
	_box(n, _mat(Color(0.2, 0.2, 0.19), 1.0), 452, 568, 161.6, 162.6, rz, rz + 220)
	var sides := _body(n, 1 | 2, 440, 452, 150, 178, rz, rz + 220, "")
	var sides2 := _body(n, 1 | 2, 568, 580, 150, 178, rz, rz + 220, "")
	sides.name = "CavitySideA"
	sides2.name = "CavitySideB"
	_cav_front = Node3D.new()
	_cav_front.name = "CavityFront"
	n.add_child(_cav_front)
	_box(_cav_front, conc, 452, 568, 165, 178, rz, rz + 220)
	var rust := _mat(Color(0.32, 0.17, 0.09), 0.85, 0.3)
	_box(_cav_front, rust, 482, 538, 178, 180.5, rz + 98, rz + 194)
	var glass := _mat(Color(0.14, 0.15, 0.15), 0.25, 1.0)
	_roof_mirror_c = G(510, 180.7, rz + 146)
	var rq := _quad(_cav_front, glass, _roof_mirror_c, 0.48, 0.88, N(0, 1, 0))
	# broken but still a mirror: every shard shows you, each a little off from the next (mirrors.gd)
	mirrors.add(rq, _roof_mirror_c, N(0, 1, 0), 0.48, 0.88, 0.12)
	_roof_glass = rq.material_override as ShaderMaterial
	_roof_glass.set_shader_parameter("cracked", 1.0)
	_roof_glass.set_shader_parameter("size", Vector2(0.48, 0.88))
	_roof_glass.set_shader_parameter("dim", 1.5)       # the roof at night is the darkest place there is
	_quad(_cav_front, _tex_mat(_mould_tex(), true, 0.6), _roof_mirror_c + Vector3(0.002, 0, 0), 0.48, 0.88, N(0, 1, 0)).layers = Mirrors.L_MIRROR
	_roof_palm = _quad(_cav_front, _tex_mat(_palm_tex(), true, 0.9), _roof_mirror_c + Vector3(0.0026, -0.15, 0.1), 0.15, 0.2, N(0, 1, 0))
	_roof_palm.layers = Mirrors.L_MIRROR
	_roof_palm.visible = false
	_cav_body = _body(_cav_front, 2, 452, 568, 165, 181, rz, rz + 220, "roofmirror")
	surfaces.append({"c": _roof_mirror_c + Vector3(0.003, 0, 0), "n": N(0, 1, 0), "w": 0.46, "h": 0.86, "fog": true, "node": _cav_front})
	building.decal("T_Grime_D.png", 510, 178, rz + 60, Vector3(0, 1, 0), 110, 120, 0.8)
	# it's on the permit drawing: the rangefinder agrees with it, the paint doesn't go there
	building.add_plan(building.floors, 440, 178, 580, 178)
	building.add_plan(building.floors, 440, 150, 440, 178)
	building.add_plan(building.floors, 580, 150, 580, 178)
	_skel = Node3D.new()
	_skel.name = "Remains"
	n.add_child(_skel)
	_skel.position = G(510, 162 + 6.8, rz)       # the wall behind is at 162
	_skel.rotation.y = PI * 0.5
	_build_skeleton(_skel)
	_skel.visible = false
	_cav_light = OmniLight3D.new()
	_cav_light.light_color = Color(0.75, 0.82, 1.0)
	_cav_light.light_energy = 0.0
	_cav_light.omni_range = 2.4
	n.add_child(_cav_light)
	_cav_light.position = G(510, 200, rz + 150)

## Mould creeping in from the edges of the old glass, brown-black where the damp got behind it.
func _mould_tex() -> ImageTexture:
	var w := 192
	var h := 352
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new()
	fn.seed = 15
	fn.frequency = 0.03
	fn.fractal_octaves = 4
	for y in h:
		for x in w:
			var e := float(mini(mini(x, w - 1 - x), mini(y, h - 1 - y))) / 26.0
			var k := fn.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf(1.15 - e - (1.0 - k) * 0.9, 0.0, 1.0) * 0.8
			img.set_pixel(x, y, Color(0.1 + 0.06 * k, 0.085 + 0.05 * k, 0.06, a))
	return ImageTexture.create_from_image(img)

## The print of a right hand pressed on the glass from behind: palm, thumb and four fingers, greasy
## and paler where it pressed hardest.
func _palm_tex() -> ImageTexture:
	var w := 150
	var h := 200
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new()
	fn.seed = 4
	fn.frequency = 0.09
	# [from, to, radius] in pixels: three pads to a finger, the ball of the thumb, the heel
	var pads: Array = []
	var tips := [[Vector2(46, 92), Vector2(26, 30)], [Vector2(66, 86), Vector2(58, 12)], [Vector2(87, 87), Vector2(90, 16)], [Vector2(106, 95), Vector2(120, 38)]]
	for f: Array in tips:
		for s: Array in [[0.04, 0.3], [0.42, 0.64], [0.76, 1.0]]:
			pads.append([(f[0] as Vector2).lerp(f[1], s[0]), (f[0] as Vector2).lerp(f[1], s[1]), 7.6])
	pads.append([Vector2(30, 148), Vector2(14, 122), 9.0])
	pads.append([Vector2(8, 110), Vector2(2, 98), 8.0])
	pads.append([Vector2(46, 108), Vector2(108, 110), 11.0])
	pads.append([Vector2(44, 150), Vector2(56, 176), 15.0])
	pads.append([Vector2(102, 136), Vector2(94, 178), 14.0])
	for y in h:
		for x in w:
			var q := Vector2(x, y)
			var a := 0.0
			for pd: Array in pads:
				var d: float = q.distance_to(Geometry2D.get_closest_point_to_segment(q, pd[0], pd[1]))
				a = maxf(a, 1.0 - smoothstep(float(pd[2]) - 3.0, float(pd[2]) + 1.5, d))
			# the lines of the skin
			a *= 0.55 + 0.45 * absf(sin((q.x * 0.35 + q.y + fn.get_noise_2d(x, y) * 22.0) * 0.85))
			a *= 0.6 + 0.6 * (fn.get_noise_2d(x * 0.6 + 90, y * 0.6) * 0.5 + 0.5)
			img.set_pixel(x, y, Color(0.8, 0.82, 0.8, clampf(a, 0.0, 1.0) * 0.6))
	return ImageTexture.create_from_image(img)

func _bone(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var d := b - a
	var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r * 1.1; cm.height = d.length(); cm.radial_segments = 6; cm.rings = 1
	var mi := _mi(cm, m, (a + b) * 0.5, parent)
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.basis = Basis(x, y, x.cross(y))
	for q in [a, b]:
		var s := SphereMesh.new()
		s.radius = r * 1.35; s.height = r * 2.7; s.radial_segments = 6; s.rings = 3
		_mi(s, m, q, parent)

## Slid down against the back wall, head bowed, the rangefinder still in both hands.
## Somebody who sat down against the wall (tools/make_bones.py): bones, stains and what is left of a
## vest like yours in one mesh, painted per vertex.
func _build_skeleton(n: Node3D) -> void:
	var scene: PackedScene = load("res://assets/bones/remains.glb")
	var body := scene.instantiate()
	n.add_child(body)
	var bone := StandardMaterial3D.new()
	bone.vertex_color_use_as_albedo = true
	bone.vertex_color_is_srgb = true
	bone.roughness = 0.82
	bone.metallic_specular = 0.35
	for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		m.material_override = bone
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# the same rangefinder as yours, still in the right hand, its window dark
	var rf := Node3D.new()
	rf.position = Vector3(0.012, 0.168, 0.140)
	rf.rotation = Vector3(-0.5, 0.25, 0.9)
	n.add_child(rf)
	var shell := BoxMesh.new()
	shell.size = Vector3(0.048, 0.112, 0.026)
	_mi(shell, _mat(Color(0.36, 0.27, 0.06), 0.75), Vector3.ZERO, rf)
	var win := BoxMesh.new()
	win.size = Vector3(0.034, 0.03, 0.0275)
	_mi(win, _mat(Color(0.03, 0.035, 0.03), 0.25), Vector3(0, 0.03, 0), rf)
	for k in 6:
		var key := BoxMesh.new()
		key.size = Vector3(0.009, 0.008, 0.0285)
		_mi(key, _mat(Color(0.1, 0.09, 0.08), 0.8), Vector3((k % 3 - 1) * 0.0125, -0.008 - (k / 3) * 0.014, 0), rf)
	# the permit drawings, slid down between the shins
	var pm := _lib("Permit")
	for k in 3:
		var sheet := _quad(n, pm, Vector3(-0.28 + k * 0.27, 0.004 + k * 0.001, 0.06 + 0.03 * k), 0.3, 0.22, Vector3.UP, [-0.35, 0.2, 0.55][k])
		sheet.name = "Plan_%d" % k

# ---------------- city lights far off, for the roof ----------------

func _build_city_lights() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _glow_tex()
	q.material = m
	mm.mesh = q
	var count := 160 if building.mobile else 360
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in count:
		var a := rng.randf_range(0, TAU)
		var d := rng.randf_range(90, 260)
		var y := rng.randf_range(1.0, 26.0) * (1.0 if rng.randf() < 0.85 else 2.2)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.6, 2.0)), Vector3(cos(a) * d, y, sin(a) * d - 9.0)))
		var warm := rng.randf() < 0.6
		mm.set_instance_color(i, Color(1.0, 0.72, 0.4, 0.8) if warm else Color(0.8, 0.9, 1.0, 0.7))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "CityLights"
	add_child(mi)

func _glow_tex() -> ImageTexture:
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 2))
	return ImageTexture.create_from_image(img)

# ---------------- UI: the paper you read, the peephole, the ending cards ----------------

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 12
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	_peep_view = PeepView.new()
	_peep_view.eggs = self
	_peep_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_peep_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peep_view.visible = false
	root.add_child(_peep_view)
	_end_layer = ColorRect.new()
	_end_layer.color = Color(0, 0, 0, 0)
	_end_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_end_layer)
	# each ending is written on a yellow talisman, with its name stamped in cinnabar
	_end_card = FolkUI.Talisman.new("敕令")     # zh only
	_end_card.set_anchors_preset(Control.PRESET_CENTER)
	_end_card.offset_left = -270
	_end_card.offset_right = 270
	_end_card.offset_top = -340
	_end_card.offset_bottom = 340
	_end_card.modulate.a = 0.0
	_end_layer.add_child(_end_card)
	_end_box = VBoxContainer.new()
	_end_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_box.offset_left = 44
	_end_box.offset_right = -44
	_end_box.offset_top = 170
	_end_box.offset_bottom = -110
	_end_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_box.add_theme_constant_override("separation", 18)
	_end_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_box.modulate.a = 0.0
	_end_card.add_child(_end_box)
	_end_kind = _end_text(24, Color(0.42, 0.24, 0.1))
	_end_title = _end_text(64, FolkUI.CINNABAR)
	_end_line = _end_text(26, FolkUI.INK)
	_end_hint = _end_text(20, Color(0.4, 0.3, 0.18))

func _end_text(sz: int, c: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_box.add_child(l)
	return l

## A sheet of a paper has been brought up (papers.gd): some of them are what the story turns on.
func paper_read(id: String, page: int, pages: int) -> void:
	if id == "mail" and page == pages - 1:
		flags.mail = true
		building.did.emit("mail")
		_bump(0.15)
	elif id == "news" and page == 0:
		flags.newspaper = true
		_f35_read = true
	elif id == "builder_ad" and page == 1:
		_bump(0.12)
	elif id == "phonebill" and page == 2 and not _bill_rang:
		_bill_rang = true
		building.get_tree().create_timer(3.5).timeout.connect(_ring_once)

## The telephone with the cut line: it rings once, tonight's call.
var _bill_rang := false

func _ring_once() -> void:
	var at: Vector3 = building.dead_phone
	if at == Vector3.INF or ending != "":
		return
	var pl := AudioStreamPlayer3D.new()
	pl.bus = "SFX"
	pl.stream = building.sounds.get("Phone")
	pl.max_distance = 22.0
	pl.unit_size = 4.0
	add_child(pl)
	pl.global_position = at
	pl.play()
	_bump(0.35)
	get_tree().create_timer(1.9).timeout.connect(func():
		pl.stop()
		building.play_at("Click", at, -2.0, 0.7)
		pl.queue_free())

func _say(t: String, s: float) -> void:
	building.message.emit(t, s)

func _bump(a: float) -> void:
	if building.scares:
		building.scares._bump(a)

func _seen_pt(p: Node3D, at: Vector3, cone: float) -> bool:
	var cam: Camera3D = p.cam
	var to := at - cam.global_position
	if to.normalized().dot(-cam.global_transform.basis.z) < cone:
		return false
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.position.distance_to(at) < 0.3

# ==========================================================================================
# hooks from the building, the player and the HUD
# ==========================================================================================

## The player pressed use on one of our things.
func use(what: String, body: Node) -> String:
	if ending != "":
		return ""
	match what:
		"mailbox":
			building.papers.open("mail")
			return ""
		"newspaper":
			building.papers.open("news")
			return ""
		"intercom":
			if flags.intercom:
				return "對講機那頭，只剩下沙沙的雜音。"
			if not _buzzing:
				return "牆上一台老舊的白色對講機。按了，沒有反應。"
			_buzzing = false
			flags.intercom = true
			_play3d(_static_wav, (body as Node3D).global_position, -10.0, 0.8)
			get_tree().create_timer(0.6).timeout.connect(func(): building.story.emit("intercom"))
			get_tree().create_timer(7.5).timeout.connect(_intercom_hangup)
			return "（滋——）"
		"tv":
			return _use_tv(int(body.get_meta("tv")))
		"meter":
			return "一排生鏽的老水錶。\n「三樓之一」那一戶，門早就被水泥封死，斷水斷電。"
		"peephole":
			_start_peephole()
			return ""
		"photo":
			if body.get_meta("back", false):
				building.papers.open("photo")
				return "一張發黃的全家福。背面好像有寫字。" if building.papers.step == 0 and building.papers.reading() else ""
			return "一張發黃的全家福。最旁邊那個人的臉，被刮掉了。"
		"tablet":
			return "神主牌上寫著「歷代祖考妣神位」。\n裡面那片寫名字的內牌，字一個一個被磨平了。"
		"roofmirror":
			building.did.emit("mirror")
			return _look_roof_mirror()
		"charms", "wallclock", "rice":
			return folk.use(what)
	return ""

# ---------------- the broken mirror on the roof ----------------
# It hides the last inspector (the skeleton in the cavity), and it knows. Look into it on purpose:
# the first time you count yourself in the shards; the second time there is one too many, and he
# stands behind you, his back turned; the third time he puts his hand on the glass from inside.

func _look_roof_mirror() -> String:
	_roof_looks += 1
	if true_route:
		return "一面生鏽的半身鏡，鏡面上全是水氣和裂痕。\n每一片裡的你，都在看你後面。"
	match _roof_looks:
		1:
			building.play_at("Click", _roof_mirror_c, -14.0, 0.7)
			return "鏡子裂成十一道，每一片裡都有一個你。\n十一個，你數過了。"
		2:
			_show_twelfth()
			return "你又數了一遍。\n……十二個。有一個背對著你。"
		3:
			_hide_twelfth()
			_roof_palm.visible = true
			building.play_at("Knock", _roof_mirror_c - Vector3(0.2, 0, 0), -2.0, 0.8)
			_bump(0.3)
			return "一隻手從裡面貼上鏡面，慢慢印出五根手指。\n敲了三下。跟你敲門的習慣一模一樣。"
	if _roof_looks % 4 == 0 and ending == "":
		_show_twelfth()
		return "十二個。這一次，他轉過來了。"
	return "手印還在，擦不掉。它在玻璃的另一面。\n拿測距儀量量看，這面牆後面，也許不只有牆。"

func _show_twelfth() -> void:
	var p := _player()
	if p == null:
		return
	if _twelfth == null:
		_twelfth = Node3D.new()
		_twelfth.name = "Twelfth"
		add_child(_twelfth)
		(load("res://scripts/person.gd") as GDScript).build(_twelfth, L_ME)
	# behind your shoulder, on the mirror's side of you nothing: only the glass shows him
	var away := Vector3(1, 0, 0)
	var side := Vector3(0, 0, 0.62 if p.global_position.z <= _roof_mirror_c.z else -0.62)
	_twelfth.global_position = Vector3(p.global_position.x, building.floors * building.FH * 0.01, p.global_position.z) + away * 0.95 + side
	var face: Vector3 = away if _roof_looks < 4 else -away
	_twelfth.rotation.y = atan2(-face.x, -face.z)
	_twelfth.visible = true
	_twelfth_t = 7.0
	_twelfth_yaw = p.yaw
	building.play_at("Whisper", _twelfth.global_position + Vector3(0, 1.5, 0), -12.0, 0.8)

func _hide_twelfth() -> void:
	_twelfth_t = -1.0
	if _twelfth:
		_twelfth.visible = false

## He is gone the moment you turn round to look, with a step on the gravel where he stood.
func _update_twelfth(p: Node3D, dt: float) -> void:
	if _twelfth_t < 0.0:
		return
	_twelfth_t -= dt
	var turned: bool = absf(wrapf(p.yaw - _twelfth_yaw, -PI, PI)) > 0.9
	if turned or _twelfth_t <= 0.0 or ending != "" or p.global_position.distance_to(_roof_mirror_c) > 4.0:
		if turned:
			building.play_at(building.step_key(p.global_position), _twelfth.global_position, -4.0, 0.85)
			_bump(0.25)
		_hide_twelfth()

func _intercom_hangup() -> void:
	var p := _player()
	building.play_at("Click", G(305, 122, 2 * building.FH + 150), -2.0, 0.7)
	if p:
		# one step on the stairs behind you; when you turn, there's nobody
		var back: Vector3 = p.global_transform.basis.z
		var at: Vector3 = p.global_position + back * 2.2
		get_tree().create_timer(1.2).timeout.connect(func(): building.play_at(building.step_key(at), at, -10.0, 0.9))
	_bump(0.2)

## Is this something you must not paint on?
func is_sacred(body: Object) -> bool:
	if body == null:
		return false
	if body.has_meta("scare") and body.get_meta("scare") == "shrine":
		return true
	return body.has_meta("egg") and body.get_meta("egg") in ["photo", "tablet"]

func desecrate(body: Object) -> String:
	cursed = true
	_bump(0.1)
	var what := L.t("全家福") if body.has_meta("egg") and body.get_meta("egg") == "photo" else (L.t("祖先牌位") if body.has_meta("egg") else L.t("神桌"))
	return L.t("你在%s上噴了一個「拆」。\n……什麼事都沒有發生。") % what

## Spraying the mirror on the roof.
func spray_mirror() -> String:
	if true_route and ending == "":
		_truth()
		return ""
	return "噴錯了，這面牆在建照圖上。"

## Spraying the newest room on the roof, when the drawing says it's legal.
func final_is_legal() -> bool:
	return true_route

## The rangefinder: returns a fake reading in metres, or -1.
func range_hook(hit: Dictionary, measured: float, f: int, dt: float, clue: bool = false) -> float:
	var rising := not _was_ranging
	_was_ranging = true
	var col: Object = hit.get("collider")
	if col and col.has_meta("egg") and col.get_meta("egg") == "roofmirror" and true_route:
		_beep_t -= dt
		if _beep_t <= 0.0:
			_beep_t = 0.26
			_play2d(_beep_wav, -6.0)
		return 0.15
	if clue:
		_fake_t = 0.0
		return -1.0
	if _fake_t > 0.0:
		_fake_t -= dt
		return 0.15
	if not rising or ending != "" or building.cleared_count < 1 or f < 1 or f >= building.floors:
		return -1.0
	if measured < 6.0 or _fake_floors.has(f):
		return -1.0
	# never hide a real clue: the false reading only comes on a wall that is on the drawing
	if col and col.has_meta("anomaly"):
		return -1.0
	var chance := 1.0 if f == 3 else 0.35
	_fake_floors[f] = true
	if randf() > chance:
		return -1.0
	_fake_t = 1.3
	if building.sounds.has("Breath"):
		building.play_2d("Breath", -8.0, 1.1)
	else:
		building.play_2d("Whisper", -10.0, 1.3)
	_bump(0.15)
	if f == 3:
		flags.range = true
	return 0.15

## What the HUD calls the floor you're on, when it isn't what it should be.
func floor_text(y_m: float) -> String:
	var y := y_m * 100.0
	if _f35_on and y > 2 * building.FH + 100.0 and y < 3 * building.FH - 60.0:
		return "3.5 樓"
	if _ne_flipped and y < building.floors * building.FH - 40.0:
		return "2 樓"
	return ""

func objective_text() -> String:
	if ending == "NE":
		return "稽查完畢。下樓，收工。"
	if ending != "":
		return " "
	if true_route and _player() and _player().current_floor() >= building.floors:
		return "頂樓好安靜。水塔旁邊那面牆，量量看。"
	return ""

func range_released() -> void:
	_was_ranging = false
	_fake_t = 0.0

## What the permit drawing should show in red on floor f: {pos: Vector2, label: String} or {}.
func plan_mark_for(f: int) -> Dictionary:
	if mark.is_empty() or mark.floor != f or mark.state == "gone":
		return {}
	return {"pos": mark.pos, "label": "待拆"}

func on_pause(open: bool) -> void:
	var p := _player()
	if open:
		_pause_on = true
		_pause_t = 0.0
		_pause_armed = false
		if p and ending == "" and p.current_floor() == 3:
			for e in building.scares.effigies:
				if (e[0] as Node3D).global_position.distance_to(p.global_position) < 4.5:
					_pause_armed = true
			for s in building.shrines:
				var h: Node3D = s.host
				if h.is_visible_in_tree() and _uncovered(s) and h.to_global(s.burner).distance_to(p.global_position) < 4.0:
					_pause_armed = true
		return
	_pause_on = false
	if _pause_fig:
		_pause_fig.queue_free()
		_pause_fig = null
		if p:
			_ash_pile(p.global_position + (-p.global_transform.basis.z) * 0.35)
			building.play_at("Paper" if building.sounds.has("Paper") else "Whisper", p.global_position, -14.0, 0.8)
			_bump(0.25)

func _update_pause(dt: float) -> void:
	var p := _player()
	if not _pause_on or not _pause_armed or p == null:
		return
	_pause_t += dt
	if _pause_t < 30.0:
		return
	var cam: Camera3D = p.cam
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	if _pause_fig == null:
		var q := QuadMesh.new()
		q.size = Vector2(0.75, 1.75)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.albedo_texture = _sil_fog
		m.albedo_color = Color(0.0, 0.0, 0.0, 0.95)
		_pause_fig = MeshInstance3D.new()
		_pause_fig.mesh = q
		_pause_fig.material_override = m
		_pause_fig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_pause_fig)
		var from := p.global_position + Vector3.UP * 1.0
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + fwd * 7.0, 1 | 2))
		var d := 7.0 if hit.is_empty() else clampf(from.distance_to(hit.position) - 0.4, 1.6, 7.0)
		_pause_fig.global_position = p.global_position + fwd * d + Vector3.UP * 0.87
	var to: Vector3 = p.global_position + Vector3.UP * 0.87 - _pause_fig.global_position
	to.y = 0.0
	if to.length() > 0.9:
		_pause_fig.global_position += to.normalized() * dt * 0.12

func _ash_pile(at: Vector3) -> void:
	ash_piles += 1
	var y := at.y
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at - Vector3.UP * 2.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		y = hit.position.y
	var pile := Node3D.new()
	add_child(pile)
	pile.global_position = Vector3(at.x, y, at.z)
	var sm := SphereMesh.new()
	sm.radius = 0.09; sm.height = 0.06; sm.is_hemisphere = true
	_mi(sm, _mat(Color(0.12, 0.11, 0.1), 1.0), Vector3.ZERO, pile).scale = Vector3(1, 0.5, 1)
	for k in 6:
		var b := BoxMesh.new()
		b.size = Vector3(0.04, 0.002, 0.03)
		var pm := _mat(Color(0.5, 0.36, 0.12), 1.0)
		var bm := _mi(b, pm, Vector3(randf_range(-0.14, 0.14), 0.004, randf_range(-0.14, 0.14)), pile)
		bm.rotation.y = randf_range(-PI, PI)
	var ember := _mat(Color(0.2, 0.05, 0.0), 1.0)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.35, 0.05)
	ember.emission_energy_multiplier = 2.0
	for k in 4:
		var e := SphereMesh.new()
		e.radius = 0.006; e.height = 0.01
		_mi(e, ember, Vector3(randf_range(-0.05, 0.05), 0.02, randf_range(-0.05, 0.05)), pile)
	var smoke := CPUParticles3D.new()
	pile.add_child(smoke)
	var sq := QuadMesh.new()
	sq.size = Vector2(0.12, 0.12)
	var smm := StandardMaterial3D.new()
	smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smm.albedo_texture = _glow_tex()
	smm.albedo_color = Color(0.5, 0.5, 0.5, 0.25)
	sq.material = smm
	smoke.mesh = sq
	smoke.amount = 10
	smoke.lifetime = 3.0
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.gravity = Vector3(0, 0.12, 0)
	smoke.initial_velocity_min = 0.05
	smoke.initial_velocity_max = 0.12
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.6
	smoke.emitting = true
	get_tree().create_timer(14.0).timeout.connect(func(): if is_instance_valid(smoke): smoke.emitting = false)

# ==========================================================================================
# per frame
# ==========================================================================================

func _process(dt: float) -> void:
	var p := _player()
	if p == null or building == null:
		return
	if not _cull_done and p.cam:
		_cull_done = true
		p.cam.cull_mask = p.cam.cull_mask & ~L_ME
	if get_tree().paused:
		_update_pause(dt)
		return
	_t += dt
	# sat down (player.gd 坐): the body in the mirror goes down onto the seat with you
	var drop: float = p.seat_drop() if p.has_method("seat_drop") else 0.0
	_me.global_position = p.global_position - Vector3(0, drop, 0)
	_me.rotation.y = p.yaw
	if drop > 0.0 and p.has_method("seat_root"):
		_me.global_transform = p.seat_root()
	_update_me_pose(p)
	_update_reflection()
	_update_peephole(p, dt)
	_update_endings(p, dt)
	if p.frozen or ending != "":
		return
	_update_f35(p)
	_update_intercom(p, dt)
	_update_meters(p, dt)
	_update_ash(p, dt)
	_update_twelfth(p, dt)
	_update_mark(p, dt)
	_update_route(p)
	_update_tvs(p, dt)
	folk.update(p, dt)

func _update_intercom(p: Node3D, dt: float) -> void:
	if flags.intercom:
		return
	if building.scares and building.scares.done.has("blackout") and p.current_floor() == 2:
		_buzzing = true
		_buzz_t -= dt
		if _buzz_t <= 0.0:
			_buzz_t = 7.0
			_buzz()

# ---------------- incense ash that grows upward ----------------

func _update_ash(p: Node3D, dt: float) -> void:
	if _ash.size() < building.shrines.size():
		for i in range(_ash.size(), building.shrines.size()):
			_ash.append({"t": 0.0, "away": 0.0, "state": 0, "g": 0.0, "nodes": []})
	for i in building.shrines.size():
		var s: Dictionary = building.shrines[i]
		var a: Dictionary = _ash[i]
		var host: Node3D = s.host
		if a.state == 3 or not host.is_visible_in_tree() or not _uncovered(s):
			continue
		var burner: Vector3 = host.to_global(s.burner)
		if a.state == 0:
			var near: bool = p.global_position.distance_to(burner) < 2.8 and _seen_burner(p, burner)
			if near:
				a.t += dt
				a.away = 0.0
			else:
				a.away += dt
				if a.away > 1.0:
					a.t = 0.0
			if a.t >= 10.0:
				a.state = 1
				_start_ash(s, a, burner)
		elif a.state == 1:
			a.g = minf(1.0, a.g + dt / 6.0)
			for n in a.nodes:
				var col: Node3D = n
				col.scale.y = maxf(a.g, 0.01)
			if a.g >= 1.0:
				a.state = 2
				_rebar(s, a, burner)

func _seen_burner(p: Node3D, at: Vector3) -> bool:
	var cam: Camera3D = p.cam
	var to := at - cam.global_position
	if to.normalized().dot(-cam.global_transform.basis.z) < 0.94:
		return false
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, at, 2))
	return hit.is_empty()

## An altar you can stand in front of: its wall has come down (or it was never behind one).
func _uncovered(s: Dictionary) -> bool:
	var i: int = s.idx
	return i < 0 or i >= building.anomalies.size() or building.anomalies[i].cleared

func _start_ash(s: Dictionary, a: Dictionary, burner: Vector3) -> void:
	var host: Node3D = s.host
	var right: Vector3 = s.right
	var top := burner + Vector3.UP * 0.24
	var q := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 0.05, top + Vector3.UP * 3.0, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var ceil_y: float = (top.y + 1.6) if hit.is_empty() else hit.position.y
	var h := maxf(0.3, ceil_y - top.y)
	var ash := _mat(Color(0.55, 0.53, 0.5), 1.0)
	for k in 3:
		var pivot := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.004; cm.bottom_radius = 0.0035; cm.height = h; cm.radial_segments = 5; cm.rings = 4
		pivot.mesh = cm
		pivot.material_override = ash
		add_child(pivot)
		var base: Vector3 = top + right * ((k - 1) * 0.02)
		# a mesh grows from its centre; offset so it grows from the stick's tip
		var holder := Node3D.new()
		add_child(holder)
		holder.global_position = base
		pivot.reparent(holder, false)
		pivot.position = Vector3(0, h * 0.5, 0)
		holder.scale = Vector3(1, 0.01, 1)
		holder.rotation.z = randf_range(-0.02, 0.02)
		a.nodes.append(holder)
	building.play_at("Whisper", top, -14.0, 0.7)
	_bump(0.15)

func _rebar(s: Dictionary, a: Dictionary, burner: Vector3) -> void:
	var right: Vector3 = s.right
	for n in a.nodes:
		(n as Node3D).queue_free()
	a.nodes.clear()
	var rust := _mat(Color(0.35, 0.16, 0.07), 0.9, 0.3)
	for k in 3:
		var base: Vector3 = burner + Vector3.UP * 0.07 + right * ((k - 1) * 0.02)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0045; cm.bottom_radius = 0.0045; cm.height = 0.34; cm.radial_segments = 6
		var bar := _mi(cm, rust, base + Vector3.UP * 0.17, self)
		bar.rotation.z = (k - 1) * 0.06
		for r in 6:
			var tm := TorusMesh.new()
			tm.inner_radius = 0.0042; tm.outer_radius = 0.0062; tm.rings = 6; tm.ring_segments = 4
			_mi(tm, rust, Vector3(0, -0.14 + r * 0.055, 0), bar)
	var ash_fall := CPUParticles3D.new()
	add_child(ash_fall)
	ash_fall.global_position = burner + Vector3.UP * 1.0
	var bq := BoxMesh.new()
	bq.size = Vector3(0.008, 0.008, 0.008)
	bq.material = _mat(Color(0.55, 0.53, 0.5), 1.0)
	ash_fall.mesh = bq
	ash_fall.amount = 40
	ash_fall.one_shot = true
	ash_fall.explosiveness = 0.7
	ash_fall.lifetime = 1.6
	ash_fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash_fall.emission_box_extents = Vector3(0.03, 0.8, 0.03)
	ash_fall.gravity = Vector3(0, -9.8, 0)
	ash_fall.emitting = true
	building.play_at("Debris1" if building.sounds.has("Debris1") else "Knock", burner, -12.0, 1.4)
	var f: int = building.floor_at(burner.y + 0.3)
	if f == 3:
		flags.rebar = true
	a.state = 3
	_bump(0.2)
	_say("香灰沒有往下掉，一路往上長，頂到了天花板。\n……香爐裡插的不是香，是三根生鏽的鋼筋。", 6.0)

# ---------------- the red figure on the permit drawing ----------------

func _update_mark(p: Node3D, dt: float) -> void:
	var f: int = p.current_floor()
	if f != _stay_floor:
		_stay_floor = f
		_stay = 0.0
	_stay += dt
	if mark.is_empty() and f >= 1 and f < building.floors and _stay > 100.0 and building.cleared_count >= 1:
		mark = {"floor": f, "pos": Vector2(-1.42, -3.08), "state": "wait"}
	if mark.is_empty() or mark.state == "gone" or mark.state == "fixed":
		return
	var me2 := Vector2(p.global_position.x, p.global_position.z)
	if mark.state == "wait":
		if f == mark.floor and me2.distance_to(mark.pos) < 0.9:
			mark.state = "follow"
			_trail.clear()
		return
	# it goes where you were standing a few seconds ago
	_trail_t -= dt
	if _trail_t <= 0.0:
		_trail_t = 0.25
		if f == mark.floor:
			_trail.append(me2)
			if _trail.size() > 16:
				_trail.pop_front()
	if _trail.size() >= 12:
		var goal: Vector2 = _trail[0]
		mark.pos = (mark.pos as Vector2).move_toward(goal, dt * 0.45)
	if f == mark.floor and me2.distance_to(mark.pos) < 0.45:
		mark.state = "gone"
		building.play_2d("Breath" if building.sounds.has("Breath") else "Whisper", -8.0, 0.95)
		_bump(0.25)

# ---------------- the roof ----------------

func fragments() -> int:
	var n := 0
	if flags.mail: n += 1
	if flags.intercom and flags.meter: n += 1
	if flags.newspaper: n += 1
	if flags.rebar and flags.range: n += 1
	return n

func _update_route(p: Node3D) -> void:
	if true_route or cursed or p.current_floor() < building.floors:
		return
	if fragments() < 4:
		return
	true_route = true
	if building.scares and building.scares.has_method("silence"):
		building.scares.silence()
	# only the wind is left
	for n in building.find_children("*", "AudioStreamPlayer3D", true, false):
		var ap: AudioStreamPlayer3D = n
		if ap.stream != building.sounds.get("Wind"):
			ap.stop()
	building.night(-20.0)
	# the rooftop rooms are drawn on the permit: the newest one included
	for r in building.growth_rects:
		var x0: float = r[0]; var x1: float = r[1]; var o0: float = r[2]; var o1: float = r[3]; var s: int = r[4]
		building.add_plan(building.floors, x0, UY(s, o0), x1, UY(s, o0))
		building.add_plan(building.floors, x0, UY(s, o1), x1, UY(s, o1))
		building.add_plan(building.floors, x0, UY(s, o0), x0, UY(s, o1))
		building.add_plan(building.floors, x1, UY(s, o0), x1, UY(s, o1))
	mark = {"floor": building.floors, "pos": Vector2(_roof_mirror_c.x, _roof_mirror_c.z), "state": "fixed"}

# ==========================================================================================
# the endings
# ==========================================================================================

func _record(id: String) -> int:
	var cf := ConfigFile.new()
	cf.load("user://endings.cfg")
	cf.set_value("endings", id, true)
	cf.save("user://endings.cfg")
	return cf.get_section_keys("endings").size()

func _begin(id: String) -> void:
	ending = id
	var p := _player()
	if p and p.hud:
		p.hud.begin_ending(id == "NE")
	building.papers.close()

## Fade to black and show which ending this was.
func _card(kind: String, title: String, line: String, fade: float = 1.2) -> void:
	var got := _record(ending)
	var pl := _player()
	if pl and pl.hud:
		pl.hud.begin_ending()     # the card: now the controls go
	_end_kind.text = L.t(kind)
	_end_title.text = L.t(title)
	_end_line.text = L.t(line)
	var touch: bool = building.player and building.player.hud and building.player.hud.touch_ui
	_end_hint.text = L.t("已達成結局 %d／5\n\n遊戲製作　Dylan Liao\n\n%s") % [got, L.t("點一下畫面回到標題" if touch else "按任意鍵回到標題")]
	if _end_seal:
		_end_seal.queue_free()
	_end_seal = FolkUI.Seal.new(title.replace("《", "").replace("》", "").left(4), 84, 0.1)
	_end_seal.position = Vector2(540 - 84 - 40, 680 - 84 - 30)
	_end_card.add_child(_end_seal)
	var tw := create_tween()
	tw.tween_property(_end_layer, "color:a", 1.0, fade)
	tw.tween_interval(0.8)
	tw.tween_property(_end_card, "modulate:a", 1.0, 1.0)
	_end_hint.modulate.a = 0.0
	tw.tween_property(_end_box, "modulate:a", 1.0, 1.6)
	tw.tween_interval(1.2)
	tw.tween_callback(func():
		_end_ready = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	tw.tween_property(_end_hint, "modulate:a", 1.0, 0.5)

func _input(e: InputEvent) -> void:
	if not _end_ready:
		return
	var go: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed) or (e is InputEventJoypadButton and e.pressed)
	if go:
		_end_ready = false
		leaving = true
		get_viewport().set_input_as_handled()
		# loading the building again takes a while on a phone: say so at once, then go
		_end_hint.modulate.a = 1.0
		_end_hint.text = L.t("回到標題中……")
		get_tree().paused = false
		await get_tree().process_frame
		await get_tree().process_frame
		if get_tree().current_scene:
			get_tree().change_scene_to_file("res://loading.tscn")

## BE-1 《入贅》: you picked up the red envelope.
func bad_envelope() -> void:
	if ending != "":
		return
	_begin("BE1")
	var p := _player()
	building.story.emit("bride")
	p.frozen = true
	var fwd: Vector3 = -p.global_transform.basis.z
	fwd.y = 0.0
	var sl: Node3D = building.scares.slippers
	if sl == null:
		sl = building.scares._make_slippers()
		building.scares.slippers = sl
	var at: Vector3 = p.global_position + fwd.normalized() * 0.45
	at.y = building.scares._ground(at)
	sl.global_position = at
	sl.look_at(Vector3(p.global_position.x, at.y, p.global_position.z), Vector3.UP)
	sl.visible = true
	# you look down at the red slippers; a red hem is standing just past them. Look up: the bride.
	var sc = building.scares
	var Ghost: GDScript = load("res://scripts/ghost.gd")
	var her: Node3D = null
	if Ghost.available():
		her = Ghost.build(sc, 1)
		her.visible = false
		Ghost.bow(her, true)
		Ghost.light_face(her, 0.0)
		var hat: Vector3 = p.global_position + fwd.normalized() * 0.78
		hat.y = building.scares._ground(hat)
		her.global_position = hat
		sc._face_to(her, p)
		be1_bride = her
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_method(func(v: float):
		p.pitch = v
		p._apply_look(), p.pitch, -1.05, 2.2).set_trans(Tween.TRANS_SINE)
	if her == null:
		tw.tween_interval(3.0)
		tw.tween_callback(func(): _card("壞結局", "《入贅》", "你答應了。\n從今晚起，你是這棟樓的新住戶。", 2.5))
		return
	tw.tween_interval(1.4)
	tw.tween_callback(func():
		her.visible = true
		Ghost.light_face(her, 0.35)
		building.play_2d("Whisper" if building.sounds.has("Whisper") else "Stinger", -4.0, 0.9))
	tw.tween_interval(2.2)
	# up the red dress, slowly, to where her face should be
	var face_pitch := atan2(Ghost.face(her).y - p.cam.global_position.y, 0.78)
	tw.tween_method(func(v: float):
		p.pitch = v
		p._apply_look(), -1.05, face_pitch - 0.08, 3.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.6)
	tw.tween_callback(func():
		Ghost.bow(her, false)
		Ghost.light_face(her, 1.6)
		building.play_2d("Scream", 6.0, 0.92)
		building.play_2d("Stinger", 4.0)
		# and she is right there: her face a hand's breadth from yours
		var cam: Camera3D = p.cam
		var fw := -cam.global_transform.basis.z
		fw.y = 0.0
		fw = fw.normalized()
		var face_off: Vector3 = Ghost.face(her) - her.global_position
		var want: Vector3 = cam.global_position + fw * 0.42
		her.global_position = Vector3(want.x, want.y - face_off.y + 0.02, want.z)
		sc._face_to(her, p)
		p.flash_out(0.12)
		p.pitch = 0.0
		p._apply_look())
	tw.tween_interval(1.1)
	tw.tween_callback(func(): _card("壞結局", "《入贅》", "你答應了。\n從今晚起，你是這棟樓的新住戶。", 0.1))

## BE-3 《大凶》: the third 陰筊 in a row.
func bad_blocks(at: Vector3) -> void:
	if ending != "":
		return
	_begin("BE3")
	var p := _player()
	p.frozen = true
	var f: int = building.floor_at(at.y + 0.3)
	for fl in building.flickers:
		var l: Light3D = fl.light
		if is_instance_valid(l) and building.floor_at(l.global_position.y) == f:
			fl.base = 0.0
			fl.chaos = 0.0
			fl.boost = 0.0
			l.light_energy = 0.0
			l.visible = false
			if fl.glow:
				fl.glow.emission_energy_multiplier = 0.0
				fl.glow_base = 0.0
	for a in building.anomalies:
		if a.has("lamp") and a.lamp and is_instance_valid(a.lamp):
			(a.lamp as Light3D).visible = false
	building.play_2d("Click", 2.0, 0.55)
	p.flash_out(60.0)
	# silence: every sound in the building stops
	for n in building.find_children("*", "AudioStreamPlayer3D", true, false):
		(n as AudioStreamPlayer3D).stop()
	for n in building.get_children():
		if n is AudioStreamPlayer:
			(n as AudioStreamPlayer).stop()
		elif n is Bed:
			n.hush()
	if p.has_method("hush"):
		p.hush()
	var back: Vector3 = p.global_transform.basis.z
	for k in 7:
		var d := 7.0 - k
		var spot: Vector3 = p.global_position + back * d + Vector3.UP * 1.0 + p.global_transform.basis.x * sin(k * 1.3) * 0.6
		get_tree().create_timer(3.0 + k * 0.85).timeout.connect(func():
			building.play_at("Paper" if building.sounds.has("Paper") and k % 2 == 0 else "Creak", spot, -6.0 + k, randf_range(0.6, 0.75)))
	get_tree().create_timer(3.0 + 7 * 0.85 + 0.3).timeout.connect(func():
		_end_layer.color.a = 1.0
		building.play_2d("DoorSlam" if building.sounds.has("DoorSlam") else "Gate", 6.0, 0.8))
	get_tree().create_timer(3.0 + 7 * 0.85 + 2.0).timeout.connect(func():
		_card("壞結局", "《大凶》", "三次陰筊，神明說了三次不准。\n黑暗裡，紙紮人的關節一節一節地響，越來越近。", 0.1))

## The newest room on the roof came down. NE, BE-2 (TE never gets here).
func final_cleared() -> void:
	if ending != "":
		return
	_begin("BE2" if cursed else "NE")
	if ending == "BE2":
		get_tree().create_timer(4.0).timeout.connect(func(): _say("稽查完畢。收工。", 3.0))
		get_tree().create_timer(7.0).timeout.connect(_be2_shake)
	else:
		get_tree().create_timer(4.5).timeout.connect(func(): _say("稽查完畢。\n下樓，收工。", 5.0))
		_ne_t = 0.0

func _be2_shake() -> void:
	var p := _player()
	p.frozen = true
	_shake = 2.8
	building.play_2d("Collapse", 4.0, 0.6)
	building.play_2d("Thud", 4.0, 0.5)
	# the last thing painted with 拆 is you
	var tr := TextureRect.new()
	tr.texture = _spray_tex
	tr.modulate = Color(0.85, 0.05, 0.03, 0.0)
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_layer.get_parent().add_child(tr)
	_end_layer.get_parent().move_child(tr, _end_layer.get_index())
	var tw := create_tween()
	tw.tween_property(tr, "modulate:a", 0.95, 1.4)
	tw.tween_interval(1.4)
	tw.tween_callback(func(): _card("壞結局", "《業障》", "最後一面牆拆完了。\n名單上還剩一個：你。", 0.4))

func _update_endings(p: Node3D, dt: float) -> void:
	if _shake > 0.0:
		_shake -= dt
		var k := clampf(_shake, 0.0, 1.0)
		p.head.position = Vector3(randf_range(-0.06, 0.06) * k, p.EYE + randf_range(-0.08, 0.08) * k, 0)
		p.roll = randf_range(-0.12, 0.12) * k
	if ending == "NE" and not _ne_flipped:
		_ne_t += dt
		var rz: float = building.floors * building.FH
		var on_mid: bool = p.global_position.y < (rz - 60.0) * 0.01 and p.global_position.y > (rz - 200.0) * 0.01 and -p.global_position.z * 100.0 > 690.0
		if on_mid or _ne_t > 60.0:
			# round the corner: the number on the wall says 2F again, and on every landing below
			_ne_flipped = true
			for k in range(1, numbers.size()):
				(numbers[k] as Label3D).text = "2F"
			_ne_t = 0.0
	elif ending == "NE" and not _ne_out:
		# you walk down past one 2F after another. The card comes at the real one, or wherever you stop
		# to look at a number that says it is; nobody has to find out that it wants the ground floor
		_ne_t += dt
		var y: float = p.global_position.y * 100.0
		var by_number := false
		for k in range(1, building.floors):
			var at: Vector3 = (numbers[k] as Label3D).global_position
			by_number = by_number or absf(y - k * building.FH) < 40.0 and Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() < 4.0
		_ne_still = _ne_still + dt if by_number and Vector2(p.velocity.x, p.velocity.z).length() < 0.4 else 0.0
		if y < building.FH + 20.0 or _ne_still > 2.0 or _ne_t > 40.0:
			_ne_out = true
			get_tree().create_timer(0.4).timeout.connect(func():
				_card("普通結局", "《拆除完畢》", "稽查完畢。\n下樓的時候，每一層樓梯間的牆上，寫的都是「2F」。", 1.4))

## TE 《結案》: the mirror on the roof, sprayed.
func _truth() -> void:
	_begin("TE")
	var p := _player()
	building.finished = true
	building.dawn_hold = true
	var c: Vector3 = _roof_mirror_c
	get_tree().create_timer(1.6).timeout.connect(func():
		_cav_front.visible = false
		_cav_body.collision_layer = 0
		_skel.visible = true
		_cav_light.light_energy = 0.35
		building._spawn_debris(c + Vector3(0.3, -0.6, 0))
		building.play_at("Collapse", c, 2.0)
		_dust(c))
	get_tree().create_timer(6.0).timeout.connect(func():
		# the night gives way: a garbage truck, scooters, the police radio
		for n in building.find_children("*", "AudioStreamPlayer3D", true, false):
			if n.get_parent() is Bed:
				create_tween().tween_property(n.get_parent(), "level", -60.0, 4.0)
			else:
				create_tween().tween_property(n, "volume_db", -60.0, 4.0)
		building.dawn_hold = false
		building.dawn_rate = 1.0 / 10.0
		if building.sounds.has("Garbage"):
			building.play_2d("Garbage", -6.0)
		building.story.emit("truth"))
	for k in 4:
		get_tree().create_timer(8.0 + k * 3.4).timeout.connect(func():
			building.play_at("Scooter", G(-560, randf_range(-900, 900), 90), -2.0, randf_range(0.9, 1.15)))
	get_tree().create_timer(22.0).timeout.connect(func():
		p.frozen = true
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(p.head, "position:y", 0.22, 3.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(p, "roll", 1.3, 3.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_method(func(v: float):
			p.pitch = v
			p._apply_look(), p.pitch, 0.15, 3.6))
	get_tree().create_timer(25.8).timeout.connect(func():
		_end_layer.color.a = 1.0
		building.play_2d("Thud", 0.0, 0.6))
	get_tree().create_timer(27.5).timeout.connect(_news_card)

func _dust(at: Vector3) -> void:
	var d := CPUParticles3D.new()
	add_child(d)
	d.global_position = at + Vector3(0.2, -0.4, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 0.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _glow_tex()
	m.albedo_color = Color(0.62, 0.6, 0.56, 0.35)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	d.mesh = q
	d.amount = 40
	d.lifetime = 5.0
	d.one_shot = true
	d.explosiveness = 0.8
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	d.emission_box_extents = Vector3(0.3, 1.0, 0.6)
	d.direction = Vector3(1, 0.3, 0)
	d.spread = 60.0
	d.gravity = Vector3(0, -0.05, 0)
	d.initial_velocity_min = 0.3
	d.initial_velocity_max = 1.0
	d.damping_min = 0.4
	d.damping_max = 0.8
	d.scale_amount_min = 0.8
	d.scale_amount_max = 2.2
	d.emitting = true

func _news_card() -> void:
	var today := Time.get_datetime_dict_from_system()
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.95, 0.93)
	sb.set_content_margin_all(0)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(700, 0)
	panel.modulate.a = 0.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	panel.add_child(col)
	var bar := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.72, 0.06, 0.05)
	bsb.set_content_margin_all(16)
	bar.add_theme_stylebox_override("panel", bsb)
	col.add_child(bar)
	var head := Label.new()
	head.text = L.t("地方新聞快訊")
	head.add_theme_font_size_override("font_size", 30)
	head.add_theme_color_override("font_color", Color(1, 1, 1))
	bar.add_child(head)
	var body_m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		body_m.add_theme_constant_override("margin_" + side, 26)
	col.add_child(body_m)
	var body_col := VBoxContainer.new()
	body_col.add_theme_constant_override("separation", 14)
	body_m.add_child(body_col)
	var date := Label.new()
	date.text = L.t("%s　上午 07:42") % L.date(today)
	date.add_theme_font_size_override("font_size", 18)
	date.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
	body_col.add_child(date)
	var title := Label.new()
	title.text = L.t("老公寓頂樓夾層驚見白骨　十年前失蹤稽查員尋獲")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(640, 0)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
	body_col.add_child(title)
	var txt := Label.new()
	txt.text = L.t("高雄一棟屋齡近 50 年的老公寓昨日進行頂樓違建拆除作業，怪手敲開水塔旁夾層時，驚見一具白骨，經比對證件確認為十年前失蹤的市府違建稽查員。警方目前已朝他殺方向偵辦，懸了十年的失蹤案，正式結案。")
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.custom_minimum_size = Vector2(640, 0)
	txt.add_theme_font_size_override("font_size", 22)
	txt.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
	body_col.add_child(txt)
	_end_layer.add_child(panel)
	# anchored at the centre and growing both ways, so it stays centred however the text wraps
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = 0
	panel.offset_right = 0
	panel.offset_top = 0
	panel.offset_bottom = 0
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 1.5)
	tw.tween_interval(11.0)
	tw.tween_property(panel, "modulate:a", 0.0, 1.2)
	tw.tween_callback(func():
		panel.queue_free()
		_punch_out()
		await get_tree().create_timer(7.4).timeout
		_card("隱藏真結局", "《結案》", "十年前走上頂樓的那個稽查員，\n終於下班了。", 0.1))

## His card, ten years late: the clock takes it, and stamps him out.
func _punch_out() -> void:
	var c := TextureRect.new()
	c.texture = load("res://textures/papers/punchcard.jpg")
	c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_top = 24
	c.offset_bottom = -24
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.modulate.a = 0.0
	_end_layer.add_child(c)
	var tw := create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.8)
	tw.tween_interval(1.7)
	tw.tween_callback(func():
		building.play_2d("Gate", -8.0, 1.9)
		building.play_2d("Thud", -6.0, 1.5)
		c.texture = load("res://textures/papers/punchcard_2.jpg"))
	tw.tween_interval(3.8)
	tw.tween_property(c, "modulate:a", 0.0, 0.9)
	tw.tween_callback(c.queue_free)

# ==========================================================================================
# sounds made on the spot
# ==========================================================================================

func _wav(samples: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w

## 滋——: an old intercom line opening.
func _make_static(sec: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(sec * rate)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var env := clampf(t / 0.03, 0.0, 1.0) * clampf((sec - t) / 0.15, 0.0, 1.0)
		var noise := randf_range(-1.0, 1.0)
		lp = lp * 0.55 + noise * 0.45
		var hum := sin(TAU * 100.0 * t) * 0.25 + sin(TAU * 300.0 * t) * 0.1
		var crackle := 0.8 if randf() < 0.002 else 0.0
		s[i] = (lp * 0.45 + hum + crackle) * env * 0.7
	return _wav(s, rate, false)

func _make_beep() -> AudioStreamWAV:
	var rate := 22050
	var n := int(0.09 * rate)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / rate
		s[i] = (1.0 if sin(TAU * 2700.0 * t) > 0.0 else -1.0) * 0.25 * clampf((0.09 - t) / 0.01, 0.0, 1.0)
	return _wav(s, rate, false)

## The end run into the beginning, so that a loop of it has no seam.
func _joined(s: PackedFloat32Array, over: int) -> PackedFloat32Array:
	var n := s.size() - over
	for i in over:
		var k := float(i) / over
		s[i] = s[i] * sqrt(k) + s[n + i] * sqrt(1.0 - k)
	s.resize(n)
	return s

## An empty channel, going on and on.
func _make_snow(sec: float) -> AudioStreamWAV:
	var rate := 22050
	var over := int(0.6 * rate)
	var n := int(sec * rate) + over
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var crackle := 0.0
	for i in n:
		lp = lp * 0.55 + randf_range(-1.0, 1.0) * 0.45
		crackle = randf_range(0.4, 0.8) if randf() < 0.0004 else crackle * 0.6
		s[i] = (lp * 0.45 + crackle + sin(TAU * 100.0 * i / rate) * 0.12) * 0.7
	return _wav(_joined(s, over), rate, true)

## A water meter's mechanism running much too fast. Old gears: no tick is as loud as the last or
## quite on time, over long enough that nobody hears it come round.
func _make_tick() -> AudioStreamWAV:
	var rate := 22050
	var over := int(0.05 * rate)
	var n := 5 * rate + over
	var s := PackedFloat32Array()
	s.resize(n)
	var since := 0.0
	var gap := 1.0 / 28.0
	var loud := 0.5
	var pitch := 2200.0
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		since += 1.0 / rate
		if since >= gap:
			since = 0.0
			gap = randf_range(0.8, 1.25) / 28.0
			loud = randf_range(0.28, 0.55)
			pitch = randf_range(1900.0, 2500.0)
		ph += TAU * (180.0 + 9.0 * sin(TAU * 0.8 * t) + 4.0 * sin(TAU * 7.0 * t)) / rate
		s[i] = exp(-since * 1680.0) * sin(TAU * pitch * since) * loud + sin(ph) * 0.07
	return _wav(_joined(s, over), rate, true)


# ---------------- the CRTs ----------------
const TV_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D pic : source_color, filter_linear;
uniform float snow = 1.0;
uniform float flash = 0.0;
uniform vec2 grid = vec2(2.0, 2.0);    // how many shots across and down in the picture
uniform float hold = 4.2;              // seconds to a shot
uniform float pan = 1.0;               // the camera drifting over a photograph (0: film from the game)
uniform float at = 0.0;                // where in the programme this set started
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 c = UV - 0.5;
	vec2 uv = 0.5 + c * (1.0 + 0.14 * dot(c, c));
	float roll = fract(TIME * 0.11);
	uv.x += (h(vec2(floor(uv.y * 120.0), floor(TIME * 24.0))) - 0.5) * 0.007;
	// which shot, and how far into it: a slow push in or a drift sideways, an unsteady shoulder
	float clock = TIME / hold + at;
	float shot = mod(floor(clock), grid.x * grid.y);
	float in_shot = fract(clock);
	float way = mod(shot, 2.0) * 2.0 - 1.0;
	vec2 q = clamp(uv, 0.0, 1.0) - 0.5;
	q *= 1.0 - pan * (0.05 + 0.07 * (way > 0.0 ? in_shot : 1.0 - in_shot));
	q.x += pan * way * (in_shot - 0.5) * 0.035;
	q += pan * vec2(sin(TIME * 1.7), sin(TIME * 2.3 + 1.0)) * 0.0022;
	vec2 cell = vec2(mod(shot, grid.x), floor(shot / grid.x));
	vec3 col = textureLod(pic, (cell + clamp(q + 0.5, 0.004, 0.996)) / grid, 0.0).rgb;
	// the picture rolls for a moment at a cut
	float cut = smoothstep(0.045, 0.0, in_shot);
	col = mix(col, vec3(h(vec2(floor(uv.y * 90.0), floor(TIME * 40.0)))), cut * 0.7);
	float n = h(floor(uv * vec2(160.0, 120.0)) + floor(TIME * 30.0) * 7.0);
	col = mix(col, vec3(n * 0.9), snow);
	col *= 0.84 + 0.16 * sin(uv.y * 520.0);
	col += 0.07 * exp(-pow((uv.y - roll) * 12.0, 2.0));
	col *= smoothstep(0.78, 0.32, length(c));
	ALBEDO = col + flash;
}
"""

func _build_tvs() -> void:
	var sh := Shader.new()
	sh.code = TV_SHADER
	# snow without a seam; the recording of a radio between stations when the build has it
	var recorded: bool = building.sounds.has("TVStatic")
	var hum: AudioStream = building.sounds["TVStatic"] if recorded else _make_snow(6.0)
	for i in building.tvs.size():
		var t: Dictionary = building.tvs[i]
		var sd: int = t.s
		var n := N(0, sd, 0)
		var m := ShaderMaterial.new()
		m.shader = sh
		_tv_show(m, _tv_channel(t))
		var at := G(t.x, UY(sd, t.o), t.z)
		var q := _quad(self, m, at, t.w * 0.01, t.h * 0.01, n)
		q.visible = false
		var l := OmniLight3D.new()
		l.light_color = Color(0.62, 0.72, 1.0)
		l.light_energy = 0.0
		l.omni_range = 3.0
		l.shadow_enabled = false
		add_child(l)
		l.global_position = at + n * 0.35
		var a := AudioStreamPlayer3D.new()
		a.stream = hum
		a.bus = "SFX"
		a.volume_db = -14.0 if recorded else -22.0
		a.max_distance = 9.0
		a.unit_size = 2.0
		add_child(a)
		a.global_position = at
		var b := _body(self, 1, t.x - 36, t.x + 36, UY(sd, t.o - 44), UY(sd, t.o + 1), t.z - 28, t.z + 28, "tv")
		b.set_meta("tv", i)
		var on: bool = t.f == 1 and sd == -1   # 2F A's set was left on: snow, nobody watching
		tv_sets.append({"screen": q, "mat": m, "light": l, "hum": a, "on": on, "seen": false, "ch": _tv_channel(t), "at": at, "n": n})
		if on:
			q.visible = true

## Which broadcast a flat's set is tuned to: one per flat, in household order.
func _tv_show(m: ShaderMaterial, ch: int) -> void:
	m.set_shader_parameter("pic", load("res://textures/T_TV_%d.jpg" % ch))
	m.set_shader_parameter("grid", Vector2(4, 2) if ch == 5 else Vector2(2, 2))
	m.set_shader_parameter("hold", 1.6 if ch == 5 else (0.09 if ch == 7 else 4.2))
	m.set_shader_parameter("pan", 0.0 if ch == 5 or ch == 7 else 1.0)

func _tv_channel(t: Dictionary) -> int:
	return clampi((int(t.f) - 1) * 2 + (0 if int(t.s) < 0 else 1), 0, 5)

func tvs_seen() -> int:
	var n := 0
	for tv in tv_sets:
		if tv.seen:
			n += 1
	return n

func _use_tv(i: int) -> String:
	if i < 0 or i >= tv_sets.size() or _tv_story >= 0.0:
		return ""
	var tv: Dictionary = tv_sets[i]
	building.play_at("Click", tv.at, -6.0, 0.8)
	if tv.on and tv.seen:
		_tv_power(tv, false)
		_say("你把電視關了。\n螢幕暗下去的那一下，裡面好像有人往前靠了一步。", 4.5)
		return ""
	_tv_power(tv, true)
	var m: ShaderMaterial = tv.mat
	m.set_shader_parameter("snow", 1.0)
	get_tree().create_timer(0.9).timeout.connect(func(): m.set_shader_parameter("snow", 0.12))
	var first: bool = not tv.seen
	tv.seen = true
	_bump(0.12)
	var line: String = TV_LINES[int(tv.ch)]
	var n := tvs_seen()
	if first and n >= tv_sets.size() and not tv_all:
		tv_all = true
		_tv_story = 0.0
	_say(L.t(line) + (L.t("\n（已打開的電視：%d／%d）") % [n, tv_sets.size()] if first and not tv_all else ""), 6.0)
	return ""

func _tv_power(tv: Dictionary, on: bool) -> void:
	tv.on = on
	(tv.screen as MeshInstance3D).visible = on
	(tv.light as OmniLight3D).light_energy = 0.55 if on else 0.0
	var a: AudioStreamPlayer3D = tv.hum
	if on and not a.playing:
		a.play(randf() * a.stream.get_length() * 0.95)      # no two sets hiss together
	elif not on:
		a.stop()

## All six on: every set tunes to the same channel, the altar, and the hidden story is told.
func _update_tvs(p: Node3D, dt: float) -> void:
	_tv_t += dt
	for tv in tv_sets:
		if tv.on:
			(tv.light as OmniLight3D).light_energy = 0.52 + 0.06 * sin(_tv_t * 3.1 + float(tv.ch)) + 0.05 * sin(_tv_t * 7.7)
	if _tv_story < 0.0:
		return
	var was := _tv_story
	_tv_story += dt
	var at := func(t: float) -> bool: return was < t and _tv_story >= t
	if at.call(3.5):
		for tv in tv_sets:
			_tv_power(tv, true)
			_tv_show(tv.mat, 6)
			(tv.mat as ShaderMaterial).set_shader_parameter("snow", 0.08)
		if building.sounds.has("Chant"):
			building.play_2d("Chant", -8.0)
		_say("整棟樓的電視，同時跳到同一台。\n畫面上是滿天的天燈，最近的那一盞，寫著你的名字。", 6.0)
		_bump(0.6)
	if at.call(10.0):
		_say("民國六十六年蓋這棟樓的時候，有人交代住戶：\n每一戶的電視都不准關。", 6.0)
	if at.call(16.5):
		_say("因為「它」只會看著有畫面的地方。\n……你剛剛，把六台全部打開了。", 6.0)
	if at.call(22.5):
		var near: Dictionary = tv_sets[0]
		for tv in tv_sets:
			if (tv.at as Vector3).distance_to(p.global_position) < (near.at as Vector3).distance_to(p.global_position):
				near = tv
		for tv in tv_sets:
			_tv_show(tv.mat, 7)
			(tv.mat as ShaderMaterial).set_shader_parameter("snow", 0.0)
			(tv.mat as ShaderMaterial).set_shader_parameter("flash", 0.15)
		if building.sounds.has("Stinger"):
			building.play_2d("Stinger", 0.0)
		_bump(1.0)
	if at.call(23.1):
		for tv in tv_sets:
			(tv.mat as ShaderMaterial).set_shader_parameter("flash", 0.0)
			_tv_show(tv.mat, int(tv.ch))
			_tv_power(tv, false)
		_say("六台電視一起熄了。\n黑掉的螢幕裡，映著你，和你身後的另一個人。", 6.0)
		_tv_story = -1.0
