extends RefCounted
## A single set of detail maps for the visible district, grounds editor and
## restaurant views. A material keeps the pages alive, a dismissed view does not.
const ROOT:="res://runtime3d/data/"
const PAGES:=["lawn","paving","asphalt","gravel"]
const BYTES:=5592404 # 1024² through 1², four bytes per texel
const BASE_BYTES:=1024*1024*4
const FLOOR:={"grass":0,"stone":1,"gravel":3,"timber":4,"tile":5,"slate":6,"sand":7,"brick":8}
const WOOD:=4
const GLAZE:=5
const ROCK:=6
const METAL:=9
const WATER:=10
const JET:=11
const FOUNTAIN:=12
const LEAVES:=13
const BARK:=14
const FABRIC:=15
const CLEAR:=-2
const LAMP:=-3
# Static parts carry the shader's finish byte alongside their six-digit
# pigment. Use swatch() when the finish is chosen at runtime. Untagged
# paint uses the default fine plaster, regardless of the pigment.
class Tag:
	const LAWN:="08"
	const PAVING:="10"
	const ASPHALT:="18"
	const GRAVEL:="20"
	const WOOD:="28"
	const TILE:="30"
	const SLATE:="38"
	const SAND:="40"
	const BRICK:="48"
	const METAL:="50"
	const BARK:="78"
	const FABRIC:="80"
	const CLEAR:="87"
	const LAMP:="00"
	# Dedicated equipment responses in commute_surface.gdshader.
	const ENAMEL:="d1"
	const BRUSHED:="d2"
	const RUBBER:="d3"
	const DISPLAY:="d4"
	const MOULDING:="d5"
const Normals=preload("res://runtime3d/normal_pages.gd")
class Library:
	var pages:=Texture2DArray.new()
	var timber:Texture2D
	var metal:Texture2D

static var shared:WeakRef
static var tracked:Dictionary={}

# The street batch already uses alpha 0 for lamps and .6 to 1 for interiors,
# canals and opaque objects. Reserve exact byte values in the unused range.
static func tagged(color:Color,finish:int) -> Color:
	if finish==LAMP:return Color(color,0.)
	return Color(color,.53 if finish==CLEAR else (finish+1)*8./255.)

# An eight-digit swatch keeps its finish byte in the existing block cache.
# Use this when parts share paint but have different physical surfaces.
static func swatch(pigment:String,finish:int) -> String:
	return tagged(Color(pigment),finish).to_html()

static func current() -> Library:
	return shared.get_ref() if shared else null

# Safe to run on the street preparation worker. Upload on the main thread
# only after the caller confirms that the player still needs this street.
static func decode_page(bytes:PackedByteArray) -> Image:
	if bytes.size()!=BASE_BYTES and bytes.size()!=BYTES:return null
	var page:=Image.create_from_data(1024,1024,bytes.size()==BYTES,Image.FORMAT_RGBA8,bytes)
	if not page.has_mipmaps() and page.generate_mipmaps()!=OK:return null
	return page

static func read_pages() -> Array[Image]:
	var images:Array[Image]=[]
	for key in PAGES:
		var bytes:=FileAccess.get_file_as_bytes(ROOT+"outdoor-"+key+".bin")
		var page:=decode_page(bytes)
		if not page:
			push_error("Invalid outdoor detail page "+key)
			return []
		images.append(page)
	return images

static func upload(images:Array[Image],details:Dictionary={}) -> Library:
	var maps:=Library.new()
	if images.size()!=PAGES.size() or maps.pages.create_from_images(images)!=OK:return null
	var relief:=preload("res://runtime3d/surface_relief.gd").new()
	relief.root=ROOT
	maps.timber=relief.load_map("timber",details.get("timber"))
	maps.metal=relief.load_map("steel",details.get("steel"))
	if not maps.timber or not maps.metal:return null
	shared=weakref(maps)
	return maps

static func apply(mat:ShaderMaterial,quality:int,prepared:Array[Image]=[],details:Dictionary={}) -> void:
	var maps:=current() if quality>0 else null
	if quality>0 and not maps:maps=upload(prepared if prepared else read_pages(),details)
	mat.set_meta(&"outdoor_library",maps)
	Normals.apply(mat,Normals.YARD,{"surfaces":quality if maps else 0})
	mat.set_shader_parameter("detail_level",quality if maps else 0)
	mat.set_shader_parameter("outdoor_maps",maps.pages if maps else null)
	mat.set_shader_parameter("wood_map",maps.timber if maps else null)
	mat.set_shader_parameter("metal_map",maps.metal if maps else null)

static func bind(mat:ShaderMaterial,prepared:Array[Image]=[],details:Dictionary={}) -> void:
	var id:=mat.get_instance_id()
	if tracked.has(id):return
	tracked[id]=weakref(mat)
	if tracked.size()>32:prune()
	apply(mat,int(Engine.get_meta("rro_video",{}).get("surfaces",2)),prepared,details)

static func prune() -> void:
	for id in tracked.keys():
		if not tracked[id].get_ref():tracked.erase(id)

static func refresh(quality:int) -> void:
	prune()
	for ref:WeakRef in tracked.values():apply(ref.get_ref(),quality)
