extends RefCounted
## Different finish IDs share a draw. Store the pages as linear arrays so
## mip levels cannot bleed into another material. No per-frame callbacks.
const ACTOR:=0
const TRIM:=1
const YARD:=2
const SETS:=[
	["threads","locks","pores"],
	["steel","rubber","leather","timber","woven","coat","resin"],
	["glazed","rock","sand","brick","leaf","bark","woven","plaster"]
]
static var arrays:Dictionary={}
static var tracked:Dictionary={}
static var since_prune:=0

static func current(group:int) -> Texture2DArray:
	return arrays[group].get_ref() if arrays.has(group) else null

# Street preparation can decode images off the scene thread. Only the
# main thread uses the texture cache, uploads or touches live materials.
static func decode(id:String) -> Image:
	var img:=Image.new()
	var file:="res://models/relief-"+id+".bin"
	if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(file))!=OK:
		push_warning("Cannot decode "+file)
		return null
	return img

# The scratch dictionaries belong to one preparation job, never to the
# process. Keep native RGB8 and RGBA8 mip generation in their original order.
static func read_pages(group:int,decoded:Dictionary={},details:Dictionary={}) -> Array[Image]:
	var layers:Array[Image]=[]
	for id:String in SETS[group]:
		if decoded.has(id):
			layers.append(decoded[id])
			continue
		var img:Image=details[id].duplicate() if details.has(id) else decode(id)
		if not img:return []
		if img.has_mipmaps():img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		decoded[id]=img
		layers.append(img)
	return layers

static func acquire(group:int,prepared:Array[Image]=[]) -> Texture2DArray:
	var pages:=current(group)
	if pages:return pages
	var layers:=prepared if prepared else read_pages(group)
	if layers.size()!=SETS[group].size():return null
	pages=Texture2DArray.new()
	if pages.create_from_images(layers)!=OK:return null
	arrays[group]=weakref(pages)
	return pages

static func apply(mat:ShaderMaterial,group:int,video:Dictionary) -> void:
	var active:=int(video.get("surfaces",2))>=2 and (group!=ACTOR or int(video.get("characters",2))>=2)
	var pages:=acquire(group) if active else null
	mat.set_shader_parameter("normal_pages",pages)
	mat.set_shader_parameter("has_normals",pages!=null)

# Small rigid service props have no UV channel. Triplanar projection
# stays on the object and preserves the native vertex-color material.
static func bind_solid(mat:StandardMaterial3D,page:String) -> void:
	mat.uv1_triplanar=true
	mat.uv1_scale=Vector3.ONE*(1.8 if page=="timber" else 3.6)
	mat.normal_scale=.17 if page in ["glazed","steel","resin"] else .36
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	bind(mat,page)

static func configure(mat:Material,group:Variant,video:Dictionary) -> void:
	if group is String:
		var solid:=mat as StandardMaterial3D
		var image:Texture2D
		if int(video.get("surfaces",2))>=2:
			var relief:=preload("surface_relief.gd").new()
			relief.root="res://models/"
			image=relief.load_map(group)
		solid.normal_enabled=image!=null
		solid.normal_texture=image
		return
	apply(mat,group,video)

static func bind(mat:Material,group:Variant) -> void:
	tracked[mat.get_instance_id()]=[weakref(mat),group]
	since_prune+=1
	if since_prune>=256:prune()
	configure(mat,group,Engine.get_meta("rro_video",{}))

static func prune() -> void:
	for id in tracked.keys():
		if not tracked[id][0].get_ref():tracked.erase(id)
	since_prune=0

static func refresh(video:Dictionary) -> void:
	prune()
	for entry:Array in tracked.values():configure(entry[0].get_ref(),entry[1],video)

# Derivatives of the position and the actual sampling UVs form a cotangent
# frame, including mirrored or nonuniformly scaled pieces and skinned cloth.
# Projected or collapsed UVs must never produce an unbounded normal.
const FRAME:="""
uniform sampler2DArray normal_pages : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normals=false;

vec3 mapped_normal(vec3 n,vec3 vx,vec3 vy,vec2 dx,vec2 dy,vec2 encoded,float strength){
	vec3 a=cross(vy,n),b=cross(n,vx);
	vec3 u=a*dx.x+b*dy.x,v=a*dx.y+b*dy.y;
	float scale=inversesqrt(max(1e-20,max(dot(u,u),dot(v,v))));
	vec2 slope=(encoded*255.-128.)/127.;
	float orientation=sign(dot(vx,a));
	return normalize(n+(u*slope.x+v*slope.y)*(orientation*strength*scale));
}
"""
