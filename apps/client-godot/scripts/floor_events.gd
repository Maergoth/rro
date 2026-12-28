extends RefCounted
## World props persist while the matching ticket exists. Clicking a prop
## previews the ticket. Starting it remains a separate, deliberate choice.
var props:={}
var previous:={}
var targets:={}
var reports:={}
var art:=preload("res://scripts/service_props.gd").new()
var warmer:=preload("res://scripts/hot_hold.gd").new()
const Racks=preload("res://scripts/dish_racks.gd")
var racks:=Racks.new()
var signature:=0
var hold_materials:={}
const Meal=preload("res://scripts/meal_finish.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
var floor_points:={}
var floor_key:=0
const GOLD:=Color("ffe29e")

func _marker(view,key: String,art: String,point: Vector3,caption: String,ticket: String,scale_factor:=1.) -> void:
	var obj=previous.get(key)
	if is_instance_valid(obj) and obj.get_parent()==view.room and obj.get_meta("marker_art","")==art:
		previous.erase(key)
		if obj.position!=point:obj.position=point
	else:
		obj=view.place(view.room,art,point)
		obj.set_meta("marker_art",art)
	if obj.scale!=Vector3.ONE*scale_factor:obj.scale=Vector3.ONE*scale_factor
	var label:Label3D=obj.get_node_or_null("RepairHint")
	if caption:
		if not label:
			label=view.badge(obj,caption,.32/scale_factor,GOLD)
			label.name="RepairHint"
			label.font_size=35
			label.outline_size=10
		if label.text!=caption:label.text=caption
	elif label:label.free()
	props[key]=obj
	if ticket:targets[key]=ticket

func _floor(view,layout: Dictionary,point: Vector3) -> Vector3:
	# Find the nearest unobstructed tile instead of dropping a puddle in a counter.
	var key:=hash([view.map_hash,layout.get("tableSlides")])
	if floor_key!=key:
		floor_points.clear()
		floor_key=key
	if floor_points.has(point):return floor_points[point]
	var chosen:=point
	# Visit cells close to the spill before checking every fixture in the room.
	var candidates:=[]
	var level:=roundi(point.y/3.)
	var upper:Array=layout.get("site",{}).get("upper",[]) if layout.get("site") else []
	var cells:Array=upper[level-1].cells if level>0 and level<=upper.size() else layout.cells
	for cell in cells:
		var candidate:=Vector3((cell.x+.5)*.5,level*3.+.004,(cell.y+.5)*.5)
		if candidate.distance_squared_to(point)<4.:candidates.append(candidate)
	var local:=_nearest_tile(view,layout,candidates,point)
	if local!=Vector3.INF:
		floor_points[point]=local
		return local
	# A completely blocked nearby area is uncommon in a stock venue.
	candidates.clear()
	for cell in cells:candidates.append(Vector3((cell.x+.5)*.5,level*3.+.004,(cell.y+.5)*.5))
	local=_nearest_tile(view,layout,candidates,point)
	if local!=Vector3.INF:chosen=local
	floor_points[point]=chosen
	return chosen

func _nearest_tile(view,layout:Dictionary,candidates:Array,point:Vector3) -> Vector3:
	var best:=INF
	var chosen:=Vector3.INF
	for candidate:Vector3 in candidates:
		var gap:=candidate.distance_squared_to(point)
		if gap>=best:continue
		var valid:=true
		for obj in layout.objects:
			if int(obj.get("level",0))!=roundi(point.y/3.) or not view.placed.has(obj.id):continue
			var shape: Array=view.library.index[view.ids[obj.definitionId]].footprint
			var model: Node3D=view.placed[obj.id]
			var offset:=model.basis.inverse()*(candidate-model.position)
			if absf(offset.x)<float(shape[0])*.25 and absf(offset.z)<float(shape[1])*.25:
				valid=false
				break
		if valid:
			best=gap
			chosen=candidate
	return chosen

func sync(view,data: Dictionary) -> void:
	var jobs: Dictionary={}
	var spills: Dictionary={}
	var active: Dictionary={}
	var hands:={}
	for slot in data.get("dutySlots",[]):
		if not slot.get("npc"):continue
		for field in ["cleanTaskId","trashTaskId"]:
			if slot.npc.get(field):hands[slot.npc[field]]=true
	var clean_id:=""
	var clean:Array=[]
	var carried:=0
	var waste:={}
	var bags:={}
	for task in data.get("tasks",[]):
		var context: Dictionary=task.get("context",{})
		if context.get("cleanLoad"):
			if context.get("cleanCarried") or hands.has(task.id):
				carried+=context.cleanLoad.size()
			else:
				if not clean_id:clean_id=task.id
				clean.append_array(context.cleanLoad)
			continue
		if context.get("trashBag"):
			if not context.get("bagCarried") and not hands.has(task.id):bags[context.get("canId","sink")]=task.id
			continue
		if context.get("canId"):waste[context.canId]=task.id
		var key: String=context.get("cleanup",context.get("surface",""))
		# Reaching the guest is a separate step. Once the server has loaded
		# the tray, the food has physically left the kitchen window.
		active[task.id]=not (task.get("challengeKind")=="tray" and int(task.get("phaseIndex",0))>0)
		if key=="spills":
			var incident: String=str(task.incidentId) if task.get("incidentId") else ""
			spills[incident if incident else "pass/"+task.id]={"id":task.id,"point":context.get("worldPosition",{}),"incident":incident}
			continue
		if key and not jobs.has(key):jobs[key]=task
	for incident in data.get("incidents",[]):
		if "spill" not in str(incident.type) or incident.get("state")=="resolved":continue
		spills[incident.id]={"id":spills.get(incident.id,{}).get("id",""),"incident":incident.id,
			"point":{"x":incident.x,"y":incident.y,"elevation":incident.get("elevation",0.)}}
	var pending: Array=data.get("pass",[]).filter(func(row):return active.get(row.taskId,true))
	# A reservation hides the wipe job while people sit here. The previous
	# party's mess stays visible until a real reset clears that surface.
	for station in data.get("sanitation",{}).get("stations",[]):
		var mark:String=station.key
		if mark.begins_with("table:") and not jobs.has(mark):jobs[mark]={"id":"","context":{"surface":mark}}
	var counts: Dictionary=data.get("cleanup",{})
	var state:Dictionary=counts.get("pit",{})
	var cans:Array=counts.get("cans",[])
	var hints: Dictionary=data.get("floorHints",{})
	var passes:=pending.map(func(row):return active.has(row.taskId))
	# Bucket the colour change to avoid rebuilding every prop on clock ticks.
	var now:=int(data.get("serverTime",0))
	var ages:=[]
	for order in pending:
		for plate in order.plates:ages.append(_loss(plate,now))
	var wells:={}
	var cold_batches:=[]
	var batches_by_station:={}
	for pan in data.get("kitchen",{}).get("sidePans",[]):
		if pan.get("carrier"):continue
		if not pan.get("storageId"):
			if pan.get("state")!="holding" or pan.remaining<=0:continue
			if pan.get("applianceId") and view.placed.has(pan.applianceId):
				if not batches_by_station.has(pan.applianceId):batches_by_station[pan.applianceId]=[]
				batches_by_station[pan.applianceId].append([pan.sideId,pan.remaining,snappedf(100.-float(pan.quality),.25)])
				continue
			if pan.hot:
				pending.append({"taskId":"","sidePan":pan.sideId,"remaining":pan.remaining,
					"loss":snappedf(100.-float(pan.quality),.25),"plates":[{"ready":true}]})
			else:
				cold_batches.append([pan.sideId,pan.remaining,snappedf(100.-float(pan.quality),.25)])
			continue
		if not view.placed.has(pan.storageId):continue
		if not wells.has(pan.storageId):wells[pan.storageId]=[]
		wells[pan.storageId].append([pan.sideId,pan.remaining,pan.hot,snappedf(100.-float(pan.quality),.25),int(pan.get("well",wells[pan.storageId].size()+1))-1])
	# Stable task IDs can outlive a reporter change, a repair or a pass
	# going out of service. Include only fields that affect the props.
	var maintenance:Dictionary=jobs.get("maintenance",{}).get("context",{})
	var unavailable:=[]
	for item in data.layout.objects:
		var broken:bool=item.get("state")=="broken"
		if broken or item.get("wear",0)>=100:unavailable.append([item.id,broken])
	var key:=hash([view.map_hash,data.layout.get("tableSlides"),pending,passes,ages,wells,cold_batches,batches_by_station,spills,counts.get("dishes"),counts.get("pans"),counts.get("trash"),hints,maintenance.get("reporter"),maintenance.get("damageReport"),unavailable,jobs.keys(),jobs.values().map(func(j):return j.id),state,clean_id,clean,carried,cans,waste,bags])
	if key==signature:return
	signature=key
	# A single can, dirty plate or warming lamp can change on any tick.
	# Retain stable meshes and picking keys across unrelated state changes.
	previous=props.duplicate()
	props.clear()
	var complaint=reports.get("clog")
	targets.clear()
	reports.clear()
	for id in wells:
		var fixture:Node3D=view.placed[id]
		for i in mini(4,wells[id].size()):
			var pan:Array=wells[id][i]
			var spot:=fixture.position+fixture.basis*Vector3((float(pan[4])-1.5)*warmer.SPACING,0,0)
			var food:=_mesh(view,"well/%s/%d"%[id,i],warmer.insert(pan[0],pan[1],pan[2]),spot,"")
			_age(food,pan[3])
			food.basis=fixture.basis
	var stations:={}
	var windows: Array[Node3D]=[]
	for item in data.layout.objects:
		if not view.placed.has(item.id):continue
		stations[item.definitionId]=view.placed[item.id]
		if Racks.machine(item.definitionId):
			racks.empty_baskets(view.placed[item.id])
			if not stations.has("dish-machine"):stations["dish-machine"]=view.placed[item.id]
		if item.definitionId in ["pass","expo-pass-heated"] or item.definitionId.ends_with("-expo-pass"):
			if item.get("state")=="broken" or item.get("wear",0)>=100:continue
			windows.append(view.placed[item.id])
	if windows.is_empty():stations.erase("pass")
	else:stations["pass"]=windows[0]
	if view.placed.has(state.get("machineId","")):stations["dish-machine"]=view.placed[state.machineId]
	var lookup:={"grill":"range","prep":"prep","pass":"pass","drinks":"service-station","sink":"dish-machine","host":"host-stand"}
	var restroom=data.layout.get("restroom")
	var basin: Vector3
	if restroom and restroom.get("sink"):
		basin=Vector3(restroom.sink.x*.5+.136,.818,restroom.sink.y*.5-.01)
	for id in jobs:
		var task: Dictionary=jobs[id]
		if not task.context.has("surface"):continue
		var point: Vector3
		var obj: Node3D
		if id=="restroom":
			if basin==Vector3.ZERO:continue
			obj=view.room
			point=basin
		elif id.begins_with("table:"):
			obj=view.placed.get(id.trim_prefix("table:"))
			if not obj:continue
			point=obj.transform*Vector3(.115,.759,-.04)
			var ring:=_mesh(view,id,art.dirt("drinks"),point,task.id)
			ring.basis=obj.basis
			var crumbs:=_mesh(view,id+"/crumbs",art.dirt("crumbs"),obj.transform*Vector3(-.09,.756,.06),task.id)
			crumbs.basis=obj.basis
			continue
		elif id.begins_with("chairs:"):
			var table: String=id.trim_prefix("chairs:")
			if not view.placed.has(table):continue
			obj=view.placed[table]
			var seats: Array=view.diners.tables.get(table,{}).get("entry",{}).get("seats",[])
			if seats.is_empty():continue
			var closest:=-INF
			for seat in seats:
				# A vacant chair is tucked in. Its cushion sits closer to
				# the table than a seated guest's animated hip.
				var cushion: Vector3=view.library.hip(seat)+view.library.facing(seat)*Vector3.BACK*float(seat.park)*.5
				var front: float=(obj.basis*cushion).dot(view.lens.basis.z)
				if front>closest:
					closest=front
					point=obj.transform*cushion
					point.y=seat.surface*.5+float(seat.get("lift",0.))+.002
		elif id=="floor":
			obj=stations.get("host-stand",stations.get("service-station"))
			if not obj:continue
			point=_floor(view,data.layout,obj.position+Vector3(0,0,1.3))
		else:
			if not lookup.has(id):continue
			obj=stations.get(lookup[id])
			if not obj:continue
			# Place deposits on the actual board, bar and cooktop. The lamp
			# and shelf above the pass are not its working surface.
			var offsets:={"prep":Vector3(.11,.722,.082),"pass":Vector3(.193,.68,.135),
				"host":Vector3(.27,.684,.135),"sink":Vector3(.015,1.017,.08),
				"drinks":Vector3(.017,.688,.18),"grill":Vector3(.18,.752,.18)}
			point=obj.transform*offsets[id]
		var dirt:=_mesh(view,id,art.dirt(id),point,task.id)
		dirt.basis=obj.basis
	var sample:=Time.get_ticks_usec()
	var pit: Node3D=view.placed.get(state.get("machineId",""),stations.get("dish-machine",stations.get("service-station")))
	var window: Node3D=stations.get("pass",stations.get("prep"))
	if stations.has("dish-machine") and (state or jobs.has("dishes") or clean):
		var big:=Racks.wide(pit)
		var count:=int(state.get("dirty",counts.get("dishes",0)))
		var pans:=mini(count,int(counts.get("pans",0)))
		var ready:=maxi(clean.size(),int(state.get("clean",0))-carried)
		for dirty in [true,false]:
			var capacity:=int(state.get("dirtyCapacity",18) if dirty else state.get("cleanCapacity",6))
			var mesh:=racks.basket(big,capacity,count if dirty else ready,dirty,[] if dirty else clean,int(state.get("waiting",0))>0,pans if dirty else 0)
			var location:=pit.transform*Vector3((-1. if dirty else 1.)*Racks.offset(big),Racks.DECK,0)
			var rack:=_mesh(view,"wash0" if dirty else "clean0",mesh,location,jobs.get("dishes",{}).get("id","") if dirty else clean_id)
			rack.basis=pit.basis
			if dirty:
				var label:=rack.get_node_or_null("DishCount") as Label3D
				if count and hints.get("dishes",false):
					var caption:="%d dirty"%count
					var height:=.69 if capacity>18 else .34
					if not label:
						label=view.badge(rack,caption,height,GOLD)
						label.name="DishCount"
						label.font_size=35
						label.outline_size=10
					if label.text!=caption:label.text=caption
					if label.position.y!=height:label.position.y=height
				elif label:label.free()
	if windows and state.get("stored"):
		var stock:=_mesh(view,"stored",racks.shelf_stack(windows[0].get_meta("model_key").left(4)!="F010",int(state.stored),int(state.get("storedPans",0))),windows[0].position,"")
		stock.basis=windows[0].basis
	Hitches.record(&"dish_racks",sample)
	if not cans and pit and jobs.has("trash"):
		var point:=_floor(view,data.layout,pit.position+pit.basis*Vector3(1.22,0,0))
		_bin(view,"trash",point,jobs.trash.id,int(counts.get("trash",0)),10)
	for can in cans:
		var point:=Vector3(can.x*.5,float(can.get("elevation",0.)),can.y*.5)
		_bin(view,"trash/"+can.id,point,waste.get(can.id,""),int(can.count),int(can.capacity))
		if bags.has(can.id):
			var tied:=Vector3(can.bagX*.5,point.y,can.bagY*.5) if can.has("bagX") and can.has("bagY") else point+Vector3.UP*.58
			_mesh(view,"bag/"+can.id,racks.sack(),tied,bags[can.id])
	for spill in spills.values():
		var point: Vector3
		if spill.point and spill.point.has("x") and spill.point.has("y"):
			point=Vector3(spill.point.x*.5,float(spill.point.get("elevation",0.)),spill.point.y*.5)
		elif window and not spill.incident:
			point=_floor(view,data.layout,window.position+window.basis*Vector3(0,0,.65))
		else:continue
		point.y+=.012
		var id: String="spill/"+spill.incident if spill.incident else "spill"
		var obj:=_mesh(view,id,art.spill(spill.incident!=""),point,spill.id)
		obj.rotation.y=hash(spill.id)%628*.01
	if jobs.has("maintenance"):
		var job: Dictionary=jobs.maintenance
		var broken: bool=bool(job.context.get("damageReport",false))
		var caption:=("Equipment fault" if broken else "Blocked drain") if hints.get("faults",false) else ""
		var location: Node3D=pit
		if broken:
			for item in data.layout.objects:
				if item.get("state")=="broken" and view.placed.has(item.id):
					location=view.placed[item.id]
					break
		if not broken and basin!=Vector3.ZERO:
			_marker(view,"repair","P034",basin+Vector3.UP*.14,caption,job.id,.84)
		elif location:_marker(view,"repair","P034",location.position+Vector3(0,1.08,.13),caption,job.id,.84)
		if not broken and job.context.get("reporter") and stations.has("host-stand") and hints.get("incidents",false):
			var from: String=job.context.get("reporter","")
			var message:=(from+"   ·   " if from else "")+"Guest reported a clog"
			if is_instance_valid(complaint) and complaint.get_parent()==stations["host-stand"]:
				if complaint.text!=message:complaint.text=message
				reports.clog=complaint
				complaint=null
			else:
				var label:Label3D=view.badge(stations["host-stand"],message,1.43,GOLD)
				label.font_size=34
				reports.clog=label
	if is_instance_valid(complaint):complaint.free()
	var prep:Node3D=stations.get("prep-table-refrigerated",stations.get("prep"))
	if prep and cold_batches:_prep_shelf(view,prep,cold_batches)
	for id in batches_by_station:
		var station:Node3D=view.placed[id]
		if view.grill.capacity(station):_hot_rail(view,station,batches_by_station[id],id+"/")
		else:_prep_shelf(view,station,batches_by_station[id],id+"/")
	if window and pending:
		sample=Time.get_ticks_usec()
		if windows.is_empty():windows.append(window)
		_serve(view,pending,active,windows,now)
		Hitches.record(&"pass_food",sample)
	for obj in previous.values():
		if is_instance_valid(obj):obj.free()
	previous.clear()

func _bin(view,key:String,point:Vector3,ticket:String,count:int,capacity:int) -> void:
	_mesh(view,key,racks.bin_mesh(),point,ticket)
	if count<=0:return
	var fill:=clampf(float(count)/maxi(capacity,1),0.,1.)
	_mesh(view,"waste/"+key,racks.scraps(fill>.83),point+Vector3.UP*(.051+.522*sqrt(fill)),"")

func _mesh(view,key: String,mesh: ArrayMesh,point: Vector3,ticket: String) -> MeshInstance3D:
	var obj=previous.get(key)
	if is_instance_valid(obj) and obj.get_parent()==view.room:
		previous.erase(key)
	else:
		obj=MeshInstance3D.new()
		view.room.add_child(obj)
	if obj.mesh!=mesh:obj.mesh=mesh
	if obj.position!=point:obj.position=point
	props[key]=obj
	if ticket:targets[key]=ticket
	return obj

func _age(obj:MeshInstance3D,loss:float) -> void:
	# Shared materials also work on renderers without per-instance uniforms.
	var bucket:=clampi(roundi(loss*4.),0,400)
	if not bucket and not hold_materials.has(0):hold_materials[0]=Meal.served()
	if not hold_materials.has(bucket):
		var mat:=ShaderMaterial.new()
		mat.shader=Meal.SERVED
		Meal.bind(mat)
		mat.set_shader_parameter("browning",1.-exp(-bucket*.006))
		hold_materials[bucket]=mat
	if obj.material_override!=hold_materials[bucket]:obj.material_override=hold_materials[bucket]

static func _loss(plate:Dictionary,now:int) -> float:
	if plate.get("readyAt")==null or not plate.has("lamp"):return 0.
	var curve:Dictionary=plate.lamp
	var age:=maxi(0,now-int(plate.readyAt)-int(curve.graceMs))
	return minf(curve.maxLoss,floorf(4.*age*float(curve.maxLoss)/int(curve.fadeMs))*.25)

func _hot_rail(view,station:Node3D,batches:Array,prefix:String) -> void:
	var model:Dictionary=view.library.index[station.get_meta("model_key")]
	var depth:float=model.footprint[1]*.25
	var z:=.101-depth
	var width:=mini(batches.size(),floori(float(model.max[0])/.11))
	var base:float=model.max[2]
	for i in batches.size():
		var row:=floori(i/float(width))
		var col:=i%width
		var y:=base+.154+row*.14
		if col==0:
			var rail:=_mesh(view,"rail/"+prefix+str(row),warmer.holding_rail(width,.154 if row==0 else .14),station.transform*Vector3(0,y,z),"")
			rail.basis=station.basis
		var pan:Array=batches[i]
		var point:=station.transform*Vector3((col-(width-1)*.5)*.22,y,z)
		var pot:=_mesh(view,"holding/"+prefix+str(i),warmer.side_pan(pan[0],pan[1]),point,"")
		pot.basis=station.basis.scaled(Vector3.ONE*.55)
		_age(pot,pan[2])

func _prep_shelf(view,prep:Node3D,batches:Array,prefix:="") -> void:
	# Keep loose salads above the cutting board until they go into a well
	# or a chef uses a portion. The condiment rail varies by bench model.
	var entry:Dictionary=view.library.index[prep.get_meta("model_key")]
	var height:=maxf(.93,float(entry.max[2])+.04)
	var front:=.20 if entry.footprint[1]>1 else 0.
	for i in batches.size():
		var pan:Array=batches[i]
		var level:=floori(i/3.)
		var y:=height+.222*level
		if i%3==0:
			var rack:=_mesh(view,"prep_shelf/"+prefix+str(level),art.shelf(.55,height-.676 if level==0 else .222),prep.transform*Vector3(0,y,front),"")
			rack.basis=prep.basis
		var point:=prep.transform*Vector3((i%3-1)*.36,y,front)
		var obj:=_mesh(view,"cold/"+prefix+str(i),warmer.side_pan(pan[0],pan[1]),point,"")
		obj.basis=prep.basis.orthonormalized()
		_age(obj,pan[2])

func _serve(view,pending: Array,active: Dictionary,windows: Array[Node3D],now:int) -> void:
	# Take one spot per window each round. A four-lamp stand can still
	# have space after the two-lamp stand next to it has filled up.
	var decks:=[]
	var spots:=[]
	for window in windows:
		var entry:Dictionary=view.library.index[window.get_meta("model_key")]
		decks.append(entry.get("passSlots",[]))
	var column:=0
	while true:
		var before:=spots.size()
		for i in decks.size():
			if column<decks[i].size():spots.append(Vector2i(i,column))
		if before==spots.size():break
		column+=1
	var total:=0
	for row in pending:
		for plate_index in row.plates.size():
			var plate:Dictionary=row.plates[plate_index]
			if not plate.ready:continue
			var overflow:=total-spots.size()
			var index:int=spots[total].x if overflow<0 else overflow%windows.size()
			var window:=windows[index]
			var point:Vector3
			if overflow<0:
				var spot:Array=decks[index][spots[total].y]
				point=window.transform*Vector3(spot[0],spot[1],spot[2])
			else:
				var entry:Dictionary=view.library.index[window.get_meta("model_key")]
				var n:=floori(float(overflow)/windows.size())
				var slot:=n%4
				var level:=floori(n/4.)
				var gap:=.222 if level or not decks[index] else .034
				var y:=float(entry.max[2])+(.034 if decks[index] else .222)+level*.222
				point=window.transform*Vector3((slot-1.5)*.335,y,0.)
				if not slot:
					var width:=maxf(.7,float(entry.max[0]))
					var rack:=_mesh(view,"shelf"+str(total),art.shelf(width,gap),window.position+Vector3.UP*y,"")
					rack.basis=window.basis
			var mesh:ArrayMesh
			if row.has("sidePan"):mesh=warmer.side_pan(row.sidePan,row.remaining)
			else:mesh=view.serving_trays.serving(row,plate_index,plate.get("inPan",false))
			var obj:=_mesh(view,"plate"+str(total),mesh,point,row.taskId if active.has(row.taskId) else "")
			_age(obj,row.loss if row.has("sidePan") else _loss(plate,now))
			obj.basis=window.basis.orthonormalized().rotated(Vector3.UP,.14*sin(total*2.3))
			total+=1

func at_pixel(view,p: Vector2) -> String:
	var nearest:=INF
	var ticket:=""
	for key in targets:
		var wet: bool=key.begins_with("spill")
		var food: bool=key.begins_with("plate")
		var high: bool=key=="repair" or key.begins_with("wash") or key=="clean0"
		var height:=.36 if key.begins_with("trash") else .24 if key.begins_with("bag/") else .12 if high else .075 if food else .035
		var center: Vector3=props[key].position+Vector3.UP*height
		var point: Vector2=view.project_to_floor(center)
		var gap:=point.distance_to(p)
		var reach:=34.
		if wet or food:
			var edge: Vector2=view.project_to_floor(center+view.lens.basis.x*(.48 if wet else .16))
			reach=maxf(22. if food else 34.,edge.distance_to(point))
			gap=((point-p)*Vector2(1.,1.35)).length()
		if gap<reach and gap<nearest:
			nearest=gap
			ticket=targets[key]
	return ticket
