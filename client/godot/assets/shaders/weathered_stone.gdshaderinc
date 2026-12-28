float stone_hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float stone_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(stone_hash(i), stone_hash(i + vec2(1.0, 0.0)), f.x),
		mix(stone_hash(i + vec2(0.0, 1.0)), stone_hash(i + 1.0), f.x), f.y);
}

// Broad mineral clouds, chipped patches and grit cross the repeating tile UVs.
float stone_wear(vec2 p, float tile, float dirt, float cobble) {
	vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
	float chips = stone_noise(q * 3.8);
	float clouds = stone_noise(p * 0.28 + chips * 0.25);
	float veins = stone_noise(q * 1.15 + clouds * 1.7);
	return 0.52 + clouds * 0.48 + veins * 0.30 + chips * 0.18
		+ (tile - 0.74) * 0.36 + (dirt - 0.45) * 1.55 + (cobble - 0.63) * 0.61;
}
