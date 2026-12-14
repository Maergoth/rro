extends RefCounted
## Reuse the extracted albedo and physical wall geometry. A packed linear
## map supplies the surface direction in RG and the local height in B.
## Each room keeps a single live material per finish, even when the GLB
## template cache evicts the first cell of a very large restaurant.
var root: String
var level := -1
var _meshes: Array = []
var _materials := {}
var _shaders := {}
var _maps := {}
const Furniture = preload("furniture_finish.gd")

# Detail type, fine tint, normal strength, relief depth in millimetres,
# roughness. Lacquer and polished floors get very little actual relief.
const FLOOR := {
	"sealed-concrete": ["plaster",.24,.46,1.4,.73],
	"quarry-tile": ["clay",.28,.84,4.0,.63],
	"white-hex": ["glazed",.12,.81,3.2,.44],
	"slate-tile": ["clay",.32,.70,2.9,.71],
	"oak-plank": ["timber",.28,.63,2.8,.50],
	"walnut-plank": ["timber",.34,.60,2.8,.50],
	"terrazzo": ["glazed",.14,.54,1.7,.42],
	"pattern-cement": ["plaster",.18,.58,2.0,.62],
	"commercial-vinyl": ["glazed",.16,.42,1.1,.57],
	"rubber-kitchen": ["woven",.33,.90,4.0,.86],
	"entry-mat": ["woven",.34,.76,3.9,.95],
	"outdoor-paver": ["clay",.30,.83,4.6,.75],
}
const WALL := {
	"wall-painted-plaster-": ["plaster",.23,.43,1.6,.75],
	"wall-subway-tile-": ["glazed",.18,.29,.8,.41],
	"wall-exposed-brick-": ["clay",.72,.94,3.7,.80],
	"wall-oak-panel-": ["timber",.38,.57,2.3,.56],
	"wall-glass-partition-": ["glazed",.09,.17,.3,.38],
	"wall-stainless-kitchen-": ["steel",.30,.26,.6,.34],
}

func refresh(quality: int) -> void:
	if level == quality:return
	level=quality
	_materials.clear()
	_shaders.clear()
	if level == 0:_maps.clear()
	for entry in _meshes:
		var mesh: Mesh=entry[0].get_ref()
		if mesh:_apply(mesh,entry[1],entry[2],entry[3])
	_prune()

func _prune() -> void:
	_meshes=_meshes.filter(func(row):return row[0].get_ref()!=null)

func track(mesh: Mesh, surface: int, name: String, original: Material) -> void:
	if _meshes.size()%64==63:_prune()
	_meshes.append([weakref(mesh), surface, name, original])
	_apply(mesh,surface,name,original)

func load_map(name: String) -> Texture2D:
	if not _maps.has(name):
		var path := root+"relief-"+name+".bin"
		var img:=Image.new()
		if not FileAccess.file_exists(path) or img.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:
			push_warning("Missing surface data for "+name)
			_maps[name]=null
			return null
		img.generate_mipmaps()
		_maps[name]=ImageTexture.create_from_image(img)
	return _maps[name]

