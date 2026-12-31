shader_type sky;

// Two broken cloud decks above the valley. World rays keep the weather fixed when
// the camera turns. The cubemap supplies the very same light to glass and steel.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec3 solar = vec3(0.3, 0.4, -0.86);
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float ember : hint_range(0.0, 1.0) = 0.0;

float density(vec2 uv) {
	float rough = texture(weather, uv * 3.71).r;
	return smoothstep(0.385, 0.66, texture(weather, uv).r * 0.78 + rough * 0.22);
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(0.0, d.y);
	float sun = max(0.0, dot(d, solar));
	float moon = max(0.0, dot(d, -solar));
	float hot = ember * (0.34 + 0.66 * sun);
	vec3 horizon = mix(vec3(0.19, 0.26, 0.405), vec3(0.75, 0.81, 0.88), daylight);
	horizon = mix(horizon, vec3(1.68, 0.80, 0.34), hot);
	vec3 high = mix(vec3(0.012, 0.032, 0.098), vec3(0.065, 0.205, 0.37), daylight);
	vec3 base = mix(horizon, high, pow(up, 0.44));
	if (d.y > 0.0) {
		vec2 p = d.xz / (up + 0.095);
		vec2 uv = p * vec2(0.19, 0.25) + vec2(0.37, 0.91);
		float sheet = density(uv);
		float edge = max(0.0, sheet - density(uv + solar.xz * 0.021 + vec2(0.0, 0.012)));
		float veil = smoothstep(0.38, 0.76, texture(weather, p * vec2(0.17, 0.53)).r);
		vec3 fire = mix(vec3(1.0, 0.92, 0.77), vec3(1.0, 0.45, 0.15), ember);
		base += daylight * fire * (0.24 * veil + 1.8 * pow(sun, 24.0));
		base += vec3(0.33, 0.58, 1.0) * (1.0 - daylight) * pow(moon, 95.0);
		float stars = texture(weather, d.xz / (up + 1.0) * 13.0).r;
		base += vec3(1.8, 2.1, 2.6) * smoothstep(0.906, 0.98, stars) * up * (1.0 - daylight);
		vec3 cloud = mix(vec3(0.06, 0.105, 0.20), vec3(0.34, 0.415, 0.50), daylight);
		cloud *= (1.5 - 0.75 * sheet);
		cloud += fire * daylight * (edge * 1.55 + pow(sun, 8.0) * 0.61 + 0.22 * hot);
		base = mix(base, cloud, sheet * smoothstep(0.04, 0.33, up) * 0.91);
		float opening = 1.0 - sheet * 0.86;
		base += (1.0 - daylight) * vec3(9.5, 11.0, 13.0) * smoothstep(0.99979, 0.99984, moon) * opening;
		base += daylight * fire * (pow(sun, 640.0) * 4.0 + smoothstep(0.99990, 0.99994, sun) * 14.0) * opening;
	} else {
		base = mix(horizon, vec3(0.105, 0.098, 0.092), smoothstep(0.0, 0.27, -d.y));
	}
	COLOR = base;
}
