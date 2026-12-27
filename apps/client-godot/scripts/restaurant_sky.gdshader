shader_type sky;

uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 sun;
uniform float daylight;
uniform float cloud;
uniform float rain;
uniform vec3 crest : source_color;
uniform vec3 underside : source_color;
uniform sampler2D cloud_samples : filter_linear_mipmap, repeat_enable;
uniform vec2 drift;
uniform mat3 sky_axes=mat3(1.);

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .103, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise_at(vec2 p) {
	vec2 w = smoothstep(vec2(0.), vec2(1.),fract(p));
	return textureLod(cloud_samples,(floor(p)+w+.5)/128.,0.).r;
}

float mass(vec2 p) {
	// Offset and turn the second layer to break up the sampling lattice.
	return .71*noise_at(p)+.29*noise_at(mat2(vec2(1.92,1.44),vec2(-1.44,1.92))*p+19.);
}

#include "res://scripts/relay_clouds.gdshaderinc"

void sky() {
	float y = max(EYEDIR.y, 0.);
	vec3 color = mix(horizon,zenith,1.-pow(1.-min(y,1.),2.24));
	float toward_sun = max(0., dot(EYEDIR, sun));
	float visible=smoothstep(-.024,.013,sun.y)*(1.-smoothstep(.38,1.,cloud));
	float glow=pow(toward_sun,13.)*.24+pow(toward_sun,168.)*.43;
	color+=vec3(1.,.81,.59)*daylight*visible*(glow+2.25*smoothstep(.99946,.99967,toward_sun));
	// Project onto the sky, never the screen. Weather stays fixed on camera turns.
	vec3 direction=sky_axes*EYEDIR;
	vec2 uv = direction.xz / (.18 + y);
	if (daylight < .95 && y > .01) {
		vec2 stars = uv * 27.;
		float point = smoothstep(.973, 1., hash(floor(stars)));
		point *= 1. - smoothstep(0., .135, length(fract(stars) - .5));
		color += vec3(.68, .8, 1.) * point * (1. - daylight) * (1. - cloud);
	}
	vec3 clear_sky=color;
	if (cloud > .001 && y>0. && relay_sky<1.) {
		// The lower deck and slightly narrower rising plumes share a base.
		// A curved projection keeps them round near the distant skyline.
		vec2 deck=direction.xz*3.75/(.39+y);
		vec2 p=deck+drift;
		float low=mass(p);
		float high=mass(p+.115*deck)-.055;
		float body=max(low,high);
		float edge=mix(.81,.16,cloud);
		float detail=.125*noise_at(p*6.1)+.055*noise_at(p*14.5)+.024*noise_at(p*32.5);
		float billow=.796*body+detail;
		float cover=smoothstep(edge-.023,edge+.025,billow)*smoothstep(.0,.11,cloud)*smoothstep(.005,.12,y);
		// A probe toward the sun reveals the rim. Base and crown height
		// determine the cool underside even when the sun is directly overhead.
		vec3 light_dir=sky_axes*sun;
		vec2 light_path=light_dir.xz-deck*(max(.12,light_dir.y)/3.75);
		vec2 offset=.38*light_path/(1.+length(light_path));
		float thickness=mass(p+offset);
		float light=smoothstep(-.16,.14,body-thickness+.45*(high-low)+detail-.102);
		float rim=(1.-smoothstep(edge+.02,edge+.18,billow))*toward_sun;
		vec3 vapor=mix(underside,crest,clamp(.1+.92*light+.28*rim,0.,1.));
		vapor=mix(vapor,zenith*(.83+.36*billow),.86*rain);
		color=mix(color,vapor,cover);
	}
	if (relay_sky>0. && cloud>.001 && y>0.) {
		color=mix(color,relay_weather(clear_sky,direction,sky_axes*sun),relay_sky);
	}
	COLOR = color;
}
