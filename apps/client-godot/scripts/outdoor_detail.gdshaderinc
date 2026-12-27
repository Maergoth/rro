// All lengths are in street metres, including the view through a home window.
// Sample only nearby fragments. Far lots retain the same base pigment.
uniform sampler2DArray outdoor_maps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_pages : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normals=false;
uniform int detail_level = 0;

int finish_id(float channel) {
	// Keep windows, lamps and canal clear. 8-byte finish steps end at 128.
	if (channel<.018 || (channel>.52 && channel<.54) || (channel>.85 && channel<.91)) return -2;
	return channel<.514 ? int(round(channel*255./8.))-1 : -1;
}

void street_finish(int kind, vec3 p, vec3 eye, inout vec3 pigment, inout vec3 n, inout float roughness) {
	vec3 dx=dFdx(p), dy=dFdy(p);
	float reach=1.-smoothstep(10.,30.,length(eye));
	if (detail_level==0 || reach<.001 || kind==-2 || (kind>=10 && kind<=12)) return;
	// Stable dominant-axis projection for the vertical sides of kerbs, rock,
	// planters, walls and fences. Normals use the same two axes as the grain.
	vec3 a=abs(n);
	bool top=a.y>=max(a.x,a.z);
	vec3 u=!top && a.x>a.z ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
	vec3 v=top ? vec3(0.,0.,1.) : vec3(0.,-1.,0.);
	bool fibre=kind==4 || kind==9;
	vec2 freq=fibre ? vec2(1.34,1.75) : vec2(kind==3 ? .666667 : .5);
	if(kind<0 || kind==5) freq*=1.7;
	// The original four ground fields remain at 1024. Dedicated 384 px
	// swatches use a shorter repeat so even rock is above 512 texels/m.
	bool swatch=has_normals && (kind<0 || (kind>=5 && kind<=8) || kind>=13);
	if(swatch) freq=kind==8?vec2(1.34,1.66):kind==15?vec2(3.78):vec2(1.6);
	vec2 uv=vec2(dot(u,p),dot(v,p))*freq;
	vec2 du=vec2(dot(u,dx),dot(v,dx))*freq, dv=vec2(dot(u,dy),dot(v,dy))*freq;
	float layer=kind==0 ? 0. : kind==2 ? 2. : kind==3 || kind==7 ? 3. : 1.;
	vec4 field;
	if (swatch) {
		float page=kind<0 ? 7. : kind>=13 ? float(kind-9) : float(kind-5);
		field=textureGrad(normal_pages,vec3(uv,page),du,dv);
		field.a=.79;
		if(detail_level>=3 && top && length(eye)<8. && (kind==6 || kind==7 || kind==8)){
			vec2 shift=vec2(dot(u,eye),dot(v,eye))/max(.36,abs(dot(n,eye)));
			uv+=clamp(shift,vec2(-2.5),vec2(2.5))*(field.b-.55)*.012*(1.-smoothstep(4.,8.,length(eye)));
			field.rgb=textureGrad(normal_pages,vec3(uv,page),du,dv).rgb;
		}
	} else if (fibre) {
		field=kind==4 ? textureGrad(wood_map,uv,du,dv) : textureGrad(metal_map,uv,du,dv);
		field.a=kind==4 ? .72 : .45;
	} else {
		field=textureGrad(outdoor_maps,vec3(uv,layer),du,dv);
		if (detail_level>=3 && top && length(eye)<8.) {
			vec2 slope=vec2(dot(u,eye),dot(v,eye))/max(.36,abs(dot(n,eye)));
			uv+=clamp(slope,vec2(-2.5),vec2(2.5))*(field.b-.5)*.007*(1.-smoothstep(4.,8.,length(eye)));
			field=textureGrad(outdoor_maps,vec3(uv,layer),du,dv);
		}
	}
	float mid=swatch ? .55 : kind==0 ? .42 : kind==2 ? .52 : kind==3 || kind==7 ? .45 : .5;
	float weight=kind>=13 ? .56 : kind<0 ? .24 : kind==5 ? .36 : kind==7 ? .38 : kind==4 ? .76 : kind==9 ? .25 : 1.;
	float tint=field.b-mid;
	if (kind==0) {
		// Long waves interrupt the repeated short blades. Fescue tips are
		// lighter and warmer than the shaded underlayer.
		tint+=.041*sin(dot(uv,vec2(3.17,1.92)))+.035*sin(dot(uv,vec2(-.73,4.37)));
		pigment*=1.+vec3(.55,.11,-.22)*tint*reach;
	}
	pigment*=1.+reach*weight*(tint*.96+(.79-field.a)*.085);
	roughness=mix(roughness,field.a,reach);
	if (detail_level>=2) {
		vec2 slope=swatch || fibre ? (field.rg*255.-128.)/127. : field.rg*2.-1.;
		vec3 perturb=u*slope.x+v*slope.y;
		n=normalize(n+reach*weight*.75*(perturb-n*dot(n,perturb)));
	}
}

// The surface UV tracks the rim through rotations, mirroring and yard edits.
// Only the running fountain has impact rings. A birdbath catches a lighter
// breeze and the same changing sky as the street around it.
vec3 basin_water(vec2 uv,bool jets,vec3 view,vec3 normal) {
	float r=length(uv);
	float sway=sin(dot(uv,vec2(4.,7.))+TIME*.73);
	float chop=sin(dot(uv,vec2(-5.,13.))-TIME*1.38+sway);
	float wave=sin(uv.y*29.+TIME*1.23+2.*chop+3.*sway);
	float glint=0.;
	if(jets) {
		// Each stream lands 33 cm from the spindle. Rotate into the
		// closest of the six sectors to evaluate a single ring train.
		float sector=mod(atan(uv.y,uv.x+.00001)+.523599,1.047198)-.523599;
		float d=length(r*vec2(cos(sector),sin(sector))-vec2(.816,0.));
		float pulse=sin(d*64.-TIME*8.+.55*chop);
		wave+=pulse*(1.-smoothstep(.08,.43,d))*1.7;
		glint=(1.-smoothstep(.025,.09,d))*.5;
	}
	float fresnel=pow(1.-clamp(dot(normal,view),0.,1.),3.);
	float edge=smoothstep(.79,1.,r);
	vec3 water=mix(vec3(.09,.385,.46),vec3(.24,.66,.67),smoothstep(.14,.92,r));
	water*=1.+.04*wave+.03*chop-.28*edge;
	float reflection=smoothstep(-.3,.92,uv.y+.16*chop+.045*wave+.15*sway);
	glint+=.25*smoothstep(2.1,2.9,wave+chop-sway)+.38*smoothstep(.975,.991,r);
	return mix(water,vec3(.69,.87,.96),.08+fresnel*.55+.24*reflection)+vec3(.88,.97,1.)*glint;
}
