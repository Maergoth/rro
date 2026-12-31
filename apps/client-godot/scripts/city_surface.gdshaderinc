// Metric streets and banks use the same response, normals and wet-weather
// reflections as the rest of the block. CitySurvey supplies local line lists.
uniform bool atlas_ground = false;
uniform bool guide_tiles = false;
uniform sampler2D city_cover : filter_linear, repeat_disable;
uniform float atlas_belt = 640.;
uniform int atlas_court = 0;

vec4 survey_segment(int i){
	return texelFetch(terrain,ivec2(i%1024,i/1024),0);
}

float cross_2d(vec2 a,vec2 b){
	return a.x*b.y-a.y*b.x;
}

// On Japanese footways the guide follows the public walk. A perpendicular
// spur meets the same surveyed crossing as the pedestrians and painted bars.
// Filter out ribbing and studs before their subpixel repetitions shimmer.
vec3 guidance(vec3 paving,float curb,float phase,float crossing,float dist){
	float strip=abs(curb-8.25);
	float spur=max(crossing-.16,max(6.43-curb,curb-8.41));
	float stop=max(crossing-1.28,abs(curb-6.56)-.32);
	float coverage=stripe(min(strip-.16,min(spur,stop)))*(1.-smoothstep(54.,99.,dist));
	float edge=abs(fract(phase*3.)-.5);
	float seam=1.-.21*stripe(.023-edge);
	float guide=mix(strip,crossing,step(spur,0.));
	float ridge=abs(fract(guide*12.5)-.5);
	float relief=stripe(ridge-.18);
	float studs=stripe(length(fract(vec2(curb,crossing)*16.)-.5)-.27);
	relief=mix(relief,studs,step(min(stop,max(strip,crossing)-.24),0.));
	float close=1.-smoothstep(3.,14.,dist);
	vec3 pigment=vec3(.972,.704,.218)*mix(1.,seam*(.86+.24*relief),close);
	return mix(paving,pigment,coverage*.93);
}

float survey_bank(vec2 pos,vec2 anchor,ivec2 shore,float coast){
	// The page stores the fill at its anchor. Count crossings from there
	// to this fragment, so even very narrow islands keep the actual shape.
	bool wet=shore.y<0;
	int count=wet ? -shore.y-1 : shore.y;
	float gap=4.;
	vec2 ray=pos-anchor;
	for(int i=0;i<count;i++){
		vec4 edge=survey_segment(shore.x+i);
		vec2 a=edge.xy-anchor;
		vec2 b=edge.zw-anchor;
		vec2 ab=edge.zw-edge.xy;
		if((cross_2d(ray,a)>0.)!=(cross_2d(ray,b)>0.)){
			float t=cross_2d(a,ab)/cross_2d(ray,ab);
			if(t>0. && t<=1.)wet=!wet;
		}
		vec2 p=pos-edge.xy;
		gap=min(gap,length(p-ab*clamp(dot(p,ab)/max(.0001,dot(ab,ab)),0.,1.)));
	}
	float bank=max(wet ? gap : -gap,coast-atlas_belt);
	return clamp(.696+.138*bank,.28,1.);
}

