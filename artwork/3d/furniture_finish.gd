extends RefCounted
## Furniture has no UV channel. Each authored solid has a constant pigment
## from tools/art/studio.mjs, even when several solids share one draw call.
## Pick a finish once per vertex and project in model space so the grain
## stays on a chair as it slides out and turns with rotated counters.
const Steel = preload("brushed_steel.gd")

static func create(library, dining: bool, original: ShaderMaterial) -> ShaderMaterial:
	if not library._shaders.has("furniture"):
		var shader:=Shader.new()
		shader.code="shader_type spatial;\n"+("#define NORMALS\n" if library.level>=2 else "")+Steel.CODE+CODE
		library._shaders.furniture=shader
	var paint:=ShaderMaterial.new()
	paint.shader=library._shaders.furniture
	paint.resource_name=original.resource_name
	paint.set_shader_parameter("dining",dining)
	paint.set_shader_parameter("alloy",original.resource_name=="Alloy")
	paint.set_shader_parameter("worktop",original.resource_name=="Worktop")
	paint.set_shader_parameter("metal",original.get_shader_parameter("metal"))
	paint.set_shader_parameter("finish",original.get_shader_parameter("finish"))
	for kind in ["timber","woven","steel","glazed","honed","resin"]:
		var map: Texture2D=library.load_map(kind)
		if not map:return original
		paint.set_shader_parameter(kind,map)
	return paint

