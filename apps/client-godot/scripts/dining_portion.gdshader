shader_type spatial;

// Service meshes mark food in UV.x. Preserve the china, rim and ramekins.
// Roll the near edge of a portion back onto its cut face as bites disappear.
uniform float eaten : hint_range(0.,1.) = 0.;
uniform bool soup = false;

void vertex(){
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb=mix(COLOR.rgb/12.92,pow((COLOR.rgb+.055)/1.055,vec3(2.4)),step(vec3(.04045),COLOR.rgb));
	}
	if(UV.x>.5 && eaten>0.){
		if(soup){
			VERTEX.y=.034+(VERTEX.y-.034)*(1.-eaten*.96);
			VERTEX.xz*=1.-eaten*.27;
		}else{
			float edge=mix(-.104,.105,eaten);
			float bite=edge+.008*sin(VERTEX.x*114.+eaten*17.);
			if(VERTEX.z<bite){
				VERTEX.z=mix(VERTEX.z,bite,.965);
				NORMAL=normalize(NORMAL+vec3(0.,.2,-1.5));
			}
		}
	}
}

void fragment(){
	if (UV.x>.5 && eaten>=.999)discard;
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.82;
}
