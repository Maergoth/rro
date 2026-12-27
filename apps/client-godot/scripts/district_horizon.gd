extends RefCounted
## The outer skyline is purely local. Build compact instance buffers in the
## district preparation worker. No distant occupants, collisions, or visits.
const RANGE:=1030.
const PAGE:=8 # one 64-bit coverage mask per page
const TINT:=["ad5c49","e7a158","809eb4","d6af89","f4d4a1","b56c50","d5a585","968a8e","ccc4a1","94aa9e"]
const Trees=preload("res://scripts/street_grove.gd")
const Parking=preload("res://scripts/public_parking.gd")
var tiles:Dictionary={}
var mask:Image
var pending_pages:Dictionary={}
var upload_pending:=false
var structures:=0
var groves:=0
var material:=ShaderMaterial.new()
var range_basis:=Basis.IDENTITY
static var crown:Mesh

# A detailed cell no longer needs any of its skyline vertices, even in
# reflections. Keep the immutable worker buffer so dropping a streamed
# block restores the exact same transforms, colours and draw order.
class HorizonPage:
	var source:=PackedFloat32Array()
	var cells:=PackedInt64Array()
	var occupied:=0
	var covered:=0
	var applied:=0
	var bounds:=AABB()
	var batch:MultiMeshInstance3D

	func append(bit:int,point:Vector2,span:Vector3,tint:Color,floors:int) -> void:
		var box:=AABB(Vector3(point.x-span.x*.5,0.,point.y-span.z*.5),span)
		bounds=box if not occupied else bounds.merge(box)
		occupied|=bit
		cells.append(bit)
		source.append_array(PackedFloat32Array([span.x,0.,0.,point.x,0.,span.y,0.,span.y*.5,0.,0.,span.z,point.y,tint.r,tint.g,tint.b,float(floors)]))

	func visible_rows() -> PackedFloat32Array:
		if not covered:return source
		var result:=PackedFloat32Array()
		if covered==occupied:return result
		var start:=0
		for i in cells.size():
			if not (cells[i]&covered):continue
			if i>start:result.append_array(source.slice(start<<4,i<<4))
			start=i+1
		if start<cells.size():result.append_array(source.slice(start<<4))
		return result

	func apply() -> void:
		if covered==applied or not is_instance_valid(batch):return
		applied=covered
		var stream:=visible_rows()
		var count:=stream.size()>>4
		var mesh:=batch.multimesh
		if count:
			# MultiMesh keeps its original allocation. Only the compact
			# prefix is submitted. Its custom bounds exclude unused rows.
			if covered:stream.resize(source.size())
			mesh.buffer=stream
		mesh.visible_instance_count=count
		batch.visible=count>0

static func _cell_bit(k:Vector2i) -> int:
	return 1<<((k.y%PAGE)*PAGE+k.x%PAGE)

# This shader reads only position and normal. The procedural sphere duplicates
# the UV seam and every pole for textured objects and emits two rings of
# zero-area triangles. Weld only bit-identical position/normal pairs.
static func tree_mesh() -> Mesh:
	if crown:return crown
	var sphere:=SphereMesh.new()
	sphere.radial_segments=7
	sphere.rings=4
	var src:=sphere.get_mesh_arrays()
	var positions:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var indices:=PackedInt32Array()
	var ids:=PackedInt32Array()
	for i in src[Mesh.ARRAY_VERTEX].size():
		var vertex:Vector3=src[Mesh.ARRAY_VERTEX][i]
		var normal:Vector3=src[Mesh.ARRAY_NORMAL][i]
		var at:=positions.find(vertex)
		if at<0 or normals[at]!=normal:
			at=positions.size()
			positions.append(vertex)
			normals.append(normal)
		ids.append(at)
	var order:PackedInt32Array=src[Mesh.ARRAY_INDEX]
	for i in range(0,order.size(),3):
		var a:=ids[order[i]]
		var b:=ids[order[i+1]]
		var c:=ids[order[i+2]]
		if a!=b and b!=c and a!=c:indices.append_array([a,b,c])
	# Aim at the centre of each existing octahedral encoding bin. Encoding
	# decoded normals on the bin boundary can shift them by one unit.
	var encoded:=normals.duplicate()
	for i in normals.size():
		var uv:=(normals[i].octahedron_encode()*65535.).round()+Vector2(.5,.5)
		encoded[i]=Vector3.octahedron_decode(uv.min(Vector2.ONE*65535.)/65535.)
	var dst:=[]
	dst.resize(Mesh.ARRAY_MAX)
	dst[Mesh.ARRAY_VERTEX]=positions
	dst[Mesh.ARRAY_NORMAL]=encoded
	dst[Mesh.ARRAY_INDEX]=indices
	var compact:=ArrayMesh.new()
	compact.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,dst)
	var check:=compact.surface_get_arrays(0)
	# A different importer or future encoding must never change the image.
	if check[Mesh.ARRAY_VERTEX]==positions and check[Mesh.ARRAY_NORMAL]==normals:
		crown=compact
	else:
		crown=sphere
	return crown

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

