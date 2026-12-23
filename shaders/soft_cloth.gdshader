shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Cloth that was used for years. UVs in metres; COLOR.rgb darkens the creases and COLOR.a is what is
// left of the pile: where it runs out the thread underneath shows. fuzz: the light caught by the
// fibres when a surface turns away, which is what makes it look soft.

uniform sampler2D cloth : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_map : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float per_metre = 2.0;
uniform float bump = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 worn : source_color = vec4(0.6, 0.55, 0.45, 1.0);
uniform float fuzz = 0.35;

varying flat float flipped;      // the flats on one side are the mirror image of the other

void vertex() {
	flipped = determinant(mat3(MODEL_MATRIX)) < 0.0 ? -1.0 : 1.0;
}

void fragment() {
	NORMAL *= flipped;
	vec2 uv = UV * per_metre;
	vec3 c = texture(cloth, uv).rgb * tint.rgb;
	float thread = texture(rough_map, uv * 1.7).g;
	float w = smoothstep(0.35, 0.85, (1.0 - COLOR.a) + (thread - 0.5) * 0.35);
	c = mix(c, worn.rgb * (0.7 + 0.5 * dot(c, vec3(0.4))), w * 0.75);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = c * COLOR.rgb * (1.0 + fuzz * edge);
	NORMAL_MAP = texture(bumps, uv).rgb;
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = mix(0.95, thread, fuzz > 0.0 ? 0.0 : 0.85);
	SPECULAR = fuzz > 0.0 ? 0.2 : 0.5;
}
