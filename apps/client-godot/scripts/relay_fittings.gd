extends RefCounted
## Reusable, indexed forecourt assembly. Dimensions are in street metres.
## One copy of each mesh across all branches, including the raised type.
const Radiance=preload("res://scripts/street_radiance.gd")
const PATH="res://runtime3d/data/relay.bin"
static var meshes:Array[ArrayMesh]=[]
static var relief:ImageTexture

# Prefix the raw lanes with the engine's packed array header. The type
# and count are supplied locally. Decoding never instantiates objects.
static func channel(file:FileAccess,count:int,type:int,stride:int) -> Variant:
	var bytes:=PackedInt32Array([type,count]).to_byte_array()
	bytes.append_array(file.get_buffer(count*stride))
	return bytes_to_var(bytes)

# Curved profiles, raised lettering, plantings and short-range occlusion
# are built offline by tools/three/relay-model.gd and relay_bake.py.
static func prepare() -> void:
	if meshes:return
	var file:=FileAccess.open(PATH,FileAccess.READ)
	if not file or file.get_buffer(4).get_string_from_ascii()!="RLY4":
		push_error("Missing Relay model. Run the model staging step.")
		return
	for i in 3:
		var count:=file.get_32()
		var indices:=file.get_32()
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=channel(file,count,TYPE_PACKED_VECTOR3_ARRAY,12)
		arrays[Mesh.ARRAY_NORMAL]=channel(file,count,TYPE_PACKED_VECTOR3_ARRAY,12)
		arrays[Mesh.ARRAY_COLOR]=channel(file,count,TYPE_PACKED_COLOR_ARRAY,16)
		arrays[Mesh.ARRAY_INDEX]=file.get_buffer(indices*4).to_int32_array()
		var mesh:=ArrayMesh.new()
		var lods:={}
		if i==0:
			var distant:=file.get_32()
			lods[.043]=file.get_buffer(distant*4).to_int32_array()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods)
		meshes.append(mesh)
	var page:=Image.create_from_data(512,512,false,Image.FORMAT_RGBA8,file.get_buffer(512*512*4))
	page.generate_mipmaps()
	relief=ImageTexture.create_from_image(page)
	file.close()

static func mount(block,at:Vector3) -> void:
	prepare()
	block._paint.set_shader_parameter("sign_relief",relief)
	for i in [0,1,2,3]:
		if meshes.is_empty():return
		var model:=MeshInstance3D.new()
		model.name=["RelayShell","RelayTrim","RelayPlantsWest","RelayPlantsEast"][i]
		model.mesh=meshes[mini(i,2)]
		model.material_override=block._paint
		model.position=at
		model.layers|=Radiance.LAYER
		if i:
			model.visibility_range_end=38. if i==1 else 69.
			model.visibility_range_end_margin=4.
			if i==1:model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if i>=2:
				model.position.x+=-11.92 if i==2 else 11.92
				if i==3:model.scale.x=-1.
		block.add_child(model)
