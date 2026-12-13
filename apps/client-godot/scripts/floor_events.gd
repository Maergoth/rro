extends RefCounted
## World props persist while the matching ticket exists. Clicking a prop
## previews the ticket. Starting it remains a separate, deliberate choice.
var props:={}
var targets:={}
var reports:={}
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
	for task in data.get("tasks",[]):
		var key: String=task.context.get("cleanup",task.context.get("surface",""))
		if key and not jobs.has(key):jobs[key]=task
	var pending: Array=data.get("pass",[])
	var counts: Dictionary=data.get("cleanup",{})
	var key:=hash([view.map_hash,pending,counts.get("dishes"),counts.get("trash"),jobs.values().map(func(j):return j.id)])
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
	for item in data.layout.objects:
		if view.placed.has(item.id):stations[item.definitionId]=view.placed[item.id]
	var lookup:={"grill":"range","prep":"prep","pass":"pass","drinks":"service-station","sink":"dish-machine","host":"host-stand"}
	for id in jobs:
		var task: Dictionary=jobs[id]
		if not task.context.has("surface"):continue
		var point: Vector3
		var obj: Node3D
		if id.begins_with("chairs:"):
			var table: String=id.trim_prefix("chairs:")
			if not view.placed.has(table):continue
			obj=view.placed[table]
			var seats: Array=view.diners.tables.get(table,{}).get("entry",{}).get("seats",[])
			if seats.is_empty():continue
			point=obj.transform*view.library.hip(seats[0])
			point.y=.49
		elif id=="floor":
			obj=stations.get("host-stand",stations.get("service-station"))
			if not obj:continue
			point=_floor(view,data.layout,obj.position+Vector3(0,0,1.3))
		else:
			obj=stations.get(lookup[id])
			if not obj:continue
			point=obj.position+obj.basis*Vector3(.23,1.04,.09)
			if id=="pass":point.y=1.19
		_dirt(view,id,point,task.id)
	var pit: Node3D=stations.get("dish-machine",stations.get("service-station"))
	var window: Node3D=stations.get("pass",stations.get("prep"))
	if pit and jobs.has("dishes"):
		var count:=int(counts.get("dishes",0))
		for i in mini(3,ceili(count/6.)):
			_marker(view,"wash"+str(i),"P019",pit.position+pit.basis*Vector3(-.32+i*.32,1.03,0),"%d dirty"%count if i==0 else "",jobs.dishes.id,.82)
	if pit and jobs.has("trash"):
		var point:=_floor(view,data.layout,pit.position+pit.basis*Vector3(.95,0,0))
		_marker(view,"trash","P022",point,"Waste ×%d"%counts.get("trash",0),jobs.trash.id,1.2)
	if jobs.has("spills") and not jobs.spills.get("incidentId") and window:
		var point:=_floor(view,data.layout,window.position+Vector3(0,0,.65))
		_marker(view,"spill","P024",point,"Wet floor",jobs.spills.id,1.45)
	if jobs.has("maintenance"):
		var job: Dictionary=jobs.maintenance
		var broken: bool=bool(job.context.get("damageReport",false))
		var location: Node3D=pit
		if broken:
			for item in data.layout.objects:
				if item.get("state")=="broken" and view.placed.has(item.id):
					location=view.placed[item.id]
					break
		if location:_marker(view,"repair","P034",location.position+Vector3(0,1.08,.13),"Equipment fault" if broken else "Blocked drain",job.id,.84)
		if not broken and job.context.get("reporter") and stations.has("host-stand"):
			var from: String=job.context.get("reporter","")
			var label: Label3D=view.badge(stations["host-stand"],(from+"   ·   " if from else "")+"Guest reported a clog",1.43,GOLD)
			label.font_size=34
			reports.clog=label
	if window:
		var plates:=0
		for row in pending:
			for plate in row.plates:
				if not plate.ready or plates>=8:continue
				var point:=window.position+window.basis*Vector3(-.49+.32*(plates%4),1.19,-.084+floori(plates/4.)*.2)
				_marker(view,"plate"+str(plates),"P015",point,row.table if plate.number==1 else "",row.taskId,.69)
				plates+=1

# One cluster of spots on the real surface. Keep the pass and dining room free
# of extra floating text. A click opens the work preview through at_pixel.
func _dirt(view,id: String,point: Vector3,ticket: String) -> void:
	var root:=Node3D.new()
	view.room.add_child(root)
	root.position=point
	var mat:=StandardMaterial3D.new()
	var crumbs:=id.begins_with("chairs:")
	mat.albedo_color=Color("ffbd4f") if crumbs else Color("964421")
	var patch:=SphereMesh.new()
	patch.radius=1.
	patch.height=2.
	patch.radial_segments=10
	patch.rings=4
	patch.material=mat
	var random:=RandomNumberGenerator.new()
	random.seed=hash(id)
	for i in 10:
		var spot:=MeshInstance3D.new()
		spot.mesh=patch
		root.add_child(spot)
		var r:=random.randf_range(.015,.042) if crumbs else random.randf_range(.025,.087)
		var factor:=2.6 if id=="floor" else 1.
		spot.position=Vector3(random.randf_range(-.14,.14)*factor,.01,random.randf_range(-.09,.09)*factor)
		spot.scale=Vector3(r*factor,.012,r*.77*factor)
		spot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props[id]=root
	targets[id]=ticket

func at_pixel(view,p: Vector2) -> String:
	var nearest:=34.
	var ticket:=""
	for key in targets:
		var point: Vector2=view.project_to_floor(props[key].position+Vector3.UP*.12)
		var gap:=point.distance_to(p)
		if gap<nearest:
			nearest=gap
			ticket=targets[key]
	return ticket
