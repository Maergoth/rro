extends RefCounted
## Shared 3D props belong to the room. The authoritative holder determines
## whether each one follows a worker or sits in its bay.
const TOOLS:={"mop":"Mop bucket","broom":"Broom","vacuum":"Vacuum"}
var models:={}
var held:={}
var dock:=Vector3.ZERO

func sync(view,s:Dictionary,viewer:="") -> void:
	var point=s.layout.get("janitorDock")
	if not point:return
	dock=Vector3(point.x,0,point.y)*.5
	held.clear()
	for row in s.layout.get("tools",[]):held[row.tool]=row.worker
	if models.is_empty():
		view.load_supplies()
		for tool in TOOLS:
			var p:=Node3D.new()
			p.name="House"+tool.capitalize()
			view.room.add_child(p)
			models[tool]=p
			var sku:String={"mop":"wringer-bucket-01","broom":"push-broom-01","vacuum":"upright-vacuum-01"}[tool]
			if view.supply_index.has(sku):view.mounted_art(p,sku,Vector3.ZERO)
			if tool=="mop" and view.supply_index.has("string-mop-01"):
				var mop:Node3D=view.mounted_art(p,"string-mop-01",Vector3(-.08,.13,0))
				mop.rotation.z=.13
	update(view,viewer)

func update(view,viewer:="") -> void:
	for tool in models:
		var prop:Node3D=models[tool]
		if not is_instance_valid(prop):continue
		var carrier:Dictionary=view.actors.get(held.get(tool,""),{})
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
