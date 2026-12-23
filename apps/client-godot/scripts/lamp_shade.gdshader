shader_type spatial;
render_mode blend_mix, depth_draw_never;

// Only the woven shell or frosted glass uses the transparent pass. The
// ferrules, ribs and sockets behind it remain in the opaque depth buffer.
uniform float power : hint_range(0.,1.) = 0.;
uniform vec4 tint : source_color = vec4(1.);
uniform vec3 bulb;
uniform vec3 extent;
uniform bool fabric = false;
uniform int quality = 0;
uniform sampler2D woven : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 point;
varying vec3 axis;

void vertex() {
	point = VERTEX;
	axis = NORMAL;
}

void fragment() {
	vec3 pigment = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(pigment / 12.92, pow((pigment + .055) / 1.055, vec3(2.4)), step(vec3(.04045),pigment));
	}
	float weave = 0.;
	if (fabric && quality > 0) {
		vec3 u = abs(axis.x) > abs(axis.z) ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
		vec3 thread = texture(woven,vec2(dot(u,point),-point.y)*3.78).rgb;
		float fade = 1.-smoothstep(1.8,5.,length(VERTEX));
		weave = (thread.b-.55)*fade;
		if (quality >= 2) {
			vec2 slope = (thread.rg-vec2(128./255.))*2.;
			vec3 bump = mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*(u*slope.x-vec3(0.,slope.y,0.));
			NORMAL = normalize(NORMAL+(bump-NORMAL*dot(bump,NORMAL))*.38*fade);
		}
	}
	float facing = clamp(dot(NORMAL,VIEW),0.,1.);
	float rim = (1.-facing)*(1.-facing);
	vec3 offset = (point-bulb)/max(extent,vec3(.015));
	float spread = fabric ? .92-.56*smoothstep(.08,1.28,abs(offset.y))-.12*rim : .56+.42*facing;
	ALBEDO = pigment*(1.+.46*weave);
	ROUGHNESS = fabric ? .92 : .47;
	SPECULAR = fabric ? .08 : .35;
	BACKLIGHT = pigment*(fabric ? .38 : .6);
	EMISSION = mix(pigment,vec3(1.),fabric ? .21 : .32)*tint.rgb*power*spread*(1.-.28*weave);
	ALPHA = clamp((fabric ? .82 : .71)+.18*rim+.14*weave,.58,.96);
	// Dining pendants batch their amber reflector behind the globe. Keep
	// the backing opaque and retain the warm, dimmable bounce under the rim.
	if (UV.y > 1.5) {
		ALPHA = 1.;
		EMISSION = pigment*power*.88;
	}
}
