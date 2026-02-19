vec2 cell_hash(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float voronoi(vec2 uv) {
	vec2 cell = floor(uv);
	vec2 frac_uv = fract(uv);
	float min_dist = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 neighbor = vec2(float(x), float(y));
			vec2 point = cell_hash(cell + neighbor);
			vec2 diff = neighbor + point - frac_uv;
			min_dist = min(min_dist, length(diff));
		}
	}
	return min_dist;
}
