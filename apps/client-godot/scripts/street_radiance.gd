extends RefCounted
## One low frequency light field per district. Cache the colour and elevation
## of the actual streamed facades, tree crowns and roofs. The district shader
## gathers the visible sky and first diffuse bounce from the same field on GL
## and Vulkan. No readback, local lights, or extra meshes per building.
const LAYER:=1<<14
const CAST_ONLY:=1<<13
const PAGE:=64
const SPAN:=40.
const GRID:=10 # The active ring extends four blocks each way.
const SIZE:=PAGE*GRID
const PITCH:=SPAN/PAGE
const UNIT:=AABB(-Vector3.ONE*.5,Vector3.ONE)
const EMPTY:=Color(0.,0.,0.,0.) # Premultiplied mips need zero radiance in empty texels.
const META:=&"street_reflectors"

var map:Image
var texture:ImageTexture
var pages:Dictionary={}
var dirty:=false
var last_upload:=0

static func caster(model:Node3D) -> void:
	if model is GeometryInstance3D:model.layers|=CAST_ONLY
	for part:GeometryInstance3D in model.find_children("*","GeometryInstance3D",true,false):
		part.layers|=CAST_ONLY

# Use the source transforms before the batches are uploaded. Only large
# surfaces influence indirect light. Sills, railings, posts and smaller
# details still cast their actual silhouettes into the directional maps.
static func register(display:MultiMeshInstance3D,rows:Array,foliage:=false) -> void:
	register_sources(display,sources(rows,foliage))

static func register_sources(display:MultiMeshInstance3D,reflectors:Array) -> void:
	display.layers|=LAYER
	if reflectors:display.set_meta(META,reflectors)

static func sources(rows:Array,foliage:=false) -> Array:
	var reflectors:Array=[]
	for row in rows:
		var pose:Transform3D=row[0]
		if pose.origin.y<.29:continue
		var basis:=pose.basis
		if basis.x.length_squared()*basis.z.length_squared()<.38:continue
		var tone:Color=Color(row[1]) if row[1] is String else (row[1] as Color).linear_to_srgb()
		if tone.a<.02 or (tone.a>.55 and tone.a<.8):continue
		var volume:=pose*UNIT
		if foliage:volume=volume.grow(-.12)
		reflectors.append([volume,tone,foliage])
	return reflectors

func setup() -> void:
	map=Image.create(SIZE,SIZE,true,Image.FORMAT_RGBA8)
	map.fill(EMPTY)
	texture=ImageTexture.create_from_image(map)

static func offset(key:Vector2i) -> Vector2i:
	return Vector2i(posmod(key.x,GRID),posmod(key.y,GRID))*PAGE

func capture(block:Node3D,key:Vector2i) -> void:
	paint_page(key,take_reflectors(block))

static func take_reflectors(block:Node3D,placement:=Transform3D.IDENTITY) -> Array:
	var rows:Array=[]
	for draw:MultiMeshInstance3D in block.find_children("*","MultiMeshInstance3D",true,false):
		if not draw.has_meta(META):continue
		var frame:=draw.transform
		var parent:=draw.get_parent()
		while parent!=block:
			if parent is Node3D:frame=parent.transform*frame
			parent=parent.get_parent()
		frame=placement*frame
		for row in draw.get_meta(META):
			var volume:AABB=frame*row[0]
			# Encode average canopy porosity so a tree needn't behave like
			# a solid brick wall, even when sampled at the coarsest mip.
			var height:float=(volume.end.y-placement.origin.y)*(.44 if row[2] else 1.)
			rows.append([height,volume,row[1],placement.origin.y])
		draw.remove_meta(META)
	return rows

func paint_page(key:Vector2i,rows:Array,levels:Image=null) -> void:
	var origin:=offset(key)
	pages[origin]=key
	var page:=Rect2i(origin,Vector2i.ONE*PAGE)
	map.fill_rect(page,EMPTY)
	if levels:levels.fill_rect(page,Color.BLACK)
	rows.sort_custom(func(a,b):return a[0]<b[0])
	for row in rows:
		var volume:AABB=row[1]
		var base:=Vector2(volume.position.x,volume.position.z)-Vector2(key)*SPAN
		var end:=base+Vector2(volume.size.x,volume.size.z)
		var lo:=origin+Vector2i((base/PITCH).round())
		var hi:=origin+Vector2i((end/PITCH).round())
		var rect:=Rect2i(lo,(hi-lo).max(Vector2i.ONE)).intersection(page)
		if not rect.has_area():continue
		# Premultiply by projected height so mips at an edge preserve hue.
		# A rational curve leaves enough precision for both shrubs and towers.
		var weight:float=row[0]/(row[0]+5.)
		map.fill_rect(rect,Color(row[2]*weight,weight))
		if levels:levels.fill_rect(rect.grow(1).intersection(page),Color(row[3],0.,0.))
	dirty=true

func upload(now:int,active:Dictionary) -> void:
	if (not dirty and pages.size()<=active.size()) or (last_upload>0 and now-last_upload<180):return
	# A turn, fast travel or a removed building can retire a page before
	# another block claims its slot. Don't project the old roof on clear land.
	for origin:Vector2i in pages.keys():
		if active.has(pages[origin]):continue
		map.fill_rect(Rect2i(origin,Vector2i.ONE*PAGE),EMPTY)
		pages.erase(origin)
		dirty=true
	if not dirty:return
	map.generate_mipmaps()
	texture.update(map)
	last_upload=now
	dirty=false
