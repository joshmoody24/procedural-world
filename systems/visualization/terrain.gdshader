shader_type spatial;
render_mode unshaded;

// Path distance texture: R = distance to nearest path (0-1), G = path width (unused for now)
uniform sampler2D path_texture : filter_linear;
uniform vec2 bounds_min;
uniform vec2 bounds_max;

// Terrain textures (optional)
uniform sampler2D grass_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_textures = false;
uniform float texture_scale : hint_range(0.001, 0.2) = 0.05;

// Path appearance
uniform vec3 path_color : source_color = vec3(0.6, 0.5, 0.4);
uniform float path_blend_start : hint_range(0.0, 1.0) = 0.1;  // Start blending at this distance
uniform float path_blend_end : hint_range(0.0, 1.0) = 0.3;    // Fully grass at this distance

// Noise for variation
uniform float noise_scale : hint_range(0.001, 0.1) = 0.02;
uniform float noise_strength : hint_range(0.0, 0.5) = 0.15;

// Simple hash function for noise
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 2; i++) {
		value += amplitude * noise(p);
		p *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

void fragment() {
	// UV contains world XZ position
	vec2 world_xz = UV;

	// Sample path texture using normalized world position
	vec2 path_uv = (world_xz - bounds_min) / (bounds_max - bounds_min);
	float path_dist = texture(path_texture, path_uv).r;

	// Territory color from vertex color
	vec3 territory_color = COLOR.rgb;

	vec3 grass_color_final;
	vec3 path_color_final;

	if (use_textures) {
		vec2 tex_uv = world_xz * texture_scale;
		grass_color_final = texture(grass_texture, tex_uv).rgb * territory_color;
		path_color_final = texture(dirt_texture, tex_uv).rgb * path_color;
	} else {
		float territory_noise = fbm(world_xz * noise_scale);
		float path_noise = fbm(world_xz * noise_scale * 1.5 + vec2(100.0, 100.0));

		grass_color_final = territory_color * (1.0 - noise_strength + territory_noise * noise_strength * 2.0);
		path_color_final = path_color * (1.0 - noise_strength + path_noise * noise_strength * 2.0);
	}

	// Blend based on path distance
	float blend = smoothstep(path_blend_start, path_blend_end, path_dist);
	ALBEDO = mix(path_color_final, grass_color_final, blend);
}
