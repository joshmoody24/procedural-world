shader_type spatial;
render_mode vertex_lighting, diffuse_lambert;

uniform sampler2DArray terrain_textures : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 splat_origin;
uniform vec2 splat_size;
uniform float grass_fine_scale = 0.5;
uniform float grass_coarse_scale = 0.25;
uniform float grass_blend = 0.5;
uniform float dirt_scale = 0.5;

// Texture array layers: 0 = grass fine, 1 = grass coarse, 2 = dirt
vec3 sample_material(int id, vec2 world_uv) {
	if (id == 0) {
		vec3 fine = texture(terrain_textures, vec3(world_uv * grass_fine_scale, 0.0)).rgb;
		vec3 coarse = texture(terrain_textures, vec3(world_uv * grass_coarse_scale, 1.0)).rgb;
		return mix(fine, coarse, grass_blend);
	} else if (id == 1) {
		return texture(terrain_textures, vec3(world_uv * dirt_scale, 2.0)).rgb;
	}
	return vec3(1.0, 0.0, 1.0);
}

void fragment() {
	vec2 world_uv = UV;
	vec2 splat_uv = (world_uv - splat_origin) / splat_size;
	vec4 weights = texture(splat_map, splat_uv);

	// Find top 2 materials by weight
	// Channels: R=grass, G=dirt, B=unused, A=unused
	int first = 0;
	float first_w = weights.r;
	int second = 1;
	float second_w = weights.g;

	if (second_w > first_w) {
		int tmp_i = first; first = second; second = tmp_i;
		float tmp_f = first_w; first_w = second_w; second_w = tmp_f;
	}

	// With only 2 materials we can skip checking B and A channels.
	// When adding more materials, extend the comparison here.

	vec3 first_color = sample_material(first, world_uv);
	float total = first_w + second_w;
	if (total > 0.0 && second_w > 0.0) {
		vec3 second_color = sample_material(second, world_uv);
		float blend = second_w / total;
		ALBEDO = mix(first_color, second_color, blend) * COLOR.rgb;
	} else {
		ALBEDO = first_color * COLOR.rgb;
	}
}
