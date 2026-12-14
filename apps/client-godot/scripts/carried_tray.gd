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

func _glass(id: String,toppings:Array=[],temperature:="") -> ArrayMesh:
	var key:="drink/"+id+"/"+temperature+"/"+",".join(toppings)
	if meshes.has(key):return meshes[key]
	var color:String="ce6c38"
	match id:
		"berry","pink-lemonade","berry-shake","hibiscus","red-wine":color="af335c"
		"cola","diet-cola","root-beer","rum-cola","cherry-cola","vanilla-cola":color="78391f"
		"coffee","cold-brew","espresso","hot-cocoa":color="4f2c22"
		"mocha","latte","chocolate-shake":color="bb865c"
		"water","sparkling","soda":color="96d9ea"
		"lime","melon-cooler","mint-tea":color="8bc14d"
		"sunset","sunrise","ginger-mule","peach-bellini","island":color="f27a31"
		"banana-shake","vanilla-shake","white-wine":color="ffe2a4"
		"orange","orange-juice","lemonade","apple-juice","lager","citrus-sour","ginger-ale":color="fab325"
	_start()
	_part("disk",Vector3.UP*.008,Vector3(.044,.008,.044),"8fbabe")
	var warm:=temperature in ["warm","hot","extra-hot"]
	_part("bowl",Vector3.UP*.083,Vector3(.054,.073,.054),"ffe8bd" if warm else color)
	_part("disk",Vector3.UP*.156,Vector3(.055,.005,.055),"e6f4ea")
	_part("disk",Vector3.UP*.16,Vector3(.049,.002,.049),color)
	_part("box",Vector3(-.025,.091,.033),Vector3(.004,.052,.004),"fff0cb",Vector3(.14,0,0))
	if warm:
		for i in 9:
			var angle:float=i*PI/8
			_part("ball",Vector3(.041+.039*sin(angle),.087+.043*cos(angle),0),Vector3(.01,.012,.009),"ffe8bd")
	else:
		for i in 3:
			_part("box",Vector3(.025*cos(i*2.),.163,.025*sin(i*2.)),Vector3(.012,.007,.012),"cbede7",Vector3(.05,i,.09))
		_part("disk",Vector3(.033,.193,.011),Vector3(.004,.055,.004),"dd3f48",Vector3(0,0,-.21))
	var separate:Array=[]
	var portions:=_portions(toppings,separate)
	for i in separate.size():
		_ramekin(Vector3(-.081,0.,.057*i),separate[i])
	for n in portions.size():
		var garnish:String=portions[n]
		var extra:bool=n>0 and garnish==portions[n-1]
		match garnish:
			"lemon-wedge","lime-wedge":
				var p:=Vector3(-.029 if extra else -.044,.176,.031 if extra else 0.)
				_part("disk",p,Vector3(.029,.005,.029),"8fb42e" if garnish=="lime-wedge" else "ffbb26",Vector3(1.50,0,0))
				_part("disk",p,Vector3(.024,.006,.024),"d6ee84" if garnish=="lime-wedge" else "fff594",Vector3(1.50,0,0))
			"cherry":
				var x:=.019 if extra else -.009
				_part("ball",Vector3(x,.174,.037),Vector3.ONE*.014,"c82437")
				_part("disk",Vector3(x+.005,.193,.037),Vector3(.002,.017,.002),"6a472b",Vector3(0,0,-.31))
			"mint":
				for i in [-1,1]:_part("ball",Vector3(.014*i,.178,.028 if extra else -.028),Vector3(.014,.006,.025),"6ea637",Vector3(.35,.51*i,0))
			"cream":
				_part("disk",Vector3.UP*(.167 if extra else .162),Vector3(.045,.002,.045),"f6dbab")
			"cinnamon","sugar","honey","caramel","sprinkles":
				var level:=.209 if "whipped-cream" in portions else .166
				if extra:level+=.005
				for i in 10:
					var shade: String={"cinnamon":"905126","sugar":"fffbd6","honey":"eb9b25","caramel":"b16023"}.get(garnish,["e24257","81b559","ffc923"][i%3])
					_part("box",Vector3(.018*cos(i*2.4),level,.015*sin(i*2.4)),Vector3(.003,.002,.002),shade,Vector3(0,i,0))
			"whipped-cream":
				if extra:_part("ball",Vector3.UP*.188,Vector3(.049,.035,.049),"fff5d7")
				else:
					for i in 3:_part("ball",Vector3.UP*(.174+i*.014),Vector3(.041-i*.011,.014,.041-i*.011),"fff5d7")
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
	var details: Dictionary=ctx.get("servingDetails",{})
	for i in plates:
		var part:=row.duplicate()
		if details and details.course!="drink":part.servingDetails=details
		if ctx.get("omitTomato",false):part.omitTomato=true
		var sides:Array=ctx.get("seatPlan",{}).get("sides",[])
		if sides.size()>i:part.side=str(sides[i])
		var x:float=(i-.5)*.218 if plates>1 else 0.
		_item(tray,serving(part),Vector3(x,.014,.025 if glass else 0.),.68 if plates>1 else .88)
	if glass and ctx.has("npcGlasses"):
		var count:=clampi(int(ctx.npcGlasses),1,4)
		for i in count:
			var cup:=preload("res://scripts/table_glass.gd").new()
			tray.add_child(cup)
			cup.fill_with(str(details.id if details.get("course")=="drink" else ctx.get("drinkId","soda")))
			var at:=Vector3(0,.014,-.165 if plates else 0.)
			if count>1:
				var angle:=TAU*i/count
				at+=Vector3(cos(angle),0,sin(angle))*.1
			cup.position=at
	elif glass:
		var cup:=_glass(details.id,details.modifiers,details.temperature) if details.get("course")=="drink" else _glass(str(ctx.get("drinkId","soda")))
		_item(tray,cup,Vector3(0,.014,-.165 if plates else 0.),.92)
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
