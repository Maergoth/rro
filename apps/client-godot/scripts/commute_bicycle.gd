extends Node3D
## Street bicycle, in metres. Each moving assembly gets one indexed mesh.
## The parked model and the first-person rig share the actual bars and pedals.
const Trim=preload("res://scripts/car_trim.gd")
const INK=Color("182331")
const RUBBER=Color("242731")
const LEATHER=Color("8b4729f0")
const SADDLE=Color("4b2c27f0")
const ALLOY=Color("c9d8df8c")
const STEEL=Color("6778858c")
const BRASS=Color("e7a5588c")
const CREAM=Color("ffe2af")
const REAR=Vector3(0,.326,.554)
const FRONT=Vector3(0,.326,-.554)
const AXLE=Vector3(0,.298,.092)
const SEAT=Vector3(0,.832,.22)
const GEAR=Vector3(.068,0,0)
const RADIUS=.326
const BAR=Vector3(0,1.112,-.417)
const CHAIN_RATIO=.036/.106
var controls:Node3D
var wheels:Array[Node3D]=[]
var pedals:Array[MeshInstance3D]=[]
var levers:Array[Node3D]=[]
var crank:Node3D
var stand:Node3D
var frame:=Node3D.new()
var material:=ShaderMaterial.new()
var color:Color
var head:Vector3
var spin:=0.
static var parts:Dictionary={}

func refresh_quality() -> void:
	var level:=int(Engine.get_meta("rro_video",{}).get("surfaces",2))
	var page:=preload("res://runtime3d/look_render.gd").surface_map("coat") if level>0 else null
	material.set_shader_parameter("coat_map",page)
	material.set_shader_parameter("painted",page!=null)

func assembly(parent:Node3D,at:Vector3,title:String,yaw:=0.) -> Node3D:
	var pivot:=Node3D.new()
	parent.add_child(pivot)
	pivot.name=title
	pivot.position=at
	pivot.rotation.y=yaw
	return pivot

func build(parent:Node3D,key:String,draw:Callable) -> MeshInstance3D:
	if not parts.has(key):
		var t:=Trim.new()
		draw.call(t)
		var piece:=t.build(parent,material,key)
		parts[key]=piece.mesh
		return piece
	var node:=MeshInstance3D.new()
	node.name=key
	node.mesh=parts[key]
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func setup(index:int,day:float) -> Node3D:
	name="CityBike"
	# Supply models face +X. The cockpit faces -Z.
	frame.rotation.y=-PI*.5
	add_child(frame)
	material.shader=Trim.MATERIAL
	const Normals=preload("res://runtime3d/normal_pages.gd")
	Normals.bind(material,Normals.TRIM)
	add_to_group("scaled_views")
	refresh_quality()
	material.set_shader_parameter("day",day)
	color=Color(["167f80","d46237","33486b"][clampi(index>>1,0,2)]+ "ad")
	head=BAR+Vector3.UP*(.076 if index%2 else 0.)
	build(frame,"Frame"+str(index),body)
	controls=assembly(frame,head,"Handlebar")
	build(controls,"Fork"+str(index),fork)
	crank=assembly(frame,AXLE,"Crank")
	build(crank,"Chainring",chainring)
	stand=assembly(frame,Vector3(-.055,.31,.314),"Kickstand")
	build(stand,"Prop",prop)
	var plane:=assembly(frame,Vector3.ZERO,"Axles",PI*.5)
	for i in 2:
		var s:float=-1. if i==0 else 1.
		var wheel:=assembly(plane,Vector3.ZERO,"Wheel"+str(i))
		wheels.append(wheel)
		build(wheel,"Wheel",tire)
		var lever:=assembly(controls,Vector3(.162*s,0,-.066),"Brake"+str(i))
		levers.append(lever)
		build(lever,"Lever"+str(i),brake.bind(s))
		pedals.append(build(frame,"Pedal",pedal))
	move(0.,.8,0.,0.)
	return self

