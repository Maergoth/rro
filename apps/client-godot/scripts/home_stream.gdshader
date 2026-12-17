shader_type spatial;
render_mode specular_disabled;
varying float sparkle;
varying float opacity;

void vertex() {
	float phase = INSTANCE_CUSTOM.r;
	float shower = INSTANCE_CUSTOM.g;
	if (INSTANCE_CUSTOM.b > .5) {
		float age = fract(TIME * (1.4+shower*.45) + phase);
		VERTEX *= vec3(1.,.36,1.) * (.01 + age*.105);
		opacity = .76*(1.-age);
		sparkle = .89;
	} else {
		// The spacing between highlights grows as the water accelerates.
		float travel = sqrt(.52-VERTEX.y);
		float flow = travel * (1.6+shower*2.) - TIME*(2.6+phase*.4) + phase;
		sparkle = smoothstep(-.1,.93,sin(flow*6.28318));
		VERTEX.xz *= 1.+.09*sparkle;
		opacity = mix(.71, .32, shower)+.25*sparkle;
	}
}

void fragment() {
	ALBEDO = mix(vec3(.29,.69,.87),vec3(.88,.98,1.),sparkle);
	EMISSION = ALBEDO*.14;
	ALPHA = opacity;
}
