shader_type sky;

uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 sun;
uniform float daylight;
uniform float cloud;
uniform float rain;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .103, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise_at(vec2 p) {
	vec2 c = floor(p);
	vec2 w = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(c), hash(c + vec2(1., 0.)), w.x),
			mix(hash(c + vec2(0., 1.)), hash(c + 1.), w.x), w.y);
}

void sky() {
	float y = max(EYEDIR.y, 0.);
	vec3 color = mix(horizon, zenith, pow(y, .52));
	float toward_sun = max(0., dot(EYEDIR, sun));
	color += vec3(1., .76, .43) * daylight * (1. - cloud)
		* (.42 * pow(toward_sun, 12.) + smoothstep(.997, .998, toward_sun));
	// Project onto the sky, never the screen. Weather stays fixed on camera turns.
	vec2 uv = EYEDIR.xz / (.18 + y);
	if (daylight < .95 && y > .01) {
		vec2 stars = uv * 27.;
		float point = smoothstep(.973, 1., hash(floor(stars)));
		point *= 1. - smoothstep(0., .135, length(fract(stars) - .5));
		color += vec3(.68, .8, 1.) * point * (1. - daylight) * (1. - cloud);
	}
	if (cloud > .001) {
		vec2 p = uv * 2.2;
		float billow = .68 * noise_at(p) + .23 * noise_at(p * 2.8) + .09 * noise_at(p * 6.);
		float cover = smoothstep(.72, 1., billow + cloud * .64);
		vec3 vapor = mix(zenith, horizon, .3) * (1.22 - rain * .61 + billow * .27);
		color = mix(color, vapor, cover * smoothstep(0., .32, cloud));
	}
	COLOR = color;
}
