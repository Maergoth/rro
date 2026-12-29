shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://scripts/street_transition.gdshaderinc"
uniform vec3 sun;
uniform vec3 horizon : source_color;
uniform float day;
uniform float sun_power=1.;
uniform float cloud;
uniform float visibility_km;
uniform float roof_range;
uniform mat4 to_street = mat4(1.);
varying vec3 paint;
varying flat float levels;
varying vec3 relative;
varying vec3 normal_street;
varying flat float tree_weight;
varying vec2 detail;
varying flat vec4 wall_frame;
void vertex() {
	vec3 center = (to_street * vec4(MODEL_MATRIX[3].xyz,1.)).xyz;
	paint = INSTANCE_CUSTOM.rgb;
	levels = INSTANCE_CUSTOM.w;
	relative = VERTEX;
	wall_frame = vec4(0.);
	tree_weight = 1.;
	detail = COLOR.rg;
	normal_street = (to_street*MODEL_MATRIX*vec4(NORMAL,0.)).xyz;
	// Buildings and their roof share an XZ centre. Fade both parts
	// together as the far neighbourhood leaves the stream.
	if(levels>=64.)tree_weight=1.-smoothstep(roof_range-48.,roof_range,distance(CAMERA_POSITION_WORLD.xz,MODEL_MATRIX[3].xz));
	// The CPU culls buildings covered by detailed blocks. Each camera
	// still evaluates its own visibility distance, including mirrors.
	if (distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz)>visibility_km*1000.+45.) {
		VERTEX=vec3(0.);
	} else if (levels<.5) {
		vec3 camera = (to_street * vec4(CAMERA_POSITION_WORLD,1.)).xyz;
		tree_weight = tree_distance_mix(center.xz, camera.xz);
		if (tree_weight <= 0.) {
			VERTEX = vec3(0.);
		} else {
			// Rotate the canopy per address. A matched turn on the normals
			// keeps the solar response fixed as the player circles a tree.
			float angle = (round(levels)-levels)*TAU*2.1;
			float c=cos(angle), s=sin(angle);
			mat2 twist=mat2(vec2(c,s),vec2(-s,c));
			VERTEX.xz=twist*VERTEX.xz;
			normal_street.xz=twist*normal_street.xz;
		}
		if (levels < -.5 && levels > -1.5) {
			// The evergreen's widest boughs meet at the first fork.
			VERTEX.xz *= 1. - .67 * smoothstep(.0, .5, VERTEX.y);
		} else if (levels < -1.5) {
			float side = levels < -2.5 ? 1. : -1.;
			VERTEX.x += side * .167 * smoothstep(-.27,.15,VERTEX.y);
		}
	} else if (tree_weight<=0.) {
		VERTEX=vec3(0.);
	} else if (levels>=96.) {
		// The cap starts at the eaves. Reshape only its upper ring and
		// keep both the ridge direction and the slope of the close roof.
		int cap=int(levels)-96;
		vec2 ridge=cap==0 ? vec2(1.,.01) : cap==1 ? vec2(.56,.01) :
			cap==4 ? vec2(.8,.68) : vec2(1.);
		if(VERTEX.y>0.) {
			VERTEX.xz*=ridge;
			if(cap==3 && VERTEX.z>.0)VERTEX.y=-.48;
		}
		vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
		if(cap==3 && NORMAL.y>.5)normal_street=vec3(0.,size.z,0.)+normalize((to_street*MODEL_MATRIX[2]).xyz)*size.y;
		else if(abs(NORMAL.y)<.5)normal_street.y=dot(abs(NORMAL.xz),size.xz*(1.-ridge))*.5*length(normal_street)/size.y;
	} else if(levels>=64.){
		detail=vec2(abs(NORMAL.z)>.5 ? length(MODEL_MATRIX[0].xyz) : length(MODEL_MATRIX[2].xyz),NORMAL.z);
	} else if (levels>.5 && fract(levels)>0.) {
		// Keep the street axis, handedness and facade of each tower.
		// Reuse the tree-detail varying on these instanced boxes only.
		int flags=int(fract(levels)*64.);
		bool lateral=(flags&2)!=0;
		float sign_z=(flags&1)!=0 ? -1. : 1.;
		float face=(lateral ? NORMAL.x : NORMAL.z)*sign_z;
		vec2 span=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz));
		vec2 local=VERTEX.xz*span*sign_z;
		bool flank=abs(face)<.5;
		relative.x=flank ? (lateral ? local.x : local.y) : (lateral ? -local.y : local.x);
		relative.z=flank==lateral ? span.x : span.y;
		detail=vec2(float((flags&31)>>2)+fract(levels*64.),face);
		float handed=flank ? (lateral ? NORMAL.z : -NORMAL.x)*sign_z : face;
		vec3 n=normalize(normal_street);
		wall_frame=vec4(dot(center.xz,vec2(n.z,-n.x)),center.y-length(MODEL_MATRIX[1].xyz)*.5+.055,
			handed,(flags&32)!=0 ? 1.05 : -.55);
	}
}

