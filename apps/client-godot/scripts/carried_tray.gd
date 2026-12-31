extends "res://scripts/service_props.gd"
## Keep the serving meshes in metres. Only the worker’s pose is scaled.
var racks:=preload("res://scripts/dish_racks.gd").new()
var side_dishes:=preload("res://scripts/hot_hold.gd").new()
const BIG:=.239
const SMALL:=.169
const SURFACE:=.014
var stacks:={}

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
		if ctx.get("drinkRun"):
			if not runs.has(who):runs[who]=[]
			runs[who].append(t)
			continue
		result[who]={"id":t.id,"meal":rows.get(t.id,ctx),"ctx":ctx}
	for who in runs:
		var loadout:=_tray_run(runs[who])
		if loadout:result[who]=loadout
	for p in data.get("presences",[]):
		if not p.get("traySize"):continue
		var who:String=p.characterId
		if not result.has(who):
			result[who]={"id":"empty/"+p.traySize,"meal":{},"ctx":{"emptyTray":true,"traySize":p.traySize}}
		if p.get("trayAt"):result[who].trayAt=p.trayAt
	if data.get("stockCarry"):
		result[data.stockCarry.workerId]=stock_load(data.stockCarry)
	for pan in data.get("kitchen",{}).get("sidePans",[]):
		if pan.get("carrier"):result[pan.carrier]={"id":"side/"+pan.id,"pan":pan}
	return result

# A run is one physical tray, even when the server tracks several destinations.
# Keep plate and glass meshes in stable order as ticket priorities change.
# A compacted tray still needs the original indices for tableside handoffs.
func _tray_run(tickets:Array) -> Dictionary:
	tickets.sort_custom(func(a,b):
		var earlier:int=a.get("createdAt",0)
		var later:int=b.get("createdAt",0)
		return earlier<later if earlier!=later else a.id<b.id)
	var source:Dictionary=tickets[0].context
	var meals:=[]
	var drinks:=[]
	var handed:=[]
	var positions:=[]
	var tickets_by_item:=[]
	var indices:=[]
	for kind in ["meals","drinks"]:
		for ticket in tickets:
			var ctx:Dictionary=ticket.context
			if ctx.drinkRun!=source.drinkRun:continue
			var given:Array=ctx.get("handedOut",[])
			var saved:Array=ctx.get("trayPositions",[])
			var offset:int=0 if kind=="meals" else ctx.get("meals",[]).size()
			var parts:Array=ctx.get(kind,[])
			for i in parts.size():
				var index:int=i+offset
				if index<given.size() and given[index]:continue
				if kind=="meals":meals.append(parts[i])
				else:drinks.append(parts[i])
				handed.append(0)
				positions.append(int(saved[index]) if index<saved.size() else 0)
				tickets_by_item.append(ticket.id)
				indices.append(index)
	if handed.is_empty():return {}
	return {"id":"run/%s/%s"%[source.drinkRun,hash([tickets_by_item,indices,meals,drinks])],"meal":{},
		"ctx":{"drinkOnly":meals.is_empty(),"meals":meals,"drinks":drinks,"handedOut":handed,"trayPositions":positions,
			"ticketIds":tickets_by_item,"ticketIndices":indices,"traySize":source.get("traySize","large")}}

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

static func radius_for(size:String) -> float:
	return SMALL if size=="small" else BIG

func _platter(size:="large") -> ArrayMesh:
	var key:="tray/"+size
	if meshes.has(key):return meshes[key]
	var r:=radius_for(size)
	var band:="52c9b4" if size=="small" else "e6a959"
	_start()
	_part("tumbler",Vector3.DOWN*.008,Vector3(r,.01,r),"233444")
	_part("disk",Vector3.ZERO,Vector3(r,.005,r),band)
	_part("disk",Vector3.UP*.007,Vector3(r-.004,.004,r-.004),"243948")
	_part("rim",Vector3.UP*.011,Vector3(r-.004,.091,r-.004),"687e88")
	_part("disk",Vector3.UP*.011,Vector3(r*.91,.002,r*.91),"405664")
	_part("disk",Vector3.UP*.013,Vector3(r*.085,.0004,r*.085),band)
	_part("disk",Vector3.UP*.0135,Vector3(r*.065,.0003,r*.065),"304252")
	for i in 8:
		var axis:=Vector3.FORWARD.rotated(Vector3.UP,i*PI*.25)
		_part("box",axis*r*.86+Vector3.UP*.013,Vector3(.009,.0005,.002),band,Vector3.UP*i*PI*.25)
	return _textured(key,"rubber")