func move(distance:float,phase:float,steer:float,pressure:float) -> void:
	spin=wrapf(spin-distance/RADIUS,-PI,PI)
	crank.rotation.x=-phase
	controls.rotation.y=steer
	for i in 2:
		var s:float=1. if i==0 else -1.
		var center:=REAR if i==0 else head+controls.basis*(FRONT-head)
		wheels[i].position=Vector3(-center.z,center.y,center.x)
		wheels[i].rotation=Vector3(0.,0. if i==0 else steer,spin)
		levers[i].rotation.y=s*(.06+.31*pressure)
		pedals[i].position=AXLE+crank.basis*Vector3(-s*.148,s*.15,0.)

func riding(active:bool) -> void:
	stand.rotation.x=-1.47 if active else 0.
	frame.rotation.z=0. if active else .066
	if not active:
		controls.rotation.y=0.
		wheels[1].position=Vector3(-FRONT.z,FRONT.y,0.)
		wheels[1].rotation.y=0.

static func tire(t:Trim) -> void:
	t.rim(.296,.03,0.,RUBBER,-PI,PI,48,10)
	t.rim(.267,.013,0.,STEEL,-PI,PI,44,6)
	t.tube(Vector3(0,0,-.055),Vector3(0,0,.055),.02,ALLOY,12)
	for s:float in [-1.,1.]:
		t.rim(.286,.006,s*.025,Color("d3975a"),-PI,PI,44,5)
		t.rim(.267,.003,s*.012,ALLOY,-PI,PI,44,4)
		t.tube(Vector3(0,0,s*.029),Vector3(0,0,s*.037),.032,STEEL)
	for i in 28:
		var angle:=TAU*i/28.
		var s:=1. if i%2 else -1.
		var rim:=Vector3(sin(angle),cos(angle),0.)
		var offset:=angle+(.74 if i%4<2 else -.74)
		var hub:=Vector3(sin(offset)*.026,cos(offset)*.026,s*.032)
		t.tube(hub,rim*.261,.00225,ALLOY,4)
		if i%14==0:t.tube(rim*.185,rim*.252,.009,BRASS,5)

func body(t:Trim) -> void:
	var joint:=AXLE.lerp(SEAT,.80)
	var upper:=Vector3(0,.826,-.467)
	var lower:=Vector3(0,.696,-.49)
	t.tube(AXLE,joint,.024,color)
	t.tube(joint,SEAT,.016,ALLOY)
	t.tube(joint-Vector3.UP*.02,joint+Vector3.UP*.016,.027,BRASS)
	t.tube(AXLE,lower,.032,color,12)
	t.tube(upper,lower,.036,color,12)
	t.tube(joint-Vector3.UP*.044,upper-Vector3.UP*.044,.021,color)
	t.tube(AXLE.lerp(lower,.48),AXLE.lerp(lower,.78),.033,CREAM)
	t.tube(AXLE.lerp(lower,.73),AXLE.lerp(lower,.76),.034,BRASS)
	t.tube(AXLE-Vector3.RIGHT*.074,AXLE+Vector3.RIGHT*.074,.036,STEEL)
	for s:float in [-1.,1.]:
		var dropout:=REAR+Vector3.RIGHT*s*.049
		t.tube(AXLE+Vector3.RIGHT*s*.026,dropout,.014,color)
		t.tube(joint,dropout,.014,color)
		t.tube(dropout,dropout+Vector3.RIGHT*s*.031,.018,STEEL,6)
		t.tube(dropout,Vector3(s*.093,.722,.651),.01,STEEL)
		t.tube(joint,Vector3(s*.093,.722,.418),.009,STEEL)
		t.tube(Vector3(s*.093,.722,.402),Vector3(s*.093,.722,.815),.012,STEEL)
		t.tube(SEAT+Vector3(s*.034,-.016,.066),SEAT+Vector3(s*.034,.042,.066),.014,STEEL)
		t.tube(SEAT+Vector3(s*.034,-.016,.066),SEAT-Vector3(0.,0.,.105),.007,ALLOY)
	t.place(REAR,0.,PI*.5)
	t.rim(.347,.023,0.,color,-1.68,.75,23,7)
	t.rim(.364,.007,0.,CREAM,-1.68,.75,23,5)
	t.place(Vector3.ZERO)
	saddle(t)
	luggage(t)
	chain(t)

