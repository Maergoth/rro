extends RefCounted
## The wash clock is server-owned. Reuse the same five-second gesture from
## either side of the sink, with detailed lather only for the person washing.
const Props=preload("res://scripts/service_props.gd")
const DURATION:=5000.
var until:=0
var rig:Node3D
var palms:Array[MeshInstance3D]=[]
var foam:MeshInstance3D
var drops:Array[MeshInstance3D]=[]
var server_end:=0

static func stage(left:float) -> String:
	return "Wet hands" if left>4300. else "Lather" if left>3350. else "Scrub" if left>1250. else "Rinse"

static func scrubbing(t:float) -> float:
	return smoothstep(.6,1.28,t)*(1.-smoothstep(3.62,4.28,t))

static func pose(actor,actor_scale:float,end:int) -> void:
	var t:=(DURATION-float(end-Time.get_ticks_msec()))*.001
	if t<0. or t>5.:return
	var scrub:=scrubbing(t)
	var travel:=.041*sin(14.*t)*scrub
	var motion:=smoothstep(0.,.38,t)*(1.-smoothstep(4.62,5.,t))
	actor.orient("Spine",Basis.from_euler(Vector3(.1*motion,0.,0.)))
	for side in [-1.,1.]:
		var wrist:=Vector3(side*(.067-.054*scrub)+.012*sin(t*6.),1.04+.026*side*scrub,.324-side*travel)
		actor.grip("_L" if side>0 else "_R",Vector3(side*.25,.77,.1).lerp(wrist,motion)/actor_scale,Vector3(side*.04,-.02,.08))

func stop() -> void:
	if is_instance_valid(rig):rig.hide()
	until=0

func sync(s:Dictionary) -> bool:
	var end:=int(s.get("hygiene",{}).get("washingUntil",0))
	var now:=int(s.get("serverTime",0))
	if end<=now:
		var cancelled:=server_end>now
		server_end=0
		stop()
		return cancelled
	server_end=end
	until=Time.get_ticks_msec()+end-now
	return false

func _mesh(m:Mesh) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.layers=1<<18
	node.mesh=m
	node.material_override=Props.hand_material()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(node)
	return node

func _build(room,view) -> void:
	rig=Node3D.new()
	rig.name="WashHands"
	view.lens.add_child(rig)
	var art=view.serving_trays
	var look:Dictionary=view.appearance.account(room.local_actor)
	var skin:=Color(view.appearance.SKIN[look.tone])
	var tone:=skin.to_html(false)
	var shade:=skin.darkened(.09).to_html(false)
	var cuff:=Color(look.primary if look.apron==2 else look.secondary)
	var nail:=skin.lerp(Color("ffe6cd"),.32).to_html(false)
	palms.clear()
	drops.clear()
	for side in [-1.,1.]:
		art._start()
		art._part("ball",Vector3(0,0,.004),Vector3(.044,.021,.048),tone)
		art._part("ball",Vector3(0,-.004,.064),Vector3(.033,.024,.062),tone)
		art._part("ball",Vector3(0,-.011,.166),Vector3(.048,.04,.116),cuff.to_html(false))
		art._part("disk",Vector3(0,-.007,.099),Vector3(.042,.013,.033),cuff.lightened(.14).to_html(false),Vector3(PI*.5,0,0))
		for finger in 4:
			var x:float=side*(finger-1.5)*.019
			var length:float=[.067,.076,.071,.058][finger]
			art._part("ball",Vector3(x,0,-.042),Vector3(.011,.012,.03),tone)
			art._part("ball",Vector3(x,-.006,-length),Vector3(.0095,.009,.023),tone,Vector3(-.3,0,0))
			art._part("ball",Vector3(x,.001,-length-.007),Vector3(.006,.002,.009),nail,Vector3(-.3,0,0))
		art._part("ball",Vector3(-side*.036,-.011,.005),Vector3(.018,.015,.035),shade,Vector3(0,.49*side,0))
		art._part("ball",Vector3(-side*.052,-.017,-.019),Vector3(.012,.012,.026),tone)
		palms.append(_mesh(art._finish("washing/%s/%s"%[tone,side])))
	art._start()
	for i in 42:
		var a:=i*2.4
		var p:=Vector3(.043*cos(a),.006+.028*sin(a),-.088+i*.0038)
		art._part("pearl",p,Vector3.ONE*(.008+.006*sin(i*6.7)),"f8ffff" if i%3 else "bddfec")
	foam=_mesh(art._finish("wash-foam"))
	art._start()
	art._part("pearl",Vector3.ZERO,Vector3(.003,.009,.003),"a5dded")
	var drop:Mesh=art._finish("tap-droplet")
	for i in 14:drops.append(_mesh(drop))

func animate(room,view) -> void:
	var t:=(DURATION-float(until-Time.get_ticks_msec()))*.001
	if t>=5.:
		stop()
		return
	if not is_instance_valid(rig):_build(room,view)
	rig.show()
	var reach:=smoothstep(0.,.38,t)*(1.-smoothstep(4.62,5.,t))
	var rinse:=smoothstep(3.62,4.28,t)
	var scrub:=scrubbing(t)
	var origin:=Vector3(.012*sin(t*6.),-.43+.278*reach,-.29)
	var travel:=.041*sin(14.*t)*scrub
	for i in 2:
		var side:=float(i*2-1)
		var palm:=palms[i]
		palm.position=origin+Vector3(side*(.067-.054*scrub),side*.023*scrub,side*travel)
		palm.rotation=Vector3(.1*cos(t*5.),side*(.27+.12*sin(t*5.)),PI if i==0 else 0.)
		palm.rotation.z+=.52*scrub*sin(t*4.)
	foam.position=origin
	foam.scale=Vector3.ONE*maxf(.001,smoothstep(.62,1.62,t)*(1.-rinse))
	for i in drops.size():
		var d:=fposmod(4.8*t+i*.46,1.)
		drops[i].position=origin+Vector3(.049*cos(i*2.4),-.025-.125*d*d,.068*sin(i*4.1))
		drops[i].visible=scrub<.94 or i%5==0
