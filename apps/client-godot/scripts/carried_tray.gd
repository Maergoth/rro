extends "res://scripts/service_props.gd"
## Keep the serving meshes in metres. Only the worker’s pose is scaled.
var racks:=preload("res://scripts/dish_racks.gd").new()

func loads(data: Dictionary) -> Dictionary:
	var result:={}
	var rows:={}
	for row in data.get("pass",[]):rows[row.taskId]=row
	for t in data.get("tasks",[]):
		if t.get("state")!="claimed":continue
		var who:String=str(t.get("claimedByCharacterId",""))
		var ctx:Dictionary=t.get("context",{})
		if ctx.get("cleanCarried") and ctx.get("cleanLoad"):
			result[who]={"id":t.id,"cleanLoad":ctx.cleanLoad}
			continue
		if ctx.get("trashBag") and ctx.get("bagCarried"):
			result[who]={"id":t.id,"trashBag":true}
			continue
		if t.get("activityId")!="server-delivery-seat-match":continue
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

# Drink meshes share the same recipe and level cache as the dining room.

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
	actor.add_child(tray)
	worker.serving=tray
	worker.serving_id=loadout.id
	if loadout.get("cleanLoad") or loadout.get("trashBag"):
		tray.name="RefuseBag" if loadout.get("trashBag") else "CleanRack"
		tray.mesh=racks.sack() if loadout.get("trashBag") else racks.hand_rack(loadout.cleanLoad)
		pose(view,worker)
		return
	tray.mesh=_platter()
	var row:Dictionary=loadout.meal
	var ctx:Dictionary=loadout.ctx
	var meals:Array=ctx.get("meals",row.get("meals",[]))
	var beverages:Array=ctx.get("drinks",[])
	var plates:=0 if ctx.get("drinkOnly") else clampi(meals.size() if meals else int(row.get("quantity",1)),1,2)
	var glass:bool=not beverages.is_empty() or plates==0 or bool(ctx.get("includeDrink",false))
	var details: Dictionary=ctx.get("servingDetails",{})
	for i in plates:
		var part:=row.duplicate()
		if meals:part.meals=meals
		if details and details.course!="drink":part.servingDetails=details
		if ctx.get("omitTomato",false):part.omitTomato=true
		var sides:Array=ctx.get("seatPlan",{}).get("sides",[])
		if sides.size()>i:part.side=str(sides[i])
		var x:float=(i-.5)*.218 if plates>1 else 0.
		_item(tray,serving(part,i),Vector3(x,.014,.025 if glass else 0.),.68 if plates>1 else .88)
	if glass:
		var count:=clampi(beverages.size() if beverages else int(ctx.get("npcGlasses",1)),1,16)
		for i in count:
			var info:Dictionary=beverages[i] if beverages else details if details.get("course")=="drink" else {"id":ctx.get("drinkId","water")}
			var cup:=_glass(info.id,info.get("modifiers",[]),info.get("temperature",""))
			var at:=Vector3(0,.014,-.165 if plates else 0.)
			if count>1:
				var columns:=ceili(sqrt(count))
				var spacing:=.128 if count<=4 else .105 if count<=9 else .082
				var n:=floori(float(i)/columns)
				var x:=i%columns-(mini(columns,count-n*columns)-1)*.5
				var z:=n-(ceili(float(count)/columns)-1)*.5
				at+=Vector3(x,0,z)*spacing
			_item(tray,cup,at,.91 if count<=4 else .76 if count<=9 else .59)
	pose(view,worker)

func pose(view,worker: Dictionary) -> void:
	var tray:Node3D=worker.serving
	var actor:Node3D=worker.actor
	var gait:=float(worker.stride)*TAU
	var sway:=Vector3(-.009*sin(gait),-.008*cos(2.*gait),.004*sin(gait))*float(worker.weight)
	var first:bool=not actor.visible and view.lens.projection==Camera3D.PROJECTION_PERSPECTIVE
	var attach:Node3D=view.lens if first else actor
	if tray.get_parent()!=attach:tray.reparent(attach,false)
	if tray.name=="RefuseBag":
		if first:
			tray.scale=Vector3.ONE*.74
			tray.position=Vector3(.31,-.57,-.56)+sway
			return
		var grip:=Vector3(-.321,.725,.16+sin(gait)*worker.weight*.06)+sway
		tray.position=(grip-Vector3.UP*.45)/view.ACTOR_SCALE
		tray.scale=Vector3.ONE/view.ACTOR_SCALE
		worker.actor.grip("_R",grip/view.ACTOR_SCALE,Vector3(.015,-.072,.046))
		return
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
