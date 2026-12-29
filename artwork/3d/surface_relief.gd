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
var _programs:Dictionary={}
static var _shared:Dictionary={}
var _maps := {}
var _pigments := {}
var _board_base := {}
var _room_paints:Array[WeakRef]=[]
var _room_from_world:=Transform3D.IDENTITY
var _footprint:ImageTexture
const Furniture = preload("furniture_finish.gd")
const Steel = preload("brushed_steel.gd")
var props:=preload("world_finish.gd").new()

# Detail type, fine tint, normal strength, relief depth in millimetres,
# roughness. Lacquer and polished floors get very little actual relief.
const FLOOR := {
	"sealed-concrete": ["plaster",.24,.46,1.4,.73],
	"quarry-tile": ["clay",.28,.84,4.0,.63],
	"white-hex": ["glazed",.12,.81,3.2,.44],
	"slate-tile": ["rock",.14,.62,1.8,.84],
	"oak-plank": ["timber",.28,.63,2.8,.50],
	"walnut-plank": ["timber",.34,.60,2.8,.50],
	"terrazzo": ["honed",.14,.54,1.7,.42],
	"pattern-cement": ["plaster",.18,.58,2.0,.62],
	"commercial-vinyl": ["resin",.16,.42,1.1,.57],
	"rubber-kitchen": ["rubber",.33,.90,4.0,.86],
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

# Only shader source variants are identical between floors. The materials,
# wall footprint and world transform still belong to the individual room.
func share_programs(bank:Dictionary) -> void:
	_programs=bank
	_shaders=bank.get_or_add(level,{})

func refresh(quality: int) -> void:
	if level == quality:return
	level=quality
	_materials.clear()
	_shaders=_programs.get_or_add(level,{}) if _programs else {}
	if level == 0:_maps.clear()
	props.refresh(self)
	for entry in _meshes:
		var mesh: Mesh=entry[0].get_ref()
		if mesh:_apply(mesh,entry[1],entry[2],entry[3])
	_prune()

func _prune() -> void:
	_meshes=_meshes.filter(func(row):return row[0].get_ref()!=null)
	_room_paints=_room_paints.filter(func(row):return row.get_ref()!=null)

# Hold one tiny contact mask per room. The two channels describe the two
# wall directions, so a panel only receives shade from a crossing wall.
# A clear border keeps a perimeter wall from shading an entire yard.
static func footprint(size:Vector2,spans:Dictionary) -> Image:
	var bounds:=Vector2i((size*4.).round())+Vector2i(3,3)
	var bytes:=PackedByteArray()
	bytes.resize(bounds.x*bounds.y*2)
	for at:Vector2i in spans:
		var span:Dictionary=spans[at]
		if span.open or at.x<0 or at.y<0 or at.x>bounds.x-3 or at.y>bounds.y-3:continue
		var horizontal:bool=span.axis.x!=0
		var stride:=2 if horizontal else bounds.x*2
		var offset:=((at.y+1)*bounds.x+at.x+1)*2+int(not horizontal)
		var gain:=100 if span.glass else 255
		for i in range(offset-stride,offset+stride+1,stride):
			bytes[i]=maxi(bytes[i],gain)
	return Image.create_from_data(bounds.x,bounds.y,false,Image.FORMAT_RG8,bytes)

func place_walls(size:Vector2,spans:Dictionary) -> void:
	var image:=footprint(size,spans)
	if not _footprint:_footprint=ImageTexture.create_from_image(image)
	elif _footprint.get_size()==Vector2(image.get_size()):_footprint.update(image)
	else:_footprint.set_image(image)

func align_room(frame:Transform3D) -> void:
	var inverse:=frame.affine_inverse()
	if _room_from_world.is_equal_approx(inverse):return
	_room_from_world=inverse
	for ref in _room_paints:
		var paint:ShaderMaterial=ref.get_ref()
		if paint:paint.set_shader_parameter("room_from_world",inverse)

func bind_room(paint:ShaderMaterial) -> void:
	if not _footprint:place_walls(Vector2.ZERO,{})
	_room_paints.append(weakref(paint))
	paint.set_shader_parameter("room_from_world",_room_from_world)
	paint.set_shader_parameter("wall_footprint",_footprint)

func track(mesh: Mesh, surface: int, name: String, original: Material) -> void:
	if _meshes.size()%64==63:_prune()
	_meshes.append([weakref(mesh), surface, name, original])
	_apply(mesh,surface,name,original)

func load_map(name: String,prepared:Image=null) -> Texture2D:
	# Pigments are also used on Low. Keep them across detail switches and
	# release all of them when the last room using this library goes away.
	var cache:=_pigments if name.ends_with("-color") else _maps
	if not cache.has(name):
		var path := root+"relief-"+name+".bin"
		var active:Texture2D=_shared[path].get_ref() if _shared.has(path) else null
		if active:
			cache[name]=active
			return active
		var img:=prepared
		if not img:
			img=Image.new()
			if not FileAccess.file_exists(path) or img.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:
				push_warning("Missing surface data for "+name)
				cache[name]=null
				return null
			img.generate_mipmaps()
		cache[name]=ImageTexture.create_from_image(img)
		_shared[path]=weakref(cache[name])
	return cache[name]

func _apply(mesh: Mesh, i: int, name: String, plain: Material) -> void:
	var board:=name in ["oak-plank","walnut-plank","slate-tile"]
	if level == 0:
		# Keep the same grain and joints even with relief disabled.
		if board:
			if not _board_base.has(name):
				var bare:=ShaderMaterial.new()
				bare.resource_name=plain.resource_name
				if not _shaders.has("boards"):
					var program:=Shader.new()
					program.code="shader_type spatial;\n#define FLAT_BOARDS\n"+CODE
					_shaders.boards=program
				bare.shader=_shaders.boards
				bare.set_shader_parameter("finish",FLOOR[name][4])
				bind_room(bare)
				_board_base[name]=bare
				_boards(bare,name)
			plain=_board_base[name]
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
		bind_room(paint)
		paint.resource_name=plain.resource_name
		if wall:
			paint.set_shader_parameter("alloy",plain.resource_name=="Alloy")
			paint.set_shader_parameter("metal",plain.get_shader_parameter("metal"))
			paint.set_shader_parameter("vertical_grain",style[0]=="timber")
		else:
			paint.set_shader_parameter("albedo_tex",plain.albedo_texture)
			# The source sheets crop through some rows. Align the repeat
			# to complete courses of tile instead of introducing half tiles.
			var rect:=Vector4(0,0,1,1)
			match name:
				"quarry-tile": rect=Vector4(110,107,142,141)/364.
				"white-hex": rect=Vector4(9,22,336,292)/364.
				"rubber-kitchen": rect=Vector4(34,30,298,299)/364.
			paint.set_shader_parameter("uv_rect",rect)
			paint.set_shader_parameter("quarry",name=="quarry-tile")
			var repeat:=Vector2(2,2)
			match name:
				"quarry-tile":repeat=Vector2(5,5)
				"rubber-kitchen","white-hex":repeat=Vector2(2.4,2.4)
			paint.set_shader_parameter("tiles_per_metre",repeat)
			if board:_boards(paint,name)
		paint.set_shader_parameter("detail_tex",detail)
		if level>1:paint.set_shader_parameter("height_tex",relief)
		paint.set_shader_parameter("tint",style[1])
		paint.set_shader_parameter("strength",style[2])
		paint.set_shader_parameter("depth_m",style[3]*.001)
		paint.set_shader_parameter("finish",style[4])
		_materials[key]=paint
	mesh.surface_set_material(i,_materials[key])

func _boards(paint:ShaderMaterial,name:String) -> void:
	# Albedo and relief share the same full-length strips, including the
	# low preset where only the colour texture is needed.
	paint.set_shader_parameter("albedo_tex",load_map(name+"-color"))
	if name=="slate-tile":
		paint.set_shader_parameter("slate",true)
		paint.set_shader_parameter("tiles_per_metre",Vector2(2,2))
		paint.set_shader_parameter("uv_rect",Vector4(9,9,400,400)/1254.)
		return
	paint.set_shader_parameter("uv_rect",Vector4(12,12,1000,144)/1024.)
	paint.set_shader_parameter("boards",6)
	paint.set_shader_parameter("tiles_per_metre",Vector2(.81,8. if name=="oak-plank" else 6.))

const ROOM := """
uniform mat4 room_from_world = mat4(1.0);
uniform sampler2D wall_footprint : hint_default_black, filter_linear, repeat_disable;
varying vec4 room_point;

// Coordinates are in the floor plan's metres, including when the entire
// room is fitted to a rotated lot or moved up to another storey.
float contact_shade(bool wall) {
	vec2 uv=(room_point.xz*4.+1.5)/vec2(textureSize(wall_footprint,0));
	vec2 edges=texture(wall_footprint,uv).rg;
	float joint=wall?mix(edges.x,edges.y,room_point.w):max(edges.x,edges.y);
	float base=wall?1.-smoothstep(.0,.23,abs(room_point.y)):0.;
	return min(.40,.32*joint*joint+.23*base);
}
"""

const CODE := """
render_mode cull_disabled;
"""+ROOM+"""
#ifdef IS_WALL
"""+Steel.CODE+"""
uniform float metal;
uniform bool vertical_grain;
#else
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int boards = 0;
uniform bool slate;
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
	mat4 local_model=room_from_world*MODEL_MATRIX;
	vec3 p=(local_model*vec4(VERTEX,1.0)).xyz;
	vec3 horizontal=abs(normalize(local_model[0].xyz));
	room_point=vec4(p,horizontal.x);
#ifdef IS_WALL
	steel_grade=steel_pigment(COLOR.rgb);
	// The same partition may be authored from either side of a cell.
	vec3 u=horizontal;
	vec3 v=vec3(0.0,-1.0,0.0);
	if(vertical_grain){ u=v; v=horizontal; }
#else
	vec3 u=vec3(1.0,0.0,0.0);
	vec3 v=vec3(0.0,0.0,1.0);
#endif
	coords=vec2(dot(p,u),dot(p,v))*tiles_per_metre;
	mat3 frame=mat3(VIEW_MATRIX)*transpose(mat3(room_from_world));
	dir_u=normalize(frame*u);
	dir_v=normalize(frame*v);
}

vec2 tile(vec2 uv,vec4 rect) {
	return rect.xy+fract(uv)*rect.zw;
}

#ifdef USE_PARALLAX
// Walk from the top of the height field toward its base. Interpolate the
// first intersection and cap grazing angles at a few millimetres. Explicit
// LOD keeps the seven dependent reads cheap and stable across UV seams.
vec2 displaced(vec2 uv,vec2 slope,float lod,vec4 rect) {
	float delta=1.0/7.0;
	float last=1.0-textureLod(height_tex,tile(uv,rect),lod).b;
	for(int i=1;i<=7;i++) {
		float t=float(i)*delta;
		float gap=1.0-t-textureLod(height_tex,tile(uv-slope*t,rect),lod).b;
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
	vec4 rect=uv_rect;
	vec2 dx=dFdx(uv);
	vec2 dy=dFdy(uv);
	float grain=1.;
	vec3 plane=cross(dir_u,dir_v);
#ifdef IS_WALL
	// A shared corner normal can make a half-metre flat wall look rounded.
	// Use the geometric plane on flush faces, retaining moulding bevels.
	vec3 flat_face=cross(dFdx(VERTEX),dFdy(VERTEX));
	if(abs(dot(flat_face,plane))>.9999*length(flat_face)){
		NORMAL=plane*sign(dot(plane,VIEW));
	}
#else
	// A change of grain only occurs underneath a staggered joint. Take
	// derivatives before shifting the rows to keep mip LOD stable.
	if(boards>0 || slate){
		if(!slate)uv.x+=floor(uv.y)*.381966;
		float seed=fract(dot(floor(uv),vec2(.4341,.6763)));
		if(slate){
			float pick=floor(9.*seed);
			rect.xy+=vec2(mod(pick,3.),floor(pick/3.))/3.;
		} else {
			rect.y+=floor(seed*float(boards))*168./1024.;
		}
		vec2 edge=abs(fract(uv+.5)-.5)/tiles_per_metre;
		vec2 footprint=(abs(dx)+abs(dy))/tiles_per_metre;
		float joint=min(edge.x,edge.y);
		float aa=clamp((edge.x<edge.y?footprint.x:footprint.y)*.52,.00018,.035);
		float cut=slate?.002:.0012;
		float groove=1.-smoothstep(cut-aa,cut+aa,joint);
		float lip=1.-smoothstep(cut,cut*3.,joint);
		grain=(.96+.08*fract(seed*13.59))*(1.+(.125*lip-(slate?.43:.65)*groove)*min(1.,1.67*cut/aa));
	}
#endif
	dx*=rect.zw;
	dy*=rect.zw;
	float facing=abs(dot(NORMAL,plane));
	// Use projected pixel size for overhead cameras, which stay far away even
	// at maximum zoom. A room at map scale needs no height-field search.
	float dist=abs(PROJECTION_MATRIX[3].w)<.5?length(VERTEX):1800.0/(abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y);
	float weight=smoothstep(.70,.95,facing)*(1.0-smoothstep(2.6,8.5,dist));
#ifdef USE_PARALLAX
	if(weight>.005){
		vec2 slope=vec2(dot(VIEW,dir_u),dot(VIEW,dir_v))/max(.28,abs(dot(NORMAL,VIEW)));
		vec2 pixels=vec2(textureSize(height_tex,0));
		float lod=max(0.0,.5*log2(max(dot(dx*pixels,dx*pixels),dot(dy*pixels,dy*pixels))+0.001));
		vec2 moved=displaced(uv,slope*(depth_m*weight)*tiles_per_metre,lod,rect);
#ifndef IS_WALL
		// Never wrap a displaced sample onto the opposite end of the plank.
		if(boards>0 || slate)moved=clamp(moved,floor(uv)+.0001,floor(uv)+.9999);
#endif
		uv=moved;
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
	vec3 base=textureGrad(albedo_tex,tile(uv,rect),dx,dy).rgb*grain;
	if(quarry){base*=.94+.12*fract(dot(floor(uv),vec2(.377,.679)));}
#ifdef FLAT_BOARDS
	vec3 fine=vec3(.5,.5,.55);
#else
	vec2 pitch=vec2(6.3)/tiles_per_metre;
	vec3 fine=textureGrad(detail_tex,uv*pitch,dx*pitch/rect.zw,dy*pitch/rect.zw).rgb;
#endif
#endif
	float polish=weight*(fine.b-.55);
#ifdef USE_NORMALS
#ifdef IS_WALL
	vec3 relief=fine;
	if(steel_grade>0)relief.rg=mix(vec2(128./255.),relief.rg,steel_grade==2?.18:.4);
#else
	vec3 relief=textureGrad(height_tex,tile(uv,rect),dx,dy).rgb;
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
#ifdef IS_WALL
	AO=1.-contact_shade(true);
	bool porous=finish>=.54 && steel_grade==0;
	SPECULAR=porous?.12:.5;
	if(porous) ROUGHNESS=max(.76,ROUGHNESS);
	polish_steel(steel_grade,polish,METALLIC,ROUGHNESS);
	EMISSION=steel_bounce(steel_grade,VERTEX,NORMAL,VIEW,INV_VIEW_MATRIX);
#else
	AO=1.-contact_shade(false);
#endif
	AO_LIGHT_AFFECT=.32;
}
"""
