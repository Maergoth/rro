extends RefCounted
## Shared 3D props belong to the room. The authoritative holder determines
## whether each one follows a worker or sits in its bay.
const TOOLS:={"mop":"Mop bucket","broom":"Broom","vacuum":"Vacuum"}
var models:={}
var ceiling:Node3D
var held:={}
var dock:=Vector3.ZERO

func sync(view,s:Dictionary) -> void:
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
	update(view)

func update(view) -> void:
	for tool in models:
		var prop:Node3D=models[tool]
		if not is_instance_valid(prop):continue
		var carrier:Dictionary=view.actors.get(held.get(tool,""),{})
		if carrier:
			var body:Node3D=carrier.actor
			prop.rotation.y=body.rotation.y
			var offset:=Vector3(.35,0,.26 if tool=="mop" else .16)
			prop.position=body.position+offset.rotated(Vector3.UP,body.rotation.y)
		else:
			prop.rotation.y=0.
			prop.position=dock+{"mop":Vector3(.235,0,.225),"broom":Vector3(-.2,0,-.2),"vacuum":Vector3(-.22,0,.23)}[tool]

func _tile(origin:Vector3,dims:Vector3,tint:Color) -> void:
	var tile:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dims
	tile.mesh=mesh
	var material:=StandardMaterial3D.new()
	material.albedo_color=tint
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tile.material_override=material
	tile.position=origin
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ceiling.add_child(tile)

func perspective(view,on:bool) -> void:
	if on and not is_instance_valid(ceiling):
		ceiling=Node3D.new()
		ceiling.name="InteriorCeiling"
		view.room.add_child(ceiling)
		var size:Vector2=view.map_size
		_tile(Vector3(size.x*.5,2.69,size.y*.5),Vector3(size.x,.08,size.y),Color("e6dfce"))
		for x in range(1,ceili(size.x),2):
			_tile(Vector3(x,2.65,size.y*.5),Vector3(.035,.03,size.y),Color("bda888"))
			for z in range(1,ceili(size.y),4):
				if x%4==1:_tile(Vector3(x,2.62,z),Vector3(.9,.055,.4),Color("fff6da"))
		for z in range(1,ceili(size.y),2):
			_tile(Vector3(size.x*.5,2.65,z),Vector3(size.x,.03,.035),Color("bda888"))
	if is_instance_valid(ceiling):ceiling.visible=on
	for span in view.walls:
		var wall:Node3D=span[0]
		if wall.has_meta("cut_height"):
			var short:float=wall.get_meta("cut_height")
			wall.scale.y=short*(view.WALL_HEIGHT/.98 if on else 1.)
