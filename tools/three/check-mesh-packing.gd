extends SceneTree
## Headless round-trip trial. Never replace an asset in the running game.
## Counts are per distinct imported mesh within a file and exclude GPU overhead.
const ROOT:="res://runtime3d/data/"
const GLB:=0x46546c67
const STREAMS:=(1<<Mesh.ARRAY_MAX)-1
const RIGID:=Mesh.ARRAY_FORMAT_VERTEX|Mesh.ARRAY_FORMAT_COLOR|Mesh.ARRAY_FORMAT_INDEX
var glbs:=0
var tested:=0
var vertices:=0
var packed_already:=0
var protected:=0
var unsupported:=0
var before_bytes:=0
var after_bytes:=0
var missing_positions:=0
var altered_colors:=0
var changed_positions:=0
var max_delta:=0.
var worst_file:=""
var exact:=0
var errors:=[]

func payload(surface:Dictionary) -> int:
	return surface.vertex_data.size()+surface.attribute_data.size()+surface.index_data.size()

func compare(mesh:ArrayMesh,i:int,file:String) -> void:
	var flags:=mesh.surface_get_format(i)
	if flags&Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES:
		packed_already+=1
		return
	if mesh.get_blend_shape_count() or flags&(Mesh.ARRAY_FORMAT_BONES|Mesh.ARRAY_FORMAT_WEIGHTS|Mesh.ARRAY_FORMAT_TEX_UV2):
		protected+=1
		return
	# These are the only remaining ordinary rigid streams in the staged
	# library. Never infer support for normals, tangent frames or custom tags.
	if (flags&STREAMS)!=RIGID or mesh.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:
		unsupported+=1
		return
	var arrays:=mesh.surface_get_arrays(i)
	var trial:=ArrayMesh.new()
	trial.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	if trial.get_surface_count()!=1 or not (trial.surface_get_format(0)&Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES):
		errors.append(file)
		return
	var before:=RenderingServer.mesh_get_surface(mesh.get_rid(),i)
	var after:=RenderingServer.mesh_get_surface(trial.get_rid(),0)
	var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var data:PackedByteArray=after.vertex_data
	if data.size()!=positions.size()*8:
		errors.append(file)
		return
	before_bytes+=payload(before)
	after_bytes+=payload(after)
	tested+=1
	vertices+=positions.size()
	var roundtrip:=trial.surface_get_arrays(0)
	if roundtrip[Mesh.ARRAY_VERTEX]==null:missing_positions+=1
	if arrays[Mesh.ARRAY_COLOR]!=roundtrip[Mesh.ARRAY_COLOR]:altered_colors+=1
	# Position-only compressed arrays can lack CPU readback. Independently
	# reconstruct their AABB-normalized uint16 values to estimate displacement.
	var bounds:AABB=after.aabb
	var moved:=false
	for j in positions.size():
		var q:=Vector3(data.decode_u16(j*8),data.decode_u16(j*8+2),data.decode_u16(j*8+4))
		var p:=bounds.position+bounds.size*(q/65535.)
		if positions[j]==p:continue
		moved=true
		var delta:=positions[j].distance_to(p)
		if delta>max_delta:
			max_delta=delta
			worst_file=file
	if moved:changed_positions+=1
	elif arrays==roundtrip and bounds==before.aabb:exact+=1

func audit(node:Node,seen:Dictionary,file:String) -> void:
	if node is MeshInstance3D and node.mesh is ArrayMesh and not seen.has(node.mesh):
		seen[node.mesh]=true
		for i in node.mesh.get_surface_count():compare(node.mesh,i,file)
	for child in node.get_children():audit(child,seen,file)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	for file in DirAccess.get_files_at(ROOT):
		if not file.ends_with(".bin"):continue
		var bytes:=FileAccess.get_file_as_bytes(ROOT+file)
		if bytes.size()<4 or bytes.decode_u32(0)!=GLB:continue
		glbs+=1
		var doc:=GLTFDocument.new()
		var state:=GLTFState.new()
		if doc.append_from_buffer(bytes,ROOT.trim_suffix("/"),state)!=OK:
			errors.append(file)
			continue
		var node:=doc.generate_scene(state)
		if not node:
			errors.append(file)
			continue
		audit(node,{},file)
		node.free()
	print("Extra packing trial ",JSON.stringify({
		"files":glbs,"packed_already":packed_already,"protected":protected,"unsupported":unsupported,
		"tested":tested,"vertices":vertices,"ordinary_bytes":before_bytes,"trial_bytes":after_bytes,
		"missing_position_readback":missing_positions,"color_changes":altered_colors,
		"surfaces_with_position_changes":changed_positions,"max_model_space_delta":max_delta,
		"worst_file":worst_file,"exact_surfaces":exact,"failed_files":errors
	}))
	if not glbs:push_error("Stage runtime3d/data before running the packing trial")
	quit(0 if glbs and errors.is_empty() else 1)
