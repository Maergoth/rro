extends RefCounted
## Plain cut data. The worker reads ImporterMesh before a scene exists, and
## the actor fallback can feed the same builder from existing skinned panels.
## Only the owner of the live scene calls bind_skin() and upload().
const Look=preload("res://runtime3d/look_render.gd")
var joints:=PackedStringArray()
var parents:=PackedInt32Array()
var rests:Array[Transform3D]=[]
var binds:Array[Transform3D]=[]
var pos:=PackedVector3Array()
var norm:=PackedVector3Array()
var uv:=PackedVector2Array()
var dye:=PackedVector2Array()
var bones:=PackedInt32Array()
var weights:=PackedFloat32Array()
var triangles:=PackedInt32Array()
var broad_pos:=PackedVector3Array()
var broad_norm:=PackedVector3Array()
var broad:=false
var broad_mode:=Mesh.BLEND_SHAPE_MODE_NORMALIZED
var spans:=[]
var levels:={}
var recipe:={"colors":[]}

# Our authored GLBs all use one skin. Reject changes to bind order, rest pose,
# parent or transforms instead of guessing how the importer would remap bones.
func _rig(state:GLTFState) -> bool:
	if state.skins.size()!=1 or state.skeletons.size()!=1:return false
	var skin:GLTFSkin=state.skins[0]
	var order:=skin.joints_original
	if not order or skin.inverse_binds.size()!=order.size():return false
	var first:=joints.is_empty()
	if not first and order.size()!=joints.size():return false
	for i in order.size():
		var n:GLTFNode=state.nodes[order[i]]
		var parent:=order.find(n.parent)
		if first:
			joints.append(n.resource_name)
			parents.append(parent)
			rests.append(n.xform)
			binds.append(skin.inverse_binds[i])
		elif joints[i]!=n.resource_name or parents[i]!=parent or not rests[i].is_equal_approx(n.xform) or not binds[i].is_equal_approx(skin.inverse_binds[i]):
			return false
	return true

func bind_skin(rig:Skeleton3D) -> Skin:
	if rig.get_bone_count()!=joints.size():return null
	var skin:=Skin.new()
	for i in joints.size():
		if rig.get_bone_name(i)!=joints[i] or rig.get_bone_parent(i)!=parents[i] or not rig.get_bone_rest(i).is_equal_approx(rests[i]):return null
		skin.add_bind(i,binds[i])
	return skin

# Match the old ArrayMesh readback exactly before merging. Godot stores the
# normals as two normalized 16-bit coordinates and weights as unorm16.
# Vector arithmetic preserves the engine's single-precision rounding.
static func _normals(values:PackedVector3Array) -> PackedVector3Array:
	for i in values.size():
		var encoded:=values[i].octahedron_encode()
		values[i]=Vector3.octahedron_decode((encoded*65535.).floor()/65535.)
	return values

static func _weights(values:PackedFloat32Array) -> PackedFloat32Array:
	for i in range(0,values.size(),4):
		var lanes:=Vector4(values[i],values[i+1],values[i+2],values[i+3])
		lanes=(lanes*65535.).floor()
		values[i]=lanes.x/65535.
		values[i+1]=lanes.y/65535.
		values[i+2]=lanes.z/65535.
		values[i+3]=lanes.w/65535.
	return values

func read(state:GLTFState,id:String) -> bool:
	if not _rig(state):return false
	var count:=0
	var parent:=-1
	for n:GLTFNode in state.nodes:
		if n.mesh<0:continue
		if n.skin!=0 or n.mesh!=count or not n.xform.is_equal_approx(Transform3D.IDENTITY):return false
		if count and parent!=n.parent:return false
		parent=n.parent
		count+=1
		var mesh:ImporterMesh=state.meshes[n.mesh].mesh
		if not pos:
			broad=mesh.get_blend_shape_count()>0
			broad_mode=mesh.get_blend_shape_mode()
		if broad!=(mesh.get_blend_shape_count()>0):return false
		if broad and (mesh.get_blend_shape_count()!=1 or mesh.get_blend_shape_name(0)!="Broad" or mesh.get_blend_shape_mode()!=broad_mode):return false
		for i in mesh.get_surface_count():
			if mesh.get_surface_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:return false
			var mat:=mesh.get_surface_material(i) as StandardMaterial3D
			if not mat:return false
			var name:=mat.resource_name
			if id.ends_with("_belt") and name in ["gold","leather"]:continue
			var arrays:=mesh.get_surface_arrays(i)
			if arrays[Mesh.ARRAY_COLOR]!=null:return false
			var shape:=mesh.get_surface_blend_shape_arrays(i,0) if broad else []
			if not append(id,arrays,shape,mat,Look._finish(name,false),Look.flat_pigment(name),true):return false
	return count>0 and count==state.meshes.size()

