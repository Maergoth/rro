// A low-cost reflection lobe for glossy cylinders. Two narrow panes and
// the diffuse ceiling strip fill in between point-light highlights. Sample
// the reflected ray in world space so the highlights travel with the eye.
// Use this as a tint in the lit surface, never as a luminous edge.
vec3 glass_reflection(vec3 ray,float blur) {
	float pane=abs(ray.x+.68+.09*ray.y);
	float broad=1.-smoothstep(.06,.37+blur,abs(ray.x-.79));
	float windows=(1.-smoothstep(.023,.12+blur,pane))*smoothstep(-.1,.48,ray.z);
	float ceiling=1.-smoothstep(.015,.125+blur,abs(ray.y-.84));
	return vec3(.72,.91,1.)*(windows*.43+broad*.125)*(1.-smoothstep(.68,.92,abs(ray.y)))+
		vec3(1.,.86,.60)*(ceiling*.24);
}
