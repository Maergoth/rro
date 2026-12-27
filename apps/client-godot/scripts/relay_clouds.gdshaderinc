// Relief of the low cloud banks packed by tools/three/relay-clouds.mjs.
// The sky, shop glazing and car mirrors see the same street-space weather.
uniform sampler2D bank_relief : filter_linear_mipmap, repeat_enable;
uniform float relay_sky=0.;

vec3 bank_layer(vec3 sky,vec2 uv,vec3 key,float weight,float lod,float eddy) {
	vec4 packed_cloud=textureLod(bank_relief,uv,lod);
	vec3 detail=packed_cloud.rgb/max(.001,packed_cloud.a);
	vec2 slope=2.*detail.rg-1.;
	vec3 normal=vec3(slope,sqrt(max(0.,1.-dot(slope,slope))));
	float light=smoothstep(-.37,1.13,.58*dot(normal,key)+.95*detail.b+.25*eddy);
	vec3 shade=underside*vec3(.92,.89,1.);
	vec3 bright=crest*vec3(1.035,1.01,.99);
	vec3 vapor=mix(shade,bright,light)*(.978+.065*eddy);
	// A little of the background shows through the thinner lower curls.
	float alpha=smoothstep(.025,.96,packed_cloud.a)*(.83+.17*light+.09*eddy);
	return mix(sky,vapor,min(1.,alpha)*weight);
}

vec3 relay_weather(vec3 sky,vec3 d,vec3 key) {
	float y=clamp(d.y,0.,1.);
	float cover=smoothstep(.015,.16,cloud)*smoothstep(.012,.105,y);
	float overcast=smoothstep(.21,.9,cloud);
	// A second, higher sheet can close the blue gaps in heavier weather.
	// Project it on a dome so there's no seam at the zenith.
	vec2 deck=d.xz*4.2/(.37+y);
	vec2 p=deck+drift;
	float lobes=mass(p);
	float curled=noise_at(p*5.2);
	float tufts=.09*noise_at(p*14.6)+.05*noise_at(p*30.)+.024*noise_at(p*83.);
	float density=.64*lobes+.196*curled+tufts;
	float sheet=smoothstep(.731,.787,density+.62*overcast);
	float haze=smoothstep(.54,.85,density)*.2;
	// Compare the crown and the sunward column. A thicker column shades
	// the cloud base. The smaller folds catch light independently.
	vec2 ray=key.xz-deck*max(.14,key.y)/4.2;
	vec2 probe=p+.48*ray/(1.+length(ray));
	float depth=lobes-mass(probe)+.29*(curled-noise_at(probe*5.2))+tufts-.09;
	float lit=smoothstep(-.09,.39,depth+.21*(density-.5));
	vec3 vapour=mix(underside,crest,lit);
	vapour=mix(vapour,zenith*(.66+.65*density),.87*rain);
	sky=mix(sky,vapour,cover*max(haze,sheet*(.24+.76*smoothstep(.16,.47,cloud))));
	if(y<.71 && overcast<1.) {
		vec3 east=normalize(vec3(d.z,0.,-d.x));
		vec3 local=vec3(dot(east,key),dot(cross(d,east),key),-dot(d,key));
		// A complete turn across U, 45 degrees in elevation across V.
		float u=atan(d.x,d.z)/TAU+.5;
		float v=asin(y)*8./TAU;
		float wind=.018*drift.y+.05;
		vec2 curl=vec2(noise_at(d.xz*112.+drift),noise_at(d.xy*87.+drift))-.5;
		float eddy=.66*curl.y+.34*(noise_at((d.xy+d.zz*.47)*292.+drift)-.5);
		vec2 uv=vec2(u,v)+curl*vec2(.0013,.009)+eddy*vec2(.00075,.006);
		float weight=cover*(1.-overcast*overcast);
		if(v<.49) {
			vec2 far_uv=vec2(-uv.x*2.+.58-wind*.62,uv.y*1.93);
			sky=bank_layer(sky,far_uv,local*vec3(-1.,1.,1.),weight*.68,.48,eddy);
		}
		sky=bank_layer(sky,uv+vec2(wind,0.),local,weight,0.,eddy);
	}
	return sky;
}
