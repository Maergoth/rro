// Tags 233–242 belong to the unoccupied houses near Relay. All lengths are
// in metres. Wall grain and foundation normals come from the street atlas.
float trim_line(float d,float half_width,float aa){
	return (1.-smoothstep(half_width-aa,half_width+aa,d))*min(1.,half_width/aa);
}

void residence_finish(int skin,vec3 p,vec3 local_point,float dist,inout vec3 pigment,inout vec3 n){
	float aa=clamp(.00056*dist,.001,.09);
	if(skin==237){
		// Keep rolled zinc seams even after their geometric relief retires.
		// Fade out as the pitch approaches the pixel footprint.
		float along=abs(local_point.x)>abs(local_point.z) ? local_point.z : local_point.x;
		float across=mod(along+.26,.52)-.26;
		float groove=trim_line(abs(across),.027,aa);
		float ridge=trim_line(abs(across-.042),.017,aa);
		float pan=fract(floor((along+.26)/.52)*.749);
		pigment*=(.971+.065*pan-.43*groove+.16*ridge);
		return;
	}
	if(abs(n.y)>.5)return;
	float horizontal=abs(n.z)>.5 ? p.x : p.z;
	if(skin==236){
		// Staggered sandstone footings. Catch light on the top lip of a
		// course. The warm recesses are independent of the time of day.
		vec2 span=vec2(.609,.222);
		vec2 pos=vec2(horizontal+.305*floor(p.y/span.y),p.y);
		vec2 edge=mod(pos+span*.5,span)-span*.5;
		float joint=trim_line(min(abs(edge.x),abs(edge.y)),.006,aa);
		float wash=fract(dot(floor(pos/span),vec2(.439,.27)));
		pigment*=.917+.149*wash-.36*joint+.105*trim_line(abs(edge.y+.014),.009,aa);
		pigment*=.68+.32*smoothstep(.0,.13,p.y);
		if(detail_level>1)n=normalize(n-vec3(0.,.38*sign(edge.y)*joint,0.));
	}else{
		// A small occlusion gradient sits beneath each projecting belt.
		float storey=mod(p.y,3.02);
		float band=1.-smoothstep(.0,.28,.04-storey+(storey>.04?3.02:0.));
		pigment*=1.-.13*band;
		if(skin==238){
			float board=mod(p.y+.0755,.151)-.0755;
			float overlap=trim_line(abs(board),.008,aa);
			float face=1.-smoothstep(.012,.078,aa);
			pigment*=1.+face*(.038*board/.0755-.166*overlap);
			if(detail_level>1)n=normalize(n+vec3(0.,(.047-.227*overlap)*face,0.));
		}
	}
}

// The pane looks into a shallow recess with drapes, a roller shade and a
// deeper warm wall. Only the window of an unoccupied scenery house uses
// this projection. Playable rooms retain their actual furnishings.
vec3 sash_glass(vec3 p,vec2 uv,vec3 n,vec3 eye,float daylight,bool occupied,vec3 sky,vec3 pigment){
	vec3 forward=abs(n.x)>.5 ? vec3(sign(n.x),0.,0.) : vec3(0.,0.,sign(n.z));
	vec3 axis=vec3(forward.z,0.,-forward.x);
	vec3 v=normalize(eye);
	float cosine=max(.047,dot(v,forward));
	vec2 slope=vec2(dot(v,axis),v.y)/cosine;
	float dist=length(eye);
	float aa=clamp(dist*.00062/cosine,.002,.12);
	float slot=floor(dot(p-axis*uv.x,vec3(.5,0.,.5))+.28)+floor(p.y/3.02)*3.;
	float seed=fract(slot*.618034);
	float dusk=(occupied?1.:0.)*(1.-smoothstep(.13,.8,daylight));
	vec2 fabric=uv-.191*slope;
	float fold=abs(fabric.x)+.078*fabric.y-.326-.216*seed;
	float curtain=smoothstep(-aa,.028+aa,fold);
	float shade=smoothstep(-aa,.019+aa,fabric.y-.679+.55*max(.0,1.-2.*seed));
	vec2 rear=abs(uv-.547*slope);
	float reveal=smoothstep(.49-aa,.67+aa,max(rear.x,rear.y-.13));
	vec3 lining=mix(vec3(.206,.166,.112),vec3(.427,.376,.302),seed);
	if(detail_level>0 && aa<.043){
		float gather=sin(54.*fabric.x+fabric.y*1.05);
		lining*=1.+gather*.242*(1.-smoothstep(.01,.043,aa));
	}
	vec3 back=mix(vec3(.145,.156,.187),vec3(.204,.173,.141),seed);
	vec3 room=mix(back+pigment*.147,lining,curtain);
	room=mix(room,vec3(.27,.251,.225),shade);
	room*=1.-.38*reveal;
	room=mix(room*(.14+.86*daylight),vec3(1.13,.756,.381)*(1.-.31*curtain-.34*shade-.21*reveal),dusk);
	vec3 ray=reflect(-v,n);
	vec3 exterior=sky;
	if(detail_level>0 && dist<61.){
		// The district field carries both the tint and height of the
		// neighboring buildings. Each sash shares the same field.
		vec3 street=pavement_environment(p+forward*.28,ray,sky,daylight,.11);
		exterior=mix(exterior,street,.74*(1.-smoothstep(42.,61.,dist)));
	}
	float fresnel=pow(1.-clamp(cosine,0.,1.),3.);
	float gloss=.286+.56*fresnel+.125*clamp(.5+ray.y,0.,1.);
	float recess=1.-smoothstep(.0,.096,min(.59-abs(uv.x),.725-abs(uv.y)));
	float sill=1.-smoothstep(.0,.156,abs(uv.y+.714));
	vec3 result=mix(room,exterior,gloss*(1.-.77*dusk));
	return result*(1.-.27*recess)+vec3(.081,.056,.031)*sill*daylight;
}
