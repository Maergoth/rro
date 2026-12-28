// UV.x is the edible mask. UV.y distinguishes condensation, drinks,
// foam and garnish from the base ceramic and food. Keep object coordinates
// from before a bite so the pattern follows the serving through each pose.
uniform sampler2D meal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cut_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wet_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dish_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int meal_quality = 0;
#include "res://scripts/glass_reflection.gdshaderinc"
varying vec3 plated;
varying vec3 face;

void fragment() {
#ifdef DINING_PORTION
	if (UV.x>.5 && eaten>=.999) discard;
#endif
	int finish=int(UV.y+.5);
	bool cold=finish==1;
	bool liquid=finish==2;
	bool foam=finish==3;
	bool solid=(UV.x>.5 || finish==4) && !(foam || liquid);
	bool cut=finish==5 || finish==6;
	bool fish=finish==6;
	bool pastry=finish==7;
	bool vegetable=finish==8;
	bool glaze=finish==9;
	ALBEDO=COLOR.rgb;
	ROUGHNESS=solid || foam ? .84 : cold ? .33 : liquid ? .39 : .52;
	SPECULAR=solid || foam ? .1 : cold ? .36 : .23;
	if (finish==10) {
		ROUGHNESS=.255;
		SPECULAR=.34;
	}
	if (cut || glaze || vegetable) {
		ROUGHNESS=glaze ? .31 : vegetable ? .57 : fish ? .49 : .62;
		SPECULAR=glaze ? .34 : .22;
	}
	vec3 dx=dFdx(plated),dy=dFdy(plated);
	float dist=abs(PROJECTION_MATRIX[3].w)<.5 ? length(VERTEX) : 1600./(abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y);
	float fade=1.-smoothstep(.92,3.6,dist);
	if (meal_quality>0 && fade>.001) {
		vec3 axis=abs(face);
		bool top=axis.y>=max(axis.x,axis.z);
		vec3 u=!top && axis.x>axis.z ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
		vec3 v=top ? vec3(0.,0.,1.) : vec3(0.,-1.,0.);
		vec2 uv=vec2(dot(u,plated),dot(v,plated))*4.;
		vec2 du=vec2(dot(u,dx),dot(v,dx))*4.,dv=vec2(dot(u,dy),dot(v,dy))*4.;
		vec2 repeat_scale=fish ? vec2(.84,1.55) : cut ? vec2(1.31,1.12) : pastry ? vec2(1.34) : vec2(1.);
		uv*=repeat_scale;
		du*=repeat_scale;
		dv*=repeat_scale;
		vec4 relief=cut ? textureGrad(cut_map,uv,du,dv) : textureGrad(meal_map,uv,du,dv);
		float pores=relief.b-.51,beads=relief.a-.502;
		float gain=solid ? pores*.47 : foam ? beads*.54+pores*.28 :
			cold ? beads*.42 : liquid ? pores*.10+beads*.08 : pores*.069;
		if (cut) {
			gain=pores*.87;
			ALBEDO=mix(ALBEDO,vec3(1.,.74,.43),fade*relief.a*(fish ? .26 : .087));
		} else if (pastry) {
			gain=pores*.96+min(beads,0.)*.46;
		} else if (glaze) {
			gain=pores*.19;
		}
		ALBEDO*=1.+gain*fade;
		if (meal_quality>=2) {
			float weight=solid ? .53 : foam ? .37 : cold ? .28 : liquid ? .21 : .11;
			vec2 slope=relief.rg;
			if (vegetable) {
				slope=textureGrad(leaf_map,uv,du,dv).rg;
				weight=.32;
			} else if (foam || cold || liquid || glaze) {
				vec4 wet=textureGrad(wet_map,uv,du,dv);
				slope=(liquid || glaze) ? wet.ba : wet.rg;
			} else if (!solid) {
				slope=textureGrad(dish_map,uv,du,dv).rg;
			}
			slope=(slope*255.-128.)/127.;
			// Tray and menu previews rescale the same mesh. Preserve slope.
			mat3 basis=mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX);
			vec3 bump=normalize(basis*u)*slope.x+normalize(basis*v)*slope.y;
			NORMAL=normalize(NORMAL+weight*fade*(bump-dot(bump,NORMAL)*NORMAL));
		}
		if (meal_quality>=3) ROUGHNESS=clamp(ROUGHNESS-(cold ? beads*.23 : gain*.29)*fade,.22,1.);
	}
	if ((cold || liquid) && fade>0.) {
		// Matching highlights on the rail, table and in the bartender's hand.
		vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		vec3 tint=glass_reflection(ray,.039);
		ALBEDO=mix(ALBEDO,vec3(.93,.99,1.),tint*fade*(cold ? .70 : .58));
		ROUGHNESS=mix(ROUGHNESS,.17,fade*.87);
		SPECULAR=mix(SPECULAR,.56,fade);
	}
}
