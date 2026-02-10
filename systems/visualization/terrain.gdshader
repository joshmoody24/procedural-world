shader_type spatial;
render_mode unshaded;

// Territory color from vertex color
// UV.x = normalized distance from path (0 = center, 1 = edge, >1 = outside)

uniform sampler2D grass_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D path_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_textures = false;
uniform float texture_scale : hint_range(0.001, 0.2) = 0.05;

uniform vec3 path_color : source_color = vec3(0.6, 0.5, 0.4);
uniform float path_edge_sharpness : hint_range(0.0, 1.0) = 0.9;
uniform float noise_scale : hint_range(0.001, 0.1) = 0.02;
uniform float noise_strength : hint_range(0.0, 0.5) = 0.15;

varying vec3 world_position;

void vertex() {
	// Pass world position to fragment shader
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Simple hash function for noise
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f); // Smoothstep

	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Fractal noise (2 octaves for performance)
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
	// Get territory color from vertex color
	vec3 territory_color = COLOR.rgb;

	// Get path distance from UV.x (0 = path center, 1 = path edge)
	float path_dist = UV.x;

	// World XZ position for texture/noise sampling
	vec2 world_xz = world_position.xz;

	vec3 grass_color_final;
	vec3 path_color_final;

	if (use_textures) {
		// Sample real textures
		vec2 tex_uv = world_xz * texture_scale;
		grass_color_final = texture(grass_texture, tex_uv).rgb * territory_color;
		path_color_final = texture(path_texture, tex_uv).rgb * path_color;
	} else {
		// Generate procedural noise
		float territory_noise = fbm(world_xz * noise_scale);
		float path_noise = fbm(world_xz * noise_scale * 1.5 + vec2(100.0, 100.0));

		// Apply noise to colors
		grass_color_final = territory_color * (1.0 - noise_strength + territory_noise * noise_strength * 2.0);
		path_color_final = path_color * (1.0 - noise_strength + path_noise * noise_strength * 2.0);
	}

	// Blend between path and territory based on distance
	// path_dist < 1.0 means we're on the path
	float blend = smoothstep(path_edge_sharpness, 1.0, path_dist);

	ALBEDO = mix(path_color_final, grass_color_final, blend);
}