vec3 atlas_surface(vec2 pos,vec2 viewer,vec3 eye,inout int kind,inout float curb,out float path_light,out float shop_glint,out vec3 inlet){
	inlet=vec3(0.);
	path_light=0.;
	shop_glint=0.;
	ivec2 page=clamp(ivec2(floor((pos+vec2(atlas_belt))/32.)),ivec2(0),textureSize(zoning,0)-1);
	ivec4 header=ivec4(texelFetch(zoning,page,0));
	int road_count=header.y%1024;
	int path_count=header.y/1024;
	float nearest=144.;
	int paint_index=-1;
	float along=0.;
	float remaining=0.;
	for(int i=0;i<road_count;i++){
		int index=header.x+2*i;
		vec4 line=survey_segment(index);
		vec2 ab=line.zw-line.xy;
		vec2 p=pos-line.xy;
		float len2=max(.0001,dot(ab,ab));
		float t=clamp(dot(p,ab)/len2,0.,1.);
		vec2 d=p-ab*t;
		float dd=dot(d,d);
		if(dd<nearest){
			nearest=dd;
			paint_index=index+1;
			along=t*sqrt(len2);
			remaining=(1.-t)*sqrt(len2);
		}
	}
	curb=sqrt(nearest);
	vec2 anchor=vec2(page)*32.+vec2(16.125,15.875)-vec2(atlas_belt);
	vec2 outside=max(-pos,pos-vec2(12000.,8960.));
	float coast=max(outside.x,outside.y);
	float feature=survey_bank(pos,anchor,header.zw,coast);
	kind=curb<6. ? 2 : curb<10. ? 1 : 0;
	vec3 soil=land(pos,mix(.28,feature,smoothstep(9.92,10.08,curb)),curb,kind);
	// Residual land inside a dense block is a paved service lane.
	// Preserve the public walk, active approaches, shore and through roads.
	if(kind==0 && coast<0. && textureLod(city_cover,pos/vec2(12000.,8960.),0.).r>.52){
		vec2 joint=abs(mod(pos+vec2(1.5,1.),vec2(3.,2.))-vec2(1.5,1.));
		float groove=stripe(min(joint.x,joint.y)-.018);
		float variation=sin(dot(floor(pos/vec2(3.,2.)),vec2(17.8,7.1)));
		soil=vec3(.516,.513,.494)*(1.-.19*groove+.032*variation);
		kind=1;
	}
	float path=abs(coast-(atlas_belt-40.));
	if(path<1.8 && kind==0 && feature<.48){
		soil=mix(vec3(.82,.76,.65),soil,smoothstep(1.5,1.8,path));
		kind=1;
	}
	vec4 marks=paint_index>=0 ? survey_segment(paint_index) : vec4(0.,0.,-100.,-100.);
	int flags=int(marks.y);
	float phase=marks.x+((flags&64)!=0 ? remaining : along)+4.;
	float junction=min((flags&16)!=0 ? along : 20.,(flags&32)!=0 ? remaining : 20.);
	vec3 street=road(curb,phase,phase,vec2(curb,phase),false,(flags&7)>=3,true,6.);
	// Lane markings end at the mouth of each junction. Their phase follows
	// the street around curves even when the next source segment is reversed.
	vec3 asphalt=vec3(.295,.330,.37)*(.94+.06*abs(sin(1.62*curb)));
	street=mix(street,asphalt,(1.-smoothstep(7.7,9.,junction))*stripe(curb-5.85));
	float lateral=min(abs(along-marks.z),abs(along-marks.w));
	float bars=stripe(abs(mod(curb+.45,.9)-.45)-.245)*stripe(curb-5.65);
	street=mix(street,asphalt,stripe(lateral-1.95)*stripe(curb-.28));
	street=mix(street,vec3(.976,.956,.873),.96*bars*stripe(lateral-1.65));
	// Hairline slab fractures stay inside a single panel. Their secondary
	// branches meet the main break and soften to subpixel coverage at range.
	if(curb>6.22 && curb<9.94 && length(eye)<19. && junction>9. && lateral>2.3){
		vec2 slab=vec2(curb,phase)*.5;
		float pick=fract(dot(floor(slab),vec2(.6311,.38713)));
		if(pick<.21){
			vec2 q=fract(slab);
			if(pick<.1)q=q.yx;
			float x=q.x;
			float trace=.27+pick+.29*x+.042*sin(x*17.+pick*70.)+.016*sin(x*54.)+.005*sin(x*143.);
			float crack=abs(q.y-trace);
			if(x>.42)crack=min(crack,abs(q.y-trace+(x-.42)*1.39-.017*sin((x-.42)*47.)));
			float aa=clamp(.00027*length(eye),.0009,.009);
			street*=1.-.54*(1.-smoothstep(.0009,.0017+aa,crack))*min(1.,.002/aa)*(1.-smoothstep(11.,19.,length(eye)));
		}
	}
	// Leave the painted edge line (5.66 +/- .063 m) and curb (6 m)
	// intact. Follow both the road direction and its reversed segments.
	if(paint_index>0 && curb>5.73 && curb<5.99 && junction>13. && lateral>3. && (flags&8)==0 && length(eye)<31.){
		vec2 drain=vec2(curb-5.856,mod(phase+13.,26.)-13.);
		if(abs(drain.y)<.429){
			vec2 frame=abs(drain)-vec2(.098,.384);
			float rim=min(max(frame.x,frame.y),0.)+length(max(frame,vec2(0.)))-.012;
			float cover=stripe(rim-.008)*(1.-smoothstep(18.,31.,length(eye)));
			// Eleven recessed slots, with cast lips and four corner bolts.
			float row=mod(drain.y+.032,.064)-.032;
			float slot=length(vec2(max(0.,abs(drain.x)-.056),row))-.016;
			float holes=stripe(slot)*stripe(abs(drain.y)-.349);
			float bolt=length(abs(drain)-vec2(.077,.364));
			float iron=.30+.11*stripe(abs(rim+.013)-.006)-.234*holes-.149*stripe(abs(rim)-.007);
			iron+=.145*stripe(bolt-.01)-.058*stripe(abs(bolt-.013)-.003);
			street=mix(street,vec3(.86,.91,.95)*iron,cover);
			vec4 gutter=survey_segment(paint_index-1);
			vec2 run=normalize(gutter.zw-gutter.xy);
			vec2 side=vec2(-run.y,run.x)*sign(cross_2d(run,pos-gutter.xy));
			float bevel=stripe(abs(frame.x)-.009)*sign(drain.x);
			float lip=stripe(abs(slot)-.005)*sign(row)*stripe(abs(drain.y)-.349);
			inlet.xy=.32*cover*(side*bevel-run*((flags&64)!=0?-lip:lip));
			inlet.z=cover*(1.-holes);
		}
	}
	// A bridge's outer walk has a raised-looking kerb and expansion joints.
	if((flags&8)!=0){
		float joint=stripe(abs(mod(phase+2.,4.)-2.)-.026);
		street*=1.-.28*joint;
		street=mix(street,vec3(.5,.48,.44),stripe(abs(curb-9.82)-.155));
	}
	// The parking strip is centred 5.4 m from this centreline. Test the whole bay at its
	// centre, so a nearby carriageway cannot leave half a parking stripe.
	if(paint_index>=0 && curb>3.94 && curb<6.78 && (flags&8)==0 && (flags&7)<5){
		float bay=11.+6.4*floor((along-11.)/6.4+.5);
		float u=abs(along-bay);
		if(bay>=11. && along+remaining-bay>=11. && min(abs(bay-marks.z),abs(bay-marks.w))>=4.8){
			vec4 edge=survey_segment(paint_index-1);
			vec2 axis=normalize(edge.zw-edge.xy);
			vec2 center=edge.xy+axis*bay+vec2(-axis.y,axis.x)*sign(cross_2d(axis,pos-edge.xy))*5.4;
			bool clear=true;
			for(int i=0;i<road_count;i++){
				int k=header.x+2*i;
				if(k==paint_index-1)continue;
				vec4 other=survey_segment(k);
				vec2 q=center-other.xy;
				vec2 tangent=other.zw-other.xy;
				q-=tangent*clamp(dot(q,tangent)/max(.0001,dot(tangent,tangent)),0.,1.);
				if(dot(q,q)<81.){clear=false;break;}
			}
			for(int j=0;j<path_count && clear;j++){
				int k=header.x+2*(road_count+j);
				float radius=survey_segment(k+1).x;
				if(radius>=0.)continue;
				vec4 drive=survey_segment(k);
				vec2 axis_d=drive.zw-drive.xy;
				vec2 to_bay=center-drive.xy;
				to_bay-=axis_d*clamp(dot(to_bay,axis_d)/max(.0001,dot(axis_d,axis_d)),0.,1.);
				if(length(to_bay)<2.9-radius)clear=false;
			}
			if(clear){
				float v=abs(curb-5.4);
				float rim=max(u-3.2,v-1.32);
				float cap=max(abs(u-3.10)-.052,v-1.17);
				float edge_line=max(abs(v-1.17)-.055,u-3.1);
				// Face the stencil toward the pavement on either side. A P
				// distinguishes this pocket from another narrow travel lane.
				vec2 glyph=vec2((along-bay)*sign(cross_2d(axis,pos-edge.xy)),5.4-curb);
				float stem=max(abs(glyph.x+.224)-.064,abs(glyph.y)-.44);
				vec2 corner=abs(glyph-vec2(-.012,.194))-vec2(.109,.077);
				float bowl=abs(length(max(corner,vec2(0.)))+min(max(corner.x,corner.y),0.)-.105)-.064;
				float paint=stripe(min(cap,edge_line));
				paint=max(paint,stripe(min(stem,bowl))*(1.-smoothstep(28.,59.,distance(viewer,pos))));
				vec3 pocket=mix(asphalt*.86,vec3(.943,.946,.894),paint*.93);
				street=mix(street,pocket,stripe(rim));
				inlet*=1.-stripe(rim);
				if(rim<0.)kind=2;
			}
		}
	}
	vec3 pigment=mix(street,soil,smoothstep(9.95,10.05,curb));
	float field=0.;
	float shoulder=0.;
	// A driveway drops the public curb. A footpath ends against it.
	// Both stay on these same triangles throughout hills and level pads.
	if(path_count>0 && curb>5.9 && kind!=10){
		float sdf=2.;
		vec2 slab=vec2(0.);
		bool drive=false;
		float half_width=0.;
		bool yard=false;
		for(int j=0;j<path_count;j++){
			int i=header.x+2*(road_count+j);
			vec4 profile=survey_segment(i+1);
			if(profile.y>0. && int(profile.y)!=atlas_court)continue;
			vec4 link=survey_segment(i);
			float radius=profile.x;
			vec2 axis=link.zw-link.xy;
			float span=length(axis);
			axis/=max(.001,span);
			vec2 q=vec2(cross_2d(axis,pos-link.xy),dot(axis,pos-link.xy));
			float d=max(abs(q.x)-abs(radius),max(-q.y,q.y-span));
			if(profile.y< -1.5){
				if(profile.y==-3.){
					// Service aisles meet the existing shop asphalt. Leave
					// the public walk intact outside the dropped driveways.
					if(curb>10. && d<=0.){
						vec2 corner=vec2(abs(q.x)-radius,max(-q.y,q.y-span))+1.86;
						float inset=1.86-length(max(corner,vec2(0.)));
						if(inset>=0.){
							float edge=stripe(inset-.17);
							float joint=stripe(abs(inset-.23)-.023);
							pigment=mix(vec3(.392,.381,.4),vec3(.726,.705,.642),edge)*(1.-.42*joint);
							kind=2;
						}
					}
					continue;
				}
				// The two sources are attached to the display and the open
				// passage. The apron begins four metres into the sidewalk.
				if(profile.w>0. && day<.79 && d<0. && q.y<profile.w+1.){
					float box=(profile.z-1.59-(radius-.41))*.5;
					float depth=q.y-profile.w;
					vec2 a=vec2((q.x-box)*.36,(depth+.37)*.37);
					vec2 b=vec2((q.x-profile.z-2.46)*.49,(depth+.08)*.34);
					float pool=max(.0,max(1.-dot(a,a),.88-dot(b,b)));
					float strength=(1.-smoothstep(.08,.79,day))*(1.-smoothstep(84.,158.,distance(viewer,pos)));
					path_light=max(path_light,.46*pool*pool*strength*(1.-smoothstep(.0,1.,depth)));
					if(rain_amount>.001 && depth<0. && dot(axis,eye.xz)<-.02){
						// The reflection lands where the sight line through
						// this paving stone actually meets the entrance wall.
						float t=depth/dot(axis,eye.xz);
						float x=q.x-cross_2d(axis,eye.xz)*t;
						float h=t*eye.y;
						float strip=1.-smoothstep(.58,1.32,abs(h-2.36));
						float door=1.-smoothstep(.74,1.64,abs(x-profile.z-2.46));
						float poster=1.-smoothstep(.63,1.65,abs(x-box));
						shop_glint=max(shop_glint,strength*strip*(.71*door+.94*poster));
					}
				}
				if(d<=0. && curb>10. && kind<=1){
					vec2 seam=abs(mod(pos+vec2(.6,.3),vec2(1.2,.6))-vec2(.6,.3));
					float grout=stripe(min(seam.x,seam.y)-.009);
					pigment=vec3(.68,.66,.62)*(1.-.24*grout);
					kind=1;
				}
				continue;
			}
			if(profile.y<0.){
				// Leave a mown approach around the porch, gate and garage.
				// Broad swaths follow the field, fading into the existing
				// grass normal and roughness without a hard parcel outline.
				// A planted verge buffers the narrower gravel footway on
				// country lots. Retain curbs at junctions, bridges and crossings.
				if(d<0. && kind==1 && (flags&8)==0 && feature<.38){
					float edge=smoothstep(.0,3.,radius-abs(q.x));
					shoulder=edge*smoothstep(7.,12.,junction)*smoothstep(2.,4.,lateral);
				}
				if(d<0. && kind==0){
					float outer=max(abs(q.x)-10.,q.y-26.);
					float rows=.92+.08*sin(q.x*1.85+sin(q.y*.16));
					float verge=smoothstep(.0,4.,-d);
					field=rows*verge*smoothstep(0.,6.,outer);
				}
				continue;
			}
			// Just the first section of a walk or garage drive starts
			// between the two lamps. Keep public approaches independent.
			if(profile.y==0. && profile.w>0. && day<.85 && q.y<3. && d<.33){
				vec2 from_lens=vec2(abs(q.x)-(radius<0. ? 1.80 : .76),q.y);
				float reach=1.-smoothstep(.15,profile.w*1.32,length(from_lens));
				float dusk=(1.-smoothstep(.04,.85,day))*(1.-smoothstep(96.,166.,distance(viewer,pos)));
				path_light=max(path_light,.22*dusk*reach*(1.-smoothstep(-.09,.33,d)));
			}
			d=max(d,(radius<0. ? 6. : 10.)-curb);
			if(d<sdf){
				sdf=d;
				slab=q;
				drive=radius<0.;
				// Public service drives have a wider stream range than homes.
				yard=profile.y==0. && (profile.z!=1. || profile.w!=0.);
				half_width=abs(radius);
			}
		}
		if(shoulder>0. && sdf>.02){
			float fringe=.058*sin(pos.x*3.+pos.y*2.);
			float grass=smoothstep(6.33,6.95,curb+fringe)*(1.-smoothstep(8.05,8.44,curb+fringe));
			vec3 gravel=vec3(.63,.57,.454)+.02*sin(dot(pos,vec2(4.,-7.)));
			pigment=mix(pigment,mix(gravel,vec3(.436,.51,.193),grass),shoulder);
			if(shoulder>.5)kind=grass>.5 ? 0 : 3;
		}
		if(sdf<.14){
			// Ordinary facades stream at 185 m in the horizontal plane.
			// Fade only their private walks, leaving through roads and the
			// restaurant's parking court continuous in the distance.
			float coverage=1.-smoothstep(-.035,.035,sdf);
			if(yard)coverage*=1.-smoothstep(165.,185.,distance(viewer,pos));
			vec3 concrete=drive ? vec3(.68,.655,.605) : vec3(.795,.776,.695);
			float groove=abs(mod(slab.y+1.,2.)-1.);
			if(drive)groove=min(groove,abs(slab.x));
			concrete*=1.-.29*stripe(groove-.012);
			concrete*=1.-.2*stripe(abs(sdf+.08)-.021);
			// Flush brass guides sit just inside the stone. Their low amber
			// spill uses the same path coordinates and costs no light draws.
			if(!drive){
				vec2 delta=vec2(abs(slab.x)-half_width+.155,mod(slab.y+2.,6.)-3.);
				float rr=dot(delta,delta);
				float lens=1.-smoothstep(.0021,.0036,rr);
				concrete=mix(concrete,vec3(.55,.388,.184),1.-smoothstep(.0064,.0081,rr));
				concrete=mix(concrete,vec3(.98,.892,.722),lens);
				float spill=(1.-smoothstep(.0,.76,rr))*(1.-smoothstep(-.12,.0,sdf));
				path_light+=coverage*(.75*lens+.17*spill)*(1.-smoothstep(.0,.49,day));
			}
			if(coverage>=1.){
				pigment=concrete;
				kind=1;
			} else if(coverage>0.){
				// Blend finished materials, so grass texture does not switch
				// sharply to concrete underneath the fading surface.
				if(kind<=2)neighborhood_ground(pigment,pos,vec2(curb-6.,phase),vec2(curb),kind);
				neighborhood_ground(concrete,pos,vec2(curb-6.,phase),vec2(curb),1);
				return mix(pigment,concrete,coverage);
			}
		}
	}
	if(kind<=2){
		vec3 before=pigment;
		neighborhood_ground(pigment,pos,vec2(curb-6.,phase),vec2(curb),kind);
		if(guide_tiles && kind==1 && curb<9. && (flags&8)==0 && shoulder<.01 && distance(viewer,pos)<100.){
			float density=textureLod(city_cover,pos/vec2(12000.,8960.),0.).r;
			pigment=mix(pigment,guidance(pigment,curb,phase,lateral,distance(viewer,pos)),smoothstep(.42,.69,density));
		}
		if(kind==0){
			pigment*=mix(vec3(1.),vec3(1.74,1.055,1.13),field);
			pigment=mix(pigment,before,smoothstep(.37,.46,feature));
		}
	}
	return pigment;
}
