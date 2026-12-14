extends "res://scripts/service_props.gd"
## Keep the serving meshes in metres. Only the worker’s pose is scaled.

func loads(data: Dictionary) -> Dictionary:
	var result:={}
	var rows:={}
	for row in data.get("pass",[]):rows[row.taskId]=row
	for t in data.get("tasks",[]):
		if t.get("activityId")!="server-delivery-seat-match" or t.get("state")!="claimed":continue
		var who:String=str(t.get("claimedByCharacterId",""))
		var ctx:Dictionary=t.get("context",{})
		if not ctx.get("drinkCarried") and int(t.get("phaseIndex",0))<1:continue
		result[who]={"id":t.id,"meal":rows.get(t.id,ctx),"ctx":ctx}
	return result

func _platter() -> ArrayMesh:
	if meshes.has("tray"):return meshes.tray
	_start()
	_part("bowl",Vector3(0,-.011,0),Vector3(.239,.012,.239),"233444")
	_part("disk",Vector3.ZERO,Vector3(.239,.007,.239),"d49142")
	_part("disk",Vector3.UP*.007,Vector3(.231,.004,.231),"304456")
	_part("disk",Vector3.UP*.011,Vector3(.212,.002,.212),"415665")
	return _finish("tray")

func _glass(id: String) -> ArrayMesh:
	var key:="drink/"+id
	if meshes.has(key):return meshes[key]
	var color:String={"berry":"af335c","soda":"78391f","sunset":"f27a31","orange":"fab325","lime":"8bc14d"}.get(id,"ce6c38")
	_start()
	_part("disk",Vector3.UP*.008,Vector3(.044,.008,.044),"8fbabe")
	_part("bowl",Vector3.UP*.083,Vector3(.054,.073,.054),color)
	_part("disk",Vector3.UP*.156,Vector3(.055,.005,.055),"e6f4ea")
	_part("disk",Vector3.UP*.16,Vector3(.049,.002,.049),color)
	_part("box",Vector3(-.025,.091,.033),Vector3(.004,.052,.004),"fff0cb",Vector3(.14,0,0))
	for i in 3:
		_part("box",Vector3(.025*cos(i*2.),.163,.025*sin(i*2.)),Vector3(.012,.007,.012),"cbede7",Vector3(.05,i,.09))
	_part("disk",Vector3(.033,.193,.011),Vector3(.004,.055,.004),"dd3f48",Vector3(0,0,-.21))
	if id!="soda":
		_part("disk",Vector3(-.044,.176,0),Vector3(.029,.005,.029),"b8da53",Vector3(1.5,.21,0))
	return _finish(key)

func _item(parent: Node3D,mesh: ArrayMesh,at: Vector3,factor: float) -> void:
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	parent.add_child(item)
	item.position=at
	item.scale=Vector3.ONE*factor

func clear(worker: Dictionary) -> void:
	if worker.has("serving"):
		worker.serving.free()
		worker.erase("serving")
		worker.erase("serving_id")

func sync(view,worker: Dictionary,loadout: Dictionary) -> void:
	if worker.get("serving_id","")==loadout.get("id",""):return
	clear(worker)
	var actor=worker.actor
	var free_hands:=loadout.is_empty() and not worker.has("tub")
	for piece in actor.active.get("tray",[]):piece.visible=free_hands
	for link in actor.rig.get_children():
		if link is BoneAttachment3D and link.name.begins_with("Equip_") and "Hand" in link.name:link.visible=free_hands
	if loadout.is_empty():return
	var tray:=MeshInstance3D.new()
	tray.name="ServingTray"
	tray.mesh=_platter()
	actor.add_child(tray)
	worker.serving=tray
	worker.serving_id=loadout.id
	var row:Dictionary=loadout.meal
	var ctx:Dictionary=loadout.ctx
	var plates:=0 if ctx.get("drinkOnly") else clampi(int(row.get("quantity",1)),1,2)
	var glass:bool=plates==0 or bool(ctx.get("includeDrink",false))
	for i in plates:
		var part:=row.duplicate()
		var sides:Array=ctx.get("seatPlan",{}).get("sides",[])
		if sides.size()>i:part.side=str(sides[i])
		var x:float=(i-.5)*.218 if plates>1 else 0.
		_item(tray,serving(part),Vector3(x,.014,.025 if glass else 0.),.68 if plates>1 else .88)
	if glass:
		_item(tray,_glass(str(ctx.get("drinkId","soda"))),Vector3(0,.014,-.165 if plates else 0.),.92)
	pose(view,worker)

func pose(view,worker: Dictionary) -> void:
	var tray:Node3D=worker.serving
	var actor:Node3D=worker.actor
	var gait:=float(worker.stride)*TAU
	var sway:=Vector3(-.009*sin(gait),-.008*cos(2.*gait),.004*sin(gait))*float(worker.weight)
	var first:bool=not actor.visible and view.lens.projection==Camera3D.PROJECTION_PERSPECTIVE
	var attach:Node3D=view.lens if first else actor
	if tray.get_parent()!=attach:tray.reparent(attach,false)
	if first:
		tray.scale=Vector3.ONE*.84
		tray.position=Vector3(.12,-.30,-.49)+sway
		tray.rotation.x=.12
		return
	var center:=Vector3(0,.918,.374)+sway
	tray.position=center/view.ACTOR_SCALE
	tray.rotation=Vector3.ZERO
	tray.scale=Vector3.ONE/view.ACTOR_SCALE
	for direction in [-1.,1.]:
		var point:=center+Vector3(direction*.215,-.016,-.035)
		worker.actor.grip("_L" if direction>0 else "_R",point/view.ACTOR_SCALE,Vector3(-direction*.037,-.009,.068))
