extends RefCounted
## Shared 3D props belong to the room. The authoritative holder determines
## whether each one follows a worker or sits in its bay.
const TOOLS:={"mop":"Mop bucket","broom":"Broom","vacuum":"Vacuum"}
var models:={}
var held:={}
var bays:={}
var dock:=Vector3.ZERO
var mop_worker:=""

func sync(view,s:Dictionary,viewer:="") -> void:
	var point=s.layout.get("janitorDock")
	bays=s.layout.get("toolBays",{"mop":{},"broom":{},"vacuum":{}} if point else {})
	if point:dock=Vector3(point.x*.5,float(point.get("elevation",0.)),point.y*.5)
	var last:=mop_worker
	mop_worker=""
	held.clear()
	for row in s.layout.get("tools",[]):
		held[row.tool]=row.worker
		if row.tool=="mop" and str(row.worker).begins_with("npc/"):
			mop_worker=row.worker.trim_prefix("npc/")
			if view.coworkers.crew.has(mop_worker):
				view.coworkers.crew[mop_worker].mop=bool(row.get("mopping",false))
	if last and last!=mop_worker:
		var former:Dictionary=view.coworkers.crew.get(last,{})
		former.erase("mop")
		former.erase("mop_mix")
		if is_instance_valid(models.get("mop")):
			models.mop.get_node("StringMop").transform=Transform3D(Basis(Vector3.BACK,.13),Vector3(-.08,.13,0))
	for tool in bays:
		if not is_instance_valid(models.get(tool)):
			var sku:String="mop-bucket" if tool=="mop" else tool
			models[tool]=view.place_furniture(view.room,sku,Vector3.ZERO,bays[tool])
			models[tool].name="House"+tool.capitalize()
	update(view,viewer)

func update(view,viewer:="") -> void:
	for tool in models:
		var prop:Node3D=models[tool]
		if not is_instance_valid(prop):continue
		var carrier:Dictionary=view.actors.get(held.get(tool,""),{})
		var npc:bool=tool=="mop" and not mop_worker.is_empty()
		if npc:carrier=view.coworkers.crew.get(mop_worker,{})
		var placed:String=bays.get(tool,{}).get("objectId","")
		if placed and view.placed.has(placed):view.placed[placed].visible=carrier.is_empty()
		prop.visible=bays.has(tool) and (placed=="" or not carrier.is_empty())
		if not prop.visible:continue
		if npc:continue # Follows the crew's animated pose, including while a sheet is open.
		if carrier:
			var body:Node3D=carrier.actor
			# A first-person carrier can strafe and look around independently
			# of the hidden avatar. Anchor the cart to this exact camera frame.
			var local:bool=viewer!="" and held[tool]==viewer and view.eye_view
			var point:Vector3=view.lens.position if local else body.position
			point.y=body.position.y
			prop.rotation.y=view.lens.rotation.y+PI if local else body.rotation.y
			var offset:=Vector3(.35,0,.26 if tool=="mop" else .16)
			prop.position=point+offset.rotated(Vector3.UP,prop.rotation.y)
		else:
			prop.rotation.y=0.
			prop.position=dock+{"mop":Vector3(.235,0,.225),"broom":Vector3(-.2,0,-.2),"vacuum":Vector3(-.22,0,.23)}[tool]

# Keep the wringer beside the worker and drive both wrists from a single
# rigid shaft. Only the small server-side pickup/scrub/return state is shared.
func move_mop(g:Dictionary,delta:float) -> void:
	var prop:Node3D=models.get("mop")
	if not is_instance_valid(prop):return
	var yaw:float=g.actor.rotation.y
	g.mop_mix=move_toward(g.get("mop_mix",0.),1. if g.mop and g.weight<.2 else 0.,delta*1.8)
	prop.rotation.y=yaw
	prop.position=g.actor.position+Vector3(-.36,0,lerpf(.27,.05,g.mop_mix)).rotated(Vector3.UP,yaw)

func pose_mop(view,g:Dictionary) -> void:
	var prop:Node3D=models.get("mop")
	if not is_instance_valid(prop):return
	var mop:Node3D=prop.get_node("StringMop")
	var t:=smoothstep(0.,1.,g.mop_mix)
	var a:=float(g.clock)*3.4
	var sway:=sin(a)
	var reach:=cos(a*2.)
	var cart:=Vector3(-.36,0,lerpf(.27,.05,g.mop_mix))
	var foot:Vector3=(cart+Vector3(-.08,.13,0)*prop.scale).lerp(Vector3(sway*.23,.018,.65+.105*reach),t)
	foot.y+=.24*sin(PI*t)
	var up:Vector3=Vector3(-.3,1.08,.24).lerp(Vector3(-.07+.076*sway,1.14-.03*reach,.21+.04*reach),t)
	var shaft:=(up-foot).normalized()
	mop.transform=Transform3D(Basis(Quaternion(Vector3.UP,shaft)),(foot-cart)/prop.scale)
	if t>0.:
		g.actor.orient("Spine",Basis.from_euler(Vector3(.13+.04*reach,.11*sway,-sway*.055)*t))
		g.actor.orient("Head",Basis.from_euler(Vector3(.27,-.07*sway,0)*t))
	g.actor.grip("_R",up/view.ACTOR_SCALE,Vector3(.06,-.035,.08))
	if t>.05:
		g.actor.grip("_L",(up-shaft*.275)/view.ACTOR_SCALE,Vector3(-.06,-.035,.065))

func perspective(view,on:bool) -> void:
	view.eye_level(on)