static func saddle(t:Trim) -> void:
	# A narrow nose flares to a softly rolled seat with a contrasting welt.
	var sections:=[[-.143,.019,.021],[-.121,.035,.028],[-.046,.04,.028],[.046,.105,.036],[.095,.106,.04],[.122,.079,.024]]
	for i in sections.size():
		var row:Array=sections[i]
		var begin:=t.points.size()
		for j in 14:
			var a:=TAU*j/14
			t.vertex(SEAT+Vector3(cos(a)*row[1],.039+sin(a)*row[2],row[0]),LEATHER if j<7 else SADDLE)
		if i:t.bridge(begin-14,begin,14)
		if i==0 or i==sections.size()-1:t.face(begin,14)
		if i>0:
			var prev:Array=sections[i-1]
			for s:float in [-1.,1.]:t.tube(SEAT+Vector3(s*prev[1],.039,prev[0]),SEAT+Vector3(s*row[1],.039,row[0]),.003,CREAM,5)

static func luggage(t:Trim) -> void:
	var canvas:=Color("ba6343d8")
	t.plate(Vector3(0,.729,.808),.193,.023,.408,SADDLE)
	for s:float in [-1.,1.]:
		t.place(Vector3(s*.153,.643,.593),0,s*PI*.5)
		t.panel(Vector3(0,0,.045),Vector3(.302,.226,.095),canvas,.036,.01)
		t.panel(Vector3(0,.078,.054),Vector3(.315,.1,.124),LEATHER,.027,.01)
		t.plate(Vector3(0,.003,.05),.262,.008,.008,CREAM)
		for x:float in [-.078,.078]:
			t.plate(Vector3(x,.04,.059),.033,.145,.018,SADDLE)
			t.plate(Vector3(x,.015,.062),.042,.029,.006,BRASS)
			t.plate(Vector3(x,.015,.064),.03,.016,.004,SADDLE)
			t.plate(Vector3(x,.015,.067),.006,.018,.004,BRASS)
	t.place(Vector3(0,.72,.804))
	t.plate(Vector3.ZERO,.101,.039,.024,INK)
	t.plate(Vector3(0.,0.,.008),.078,.026,.01,Color("ff463309"))
	t.place(Vector3.ZERO)

static func chain(t:Trim) -> void:
	# Common external tangents keep the two runs seated on both sprockets.
	var rear:=REAR+GEAR
	var front:=AXLE+GEAR
	var dir:=(rear-front).normalized()
	var slope:=(.106-.036)/rear.distance_to(front)
	for s:float in [-1.,1.]:
		var normal:=dir*slope+dir.cross(Vector3.RIGHT)*s*sqrt(1.-slope*slope)
		var a:=front+normal*.106
		var b:=rear+normal*.036
		t.tube(a,b,.006,INK,6)
		for j in 22:
			var at:=a.lerp(b,(j+.5)/22.)
			t.tube(at,at+Vector3.RIGHT*.008,.004,ALLOY,5)
	t.tube(rear-Vector3.RIGHT*.011,rear+Vector3.RIGHT*.003,.035,STEEL,16)
	t.place(rear,0.,PI*.5)
	t.rim(.036,.006,0.,INK,-PI,PI,20,5)
	t.place(Vector3.ZERO)

static func chainring(t:Trim) -> void:
	t.place(GEAR,0.,PI*.5)
	t.rim(.095,.012,0.,STEEL,-PI,PI,36,6)
	t.rim(.106,.005,0.,INK,-PI,PI,36,5)
	for i in 5:
		var p:=Vector3(sin(TAU*i/5.),cos(TAU*i/5.),0.)
		t.tube(Vector3.ZERO,p*.093,.009,STEEL,6)
		t.tube(p*.086,p*.086+Vector3.BACK*.012,.007,BRASS,6)
	t.place(Vector3.ZERO)
	for s:float in [-1.,1.]:
		var base:=Vector3(-s*.087,0,0)
		var pin:=base+Vector3.UP*s*.15
		t.tube(base,pin,.013,ALLOY)
		t.tube(base,Vector3.ZERO,.018,STEEL)
		t.tube(pin,pin-Vector3.RIGHT*s*.086,.008,STEEL)

static func pedal(t:Trim) -> void:
	t.plate(Vector3(0,0,.044),.11,.024,.088,INK)
	for s:float in [-1.,1.]:
		t.plate(Vector3(0,0,.047*s+.002),.067,.012,.005,BRASS)
		t.tube(Vector3(s*.043,.013,-.042),Vector3(s*.043,.013,.043),.004,STEEL,4)

