extends CompositorEffect
## The raster pass supplies the original material, normal and depth. Only
## secondary rays use the ray-query extension of the NVIDIA Godot build.
const Shading=preload("res://scripts/rt_shading.gd")
const MAX_LIGHTS:=96
const LIGHT_FLOATS:=12
const HEADER:=48 # two camera matrices, settings, sun axis, linear light, room extents
const SITE_OFFSET:=(HEADER+LIGHT_FLOATS*MAX_LIGHTS)*4
# An inline query has no hit shaders. NVIDIA's TLAS validator still requires
# a nonempty range (one record, offset zero) on every instance.
const QUERY_RANGE:=1<<32
signal unavailable(reason:String)

class Geometry:
	var vertex:=RID()
	var blas:=RID()
	var triangles:=0
	func release(device) -> void:
		if blas.is_valid():device.free_rid(blas)
		if vertex.is_valid():device.free_rid(vertex)
		blas=RID()
		vertex=RID()
		triangles=0

var rd
var shader:=RID()
var pipeline:=RID()
var sampler:=RID()
var params:=RID()
var pigments:=RID()
var tlas:=RID()
var fixed:=Geometry.new()
var doors:=Geometry.new()
var moving:=Geometry.new()
var room_colors:=PackedByteArray()
var door_colors:=PackedColorArray()
var actor_colors:=PackedColorArray()
var paint_capacity:=0
var light_data:=PackedFloat32Array()
var lights_changed:=false
var mask:=0
var ambient:=0.
var mirror:=false
var failed:=false
var stopped:=false
var dispatches:=0
var builds:=0
var inputs:=PackedFloat32Array()
var site_capacity:=64 # three rows of the world-to-lot transform and cell bits

func _init() -> void:
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color=true
	access_resolved_depth=true
	needs_normal_roughness=true
	inputs.resize(HEADER)

func _fail(reason:String) -> void:
	if failed or stopped:return
	failed=true
	unavailable.emit(reason)

# Access newer bindings only after the device capability probe. The same
# client scripts must parse in stock Godot on machines without RT.
func _flag(key:String) -> int:
	return ClassDB.class_get_integer_constant("RenderingDevice",key)

func _prepare() -> bool:
	rd=RenderingServer.get_rendering_device()
	var source:=RDShaderSource.new()
	source.source_compute=Shading.SOURCE
	var binary:RDShaderSPIRV=rd.shader_compile_spirv_from_source(source)
	if not binary.compile_error_compute.is_empty():
		_fail(binary.compile_error_compute)
		return false
	shader=rd.shader_create_from_spirv(binary)
	if not shader.is_valid():return false
	pipeline=rd.compute_pipeline_create(shader)
	sampler=rd.sampler_create(RDSamplerState.new())
	params=rd.storage_buffer_create(SITE_OFFSET+site_capacity)
	return pipeline.is_valid() and sampler.is_valid() and params.is_valid()

func _build(target:Geometry,batch:Dictionary,dynamic:bool) -> bool:
	var positions:PackedVector3Array=batch.vertices
	var count:int=batch.colors.size()
	if positions.size()!=count*3 or count>0xffffff:return false
	if target.triangles!=count:
		# The previous TLAS still holds this group's device address.
		# Retire the parent before replacing a referenced BLAS. The
		# existing update_scene path creates one new TLAS after all
		# changed groups are ready. Ordinary pose updates reuse both.
		if tlas.is_valid() and target.blas.is_valid():
			rd.free_rid(tlas)
			tlas=RID()
		target.release(rd)
	if count==0:return dynamic
	var bytes:=positions.to_byte_array()
	if not target.vertex.is_valid():
		var flags:=_flag("BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT") | _flag("BUFFER_CREATION_DEVICE_ADDRESS_BIT")
		if dynamic:flags|=RenderingDevice.BUFFER_CREATION_AS_STORAGE_BIT
		target.vertex=rd.vertex_buffer_create(bytes.size(),bytes,flags)
		if not target.vertex.is_valid() or rd.buffer_get_device_address(target.vertex)==0:return false
		var g=ClassDB.instantiate("RDAccelerationStructureGeometry")
		g.vertex_buffer=target.vertex
		g.vertex_format=RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		g.vertex_count=positions.size()
		g.vertex_stride=12
		g.flags=_flag("ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT")
		var hint:="ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT" if dynamic else "ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT"
		target.blas=rd.blas_create([g],_flag(hint))
		target.triangles=count
	elif rd.buffer_update(target.vertex,0,bytes.size(),bytes)!=OK:return false
	return target.blas.is_valid() and rd.blas_build(target.blas)==OK

