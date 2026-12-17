shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float elapsed = -1.0;

mat2 turn(float a){
	float c = cos(a), s = sin(a);
	return mat2(vec2(c,s),vec2(-s,c));
}

void fragment(){
	vec2 p = (UV-.5)*2.;
	float r=length(p);
	if (r>1.) discard;
	float edge=max(.002,fwidth(r));
	float t=max(0.,elapsed);
	float spin=smoothstep(12.,15.,t)*(1.-smoothstep(17.,20.,t));
	float angle=sin(t*2.6)*2.35*smoothstep(1.,3.,t)*(1.-smoothstep(12.,13.,t))
		+min(max(t-13.,0.),4.)*14.+(1.-pow(1.-clamp((t-17.)/3.,0.,1.),2.))*21.;
	vec2 barrel=turn(angle)*p;
	vec2 holes=fract(vec2(atan(barrel.x,barrel.y)*5.093,r*7.))-.5;
	vec3 c=mix(vec3(.081,.13,.19),vec3(.32,.46,.53),smoothstep(.45,.96,r));
	c*=1.-.50*(1.-smoothstep(.14,.25,length(holes)))*smoothstep(.53,.75,r);
	c*=1.-.55*smoothstep(.74,.96,r);
	if(elapsed>=0.){
		// Cloth slips as the drum rocks, then rides out against the rim at speed.
		for(int i=0;i<5;i++){
			float k=float(i);
			vec2 center=vec2(.49*cos(k*2.48),.41+.26*sin(k*4.+t*2.6));
			center=mix(turn(-.50*angle)*center,turn(-angle+k*1.257)*vec2(.72,0.),spin);
			vec2 q=turn(k*2.+angle)*(p-center);
			q.y+=.063*sin(q.x*8.+k);
			float cloth=length(q*vec2(1.53,2.82));
			vec3 dye=i==0||i==3?vec3(.18,.66,.64):i==1||i==4?vec3(.82,.35,.24):vec3(.86,.80,.56);
			float stripe=1.-smoothstep(.10,.13,abs(q.y));
			dye=mix(dye,vec3(.91,.89,.77),.69*stripe*step(.052,abs(q.y)));
			dye*=.91-.41*cloth+.093*sin(q.x*16.+k);
			c=mix(c,dye,1.-smoothstep(.94,1.+edge,cloth));
		}
		float fill=smoothstep(0.,2.,t)*(1.-smoothstep(6.,8.,t))
			+smoothstep(8.,9.5,t)*(1.-smoothstep(11.,13.,t));
		float wave=p.y-(1.19-fill)+.072*sin(p.x*5.+t*4.)+.036*cos(p.x*9.-t*7.);
		c=mix(c,c*vec3(.44,.73,.89)+vec3(.04,.16,.22),smoothstep(-edge,edge,wave));
		vec2 bubble=fract(vec2(p.x+sin(t*2.)*.12,wave+.018*sin(t*5.))*11.)-.5;
		float foam=(1.-smoothstep(.03,.071,abs(wave)))*.72
			+(1.-smoothstep(.25,.39,length(bubble)))*(1.-smoothstep(.08,.17,abs(wave)))*.46;
		c=mix(c,vec3(.81,.96,.94),min(foam,.92));
	}
	c*=1.-.57*smoothstep(.76,.99,r);
	float gleam=smoothstep(.55,.89,r)*(1.-smoothstep(.89,.97,r))*max(0.,-p.y-p.x*.41);
	float stripe=abs(p.x+.54*p.y+.57);
	c+=vec3(.23,.31,.35)*(gleam+.26*(1.-smoothstep(.10,.14,stripe))+.17*(1.-smoothstep(.017,.036,abs(stripe-.20))));
	ALBEDO=OUTPUT_IS_SRGB?c:pow(max(c,vec3(0.)),vec3(2.2));
}
