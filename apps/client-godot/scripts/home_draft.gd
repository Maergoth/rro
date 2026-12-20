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
var build_cost:=0
var rates:Dictionary={}
var old_floors:Array=[]
var old_walls:Array[Dictionary]=[]
var preview_key:=[]
var preview_cents:=0
var room_brush:={}
var purchases:=0
var serial:=0
var last_check:=[]
var last_issue:=""
var undo_stack:Array[Dictionary]=[]
var redo_stack:Array[Dictionary]=[]

static func split(layout:Dictionary) -> Array:
	var ground:=layout.duplicate()
	ground.erase("upperFloors")
	var levels:Array=[ground]+layout.get("upperFloors",[])
	for index in levels.size():
		if not levels[index].has("switches"):
			var rows:=default_switches(levels[index],layout.get("stairs",{}),index>0)
			levels[index]=levels[index].merged({"switches":rows})
	return levels

# Older layouts omit switches. Choose the same nearest panels and second
# entry control as the server. An explicit empty array remains empty.
static func default_switches(storey:Dictionary,stair:Dictionary={},upper:=false) -> Array:
	if not storey.get("cells",[]) or not storey.get("walls",[]):return []
	var start:=Vector2i(floori(storey.width*.5),storey.height-1)
	var cutout:=Rect2i()
	if stair:
		cutout=Rect2i(stair.x,stair.y,stair.width,stair.height-1)
		if upper:start=Vector2i(stair.x,cutout.end.y)
	var entrance:String=storey.cells[start.y*int(storey.width)+start.x].surfaceId
	var nearest:={}
	var distances:={}
	var farthest:Dictionary={}
	var longest:=-1
	for wall in storey.walls:
		if wall.openingType!="solid":continue
		var tile:=Vector2i(wall.x,wall.y)
		if cutout.has_point(tile):continue
		var finish:String=storey.cells[tile.y*int(storey.width)+tile.x].surfaceId
		var delta:Vector2i=(tile-start)*2+SIDES[EDGES.find(wall.edge)]
		var distance:=delta.length_squared()
		var pos:={"x":wall.x,"y":wall.y,"edge":wall.edge}
		if distance<distances.get(finish,INF):
			distances[finish]=distance
			nearest[finish]=pos
		if finish==entrance and distance>=longest:
			longest=distance
			farthest=pos
	var rows:=nearest.values()
	if farthest and farthest!=nearest[entrance]:rows.append(farthest)
	return rows

static func pieces(plans:Array) -> Array:
	var result:=[]
	for storey in plans:result.append_array(storey.objects)
	return result

func select_level(index:int) -> void:
	level=clampi(index,0,floors.size()-1)
	last_check.clear()
	room_brush={}

func setup(data:Dictionary) -> void:
	state=data
	rates=data.get("construction",{})
	old_floors=split(data.home.layout)
	old_walls.clear()
	for storey in old_floors:old_walls.append(index_walls(storey.walls))
	floors=old_floors.duplicate(true)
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
	preview_key.clear()
	room_brush={}
	stored=owned.duplicate()
	build_cost=0
	if rates:
		for index in floors.size():
			var storey:Dictionary=floors[index]
			for tile in storey.cells:
				build_cost+=tile_price(index,tile)
			build_cost+=wall_price(index,storey.walls)
	costs=build_cost
	purchases=0
	var items:=pieces(floors)
	placed=items.size()
	for obj in items:
		if owned.has(obj.id):stored.erase(obj.id)
		else:
			purchases+=1
			costs+=int(catalog[obj.definitionId].priceCents)

static func wall_key(w:Dictionary) -> int:
	return 4*(int(w.x)+256*int(w.y))+EDGES.find(w.edge)

static func index_walls(rows:Array) -> Dictionary:
	var result:={}
	for w in rows:result[wall_key(w)]=w
	return result

func tile_price(index:int,tile:Dictionary) -> int:
	var old:Dictionary=old_floors[index].cells[int(tile.y)*limit.size.x+int(tile.x)]
	if old.surfaceId==tile.surfaceId and old.get("unfinished")==tile.get("unfinished"):return 0
	return int(rates.floors[tile.surfaceId])+(int(rates.framingCents) if old.get("unfinished",false) else 0)

func wall_price(index:int,rows:Array) -> int:
	var total:=0
	for w in rows:
		var old:Dictionary=old_walls[index].get(wall_key(w),{})
		if old and old.wallStyleId==w.wallStyleId and old.openingType==w.openingType:continue
		total+=int(rates.walls[w.wallStyleId])+int(rates.openings[w.openingType])
	return total

