extends RefCounted
## Unsaved changes stay in this floor plan. Existing item IDs follow the
## piece between storage and the room. Only the server can issue owned IDs.
const UI=preload("res://scripts/atlas_ui.gd")
const SIDES:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const EDGES:=["north","east","south","west"]
var state:Dictionary
var floors:Array=[]
var level:=0
var plan:Dictionary:
	get:return floors[level] if floors else {}
var stairwell:=Rect2i()
var steps:=Rect2i()
var landing:=Vector2i.ZERO
var placed:=0
var limit:Rect2i
var entry:Vector2i:
	get:return landing if level else Vector2i(floori(limit.size.x*.5),limit.size.y-1)
var catalog:={}
var owned:={}
var stored:={}
var costs:=0
var purchases:=0
var serial:=0
var last_check:=[]
var last_issue:=""
var undo_stack:Array[Dictionary]=[]
var redo_stack:Array[Dictionary]=[]

static func split(layout:Dictionary) -> Array:
	var ground:=layout.duplicate()
	ground.erase("upperFloors")
	return [ground]+layout.get("upperFloors",[])

static func pieces(plans:Array) -> Array:
	var result:=[]
	for storey in plans:result.append_array(storey.objects)
	return result

func select_level(index:int) -> void:
	level=clampi(index,0,floors.size()-1)
	last_check.clear()

func setup(data:Dictionary) -> void:
	state=data
	floors=split(data.home.layout.duplicate(true))
	select_level(level)
	limit=Rect2i(0,0,plan.width,plan.height)
	stairwell=Rect2i()
	steps=Rect2i()
	if floors.size()>1:
		var stair:Dictionary=floors[0].stairs
		stairwell=Rect2i(stair.x,stair.y,stair.width,stair.height)
		steps=Rect2i(stairwell.position,stairwell.size-Vector2i.DOWN)
		landing=Vector2i(steps.position.x,steps.end.y)
	catalog.clear()
	owned.clear()
	undo_stack.clear()
	redo_stack.clear()
	for item in data.furniture:catalog[item.id]=item
	for item in data.inventory+pieces(floors):owned[item.id]=item.definitionId
	account()

func account() -> void:
	last_check.clear()
	stored=owned.duplicate()
	costs=0
	purchases=0
	var items:=pieces(floors)
	placed=items.size()
	for obj in items:
		if owned.has(obj.id):stored.erase(obj.id)
		else:
			purchases+=1
			costs+=int(catalog[obj.definitionId].priceCents)

func dirty() -> bool:
	return floors!=split(state.home.layout)

func payload() -> Dictionary:
	var layout:Dictionary=floors[0].duplicate()
	if floors.size()>1:layout.upperFloors=floors.slice(1)
	return {"action":"save","regionId":state.regionId,"area":state.get("area","suburb"),"version":state.version,
		"expectedCents":-costs,"layout":layout}

func keyed(objects:Array) -> Dictionary:
	var result:={}
	for item in objects:result[item.id]=item
	return result

# Match by persistent instance ID. Keep a local edit when another visitor
# moved a different piece. Never silently replace a competing edit or let
# undo restore someone else's old saved layout.
func merge_saved(latest:Dictionary) -> bool:
	if not dirty():
		setup(latest)
		return true
	var prior:=split(state.home.layout)
	var remote:=split(latest.home.layout)
	if remote.size()!=prior.size():return false
	var merged:=[]
	var active:=level
	for index in floors.size():
		var result:=merge_floor(floors[index],prior[index],remote[index])
		if not result:return false
		merged.append(result)
	var saved_floors:=floors
	floors=merged
	for index in floors.size():
		select_level(index)
		for obj in plan.objects:
			if placement_issue(obj):
				floors=saved_floors
				select_level(active)
				return false
	select_level(active)
	setup(latest)
	if merged!=floors:
		undo_stack.append({"floors":floors,"level":level})
		floors=merged
		account()
	return true

func merge_floor(current:Dictionary,prior:Dictionary,remote:Dictionary) -> Dictionary:
	if prior.cells!=remote.cells or prior.walls!=remote.walls:return {}
	var local:=keyed(current.objects)
	var original:=keyed(prior.objects)
	var proposed:=keyed(remote.objects)
	if original.size()!=proposed.size():return {}
	for id in original:
		if not proposed.has(id):return {}
		if original[id]==proposed[id]:continue
		if local.get(id)==original[id]:local[id]=proposed[id]
		elif local.get(id)!=proposed[id]:return {}
	return current.merged({"objects":local.values()},true)