func append(id:String,arrays:Array,shape:Array,mat:StandardMaterial3D,finish:float,flat:bool,from_importer:bool) -> bool:
	if not arrays[Mesh.ARRAY_INDEX] or not arrays[Mesh.ARRAY_NORMAL]:return false
	if not arrays[Mesh.ARRAY_BONES] or not arrays[Mesh.ARRAY_WEIGHTS]:return false
	if arrays[Mesh.ARRAY_BONES].size()!=4*arrays[Mesh.ARRAY_VERTEX].size():return false
	if arrays[Mesh.ARRAY_WEIGHTS].size()!=arrays[Mesh.ARRAY_BONES].size():return false
	var swatch:int=recipe.colors.size()
	if swatch>=32:return false
	var offset:=pos.size()
	if not spans or spans.back().id!=id:
		spans.append({"id":id,"first":triangles.size(),"offset":offset})
	if mat.resource_name.begins_with("portrait_"):
		recipe.face=mat.albedo_texture
		finish=-1.
	if recipe.has("face") and spans.size()>1:return false
	if finish<=-4.:recipe.has_gear=true
	recipe.colors.append([id,mat.resource_name,mat.albedo_color])
	var local:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	if offset:
		for j in local.size():local[j]+=offset
	triangles.append_array(local)
	pos.append_array(arrays[Mesh.ARRAY_VERTEX])
	norm.append_array(_normals(arrays[Mesh.ARRAY_NORMAL]) if from_importer else arrays[Mesh.ARRAY_NORMAL])
	if arrays[Mesh.ARRAY_TEX_UV]:uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
	else:uv.resize(pos.size())
	var tags:=PackedVector2Array()
	tags.resize(pos.size()-offset)
	tags.fill(Vector2(swatch+32 if flat else swatch,finish))
	dye.append_array(tags)
	bones.append_array(arrays[Mesh.ARRAY_BONES])
	weights.append_array(_weights(arrays[Mesh.ARRAY_WEIGHTS]) if from_importer else arrays[Mesh.ARRAY_WEIGHTS])
	if broad:
		if not shape or not shape[Mesh.ARRAY_VERTEX] or not shape[Mesh.ARRAY_NORMAL]:return false
		broad_pos.append_array(shape[Mesh.ARRAY_VERTEX])
		broad_norm.append_array(_normals(shape[Mesh.ARRAY_NORMAL]) if from_importer else shape[Mesh.ARRAY_NORMAL])
	return true

func upload(skin:Skin) -> Dictionary:
	var merged:=ArrayMesh.new()
	var result:=[]
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX]=pos
	result[Mesh.ARRAY_NORMAL]=norm
	result[Mesh.ARRAY_TEX_UV]=uv
	result[Mesh.ARRAY_TEX_UV2]=dye
	result[Mesh.ARRAY_BONES]=bones
	result[Mesh.ARRAY_WEIGHTS]=weights
	result[Mesh.ARRAY_INDEX]=triangles
	var shapes:Array[Array]=[]
	if broad:
		merged.add_blend_shape(&"Broad")
		merged.blend_shape_mode=broad_mode
		var shape:=[]
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX]=broad_pos
		shape[Mesh.ARRAY_NORMAL]=broad_norm
		shapes.append(shape)
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,result,shapes,levels)
	recipe.mesh=merged
	recipe.skin=skin
	return recipe
