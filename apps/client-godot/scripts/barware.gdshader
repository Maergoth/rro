shader_type spatial;
#include "res://scripts/glass_reflection.gdshaderinc"

uniform int detail = 0;
uniform sampler2D steel_page : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D oak_page : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D chilled_page : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 side;

void vertex() {
	local=VERTEX;
	side=NORMAL;
	vec3 paint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), paint));
	}
	COLOR.rgb = paint;
}

void fragment() {
	ALBEDO=COLOR.rgb;
	ROUGHNESS=UV.x;
	METALLIC=UV.y;
	SPECULAR=.54;
	bool glass=UV.x<.16;
	bool steel=UV.y>.45 && COLOR.b>.22;
	// Gold fittings keep a bright satin finish alongside brushed alloy.
	if (UV.y>.45 && !steel) METALLIC=.47;
	bool oak=UV.x>.45 && UV.x<.50 && UV.y<.1;
	float close=1.-smoothstep(2.9,6.,length(VERTEX));
	vec3 dx=dFdx(local),dy=dFdy(local);
	if (detail>0 && close>.001 && (steel || oak || (glass && detail>=2))) {
		vec3 axis=abs(side);
		bool top=axis.y>=max(axis.z,axis.x);
		vec3 u=!top && axis.x>axis.z ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
		vec3 v=top ? vec3(0.,0.,1.) : vec3(0.,-1.,0.);
		vec2 repeat_scale=oak ? vec2(1.32,2.6) : glass ? vec2(4.) : vec2(1.93,3.3);
		vec2 uv=vec2(dot(u,local),dot(v,local))*repeat_scale;
		vec2 du=vec2(dot(u,dx),dot(v,dx))*repeat_scale;
		vec2 dv=vec2(dot(u,dy),dot(v,dy))*repeat_scale;
		vec4 page=steel ? textureGrad(steel_page,uv,du,dv) :
			oak ? textureGrad(oak_page,uv,du,dv) : textureGrad(chilled_page,uv,du,dv);
		float grain=glass ? 0. : (page.b-.54)*close;
		ALBEDO*=1.+grain*(oak ? .65 : .23);
		if (detail>=2) {
			vec2 slope=(page.rg*255.-128.)/127.;
			mat3 pose=mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX);
			vec3 bump=normalize(pose*u)*slope.x+normalize(pose*v)*slope.y;
			NORMAL=normalize(NORMAL+close*(oak ? .39 : glass ? .085 : .144)*(bump-dot(bump,NORMAL)*NORMAL));
		}
		if (detail>=3) ROUGHNESS=clamp(ROUGHNESS-grain*.22,.095,.78);
	}
	if (glass || steel) {
		vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		vec3 tint=glass_reflection(ray,steel ? .13 : .008);
		if (glass) {
			SPECULAR=.73;
			ALBEDO*=.76+.24*smoothstep(.07,.19,local.y);
			ALBEDO=mix(ALBEDO,vec3(.93,.99,1.),tint*(OUTPUT_IS_SRGB ? .85 : .76)*close);
		} else {
			ALBEDO*=.83+tint*(.56+close*.65);
		}
	}
}