func _apply(mesh: Mesh, i: int, name: String, plain: Material) -> void:
	if level == 0:
		mesh.surface_set_material(i,plain)
		return
	if name.begins_with("furniture-"):
		var label:=name+"/"+plain.resource_name
		if not _materials.has(label):
			_materials[label]=Furniture.create(self,name=="furniture-Dining",plain)
		mesh.surface_set_material(i,_materials[label])
		return
	var wall:=name.begins_with("wall-")
	var finish:=name
	if wall:
		for prefix: String in WALL:
			if name.begins_with(prefix):
				finish=prefix
				break
	var key:=finish+plain.resource_name
	if not _materials.has(key):
		var style: Array = WALL.get(finish,[]) if wall else FLOOR.get(finish,[])
		if style.is_empty():return
		if plain.resource_name=="Alloy":style=WALL["wall-stainless-kitchen-"]
		var detail:=load_map(style[0])
		var relief:=detail if wall or level==1 else load_map(name)
		if not detail or not relief:
			mesh.surface_set_material(i,plain)
			return
		if not _shaders.has(wall):
			var shader:=Shader.new()
			var flags:="\n#define IS_WALL\n" if wall else "\n"
			if level>1:flags+="#define USE_NORMALS\n"
			if level>2:flags+="#define USE_PARALLAX\n"
			shader.code="shader_type spatial;"+flags+CODE
			_shaders[wall]=shader
		var paint:=ShaderMaterial.new()
		paint.shader=_shaders[wall]
		paint.resource_name=plain.resource_name
		if wall:
			paint.set_shader_parameter("metal",plain.get_shader_parameter("metal"))
			paint.set_shader_parameter("vertical_grain",style[0]=="timber")
		else:
			paint.set_shader_parameter("albedo_tex",plain.albedo_texture)
			# The source sheets crop through some rows. Align the repeat
			# to complete courses of tile instead of introducing half tiles.
			var rect:=Vector4(0,0,1,1)
			match name:
				"oak-plank": rect=Vector4(0,53,364,262)/364.
				"walnut-plank": rect=Vector4(0,70,364,242)/364.
				"quarry-tile": rect=Vector4(110,107,142,141)/364.
				"white-hex": rect=Vector4(9,22,336,292)/364.
				"rubber-kitchen": rect=Vector4(34,30,298,299)/364.
			paint.set_shader_parameter("uv_rect",rect)
			paint.set_shader_parameter("timber",name.ends_with("-plank"))
			paint.set_shader_parameter("quarry",name=="quarry-tile")
			var repeat:=Vector2(2,2)
			match name:
				"oak-plank","walnut-plank":repeat=Vector2(1.,2.)
				"quarry-tile":repeat=Vector2(5,5)
				"rubber-kitchen","white-hex":repeat=Vector2(2.4,2.4)
			paint.set_shader_parameter("tiles_per_metre",repeat)
		paint.set_shader_parameter("detail_tex",detail)
		if level>1:paint.set_shader_parameter("height_tex",relief)
		paint.set_shader_parameter("tint",style[1])
		paint.set_shader_parameter("strength",style[2])
		paint.set_shader_parameter("depth_m",style[3]*.001)
		paint.set_shader_parameter("finish",style[4])
		_materials[key]=paint
	mesh.surface_set_material(i,_materials[key])