# Drink meshes share the same recipe and level cache as the dining room.

static func on_tray(point:Vector2,r:float) -> Vector3:
	return Vector3(point.x-540.,0,point.y-252.)*(r*.91/176.)+Vector3.UP*SURFACE

func _item(parent:Node3D,mesh:ArrayMesh,at:Vector3,factor:float,index:int,ctx:Dictionary,units:float) -> void:
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	parent.add_child(item)
	item.set_meta("index",index)
	if index<ctx.get("ticketIds",[]).size():
		item.set_meta("task_id",ctx.ticketIds[index])
		item.set_meta("ticket_index",int(ctx.ticketIndices[index]))
	var locs:Array=ctx.get("trayPositions",[])
	var size:String=ctx.get("traySize","large")
	var r:=radius_for(size)
	if not size:
		at=Vector3.ZERO
		factor=1.
	elif index<locs.size() and locs[index]:
		var packed:=int(locs[index])
		at=on_tray(Vector2(packed%1024,packed>>10),r)
		var extent:=mesh.get_aabb().size
		factor=minf(1.,units*r*.91/176.*1.96/maxf(extent.x,extent.z))
	elif size=="small":
		at=Vector3(at.x*SMALL/BIG,at.y,at.z*SMALL/BIG)
		factor*=SMALL/BIG
	item.position=at
	item.scale=Vector3.ONE*factor

func make_load(parent:Node3D,row:Dictionary,ctx:Dictionary) -> MeshInstance3D:
	var tray:=MeshInstance3D.new()
	parent.add_child(tray)
	_fill(tray,row,ctx)
	return tray

# One raised stainless shelf per station. The nesting trays leave the
# working counter below clear. Either size can rest on the landing pad.
func _rack(model:Node3D,fountain:bool) -> Dictionary:
	var key:="glass-rack" if fountain else "pass-rack"
	var size:="small" if fountain else "large"
	var radius:=radius_for(size)
	var band:="52c9b4" if fountain else "e6a959"
	if not meshes.has(key):
		_start()
		var height:=.592 if fountain else .52
		for side in [-1.,1.]:
			for z in [-.18,.18]:
				_part("box",Vector3(side*.45,-height*.5,z),Vector3(.011,height*.5,.011),"68828a")
				_part("box",Vector3(side*.45,-height+.01,z),Vector3(.021,.011,.022),"283e49")
			_part("box",Vector3(side*.45,-.057,.151),Vector3(.008,.06,.009),"bdc8c4",Vector3(-.63,0,0))
			_part("box",Vector3(side*.45,.011,0),Vector3(.008,.012,.235),"c4d4d4")
			for i in 3:
				_part("box",Vector3(side*(.312+.029*i),.002,0),Vector3(.006,.002,.163),"5f797e")
		_part("box",Vector3.DOWN*.013,Vector3(.47,.013,.249),"819899")
		_part("box",Vector3(0,-.019,.251),Vector3(.469,.02,.005),"183543")
		_part("box",Vector3(0,-.003,.257),Vector3(.47,.003,.003),"d6e3dc")
		_part("box",Vector3(0,-.035,.257),Vector3(.469,.003,.002),band)
		_part("disk",Vector3(0,.002,0),Vector3(radius,.003,radius),"2e434d")
		_textured(key,"steel")
	var rack:=MeshInstance3D.new()
	model.add_child(rack)
	rack.mesh=meshes[key]
	rack.name="TrayShelf"
	rack.position=Vector3(0,1.61,-.221) if fountain else Vector3(0,1.22,0)
	var nest:=MultiMeshInstance3D.new()
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=_platter(size)
	batch.instance_count=3
	var trays:=batch.mesh.get_aabb()
	for i in batch.instance_count:
		var offset:=Transform3D(Basis.IDENTITY,Vector3(0,.023+.027*i,0))
		batch.set_instance_transform(i,offset)
		var layer:=offset*batch.mesh.get_aabb()
		trays=trays.merge(layer) if i else layer
	nest.multimesh=batch
	rack.add_child(nest)
	var tag:=Label3D.new()
	tag.text="SMALL    4 DRINKS  /  2 PLATES" if fountain else "LARGE    8 DRINKS  /  4 PLATES"
	tag.pixel_size=.0007
	tag.font_size=32
	tag.outline_size=0
	tag.position=Vector3(0,-.019,.259)
	rack.add_child(tag)
	# Include the label as a pick target even on the smaller fountain stack.
	var bounds:=AABB(Vector3(-radius,-.041,-radius),Vector3(radius*2.,.14,radius+.26))
	return {"node":rack,"bounds":bounds,"stock":size,"key":0,"trays":nest,"pile":trays}

