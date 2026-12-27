// Distances in metres. q uses the centre of the three pump islands.
// Local irradiance is separate from direct sun so cover occludes only
// the sky term. The room and forecourt use the same world coordinates.
float box_gap(vec2 point,vec2 half_size){
	return length(max(vec2(0.),abs(point)-half_size));
}

float lamp_distance(vec2 q){
	return length(vec2(abs(abs(abs(q.x)-3.7)-1.65),max(0.,abs(q.y)-2.8)));
}

// Keep pigments on the existing road boundaries. Joints in the tinted
// concrete and a scuffed gutter use the street grid as their origin.
void neighborhood_ground(inout vec3 base,vec2 p,vec2 curb_uv,vec2 local,int kind){
	float influence=smoothstep(0.,2.8,min(local.x,local.y));
	if(kind==0){
		vec3 lawn=vec3(.365,.508,.216);
		if(detail_level>0){
			vec2 uv=mat2(vec2(.029,.14),vec2(-.14,.029))*p;
			float growth=texture(outdoor_maps,vec3(uv,0.)).b;
			float patch=texture(outdoor_maps,vec3(.034*p,3.)).b;
			lawn+=vec3(.31,.189,.029)*(growth-.42)+vec3(.233,.266,.14)*(patch-.45);
		}
		base=mix(base,lawn,.77*influence*smoothstep(6.32,6.62,min(local.x,local.y)));
	} else if(kind==1){
		float variation=fract(dot(floor(.5*p),vec2(.57571,.8273)));
		base*=mix(vec3(1.),vec3(.924,.9,.939)*(.968+.064*variation),influence);
		float crease=abs(curb_uv.x-.18);
		float aa=clamp(fwidth(curb_uv.x)*.56,.001,.096);
		base*=1.-.36*(1.-smoothstep(.009-aa,.009+aa,crease))*min(1.,.009/aa)*influence;
	} else if(kind==2){
		float gutter=1.-smoothstep(.02,.41,-curb_uv.x);
		float aggregate=detail_level>0 ? texture(outdoor_maps,vec3(.083*p,2.)).b-.52 : 0.;
		base*=1.+influence*(.3*aggregate-.097*gutter);
	}
}

