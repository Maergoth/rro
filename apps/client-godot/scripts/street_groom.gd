extends RefCounted
const Fur=preload("res://scripts/street_fur.gdshader")
const Retirement=preload("res://scripts/worker_retirement.gd")
static var cache:={}
# Keep the original CPU arrays only until the groom is made. Reading a
# live mesh back from the GPU on first approach can stall the street.
static var sources:={}
var task:=-1
var pending:={}
var units:=[]
var active:=false
var crown:MeshInstance3D
# The player's hand can leave early. Other viewers reconstruct contact
# from the shared gesture until their local animation has finished.
var local_stroke:=false

# No scene or RenderingServer objects are passed to the worker. Seed from
# coat and part, so the same animal never changes its markings on approach.
class Brush:
	var source:={}
	var output:={}
	var kind:int
	var rng:=RandomNumberGenerator.new()

	func run() -> void:
		for key:String in source:
			rng.seed=hash(key)
			output[key]=brush(source[key],key.get_slice("/",1))

	func brush(surface:Array,part:String) -> Array:
		var v:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=surface[Mesh.ARRAY_NORMAL]
		var c:PackedColorArray=surface[Mesh.ARRAY_COLOR]
		var index:PackedInt32Array=surface[Mesh.ARRAY_INDEX]
		var xyz:=PackedVector3Array()
		var normal:=PackedVector3Array()
		var tint:=PackedColorArray()
		var uv:=PackedVector2Array()
		var size:=PackedVector2Array()
		var faces:=PackedInt32Array()
		var length:float=[.024,.031,.019,.035,.018,.067][kind]
		var ear:=part.begins_with("ear")
		if ear:length*=.65 if kind>=4 else .38
		if part=="head":length*=.54
		if part=="tail":length*=1.27
		if part=="leg":length*=.47
		for tri in range(0,index.size(),3):
			var a:=index[tri]
			var b:=index[tri+1]
			var d:=index[tri+2]
			var ab:=v[b]-v[a]
			var ac:=v[d]-v[a]
			var density:=ab.cross(ac).length()*(8500. if part=="head" else 4300.)
			for j in floori(density+rng.randf()):
				var u:float=rng.randf()
				var w:float=rng.randf()
				# Reflect across the diagonal for a uniform root density.
				if u+w>1.:
					u=1.-u
					w=1.-w
				var point:Vector3=v[a]+ab*u+ac*w
				var outward:Vector3=(n[a]*(1.-u-w)+n[b]*u+n[d]*w).normalized()
				# Muzzle, eyes, collar clasp, paws and ear interiors.
				if part=="head" and point.z>.085 and point.y<.09:continue
				if ear and kind<4 and point.z>.008:continue
				if part=="body" and point.z>.115 and point.y>.076 and point.y<.16:continue
				if part=="leg" and point.y<-.18:continue
				var flow:=Vector3(0.,-.42,-1.)
				if part=="head":flow=Vector3(signf(point.x)*.65,-.41,-1.)
				elif ear:flow=Vector3.DOWN if kind>=4 else Vector3.UP
				elif part=="leg":flow=Vector3.DOWN
				elif part=="tail":flow=Vector3.UP
				var across:Vector3=outward.cross(flow).normalized()
				if across.is_zero_approx():continue
				var hair:float=length*rng.randf_range(.65,1.24)
				var tip:Vector3=(outward*.86+flow.slide(outward)*.85+across*rng.randf_range(-.28,.28)).normalized()*hair
				var side:Vector3=across*rng.randf_range(.0014,.0047)
				var mid:Vector3=point+tip*.51+outward*hair*.12
				var i:=xyz.size()
				xyz.append_array([point-side,point+side,mid-side*.6,mid+side*.6,point+tip])
				faces.append_array([i,i+1,i+2,i+1,i+3,i+2,i+2,i+3,i+4])
				var pigment:Color=c[a]*rng.randf_range(.75,1.24)
				pigment.a=1.
				var phase:float=rng.randf()*TAU
				for h in [Vector2(-1.,0.),Vector2(1.,0.),Vector2(-1.,.51),Vector2(1.,.51),Vector2(0.,1.)]:
					tint.append(pigment)
					normal.append(outward)
					uv.append(Vector2(phase,h.y))
					size.append(Vector2(hair,h.x))
		var fields:=[]
		fields.resize(Mesh.ARRAY_MAX)
		fields[Mesh.ARRAY_VERTEX]=xyz
		fields[Mesh.ARRAY_NORMAL]=normal
		fields[Mesh.ARRAY_COLOR]=tint
		fields[Mesh.ARRAY_TEX_UV]=uv
		fields[Mesh.ARRAY_TEX_UV2]=size
		fields[Mesh.ARRAY_INDEX]=faces
		return fields

