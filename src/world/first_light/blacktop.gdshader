shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
varying vec2 street;

void vertex() {
	street = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = street * 0.265;
	float lane = abs(street.x);
	vec3 aggregate = texture(stone, uv).rgb;
	float patch = texture(weather, street * vec2(0.093, 0.041)).r;
	float fleck = texture(weather, street * 0.86).r;
	float rut = 1.0 - smoothstep(0.09, 0.49, abs(abs(lane - 1.88) - 0.74));
	float gutter = smoothstep(3.24, 3.95, lane);
	float water = smoothstep(0.665, 0.741, patch + fleck * 0.095 + gutter * 0.118 + rut * 0.03);
	float line = (1.0 - smoothstep(0.04, 0.053, abs(lane - 3.50))) * smoothstep(0.24, 0.58, fleck);
	vec3 worn = aggregate * vec3(0.335, 0.373, 0.40) * (0.82 + patch * 0.59 - rut * 0.16);
	worn += vec3(0.027, 0.021, 0.013) * gutter;
	ALBEDO = mix(worn, vec3(0.43, 0.36, 0.24), line * 0.78) * (1.0 - water * 0.43);
	ROUGHNESS = mix(0.81 - 0.16 * rut - 0.15 * patch, 0.125, water);
	SPECULAR = mix(0.33, 0.56, water);
	NORMAL_MAP = texture(grain, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.84, 0.035, water);
}
