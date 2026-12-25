extends Node3D
## Real planar mirrors. One SubViewport camera, mirrored through the plane of the nearest mirror
## the player is looking at, renders what that mirror shows (the stairwell, the flashlight beam,
## the player's own body on L_ME); the other mirrors show old dark glass until you come to them.
## The camera's off-axis frustum is cut to the mirror's rectangle, with its near plane on the
## glass, so nothing behind the wall leaks in.

const L_MIRROR := 1 << 18      # the mirror glass itself: the mirror camera must not see it

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D refl : source_color, filter_linear, repeat_disable;
uniform float live = 0.0;
uniform float flip = 1.0;
uniform float fog = 0.0;          // 0 clear .. 1 steamed over
uniform float cracked = 0.0;      // 1: broken into shards, each at its own small angle
uniform vec2 size = vec2(0.48, 0.88);
uniform vec2 hit = vec2(0.38, 0.4);   // where it was struck
uniform float dim = 1.18;         // the reflection lifted a little: a dark hall in old silvering read as black glass
uniform vec3 tint : source_color = vec3(0.92, 0.95, 0.97);
uniform vec3 glass : source_color = vec3(0.035, 0.038, 0.042);
float h21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// The break: long cracks out from the blow, short ones across them. Gives the shard's own number
// and how far (metres) the nearest crack is.
vec2 shard(vec2 uv) {
	vec2 p = (uv - hit) * size;
	float r = length(p);
	float a = atan(p.y, p.x);
	const int N = 11;
	float best = 99.0;
	float line = 99.0;
	int id = 0;
	for (int i = 0; i < N; i++) {
		float s = float(i);
		float ang = (s + 0.6 * h21(vec2(s, 3.0))) / float(N) * 6.28319;
		ang += 0.09 * sin(r * 17.0 + s * 2.3) + 0.03 * sin(r * 61.0 + s * 5.1);
		float d = mod(a - ang, 6.28319);
		if (d < best) { best = d; id = i; }
		line = min(line, min(d, 6.28319 - d) * r);
	}
	float s2 = float(id);
	float w = cos((best - 0.28) * 1.0);                       // a straight crack across, not an arc
	float r1 = (0.05 + 0.06 * h21(vec2(s2, 11.0))) / w;
	float r2 = (0.17 + 0.16 * h21(vec2(s2, 23.0))) / w;
	line = min(line, min(abs(r - r1), abs(r - r2)));
	float ring = step(r1, r) + step(r2, r);
	return vec2(s2 * 3.0 + ring + 1.0, line);
}