// Match the broad paired windows, recessed stair, sill bands and
// returned side panes of the regional apartment shell in metres.
vec3 regional_wall(vec3 wall,vec3 light,vec3 p,vec2 style,float storeys) {
	float floors=floor(storeys);
	float y=(p.y+.5)*(floors+.835/2.65)-.055/2.65;
	float h=fract(y);
	float dy=clamp(fwidth(y)*.65,.01,.28);
	float dx=clamp(fwidth(p.x)*.65,.03,.72);
	bool side=abs(style.y)<.5;
	bool front=style.y>.5;
	int address=int(round(fract(style.x)*128.));
	float axis=p.x-wall_frame.w;
	float wing=p.z*.5-sign(axis)*wall_frame.w-(front ? 1.59 : 3.16);
	float u=side ? p.x-.43 : abs(axis)-(front ? 1.59 : 3.16)-wing*.5;
	float width=side ? p.z*.245 : front ? wing*.5-.29 : wing*.345;
	float opening=1.-smoothstep(width-dx,width+dx,abs(u));
	float reveal=side ? .27 : .315;
	float lower=front ? .225 : side ? .26 : .22;
	float cross_strip=side ? u : u*sign(axis);
	if(side) {
		float slot=abs(p.x+p.z*.5-1.43);
		opening=max(opening,1.-smoothstep(.52-dx,.52+dx,slot));
		if(slot<.52) {
			cross_strip=p.x+p.z*.5-1.43;
			width=.52;
			lower=.185;
			reveal=.345;
		}
	} else if(front) {
		if(floor(style.x)==6.) {
			float flutes=abs(abs(u)-wing*.24);
			opening*=smoothstep(.085-dx,.085+dx,flutes);
		}
		opening*=smoothstep(.045-dx,.045+dx,abs(u));
		if(axis>0. && y<1.) opening=1.-smoothstep(.82-dx,.82+dx,abs(axis-2.46));
	}
	float edge=abs(h-.535);
	float pane=opening*(1.-smoothstep(reveal-dy,reveal+dy,edge));
	float trim=opening*(1.-smoothstep(.056-dy,.056+dy,abs(h-.19)));
	vec3 band=light*(style.x>=6. ? vec3(.34,.28,.23) : vec3(.24,.31,.36));
	if(front) {
		wall=mix(band,wall,max(smoothstep(.85-dy,.85+dy,h),1.-opening));
		if(address%3==1) {
			float rail=1.-smoothstep(.31-dy,.31+dy,h);
			pane*=1.-rail;
			trim=max(trim,rail*opening);
		}
	}
	wall=mix(wall,light*vec3(.58,.62,.64),trim*.72);
	float stair=0.;
	if(!side) {
		float core=front ? 1.56 : 3.18;
		stair=1.-smoothstep(core-dx,core+dx,abs(axis));
		wall=mix(wall,band,stair);
		pane=mix(pane,front ? smoothstep(.075-dy,.075+dy,abs(h-.5)) : smoothstep(.41-dy,.41+dy,h),stair);
	}
	// A regional strip is a separate mesh at each landing. Reconstruct
	// its actual bottom edge, width and left-to-right bay order.
	float strip=tower_address(wall_frame.x+(p.x-cross_strip)*wall_frame.z,wall_frame.y+2.65*(floor(y)+lower));
	float bays=max(1.,floor(width*2./1.54+.5));
	float column=(cross_strip*wall_frame.z/(width*2.)+.5)*bays;
	float room=tower_room(strip,vec2(floor(column),0.));
	float lit=step(.58,room)*(1.-smoothstep(.08,.8,day));
	// The two aluminium frame finishes and balcony choices repeat by
	// address. Keep the same frame around each occupied or vacant bay.
	int wing_side=int(side ? -wall_frame.z : sign(axis));
	int tint=(address+int(floor(y))*(front ? 7 : 13)+wing_side+35)%(front ? 5 : 7);
	vec3 frame=light*(tint<(front ? 1 : 3) ? vec3(.33,.40,.44) : vec3(.20,.27,.34));
	float bar=1.-smoothstep(.024-dx*.55,.024+dx*.55,abs(fract(column+.5)-.5));
	vec3 glass=mix(vec3(.069,.105,.136),vec3(.31,.42,.52),day);
	glass*=.85+.2*room+.16*smoothstep(.3,.8,h);
	glass+=mix(vec3(.71,.55,.31),vec3(.45,.54,.61),room*room)*lit*(1.-stair);
	vec3 facade=mix(wall,mix(glass,frame,bar*(1.-stair)),pane);
	float cap=smoothstep(floors-dy,floors+dy,y);
	return mix(facade,light*vec3(.44,.48,.52),cap);
}