func _instance(group:Geometry,first:int):
	var item=ClassDB.instantiate("RDAccelerationStructureInstance")
	item.transform=Transform3D.IDENTITY
	# One diffuse ray cannot integrate a passing person's silhouette.
	# Keep moving doors in the room mask so closed rooms stay separated.
	item.mask=2 if group==moving else 1
	item.id=first
	item.blas=group.blas
	item.hit_sbt_range=QUERY_RANGE
	return item

# Called on the render thread. The floor stays resident when the crowd moves.
func update_scene(room:Dictionary,panels:Dictionary,persons:Dictionary) -> void:
	if stopped or failed:return
	if not rd and not _prepare():
		_fail("Could not create the ray-query pipeline")
		return
	if room:
		var shelter:PackedByteArray=room.get("shelter",PackedByteArray())
		inputs[47]=0. if not shelter else 1.
		if shelter.size()>site_capacity:
			site_capacity=nearest_po2(shelter.size())
			rd.free_rid(params)
			params=rd.storage_buffer_create(SITE_OFFSET+site_capacity)
			lights_changed=true
		if not params.is_valid() or (shelter and rd.buffer_update(params,SITE_OFFSET,shelter.size(),shelter)!=OK):
			_fail("Could not upload the restaurant shelter mask")
			return
		if not _build(fixed,room,false):
			_fail("Invalid room geometry")
			return
		room_colors=room.colors.to_byte_array()
	if not fixed.blas.is_valid() or (panels and not _build(doors,panels,true)) or (persons and not _build(moving,persons,true)):
		_fail("Invalid moving geometry")
		return
	if not tlas.is_valid():tlas=rd.tlas_create(3,_flag("ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT"))
	var instances:=[_instance(fixed,0)]
	if doors.triangles:instances.append(_instance(doors,fixed.triangles))
	if moving.triangles:instances.append(_instance(moving,fixed.triangles+doors.triangles))
	if not tlas.is_valid() or rd.tlas_build(tlas,instances)!=OK:
		_fail("Could not build the room acceleration structure")
		return
	# Moving poses normally have identical pigments. Resend those only
	# when the cast changes or a room rebuild shifts their buffer offset.
	var extra_size:int=(doors.triangles+moving.triangles)*16
	var grow:=room_colors.size()+extra_size>paint_capacity
	if grow:
		if pigments.is_valid():rd.free_rid(pigments)
		paint_capacity=room_colors.size()+maxi(65536,nearest_po2(extra_size))
		pigments=rd.storage_buffer_create(paint_capacity)
		if not pigments.is_valid():
			_fail("Could not allocate surface colors")
			return
		if rd.buffer_update(pigments,0,room_colors.size(),room_colors)!=OK:
			_fail("Could not upload surface colors")
			return
	elif room and rd.buffer_update(pigments,0,room_colors.size(),room_colors)!=OK:
		_fail("Could not replace surface colors")
		return
	var offset:=room_colors.size()
	var shifted:=doors.triangles!=door_colors.size()
	var recolor_doors:bool=panels and panels.colors!=door_colors
	var recolor_people:bool=persons and persons.colors!=actor_colors
	if panels:door_colors=panels.colors
	if persons:actor_colors=persons.colors
	if doors.triangles and (grow or room or recolor_doors) and rd.buffer_update(pigments,offset,doors.triangles*16,door_colors.to_byte_array())!=OK:
		_fail("Could not update door colors")
		return
	offset+=doors.triangles*16
	if moving.triangles and (grow or room or shifted or recolor_people) and rd.buffer_update(pigments,offset,moving.triangles*16,actor_colors.to_byte_array())!=OK:
		_fail("Could not update person colors")
		return
	builds+=1

