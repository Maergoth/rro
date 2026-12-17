extends RefCounted
## Coordinates are in fixture-local metres. The jets and their nozzles
## share the same positions, including when the whole fixture is rotated.
const TAP:=Vector3(0,1.094,.032)
const NOZZLES:=19
const BOWL_Z:=.078
const LEVEL:=.352
const FLUSH_TIME:=3.6
static var pool_mesh:PlaneMesh

static func nozzle(i:int) -> Vector3:
	var offset:=Vector2.RIGHT.rotated(i*2.39996)*sqrt(i/float(NOZZLES))*.128
	return Vector3(offset.x,1.868,offset.y)

static func mount_pool(fixture:Node3D) -> void:
	if not pool_mesh:
		pool_mesh=PlaneMesh.new()
		pool_mesh.size=Vector2(.302,.4228)
		pool_mesh.subdivide_width=23
		pool_mesh.subdivide_depth=23
		var material:=ShaderMaterial.new()
		material.shader=preload("res://scripts/home_flush.gdshader")
		pool_mesh.material=material
	var pool:=MeshInstance3D.new()
	pool.name="Pool"
	pool.mesh=pool_mesh
	pool.position=Vector3(0,LEVEL,BOWL_Z)
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.extra_cull_margin=.06
	fixture.add_child(pool)

static func flush(effect:Node3D) -> void:
	var pool:=effect.get_parent().get_node("Pool") as MeshInstance3D
	# Each active bowl moves independently. Idle bowls share one surface
	# and material and use no timer or per-frame script.
	pool.material_override=pool.mesh.surface_get_material(0).duplicate()
	var cycle:=effect.create_tween()
	cycle.tween_method(flush_step.bind(pool),0.,FLUSH_TIME,FLUSH_TIME)
	cycle.tween_callback(effect.queue_free)

static func flush_step(t:float,pool:MeshInstance3D) -> void:
	var surge:=smoothstep(0.,.54,t)
	var drain:=smoothstep(.96,2.22,t)
	var refill:=smoothstep(2.22,FLUSH_TIME,t)
	pool.position.y=LEVEL+.027*surge-.12*drain+.093*refill
	if t>=FLUSH_TIME:
		pool.material_override=null
		return
	var material:=pool.material_override as ShaderMaterial
	material.set_shader_parameter("spin",surge*(1.-smoothstep(1.54,2.42,t)))
	material.set_shader_parameter("elapsed",t)

static var streams:={}
static var liquid:ShaderMaterial
static var warmed:=false

static func prepare(lens:Camera3D) -> void:
	if warmed or DisplayServer.get_name()=="headless":return
	var sample:=Node3D.new()
	lens.add_child(sample)
	# Submit both actual transparent draw variants in this viewport on the
	# first home frames. Keep the sample subpixel and behind the reticle.
	sample.position=Vector3(0,0,-.45)
	sample.scale=Vector3.ONE*.00001
	for shower in [true,false]:mount(sample,shower)
	for i in 3:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(sample):return
	sample.queue_free()
	warmed=true

static func run_tap(effect:Node3D,shower:bool) -> void:
	mount(effect,shower)
	effect.create_tween().tween_interval(7.).finished.connect(effect.queue_free)

static func mount(effect:Node3D,shower:bool) -> void:
	if not streams.has(shower):streams[shower]=build(shower)
	if not liquid:
		liquid=ShaderMaterial.new()
		liquid.shader=preload("res://scripts/home_stream.gdshader")
	for batch in streams[shower]:
		var stream:=MultiMeshInstance3D.new()
		stream.multimesh=batch
		stream.material_override=liquid
		stream.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effect.add_child(stream)

static func build(shower:bool) -> Array:
	# One batch of falling, accelerating streams, plus one batch of rings.
	var count:=NOZZLES if shower else 1
	var jets:=MultiMesh.new()
	jets.transform_format=MultiMesh.TRANSFORM_3D
	jets.use_custom_data=true
	var tube:=CylinderMesh.new()
	tube.radial_segments=7 if shower else 14
	tube.rings=8 if shower else 22
	tube.top_radius=1.
	tube.bottom_radius=.72
	tube.height=1.
	jets.mesh=tube
	jets.instance_count=count
	var contact:=.132 if shower else .737
	var rings:=MultiMesh.new()
	rings.transform_format=MultiMesh.TRANSFORM_3D
	rings.use_custom_data=true
	var ripple:=TorusMesh.new()
	ripple.inner_radius=.87
	ripple.outer_radius=1.
	ripple.rings=24
	ripple.ring_segments=4
	rings.mesh=ripple
	rings.instance_count=6 if shower else 3
	for i in count:
		var start:=nozzle(i) if shower else TAP
		var end:=Vector3(start.x*2.2,contact,start.z*2.2) if shower else Vector3(TAP.x,contact,TAP.z)
		var radius:=.0035 if shower else .013
		# Use Y as the jet axis. The bottom of each stream meets the tray.
		var axes:=Basis(Vector3.RIGHT*radius,start-end,Vector3.BACK*radius)
		jets.set_instance_transform(i,Transform3D(axes,(start+end)*.5))
		jets.set_instance_custom_data(i,Color(fposmod(i*.618,1.),1. if shower else 0.,0.))
	for i in rings.instance_count:
		var hit:=nozzle(i*2+7)*2.2 if shower else TAP
		hit.y=contact+.001
		rings.set_instance_transform(i,Transform3D(Basis.IDENTITY,hit))
		rings.set_instance_custom_data(i,Color(i/float(rings.instance_count),1. if shower else 0.,1.))
	return [jets,rings]
