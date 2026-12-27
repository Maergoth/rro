extends SceneTree
## Headless inspection of staged GLBs and shared texture layers before drawing.
## Count each surface encountered via a scene node, including references to shared meshes.
## These counts do not measure unique GPU allocations.
const ROOT:="res://runtime3d/data/"
const GLB:=0x46546c67
const JSON_CHUNK:=0x4e4f534a
const Outdoor=preload("res://scripts/outdoor_surfaces.gd")
const Normals=preload("res://runtime3d/normal_pages.gd")
var formats:={}
var source_positions:={}
var quantized_files:=0
var failures:=[]
var total:=0
var glbs:=0

func source(bytes:PackedByteArray) -> bool:
	if bytes.size()<20 or bytes.decode_u32(16)!=JSON_CHUNK:return false
	var end:=20+bytes.decode_u32(12)
	if end>bytes.size():return false
	var meta=JSON.parse_string(bytes.slice(20,end).get_string_from_utf8())
	if not meta is Dictionary:return false
	if "KHR_mesh_quantization" in meta.get("extensionsUsed",[]):quantized_files+=1
	for mesh in meta.get("meshes",[]):
		for primitive in mesh.primitives:
			if not primitive.attributes.has("POSITION"):continue
			var accessor:Dictionary=meta.accessors[int(primitive.attributes.POSITION)]
			var kind:=int(accessor.componentType)
			source_positions[kind]=source_positions.get(kind,0)+1
	return true

func audit(node:Node) -> void:
	if node is MeshInstance3D and node.mesh is ArrayMesh:
		var mesh:ArrayMesh=node.mesh
		for surface in mesh.get_surface_count():
			var flags:=mesh.surface_get_format(surface)
			var key:="skin" if flags & Mesh.ARRAY_FORMAT_BONES else "no_skin"
			if flags & Mesh.ARRAY_FORMAT_TEX_UV2:key+="_uv2"
			key+="_packed" if flags & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES else "_ordinary"
			if not formats.has(key):formats[key]={"surfaces":0,"vertices":0}
			formats[key].surfaces+=1
			formats[key].vertices+=mesh.surface_get_array_len(surface)
			total+=1
	for child in node.get_children():audit(child)

func pages(label:String,images:Array[Image],expected:int) -> void:
	if images.is_empty() or images.size()!=expected:
		failures.append(label)
		return
	var size:=0
	for img in images:size+=img.get_data_size()
	print("Texture layers ",JSON.stringify({
		"group":label,"layers":images.size(),"width":images[0].get_width(),
		"height":images[0].get_height(),"mips_beyond_base":images[0].get_mipmap_count(),
		"rgba8":images[0].get_format()==Image.FORMAT_RGBA8,"decoded_bytes":size
	}))

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	pages("ground",Outdoor.read_pages(),Outdoor.PAGES.size())
	for group in [Normals.ACTOR,Normals.TRIM,Normals.YARD]:
		pages("normal group %d"%group,Normals.read_pages(group),Normals.SETS[group].size())
	for file in DirAccess.get_files_at(ROOT):
		if not file.ends_with(".bin"):continue
		var bytes:=FileAccess.get_file_as_bytes(ROOT+file)
		if bytes.size()<4 or bytes.decode_u32(0)!=GLB:continue
		glbs+=1
		var doc:=GLTFDocument.new()
		var state:=GLTFState.new()
		if not source(bytes) or doc.append_from_buffer(bytes,ROOT.trim_suffix("/"),state)!=OK:
			failures.append(file)
			continue
		var node:=doc.generate_scene(state)
		if not node:
			failures.append(file)
			continue
		audit(node)
		node.free()
	print("Mesh audit ",JSON.stringify({
		"glbs":glbs,"position_component_types":source_positions,"files_with_KHR_mesh_quantization":quantized_files,
		"surfaces":total,"formats":formats,"failed_files":failures
	}))
	if not glbs or not total:push_error("Stage runtime3d/data before running the mesh audit")
	quit(0 if glbs and total and failures.is_empty() else 1)