func update_lights(features:int,fill:float,lamps:PackedFloat32Array,active_mirror:bool,
		sun:Vector3,sunlight:Color,bounds:Vector3) -> void:
	mask=features
	ambient=fill
	light_data=lamps
	lights_changed=true
	mirror=active_mirror
	for i in 3:
		inputs[36+i]=sun[i]
		inputs[40+i]=sunlight[i]
		inputs[44+i]=bounds[i]

func update_fill(fill:float) -> void:
	ambient=fill

# The persistent light array follows the per-frame camera header. Only
# upload the tail when a fixture, dimmer, weather or selection changed.
func view_parameters() -> PackedByteArray:
	inputs[32]=mask
	inputs[33]=float(light_data.size())/LIGHT_FLOATS
	inputs[34]=ambient
	inputs[35]=1. if mirror else 0.
	var bytes:=inputs.to_byte_array()
	if lights_changed:
		bytes.append_array(light_data.to_byte_array())
		lights_changed=false
	return bytes

func _matrix(offset:int,m:Projection) -> void:
	for i in 4:
		var column:Vector4=m[i]
		for j in 4:inputs[offset+4*i+j]=column[j]

func _uniform(slot:int,kind:int,id:RID) -> RDUniform:
	var uniform:=RDUniform.new()
	uniform.uniform_type=kind
	uniform.binding=slot
	if kind==RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE:uniform.add_id(sampler)
	uniform.add_id(id)
	return uniform

func _render_callback(_phase:int,data:RenderData) -> void:
	if stopped or failed or not mask or not builds:return
	var buffers:=data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or buffers.get_view_count()!=1:return
	var size:=buffers.get_internal_size()
	if size.x<1 or size.y<1:return
	if not buffers.has_texture("forward_clustered","normal_roughness"):
		_fail("Normal and roughness buffer unavailable")
		return
	var color:=buffers.get_color_layer(0)
	var depth:=buffers.get_depth_layer(0)
	var normals:=buffers.get_texture("forward_clustered","normal_roughness")
	if not color.is_valid() or not depth.is_valid() or not normals.is_valid():return
	var scene:=data.get_render_scene_data()
	# RenderSceneData already supplies Vulkan's Y flip and reversed Z.
	var projection:=scene.get_cam_projection()
	_matrix(0,projection.inverse())
	_matrix(16,Projection(scene.get_cam_transform()))
	var bytes:=view_parameters()
	if rd.buffer_update(params,0,bytes.size(),bytes)!=OK:
		_fail("Could not update view parameters")
		return
	var uniforms:Array[RDUniform]=[
		_uniform(0,RenderingDevice.UNIFORM_TYPE_IMAGE,color),
		_uniform(1,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,depth),
		_uniform(2,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,normals),
		_uniform(3,_flag("UNIFORM_TYPE_ACCELERATION_STRUCTURE"),tlas),
		_uniform(4,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,params),
		_uniform(5,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,pigments)]
	var bindings:=UniformSetCacheRD.get_cache(shader,0,uniforms)
	if not bindings.is_valid():
		_fail("Could not bind the room buffers")
		return
	var list:int=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipeline)
	rd.compute_list_bind_uniform_set(list,bindings,0)
	rd.compute_list_dispatch(list,(size.x+7)>>3,(size.y+7)>>3,1)
	rd.compute_list_end()
	dispatches+=1

func release() -> void:
	if stopped:return
	stopped=true
	if not rd:return
	for handle:RID in [pipeline,shader,params,pigments,sampler,tlas]:
		if handle.is_valid():rd.free_rid(handle)
	moving.release(rd)
	doors.release(rd)
	fixed.release(rd)
	rd=null
