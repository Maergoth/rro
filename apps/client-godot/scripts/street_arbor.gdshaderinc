// The grain follows each sloping limb around the trunk rather than
// projecting horizontally through the forks. UV.y spans the whole limb.
void arbor_bark(vec2 coord, float dist, inout vec3 base, inout vec3 n) {
	if(detail_level==0 || dist>=27.)return;
	float fade=1.-smoothstep(11.,27.,dist);
	float angle=coord.x*6.2831853;
	vec2 path=vec2(coord.x*2.+.027*sin(angle*3.+coord.y*5.),coord.y*1.68);
	vec3 sample_wood=has_normals ? texture(normal_pages,vec3(path,5.)).rgb : texture(wood_map,path).rgb;
	float furrow=sample_wood.b-.53;
	float t=sin(angle*14.+path.x*6.2831853+coord.y*6.31+5.*furrow);
	float crease=1.-smoothstep(-1.,-.564,t);
	base*=1.+fade*(.83*furrow-.213*crease+.103);
	if(detail_level>1 && dist<14.){
		vec3 tangent=normalize(vec3(-n.z,.0001,n.x));
		float slope=sample_wood.r-.5;
		n=normalize(n+tangent*(.063*t+.572*slope)*(1.-smoothstep(7.,14.,dist)));
	}
}

// Low-frequency changes model the shadows between shoots. The blades
// carry their own bend across the midrib. Keep the transmitted component
// in direct light so that cast shadows and clouds attenuate it too.
// Each face samples its broadest plane. A fixed diagonal projection
// stretches the leaf colour into long streaks on the sides of a bush.
vec2 leaf_plane(vec3 p, vec3 n) {
	vec3 axis=abs(n);
	if(axis.y>=max(axis.x,axis.z))return p.xz;
	return axis.x>axis.z ? p.zy : p.xy;
}

void arbor_light(vec2 coord, vec3 p, vec3 n, vec3 solar, float beam,
		float dist, vec3 pigment, inout vec3 sky, inout vec3 direct) {
	float blade=step(0.,coord.x);
	float face=dot(n,solar);
	float shade=clamp(.5+.52*n.y,0.,1.);
	sky*=mix(vec3(.79,.948,1.51),vec3(1.,1.,1.03),shade);
	// Yellow-green light passes through an exposed blade. The scroll of
	// an opposing blade catches a narrower band of direct sun. Both terms
	// use the street shadow map, including the shade of the next shoot.
	float thin=blade*smoothstep(.018,.44,pigment.g);
	float gold=.089+.129*max(0.,face)+.41*max(0.,-face);
	vec3 transmitted=vec3(mix(pigment.r,pigment.g,.58),pigment.g*.704,pigment.b*.25);
	direct+=transmitted*(beam*gold*thin);
	if(detail_level>0 && dist<61.){
		vec2 quarter=leaf_plane(p,n)*vec2(.821,1.242);
		// Filter out the scanned swatch's individual blades of grass.
		// Keep a broad shadow at the scale of a leaf or a shoot.
		float patch=texture(outdoor_maps,vec3(quarter*.243,0.),2.22).b;
		float shoot=smoothstep(.31,.534,patch)-.46;
		float dapple=shoot*(1.-smoothstep(33.,61.,dist));
		sky*=1.+dapple*.173;
		direct*=1.+dapple*.321;
		if(detail_level>1 && dist<12. && coord.y>=2. && blade>.5){
			float across=abs(coord.x-.5);
			float fade=1.-smoothstep(4.,12.,dist);
			float rib=1.-smoothstep(.006,.047,across);
			float side=abs(fract((coord.y-across*.35)*5.35)-.5);
			float vein=(1.-smoothstep(.01,.118,side))*(1.-2.*across);
			sky*=1.+(.136*rib+.073*vein)*fade;
		}
	}
}
