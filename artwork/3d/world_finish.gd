extends RefCounted
## Share one finish per material across held gear, utilities and prop models.
## Dyes stay local to each character, even when two rigs use a cached mesh.

# Repeats per metre, height tint, normal strength, roughness, metalness.
const PROFILES:={
	"leather":[Vector2(2.9,2.9),.32,.36,.8,0.],
	"paper":[Vector2(2.65,2.65),.21,.17,.92,0.],
	"rubber":[Vector2(2.4,2.4),.27,.34,.88,0.],
	"cork":[Vector2(2.2,2.2),.44,.36,.93,0.],
	"rind":[Vector2(2.6,2.6),.28,.26,.78,0.],
	"rock":[Vector2(1.6,1.6),.35,.45,.89,0.],
	"timber":[Vector2(1.64,2.25),.5,.34,.78,0.],
	"steel":[Vector2(2.4,3.9),.29,.15,.39,.46],
	"woven":[Vector2(4.8,4.8),.57,.44,.91,0.],
	"plaster":[Vector2(2.8,2.8),.24,.23,.87,0.],
	"glazed":[Vector2(2.,2.),.17,.13,.37,0.],
	"clay":[Vector2(1.85,1.85),.39,.31,.83,0.]
}
const DYES:=["Dye_Primary","Dye_Trim"]
var _program:Shader
var _shared:Dictionary={}
var _dyed:Array[WeakRef]=[]

static func profile(id:String,material:String) -> String:
	if material=="Alloy":return "steel"
	if material=="Glaze":return "glazed"
	if material in DYES:return "woven"
	match id:
		"manager-service-clipboard","chef-forged-knife","cook-fish-turner","map-heritage","map-natural":return "timber"
		"server-cork-tray":return "cork"
		"resource-produce":return "rind"
		"economy-nonslip-shoes","dish-steam-gauntlets":return "rubber"
		"owner-leather-ledger","chef-tasting-spoon-wallet","cook-bottle-holster":return "leather"
		"compression-service-shoes","dish-deliming-pouch","cook-chainmail-cut-glove",\
			"cook-pan-seasoning-wipe","host-bus-tub-harness","resource-labor","incident-cleanup":return "woven"
		"manager-floor-plan-folio","manager-recovery-cards","owner-tasting-notebook","owner-networking-cards",\
			"owner-market-scout-pass","server-waterproof-order-pad","host-reservation-book","host-guest-activity-pack",\
			"service-ticket","service-check","inspection","map-license","shift-tips","street-fair-week":return "paper"
		"utility-drain","chef-diamond-sharpening-strip","map-sanitation-infrastructure":return "rock"
		"utility-ventilation","map-industrial":return "steel"
	return "glazed"

static func prepare_cloth(state:GLTFState) -> void:
	# Skinning happens before the shader runs. Bake the cloth coordinates
	# once on the relaxed pose so sleeves keep their grain when arms bend.
	for part in state.meshes:
		var mesh:ImporterMesh=part.mesh
		for i in mesh.get_surface_count():
			var label:=mesh.get_surface_material(i).resource_name
			if label not in DYES and label not in ["Alloy","Glaze"]:continue
			var arrays:=mesh.get_surface_arrays(i)
			if arrays[Mesh.ARRAY_TEX_UV]!=null:continue
			var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var uv:=PackedVector2Array()
			uv.resize(points.size())
			for j in points.size():
				var p:=points[j]
				uv[j]=Vector2(p.x-.49*p.z,-p.y+.16*p.z)
			arrays[Mesh.ARRAY_TEX_UV]=uv

static func _bind(paint:ShaderMaterial,pages) -> void:
	var map:Texture2D=pages.load_map(paint.get_meta("page")) if pages.level>0 else null
	paint.set_shader_parameter("detail_map",map)
	paint.set_shader_parameter("detail_level",pages.level if map else 0)

func refresh(pages) -> void:
	for paint in _shared.values():_bind(paint,pages)
	_dyed=_dyed.filter(func(ref):return ref.get_ref()!=null)
	for ref in _dyed:_bind(ref.get_ref(),pages)

