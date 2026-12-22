shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float day=1.;
uniform float light=1.;
uniform bool painted=false;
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
	if(dot(n,eye)<0.) n=-n;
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
			finish+=.22*gleam+.055*smoothstep(.72,.95,lit);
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
