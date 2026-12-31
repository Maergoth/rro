extends SceneTree
## Real wardrobe on a raised pad. Exercise both sides, short and tall cars,
## interrupted pickup and a plug update arriving before the person.
const Look=preload("res://runtime3d/look_render.gd")
const Actor=preload("res://runtime3d/wardrobe.gd")
const Grip=preload("res://scripts/street_refuel_grip.gd")
const Handle=preload("res://scripts/dispenser_handle.gd")
const Scale=preload("res://scripts/world_scale.gd")
var render:=Look.new()
var actor:=Actor.new()
class Trace:
	extends Handle
	var driver:Vector2
	var distance:=INF
	func part(_at:Transform3D,a:Vector3,b:Vector3,_width:float,_tone:Color) -> void:
		if cursor>=TOOL_PARTS and cursor<TOOL_PARTS+SEGMENTS:
			var foot:=Geometry2D.get_closest_point_to_segment(driver,Vector2(a.x,a.z),Vector2(b.x,b.z))
			distance=minf(distance,foot.distance_to(driver))
		cursor+=1
var h:=Trace.new()
var worst:=0.

func clearance() -> void:
	for electric:bool in [false,true]:
		for lane:float in [-1.,1.]:
			h.side=-lane if electric else lane
			h.electric=electric
			h.socket_open=true
			h.outlet=Vector3((7.4*lane if electric else 0.)+h.side*.196,1.805,-.596 if electric else .858*lane+.596)
			h.distance=INF
			for direction:float in [-1.,1.]:
				for length:float in [3.1,4.3,5.2]:
					var car:=Transform3D(Basis(Vector3.UP,0. if direction>0. else PI),Vector3(3.7*lane,0.,0.))
					h.holster.origin=h.outlet
					h.socket=preload("res://scripts/refueling.gd").port_transform(car,2.,length,h)
					h.driver=Vector2(h.socket.origin.x-h.side*.9,h.socket.origin.z)
					h.move(h.socket)
			print("Cable clearance ",electric," ",lane," ",h.distance," m")
			assert(h.distance>.34)

func _initialize() -> void:
	run.call_deferred()

func hand() -> Vector3:
	var world:=actor.rig.get_bone_global_pose(actor.bind.Hand_R[0])
	var rotation:Basis=world.basis*actor.rests.Hand_R.basis.inverse()
	var frame:=rotation*Actor.palm_frame(Vector3(-.946,.259,.321),Vector3(.25,.97,-.05))
	return actor.rig.to_global(world.origin+frame.x*.072+frame.y*.036)

func frame(grip:Grip,handle:Handle,t:float,walk:=false) -> bool:
	actor.pose(1,t,1. if walk else 0.)
	var feet:=actor.rig.get_bone_global_pose(actor.bind.Foot_R[0])
	var live:=grip.animate(actor,handle,1./60.)
	assert(feet.is_equal_approx(actor.rig.get_bone_global_pose(actor.bind.Foot_R[0])))
	if grip.weight==1.:
		var gap:=hand().distance_to(h.to_global(h.pose*Vector3(0.,-.106,.266)))
		worst=maxf(worst,gap)
		assert(gap<.03,str(gap))
		assert(grip.fingers_mesh.get_blend_shape_value(grip.curl_index)>.75)
	if not live and grip.fingers_mesh:
		assert(is_equal_approx(grip.fingers_mesh.get_blend_shape_value(grip.curl_index),grip.idle_curl))
	return live

func run() -> void:
	root.add_child(render)
	root.add_child(actor)
	actor.setup(render.load_art)
	actor.scale=Vector3.ONE*Scale.ACTOR
	actor.hold(.22)
	root.add_child(h)
	h.position.y=8.
	actor.position=Vector3(5627.,8.008,380.)
	for yaw:float in [0.,PI*.5,-PI*.5,PI]:
		actor.rotation.y=yaw+PI
		var base:=Transform3D(Basis(Vector3.UP,yaw),Vector3(5627.,0.,380.))
		h.pose=base*Transform3D(Basis(Vector3.UP,.22),Vector3(.24,1.27,-.53))
		h.socket_open=false
		var carry:=Grip.new()
		for i in 60:assert(frame(carry,h,i*TAU/60.,true))
		assert(carry.weight==1.)
		for i in 10:assert(frame(carry,null,0.))
		assert(not frame(carry,null,0.))
		h.socket_open=true
		for height:float in [.84,.93,1.01]:
			var attach:=Grip.new()
			h.pose=base*Transform3D(Basis.IDENTITY,Vector3(0,height,2.))
			for i in 10:assert(frame(attach,h,0.) and attach.weight==0.)
			h.pose=base*Transform3D(Basis.IDENTITY,Vector3(0,height,-.9))
			for i in 13:assert(frame(attach,h,0.))
			assert(attach.weight==1.)
			for i in 25:frame(attach,h,0.)
			assert(attach.rest and attach.weight==0.)
	print("Relay grip, worst palm gap ",worst," m")
	h.multimesh=MultiMesh.new()
	h.multimesh.instance_count=64
	clearance()
	actor.free()
	h.digits.free()
	h.repeater.free()
	h.free()
	render.free()
	quit()
