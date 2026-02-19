shader_type spatial;
render_mode vertex_lighting, diffuse_lambert;

#include "voronoi.gdshaderinc"

uniform sampler2DArray terrain_textures : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 splat_origin;
uniform vec2 splat_size;
uniform float dirt_scale = 0.5;
uniform float dark_tint = 0.55;
uniform float caustic_intensity = 0.25;
uniform float caustic_tile = 0.5;
uniform float caustic_time_scale = 0.8;

void fragment() {
	vec2 world_uv = UV;
	vec3 dirt = texture(terrain_textures, vec3(world_uv * dirt_scale, 2.0)).rgb;

	// Two voronoi layers scrolling in different directions at different scales
	float t = TIME * caustic_time_scale;
	float v1 = voronoi(world_uv * caustic_tile + vec2(t * 0.3, t * 0.2));
	float v2 = voronoi(world_uv * caustic_tile * 1.3 + vec2(-t * 0.2, t * 0.25));
	// Bright lines where both voronoi edges overlap
	float caustic = pow(min(v1, v2), 2.0);

	ALBEDO = (dirt * dark_tint + vec3(caustic * caustic_intensity)) * COLOR.rgb;
}