# The stack, tray and individual dishes have separate round silhouettes.
# Test in each object's own space so a moving or scaled load leaves the
# empty corners and gaps between glasses clear.
static func _round_hit(node:Node3D,bounds:AABB,origin:Vector3,hit:Vector3) -> bool:
	var local:=node.global_transform.affine_inverse()
	var start:=local*origin
	var end:=local*hit
	if not bounds.has_volume() or bounds.intersects_segment(start,end)==null:return false
	var center:=bounds.get_center()
	start=(start-center)/bounds.size
	end=(end-center)/bounds.size
	# Geometry3D cylinders stand along Z. The dishes stand along Y.
	return not Geometry3D.segment_intersects_cylinder(Vector3(start.x,start.z,start.y),
		Vector3(end.x,end.z,end.y),1.,.5).is_empty()

static func _load_hit(tray:MeshInstance3D,origin:Vector3,hit:Vector3) -> bool:
	if not tray.is_visible_in_tree() or not tray.has_meta("size"):return false
	# A hand-held glass has the same contents but no platter underneath.
	if tray.mesh and _round_hit(tray,tray.get_aabb(),origin,hit):return true
	for item in tray.get_children():
		if item is MeshInstance3D and item.visible and item.mesh and _round_hit(item,item.get_aabb(),origin,hit):return true
	return false

func covers_face(origin:Vector3,hit:Vector3,view) -> bool:
	# An outstretched tray can cross the ray while the carrier's whole body
	# is to one side. Use the live load even after a handoff or reparent.
	for workers:Dictionary in [view.coworkers.crew,view.actors]:
		for id in workers:
			var tray=workers[id].get("serving")
			if is_instance_valid(tray) and _load_hit(tray,origin,hit):return true
	for stack:Dictionary in stacks.values():
		if is_instance_valid(stack.get("loaded")) and _load_hit(stack.loaded,origin,hit):return true
		if not is_instance_valid(stack.trays) or not stack.trays.is_visible_in_tree():continue
		if _round_hit(stack.trays,stack.pile,origin,hit):return true
	return false

func sync_stacks(view,data:Dictionary,trays:Dictionary) -> void:
	var parked:={}
	for person in trays:
		var held:Dictionary=trays[person]
		if held.get("trayAt"):parked[held.trayAt]={"person":person,"load":held}
	var active:={}
	for obj in data.get("layout",{}).get("objects",[]):
		if obj.definitionId not in ["pass","expo-pass-heated","service-station"] or not view.placed.has(obj.id):continue
		var model:Node3D=view.placed[obj.id]
		if not stacks.has(obj.id) or not is_instance_valid(stacks[obj.id].node) or stacks[obj.id].node.get_parent()!=model:
			stacks[obj.id]=_rack(model,obj.definitionId=="service-station")
		active[obj.id]=true
		var stack:Dictionary=stacks[obj.id]
		var on_shelf:Dictionary=parked.get(obj.id,{})
		var key:=hash(on_shelf)
		if stack.key==key:continue
		stack.key=key
		if is_instance_valid(stack.get("loaded")):stack.loaded.free()
		stack.owner=on_shelf.get("person","")
		stack.size=stack.stock
		if on_shelf:
			var held:Dictionary=on_shelf.load
			stack.loaded=make_load(stack.node,held.meal,held.ctx)
			stack.size=held.ctx.traySize
			stack.loaded.position=Vector3.UP*.106
	for id in stacks.keys():
		if active.has(id):continue
		if is_instance_valid(stacks[id].node):stacks[id].node.queue_free()
		stacks.erase(id)

func hit(id:String,lens:Camera3D) -> Dictionary:
	if not stacks.has(id):return {}
	var rack:Dictionary=stacks[id]
	if not is_instance_valid(rack.node):return {}
	var inverse:Transform3D=rack.node.global_transform.affine_inverse()
	var ray:=inverse*lens.global_position
	var dir:Vector3=inverse.basis*(-lens.global_basis.z)
	var bound:AABB=rack.bounds
	if rack.owner:
		var radius:=radius_for(rack.size)
		bound=bound.merge(AABB(Vector3(-radius,.086,-radius),Vector3(radius*2.,.235,radius*2.)))
	var point=bound.intersects_ray(ray,dir)
	if point==null or ray.distance_to(point)>4.5:return {}
	return {"distance":ray.distance_to(point),"size":rack.size,"owner":rack.owner}

func clear(worker: Dictionary) -> void:
	if worker.has("serving"):
		worker.serving.free()
		worker.erase("serving")
		worker.erase("serving_id")