func material(pages,id:String,source:StandardMaterial3D,skinned:=false) -> ShaderMaterial:
	var label:=source.resource_name
	var page:=profile(id,label)
	var dyeable:=label in DYES
	var key:=page+"/"+label+("/rig" if skinned else "")
	if dyeable:key+="/"+source.albedo_color.to_html()
	if _shared.has(key):return _shared[key]
	if not _program:
		_program=Shader.new()
		_program.code=CODE
	var style:Array=PROFILES[page]
	var paint:=ShaderMaterial.new()
	paint.shader=_program
	paint.resource_name=label
	paint.set_meta("page",page)
	paint.set_shader_parameter("pitch",style[0])
	paint.set_shader_parameter("response",Vector4(style[1],style[2],style[3],style[4]))
	paint.set_shader_parameter("dyeable",dyeable)
	paint.set_shader_parameter("rest_uv",skinned or dyeable)
	if dyeable:paint.set_shader_parameter("fabric_tint",source.albedo_color)
	_bind(paint,pages)
	_shared[key]=paint
	return paint

func dye(part:MeshInstance3D,i:int,source:ShaderMaterial,tint:Color) -> void:
	var paint:=part.get_surface_override_material(i) as ShaderMaterial
	if not paint or paint.shader!=_program:
		paint=source.duplicate() as ShaderMaterial
		part.set_surface_override_material(i,paint)
		if _dyed.size()%64==63:_dyed=_dyed.filter(func(ref):return ref.get_ref()!=null)
		_dyed.append(weakref(paint))
	paint.set_shader_parameter("fabric_tint",tint)

const CODE:="""
shader_type spatial;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int detail_level;
uniform vec2 pitch;
uniform vec4 response;
uniform bool dyeable;
uniform bool rest_uv;
uniform vec4 fabric_tint : source_color = vec4(1.0);
varying vec3 point;
varying vec3 axis;
void vertex(){
	point=VERTEX;
	axis=NORMAL;
}
void fragment(){
	vec3 base=max(COLOR.rgb,vec3(0.));
	if(dyeable)base=fabric_tint.rgb;
	else if(OUTPUT_IS_SRGB)base=mix(base*12.92,1.055*pow(base,vec3(1./2.4))-.055,step(vec3(.0031308),base));
	float rough=response.z;
	float cavity=0.;
	float distance_m=abs(PROJECTION_MATRIX[3].w)<.5?length(VERTEX):1800./(abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y);
	float fade=1.-smoothstep(1.8,5.4,distance_m);
	if(detail_level>0){
		vec3 a=abs(axis);
		bool top=a.y>max(a.x,a.z);
		bool end=!top && a.z<a.x;
		vec2 tex=(rest_uv?UV:vec2(end?point.z:point.x,top?point.z:-point.y))*pitch;
		// Differentiate the continuous coordinates before choosing a face.
		vec3 x=dFdx(point),y=dFdy(point);
		vec2 dx=(rest_uv?dFdx(UV):vec2(end?x.z:x.x,top?x.z:-x.y))*pitch;
		vec2 dy=(rest_uv?dFdy(UV):vec2(end?y.z:y.x,top?y.z:-y.y))*pitch;
		vec3 vx=dFdx(VERTEX),vy=dFdy(VERTEX);
		if(fade>.001){
			vec3 detail=textureGrad(detail_map,tex,dx,dy).rgb;
			float relief=(detail.b-.55)*fade;
			if(response.z>.7)cavity=max(-relief,0.)*response.x*.42;
			base*=1.+response.x*relief;
			rough-=.18*relief;
			if(detail_level>=2){
				// Tangents follow the animated silhouette without rebuilding
				// the mesh or attaching a second layer to every worn item.
				vec3 h=cross(vy,NORMAL),v=cross(NORMAL,vx);
				vec3 u=h*dx.x+v*dy.x,w=h*dx.y+v*dy.y;
				float norm=inversesqrt(max(1e-14,max(dot(u,u),dot(w,w))));
				vec2 slope=(detail.rg-vec2(128./255.))*2.;
				NORMAL=normalize(NORMAL+(u*slope.x+w*slope.y)*sign(dot(vx,h))*norm*response.y*fade);
			}
		}
	}
	ALBEDO=base;
	AO=1.-cavity;
	METALLIC=response.w;
	ROUGHNESS=clamp(rough,.29,1.);
	SPECULAR=response.z<.5?.46:.12;
}
"""
