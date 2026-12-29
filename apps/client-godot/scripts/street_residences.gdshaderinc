// Tags 233–242 belong to the unoccupied district houses. All lengths are
// in metres. Wall grain and foundation normals come from the street atlas.
float trim_line(float d,float half_width,float aa){
	return (1.-smoothstep(half_width-aa,half_width+aa,d))*min(1.,half_width/aa);
}

// Pressed steel, a dark letter opening with a rolled lip, a brass lock
// and an ivory card under glass. Filter all edges to the pixel footprint.
vec3 mail_face(vec2 uv){
	vec2 q=vec2(fract(uv.x)-.5,uv.y);
	float aa=clamp(max(fwidth(uv.x),fwidth(uv.y))*.59,.003,.5);
	float seam=trim_line(.5-abs(q.x),.029,aa);
	float flank=1.-smoothstep(.34-aa,.34+aa,abs(q.x));
	float opening=flank*trim_line(abs(q.y-.133),.057,aa);
	float lip=flank*trim_line(abs(q.y-.207),.018,aa);
	vec3 finish=vec3(1.-.84*seam-.87*opening+.42*lip);
	float lock=length(q-vec2(.274,-.207));
	float key=trim_line(lock,.079,aa);
	finish=mix(finish,vec3(1.26,.93,.49),key);
	finish*=1.-.79*trim_line(length((q-vec2(.274,-.207))*vec2(2.,1.)),.036,aa);
	float card=trim_line(abs(q.x+.121),.191,aa)*trim_line(abs(q.y+.198),.065,aa);
	return mix(finish,vec3(1.55,1.46,1.29),card);
}

// Four opaque exhibit panels behind glass. Interpret pigment in the same
// sRGB space as street paint. Sample only on the outward face of a case.
uniform sampler2D street_exhibits : filter_linear_mipmap_anisotropic, repeat_disable;
// Eight enamel signs, one strip each. Keep the border wider than the
// filtered footprint so type never bleeds from the adjacent panel.
uniform sampler2D street_blades : filter_linear_mipmap_anisotropic, repeat_disable;
vec3 blade_colour(int panel, vec2 uv, float daylight, vec3 reflection, float grazing){
	vec2 aa=min(vec2(.23),fwidth(uv)*1.3);
	vec2 pitch=vec2(.125,1.);
	vec2 paper=(vec2(float(panel),0.)+clamp(uv,aa,1.-aa))*pitch;
	vec3 pigment=textureGrad(street_blades,paper,pitch*dFdx(uv),pitch*dFdy(uv)).rgb;
	float lamp=1.-smoothstep(.08,.86,daylight);
	float falloff=1.-.26*pow(abs(uv.x*2.-1.),4.);
	vec3 enamel=pigment*mix(vec3(.9,.92,.96),vec3(1.29,1.16,1.02)*falloff,lamp);
	return mix(enamel,reflection,.032+(.06+.15*daylight)*grazing);
}
vec3 street_case(int panel,vec2 uv,vec3 view_dir,vec3 n,vec3 environment,float day,float grazing,vec3 casing){
	vec2 site=vec2(float(panel%2),float(panel/2));
	vec2 axis=vec2(view_dir.x*n.z-view_dir.z*n.x,-view_dir.y);
	vec2 paper=uv-axis*vec2(.043,.078)/max(.26,dot(view_dir,n));
	vec2 aa=clamp(fwidth(paper),vec2(.001),vec2(.15));
	vec2 edge=min(paper,1.-paper);
	vec2 inside=smoothstep(-aa,aa,edge);
	// Inset by the pixel footprint to stop neighbouring prints bleeding
	// into the edge at shallow angles and in vehicle mirrors.
	vec2 pad=min(vec2(.23),aa*1.35);
	vec2 coord=.5*(site+clamp(paper,pad,1.-pad));
	vec3 pigment=textureGrad(street_exhibits,coord,.5*dFdx(paper),.5*dFdy(paper)).rgb;
	float lamps=1.-smoothstep(.08,.76,day);
	float wash=1.-smoothstep(.0,1.,uv.y);
	vec3 light=mix(vec3(.97,1.,1.04),vec3(1.23,.957,.681),lamps);
	vec3 exhibit=pigment*light*(.77+.32*wash);
	exhibit*=.64+.36*smoothstep(.0,.075,min(edge.x,edge.y));
	vec3 body=mix(casing*(.31+.26*day),exhibit,inside.x*inside.y);
	return mix(body,environment,.10+.13*day+.55*grazing);
}

// Tags 207 and 208. The stair screen is pressed glass with a rolled
// highlight and a darker return. Fade the relief before adjacent rows
// or flutes occupy the same pixel. Preserve the uninterrupted upper glow.
vec3 stair_glass(vec2 p,bool cast_block,vec3 ray,vec3 n,vec3 sky,float daylight,float grazing,vec3 tint){
	vec2 aa=clamp(fwidth(p),vec2(.001),vec2(.34));
	float side=ray.x*n.z-ray.z*n.x;
	float slab=trim_line(abs(mod(p.y+.09,2.65)-1.325),.095,aa.y+.028);
	float edge=smoothstep(1.37,1.55,abs(p.x));
	vec3 body=mix(vec3(.055,.103,.151),tint,.27)*(.39+.82*daylight);
	float pool=1.-smoothstep(.04,2.6,abs(p.x-.91));
	body+=landing_wash(p.y,daylight)*(.56+.71*pool);
	body*=1.-.39*slab-.31*edge;
	vec3 pane=mix(body,sky,.165+.29*grazing);
	if(detail_level>0){
		// Twelve modules across align with either two or three bays.
		// Six high meet each half landing. Reeds use a finer mould.
		vec2 pitch=vec2(cast_block ? .255 : .085,cast_block ? 1.325/6. : 1.325);
		vec2 q=mod(p,pitch);
		vec2 rim=min(q,pitch-q);
		float relief=1.-smoothstep(.13,.56,max(aa.x/pitch.x,aa.y/pitch.y));
		float joint=trim_line(rim.y,.006,aa.y);
		float shine=trim_line(abs(q.x-pitch.x*(.22+.092*side)),pitch.x*.074,aa.x);
		if(cast_block){
			joint=max(joint,trim_line(rim.x,.006,aa.x));
			shine+=trim_line(abs(q.y-.029),.011,aa.y);
			float bevel=1.-smoothstep(.007,.041,min(rim.x,rim.y));
			pane*=1.-.28*relief*bevel;
		}else{
			float flute=abs(q.x-.053);
			pane*=1.-.23*relief*(1.-smoothstep(.0,.033,flute));
		}
		pane+=relief*shine*(.25*sky+.12*body);
		pane*=1.-.59*joint;
	}
	return pane;
}