void fragment() {
	vec2 uv = vec2(flip > 0.5 ? 1.0 - UV.x : UV.x, UV.y);
	vec3 c = glass;
	vec2 sh = vec2(0.0, 1.0);
	float lift = 1.0;
	if (cracked > 0.5) {
		sh = shard(UV);
		uv += (vec2(h21(vec2(sh.x, 1.7)), h21(vec2(sh.x, 9.2))) - 0.5) * vec2(0.075, 0.05);
		lift = 0.86 + 0.3 * h21(vec2(sh.x, 4.4));
	}
	if (live > 0.5) {
		vec3 r = texture(refl, uv).rgb;
		if (fog > 0.0) {
			vec3 acc = vec3(0.0);
			for (int i = 0; i < 10; i++) {
				float a = float(i) * 2.39996;
				float rr = sqrt(float(i) + 0.5) / 3.2;
				acc += texture(refl, uv + vec2(cos(a), sin(a)) * rr * 0.03 * fog).rgb;
			}
			float steam = fog * (0.55 + 0.45 * vnoise(UV * vec2(7.0, 11.0)));
			r = mix(r, acc / 10.0, steam);
			r = mix(r, vec3(0.07, 0.075, 0.08), steam * 0.3);
		}
		c = r * tint * dim * lift;
	}
	// the silvering goes at the edges and in spots: darker, a little brown
	vec2 e = min(UV, 1.0 - UV);
	float edge = smoothstep(0.0, 0.05, min(e.x, e.y * 0.7));
	float spots = smoothstep(0.82, 0.9, vnoise(UV * vec2(18.0, 26.0))) * (1.0 - smoothstep(0.02, 0.2, min(e.x, e.y))) ;
	c *= mix(0.55, 1.0, edge) * (1.0 - 0.6 * spots);
	c += vec3(0.02, 0.014, 0.008) * (1.0 - edge);
	// a faint film of dust and fingerprints that catches the light
	c += vec3(0.006) * vnoise(UV * vec2(40.0, 60.0)) * live;
	if (cracked > 0.5) {
		// the crack: black where the silver is gone, a bright edge where the glass catches light
		float px = fwidth(UV.x) * size.x;
		float wd = 0.0009 + px * 0.6;
		c = mix(c, c * 1.5 + vec3(0.035, 0.038, 0.04), smoothstep(wd * 3.2, wd * 1.4, sh.y));
		c = mix(c, vec3(0.004), smoothstep(wd * 1.3, wd * 0.6, sh.y));
		// the piece at the blow itself has fallen out
		float r = length((UV - hit) * size);
		c = mix(c, vec3(0.006, 0.005, 0.004), smoothstep(0.017, 0.013, r + 0.004 * vnoise(UV * 60.0)));
	}
	ALBEDO = c;
}
"""

var _shader: Shader
var _list: Array = []          # {mi, mat, c, n, w, h, fog}
var _sub: SubViewport
var _cam: Camera3D
var _active = null
var mobile := false
var res := 720
var web := OS.has_feature("web")
var _tick := 0
var torch: SpotLight3D = null  # the player's torch: shone at a live mirror, the beam comes back off it
var _bounce: SpotLight3D = null

## How many pixels high a mirror's picture is (settings.gd 鏡面反射).
func set_res(r: int) -> void:
	if r == res:
		return
	res = r
	_active = null      # the next update sizes the picture anew

func _ready() -> void:
	_shader = Shader.new()
	_shader.code = SHADER
	_sub = SubViewport.new()
	_sub.name = "MirrorView"
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sub.msaa_3d = Viewport.MSAA_2X
	_sub.positional_shadow_atlas_size = 2048
	if OS.has_feature("web"):
		# a browser: half the reflection's pixels, no extra smoothing, a small shadow map
		res = 360
		_sub.msaa_3d = Viewport.MSAA_DISABLED
		_sub.positional_shadow_atlas_size = 512
	add_child(_sub)
	_cam = Camera3D.new()
	_cam.cull_mask = 0xFFFFF & ~L_MIRROR & ~(1 << 17)   # nor the first-person hands (hands.gd)
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_cam.current = true
	_sub.add_child(_cam)

## A window at night: you see through it, and on it, faint, whatever is lit on your side of it
## (you, your torch, the room). Added over the glass, the dark parts give nothing back.
const GLASS_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D refl : source_color, filter_linear, repeat_disable;
uniform float live = 0.0;
uniform float flip = 1.0;
uniform float fog = 0.0;
uniform float strength = 0.4;
void fragment() {
	vec2 uv = vec2(flip > 0.5 ? 1.0 - UV.x : UV.x, UV.y);
	vec3 r = live > 0.5 ? texture(refl, uv).rgb : vec3(0.0);
	// a reflection off plain glass is stronger at a slant than straight on
	float slant = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = r * strength * (0.75 + 0.6 * slant);
}
"""
var _glass_shader: Shader

