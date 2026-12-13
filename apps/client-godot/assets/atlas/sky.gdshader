shader_type canvas_item;
render_mode unshaded;

float grain(vec2 p) {
	return fract(52.982 * fract(dot(p, vec2(0.06711056,0.00583715))));
}
void fragment() {
	vec2 pos = (UV-vec2(0.275,0.49))*vec2(1.77778,1.0);
	float r = length(pos);
	vec3 sky = mix(vec3(0.024,0.057,0.105),vec3(0.042,0.158,0.215),1.0-smoothstep(0.25,0.63,r));
	sky += vec3(0.02,0.11,0.13) * exp(-pow(abs(r-0.331)/0.111,2.0));
	sky += vec3(0.015,0.025,0.046) * (1.0-UV.y);
	sky += (grain(FRAGCOORD.xy)-0.5)*0.021;
	COLOR=vec4(sky,1.0);
}
