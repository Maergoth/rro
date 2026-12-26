// A soft projected footprint per source and caster. The road and both
// headlight beams keep their existing colour and attenuation functions.
uniform int projected_count=0;
uniform vec4 projected_axis[8];
uniform vec4 projected_width[8];

float projected_shade(vec2 point, vec4 axis, vec4 shape) {
	vec2 offset=point-axis.xy;
	float t=clamp(dot(offset,axis.zw)/max(.001,dot(axis.zw,axis.zw)),0.,1.);
	vec2 gap=offset-t*axis.zw;
	float r=max(.001,shape.x*(1.+shape.w*t));
	return shape.y*(1.-smoothstep(.38*r*r,1.42*r*r,dot(gap,gap)))*(1.-smoothstep(.66,1.,t));
}