static func prop(t:Trim) -> void:
	t.tube(Vector3.ZERO,Vector3(-.111,-.29,.056),.01,STEEL)
	t.plate(Vector3(-.111,-.29,.08),.039,.019,.049,INK)

func fork(t:Trim) -> void:
	var crown:=Vector3(0,.706,-.489)-head
	var axle:=FRONT-head
	t.tube(Vector3.ZERO,crown,.019,ALLOY)
	t.tube(Vector3(0,-.035,0),Vector3(0,.027,0),.033,STEEL,12)
	t.tube(Vector3(0,.027,0),Vector3(0,.032,0),.018,BRASS,12)
	t.tube(Vector3(0,.032,0),Vector3(0,.034,0),.009,INK,6)
	t.tube(crown+Vector3.LEFT*.056,crown+Vector3.RIGHT*.056,.025,ALLOY)
	t.place(axle,0.,PI*.5)
	t.rim(.347,.023,0.,color,-.98,.64,20,7)
	t.rim(.364,.007,0.,CREAM,-.98,.64,20,5)
	t.place(Vector3.ZERO)
	for s:float in [-1.,1.]:
		var tip:=axle+Vector3.RIGHT*s*.053
		t.tube(tip,crown+Vector3.RIGHT*s*.053,.018,color)
		t.tube(tip,tip+Vector3.RIGHT*s*.013,.019,ALLOY,6)
		t.tube(Vector3.ZERO,Vector3(.13*s,0.,0.),.014,ALLOY,12)
		t.tube(Vector3(.11*s,0.,0.),Vector3(.183*s,0.,0.),.013,STEEL)
		t.tube(Vector3(.184*s,0.,0.),Vector3(.316*s,0.,0.),.018,SADDLE,12)
		for j in 13:
			t.tube(Vector3((.186+j*.01)*s,0.,0.),Vector3((.194+j*.01)*s,0.,0.),.019,LEATHER,12)
		for x:float in [.179,.311]:
			t.tube(Vector3(x*s,0.,0.),Vector3((x+.008)*s,0.,0.),.021,BRASS,12)
		t.plate(Vector3(s*.162,0,.019),.033,.036,.099,INK)
		t.tube(Vector3(s*.162,-.023,-.066),Vector3(s*.162,.021,-.066),.01,ALLOY)
		# Brake housings curve from each lever toward the fork crown.
		var a:=Vector3(s*.158,-.002,-.068)
		var prev:=a
		for j in range(1,11):
			var p:=a.bezier_interpolate(Vector3(s*.155,-.013,-.256),Vector3(-s*.19,-.088,-.221),crown+Vector3(s*.049,0,0),j*.1)
			t.tube(prev,p,.004,INK,5)
			prev=p
	var beam:=crown+Vector3(0,.056,-.075)
	t.tube(crown,beam,.015,INK)
	t.tube(beam+Vector3.BACK*.03,beam-Vector3.BACK*.03,.048,STEEL,18)
	t.tube(beam-Vector3.BACK*.03,beam-Vector3.BACK*.041,.049,BRASS,18)
	t.tube(beam-Vector3.BACK*.041,beam-Vector3.BACK*.046,.041,Color("fff3bb0a"),18)
	var bell:=Vector3(.092,.025,0.)
	t.tube(bell-Vector3.UP*.023,bell,.025,INK)
	for i in 6:
		t.tube(bell+Vector3.UP*i*.005,bell+Vector3.UP*(i+1)*.005,.029*sqrt(1.-i*i/36.),BRASS,16)
	t.tube(bell+Vector3.UP*.03,bell+Vector3.UP*.033,.006,STEEL,6)
	t.tube(bell,bell+Vector3(.022,-.009,.034),.007,INK)

static func brake(t:Trim,s:float) -> void:
	var elbow:=Vector3(s*.057,0,.003)
	var tip:=Vector3(s*.124,0,.009)
	t.tube(Vector3.ZERO,elbow,.009,STEEL)
	t.tube(elbow,tip,.008,ALLOY)
	t.tube(tip-Vector3.UP*.008,tip+Vector3.UP*.008,.009,ALLOY)