func commit(key:String,rows:Array,transferred_id:="") -> void:
	if plan[key]==rows:return
	# A stroke replaces one array. Immutable tile and segment records let
	# even a large repaint share the untouched arrays with its undo history.
	undo_stack.append({"floors":floors,"level":level})
	if undo_stack.size()>64:undo_stack.pop_front()
	redo_stack.clear()
	floors=floors.duplicate()
	floors[level]=plan.duplicate()
	floors[level][key]=rows
	if transferred_id:
		for index in floors.size():
			if index==level:continue
			var kept:Array=floors[index].objects.filter(func(obj):return obj.id!=transferred_id)
			if kept.size()!=floors[index].objects.size():
				floors[index]=floors[index].merged({"objects":kept},true)
	account()

func history(forward:bool) -> void:
	var source:=redo_stack if forward else undo_stack
	if source.is_empty():return
	var target:=undo_stack if forward else redo_stack
	target.append({"floors":floors,"level":level})
	var previous:Dictionary=source.pop_back()
	floors=previous.floors
	select_level(previous.level)
	account()

func span(id:String,turn:int) -> Vector2i:
	var def:Dictionary=catalog[id]
	return Vector2i(def.height,def.width) if turn%180 else Vector2i(def.width,def.height)

func footprint(obj:Dictionary) -> Rect2i:
	return Rect2i(Vector2i(obj.x,obj.y),span(obj.definitionId,obj.rotation))

func candidate(definition:String,id:="") -> Dictionary:
	if not id:
		serial+=1
		id="new-%d"%serial
	return {"id":id,"definitionId":definition,"x":0,"y":0,"rotation":0}

func move(obj:Dictionary,remove:=false) -> void:
	var rows:Array=plan.objects.duplicate()
	for i in rows.size():
		if rows[i].id==obj.id:
			if remove:rows.remove_at(i)
			else:rows[i]=obj.duplicate()
			commit("objects",rows)
			return
	if not remove:
		rows.append(obj.duplicate())
		commit("objects",rows,obj.id)

func on_other_floor(id:String) -> bool:
	for index in floors.size():
		if index!=level and floors[index].objects.any(func(obj):return obj.id==id):return true
	return false

func purchase_issue(id:String,from_storage:bool) -> String:
	if placed>=state.home.objectLimit:return "Home limit reached. Store a piece first."
	if not from_storage:
		if owned.size()+purchases>=state.storageLimit:return "Inventory full. Sell a stored piece first."
		var gap:=costs+int(catalog[id].priceCents)-int(state.cashCents)
		if gap>0:return "You need %s more."%UI.money(gap)
	return ""

func placement_issue(obj:Dictionary,eye:=Vector2.INF) -> String:
	var bounds:=footprint(obj)
	if not limit.encloses(bounds):return "Keep the whole piece inside the room."
	if stairwell.intersects(bounds):return "Keep the stairs and landing clear."
	if eye!=Vector2.INF and Rect2(bounds).grow(.35).has_point(eye):return "Step away from this spot."
	if last_check==[obj.id,bounds]:return last_issue
	last_check=[obj.id,bounds]
	last_issue=_check_piece(obj,bounds)
	return last_issue

func _check_piece(obj:Dictionary,bounds:Rect2i) -> String:
	var moving:=false
	for other in plan.objects:
		if other.id==obj.id:moving=true
		elif footprint(other).intersects(bounds):return "That space is occupied."
	if not moving and not on_other_floor(obj.id):
		var issue:=purchase_issue(obj.definitionId,owned.has(obj.id))
		if issue:return issue
	for wall in plan.walls:
		var issue:=crossing(bounds,wall)
		if issue:return issue
	return access_issue(obj)

static func crossing(bounds:Rect2i,wall:Dictionary) -> String:
	var a:=Vector2i(wall.x,wall.y)
	var b:Vector2i=a+SIDES[EDGES.find(wall.edge)]
	if bounds.has_point(a) and bounds.has_point(b):return "A partition crosses this space."
	if wall.openingType=="door" and (bounds.has_point(a) or bounds.has_point(b)):return "Keep the doorway clear."
	return ""

func repaint(area:Rect2i,finish:String) -> void:
	var rows:Array=plan.cells.duplicate()
	for i in rows.size():
		var cell:Dictionary=rows[i]
		if area.has_point(Vector2i(cell.x,cell.y)):
			rows[i]=cell.merged({"surfaceId":finish},true)
	commit("cells",rows)