# Quote the final draft, including credit for replacing an unsaved stroke.
# A demolition can cancel pending work, never refund an already saved wall.
func preview_bill(tool:String,finish:String,stroke:Dictionary) -> int:
	if not rates or not stroke or tool=="switch" or state.home.tenure!="own":return costs
	var key:=[tool,finish,level,stroke.get("area"),stroke.get("a"),stroke.get("b"),stroke.get("seed")]
	if key==preview_key:return preview_cents
	preview_key=key
	preview_cents=costs
	if stroke.get("key")=="cells":
		for i in stroke.members:
			preview_cents+=tile_price(level,stroke.rows[i])-tile_price(level,plan.cells[i])
	elif stroke.has("area"):
		for cell in plan.cells:
			if stroke.area.has_point(Vector2i(cell.x,cell.y)):
				preview_cents+=tile_price(level,finished(cell,finish))-tile_price(level,cell)
	elif stroke.has("rows"):
		preview_cents+=wall_price(level,stroke.rows)-wall_price(level,plan.walls)
	return preview_cents

func dirty() -> bool:
	return floors!=old_floors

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
	var prior:=old_floors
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
	if prior.switches!=remote.switches:
		if current.walls!=prior.walls or (current.switches!=prior.switches and current.switches!=remote.switches):return {}
		current=current.merged({"switches":remote.switches},true)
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
	if key!="objects" and state.home.tenure!="own":return
	if plan[key]==rows:return
	# A stroke replaces one array. Immutable tile and segment records let
	# even a large repaint share the untouched arrays with its undo history.
	undo_stack.append({"floors":floors,"level":level})
	if undo_stack.size()>64:undo_stack.pop_front()
	redo_stack.clear()
	floors=floors.duplicate()
	floors[level]=plan.duplicate()
	floors[level][key]=rows
	if key=="walls":
		# Demolishing the host or cutting a window removes its switch in
		# the same history step. Repainting the panel preserves the fitting.
		var hosts:=index_walls(rows)
		floors[level].switches=plan.switches.filter(func(item):
			var wall:Dictionary=hosts.get(wall_key(item),{})
			return wall.get("openingType")=="solid")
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

func footprint(obj:Dictionary) -> Rect2:
	return Rect2(Vector2(obj.x,obj.y),Vector2(span(obj.definitionId,obj.rotation)))

func carpet(obj:Dictionary) -> bool:
	return catalog[obj.definitionId].get("carpet",false)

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
	if not from_storage and catalog[id].get("auctionOnly",false):return "World auction exclusive. Win a piece and place it from Storage."
	if not from_storage and catalog[id].get("rewardOnly",false):return "Earn a Legendary piece every 3 qualifying work hours. Place it from Storage."
	if placed>=state.home.objectLimit:return "Home limit reached. Store a piece first."
	if not from_storage:
		if owned.size()+purchases>=state.storageLimit:return "Inventory full. Sell a stored piece first."
		var gap:=costs+int(catalog[id].priceCents)-int(state.cashCents)
		if gap>0:return "You need %s more."%UI.money(gap)
	return ""

func placement_issue(obj:Dictionary,eye:=Vector2.INF) -> String:
	var bounds:=footprint(obj)
	if bounds.position.snapped(Vector2.ONE*.5)!=bounds.position:return "Use half-tile steps."
	if not Rect2(limit).encloses(bounds):return "Keep the whole piece inside the room."
	if Rect2(stairwell).intersects(bounds):return "Keep the stairs and landing clear."
	if eye!=Vector2.INF and not carpet(obj) and bounds.grow(.35).has_point(eye):return "Step away from this spot."
	if last_check==[obj.id,bounds]:return last_issue
	last_check=[obj.id,bounds]
	last_issue=_check_piece(obj,bounds)
	return last_issue

func _check_piece(obj:Dictionary,bounds:Rect2) -> String:
	var moving:=false
	for other in plan.objects:
		if other.id==obj.id:moving=true
		elif carpet(obj)==carpet(other) and footprint(other).intersects(bounds):return "That space is occupied."
	for y in range(floori(bounds.position.y),ceili(bounds.end.y)):
		for x in range(floori(bounds.position.x),ceili(bounds.end.x)):
			if plan.cells[x+y*limit.size.x].get("unfinished",false):return "Finish the floor in Build before furnishing."
	if not moving and not on_other_floor(obj.id):
		var issue:=purchase_issue(obj.definitionId,owned.has(obj.id))
		if issue:return issue
	for wall in plan.walls:
		var issue:=crossing(bounds,wall)
		if issue:return issue
	return access_issue(obj)

static func crossing(bounds:Rect2,wall:Dictionary) -> String:
	var a:=Vector2(wall.x,wall.y)
	var b:Vector2=a+Vector2(SIDES[EDGES.find(wall.edge)])
	var first:=bounds.intersects(Rect2(a,Vector2.ONE))
	var second:=bounds.intersects(Rect2(b,Vector2.ONE))
	if first and second:return "A partition crosses this space."
	if wall.openingType=="door" and (first or second):return "Keep the doorway clear."
	return ""