## Turn a quad (MeshInstance3D facing n) into a mirror. c: its centre, w, h: its size in metres.
## glass: a window, not a mirror (it adds a faint reflection over what is behind it).
func add(mi: MeshInstance3D, c: Vector3, n: Vector3, w: float, h: float, fog: float = 0.0, glass: bool = false) -> void:
	var m := ShaderMaterial.new()
	if glass:
		if _glass_shader == null:
			_glass_shader = Shader.new()
			_glass_shader.code = GLASS_SHADER
		m.shader = _glass_shader
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		m.shader = _shader
	m.set_shader_parameter("fog", fog)
	mi.material_override = m
	mi.layers = L_MIRROR
	# which way the quad's U runs, against the mirror camera's right
	var qx: Vector3 = mi.global_basis.x if mi.is_inside_tree() else mi.basis.x
	var cx := Vector3.UP.cross(-n)
	m.set_shader_parameter("flip", 1.0 if qx.dot(cx) < 0.0 else 0.0)
	_list.append({"mi": mi, "mat": m, "c": c, "n": n.normalized(), "w": w, "h": h, "fog": fog, "glass": glass})

## A mirror on something that moves (the glass on a wardrobe door): a QuadMesh facing its own +Z.
## Where it is and which way it faces are read off it again every frame.
func add_moving(mi: MeshInstance3D) -> void:
	add(mi, mi.global_position, mi.global_basis.z, 1.0, 1.0)
	_list[-1]["moving"] = true
	_follow(_list[-1])

func _follow(m: Dictionary) -> void:
	var mi: MeshInstance3D = m.mi
	var q: Vector2 = (mi.mesh as QuadMesh).size
	m.c = mi.global_position
	m.n = mi.global_basis.z.normalized()
	m.w = q.x * mi.global_basis.x.length()
	m.h = q.y * mi.global_basis.y.length()

## Is a mirror showing a live reflection, and which one (for the tests and the eggs).
func live_one():
	return _active

## A mirror is showing the live reflection right now.
func live() -> bool:
	return _active != null

func glass_only(m) -> bool:
	return m != null and bool(m.glass)

## Can any part of this mirror be seen from here: its middle, or a point near one of its corners.
func in_sight(eye: Vector3, m: Dictionary) -> bool:
	var sp := get_world_3d().direct_space_state
	if sp == null:
		return true
	var x := Vector3.UP.cross(m.n).normalized() * float(m.w) * 0.42
	var y := Vector3.UP * float(m.h) * 0.42
	var c: Vector3 = (m.c as Vector3) + (m.n as Vector3) * 0.07
	for off: Vector3 in [Vector3.ZERO, x + y, y - x, x - y, -x - y]:
		var q := PhysicsRayQueryParameters3D.create(eye, c + off, 1)      # L_WORLD: walls, doors, furniture
		if sp.intersect_ray(q).is_empty():
			return true
	return false

