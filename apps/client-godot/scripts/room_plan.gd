extends RefCounted
## A private restaurant response belongs to one preparation until the swap.
## Workers can read the plan, but never the active world or the new viewport.
const OPENINGS:=["door","service-door","arch"]
const DoorCuts=preload("res://scripts/home_door.gd")
const Finishes=preload("res://scripts/venue_finishes.gd")
var task:=-1
var result:={}

func start(layout:Dictionary,venue:Dictionary,ids:Dictionary,fit:float) -> void:
	task=WorkerThreadPool.add_task(_prepare.bind(layout,venue,ids.duplicate(),fit),false,"Public room plan")

func _prepare(layout:Dictionary,venue:Dictionary,ids:Dictionary,fit:float) -> void:
	var paint:=Finishes.materials(layout,venue)
	result={"signature":signature(layout,venue,true),"finishes":paint}
	# Commercial plans derive their covered cells from the actual roof
	# during setup. Preserve that information when classifying openings.
	if not layout.has("site"):
		var size:=Vector2i(layout.width,layout.height)
		var wash:Dictionary=layout.get("restroom") if layout.get("restroom") else {}
		result.walls=wall_plan(paint.walls,wash,ids,size,fit,false,{})

func ready() -> bool:
	if task<0:return true
	if not WorkerThreadPool.is_task_completed(task):return false
	WorkerThreadPool.wait_for_task_completion(task)
	task=-1
	return true

func cancel() -> void:
	if task>=0:
		preload("res://scripts/worker_retirement.gd").submit(self,task)
		task=-1

static func signature(layout:Dictionary,venue:Dictionary,playable:bool) -> int:
	# Dish cycles change machine wear during service. Only the builder uses
	# its state for a repair badge. Neither should rebuild the live room.
	var fixtures:=[]
	for obj in layout.objects:
		var fixture:Dictionary=obj.duplicate()
		fixture.erase("wear")
		if playable:fixture.erase("state")
		fixtures.append(fixture)
	var signature:=hash([venue.get("id"),venue.get("isNpc"),layout.width,layout.height,layout.cells,layout.get("floorTypes"),layout.walls,fixtures,layout.get("rooms"),layout.get("restroom"),layout.get("janitorDock"),layout.get("iceMachine"),layout.get("walkIn"),layout.get("dumpster"),layout.get("lightSwitch"),layout.get("switches")])
	if layout.has("site"):
		signature=hash([signature,venue.get("name"),layout.site,layout.get("editLevel"),layout.get("belowCells"),layout.get("entrance")])
	return signature

static func wall_plan(edges:Array,restroom:Dictionary,ids:Dictionary,size:Vector2i,doorway_fit:float,commercial:bool,cover:Dictionary) -> Dictionary:
	# Work in quarter-metres so opposite edge labels share a centre. The
	# server's half-metre cells mark traversable centre lines, not jambs.
	var spans:={}
	for edge in edges:
		if edge.get("walkIn"):continue
		# These short partitions have dedicated meshes and moving privacy panels.
		if restroom.get("stalls") and edge.edge=="east" and edge.y==1 and edge.x>=restroom.x and edge.x<restroom.x+restroom.width-1:continue
		var normal: Vector3={"north":Vector3.FORWARD,"south":Vector3.BACK,"west":Vector3.LEFT,"east":Vector3.RIGHT}[edge.edge]
		var at:=Vector2i(2*edge.x+1+normal.x,2*edge.y+1+normal.z)
		var key: String=ids.get("wall-"+str(edge.wallStyleId)+"-"+str(edge.openingType),"")
		if key.is_empty():continue
		spans[at]={"key":key,"normal":normal,"open":edge.openingType in OPENINGS,
			"window":edge.openingType=="window",
			"glass":edge.wallStyleId=="glass-partition",
			"solid":edge.openingType=="solid" and edge.wallStyleId!="glass-partition",
			"axis":Vector2i(2,0) if normal.x==0. else Vector2i(0,2)}
		if commercial:
			# Doors can be saved from either side. Face daylight away from
			# the enclosed tile even if the builder clicked from the yard.
			var tile:=Vector2i(edge.x,edge.y)
			var other:=tile+Vector2i(normal.x,normal.z)
			spans[at].exterior=cover.has(tile)!=cover.has(other)
			if cover.has(other) and not cover.has(tile):spans[at].normal=-normal
	var cuts:=DoorCuts.for_spans(spans,size,doorway_fit)
	return {"spans":spans,"keys":spans.keys(),"cursor":0,"cuts":cuts}
