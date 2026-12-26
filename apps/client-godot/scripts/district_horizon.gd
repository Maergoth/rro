extends RefCounted
## The outer skyline is purely local. Build compact instance buffers in the
## district preparation worker. No distant occupants, collisions, or visits.
const RANGE:=1030.
const PAGE:=8
const TINT:=["ad5c49","e7a158","809eb4","d6af89","f4d4a1","b56c50","d5a585","968a8e","ccc4a1","94aa9e"]
const Trees=preload("res://scripts/street_grove.gd")
const Parking=preload("res://scripts/public_parking.gd")
var tiles:Dictionary={}
var mask:Image
var texture:ImageTexture
var upload_pending:=false
var structures:=0
var groves:=0
var material:=ShaderMaterial.new()

# Same address hash as buildingAt in district-lots. Avoid allocating a string
# per lot. A borough's skyline stays stable across chunk loads and revisits.
static func _prefix(region:String) -> int:
	var h:=2166136261
	for ch in (region+"/").to_ascii_buffer():h=((h^ch)*16777619)&0xffffffff
	return h

static func lot_seed(prefix:int,lot:int) -> int:
	var h:=prefix
	for ch in str(lot).to_ascii_buffer():h=((h^ch)*16777619)&0xffffffff
	return h^(h>>16)

func _instance(k:Vector2i,point:Vector2,span:Vector3,tint:Color,floors:int) -> void:
	var page:=Vector3i(floori(float(k.x)/PAGE),floori(float(k.y)/PAGE),1 if floors==0 else 0)
	if not tiles.has(page):tiles[page]=PackedFloat32Array()
	var data:PackedFloat32Array=tiles[page]
	tiles.erase(page)
	data.append_array(PackedFloat32Array([span.x,0.,0.,point.x,0.,span.y,0.,span.y*.5,0.,0.,span.z,point.y,tint.r,tint.g,tint.b,float(floors)]))
	tiles[page]=data
	if floors>0:structures+=1
	else:groves+=1

func prepare(region:String,roads,places:Array) -> void:
	var prefix:=_prefix(region)
	var reserved:={}
	var cells:Vector2i=roads.cells
	if cells.x<=0 or cells.y<=0:return
	for p in places:
		if p.has("parkingLot"):reserved[Vector2(p.parkingLot.x,p.parkingLot.z)]=true
		var k:=Vector2i((Vector2(p.x,p.z)/40.).floor())
		var origin:=Vector2(k)*40.
		var shape:String=p.get("parcelShape","single")
		var center:=Vector2(p.x,p.z)
		var span:=Vector2(7.,7.)
		match p.kind:
			"restaurant":
				shape=p.get("shopShape","single")
				var area:=Parking.envelope(p)
				span=Vector2(float(p.get("buildWidth",24)),float(p.get("buildHeight",16)))*.5
				span=span.clamp(Vector2(3,3),area.size)
				center=Vector2(area.get_center().x,p.z+p.facing*(3.38-span.y*.5))
			"fishing","dealer","fuel","clinic":
				shape="block"
				center=origin+Vector2(20.,14.)
				span=Vector2(11.,7.) if p.kind=="fishing" else Vector2(24.,9.)
			"home":
				if shape in ["wide","block","corner"]:
					center.x=origin.x+20.
					span.x=18.
				if shape in ["deep","block"]:
					center.y=origin.y+20.
					span.y=19.
			_:continue
		for x in [10.,30.]:
			for z in [10.,30.]:
				var point:=origin+Vector2(x,z)
				var a:bool=point.x==p.x
				var b:bool=point.y==p.z
				if a and b or shape=="block" or shape=="deep" and a or shape=="wide" and b or shape=="corner" and (a or b):
					reserved[point]=true
		var levels:=maxi(1,int(p.get("stories",1)))
		_instance(k,center,Vector3(span.x,levels*3.02+.53,span.y),Color(TINT[int(p.get("style",0))%10]),levels)
	var dims:=Vector2(cells)*40.
	for z in cells.y:
		for x in cells.x:
			var k:=Vector2i(x,z)
			var zone:String=roads.at(k)
			if zone in ["W","X","Y"]:continue
			var sides:int=roads.sides_at(k)
			for j in 4:
				var point:=Vector2(x*40+10+20*(j%2),z*40+10+20*(j>>1))
				if reserved.has(point) or roads.water(point):continue
				var seed_id:=lot_seed(prefix,x*2+(j%2)+(2*z+(j>>1))*cells.x*2)
				var distance:float=(point/dims-Vector2.ONE*.5).length()
				var limit:=94 if distance<.21 else 62 if distance<.42 else 23
				if zone=="P" or not sides&(1 if j<2 else 4) or seed_id%100>=limit:
					var h:=4.+float(seed_id%32)*.064
					var leaf:=Color(Trees.PALETTES[seed_id%3][1+seed_id%3])
					_instance(k,point,Vector3(h*.9,h,h*.84),leaf,0)
					continue
				var floors:=3+(seed_id>>8)%3 if limit==94 else 1 if limit==23 else 1+(seed_id>>8)%2
				var style:=(seed_id>>16)%10
				var business:=style==9
				point.x+=(2.78 if business else .16)*(1 if j%2==0 else -1)
				_instance(k,point,Vector3(12.28 if business else 6.68,floors*3.02+.53,6.76),Color(TINT[style]),floors)

func install(parent:Node3D,roads,paint:ShaderMaterial) -> void:
	if tiles.is_empty():return
	var cells:Vector2i=roads.cells
	mask=Image.create(cells.x,cells.y,false,Image.FORMAT_R8)
	texture=ImageTexture.create_from_image(mask)
	material.shader=preload("res://scripts/district_horizon.gdshader")
	material.set_shader_parameter("detail",texture)
	for key in ["sun","horizon","day","cloud","visibility_km"]:material.set_shader_parameter(key,paint.get_shader_parameter(key))
	var house:BoxMesh=BoxMesh.new()
	house.subdivide_height=1
	var tree:=SphereMesh.new()
	tree.radial_segments=7
	tree.rings=4
	for key:Vector3i in tiles:
		var buffer:PackedFloat32Array=tiles[key]
		var mesh:=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.use_custom_data=true
		if key.z==0:mesh.mesh=house
		else:mesh.mesh=tree
		mesh.instance_count=buffer.size()>>4
		mesh.buffer=buffer
		var batch:=MultiMeshInstance3D.new()
		batch.multimesh=mesh
		batch.material_override=material
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		batch.visibility_range_end=RANGE+PAGE*30.
		parent.add_child(batch)
	tiles.clear()

func detail(key:Vector2i,on:bool) -> void:
	if not mask or not Rect2i(Vector2i.ZERO,mask.get_size()).has_point(key):return
	if (mask.get_pixelv(key).r>.5)==on:return
	mask.set_pixelv(key,Color.WHITE if on else Color.BLACK)
	# One transfer for a batch of active blocks, including a street reparent.
	if not upload_pending:
		upload_pending=true
		_upload.call_deferred()

func _upload() -> void:
	upload_pending=false
	if texture and mask:texture.update(mask)
