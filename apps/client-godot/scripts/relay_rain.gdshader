shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// One clipped view for both lanes. Waves and film thickness are in
// apron coordinates so they stay attached as the player drives past.
uniform sampler2D street_view : source_color,filter_linear,repeat_disable;
uniform float rain;
uniform float distance_fade;

float noise(vec2 q){
	vec3 p=fract(q.xyx*.1031);
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment(){
	vec2 q=vec2(UV.x-.5,.5-UV.y)*vec2(27.9,13.8);
	float pool=sin(2.4*q.y+.6*sin(4.*q.x))+sin(1.7*q.x-.56*q.y);
	float rim=max(abs(q.x)-9.8,abs(q.y+2.61)-4.55);
	float wet=smoothstep(-1.41,.32,rim+pool*.18);
	float border=min(13.95-abs(q.x),6.9-abs(q.y));
	wet*=smoothstep(0.,.43,border);
	float grazing=1.-abs(dot(NORMAL,normalize(VERTEX)));
	float grain=noise(floor(q*107.));
	float ripple=sin(q.y*89.+2.*sin(19.*q.x)+TIME*1.91);
	vec2 uv=UV+vec2(grain-.5,ripple*.24+noise(floor(q*58.))-.5)*vec2(.003,.009);
	vec2 blur=vec2(.0018,.0047)*(.88+.3*pool);
	vec3 bounced=texture(street_view,uv).rgb*.36;
	bounced+=.16*(texture(street_view,uv+blur).rgb+texture(street_view,uv-blur).rgb);
	blur.x=-blur.x;
	bounced+=.16*(texture(street_view,uv+blur).rgb+texture(street_view,uv-blur).rgb);
	ALBEDO=bounced;
	ALPHA=distance_fade*rain*wet*(.087+.36*grazing*grazing)*(.9+grain*.2+.14*pool);
}