// Keep the stair ribbon, wing openings and side light well as the near
// buildings retire. Shade in metres at the same 2.65 m landing pitch.
vec3 tower_wall(vec3 wall,vec3 light,vec3 p,vec2 style,float storeys,float daylight) {
	float floors=floor(storeys);
	bool flank=abs(style.y)<.5;
	bool front=style.y>.5;
	float x=p.x;
	float y=(p.y+.5)*(floors+.835/2.65)-.055/2.65;
	float offset=wall_frame.w;
	float side=x<offset ? -1. : 1.;
	float edge=p.z*.5-side*offset;
	float extent=flank ? p.z*.49 : front ? edge-1.96 : (edge-3.16)*.69;
	float center=flank ? .43 : offset+side*(edge+(front ? 1.59 : 3.16))*.5;
	float u=(x-center)*wall_frame.z;
	vec2 st=vec2((u/extent+.5)*max(1.,floor(extent/1.54+.5)),y);
	vec2 aa=clamp(fwidth(st),vec2(.004),vec2(.38));
	float dx=clamp(fwidth(x),.015,.68);
	// Reeds and framework have tall curtain walls. The loggias use
	// horizontal glazing, and the terraces have separate punched bays.
	vec2 inset=style.x>3.5 || (style.x<1.5 && !front) ? vec2(.157,.194) :
		abs(style.x-2.)<.5 ? vec2(.04,.154) : vec2(.024,.057);
	vec2 opening=smoothstep(inset-aa,inset+aa,.5-abs(fract(st)-.5));
	float pane=opening.x*opening.y*(1.-smoothstep(extent*.5-dx,extent*.5+dx,abs(u)));
	float address=tower_address(wall_frame.x+center*wall_frame.z,wall_frame.y);
	float room=tower_room(address,floor(st));
	if (flank) {
		float slot=abs(x+p.z*.5-1.43);
		float reveal=1.-smoothstep(.52-dx,.52+dx,slot);
		pane=max(pane,reveal*smoothstep(.154-aa.y,.154+aa.y,.5-abs(fract(y)-.5)));
		if(reveal>.5)room=tower_room(tower_address(wall_frame.x+(1.43-p.z*.5)*wall_frame.z,wall_frame.y),vec2(0.,floor(y)));
	} else {
		float core=front ? 1.565 : 3.18;
		float ribbon=1.-smoothstep(core-dx,core+dx,abs(x-offset));
		float landing=front ? abs(fract(y)-.5) : fract(y);
		pane=max(pane,ribbon*smoothstep(front ? .03 : .30,front ? .13 : .45,landing));
	}
	// Vary lit rooms independently on opposite wings. Keep the glazed
	// public stair dim and cooler than a furnished flat.
	float lit=step(.58,room)*(1.-smoothstep(.08,.80,daylight));
	if (front) lit*=smoothstep(1.45,1.86,abs(x-offset));
	vec3 glass=mix(vec3(.069,.105,.136),vec3(.30,.43,.54),daylight);
	glass+=lit*mix(vec3(.71,.55,.31),vec3(.45,.54,.61),room*room);
	if(front) glass+=landing_wash(y*2.65,daylight)*(1.-smoothstep(1.45,1.86,abs(x-offset)));
	float cap=smoothstep(floors-aa.y,floors+aa.y,y);
	return mix(mix(wall,glass,pane),light*vec3(.32,.36,.41),cap);
}