const CODE := """
render_mode cull_disabled;
#ifdef IS_WALL
uniform float metal;
uniform bool vertical_grain;
#else
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool timber;
uniform bool quarry;
#endif
uniform vec4 uv_rect = vec4(0.0,0.0,1.0,1.0);
uniform vec2 tiles_per_metre = vec2(1.4);
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;
#ifdef USE_NORMALS
uniform sampler2D height_tex : filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform float tint;
uniform float strength;
uniform float depth_m;
uniform float finish;
varying vec2 coords;
varying vec3 dir_u;
varying vec3 dir_v;

void vertex() {
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
#ifdef IS_WALL
	vec3 u=normalize(MODEL_MATRIX[0].xyz);
	vec3 v=vec3(0.0,-1.0,0.0);
	if(vertical_grain){ u=v; v=normalize(MODEL_MATRIX[0].xyz); }
#else
	vec3 u=vec3(1.0,0.0,0.0);
	vec3 v=vec3(0.0,0.0,1.0);
#endif
	coords=vec2(dot(p,u),dot(p,v))*tiles_per_metre;
	dir_u=(VIEW_MATRIX*vec4(u,0.)).xyz;
	dir_v=(VIEW_MATRIX*vec4(v,0.)).xyz;
}

vec2 tile(vec2 uv) {
	return uv_rect.xy+fract(uv)*uv_rect.zw;
}

#ifdef USE_PARALLAX
// Walk from the top of the height field toward its base. Interpolate the
// first intersection and cap grazing angles at a few millimetres. Explicit
// LOD keeps the seven dependent reads cheap and stable across UV seams.
vec2 displaced(vec2 uv,vec2 slope,float lod) {
	float delta=1.0/7.0;
	float last=1.0-textureLod(height_tex,tile(uv),lod).b;
	for(int i=1;i<=7;i++) {
		float t=float(i)*delta;
		float gap=1.0-t-textureLod(height_tex,tile(uv-slope*t),lod).b;
		if(gap<=0.0){
			return uv-slope*(t-delta*clamp(-gap/max(last-gap,.0001),0.0,1.0));
		}
		last=gap;
	}
	return uv-slope;
}
#endif

void fragment(){
	vec2 uv=coords;
	vec2 dx=dFdx(uv)*uv_rect.zw;
	vec2 dy=dFdy(uv)*uv_rect.zw;
	vec3 plane=cross(dir_u,dir_v);
#ifdef IS_WALL
	// A shared corner normal can make a half-metre flat wall look rounded.
	// Use the geometric plane on flush faces, retaining moulding bevels.
	vec3 flat_face=cross(dFdx(VERTEX),dFdy(VERTEX));
	if(abs(dot(flat_face,plane))>.9999*length(flat_face)){
		NORMAL=plane*sign(dot(plane,VIEW));
	}
#else
	// Each repeat spans whole boards. Stagger their end joints down the room.
	if(timber){ uv.x+=floor(uv.y)*.381966; }
#endif
	float facing=abs(dot(NORMAL,plane));
	// Use projected pixel size for overhead cameras, which stay far away even
	// at maximum zoom. A room at map scale needs no height-field search.
	float dist=abs(PROJECTION_MATRIX[3].w)<.5?length(VERTEX):1800.0/(abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y);
	float weight=smoothstep(.70,.95,facing)*(1.0-smoothstep(2.6,8.5,dist));
#ifdef USE_PARALLAX
	if(weight>.005){
		vec2 slope=vec2(dot(VIEW,dir_u),dot(VIEW,dir_v))/max(.28,abs(dot(NORMAL,VIEW)));
		float lod=max(0.0,.5*log2(max(dot(dx,dx),dot(dy,dy))*132496.0+0.001));
		uv=displaced(uv,slope*(depth_m*weight)*tiles_per_metre,lod);
	}
#endif
#ifdef IS_WALL
	vec3 base=max(COLOR.rgb,vec3(0.0));
	if(OUTPUT_IS_SRGB){
		base=mix(base*12.92,1.055*pow(base,vec3(1.0/2.4))-.055,step(vec3(.0031308),base));
	}
	METALLIC=metal;
	vec3 fine=textureGrad(detail_tex,uv,dx,dy).rgb;
#else
	vec3 base=textureGrad(albedo_tex,tile(uv),dx,dy).rgb;
	if(quarry){base*=.94+.12*fract(dot(floor(uv),vec2(.377,.679)));}
	vec2 pitch=vec2(6.3)/tiles_per_metre;
	vec3 fine=textureGrad(detail_tex,uv*pitch,dx*pitch/uv_rect.zw,dy*pitch/uv_rect.zw).rgb;
#endif
	float polish=weight*(fine.b-.55);
#ifdef USE_NORMALS
#ifdef IS_WALL
	vec3 relief=fine;
#else
	vec3 relief=textureGrad(height_tex,tile(uv),dx,dy).rgb;
#endif
	vec2 n=(relief.rg-vec2(128.0/255.0))*2.0;
#ifndef IS_WALL
	n+=(fine.rg-vec2(128.0/255.0))*.5;
	base*=1.0-.14*weight*(1.0-smoothstep(.16,.55,relief.b));
#endif
	NORMAL=normalize(NORMAL+(dir_u*n.x+dir_v*n.y)*strength*weight);
#endif
	ALBEDO=base*(1.0+tint*polish);
	ROUGHNESS=clamp(finish-.16*polish,.25,1.0);
}
"""
