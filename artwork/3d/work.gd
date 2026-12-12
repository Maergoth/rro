extends Node3D
## Station-local, time-sampled clips. The caller supplies one actor and a station root.
const Motion = preload("motion.gd")
const TOOLS := {"Prep":"I028","Plate":"T001","Garnish":"I030","Flip":"I034","Wash":"I025"}
const DEMOS := {"I028":"F133","T001":"F132","I030":"F134","I034":"F027","I025":"F034"}
const NAMES := {"Prep":"Prep vegetables","Plate":"Serve with tongs","Garnish":"Add a garnish",
	"Flip":"Turn a pancake","Wash":"Wash dishes","Ring":"Call for service","Till":"Enter an order"}
var person: Node3D
var rig: Skeleton3D
var station: Dictionary
var sequence: String
var anchor: Vector3
var current := 0.0
var surface := .719
var spot := Vector3.ZERO
var tray: Node3D
var food: Node3D
var extra: Node3D
var pieces: Array[Node3D]=[]
var reach_error:=0.0
var time_seconds:=3.2

static func for_key(key: String) -> Array:
	var code:=key.trim_suffix("-alt")
	if code in DEMOS:return [TOOLS.find_key(code)]
	if not code.begins_with("F"):return []
	var n:=int(code.substr(1))
	if n in [9,29] or (n>=131 and n<=136):return ["Prep","Plate","Garnish"]
	if n==27 or (n>=119 and n<=124):return ["Flip"]
	if n==34 or (n>=155 and n<=160):return ["Wash"]
	if n==24 or (n>=95 and n<=100):return ["Till"]
	if n in [5,22] or (n>=77 and n<=82):return ["Ring"]
	return []

func shape(parent: Node3D, at: Vector3, dims: Vector3, color: String, kind: String="ball") -> MeshInstance3D:
	var obj:=MeshInstance3D.new()
	var mesh: PrimitiveMesh
	match kind:
		"box":
			mesh=BoxMesh.new()
			mesh.size=Vector3.ONE
		"disc":
			mesh=CylinderMesh.new()
			mesh.height=1.0
			mesh.radial_segments=24
		_:
			mesh=SphereMesh.new()
			mesh.radial_segments=14
			mesh.rings=8
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(color)
	mat.roughness=.55
	mesh.material=mat
	obj.mesh=mesh
	parent.add_child(obj)
	obj.position=at
	obj.scale=dims
	return obj

func plate(center: Vector3, radius: float) -> Node3D:
	var obj:=Node3D.new()
	add_child(obj)
	obj.position=center
	shape(obj,Vector3.ZERO,Vector3(radius,.018,radius),"#98cec8","disc")
	shape(obj,Vector3.UP*.009,Vector3(radius*.92,.014,radius*.92),"#fff0d4","disc")
	shape(obj,Vector3.UP*.017,Vector3(radius*.75,.004,radius*.75),"#f4d196","disc")
	return obj

