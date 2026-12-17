extends RefCounted
## Shared 3D props belong to the room. The authoritative holder determines
## whether each one follows a worker or sits in its bay.
const TOOLS:={"mop":"Mop bucket","broom":"Broom","vacuum":"Vacuum"}
var models:={}
var held:={}
var bays:={}
var dock:=Vector3.ZERO

func sync(view,s:Dictionary,viewer:="") -> void:
	var point=s.layout.get("janitorDock")
	bays=s.layout.get("toolBays",{"mop":{},"broom":{},"vacuum":{}} if point else {})
	if point:dock=Vector3(point.x,0,point.y)*.5
	held.clear()
	for row in s.layout.get("tools",[]):held[row.tool]=row.worker
	for tool in bays:
		if not models.has(tool):
			var sku:String="mop-bucket" if tool=="mop" else tool
			models[tool]=view.place_furniture(view.room,sku,Vector3.ZERO,bays[tool])
			models[tool].name="House"+tool.capitalize()
	update(view,viewer)

func update(view,viewer:="") -> void:
	for tool in models:
		var prop:Node3D=models[tool]
		if not is_instance_valid(prop):continue
		var carrier:Dictionary=view.actors.get(held.get(tool,""),{})
		var placed:String=bays.get(tool,{}).get("objectId","")
		if placed and view.placed.has(placed):view.placed[placed].visible=carrier.is_empty()
		prop.visible=bays.has(tool) and (placed=="" or not carrier.is_empty())
		if not prop.visible:continue
		if carrier:
			var body:Node3D=carrier.actor
			# A first-person carrier can strafe and look around independently
			# of the hidden avatar. Anchor the cart to this exact camera frame.
			var local:bool=viewer!="" and held[tool]==viewer and view.eye_view
			var point:Vector3=view.lens.position if local else body.position
			point.y=0.
			prop.rotation.y=view.lens.rotation.y+PI if local else body.rotation.y
			var offset:=Vector3(.35,0,.26 if tool=="mop" else .16)
			prop.position=point+offset.rotated(Vector3.UP,prop.rotation.y)
		else:
			prop.rotation.y=0.
			prop.position=dock+{"mop":Vector3(.235,0,.225),"broom":Vector3(-.2,0,-.2),"vacuum":Vector3(-.22,0,.23)}[tool]

func perspective(view,on:bool) -> void:
	view.eye_level(on)