void station_light(vec2 q,float height,vec3 n,float daylight,inout vec3 sky,inout vec3 beam,out vec3 glow){
	glow=vec3(0.);
	vec2 canopy=vec2(q.x,q.y-.37);
	float apron=(1.-smoothstep(4.1,5.6,abs(canopy.y)))*(1.-smoothstep(9.4,11.,abs(q.x)));
	float below=1.-smoothstep(3.98,4.02,height);
	float lamp=lamp_distance(q);
	float falloff=1.-smoothstep(.02,.47+max(0.,3.94-height)*.75,lamp);
	float row=abs(q.y-12.69);
	float rack=abs(abs(q.x)-4.38);
	float counter=(1.-smoothstep(6.07,6.37,abs(q.x)))*(1.-smoothstep(4.85,5.4,abs(q.y-15.15)));
	counter*=1.-smoothstep(3.28,3.36,height);
	vec2 bay=vec2(min(abs(q.x),abs(abs(q.x)-7.4)),abs(q.y));
	float post=box_gap(vec2(bay.x,bay.y-2.37),vec2(.235,.251));
	float cab=box_gap(vec2(bay.x,bay.y-(abs(q.x)<3.7?.858:0.)),vec2(.344,.557));
	float aisle=box_gap(bay,vec2(.754,3.095));
	float bed=box_gap(vec2(abs(q.x)-11.92,q.y+.38),vec2(1.16,2.67));
	float edge=min(aisle,bed);
	float close=1.-smoothstep(.0,.29,min(post,cab));
	float ceiling=smoothstep(2.4,3.98,height);
	float lit=apron*below;
	sky*=1.-lit*(.11+.15*ceiling+.09*close);
	sky+=lit*vec3(1.,.785,.55)*(.38+.36*falloff)*(1.14-.62*daylight);
	// Reflected warm light falls back onto the seam grid above each lamp.
	float spot=length(vec2(abs(q.x)-8.55,mod(q.y+2.86+1.605,3.21)-1.605));
	float bloom=.38/(1.+lamp*lamp*13.)+.47/(1.+spot*spot*24.);
	float indirect=.064/(1.+lamp*lamp*2.1)+.057/(1.+spot*spot*3.6);
	glow=vec3(1.,.625,.33)*(bloom+indirect)*smoothstep(3.79,3.94,height)*lit*max(0.,-n.y);
	float contact=1.;
	if(height<.225 && n.y>.55){
		if(height>.12)edge=min(post,cab);
		contact=(.41+.59*smoothstep(.0,.13,edge))*(.78+.22*smoothstep(.01,.56,edge));
	}
	// Contact on the skirting, column sockets, canopy caps and planter.
	if(height>.21 && height<3.97 && abs(n.y)<.54){
		float seam=height-.208;
		if(post<.085)seam=min(seam,min(abs(height-1.29),abs(height-3.695)));
		if(cab<.12)seam=min(seam,min(abs(height-1.035),abs(height-1.87)));
		if(abs(q.x)>10.)seam=min(abs(height-.49),height);
		contact*=.75+.25*smoothstep(.0,.082,seam);
	}
	if(height>.018 && height<.62)contact*=1.-.35*(1.-smoothstep(.0,.15,bed))*(1.-smoothstep(.018,.17,height));
	if(height>.48 && height<.52 && bed<.02 && n.y>.3){
		// Recesses in the planter meet the plinth, soil and the tree flare.
		vec2 in_bed=vec2(abs(q.x)-11.92,q.y+.38);
		float plinth=box_gap(in_bed+vec2(0.,2.075),vec2(.24,.23));
		float trunk=length(in_bed-vec2(-.45,1.65))-.22;
		float border=min(1.08-abs(in_bed.x),2.59-abs(in_bed.y));
		contact*=.45+.55*smoothstep(.0,.19,min(min(trunk,plinth),border));
	}
	if(height>3.91 && height<3.99 && n.y<-.4){
		float cap=box_gap(vec2(bay.x,bay.y-2.37),vec2(.36,.349));
		contact*=.51+.49*smoothstep(.0,.29,cap);
		glow*=contact;
	}
	// Recessed number plates and the collar join the painted posts.
	if(height>1.33 && height<3.69 && post<.08){
		float along=abs(bay.y-2.37);
		float plate=box_gap(vec2(min(along,bay.x),height-2.983),vec2(.156,.195));
		float reveal=min(plate,min(height-1.33,3.69-height));
		contact*=.65+.35*smoothstep(.0,.063,reveal);
	}
	float sign_light=1.-smoothstep(.09,1.95,length(vec2(abs(q.x)-11.92,q.y+2.455)));
	sky+=vec3(.71,.565,.374)*sign_light*(1.-daylight)*(.48+.52*smoothstep(.0,2.3,height));
	if(counter>.0){
		float run=abs(abs(q.x)-2.64);
		float strip=1.-smoothstep(.06,2.44,run);
		// Warm pendants light the customer side, with a softer return
		// from the wood. Fall off toward the edge of each pool of light.
		vec2 pendant=vec2(abs(q.x)-1.03,q.y-13.14);
		float pool=1./(1.+dot(pendant,pendant)*1.26);
		float lit_face=.565+.295*strip+.145*n.y+.092*n.x*sign(-q.x);
		float task=1.-smoothstep(.22,2.35,length(vec2(rack,row)));
		vec3 indoor=vec3(1.1,.923,.745)*(lit_face+.29*task)+vec3(.6,.44,.316)*pool;
		if(height>3.18 && n.y<-.5){
			indoor+=vec3(.46,.315,.224)*pool;
			glow+=vec3(.39,.234,.108)/(1.+run*run*9.)*smoothstep(12.,12.78,q.y)*(1.-smoothstep(18.,18.62,q.y));
		}
		if(height>1.11 && height<1.141 && n.y>.72){
			float till=box_gap(q-vec2(-1.16,13.977),vec2(.313,.208));
			float tray=box_gap(q-vec2(1.468,14.),vec2(.69,.261));
			float gap=min(till,tray);
			indoor*=.39+.27*smoothstep(0.,.052,gap)+.27*smoothstep(0.,.24,gap);
		}
		if(abs(q.x)<2.63 && abs(q.y-14.)<.49 && height<1.05){
			indoor*=(.38+.43*smoothstep(.0,.18,1.06-height))*(.64+.36*smoothstep(.05,.49,height));
		}
		if(q.y>19.46 && abs(q.x)<2.58){
			float above=mod(height-1.017,.391);
			float lit_row=smoothstep(.99,1.04,height)*(1.-smoothstep(2.56,2.62,height));
			float spill=1.-smoothstep(.0,.255,abs(above-.288));
			float reveal=smoothstep(.0,.102,min(above,.391-above));
			indoor*=mix(1.,(.6+.45*reveal)*(1.-.47*smoothstep(19.46,19.91,q.y)),lit_row);
			indoor+=vec3(.49,.34,.186)*spill*lit_row+vec3(.38,.27,.17)*smoothstep(2.63,2.84,height);
		}
		if(rack<1.52 && (row<.49 || abs(q.y-18.9)<.49) && height<2.21){
			float shelf=mod(height-.326,.475);
			indoor*=.73+.27*smoothstep(.02,.22,shelf);
		}
		if(height<.18){
			float gap=min(box_gap(vec2(q.x,q.y-14.),vec2(2.63,.45)),box_gap(vec2(rack,row),vec2(1.4,.46)));
			indoor*=.51+.49*smoothstep(0.,.47,gap);
		}
		indoor*=.58+.42*smoothstep(.0,.49,min(6.207-abs(q.x),19.945-q.y));
		sky=mix(sky,indoor,counter);
		beam*=1.-.95*counter;
	}
	sky*=contact;
	beam*=.58+.42*contact;
}