const CODE := """
uniform bool dining;
uniform float metal;
uniform float finish;
uniform sampler2D timber : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D woven : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D honed : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D resin : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glazed : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 pos;
varying vec3 axis_normal;
varying flat int kind;

void vertex(){
	pos=VERTEX;
	axis_normal=NORMAL;
	vec3 rgb=clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
	steel_grade=steel_pigment(rgb);
	vec3 swatch=255.0*mix(rgb*12.92,1.055*pow(rgb,vec3(1.0/2.4))-.055,step(vec3(.0031308),rgb));
	// Keep plating, plant leaves, produce, displays and button colors intact.
	// The tolerance covers byte quantization of the imported linear colors.
	kind=0;
	if(worktop){
		COLOR.rgb=worktop_linear(rgb);
		// Bar cabinetry and hot counters share a vertex-color mesh.
		// Reflections can be disabled independently of the brushed finish.
		ivec3 code=ivec3(round(255.*rgb));
		if(code==ivec3(98,56,45) || code==ivec3(159,83,52))kind=1;
		else if(steel_swatch(rgb)>0 || code==ivec3(232,176,91) || code==ivec3(255,220,138))kind=2;
		else if(code==ivec3(34,99,106))kind=5;
	}else if(alloy || distance(swatch,vec3(58.,65.,73.))<6.0)kind=2;
	else if(distance(swatch,vec3(114.,64.,42.))<6.0 ||
		distance(swatch,vec3(195.,136.,78.))<6.0 ||
		distance(swatch,vec3(223.,171.,120.))<6.0 ||
		distance(swatch,vec3(185.,138.,81.))<6.0)kind=1;
	else if(distance(swatch,vec3(250.,233.,210.))<6.0 ||
		distance(swatch,vec3(14.,99.,78.))<8.0)kind=4;
	else if(dining && (swatch.g>swatch.r*1.08 || swatch.b>swatch.g*1.12 ||
		distance(swatch,vec3(181.,64.,49.))<6.0 || distance(swatch,vec3(248.,227.,184.))<6.0 ||
		distance(swatch,vec3(151.,80.,51.))<6.0))kind=3;
	else if(!dining && (distance(swatch,vec3(181.,64.,49.))<6.0 ||
		distance(swatch,vec3(21.,117.,122.))<8.0))kind=5;
}

void fragment(){
	vec3 base=max(COLOR.rgb,vec3(0.0));
	if(OUTPUT_IS_SRGB){
		base=mix(base*12.92,1.055*pow(base,vec3(1.0/2.4))-.055,step(vec3(.0031308),base));
	}
	vec3 dx=dFdx(pos),dy=dFdy(pos);
	vec3 n=abs(normalize(axis_normal));
	bool top=n.y>max(n.x,n.z);
	bool end=!top && n.x>n.z;
	vec3 u=end?vec3(0.,0.,1.):vec3(1.,0.,0.);
	vec3 v=top?vec3(0.,0.,1.):vec3(0.,-1.,0.);
	float distance_m=abs(PROJECTION_MATRIX[3].w)<.5?length(VERTEX):1800./(abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y);
	float visibility=1.-smoothstep(2.4,6.0,distance_m);
	// Keep the broad response after the small grain has faded out. Brass
	// fittings and glazed accents retain a highlight across the dining room.
	float matte=kind==1?.74:kind==2?(alloy?.36:.44):kind==3?.9:kind==4?.52:kind==5?.37:finish;
	float cavity=0.;
	float grain=0.;
	if(visibility>.001){
		// Only turn the timber on narrow upright pieces. A wide tabletop
		// keeps its grain aligned with the front edge.
		if(kind==1 && dining && !top && pos.y<.68){ vec3 old=u; u=v; v=old; }
		vec2 freq=vec2(2.0,2.0);
		if(kind==1)freq=vec2(1.34,1.73);
		if(kind==2)freq=vec2(2.2,3.9);
		if(kind==3)freq=vec2(4.8);
		vec2 uv=vec2(dot(pos,u),dot(pos,v))*freq;
		vec2 du=vec2(dot(dx,u),dot(dx,v))*freq;
		vec2 dv=vec2(dot(dy,u),dot(dy,v))*freq;
		vec3 data;
		float strength;
		float tint;
		if(kind==1){
			data=textureGrad(timber,uv,du,dv).rgb;
			vec2 f=vec2(.72,.39);
			float rings=textureGrad(timber,uv*f+.28,du*f,dv*f).b-.55;
			base*=1.+rings*vec3(.31,.38,.42)*visibility;
			strength=.36;tint=.46;
		}else if(kind==2){
			data=textureGrad(steel,uv,du,dv).rgb;
			strength=.21;tint=.34;
			if(steel_grade>0){
				// Keep the fine directional milling in the highlight without
				// turning a broad panel's reflected image into rippled water.
				grain=(data.b-.53)*visibility;
				strength=steel_grade==2?.045:.105;
				tint=steel_grade==2?.11:.23;
			}
		}else if(kind==3){
			data=textureGrad(woven,uv,du,dv).rgb;
			strength=.57;tint=.51;
		}else{
			if(kind==4)data=textureGrad(honed,uv,du,dv).rgb;
			else if(kind==0)data=textureGrad(resin,uv,du,dv).rgb;
			else data=textureGrad(glazed,uv,du,dv).rgb;
			strength=kind==4?.26:.12;tint=kind==0?.06:.13;
			if(kind==4){
				// Veins are pigment below the polish, not etched grooves.
				float vein=1.-smoothstep(.0,.038,abs(data.b-.49));
				base*=1.-vec3(.10,.12,.13)*vein*visibility;
			}
		}
		float fleck=(data.b-.55)*visibility;
		base*=1.+fleck*tint;
		matte-=fleck*.19;
		if(kind==1 || kind==3)cavity=max(-fleck,0.)*.23;
#ifdef NORMALS
		vec2 grad=(data.rg-vec2(128./255.))*2.;
		mat3 basis=mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX);
		vec3 slope=normalize(basis*u)*grad.x+normalize(basis*v)*grad.y;
		NORMAL=normalize(NORMAL+(slope-NORMAL*dot(slope,NORMAL))*strength*visibility);
#endif
	}
	ALBEDO=base;
	AO=1.-cavity;
	METALLIC=kind==2?max(.46,metal):metal;
	bool porous=kind==1 || kind==3 || (kind==0 && dining && !alloy && steel_grade==0);
	ROUGHNESS=clamp(matte,porous?.72:.25,1.);
	SPECULAR=porous?.16:kind==4?.27:.46;
	polish_steel(steel_grade,grain,METALLIC,ROUGHNESS);
	EMISSION=steel_bounce(steel_grade,VERTEX,NORMAL,VIEW,INV_VIEW_MATRIX);
}
"""
