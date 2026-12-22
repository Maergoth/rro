extends "res://scripts/service_props.gd"
## Keep the serving meshes in metres. Only the worker’s pose is scaled.
var racks:=preload("res://scripts/dish_racks.gd").new()
var side_dishes:=preload("res://scripts/hot_hold.gd").new()

func loads(data: Dictionary) -> Dictionary:
	var result:={}
	var rows:={}
	var runs:={}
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
		if ctx.get("drinkRun") and ctx.get("drinkOnly") and ctx.get("drinkCarried"):
			if not runs.has(who):runs[who]=[]
			runs[who].append(t)
			continue
		result[who]={"id":t.id,"meal":rows.get(t.id,ctx),"ctx":ctx}
	for who in runs:
		var loadout:=_drink_run(runs[who])
		if loadout:result[who]=loadout
	if data.get("stockCarry"):
		result[data.stockCarry.workerId]=stock_load(data.stockCarry)
	for pan in data.get("kitchen",{}).get("sidePans",[]):
		if pan.get("carrier"):result[pan.carrier]={"id":"side/"+pan.id,"pan":pan}
	return result

# A run is one physical tray, even when the server tracks several destinations.
# Snapshot priority can change on arrival. Keep the glasses in pour order.
func _drink_run(tickets:Array) -> Dictionary:
	tickets.sort_custom(func(a,b):
		var earlier:int=a.get("createdAt",0)
		var later:int=b.get("createdAt",0)
		return earlier<later if earlier!=later else a.id<b.id)
	var run:String=tickets[0].context.drinkRun
	var drinks:=[]
	var handed:=[]
	var ids:=[]
	for ticket in tickets:
		var ctx:Dictionary=ticket.context
		if ctx.drinkRun!=run:continue
		ids.append(ticket.id)
		var given:Array=ctx.get("handedOut",[])
		for i in ctx.drinks.size():
			drinks.append(ctx.drinks[i])
			handed.append(int(given[i]) if i<given.size() else 0)
	if not handed.has(0):return {}
	# A partial handoff can free space for another round. Reuse empty
	# places before the renderer's 16-glass limit can hide a new drink.
	if drinks.size()>16:
		for i in range(handed.size()-1,-1,-1):
			if handed[i]:
				handed.remove_at(i)
				drinks.remove_at(i)
	return {"id":"run/%s/%s"%[run,hash([ids,drinks])],"meal":{},
		"ctx":{"drinkOnly":true,"drinks":drinks,"handedOut":handed}}

func stock_load(carry:Dictionary) -> Dictionary:
	return {"id":"stock/%s/%s/%d"%[carry.kind,carry.item,carry.count],"stock":carry}

func _tote(kind:String) -> ArrayMesh:
	var key:="stock/"+kind
	if meshes.has(key):return meshes[key]
	var trim:="ad4230" if kind=="protein" else "187a68"
	var lid:="dc7653" if kind=="protein" else "52b691"
	_start()
	_part("box",Vector3.ZERO,Vector3(.191,.065,.115),"cfdbd5")
	_part("box",Vector3.UP*.048,Vector3(.198,.008,.122),"92aaa6")
	_part("box",Vector3.UP*.066,Vector3(.203,.009,.127),trim)
	_part("box",Vector3.UP*.077,Vector3(.194,.004,.118),lid)
	_part("box",Vector3.UP*.082,Vector3(.105,.001,.04),"fff8db")
	for side in [-1.,1.]:
		_part("box",Vector3(.205*side,.01,0),Vector3(.016,.013,.066),trim)
		_part("box",Vector3(0,.081,.108*side),Vector3(.19,.004,.005),trim)
	return _textured(key,"resin")

func _platter() -> ArrayMesh:
	if meshes.has("tray"):return meshes.tray
	_start()
	_part("bowl",Vector3(0,-.011,0),Vector3(.239,.012,.239),"233444")
	_part("disk",Vector3.ZERO,Vector3(.239,.007,.239),"d49142")
	_part("disk",Vector3.UP*.007,Vector3(.231,.004,.231),"304456")
	_part("disk",Vector3.UP*.011,Vector3(.212,.002,.212),"415665")
	return _textured("tray","rubber")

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
	var handed:Array=loadout.get("ctx",{}).get("handedOut",[])
	var key:String=loadout.get("id","")
	if handed:key+=str(handed)
	if worker.get("serving_id","")==key:return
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
	worker.serving_id=key
	if loadout.get("pan"):
		tray.name="SidePan"
		tray.mesh=side_dishes.side_pan(loadout.pan.sideId,loadout.pan.remaining)
		pose(view,worker)
		return
	if loadout.get("stock"):
		var stock:Dictionary=loadout.stock
		tray.name="StockTote"
		tray.mesh=_tote(stock.kind)
		var tag:=Label3D.new()
		tag.text="%d   ·   %s"%[stock.count,"GRILL" if stock.kind=="protein" else "PREP"]
		tag.pixel_size=.00085
		tag.font_size=33
		tag.outline_size=0
		tag.modulate=Color("163746")
		tag.rotation.x=-PI*.5
		tag.position=Vector3.UP*.084
		tray.add_child(tag)
		pose(view,worker)
		return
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
		if i<handed.size() and handed[i]:continue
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
			if plates+i<handed.size() and handed[plates+i]:continue
			var info:Dictionary=beverages[i] if beverages else details if details.get("course")=="drink" else {"id":ctx.get("drinkId","water")}
			var cup:=preload("res://scripts/bar_glass.gd").make(self,info,6) if info.get("glass") and info.get("color") else _glass(info.id,info.get("modifiers",[]),info.get("temperature",""))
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
	if first:
		# Keep the load at hand height and clear of the reticle. Cancel
		# head tilt on both the mesh and its offset, retaining body yaw.
		var offset:=Vector3(.234,-.39,-.46)
		var factor:=.84
		if tray.name=="StockTote":
			offset=Vector3(.203,-.39,-.48)
			factor=.75
		elif tray.name=="RefuseBag":
			offset=Vector3(.31,-.57,-.56)
			factor=.74
		var level:=attach.global_basis.inverse()*Basis(Vector3.UP,attach.global_rotation.y)
		tray.transform=Transform3D(level.scaled(Vector3.ONE*factor),level*(offset+sway))
		return
	tray.rotation=Vector3.ZERO
	tray.scale=Vector3.ONE/view.ACTOR_SCALE
	if tray.name=="RefuseBag":
		var grip:=Vector3(-.321,.725,.16+sin(gait)*worker.weight*.06)+sway
		tray.position=(grip-Vector3.UP*.45)/view.ACTOR_SCALE
		worker.actor.grip("_R",grip/view.ACTOR_SCALE,Vector3(.015,-.072,.046))
		return
	var center:=Vector3(0,.918,.374)+sway
	tray.position=center/view.ACTOR_SCALE
	for direction in [-1.,1.]:
		var point:=center+Vector3(direction*.215,-.016,-.035)
		worker.actor.grip("_L" if direction>0 else "_R",point/view.ACTOR_SCALE,Vector3(-direction*.037,-.009,.068))