func sync(view,worker: Dictionary,loadout: Dictionary) -> void:
	if loadout.get("trayAt"):loadout={}
	var handed:Array=loadout.get("ctx",{}).get("handedOut",[])
	var key:String=loadout.get("id","")
	if handed:key+=str(handed)
	if loadout.has("ctx"):key+=str(hash([loadout.ctx.get("traySize"),loadout.ctx.get("trayPositions"),loadout.ctx.get("trayCup")]))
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
	_fill(tray,loadout.meal,loadout.ctx)
	pose(view,worker)

func _fill(tray:MeshInstance3D,row:Dictionary,ctx:Dictionary) -> void:
	var size:String=ctx.get("traySize","large")
	if size:tray.mesh=_platter(size)
	tray.set_meta("size",size)
	if ctx.get("emptyTray"):return
	var handed:Array=ctx.get("handedOut",[])
	var meals:Array=ctx.get("meals",row.get("meals",[]))
	var beverages:Array=ctx.get("drinks",[])
	if not size and ctx.get("drinkOnly") and beverages.size()==1:tray.set_meta("hand_glass",true)
	# The balance step uses command order, which can interleave plates
	# and drinks from separate tickets. Keep their input indices intact.
	if ctx.has("balanceItems"):
		var glass_index:=0
		for i in ctx.balanceItems.size():
			var part:Dictionary=ctx.balanceItems[i]
			if part.kind=="plate":
				var source:Dictionary=part.get("meal",meals[i] if i<meals.size() else row)
				_item(tray,serving(source),Vector3.ZERO,1.,i,ctx,70.)
			else:
				_item(tray,_cup(beverages[glass_index]),Vector3.ZERO,1.,i,ctx,36.)
				glass_index+=1
		return
	var plates:=0 if ctx.get("drinkOnly") else clampi(meals.size() if meals else int(row.get("quantity",1)),1,4)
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
		_item(tray,serving(part,i),Vector3(x,.014,.025 if glass else 0.),.68 if plates>1 else .88,i,ctx,70.)
	if glass:
		var count:=clampi(beverages.size() if beverages else int(ctx.get("npcGlasses",1)),1,8)
		for i in count:
			if plates+i<handed.size() and handed[plates+i]:continue
			var info:Dictionary=beverages[i] if beverages else details if details.get("course")=="drink" else {"id":ctx.get("drinkId","water")}
			var cup:=_cup(info)
			var at:=Vector3(0,.014,-.165 if plates else 0.)
			if count>1:
				var columns:=ceili(sqrt(count))
				var spacing:=.128 if count<=4 else .105
				var n:=floori(float(i)/columns)
				var x:=i%columns-(mini(columns,count-n*columns)-1)*.5
				var z:=n-(ceili(float(count)/columns)-1)*.5
				at+=Vector3(x,0,z)*spacing
			_item(tray,cup,at,.91 if count<=4 else .76,plates+i,ctx,36.)

func _cup(info:Dictionary) -> ArrayMesh:
	if info.get("glass") and info.get("color"):return preload("res://scripts/bar_glass.gd").make(self,info,6)
	return _glass(info.id,info.get("modifiers",[]),info.get("temperature",""))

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
		# Hold a loose glass higher than the wide serving tray. A short rocks
		# glass on the tray's centerline otherwise disappears below eye level.
		if tray.get_meta("hand_glass",false):
			offset=Vector3(.219,-.257,-.478)
			factor=1.
		elif tray.name=="StockTote":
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
	if tray.get_meta("hand_glass",false):
		# A loose glass sits above the counter, with the right palm on the
		# side of the glass. The ordinary tray grip would put both hands
		# below the mat and leave the glass floating when seen by a guest.
		var base:=Vector3(-.15,1.16,.33)+sway
		tray.position=base/view.ACTOR_SCALE
		var palm:=base+Vector3(-.049,.056,-.014)
		worker.actor.grip("_R",palm/view.ACTOR_SCALE,Vector3(.031,.005,.069))
		return
	var center:=Vector3(0,.918,.374)+sway
	tray.position=center/view.ACTOR_SCALE
	var grip_width:=.215
	if tray.has_meta("size"):
		grip_width=radius_for(tray.get_meta("size"))*.9 if tray.get_meta("size") else .064
	for direction in [-1.,1.]:
		var point:=center+Vector3(direction*grip_width,-.016,-.035)
		worker.actor.grip("_L" if direction>0 else "_R",point/view.ACTOR_SCALE,Vector3(-direction*.037,-.009,.068))