# Walls always anchor to the tile north or west of the shared grid line.
# A door replaces the panel at that edge. Clearing never removes the shell.
func wall_stroke(start:Vector2,end:Vector2,kind:String,finish:String) -> Dictionary:
	var across:=absf(start.y-roundf(start.y))<=absf(start.x-roundf(start.x))
	var line:=roundi(start.y if across else start.x)
	var outer:=line<=0 or line>=(limit.size.y if across else limit.size.x)
	var edge:=("north" if line==0 else "south") if across else ("west" if line==0 else "east")
	var tile:=maxi(0,line-1)
	var last:=(limit.size.x if across else limit.size.y)-1
	var anchor:=clampi(floori(start.x if across else start.y),0,last)
	var stop:=anchor if kind=="door" else clampi(floori(end.x if across else end.y),0,last)
	var low:=mini(anchor,stop)
	var high:=maxi(anchor,stop)
	var result:={"a":Vector2(low,line) if across else Vector2(line,low),
		"b":Vector2(high+1,line) if across else Vector2(line,high+1),"issue":"","rows":[]}
	if state.home.tenure!="own":result.issue="Rental walls are fixed."
	elif line<0 or line>(limit.size.y if across else limit.size.x):result.issue="Choose a grid edge."
	elif outer and kind not in ["solid","window"]:result.issue="Only walls and windows fit on the exterior."
	elif not outer and kind=="window":result.issue="Choose an exterior wall for a window."
	elif not level and across and line==limit.size.y and low<=entry.x and high>=entry.x:result.issue="Keep the front door clear."
	if result.issue:return result
	for wall in plan.walls:
		var pos:=int(wall.x if across else wall.y)
		if wall.edge==edge and (wall.y if across else wall.x)==tile and pos>=low and pos<=high:continue
		result.rows.append(wall)
	if kind=="erase":return result
	for pos in range(low,high+1):
		var wall:={"x":pos if across else tile,"y":tile if across else pos,
			"edge":edge,"openingType":kind,"wallStyleId":finish}
		if stairwell.has_area():
			var a:=Vector2i(wall.x,wall.y)
			var b:Vector2i=a+SIDES[EDGES.find(edge)]
			if (stairwell.has_point(a) and stairwell.has_point(b)) or (kind=="door" and (steps.has_point(a) or steps.has_point(b))):
				result.issue="Keep the stairwell clear."
				return result
		for obj in plan.objects:
			result.issue=crossing(footprint(obj),wall)
			if result.issue:return result
		result.rows.append(wall)
	return result

func collision() -> Dictionary:
	var tiles:=PackedInt32Array()
	tiles.resize(limit.get_area())
	for wall in plan.walls:
		if wall.openingType=="door":continue
		var direction:=EDGES.find(wall.edge)
		var a:=Vector2i(wall.x,wall.y)
		var b:Vector2i=a+SIDES[direction]
		tiles[a.x+a.y*limit.size.x]|=1<<direction
		if limit.has_point(b):tiles[b.x+b.y*limit.size.x]|=1<<((direction+2)%4)
	var boxes:=[]
	if steps.has_area():
		var bounds:=Rect2(steps).grow(.33)
		boxes.append([bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y])
	for obj in plan.objects:
		var r:=Rect2(footprint(obj)).grow(.33)
		boxes.append([r.position.x,r.position.y,r.end.x,r.end.y])
	return {"width":limit.size.x,"height":limit.size.y,"speed":4.8,"cells":tiles,"boxes":boxes}

func flood(tiles:PackedInt32Array,occupied:Dictionary) -> Dictionary:
	var todo:Array[Vector2i]=[entry]
	var visited:={entry:true}
	while todo:
		var pos:Vector2i=todo.pop_back()
		for i in 4:
			var next:Vector2i=pos+SIDES[i]
			if visited.has(next) or not limit.has_point(next) or occupied.has(next):continue
			if tiles[pos.x+pos.y*limit.size.x]&(1<<i):continue
			visited[next]=true
			todo.append(next)
	return visited

func all_access_issue() -> String:
	var active:=level
	for index in floors.size():
		select_level(index)
		var message:=access_issue()
		if message:
			select_level(active)
			return ("Floor %d   ·   "%(index+1) if floors.size()>1 else "")+message
	select_level(active)
	return ""

func access_issue(preview:Dictionary={}) -> String:
	var tiles:PackedInt32Array=collision().cells
	if not preview and flood(tiles,{}).size()<limit.get_area():return "Add a door to each enclosed room."
	var occupied:={}
	for x in range(steps.position.x,steps.end.x):
		for y in range(steps.position.y,steps.end.y):occupied[Vector2i(x,y)]=true
	for obj in plan.objects+[preview]:
		if not obj or (preview and obj.id==preview.id and not is_same(obj,preview)):continue
		var rect:=footprint(obj)
		for x in range(rect.position.x,rect.end.x):
			for y in range(rect.position.y,rect.end.y):occupied[Vector2i(x,y)]=true
	var open:=flood(tiles,occupied)
	for x in range(steps.position.x,steps.end.x):
		if not open.has(Vector2i(x,steps.end.y)):return "Leave a path to the stairs."
	for wall in plan.walls:
		if wall.openingType!="door":continue
		var a:=Vector2i(wall.x,wall.y)
		var b:Vector2i=a+SIDES[EDGES.find(wall.edge)]
		if not open.has(a) or (limit.has_point(b) and not open.has(b)):return "Leave a path to every doorway."
	return ""
