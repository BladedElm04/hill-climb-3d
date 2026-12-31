shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float trail_width = 6.0;
uniform bool side_surface = false;
uniform float texture_tile_scale = 0.20;
uniform float normal_strength = 0.68;

uniform sampler2D dirt_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_roughness : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_roughness : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_position;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	total += value_noise(p) * 0.56;
	total += value_noise(p * 2.03 + 17.4) * 0.27;
	total += value_noise(p * 4.11 - 8.2) * 0.12;
	total += value_noise(p * 8.17 + 31.7) * 0.05;
	return total;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (side_surface) {
		// Exposed terrain sides use the same warm soil palette as the track.
		vec2 side_uv = world_position.xz * vec2(0.72, 1.35);
		float broad = fbm(side_uv * 0.42);
		float fine = value_noise(side_uv * 2.7);
		float strata = sin(world_position.y * 8.0 + broad * 3.2) * 0.035;
		float variation = (broad - 0.5) * 0.20 + (fine - 0.5) * 0.055 + strata;
		vec3 soil_dark = vec3(0.19, 0.105, 0.052);
		vec3 soil_mid = vec3(0.34, 0.19, 0.085);
		vec3 soil_light = vec3(0.46, 0.285, 0.13);
		ALBEDO = mix(soil_mid, soil_light, clamp(0.48 + variation * 2.2, 0.0, 1.0));
		ALBEDO = mix(soil_dark, ALBEDO, 0.82 + broad * 0.18);
		ROUGHNESS = 0.96;
	} else {
		// UVs are continuous world-space metres, so the procedural detail remains
		// stable across the independently generated terrain segments.
		vec2 p = UV;
		vec2 material_uv = p * texture_tile_scale;
		float broad = fbm(p * 0.24);
		float medium = fbm(p * 0.78 + 13.7);
		float fine = value_noise(p * 3.6 + 41.2);
		float micro = value_noise(p * 11.0 - 7.3);

		// Rich compacted earth: broad tonal patches first, restrained fine grain
		// second. This avoids the grey, uniformly speckled "asphalt" appearance.
		float dirt_variation = (broad - 0.5) * 0.34 + (medium - 0.5) * 0.15;
		dirt_variation += (fine - 0.5) * 0.055 + (micro - 0.5) * 0.018;
		vec3 dirt_base = vec3(0.39, 0.225, 0.105);
		vec3 dirt_light = vec3(0.56, 0.355, 0.18);
		vec3 dirt_dark = vec3(0.25, 0.135, 0.065);
		vec3 dirt_color = mix(dirt_base, dirt_light, clamp(0.40 + dirt_variation * 1.7, 0.0, 1.0));
		dirt_color = mix(dirt_dark, dirt_color, clamp(0.80 + dirt_variation, 0.0, 1.0));
		// Use the real 1024px albedo map for high-frequency surface detail,
		// while tinting it to preserve the established warm-earth palette.
		vec3 dirt_sample = texture(dirt_albedo, material_uv).rgb;
		dirt_color = mix(dirt_color, dirt_sample * vec3(0.90, 0.72, 0.55), 0.40);

		// Lush green ground with larger natural color variation, not a flat stripe.
		float grass_variation = (fbm(p * 0.34 + 72.1) - 0.5) * 0.24;
		grass_variation += (value_noise(p * 2.2 + 5.8) - 0.5) * 0.075;
		vec3 grass_base = vec3(0.105, 0.31, 0.075);
		vec3 grass_light = vec3(0.22, 0.46, 0.105);
		vec3 grass_dark = vec3(0.065, 0.205, 0.045);
		vec3 grass_color = mix(grass_base, grass_light, clamp(0.48 + grass_variation * 2.0, 0.0, 1.0));
		grass_color = mix(grass_dark, grass_color, clamp(0.78 + grass_variation, 0.0, 1.0));
		// The grass map contributes fine blade/color detail without washing out
		// the richer green tones used by the current art direction.
		vec3 grass_sample = texture(grass_albedo, material_uv).rgb;
		grass_color = mix(grass_color, grass_sample * vec3(0.76, 1.05, 0.70), 0.38);

		// Irregular trail shoulders blend dirt into grass instead of drawing a
		// perfectly straight, hard-edged road.
		float edge_noise = fbm(vec2(p.x * 0.32, p.y * 0.52 + 9.1));
		float edge_wobble = (edge_noise - 0.5) * 1.55
			+ sin(p.x * 0.11 + 0.8) * 0.22
			+ sin(p.x * 0.047 + 2.3) * 0.18;
		float half_trail = trail_width * 0.5 + edge_wobble;
		float lateral_distance = abs(p.y);
		float road_mask = 1.0 - smoothstep(half_trail - 0.18, half_trail + 0.48, lateral_distance);
		float shoulder = smoothstep(half_trail - 0.42, half_trail + 0.10, lateral_distance);
		shoulder *= 1.0 - smoothstep(half_trail + 0.30, half_trail + 1.35, lateral_distance);

		vec3 shoulder_soil = mix(dirt_color * 0.92, grass_color, 0.62);
		vec3 ground_color = mix(grass_color, dirt_color, road_mask);
		ground_color = mix(ground_color, shoulder_soil, shoulder * 0.52);

		// Subtle worn wheel paths add scale and gameplay character without deep ruts.
		float left_wear = exp(-pow((p.y - 0.72) / 0.24, 2.0));
		float right_wear = exp(-pow((p.y + 0.72) / 0.24, 2.0));
		float wheel_wear = (left_wear + right_wear) * road_mask;
		ground_color *= mix(vec3(1.0), vec3(0.78, 0.70, 0.57), wheel_wear * 0.12);

		// Blend the matching dirt/grass normal and roughness maps using the
		// exact same UVs and material mask as their albedo maps.
		float dirt_weight = clamp(road_mask + shoulder * 0.52, 0.0, 1.0);
		vec3 dirt_normal_sample = texture(dirt_normal, material_uv).rgb * 2.0 - 1.0;
		vec3 grass_normal_sample = texture(grass_normal, material_uv).rgb * 2.0 - 1.0;
		vec3 blended_normal = normalize(mix(grass_normal_sample, dirt_normal_sample, dirt_weight));
		NORMAL_MAP = blended_normal * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = normal_strength;

		float dirt_roughness_value = texture(dirt_roughness, material_uv).r;
		float grass_roughness_value = texture(grass_roughness, material_uv).r;
		ROUGHNESS = clamp(mix(grass_roughness_value, dirt_roughness_value, dirt_weight), 0.72, 1.0);

		ALBEDO = ground_color;
	}
}

// Explicit diffuse response keeps the sampled ground maps responsive to spotlights,
// including the vehicle headlights, on the Compatibility renderer.
void light() {
	float lambert = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lambert * ATTENUATION;
}