void fragment() {
	if(tree_weight < 1. && tree_sample(FRAGCOORD.xy) >= tree_weight) discard;
	vec3 n=normalize(normal_street);
	vec3 light=mix(vec3(.20,.255,.39),vec3(.51,.55,.62)+vec3(.13,.11,.08)*cloud,day);
	light*=.855+.145*n.y;
	light+=max(0.,dot(n,sun))*vec3(.55,.515,.445)*sun_power;
	light*=.78+.22*smoothstep(-.5,-.21,relative.y);
	vec3 color=light*paint;
	if (levels<.5) {
		float crown=smoothstep(-.027,.34,relative.y);
		vec3 leaf = mix(vec3(.39,.63,.96),vec3(1.54,1.29,.96),crown)*paint;
		vec3 pigment = detail.r<.5 ? vec3(.468,.302,.211) : leaf;
		color=light*pigment*detail.g;
		if(detail.r>.5) {
			// Keep the broad breakup of the smaller sunlit sprays, then
			// filter it out before it can shimmer at long distances.
			vec3 p=relative*vec3(37.,49.,41.);
			float fleck=sin(p.x+p.z)*cos(p.y-p.z*.73);
			color*=1.+fleck*.172*(1.-smoothstep(90.,221.,length(VERTEX)));
		}
	} else if(levels>=96.) {
		float seam=abs(fract(relative.y*10.)-.5);
		float filter_width=fwidth(relative.y)*10.;
		color*=1.-.21*smoothstep(.39,.48,seam)*(1.-smoothstep(.17,.57,filter_width));
	} else if(levels>=64.) {
		// House windows follow the actual storey count. Fade the panes
		// at distance rather than turning an entire cottage into a lamp.
		vec2 uv=vec2(abs(detail.y)>.5 ? relative.x : relative.z,relative.y)+.5;
		vec2 st=uv*vec2(max(1.,floor(detail.x/2.35+.5)),levels-64.);
		vec2 aa=clamp(fwidth(st),vec2(.015),vec2(.38));
		vec2 glass=1.-smoothstep(vec2(.238,.223)-aa,vec2(.238,.223)+aa,abs(fract(st)-.5));
		float on=step(.39,fract(dot(floor(st),vec2(.37,.72))+paint.b*4.));
		vec3 pane=mix(light*vec3(.18,.28,.35),vec3(.94,.72,.44),on*(1.-smoothstep(.14,.86,day)));
		color=mix(color,pane,glass.x*glass.y*(1.-abs(n.y)));
		color*=1.-.35*smoothstep(.89,.98,uv.y);
	} else if (levels==.5) {
		// A half level identifies a mechanical enclosure, with an opaque
		// metal cap instead of another row of illuminated apartments.
		color*=mix(1.,.61,smoothstep(.32,.42,relative.y));
	} else if (fract(levels)>0.) {
		if(detail.x>4.5)color=regional_wall(color,light,relative,detail,levels);
		else color=tower_wall(color,light,relative,detail,levels,day);
	} else {
		vec2 uv=vec2((abs(n.x)>.5?relative.z:relative.x)+.5,relative.y+.5);
		vec2 st=uv*vec2(3.,levels);
		vec2 edge=abs(fract(st)-.5);
		vec2 aa=clamp(fwidth(st),vec2(.002),vec2(.35));
		vec2 glass=1.-smoothstep(vec2(.28,.26)-aa,vec2(.28,.26)+aa,edge);
		float lit=step(.28,fract(dot(floor(st),vec2(.42,.76))+paint.r*2.));
		vec3 window=mix(light*vec3(.24,.34,.39),vec3(1.,.77,.43),lit*(1.-smoothstep(.24,.94,day)));
		color=mix(color,window,glass.x*glass.y);
		color=mix(color,light*vec3(.32,.33,.39),step(.96,uv.y));
	}
	if (!OUTPUT_IS_SRGB) color=pow(max(color,vec3(0.)),vec3(2.2));
	float metres=length(VERTEX);
	float fog=smoothstep(.075,1.,metres/max(1.,visibility_km*1000.));
	// The far street dissolves under its low roofs. Preserve high windows,
	// mechanical crowns and the depth of the skyline above this layer.
	if(levels>=64. || (levels>.5 && fract(levels)>0.)){
		float height=levels>=64. ? 0. : (relative.y+.5)*floor(levels)*2.65;
		fog=mix(fog,1.,survey_haze(metres)*(1.-smoothstep(0.,19.,height)));
	}
	ALBEDO=mix(color,horizon,fog);
}