// Box project the real soffit, strip lights and apron onto coated
// surfaces. The reflected strip widens with roughness and ray travel.
vec3 station_reflection(vec2 q,float height,vec3 ray,float rough,float daylight,vec3 outside){
	float top=step(.001,ray.y);
	float travel=mix(height,3.955-height,top)/max(.001,abs(ray.y));
	vec2 hit=q+ray.xz*travel;
	float blur=.02+rough*(.19+abs(travel)*.28);
	float roof=1.-smoothstep(0.,blur+.15,box_gap(hit-vec2(0.,.37),vec2(9.81,4.56)));
	float line=lamp_distance(hit);
	vec3 band=vec3(1.,.765,.4)*(1.-smoothstep(.07,.08+blur,line))*1.35/(.3+blur*1.5);
	vec3 inside=vec3(.066,.116,.174)*(.57+.43*daylight)+band;
	float mask=top*roof*step(.001,travel)*smoothstep(.0,.04,ray.y);
	vec3 env=mix(outside,inside,mask);
	if(ray.y<-.03){
		float pad=1.-smoothstep(.0,blur+.13,box_gap(vec2(min(abs(hit.x),abs(abs(hit.x)-7.4)),hit.y),vec2(.76,3.1)));
		env=mix(env,vec3(.55,.48,.386)*(.44+.56*daylight),.55*pad);
	}
	return env;
}
uniform sampler2D sign_relief : filter_linear_mipmap,repeat_disable;
// Material-local control so a lighting study can isolate contact from sun.
uniform float letter_contact : hint_range(0.,1.) = 1.;

// RG is the double-sided pylon. BA is the canopy fascia. Project the
// actual letter depth along the regional sun: small type is well below
// one texel of the distant cascade. The contact term is independent.
void letter_shade(vec2 q,float y,vec3 solar,inout vec3 lit,inout vec3 direct){
	bool fascia=abs(q.y+4.20)<.002 && abs(y-4.61)<.29;
	if(!fascia && abs(abs(q.y+2.455)-.185)>.002)return;
	float side=fascia ? -1. : sign(q.y+2.455);
	vec2 span=fascia ? vec2(3.12,.58) : vec2(2.303,1.756);
	vec2 panel=vec2((q.x-sign(q.x)*(fascia?6.79:11.92))*side,y-(fascia?4.61:3.515));
	// Shade the full length of the rolled lip, even beyond the wordmark.
	vec2 edge=.5*span-abs(panel);
	float bezel=fascia?edge.y:min(edge.x,edge.y);
	lit*=.67+.33*smoothstep(.0,fascia?.075:.045,bezel);
	vec2 uv=panel/span+.5;
	if(max(abs(uv.x-.5),abs(uv.y-.5))>=.5)return;
	vec4 relief=texture(sign_relief,uv);
	float contact=fascia?relief.a:relief.g;
	lit*=1.-min(.74,contact*1.17)*letter_contact;
	float facing=side*solar.z;
	if(facing<=.01 || solar.y<.0)return;
	vec2 step_uv=vec2(solar.x*side,solar.y)*(.034/max(.14,facing))/span;
	float shade=0.;
	for(int i=1;i<=5;i++){
		vec4 probe=texture(sign_relief,uv+step_uv*(float(i)*.2));
		shade=max(shade,fascia?probe.b:probe.r);
	}
	direct*=1.-shade*smoothstep(.0,.18,facing);
}
