shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// A red satin ribbon tied at one end, streaming along +z: a wave runs down it, and with less wind
// (blow) it hangs. No cloth is simulated: the whole motion is this.
uniform float blow = 1.0;
varying float shade;

void vertex() {
	float u = UV.x;
	float len = 0.42;
	float t = TIME * mix(3.0, 9.0, blow);
	float a = u * u * 0.055 * mix(0.5, 1.0, blow);
	float droop = mix(1.25, 0.12, blow);
	float side = VERTEX.y;
	float ang = droop * smoothstep(0.0, 0.5, u) + 0.0;
	VERTEX.z = u * len * cos(ang);
	VERTEX.y = side - u * len * sin(ang) + a * 0.5 * sin(u * 9.0 - t * 1.1);
	VERTEX.x = a * sin(u * 13.0 - t) + side * 0.8 * sin(u * 5.0 - t * 0.6);
	float dx = a * 13.0 * cos(u * 13.0 - t) / len;
	NORMAL = normalize(vec3(1.0, 0.25 * sin(u * 5.0 - t * 0.6), -dx));
	shade = u;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = vec3(0.78, 0.03, 0.04) * (0.85 + 0.15 * sin(UV.y * 90.0));
	ROUGHNESS = 0.38;
	SPECULAR = 0.5;
	BACKLIGHT = vec3(0.4, 0.02, 0.02);
}