static func finished(tile:Dictionary,finish:String) -> Dictionary:
	var painted:=tile.merged({"surfaceId":finish},true)
	painted.erase("unfinished")
	return painted

func repaint(area:Rect2i,finish:String) -> void:
	if state.home.tenure!="own":return
	var rows:Array=plan.cells.duplicate()
	for i in rows.size():
		var cell:Dictionary=rows[i]
		if area.has_point(Vector2i(cell.x,cell.y)):
			rows[i]=finished(cell,finish)
	commit("cells",rows)

# Room boundaries follow the plan, not the walking mesh. Furniture must
# never split a room, and an open doorway still divides the two finishes.
func room_stroke(point:Vector2,kind:String,finish:String) -> Dictionary:
	if state.home.tenure!="own":return {"issue":"Rental finishes are fixed."}
	var start:=Vector2i(point.floor())
	if not limit.has_point(start):return {"issue":"Aim inside the room."}
	var start_index:=start.x+start.y*limit.size.x
	var key:="cells" if kind=="floor" else "walls"
	if room_brush.get("key")==key and room_brush.finish==finish and room_brush.members.has(start_index):return room_brush
	var edges:={}
	for i in plan.walls.size():
		var w:Dictionary=plan.walls[i]
		var cell:=Vector2i(w.x,w.y)
		var side:Vector2i=SIDES[EDGES.find(w.edge)]
		# A doubled tile coordinate plus a normal identifies the same
		# segment when approached from either side.
		edges[cell*2+side]=i
	var members:={start_index:true}
	var queue:Array[Vector2i]=[start]
	var boundary:={}
	while queue:
		var here:Vector2i=queue.pop_back()
		for side in SIDES:
			var segment:Vector2i=here*2+side
			if edges.has(segment):
				boundary[edges[segment]]=true
				continue
			var next:Vector2i=here+side
			if not limit.has_point(next):return {"issue":"Enclose the room first."}
			var index:=next.x+next.y*limit.size.x
			if not members.has(index):
				members[index]=true
				queue.append(next)
	var rows:Array=plan[key].duplicate()
	if key=="cells":
		for i in members:rows[i]=finished(rows[i],finish)
	else:
		# Leave installed doors and windows intact, including their prices.
		for i in boundary.keys():
			if rows[i].openingType!="solid":boundary.erase(i)
			else:rows[i]=rows[i].merged({"wallStyleId":finish},true)
		if not boundary:return {"issue":"No solid walls to paint here."}
	room_brush={"seed":start_index,"members":members,"boundary":boundary,"key":key,
		"finish":finish,"rows":rows,"issue":""}
	return room_brush

func switch_stroke(point:Vector2,existing:Array) -> Dictionary:
	var result:={"a":point,"b":point,"wall":{},"rows":existing,"issue":"","removing":false}
	if state.home.tenure!="own":
		result.issue="Only owners can change light switches."
		return result
	# Only mounted edges participate in snapping, so a nearby empty grid
	# line cannot hide a partition. Match the canonical side used by walls.
	var best:=.53*.53
	for wall in plan.walls:
		var start:=Vector2(wall.x+int(wall.edge=="east"),wall.y+int(wall.edge=="south"))
		var end:=start+(Vector2.DOWN if wall.edge in ["east","west"] else Vector2.RIGHT)
		var distance:=point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,start,end))
		if distance>=best:continue
		best=distance
		result.a=start
		result.b=end
		result.wall=wall
	var wall:Dictionary=result.wall
	if wall.get("openingType")!="solid":
		result.issue="Choose a solid wall for the switch."
		return result
	if steps.has_point(Vector2i(wall.x,wall.y)):
		result.issue="Keep light switches out of the stairwell."
		return result
	var key:=wall_key(wall)
	result.rows=existing.duplicate()
	for i in existing.size():
		if wall_key(existing[i])==key:
			result.removing=true
			result.rows.remove_at(i)
			return result
	result.rows.append({"x":wall.x,"y":wall.y,"edge":wall.edge})
	return result