func start(lib, code: String, action: String, staff: String, palette: int) -> void:
	sequence=action
	station=lib.index[demo_station(code)]
	person=lib.instantiate(staff)
	add_child(person)
	lib.tint(person,palette)
	rig=person.find_child("Skeleton3D",true,false)
	if TOOLS.has(action):lib.attach(person,TOOLS[action])
	person.rotation.y=PI
	var n:=int(station.code.substr(1))
	var edge:=float(station.footprint[1])*.25
	anchor=Vector3(0,0,edge+.19)
	spot=Vector3(.03,surface,edge-.178)
	match action:
		"Prep":
			time_seconds=2.6
			anchor.x=-.057
			if n==9:spot.z=.089
			food=shape(self,spot+Vector3(0,.031,0),Vector3(.057,.245,.057),"#dc5024","disc")
			food.rotation.z=PI/2
			for i in 5:
				var slice:=shape(self,spot,Vector3(.054,.032,.054),"#ff8731","disc")
				shape(slice,Vector3.UP*.51,Vector3(.71,.035,.71),"#ffb345","disc")
				pieces.append(slice)
		"Plate","Garnish":
			spot.z=.302 if n!=9 else .09
			tray=plate(spot+Vector3(-.17,.011,0),.185 if n!=9 else .14)
			plate(spot+Vector3(.136,.011,0),.143 if n!=9 else .121)
			for i in 4:
				shape(tray,Vector3(-.031+.021*i,.036,-.006+.012*(i%2)),Vector3(.043,.03,.057),"#79a33d")
			food=shape(self,spot,Vector3(.05,.044,.051) if action=="Plate" else Vector3(.034,.025,.032),"#e24324")
			shape(food,Vector3(0,.44,0),Vector3(.68,.23,.46),"#72a236")
		"Flip":
			time_seconds=2.4
			spot=Vector3(.104,.709,edge-.167)
			food=shape(self,spot,Vector3(.172,.024,.172),"#e09340","disc")
			shape(food,Vector3.UP*.52,Vector3(.92,.065,.92),"#b36127","disc")
			shape(food,Vector3.DOWN*.52,Vector3(.92,.065,.92),"#cc7132","disc")
		"Wash":
			time_seconds=3.6
			anchor.x=-.18 if n!=34 else 0.0
			spot=anchor+Vector3(0,.766,-.279)
			tray=plate(spot,.263)
			food=shape(self,spot,Vector3(.099,.048,.078),"#f7b339","box")
			shape(food,Vector3.DOWN*.52,Vector3(1,.19,1),"#2e8a73","box")
			for i in 15:
				pieces.append(shape(self,spot,Vector3.ONE*.023,"#d2f8f2"))
		"Till":
			time_seconds=2.9
			anchor.x=0 if n==24 else -.0915
			spot=Vector3(anchor.x,.858,.098)
			extra=shape(self,spot,Vector3(.099,.002,.003),"#ffefcd","box")
			for i in 4:
				shape(extra,Vector3(0,.37-.23*i,.53),Vector3(.71,.05,.1),"#444a42","box")
		"Ring":
			time_seconds=2.65
			anchor.x=.15
			spot=Vector3(.3195,.84,.203 if n==22 else .013)
			for i in 3:
				var ring:=MeshInstance3D.new()
				var wire:=TorusMesh.new()
				wire.outer_radius=1
				wire.inner_radius=.94
				var mat:=StandardMaterial3D.new()
				mat.albedo_color=Color("#f6c264")
				mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				wire.material=mat
				ring.mesh=wire
				add_child(ring)
				pieces.append(ring)
	person.position=anchor

static func demo_station(key: String) -> String:
	return DEMOS.get(key,key)

# Bend at the knees to match a low counter. Preserve the rest ankle transforms.
func lean(degrees: float, drop: float, yaw: float) -> void:
	var pelvis:=rig.find_bone("Pelvis")
	var base:=rig.get_bone_global_rest(pelvis)
	base.origin.y-=drop
	rig.set_bone_global_pose(pelvis,base)
	for side in ["_R","_L"]:
		var a:=rig.find_bone("Thigh"+side)
		var b:=rig.find_bone("Shin"+side)
		var c:=rig.find_bone("Foot"+side)
		var ankle:=rig.get_bone_global_rest(c)
		var hip:=rig.get_bone_global_pose(a).origin
		var leg:=rig.get_bone_global_rest(b).origin-rig.get_bone_global_rest(a).origin
		var shin:=ankle.origin-rig.get_bone_global_rest(b).origin
		var dist:=hip.y-ankle.origin.y
		var knee:=(leg.length_squared()-shin.length_squared()+dist*dist)/(2*dist)
		var fwd:=sqrt(maxf(0,leg.length_squared()-knee*knee))
		var upper:=Vector3(0,-knee,fwd)
		Motion.apply_delta(rig,a,Basis(Quaternion(leg.normalized(),upper.normalized())))
		Motion.apply_delta(rig,b,Basis(Quaternion(shin.normalized(),(ankle.origin-hip-upper).normalized())))
		rig.set_bone_global_pose(c,ankle)
	Motion.apply_delta(rig,rig.find_bone("Spine"),Motion.orientation(degrees,yaw*.54))
	Motion.apply_delta(rig,rig.find_bone("Head"),Motion.orientation(degrees*.63+13,yaw))
	Motion.apply_delta(rig,rig.find_bone("Apron"),Motion.orientation(-12-drop*180))

func reach(side: String, where: Vector3, pitch: float, yaw:=0.0, tip:=Vector3.ZERO) -> Vector3:
	var tool:=Motion.orientation(pitch,yaw)
	var incline:=float(Motion.INCLINE.get(TOOLS.get(sequence,""),0.0)) if tip!=Vector3.ZERO else 0.0
	var fist:=person.transform.affine_inverse()*where-tool*tip
	var actual:=Motion.arm(rig,side,fist,tool*Motion.orientation(-incline))
	var contact: Vector3=person.transform*(actual+tool*tip)
	reach_error=maxf(reach_error,contact.distance_to(where))
	return contact

func other_hand() -> void:
	Motion.arm(rig,"_L",Vector3(.224,.883,.24),Motion.orientation(-33))

