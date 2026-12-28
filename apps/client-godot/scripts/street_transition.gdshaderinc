// Streaming brings in blocks at four 40 m cells. Even diagonally from
// the far corner of the player's cell, the nearest missing centre is
// over 136 m away. Leave a margin for the next streamed row to arrive.
float tree_distance_mix(vec2 position_m, vec2 camera_m) {
	vec2 center = floor(position_m * .025) * 40. + 20.;
	return smoothstep(78., 122., distance(center, camera_m));
}

// Interleaved gradient noise on pixel centres. The two opaque passes
// never compete for the same sample. No frame-dependent shimmer, alpha
// sorting or double exposure through gaps between the leaves.
float tree_sample(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(.06711056, .00583715))));
}