// Tags 218–222 and 229–231 share the same facade at street and skyline distances.
// Shade reveals inside each bay. Keep the frame fixed to the wall while
// the blinds sit behind it and the city reflection moves with the lens.
vec3 city_glass(vec2 uv,vec2 aa,vec2 inset,vec3 v,vec3 n,vec3 ray,vec3 environment,
		float day,float grazing,float id,float occupied,vec3 frame){
	vec2 low=uv-inset;
	vec2 high=1.-inset-uv;
	float top=1.-smoothstep(.0,.155,high.y);
	float shade=.69+.31*smoothstep(.0,.09,min(low.x,high.x));
	float glow=(1.-smoothstep(.08,.8,day))*(.062+occupied*.92);
	// A lit room can also have its shades up. Keep the choice, fabric
	// and blind height fixed to the bay as the player turns the corner.
	float furnishing=fract(id*7.27+.31);
	float head=.21+.72*fract(id*4.91);
	vec2 slope=vec2(v.x*n.z-v.z*n.x,v.y)/max(.28,dot(v,n));
	vec2 back=uv-vec2(.18,.115)*slope;
	float back_y=back.y;
	float blind=step(.62,furnishing)*smoothstep(head-aa.y,head+aa.y,back_y);
	vec3 lining=mix(vec3(.046,.087,.107),vec3(.151,.193,.23),id);
	vec3 room=mix(lining,vec3(.533,.484,.387),blind)*(.53+.59*day);
	room+=glow*mix(vec3(1.,.66,.32),vec3(.68,.815,.87),id*id)*(1.-.35*blind);
	if(detail_level>0){
		// A shallow timber reveal, the ceiling return and a pair of drawn
		// curtains sit at different depths behind the reflective surface.
		// Fade interior details before a fold shrinks below one pixel.
		float nearby=1.-smoothstep(.023,.095,max(aa.x,aa.y));
		vec2 clear=.5-inset-abs(back-.5);
		float wall=1.-smoothstep(-aa.x,aa.x,clear.x);
		float ceiling=smoothstep(1.-inset.y-aa.y,1.-inset.y+aa.y,back_y);
		float shelf=1.-smoothstep(inset.y-aa.y,inset.y+aa.y,back_y);
		float end=max(max(wall,shelf),ceiling);
		vec3 trim=mix(vec3(.22,.17,.123),vec3(.40,.35,.29),ceiling)*(.22+.58*day+.82*glow);
		room=mix(room,trim,nearby*end);
		float pair=1.-step(.39,furnishing);
		float edge=abs(uv.x-.5-.074*slope.x)-(.157+.49*furnishing);
		float drape=pair*smoothstep(-aa.x,aa.x,edge);
		float fold=trim_line(abs(fract(edge*15.)-.5),.24,aa.x*15.);
		vec3 cloth=mix(vec3(.56,.376,.241),vec3(.39,.50,.516),step(.21,furnishing));
		cloth*=(.17+.61*day+.89*glow)*(.80+.20*fold);
		room=mix(room,cloth,nearby*drape*.91);
	}
	// Broad alternating planes break the reflected roofline. No extra
	// samples or reflection cameras. The night sky falls away behind lit rooms.
	float side=ray.x*n.z-ray.z*n.x;
	float opposite=fract(side*3.1+.27);
	float roof=.10+.24*step(.35,opposite)+.12*step(.71,opposite);
	float sky=smoothstep(roof-.046,roof+.046,ray.y);
	vec3 skyline=mix(vec3(.071,.139,.205),vec3(.56,.77,.925),sky);
	vec3 coat=mix(skyline*(.14+.86*day),environment,.46);
	vec3 pane=mix(room,coat,.26+.41*grazing+.19*day);
	pane*=shade*(1.-.43*top);
	if(detail_level>0){
		float close=1.-smoothstep(.023,.095,max(aa.x,aa.y));
		float slat=trim_line(abs(fract((back_y-head)*23.)-.5),.12,aa.y*23.);
		pane*=1.-close*blind*(.17*slat+.31*trim_line(abs(back_y-head),.011,aa.y));
		float transom=high.y-(1.-2.*inset.y)*.23;
		float gasket=max(trim_line(abs(transom),.011,aa.y),
			max(trim_line(min(low.x,high.x),.019,aa.x),trim_line(min(low.y,high.y),.016,aa.y)));
		float lip=max(trim_line(abs(low.y-.022),.006,aa.y),trim_line(abs(transom+.013),.005,aa.y));
		pane=mix(pane,frame*(.14+.24*day),gasket*close);
		pane+=lip*close*vec3(.24,.253,.24)*(.14+.86*day);
	}
	return pane;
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
