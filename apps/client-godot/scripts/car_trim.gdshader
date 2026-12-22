shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float day=1.;
uniform float light=1.;
uniform bool painted=false;
uniform float clear_coat=.06;
uniform bool rainbow=false;
uniform sampler2DArray normal_pages : filter_linear_mipmap_anisotropic,repeat_enable;
uniform bool has_normals=false;
uniform sampler2D coat_map : filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 local;
varying vec3 camera;
void vertex(){
	local=VERTEX;
	camera=(inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz;
}
void fragment(){
	// The vertex palette stores display-space pigments. Alpha distinguishes
	// luminous accents, brushed trim and wood from leather.
	vec3 base=COLOR.rgb;
	vec3 n=normalize(cross(dFdx(local),dFdy(local)));
	vec3 eye=camera-local;
	bool lacquer=!painted && abs(COLOR.a-.46)<.004;
	if(dot(n,eye)<0.) n=-n;
	vec3 dx=dFdx(local),dy=dFdy(local);
	if(has_normals && COLOR.a>=.12 && length(eye)<5.){
		// Match the trim palette. The leather saddle and the frame carry
		// separate tags from tyres and polished fittings on the bicycle.
		float layer=COLOR.a<.4?3.:COLOR.a<.8?0.:COLOR.a<.9?4.:2.;
		if(lacquer)layer=5.;
		else if(!painted && COLOR.a>.98)layer=6.;
		if(painted)layer=COLOR.a>.98?1.:COLOR.a>.9?2.:COLOR.a>.64?5.:0.;
		vec3 face=abs(n);
		bool top=face.y>=max(face.x,face.z);
		vec3 u=!top && face.x>face.z?vec3(0.,0.,1.):vec3(1.,0.,0.);
		vec3 v=top?vec3(0.,0.,1.):vec3(0.,-1.,0.);
		vec2 pitch=layer==3.?vec2(1.48,1.96):layer==4.?vec2(3.78):vec2(2.6);
		vec2 uv=vec2(dot(local,u),dot(local,v))*pitch;
		vec2 du=vec2(dot(dx,u),dot(dx,v))*pitch,dv=vec2(dot(dy,u),dot(dy,v))*pitch;
		vec2 slope=(textureGrad(normal_pages,vec3(uv,layer),du,dv).rg*255.-128.)/127.;
		vec3 bump=u*slope.x+v*slope.y;
		float strength=layer==0.?.089:layer==5.?.047:layer==3.?.27:.44;
		n=normalize(n+(bump-n*dot(n,bump))*strength*(1.-smoothstep(1.6,5.,length(eye))));
	}
	float lit=dot(n,vec3(-.35,.78,.51));
	float level=.62+.37*smoothstep(-.18,.61,lit)+.15*smoothstep(.65,.98,lit);
	float gain=.42+.58*day;
	vec3 finish=base;
	vec2 grain=vec2(local.x+local.z*.58,local.y+local.z*.76);
	if(COLOR.a<.12){
		finish*=vec3(.92,.96,1.)*(.85+.15*light);
	} else {
		if(COLOR.a<.4){
			float strand=grain.y*1240.+sin(grain.x*24.+.7*sin(grain.y*189.))*1.55;
			finish*=1.+.11*sin(strand)*(1.-smoothstep(.35,2.8,fwidth(strand)))+.065*cos(strand*.31);
		} else if(COLOR.a<.8){
			float gleam=pow(max(0.,dot(reflect(-normalize(eye),n),normalize(vec3(-.35,.7,.65)))),14.);
			if(lacquer){
				float face=clamp(dot(normalize(eye),n),0.,1.);
				vec3 spec=vec3(1.);
				if(rainbow){
					vec3 film=.5+.5*cos(6.283185*(vec3(.04,.707,.373)+1.15*face));
					finish*=.88+.23*film;
					finish+=film*(.06+.095*(1.-face));
					spec=.38+1.21*film;
				}
				finish+=spec*clear_coat*(.28*gleam+.075*pow(1.-face,3.));
			} else finish+=.22*gleam+.055*smoothstep(.72,.95,lit);
		} else if(COLOR.a<.9){
			vec2 cell=grain*355.;
			float weave=cos(cell.x+cell.y)*cos(cell.y-cell.x);
			finish*=1.+.22*weave*(1.-smoothstep(.35,2.,max(fwidth(cell.x),fwidth(cell.y))));
		} else {
			vec2 cell=floor(grain*1140.);
			float seed=fract(52.982*fract(dot(cell,vec2(.06711,.005837))));
			finish*=1.+(seed-.5)*.092;
		}
		// The bicycle has powder-coated tubing and moulded tyres. The
		// handlebar, crank and wheel phases follow their own local axes.
		if(painted && COLOR.a>=.4 && length(eye)<7.){
			float pore=texture(coat_map,grain*2.2).b-.55;
			finish*=1.+pore*(COLOR.a>.9?.24:.105)*(1.-smoothstep(2.,7.,length(eye)));
		}
		finish*=level*gain;
		finish+=vec3(.038,.058,.075)*(1.-day)*max(0.,n.z)*light;
	}
	if(!OUTPUT_IS_SRGB) finish=pow(max(finish,vec3(0.)),vec3(2.2));
	ALBEDO=finish;
}