func _instance(point:Vector2,span:Vector3,tint:Color,floors:int) -> void:
	# As in the original vertex pass, use the actual footprint centre.
	var k:=Vector2i((point/40.).floor())
	var key:=Vector3i(k.x>>3,k.y>>3,1 if floors==0 else 0)
	if not tiles.has(key):tiles[key]=HorizonPage.new()
	tiles[key].append(_cell_bit(k),point,span,tint,floors)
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
		_instance(center,Vector3(span.x,levels*3.02+.53,span.y),Color(TINT[int(p.get("style",0))%10]),levels)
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
					_instance(point,Vector3(h*.9,h,h*.84),leaf,0)
					continue
				var floors:=3+(seed_id>>8)%3 if limit==94 else 1 if limit==23 else 1+(seed_id>>8)%2
				var style:=(seed_id>>16)%10
				var business:=style==9
				point.x+=(2.78 if business else .16)*(1 if j%2==0 else -1)
				_instance(point,Vector3(12.28 if business else 6.68,floors*3.02+.53,6.76),Color(TINT[style]),floors)

func install(parent:Node3D,roads,paint:ShaderMaterial) -> void:
	if tiles.is_empty():return
	var cells:Vector2i=roads.cells
	mask=Image.create(cells.x,cells.y,false,Image.FORMAT_R8)
	material.shader=preload("res://scripts/district_horizon.gdshader")
	for key in ["sun","horizon","day","cloud","visibility_km"]:material.set_shader_parameter(key,paint.get_shader_parameter(key))
	var house:BoxMesh=BoxMesh.new()
	house.subdivide_height=1
	var tree:=tree_mesh()
	for key:Vector3i in tiles:
		var page:HorizonPage=tiles[key]
		var mesh:=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.use_custom_data=true
		if key.z==0:mesh.mesh=house
		else:mesh.mesh=tree
		mesh.instance_count=page.cells.size()
		mesh.buffer=page.source
		var batch:=MultiMeshInstance3D.new()
		page.batch=batch
		batch.multimesh=mesh
		# Cover the tree deformation at the very edge of the frustum.
		batch.custom_aabb=page.bounds.grow(.25 if key.z else .001)
		batch.material_override=material
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		parent.add_child(batch)
	update_range(parent.transform.basis)

func update_range(frame:Basis) -> void:
	range_basis=frame
	if not mask:return
	# The per-camera vertex shader rejects centres beyond the weather
	# distance plus 45 m. If even the closest possible centre is outside,
	# the engine can skip this page entirely, including in reflections.
	# Transform all bounds when a street is fitted to an interior frame.
	var limit:=float(material.get_shader_parameter("visibility_km"))*1000.+45.
	var transform:=Transform3D(frame,Vector3.ZERO)
	for page:HorizonPage in tiles.values():
		var span:Vector3=(transform*page.batch.custom_aabb).size
		page.batch.visibility_range_end=minf(RANGE+PAGE*30.,limit+span.length()*.5+1.)

func detail(key:Vector2i,on:bool) -> void:
	if not mask or not Rect2i(Vector2i.ZERO,mask.get_size()).has_point(key):return
	if (mask.get_pixelv(key).r>.5)==on:return
	mask.set_pixelv(key,Color.WHITE if on else Color.BLACK)
	var bit:=_cell_bit(key)
	for kind in 2:
		var page:HorizonPage=tiles.get(Vector3i(key.x>>3,key.y>>3,kind))
		if not page or not (page.occupied&bit):continue
		if on:page.covered|=bit
		else:page.covered&=~bit
		pending_pages[page]=true
	# Changes from a whole chunk or street reparent are coalesced.
	if pending_pages and not upload_pending:
		upload_pending=true
		_upload.call_deferred()

func _upload() -> void:
	upload_pending=false
	for page:HorizonPage in pending_pages:page.apply()
	pending_pages.clear()
