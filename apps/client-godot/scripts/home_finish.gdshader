shader_type spatial;

// One draw for a complete piece. UV stores a finish ID and grain direction
// per solid. Object-space projection keeps the fibres attached to moving parts.
uniform int quality = 0;
uniform sampler2D timber : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D woven : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D honed : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glazed : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 point;
varying vec3 axis;
varying flat int kind;
varying flat float upright;

void vertex() {
	point = VERTEX;
	axis = NORMAL;
	kind = int(UV.x + .5);
	upright = UV.y;
}

void fragment() {
	vec3 base = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		base = mix(base / 12.92, pow((base + .055) / 1.055, vec3(2.4)), step(vec3(.04045),base));
	}
	vec3 dx = dFdx(point), dy = dFdy(point);
	float dist = abs(PROJECTION_MATRIX[3].w)<.5 ? length(VERTEX) : 1600./(abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y);
	float fade = 1.-smoothstep(2.8,8.,dist);
	float rough = kind==1 ? .74 : kind==2 ? .39 : kind==3 ? .92 : kind==4 ? .35 : kind==5 ? .52 : .63;
	float cavity=0.;
	if (quality>0 && fade>.001 && kind>0) {
		vec3 n = abs(axis);
		bool top = n.y>max(n.x,n.z);
		bool end = !top && n.x>n.z;
		vec3 u = end ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
		vec3 v = top ? vec3(0.,0.,1.) : vec3(0.,-1.,0.);
		if (kind==1 && upright>.5 && !top) {
			vec3 temp=u;
			u=v;
			v=temp;
		}
		// A 384 px page repeats at least 1.34 times per metre, even on
		// a broad tabletop. A second slower octave breaks up repetition.
		vec2 f = kind==1 ? vec2(1.48,1.96) : kind==2 ? vec2(2.1,3.8) : kind==3 ? vec2(3.78) : vec2(1.4);
		vec2 uv=vec2(dot(point,u),dot(point,v))*f;
		vec2 du=vec2(dot(dx,u),dot(dx,v))*f;
		vec2 dv=vec2(dot(dy,u),dot(dy,v))*f;
		vec3 detail;
		float contrast;
		float strength;
		if (kind==1) {
			detail=textureGrad(timber,uv,du,dv).rgb;
			contrast=.49;
			strength=.34;
			if (quality>=3) {
				vec2 broad=vec2(.65,.44);
				float grain=textureGrad(timber,uv*broad+.23,du*broad,dv*broad).b-.55;
				base*=1.+grain*vec3(.32,.36,.39)*fade;
			}
		} else if (kind==2) {
			detail=textureGrad(steel,uv,du,dv).rgb;
			contrast=.23;
			strength=.13;
		} else if (kind==3) {
			detail=textureGrad(woven,uv,du,dv).rgb;
			contrast=.61;
			strength=.51;
		} else {
			detail=kind==5 ? textureGrad(honed,uv,du,dv).rgb : textureGrad(glazed,uv,du,dv).rgb;
			contrast=.19;
			strength=kind==5?.26:.14;
			if (kind==5) {
				float vein=1.-smoothstep(.0,.043,abs(detail.b-.49));
				base*=1.-vec3(.11,.13,.14)*vein*fade;
			}
		}
		float grain=(detail.b-.55)*fade;
		if (kind==1 || kind==3) cavity=max(-grain,0.)*.23;
		base*=1.+grain*contrast;
		rough-=grain*.21;
		if (quality>=2) {
			vec2 slope=(detail.rg-vec2(128./255.))*2.;
			vec3 bump=mat3(VIEW_MATRIX)*(normalize(mat3(MODEL_MATRIX)*u)*slope.x+normalize(mat3(MODEL_MATRIX)*v)*slope.y);
			NORMAL=normalize(NORMAL+(bump-NORMAL*dot(bump,NORMAL))*strength*fade);
		}
	}
	ALBEDO=base;
	AO=1.-cavity;
	ROUGHNESS=clamp(rough,.28,1.);
	METALLIC=kind==2 ? .46 : 0.;
	SPECULAR=kind==3 ? .08 : kind==1 ? .16 : kind==2 || kind==4 ? .46 : .27;
}
