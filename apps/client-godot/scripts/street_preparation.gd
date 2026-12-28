extends RefCounted
## One private payload per street load. Nothing here accesses a live node,
## shared template, material or viewport. The owner consumes results only
## after joining this one task and discards the lot on cancellation.
const Art=preload("res://scripts/vehicle_art.gd")
const ArtImport=preload("res://runtime3d/look_render.gd").ArtImport
const Roads=preload("res://scripts/district_roads.gd")
const Parking=preload("res://scripts/public_parking.gd")
const Surfaces=preload("res://scripts/outdoor_surfaces.gd")
const BLOCK:float=Roads.BLOCK
const CHUNK_BLOCKS:=4
var roads:=Roads.new()
var horizon:=preload("res://scripts/district_horizon.gd").new()
var ground:Array[Image]=[]
var details:Dictionary={}
var read_ground:=false
const Normals=Surfaces.Normals
var normals:Dictionary={}
var blocks:={}
var stock:Dictionary
var model:Dictionary
var parsed:ArtImport
var read_finish:=false
var finish:=Color.TRANSPARENT
var task:=-1
var cancelled:=Semaphore.new()
var queued:=0
var started:=0
var finished:=0

static func catalogue() -> Dictionary:
	var path:="res://runtime3d/data/vehicles.bin"
	if not FileAccess.file_exists(path):path="res://runtime3d/data/supply.json"
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func select_model(items:Array,sku:String) -> Dictionary:
	var fallback:Dictionary
	for item in items:
		if item.recipe=="hatch" and not fallback:fallback=item
		for i in item.variants.size():
			var key:String=item.variants[i].key
			if key==sku or key.begins_with(sku+"-") or (item.recipe=="bike" and sku.contains("bike")):
				return {"item":item,"index":i}
	return {"item":fallback,"index":0}

static func cell(place:Dictionary) -> Vector2i:
	return Vector2i((Vector2(place.x,place.z)/BLOCK).floor())

# A places refresh can arrive ahead of its chunks after a move. Suppress
# old scenery anywhere on the new parcel, including the rear and side.
static func occupies(lot:Dictionary,place:Dictionary) -> bool:
	if lot.get("kind") in ["dealer","fishing","fuel","clinic"]:return true
	match lot.get("shopShape",lot.get("parcelShape","single")):
		"block":return true
		"corner":return lot.x==place.x or lot.z==place.z
		"wide":return lot.z==place.z
		"deep":return lot.x==place.x
	return lot.x==place.x and lot.z==place.z

# Keep precise real addresses and substitute their snapshots only where
# the server returned a visible frontage. Never overlay a generated lot.
static func partition(data:Dictionary,places:Array) -> Dictionary:
	var blocks_by_cell:={}
	var real:={}
	var facades:Dictionary=data.get("frontages",{})
	for place in places:
		if place.has("parkingLot"):
			var lot:=Parking.parcel(place)
			var index:=cell(lot)
			if not real.has(index):real[index]=[]
			real[index].append(lot)
		var k:=cell(place)
		if not real.has(k):real[k]=[]
		if facades.has(place.id):
			var shell:Dictionary=facades[place.id]
			# A saved edit may already have attached an older local shell.
			# The newly streamed plan controls both geometry and collision.
			var entry:Dictionary=place.merged({"snapshot":shell},true)
			if shell.has("exterior"):entry.exterior=shell.exterior
			real[k].append(entry)
		else:real[k].append(place)
	for chunk in data.chunks:
		var start:=Vector2i(int(chunk.x),int(chunk.z))*CHUNK_BLOCKS
		for x in CHUNK_BLOCKS:
			for z in CHUNK_BLOCKS:blocks_by_cell[start+Vector2i(x,z)]=[]
		for place in chunk.buildings:
			var key:=cell(place)
			if not blocks_by_cell.has(key):continue
			if real.has(key) and real[key].any(func(lot):return occupies(lot,place)):continue
			blocks_by_cell[key].append(place)
	for key in real:
		if blocks_by_cell.has(key):blocks_by_cell[key].append_array(real[key])
	return blocks_by_cell

func launch(data:Dictionary) -> void:
	var video:Dictionary=Engine.get_meta("rro_video",{})
	read_ground=not Surfaces.current() and int(video.get("surfaces",2))>0
	if int(video.get("surfaces",2))>=2:
		for group in [Normals.YARD,Normals.TRIM]:
			if not Normals.current(group):normals[group]=[]
		if int(video.get("characters",2))>=2 and not Normals.current(Normals.ACTOR):
			normals[Normals.ACTOR]=[]
	queued=Time.get_ticks_usec()
	task=WorkerThreadPool.add_task(prepare.bind(data),false,"District, road mask and vehicle")

func prepare(data:Dictionary) -> void:
	started=Time.get_ticks_usec()
	if cancelled.try_wait():return
	if not prepare_surfaces():return
	if cancelled.try_wait():return
	roads.prepare(data.regionId,Vector2(data.width,data.depth),data.places,data)
	if cancelled.try_wait():return
	roads._build()
	if cancelled.try_wait():return
	horizon.prepare(data.regionId,roads,data.places,data.get("chunks",[]))
	if cancelled.try_wait():return
	blocks=partition(data,data.places)
	stock=catalogue()
	if cancelled.try_wait():return
	var sku:String=data.get("vehicle","")
	if sku:
		model=select_model(stock.items,sku)
		if model.item.recipe!="bike":
			parsed=ArtImport.new(Art.path(model.item.code,model.index))
			parsed.parse()
			read_finish=not data.get("paintSeed",0)
			if parsed.state and read_finish:
				finish=preload("res://scripts/car_paint.gd").imported(parsed.state,model.index)
	finished=Time.get_ticks_usec()

func prepare_surfaces() -> bool:
	var decoded:={}
	if read_ground:
		ground=Surfaces.read_pages()
		for id:String in ["steel","timber"]:
			if cancelled.try_wait():return false
			var img:=Normals.decode(id)
			if img:details[id]=img
	for group:int in normals:
		if cancelled.try_wait():return false
		normals[group]=Normals.read_pages(group,decoded,details)
	for img:Image in details.values():img.generate_mipmaps()
	return true

# The caller holds the result until the new material has its own reference.
func take_normals(group:int) -> Texture2DArray:
	if not normals.has(group):return null
	var images:Array[Image]=normals[group]
	normals.erase(group)
	var video:Dictionary=Engine.get_meta("rro_video",{})
	if not images or int(video.get("surfaces",2))<2:return null
	if group==Normals.ACTOR and int(video.get("characters",2))<2:return null
	return Normals.acquire(group,images)

func cancel() -> void:
	# The region tables must outlive every reader, including on shutdown.
	# Only an interrupted initial load has a worker left at this point.
	if task<0:return
	cancelled.post()
	join(false)

func join(consume:=true) -> void:
	if task<0:return
	WorkerThreadPool.wait_for_task_completion(task)
	task=-1
	if consume and parsed and not parsed.loader:
		parsed.decode()
		if parsed.state and read_finish:
			finish=preload("res://scripts/car_paint.gd").imported(parsed.state,model.index)
