shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert;

#include "voronoi.gdshaderinc"

uniform vec4 water_color : source_color = vec4(0.15, 0.35, 0.45, 0.7);
uniform float wave_speed = 0.8;
uniform float wave_scale = 0.5;
uniform float ripple_strength = 0.5;
uniform float ripple_brightness = 0.15;

void fragment() {
	vec2 world_uv = UV;
	float t = TIME * wave_speed;

	// Two scrolling voronoi patterns for normal perturbation
	float v1 = voronoi(world_uv * wave_scale + vec2(t * 0.3, t * 0.2));
	float v2 = voronoi(world_uv * wave_scale * 0.8 + vec2(-t * 0.2, t * 0.35));

	vec3 ripple_normal = normalize(vec3(
		(v1 - 0.5) * ripple_strength,
		1.0,
		(v2 - 0.5) * ripple_strength
	));

	// Bright lines where voronoi edges overlap, like light refracting on the surface
	float highlight = pow(min(v1, v2), 2.0);
	ALBEDO = water_color.rgb + vec3(highlight * ripple_brightness);
	ALPHA = water_color.a;
	NORMAL = ripple_normal;
}
