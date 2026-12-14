extends RefCounted
## World props persist while the matching ticket exists. Clicking a prop
## previews the ticket. Starting it remains a separate, deliberate choice.
var props:={}
var targets:={}
var reports:={}
var art:=preload("res://scripts/service_props.gd").new()
var signature:=0
const GOLD:=Color("ffe29e")

func _marker(view,key: String,art: String,point: Vector3,caption: String,ticket: String,scale_factor:=1.) -> void:
	var obj: Node3D=view.place(view.room,art,point)
	obj.scale=Vector3.ONE*scale_factor
	if caption:
		var label: Label3D=view.badge(obj,caption,.32/scale_factor,GOLD)
		label.font_size=35
		label.outline_size=10
	props[key]=obj
	if ticket:targets[key]=ticket

func _floor(view,layout: Dictionary,point: Vector3) -> Vector3:
	# Find the nearest unobstructed tile instead of dropping a puddle in a counter.
	var best:=INF
	var chosen:=point
	for cell in layout.cells:
		var candidate:=Vector3((cell.x+.5)*.5,.004,(cell.y+.5)*.5)
		var gap:=candidate.distance_squared_to(point)
		if gap>=best:continue
		var valid:=true
		for obj in layout.objects:
			if not view.placed.has(obj.id):continue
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
	for task in data.get("tasks",[]):
		var context: Dictionary=task.get("context",{})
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
			"point":{"x":incident.x,"y":incident.y}}
	var pending: Array=data.get("pass",[]).filter(func(row):return active.get(row.taskId,true))
	var counts: Dictionary=data.get("cleanup",{})
	var passes:=pending.map(func(row):return active.has(row.taskId))
	var key:=hash([view.map_hash,pending,passes,spills,counts.get("dishes"),counts.get("trash"),jobs.values().map(func(j):return j.id)])
	if key==signature:return
	signature=key
	for obj in props.values():
		if is_instance_valid(obj):obj.free()
	for bubble in reports.values():
		if is_instance_valid(bubble):bubble.free()
	props.clear()
	targets.clear()
	reports.clear()
	var stations:={}
	var windows: Array[Node3D]=[]
	for item in data.layout.objects:
		if not view.placed.has(item.id):continue
		stations[item.definitionId]=view.placed[item.id]
		if item.definitionId in ["pass","expo-pass-heated"] or item.definitionId.ends_with("-expo-pass"):
			windows.append(view.placed[item.id])
	if not windows.is_empty():stations["pass"]=windows[0]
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
					point.y=seat.surface*.5+.002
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
	var pit: Node3D=stations.get("dish-machine",stations.get("service-station"))
	var window: Node3D=stations.get("pass",stations.get("prep"))
	if pit and jobs.has("dishes"):
		var count:=int(counts.get("dishes",0))
		for i in mini(3,ceili(count/6.)):
			_marker(view,"wash"+str(i),"P019",pit.position+pit.basis*Vector3(-.32+i*.32,1.03,0),"%d dirty"%count if i==0 else "",jobs.dishes.id,.82)
	if pit and jobs.has("trash"):
		var point:=_floor(view,data.layout,pit.position+pit.basis*Vector3(.95,0,0))
		_marker(view,"trash","P022",point,"Waste ×%d"%counts.get("trash",0),jobs.trash.id,1.2)
	for spill in spills.values():
		var point: Vector3
		if spill.point and spill.point.has("x") and spill.point.has("y"):
			point=Vector3(spill.point.x,0,spill.point.y)*.5
		elif window and not spill.incident:
			point=_floor(view,data.layout,window.position+window.basis*Vector3(0,0,.65))
		else:continue
		point.y=.012
		var id: String="spill/"+spill.incident if spill.incident else "spill"
		var obj:=_mesh(view,id,art.spill(spill.incident!=""),point,spill.id)
		obj.rotation.y=hash(spill.id)%628*.01
	if jobs.has("maintenance"):
		var job: Dictionary=jobs.maintenance
		var broken: bool=bool(job.context.get("damageReport",false))
		var location: Node3D=pit
		if broken:
			for item in data.layout.objects:
				if item.get("state")=="broken" and view.placed.has(item.id):
					location=view.placed[item.id]
					break
		if not broken and basin!=Vector3.ZERO:
			_marker(view,"repair","P034",basin+Vector3.UP*.14,"Blocked drain",job.id,.84)
		elif location:_marker(view,"repair","P034",location.position+Vector3(0,1.08,.13),"Equipment fault" if broken else "Blocked drain",job.id,.84)
		if not broken and job.context.get("reporter") and stations.has("host-stand"):
			var from: String=job.context.get("reporter","")
			var label: Label3D=view.badge(stations["host-stand"],(from+"   ·   " if from else "")+"Guest reported a clog",1.43,GOLD)
			label.font_size=34
			reports.clog=label
	if window:
		if windows.is_empty():windows.append(window)
		_serve(view,pending,active,windows)

func _mesh(view,key: String,mesh: ArrayMesh,point: Vector3,ticket: String) -> MeshInstance3D:
	var obj:=MeshInstance3D.new()
	obj.mesh=mesh
	view.room.add_child(obj)
	obj.position=point
	props[key]=obj
	if ticket:targets[key]=ticket
	return obj

func _serve(view,pending: Array,active: Dictionary,windows: Array[Node3D]) -> void:
	var total:=0
	for row in pending:
		for plate in row.plates:
			if not plate.ready:continue
			# Fill the real pass windows first. The heated pass has three
			# empty plates under its lamp. Overflow gets a raised rack.
			var index:=total%windows.size()
			var window:=windows[index]
			var n:=floori(float(total)/windows.size())
			var entry: Dictionary=view.library.index[window.get_meta("model_key")]
			var top:=float(entry.max[2])
			var baked: bool=entry.id=="pass"
			var first:=3 if baked else maxi(1,floori(float(entry.max[0])*2./.34))
			var upper:=n>=first
			var slot: int=(n-first)%4 if upper else n
			var level:=floori((n-first)/4.) if upper else 0
			var width:=maxf(.7,float(entry.max[0]))
			var x: float=(slot-1)*.39 if baked else (slot-(first-1)*.5)*.34
			var y:=.718 if baked else top
			if upper:
				x=(slot-1.5)*.335
				var gap:=.222 if level or not baked else .034
				y=top+(.034 if baked else .222)+level*.222
				if not slot:
					var rack:=_mesh(view,"shelf"+str(total),art.shelf(width,gap),window.position+Vector3.UP*y,"")
					rack.basis=window.basis
			var point:=window.position+window.basis*Vector3(x,y,.035 if baked and not upper else 0.)
			var obj:=_mesh(view,"plate"+str(total),art.serving(row),point,row.taskId if active.has(row.taskId) else "")
			obj.basis=window.basis.rotated(Vector3.UP,.14*sin(total*2.3))
			total+=1

func at_pixel(view,p: Vector2) -> String:
	var nearest:=INF
	var ticket:=""
	for key in targets:
		var wet: bool=key.begins_with("spill")
		var food: bool=key.begins_with("plate")
		var high: bool=key=="repair" or key.begins_with("wash") or key=="trash"
		var center: Vector3=props[key].position+Vector3.UP*(.12 if high else (.075 if food else .035))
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
