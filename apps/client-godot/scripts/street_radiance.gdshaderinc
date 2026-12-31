// A world-space field follows the streamed ten-by-ten block ring. RGB holds
// premultiplied diffuse colour, A the projected height h/(h+5). The mip
// footprints widen with distance instead of depending on screen coverage.
uniform sampler2D bounce_field : filter_linear_mipmap, repeat_enable;
uniform int bounce_quality=0;
uniform bool district_sun=false;
uniform float sun_power=1.;
uniform float rain_amount=0.;
uniform float standing_water=0.;
uniform bool sun_maps=false;
uniform vec2 sun_reach=vec2(0.,1.);

// Broad, view-dependent reflections of the same streamed buildings that
// supply bounce. Once the reflected ray rises over a roof, show the sky.
// Only wet pavement takes these samples, at most three taps per pixel.
vec3 pavement_environment(vec3 p,vec3 ray,vec3 sky,float daylight,float rough){
	if(bounce_quality==0)return sky;
	vec3 result=sky;
	for(int i=0;i<3;i++){
		float step_m=19.*exp2(-float(i));
		vec3 probe=p+ray*step_m;
		vec4 field=textureLod(bounce_field,probe.xz/400.,rough*2.5+.5-.22*float(i));
		float height=5.*field.a/max(.008,1.-field.a);
		vec3 wall=min(vec3(1.),field.rgb/max(.025,field.a));
		float hit=smoothstep(.05,1.25+rough*step_m,height-probe.y);
		wall=mix(wall,vec3(dot(wall,vec3(.27,.57,.16))),.42);
		result=mix(result,wall*(.21+.57*daylight),hit);
	}
	return result;
}

// As the real shadow map fades in camera depth, use two probes along
// the ray through the same streamed canopies and roof heights. Performance
// uses the cheaper field throughout, without a per-light draw pass.
float street_shelter(vec3 p,vec3 n,vec3 solar,float distance_m,float depth) {
	float reach=sun_maps ? 138. : 84.;
	if(!district_sun || solar.y<=0. || distance_m>=reach || (sun_maps && depth<=sun_reach.x))return 1.;
	float blend=sun_maps ? smoothstep(sun_reach.x,sun_reach.y,depth) : 1.;
	vec2 probe=p.xz+.5*n.xz;
	vec2 slope=solar.xz/max(.42,solar.y);
	float a=textureLod(bounce_field,(probe+slope*1.5)/400.,.52).a;
	float b=textureLod(bounce_field,(probe+slope*3.9)/400.,.85).a;
	float near_mass=smoothstep(.0,1.,5.*a-(p.y+1.5)*(1.-a));
	float far_mass=smoothstep(-.12,.47,5.*b-(p.y+3.9)*(1.-b));
	return 1.-.86*max(near_mass,far_mass)*blend*(1.-smoothstep(reach-31.,reach,distance_m));
}

vec4 gather_street(vec3 p,vec3 n,vec2 axis,float dist,float lod,vec3 solar,float beam) {
	vec4 sample_field=textureLod(bounce_field,(p.xz+axis*dist)/400.,lod);
	float height=5.*sample_field.a/max(.008,1.-sample_field.a);
	float rise=max(0.,height-p.y-.12);
	// The hemisphere blocked by this reflector depends on the angle above
	// the horizon and how much the receiver faces the sampled direction.
	float horizon_fraction=rise*inversesqrt(rise*rise+dist*dist);
	float facing=max(0.,dot(n.xz,axis));
	float covered=horizon_fraction*(max(0.,n.y)*horizon_fraction+1.6*facing);
	vec3 pigment=min(vec3(1.),sample_field.rgb/max(.025,sample_field.a));
	float received=.32+.68*beam*max(0.,dot(-axis,solar.xz)+.33*solar.y);
	return vec4(pigment*received,1.)*covered;
}

vec3 street_ambient(vec3 p,vec3 n,float distance_m,vec3 solar,float daylight,float cover,float beam) {
	// Diffuse skylight, warm pavement bounce at low wall angles and contact
	// at the foundations survive under overcast skies and at night.
	vec3 fill=mix(vec3(.28,.335,.51),vec3(.49,.56,.685)+vec3(.24,.188,.079)*cover,daylight);
	fill*=.83+.17*n.y;
	float facade=1.-abs(n.y);
	// Low faces see the pavement. Sunlit pavement sends more light up
	// toward shaded soffits and the bottoms of projecting structures.
	float toward=clamp(.5+dot(n.xz,solar.xz),0.,1.);
	vec3 pavement=vec3(.202,.154,.109)+vec3(1.,.81,.59)*beam*(.062+.063*toward);
	fill+=pavement*(facade+2.20*max(0.,-n.y))*daylight/(1.+.16*max(0.,p.y));
	fill*=1.-.38*facade*(1.-smoothstep(.015,.76,p.y));
	float reach=1.-smoothstep(62.,104.,distance_m);
	if(bounce_quality==0 || reach<=0.)return fill;
	vec4 irradiance=vec4(0.);
	// Bias vertical faces away from their own roof. Ground probes also see
	// the near field directly overhead, including thick leafy canopies.
	vec3 probe=p+vec3(n.x,0.,n.z)*.51;
	for(int i=0;i<4;i++) {
		vec2 dir=i==0 ? vec2(1.,0.) : i==1 ? vec2(0.,1.) : i==2 ? vec2(-1.,0.) : vec2(0.,-1.);
		irradiance+=gather_street(probe,n,dir,1.12,1.28,solar,beam)*.25;
		if(bounce_quality>=2){
			vec2 diagonal=(dir+vec2(-dir.y,dir.x))*.707107;
			irradiance+=gather_street(probe,n,diagonal,4.35,2.94,solar,beam)*.18;
		}
		if(bounce_quality>=3)irradiance+=gather_street(probe,n,dir,9.2,3.9,solar,beam)*.135;
	}
	// Independent probes can cover the same patch of sky. Compress the
	// sum smoothly to preserve local gradients beneath a continuous roof.
	float shade=min(.44,.46*irradiance.a/(1.+.62*irradiance.a));
	return fill*(1.-shade*reach)+irradiance.rgb*reach*(.27*daylight+.043);
}