func sample(seconds: float) -> void:
	current=fposmod(seconds/time_seconds,1.0)
	var u:=current
	var off:=u*TAU
	var beat:=.5-.5*cos(off)
	var cut:=.5+.5*cos(off*5)
	reach_error=0
	match sequence:
		"Prep":
			var amount:=smoothstep(.03,.92,u)*(1.0-smoothstep(.925,.999,u))
			lean(29+5*(1-cut),.082+.02*(1-cut),-6+amount*10)
			var prep:=spot+Vector3(.102-.155*amount,.006+.085*cut,0)
			reach("_R",prep,3.5-cut*11,-7,Vector3(0,-.04,.146))
			reach("_L",spot+Vector3(-.135,.08,.006),-43)
			var remaining:=1.0-amount*.68
			food.scale.y=.245*remaining
			food.position.x=spot.x-.1225*(1.0-remaining)
			for i in pieces.size():
				var done:=smoothstep(.09+.2*i,.14+.2*i,u)
				var p:=pieces[i]
				p.visible=done>0.0 and u<.955
				p.position=spot+Vector3(.114-i*.031+.053*done,.032-.013*done,.03*done*(i%2))
				p.rotation.z=PI/2-.53*done
		"Plate","Garnish":
			var move:=smoothstep(.20,.65,u)*(1-smoothstep(.70,.98,u))
			var close:=smoothstep(.085,.19,u)*(1-smoothstep(.605,.685,u))
			var arc:=sin(PI*move)
			var fine:=sequence=="Garnish"
			var source:=spot+Vector3(.136,.052,0)
			var end:=spot+Vector3(-.17,.078,0)
			var contact:=source.lerp(end,move)+Vector3.UP*(arc*.093+.068*(1-smoothstep(0,.13,u))+.068*smoothstep(.89,.999,u))
			lean((39 if fine else 30)-8*arc,.054-.032*arc,move*22-5)
			var actual:=reach("_L" if fine else "_R",contact,23+6*arc,lerpf(-8,51,move) if not fine else lerpf(-53,4,move),Vector3(0,-.0125,.157 if fine else .215))
			Motion.jaws(person,1-close)
			if fine:Motion.arm(rig,"_R",Vector3(-.23,.872,.218),Motion.orientation(-30))
			else:other_hand()
			food.position=source if u<.14 else actual if u<.65 else end
			food.visible=u<.94
		"Flip":
			var t:=clampf((u-.31)/.41,0,1)
			var toss:=4*t*(1-t)
			var lift:=smoothstep(.22,.355,u)*(1-smoothstep(.37,.73,u))
			lean(29-9*lift,.066-.042*lift,3)
			var aim:=spot+Vector3(0,.01+.112*lift,.106*(1-smoothstep(.04,.24,u))+.106*smoothstep(.79,.97,u))
			reach("_R",aim,6-21*lift,0,Vector3(0,-.03,.167))
			other_hand()
			food.rotation.x=PI*t
			food.position=spot+Vector3(0,.03+toss*.245,-.032*toss)
		"Wash":
			var p:=spot+Vector3(.045*cos(off*4),.05+.008*cos(off*4),.039*sin(off*4))
			lean(31+2*sin(off*4),.069,6*cos(off*4))
			tray.rotation.z=.11*sin(off)
			reach("_L",spot+Vector3(-.121,.022,.013),-28)
			food.position=reach("_R",p+Vector3.UP*.052,-38)-Vector3.UP*.052
			food.rotation.y=.32*sin(off*4)
			for i in pieces.size():
				var t:=fposmod(u*2+i*.317,1)
				pieces[i].position=spot+Vector3(cos(i*4.1)*.122,.029+.117*t,sin(i*4.1)*.114)
				pieces[i].scale=Vector3.ONE*(.002+.028*sin(PI*t))
		"Till":
			lean(31+cut*1.6,.025,4*sin(off))
			for sign_x in [-1,1]:
				var hit:=.5+.5*cos(off*4+sign_x*PI/2)
				reach("_R" if sign_x==1 else "_L",spot+Vector3(sign_x*(.09+.021*sin(off)),.046+.045*hit,.021*cos(off*2)),-56)
			var paper:=.001+.123*smoothstep(.52,.87,u)
			extra.scale.y=paper
			extra.position=spot+Vector3(.08,paper*.5-.007,.119)
			extra.visible=u<.96
		"Ring":
			var tap:=pow(maxf(0,sin(u*TAU)),4)
			var press:=float(tap)
			lean(22+17*press,.017+.035*press,-7)
			var target:=spot+Vector3(0,.046+.133*(1-press),.135*(1-press))
			reach("_R",target,-55)
			other_hand()
			for i in pieces.size():
				var phase: float=(u-.24-i*.054)*2.55
				var ring:=pieces[i]
				ring.visible=phase>0 and phase<1
				ring.position=spot+Vector3.UP*(.034+.093*phase)
				ring.scale=Vector3.ONE*maxf(.001,.056+.157*phase)