func update(cam: Camera3D) -> void:
	if cam == null:
		return
	var eye := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var best = null
	var best_a := 0.0          # the one that is largest to the eye: near, and seen face on
	for m in _list:
		var mi: MeshInstance3D = m.mi
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		if m.has("moving"):
			if mi.global_position.distance_squared_to(eye) > 100.0:
				continue
			_follow(m)
		var n: Vector3 = m.n
		var d: float = (eye - m.c).dot(n)
		var to: Vector3 = (m.c - eye)
		if d < 0.05 or to.length() > 10.0:
			continue
		if fwd.dot(to.normalized()) < 0.15 and to.length() > 0.8:
			continue
		if not cam.is_position_in_frustum(m.c) and to.length() > 1.2:
			continue
		# a real mirror comes before a window, whose reflection is only faint
		var area: float = m.w * m.h * d / pow(maxf(to.length(), 0.3), 3.0)
		if glass_only(m):
			area *= 0.06
			if to.length() > 5.5:
				continue
		if area <= best_a:
			continue
		# behind a wall or a shut door it would draw the whole flat again for nobody to see
		if not in_sight(eye, m):
			continue
		best = m
		best_a = area
	if best != _active:
		if _active != null:
			(_active.mat as ShaderMaterial).set_shader_parameter("live", 0.0)
		_active = best
		if best != null:
			# the faint reflection on a window pane needs no more than half the lines
			var pane := glass_only(best)
			var r := res if not pane else mini(res, 480)
			if not web:
				_sub.msaa_3d = Viewport.MSAA_DISABLED if pane else Viewport.MSAA_2X
				_sub.positional_shadow_atlas_size = 1024 if pane else 2048
			_sub.mesh_lod_threshold = 4.0 if pane else 2.0
			_sub.size = Vector2i(maxi(16, roundi(r * best.w / best.h)), r)
			(best.mat as ShaderMaterial).set_shader_parameter("refl", _sub.get_texture())
			(best.mat as ShaderMaterial).set_shader_parameter("live", 1.0)
	_update_bounce(best)
	if best == null:
		_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	# a browser draws the reflection every other frame: the scene is drawn twice when a mirror
	# is live, and on the web that halves the frame rate (and the sound, mixed on the same thread,
	# breaks up)
	_tick += 1
	# at 120 or 165 frames a second the glass still moves at about 60, a window pane at 30: nobody
	# can tell, and the scene is not drawn twice in every one of them
	var every := clampi(roundi(Engine.get_frames_per_second() / 60.0), 1, 3) if mobile else 1
	if web or (glass_only(best) and mobile):
		every = maxi(2, every * 2)
	if every > 1:
		_sub.render_target_update_mode = SubViewport.UPDATE_ONCE if _tick % every == 0 else SubViewport.UPDATE_DISABLED
	else:
		_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var n2: Vector3 = best.n
	var dd: float = (eye - best.c).dot(n2)
	var e2 := eye - n2 * 2.0 * dd
	var z := -n2
	var y := Vector3.UP
	var x := y.cross(z).normalized()
	_cam.global_transform = Transform3D(Basis(x, y, z), e2)
	var rel: Vector3 = best.c - e2
	_cam.set_frustum(best.h, Vector2(rel.dot(x), rel.dot(y)), maxf(dd, 0.02), 60.0)
	_cam.environment = cam.environment if cam.environment else null
	_cam.attributes = cam.attributes

## The torch beam thrown back off the glass: a second, weaker beam from where it hits, along the
## reflected direction, so the stairwell behind you (and so the reflection too) is lit by it.
func _update_bounce(m) -> void:
	if _bounce == null:
		_bounce = SpotLight3D.new()
		_bounce.name = "MirrorBounce"
		_bounce.top_level = true
		_bounce.shadow_enabled = false
		_bounce.spot_range = 9.0
		_bounce.spot_attenuation = 1.2
		_bounce.spot_angle_attenuation = 1.4
		_bounce.visible = false
		add_child(_bounce)
	var k := 0.0
	var at := Vector3.ZERO
	var dir := Vector3.FORWARD
	if m != null and torch != null and is_instance_valid(torch) and torch.is_visible_in_tree():
		var n: Vector3 = m.n
		var tp := torch.global_position
		var td := -torch.global_basis.z
		var dd := (tp - (m.c as Vector3)).dot(n)
		var den := td.dot(n)
		if dd > 0.0 and den < -0.05:
			var hit := tp + td * (dd / -den)
			var off := hit - (m.c as Vector3)
			var ux := Vector3.UP.cross(n).normalized()
			# how much of the beam falls on the glass: all of it in the middle, less off the edges
			var out := maxf(absf(off.dot(ux)) - m.w * 0.5, absf(off.y) - m.h * 0.5)
			k = clampf(1.0 - out / 0.35, 0.0, 1.0) * clampf(-den * 2.0, 0.0, 1.0)
			at = hit + n * 0.04
			dir = td - 2.0 * td.dot(n) * n
			_bounce.light_color = torch.light_color
			_bounce.spot_angle = torch.spot_angle
			_bounce.light_energy = torch.light_energy * 0.5 * k * (1.0 - 0.6 * float(m.fog))
	_bounce.visible = k > 0.02
	if _bounce.visible:
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
		_bounce.global_transform = Transform3D(Basis.looking_at(dir, up), at)
