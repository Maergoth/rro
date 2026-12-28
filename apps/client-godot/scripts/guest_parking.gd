extends RefCounted
## One anonymous (venue, stall, colour) record per arriving NPC party.
## Keep the geometry local to loaded streets and attach one vehicle at a
## time. Neither the moving traffic pool nor the saved lot gates are rebuilt.
const Parking=preload("res://scripts/public_parking.gd")
const Preparation=preload("res://scripts/street_preparation.gd")
const Art=preload("res://scripts/vehicle_art.gd")
const Import=preload("res://runtime3d/look_render.gd").ArtImport
var cars:Array[Dictionary]=[]
var stock:Array=[]
var compact:Array=[]
var wanted:Dictionary={}
var loading:Dictionary={}
var next_refresh:=0.
var task:=-1
var pending:Import
var addresses:Dictionary={}
var previous:Array=[]

func catalogue(data:Dictionary) -> void:
	if stock:return
	for item in data.items:
		if item.bay!="personal":continue
		stock.append(item)
		if float(item.variants[0].size[1])<2.06:compact.append(item)

func retire() -> void:
	if task>=0:
		preload("res://scripts/worker_retirement.gd").submit(pending,task)
		task=-1
	pending=null

func index(view) -> void:
	addresses.clear()
	var municipal:Array=[]
	for place in view.places:
		if place.kind not in ["parking","restaurant"]:continue
		addresses[place.id]=place
		if place.kind=="parking":municipal.append(place)
	for place in addresses.values():
		if place.kind!="restaurant":continue
		place.erase("sharedLot")
		var nearest:=76.*76.
		for lot in municipal:
			var distance:=Vector2(lot.x,lot.z).distance_squared_to(Vector2(place.x,place.z))
			if distance<=nearest:
				nearest=distance
				place.sharedLot=lot

func sync(view,entries:Array,refresh:=true) -> void:
	if refresh:index(view)
	elif entries==previous:return
	previous=entries
	for place in addresses.values():place.erase("guestBays")
	wanted.clear()
	var occupied:={}
	for row in entries:
		var place:Dictionary=addresses.get(row[0],{})
		if not place:continue
		var i:=int(row[1])
		var seed_value:=int(row[2])
		var spot:=Parking.guest_slot(place,i)
		if not spot:continue
		var point:=Vector2(spot.x,spot.z)
		if occupied.has(point):continue
		occupied[point]=true
		if i>=0:
			place.guestBays=int(place.get("guestBays",0))|(1<<i)
		var key:="%s/%d/%d"%[place.id,i,seed_value]
		wanted[key]={"key":key,"seed":seed_value,"point":point,"cell":Preparation.cell(spot),"venue":place.id,"bay":i,
			"yaw":spot.yaw,"dir":Vector2.UP.rotated(-spot.yaw),"curb":i<0,"speed":0.}
	for place in addresses.values():
		for shown in view.map_blocks.get(Preparation.cell(place),[]):
			if shown.get("id")==place.id:shown.guestBays=place.get("guestBays",0)
	next_refresh=0.

func blocks(point:Vector2,radius:float) -> bool:
	for car in cars:
		var offset:Vector2=point-car.point
		if absf(offset.dot(car.dir))<car.length*.5+radius and absf(offset.cross(car.dir))<car.width*.5+radius:return true
	return false

func visible_here(view,entry:Dictionary) -> bool:
	if not view.batches.has(entry.cell) or view.position_2d.distance_squared_to(entry.point)>90.*90.:return false
	# The GPS roster and the block geometry stream independently. Never
	# place a car in a stale row, or on a plot whose stripes are not loaded.
	var marked:=false
	for plot in view.map_blocks.get(entry.cell,[]):
		if plot.get("id")!=entry.venue:continue
		var spot:=Parking.guest_slot(plot,entry.bay)
		marked=not spot.is_empty() and Vector2(spot.x,spot.z).is_equal_approx(entry.point)
		break
	if not marked:return false
	if view.car:
		var origin:Vector3=view.car.position
		if Vector2(origin.x,origin.z).distance_squared_to(entry.point)<2.6*2.6:return false
	return true

func advance(activity,dt:float) -> void:
	if not wanted and not cars and task<0:return
	var view=activity.street
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		if wanted.has(loading.key) and wanted[loading.key].point==loading.point and visible_here(view,loading):
			var root:=Node3D.new()
			var model:=Art.instance(activity.renderer,loading.code,loading.trim,pending,loading.seed)
			root.add_child(model)
			model.rotation.y=PI*.5
			Art.contact(model,Vector2(loading.length,loading.width),-.011)
			root.position=Vector3(loading.point.x,.027,loading.point.y)
			root.rotation.y=loading.yaw
			view.district.add_child(root)
			activity.tint_new_meshes()
			loading.node=root
			cars.append(loading)
		pending=null
		loading={}
		return
	next_refresh-=dt
	if next_refresh>0.:return
	var shown:={}
	for i in range(cars.size()-1,-1,-1):
		var car:Dictionary=cars[i]
		if not wanted.has(car.key) or not visible_here(view,car) or wanted[car.key].point!=car.point:
			car.node.queue_free()
			cars.remove_at(i)
		else:shown[car.key]=true
	var nearest:=INF
	for entry in wanted.values():
		if shown.has(entry.key) or not visible_here(view,entry):continue
		var distance:float=view.position_2d.distance_squared_to(entry.point)
		if distance<nearest:
			nearest=distance
			loading=entry
	if not loading:
		next_refresh=.25
		return
	if not stock:catalogue(Preparation.catalogue())
	var pool:=compact if loading.curb and compact else stock
	var item:Dictionary=pool[int(loading.seed)%pool.size()]
	loading.code=item.code
	loading.trim=(int(loading.seed)>>6)%item.variants.size()
	var size:Array=item.variants[loading.trim].size
	loading.length=float(size[0])
	loading.width=float(size[1])
	pending=Import.new(Art.path(loading.code,loading.trim))
	task=WorkerThreadPool.add_task(pending.parse,false,"Customer vehicle")