# Walls always anchor to the tile north or west of the shared grid line.
# A door replaces the panel at that edge. Clearing never removes the shell.
func wall_stroke(start:Vector2,end:Vector2,kind:String,finish:String) -> Dictionary:
	var across:=absf(start.y-roundf(start.y))<=absf(start.x-roundf(start.x))
	# At a junction the drag disambiguates the edge. A click still picks
	# one segment. Openings always snap to the original wall.
	var delta:=end-start
	var junction:=kind in ["solid","erase"] and start.distance_to(start.round())<.38 and delta.length()>.22
	if junction:across=absf(delta.x)>=absf(delta.y)
	var line:=roundi(start.y if across else start.x)
	var outer:=line<=0 or line>=(limit.size.y if across else limit.size.x)
	var edge:=("north" if line==0 else "south") if across else ("west" if line==0 else "east")
	var tile:=maxi(0,line-1)
	var last:=(limit.size.x if across else limit.size.y)-1
	var anchor:=clampi(floori(start.x if across else start.y),0,last)
	var stop:=anchor if kind=="door" else clampi(floori(end.x if across else end.y),0,last)
	var low:=mini(anchor,stop)
	var high:=maxi(anchor,stop)
	if junction:
		var vertex:=clampi(roundi(start.x if across else start.y),0,last+1)
		var direction:=1 if (delta.x if across else delta.y)>0. else -1
		var target:=clampi(vertex+direction*maxi(1,roundi(absf((end.x if across else end.y)-vertex))),0,last+1)
		low=mini(vertex,target)
		high=maxi(vertex,target)-1
	var result:={"a":Vector2(low,line) if across else Vector2(line,low),
		"b":Vector2(high+1,line) if across else Vector2(line,high+1),"issue":"","rows":[]}
	if state.home.tenure!="own":result.issue="Rental walls are fixed."
	elif high<low or line<0 or line>(limit.size.y if across else limit.size.x):result.issue="Choose a grid edge."
	elif outer and kind=="door" and level:result.issue="Exterior doors must be on the ground floor."
	elif outer and kind not in ["solid","window","door"]:result.issue="Replace the opening with a wall to close it."
	elif not outer and kind=="window":result.issue="Choose an exterior wall for a window."
	elif not level and across and line==limit.size.y and low<=entry.x and high>=entry.x:result.issue="Keep the front door clear."
	if result.issue:return result
	result.exterior_door=outer and kind=="door"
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
		if carpet(obj):continue
		var r:=footprint(obj).grow(.33)
		boxes.append([r.position.x,r.position.y,r.end.x,r.end.y])
	return {"width":limit.size.x,"height":limit.size.y,"speed":4.8,"cells":tiles,"boxes":boxes}

static func center_index(point:Vector2i,stride:int) -> int:
	return point.x*2+1+(point.y*2+1)*stride

func flood(blocked:PackedByteArray,stride:int) -> PackedByteArray:
	var result:=blocked.duplicate()
	var start:=center_index(entry,stride)
	var todo:=PackedInt32Array()
	todo.resize(result.size())
	todo[0]=start
	result[start]=2
	var n:=1
	var i:=0
	var directions:=[-1,1,-stride,stride]
	while i<n:
		var pos:=todo[i]
		i+=1
		for direction:int in directions:
			var next:=pos+direction
			if result[next]:continue
			result[next]=2
			todo[n]=next
			n+=1
	return result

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
	var stride:=2*limit.size.x+1
	var height:=2*limit.size.y
	var blocked:=PackedByteArray()
	blocked.resize(stride*(height+1))
	for x in stride:
		blocked[x]=1
		blocked[height*stride+x]=1
	for y in height:
		blocked[y*stride]=1
		blocked[(y+1)*stride-1]=1
	for wall in plan.walls:
		if wall.openingType=="door":continue
		var i:=2*((int(wall.y)+int(wall.edge=="south"))*stride+int(wall.x)+int(wall.edge=="east"))
		var step:=stride if wall.edge in ["east","west"] else 1
		for j in 3:blocked[i+step*j]=1
	if not preview:
		var empty:=flood(blocked,stride)
		for tile in plan.cells:
			if empty[center_index(Vector2i(tile.x,tile.y),stride)]!=2:return "Add a door to each enclosed room."
	var obstacles:Array[Rect2]=[]
	if steps.has_area():obstacles.append(Rect2(steps))
	for obj in plan.objects+[preview]:
		if not obj or carpet(obj) or (preview and obj.id==preview.id and not is_same(obj,preview)):continue
		obstacles.append(footprint(obj))
	for rect in obstacles:
		for x in range(int(rect.position.x*2),int(rect.end.x*2)+1):
			for y in range(int(rect.position.y*2),int(rect.end.y*2)+1):blocked[x+y*stride]=1
	var open:=flood(blocked,stride)
	for x in range(steps.position.x,steps.end.x):
		if open[center_index(Vector2i(x,steps.end.y),stride)]!=2:return "Leave a path to the stairs."
	for wall in plan.walls:
		if wall.openingType!="door":continue
		var a:=Vector2i(wall.x,wall.y)
		var b:Vector2i=a+SIDES[EDGES.find(wall.edge)]
		if open[center_index(a,stride)]!=2 or (limit.has_point(b) and open[center_index(b,stride)]!=2):return "Leave a path to every doorway."
	return ""
