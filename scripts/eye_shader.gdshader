shader_type canvas_item;
// A human eye pressed to the other side of a door peephole, seen through its fisheye lens.
// Everything is drawn here: skin with pores and creases, lashes, the lid margins, a wet
// sclera with veins, a brown iris (fibres, crypts, collarette, limbal ring), the pupil with
// what it sees reflected in it, and the cornea's highlights. Units: the peephole's radius = 1.

uniform float k = 1.0;            // fade in
uniform vec2 gaze = vec2(0.0);    // where the iris sits in the opening
uniform float blink = 0.0;        // 0 open .. 1 shut
uniform float dilate = 0.0;       // 0 normal .. 1 wide
uniform float aspect = 1.777;
uniform float radius = 0.34;      // peephole radius as a fraction of the screen height... of min side
uniform sampler2D reflect_tex : filter_linear, source_color;
uniform float reflect_on = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

// the lids: upper and lower edge of the opening at x (inner corner at x < 0)
float lid_up(float x) {
	float t = clamp(1.0 - pow(abs((x - 0.03) / 0.93), 2.0), 0.0, 1.0);
	return 0.0 + 0.335 * pow(t, 0.7) + 0.05 * x - 0.02 * x * x;
}
float lid_lo(float x) {
	float t = clamp(1.0 - pow(abs((x - 0.03) / 0.93), 2.0), 0.0, 1.0);
	return -0.03 - 0.215 * pow(t, 0.85) + 0.03 * x;
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(aspect, 1.0) / (radius * 2.0) * 2.0;   // peephole circle -> radius 1
	float r = length(q);
	// fisheye: the middle bulges toward you
	vec2 p = q * (0.78 + 0.22 * r * r) * 1.05;
	p.y = -p.y;
	float t = TIME;

	// ---------------- skin ----------------
	float pores = fbm(p * 38.0);
	float fine = fbm(p * 9.0);
	vec3 skin = mix(vec3(0.50, 0.33, 0.25), vec3(0.62, 0.43, 0.33), fine);
	skin *= 0.86 + 0.2 * pores;
	skin = mix(skin, vec3(0.55, 0.28, 0.24), 0.18 * smoothstep(0.4, 0.0, abs(p.y + 0.15)));  // warmer round the eye
	// light from above, falling off away from the hole
	float light = 1.0 - 0.55 * smoothstep(0.2, 1.1, length(p - vec2(-0.1, 0.25)));
	// the lid crease, the bag under the eye, crow's feet at the outer corner
	float up = mix(lid_up(p.x), lid_lo(p.x) + 0.01, blink);
	float lo = lid_lo(p.x);
	float cy_ = up + 0.12 - 0.05 * p.x * p.x + 0.02 * (fine - 0.5);
	float crease = smoothstep(0.025, 0.0, abs(p.y - cy_));
	skin *= 1.0 - 0.45 * crease * smoothstep(0.98, 0.4, abs(p.x));
	// the lid itself is smoother and a little lighter; the fold above it casts onto it
	float lid = step(up, p.y) * step(p.y, cy_);
	skin = mix(skin, skin * vec3(1.05, 1.0, 0.98), lid * 0.5);
	skin *= 1.0 - 0.25 * lid * smoothstep(0.0, 0.1, p.y - up) * smoothstep(cy_ + 0.01, cy_ - 0.05, p.y);
	// fine wrinkles along the lower lid, the skin's own blotches
	skin *= 1.0 - 0.12 * smoothstep(0.7, 0.95, sin((p.y - lo) * 140.0 + fbm(p * 12.0) * 6.0)) * smoothstep(-0.25, -0.02, p.y - lo) * step(p.y, lo);
	skin = mix(skin, skin * vec3(0.85, 0.72, 0.68), smoothstep(0.55, 0.8, fbm(p * 5.0 + 3.0)) * 0.4);
	float bag = smoothstep(0.035, 0.0, abs(p.y - (lo - 0.16 + 0.1 * p.x * p.x)));
	skin *= 1.0 - 0.22 * bag * smoothstep(0.9, 0.3, abs(p.x));
	vec2 oc = p - vec2(0.98, 0.02);
	float ang = atan(oc.y, oc.x);
	float feet = smoothstep(0.85, 1.0, sin(ang * 22.0 + fbm(oc * 6.0) * 4.0)) * smoothstep(0.45, 0.1, length(oc)) * step(0.06, length(oc));
	skin *= 1.0 - 0.25 * feet;
	// soft shadow of the brow ridge over the upper lid
	skin *= 1.0 - 0.35 * smoothstep(0.2, 0.7, p.y);

	// ---------------- the opening ----------------
	float inside = smoothstep(-0.006, 0.006, up - p.y) * smoothstep(-0.006, 0.006, p.y - lo);
	vec3 col = skin * light;

	// lid margins: a pinker, wet rim just outside the opening
	float m_up = smoothstep(0.03, 0.0, p.y - up) * step(up, p.y);
	float m_lo = smoothstep(0.025, 0.0, lo - p.y) * step(p.y, lo);
	col = mix(col, vec3(0.62, 0.36, 0.32) * light, 0.6 * max(m_up, m_lo));

	// lashes: upper ones long, curling up and out; lower ones short and sparse
	float du = p.y - up;
	if (du > -0.004 && du < 0.2 && abs(p.x) < 0.97 && blink < 0.95) {
		float lash = 0.0;
		for (int layer = 0; layer < 3; layer++) {
			float fl = float(layer);
			// strands lean outward and curl up the further they go
			float curl = du * du * 5.0;
			float sx = (p.x - du * (0.25 + 0.55 * p.x) - curl * sign(p.x) * 0.6) * (34.0 + fl * 9.0) + fl * 0.37;
			float id = floor(sx);
			float h1 = hash(vec2(id, 3.0 + fl));
			float len = (0.05 + 0.11 * h1) * smoothstep(0.98, 0.35, abs(p.x)) * (0.75 + 0.4 * hash(vec2(floor(sx / 4.0), 5.0)));
			float wob = (hash(vec2(id, 7.0 + fl)) - 0.5) * 0.6;
			float w = abs(fract(sx) - 0.5 - wob * (1.0 - du * 4.0));
			float thick = mix(0.16, 0.04, clamp(du / max(len, 0.01), 0.0, 1.0));
			lash = max(lash, smoothstep(thick, thick * 0.3, w) * step(du, len) * step(0.25, h1));
		}
		col = mix(col, vec3(0.015, 0.011, 0.01), 0.95 * lash);
	}
	float dl = lo - p.y;
	if (dl > 0.0 && dl < 0.07 && abs(p.x) < 0.85) {
		float sx = (p.x + dl * 0.9 * p.x) * 30.0;
		float id = floor(sx);
		float w = abs(fract(sx) - 0.5 - (hash(vec2(id, 2.0)) - 0.5) * 0.5);
		float len = 0.02 + 0.035 * hash(vec2(id, 1.0));
		float lash = smoothstep(0.1, 0.03, w) * step(dl, len) * step(0.45, hash(vec2(id, 9.0)));
		col = mix(col, vec3(0.04, 0.03, 0.025), 0.6 * lash);
	}
	// brow hairs at the top of the view
	float bry = p.y - (0.78 - 0.1 * p.x * p.x);
	if (bry > 0.0 && bry < 0.22) {
		float sx = (p.x * 26.0 + bry * 30.0 * (0.4 + p.x));
		float h1 = hash(vec2(floor(sx), floor(bry * 20.0)));
		float hair = smoothstep(0.12, 0.02, abs(fract(sx) - 0.5)) * step(0.5, h1) * smoothstep(0.0, 0.05, bry);
		col = mix(col, vec3(0.03, 0.02, 0.015) * light, 0.7 * hair);
	}

	if (inside > 0.0) {
		// ---------------- the eyeball ----------------
		vec2 e = p - gaze;
		float ri = 0.335;                         // iris radius
		float d = length(e);
		// sclera: off-white, a little yellow and pink, shaded round the ball and under the lids
		vec3 scl = mix(vec3(0.86, 0.82, 0.76), vec3(0.78, 0.66, 0.6), smoothstep(0.35, 0.95, abs(p.x)));
		scl *= 1.0 - 0.5 * smoothstep(0.15, 0.95, length((p - gaze * 0.6) * vec2(1.0, 1.4)));
		scl *= 0.92 + 0.08 * fbm(p * 20.0);
		// veins: thin, branching, red, thicker toward the corners
		float vn = 1.0 - abs(fbm(e * 7.0 + vec2(3.0, 1.0)) * 2.0 - 1.0);
		float vn2 = 1.0 - abs(fbm(e * 15.0 + vec2(8.0, 2.0)) * 2.0 - 1.0);
		float veins = (pow(vn, 14.0) + 0.6 * pow(vn2, 18.0)) * smoothstep(ri * 1.05, 0.85, d);
		scl = mix(scl, vec3(0.62, 0.1, 0.08), clamp(veins, 0.0, 1.0) * 0.75);
		// the pink caruncle in the inner corner
		float car = smoothstep(0.13, 0.0, length((p - vec2(-0.86, -0.04)) * vec2(1.0, 1.4)));
		scl = mix(scl, vec3(0.7, 0.36, 0.34), car);
		col = scl;

		// ---------------- the iris ----------------
		float pr = ri * (0.3 + 0.14 * dilate) + 0.005 * sin(t * 1.3);
		float a = atan(e.y, e.x);
		float rn = (d - pr) / (ri - pr);          // 0 at the pupil edge, 1 at the limbus
		vec3 dark = vec3(0.12, 0.065, 0.03);
		vec3 mid = vec3(0.3, 0.17, 0.07);
		vec3 amber = vec3(0.5, 0.31, 0.12);
		vec2 ca = vec2(cos(a), sin(a));
		float fib = fbm(ca * 4.0 + vec2(d * 30.0, 0.0)) * 0.55 + fbm(ca * 11.0 + vec2(0.0, d * 9.0)) * 0.45;
		fib = mix(fib, fbm(ca * 22.0 + d * 3.0), 0.3);
		float streak = pow(fbm(ca * 38.0 + vec2(d * 4.0, 2.0)), 1.5);
		vec3 iris = mix(dark, mid, smoothstep(0.25, 0.75, fib));
		iris = mix(iris, amber, smoothstep(0.45, 0.8, streak) * 0.45 * smoothstep(1.0, 0.3, rn));
		iris *= 0.8 + 0.4 * streak;
		iris = mix(iris, amber, smoothstep(0.45, 0.0, rn) * 0.55 * fib);            // warmer round the pupil
		float collar = smoothstep(0.05, 0.0, abs(rn - 0.34 - 0.04 * fbm(ca * 3.0 + 5.0)));
		iris = mix(iris, amber * 0.9, collar * 0.22);
		float crypt = smoothstep(0.6, 0.72, fbm(ca * 3.0 + vec2(rn * 4.0, 11.0))) * step(0.35, rn) * step(rn, 0.85);
		iris *= 1.0 - 0.55 * crypt;
		iris *= mix(1.0, 0.25, smoothstep(0.78, 1.0, rn));                         // the dark limbal ring
		float in_iris = smoothstep(ri + 0.008, ri - 0.008, d);
		col = mix(col, iris, in_iris);
		// the pupil, and what it sees
		float in_pupil = smoothstep(pr + 0.006, pr - 0.006, d);
		vec3 pup = vec3(0.008);
		if (reflect_on > 0.5) {
			vec2 ruv = vec2(0.5) + vec2(e.x, -e.y) / (ri * 1.15) * 0.5;
			vec3 refl = texture(reflect_tex, ruv).rgb;
			pup += refl * 0.42 * smoothstep(pr, pr * 0.55, d);
		}
		col = mix(col, pup, in_pupil);

		// ---------------- wet surface ----------------
		// shadow of the upper lid and lashes on the ball
		col *= 1.0 - 0.65 * smoothstep(0.11, 0.0, up - p.y);
		col *= 1.0 - 0.25 * smoothstep(0.05, 0.0, p.y - lo);
		// the tear line along the lower lid
		float tear = smoothstep(0.012, 0.0, abs(p.y - lo - 0.012)) * smoothstep(0.85, 0.3, abs(p.x));
		col += vec3(0.5, 0.48, 0.46) * tear * 0.5;
		// cornea: a bright catchlight from the stairwell tube, and a broad soft gloss
		vec2 hl = e - vec2(-0.1, 0.12);
		float catch = smoothstep(0.045, 0.02, length(hl * vec2(1.0, 0.7)));
		float gloss = smoothstep(0.42, 0.0, length(e - vec2(-0.05, 0.08))) * 0.12;
		col += vec3(1.0, 0.98, 0.94) * (catch * 0.95 + gloss) * step(d, ri * 1.08);
		col *= light * 1.05;
		col = mix(skin * light, col, inside);
	}

	// the peephole: its black rim, a bit of chromatic fringe and blur toward the edge
	float rim = smoothstep(1.0, 0.94, r);
	col *= rim * (1.0 - 0.35 * smoothstep(0.6, 1.0, r));
	col += (hash(UV * 900.0 + t) - 0.5) * 0.025;
	COLOR = vec4(max(col, 0.0) * k, 1.0);
}