var brush:Brush

func prepare(animal) -> void:
	brush=Brush.new()
	brush.kind=animal.kind
	var anchors:={"head":[animal.head],"body":[animal.trunk],"tail":[animal.tail],
		"leg":animal.feet,"ear0":[animal.ears[0]],"ear1":[animal.ears[1]]}
	for part:String in anchors:
		var key:=str(brush.kind)+"/"+part
		pending[key]=anchors[part]
		if not cache.has(key):brush.source[key]=sources[key]
	if brush.source:task=WorkerThreadPool.add_task(brush.run,false,"Brush street animal fur")

func fit() -> void:
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
	var key:String=pending.keys()[0]
	if not cache.has(key):
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,brush.output[key])
		var material:=ShaderMaterial.new()
		material.shader=Fur
		mesh.surface_set_material(0,material)
		cache[key]=mesh
		sources.erase(key)
	for parent:Node3D in pending[key]:
		var fur:=MeshInstance3D.new()
		fur.mesh=cache[key]
		fur.layers=parent.layers
		if key.ends_with("/head"):crown=fur
		fur.extra_cull_margin=.12
		fur.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(fur)
		units.append({"fur":fur,"last":fur.global_position,"facing":fur.global_basis.orthonormalized(),"speed":Vector3.ZERO,"bend":Vector3.ZERO,"rate":Vector3.ZERO})
	pending.erase(key)
	if not pending:brush=null

func cancel() -> void:
	if task>=0:Retirement.submit(brush,task)
	task=-1
	brush=null
	pending.clear()

func press(point:Vector3,amount:float) -> void:
	if crown:
		crown.set_instance_shader_parameter("stroke",amount)
		if amount>0.:crown.set_instance_shader_parameter("palm",point)

func step(dt:float,animal,distance:float,touch:float) -> void:
	if not units and not pending and distance<18.:prepare(animal)
	var close:=distance<10.5
	if not close and not active and not pending:return
	if pending:fit()
	for u:Dictionary in units:
		var fur:MeshInstance3D=u.fur
		if fur.visible!=close:fur.visible=close
		if not close:continue
		var p:=fur.global_position
		var basis:=fur.global_basis.orthonormalized()
		var tracking:=active and dt<.16 and p.distance_squared_to(u.last)<.25
		var speed:Vector3=Vector3.ZERO
		if tracking:
			# Sample the coat above the joint so turning the head or
			# wagging a tail moves the fibers even at a stationary pivot.
			var tip:Vector3=Vector3.UP*.22 if fur.get_parent()==animal.tail else Vector3.BACK*.09
			var travel:Vector3=(p-u.last)+(basis*tip-u.facing*tip)
			speed=(travel/maxf(.001,dt)).limit_length(4.)
		else:
			u.rate=Vector3.ZERO
			u.bend=Vector3.ZERO
			u.speed=Vector3.ZERO
		var impulse:Vector3=basis.transposed()*(u.speed-speed)
		u.facing=basis
		u.last=p
		u.speed=speed
		var force:Vector3=u.rate+impulse.limit_length(2.2)*2.6
		var lean:Vector3=u.bend
		var count:=maxi(1,ceili(minf(.1,dt)*120.))
		var h:=minf(.1,dt)/count
		for i in count:
			force-=(lean*143.+force*14.)*h
			lean=(lean+force*h).limit_length(.52)
		u.rate=force
		u.bend=lean
		fur.set_instance_shader_parameter("sweep",lean)
		if fur==crown and not local_stroke:
			var stroke:=smoothstep(.24,.4,touch)*(1.-smoothstep(1.32,1.51,touch))
			var along:Vector3=animal.global_basis.z.normalized()
			var contact:Vector3=fur.global_position+Vector3.UP*.128*animal.scale.y-along*.042*sin(12.*touch)
			press(fur.to_local(contact),stroke)
	if touch<=0.:local_stroke=false
	active=close
