extends RefCounted
## Unsaved changes stay in this floor plan. Existing item IDs follow the
## piece between storage and the room. Only the server can issue owned IDs.
const UI=preload("res://scripts/atlas_ui.gd")
const Brush=preload("res://scripts/construction_brush.gd")
const SIDES:Array=Brush.SIDES
const EDGES:Array=Brush.EDGES
var state:Dictionary
var yard:Dictionary={}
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
var sales:={}
var sale_cents:=0
var checked_stair:=Vector2i(-1,-1)
var stair_warning:=""
var costs:=0
var build_cost:=0
var rates:Dictionary={}
var old_floors:Array=[]
var old_walls:Array[Dictionary]=[]
var blank_floor:Dictionary={}
var quotes:Array=[]
var paths:Array=[]
var preview_key:=[]
var preview_cents:=0
var room_brush:={}
var purchases:=0
var serial:=0
var last_check:=[]
var last_issue:=""
var changes:=preload("res://scripts/construction_history.gd").new()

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
	var entrance:String=cell_at(storey,start.x,start.y).surfaceId
	var nearest:={}
	var distances:={}
	var farthest:Dictionary={}
	var longest:=-1
	for wall in storey.walls:
		if wall.openingType!="solid":continue
		var tile:=Vector2i(wall.x,wall.y)
		if cutout.has_point(tile):continue
		var finish:String=cell_at(storey,tile.x,tile.y).surfaceId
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

func sync_stairs() -> void:
	if floors.size()<2:
		set_stairwell(Rect2i())
		return
	var stair:Dictionary=floors[0].stairs
	set_stairwell(Rect2i(stair.x,stair.y,stair.width,stair.height))

func set_stairwell(area:Rect2i) -> void:
	stairwell=area
	steps=Rect2i(area.position,area.size-Vector2i.DOWN) if area.has_area() else Rect2i()
	landing=Vector2i(steps.position.x,steps.end.y)

func stair_issue(at:Vector2i) -> String:
	if state.home.tenure!="own" or not stairwell.has_area():return "Only homeowners can move the stairs."
	var area:=Rect2i(at,stairwell.size)
	if not limit.encloses(area):return "Keep the stairs and landing inside the house."
	if checked_stair!=at:
		checked_stair=at
		stair_warning=check_stairs(area)
	return stair_warning

func check_stairs(area:Rect2i) -> String:
	var cutout:=Rect2i(area.position,area.size-Vector2i.DOWN)
	if not plan.get("sparse",false) and area.has_point(Vector2i(floori(limit.size.x*.5),limit.size.y-1)):return "Keep the front entrance clear."
	for index in floors.size():
		var prefix:="Floor %d   ·   "%(index+1)
		for obj in floors[index].objects:
			if footprint(obj).intersects(Rect2(area)):return prefix+"Move the furniture clear of the stairs and landing."
		for wall in floors[index].walls:
			var a:=Vector2i(wall.x,wall.y)
			var b:Vector2i=a+SIDES[EDGES.find(wall.edge)]
			if area.has_point(a) and area.has_point(b):return prefix+"A wall crosses the stairwell."
			if wall.openingType=="door" and (area.has_point(a) or area.has_point(b)):return prefix+"Keep the stairs clear of doors."
		for plate in floors[index].switches:
			if cutout.has_point(Vector2i(plate.x,plate.y)):return prefix+"Move the light switch first."
	var prior:=stairwell
	set_stairwell(area)
	var problem:=all_access_issue()
	set_stairwell(prior)
	return problem

func apartment() -> bool:
	return state.home.has("apartmentStories")

func can_add_level() -> bool:
	return state.home.tenure=="own" and not apartment() and floors.size()<clampi(int(rates.get("maxFloors",20)),1,20)

func flight_price() -> int:
	return int(rates.get("stairsCents",25000))

func first_flight(people:Array,local_id:String) -> Rect2i:
	# Search out from the front so the default flight can be installed
	# after a partial build. The usual Move stairs tool can then position it.
	var area:=Rect2i(entry+Vector2i(1,-4),Vector2i(2,3))
	var candidates:Array[Vector2i]=[]
	if plan.get("sparse",false):
		if plan.cells:area.position=Vector2i(plan.cells.front().x,plan.cells.front().y)
		for tile in plan.cells:
			var at:=Vector2i(tile.x,tile.y)
			if limit.encloses(Rect2i(at,area.size)):candidates.append(at)
		if not candidates:candidates.append(entry+Vector2i(1,-4))
	else:
		for y in limit.size.y-2:
			for x in limit.size.x-1:candidates.append(Vector2i(x,y))
	candidates.sort_custom(func(a,b):return a.distance_squared_to(area.position)<b.distance_squared_to(area.position))
	for point in candidates:
		area.position=point
		if area.has_point(entry) or check_stairs(area):continue
		var clearance:=Rect2(area).grow(.35)
		if people.any(func(person):return person.id!=local_id and clearance.has_point(Vector2(person.x,person.y))):continue
		return area
	return Rect2i()

func add_level(people:Array=[],local_id:="") -> String:
	if not can_add_level():return "This plan cannot add another floor."
	# An isolated room will fail every candidate position. Explain the
	# real problem once before searching the entire lot.
	var issue:=all_access_issue()
	if issue:return issue
	var area:=stairwell if stairwell.has_area() else first_flight(people,local_id)
	if not area.has_area():return "Clear a two by three tile space for the stairs and landing."
	if not blank_floor:
		var cells:=[]
		for cell in ([] if plan.get("sparse",false) else plan.cells):
			cells.append({"x":cell.x,"y":cell.y,"surfaceId":"pattern-cement","roomTag":"home","walkable":true,"unfinished":true})
		blank_floor={"width":limit.size.x,"height":limit.size.y,"cells":cells,"objects":[],"walls":[],"switches":[],"buildSite":true}
		if plan.get("sparse",false):blank_floor.sparse=true
	remember()
	floors=floors.duplicate()
	if floors.size()==1:
		floors[0]=plan.merged({"stairs":{"x":area.position.x,"y":area.position.y,"width":2,"height":3}})
	floors.append(blank_floor)
	select_level(floors.size()-1)
	account()
	return ""

func move_stairs(at:Vector2i) -> bool:
	if at==stairwell.position or stair_issue(at):return false
	remember()
	floors=floors.duplicate()
	floors[0]=floors[0].merged({"stairs":floors[0].stairs.merged({"x":at.x,"y":at.y},true)},true)
	account()
	return true

func setup(data:Dictionary) -> void:
	state=data
	yard=data.get("outside",{}).get("exterior",{})
	rates=data.get("construction",{})
	old_floors=split(data.home.layout)
	old_walls.clear()
	for storey in old_floors:old_walls.append(index_walls(storey.walls))
	# Every stroke replaces a floor and its changed rows. Share the saved
	# arrays so an untouched tower doesn't need a second copy of every tile.
	floors=old_floors.duplicate()
	blank_floor={}
	quotes.clear()
	paths.clear()
	select_level(level)
	limit=Rect2i(0,0,plan.width,plan.height)
	sales={}
	catalog.clear()
	owned.clear()
	changes.clear()
	for item in data.furniture:catalog[item.id]=item
	for item in data.inventory+pieces(floors):owned[item.id]=item.definitionId
	account()

func account() -> void:
	sync_stairs()
	checked_stair=Vector2i(-1,-1)
	last_check.clear()
	preview_key.clear()
	room_brush={}
	stored=owned.duplicate()
	sale_cents=0
	for id in sales:
		stored.erase(id)
		sale_cents+=int(sales[id])
	build_cost=flight_price()*maxi(0,floors.size()-old_floors.size())
	if rates:
		quotes.resize(floors.size())
		for index in floors.size():
			var storey:Dictionary=floors[index]
			var baseline:Dictionary=old_floors[index] if index<old_floors.size() else blank_floor
			if is_same(storey,baseline):continue
			if not quotes[index] or not is_same(quotes[index].cells,storey.cells) or not is_same(quotes[index].walls,storey.walls):
				var subtotal:=wall_price(index,storey.walls)
				if not is_same(storey.cells,baseline.cells):
					for tile in storey.cells:subtotal+=tile_price(index,tile)
				quotes[index]={"cells":storey.cells,"walls":storey.walls,"cost":subtotal}
			build_cost+=quotes[index].cost
	costs=build_cost-sale_cents
	purchases=0
	var items:=pieces(floors)
	placed=items.size()
	for obj in items:
		if owned.has(obj.id):stored.erase(obj.id)
		else:
			purchases+=1
			costs+=int(catalog[obj.definitionId].priceCents)

static func wall_key(w:Dictionary) -> int:
	return 4*(int(w.x)+2048*int(w.y))+EDGES.find(w.edge)

static func index_walls(rows:Array) -> Dictionary:
	var result:={}
	for w in rows:result[wall_key(w)]=w
	return result

func tile_price(index:int,tile:Dictionary) -> int:
	if tile.get("unfinished",false):return 0
	if index>=old_floors.size():return 0 if tile.get("unfinished",false) else int(rates.floors[tile.surfaceId])
	var old:Dictionary=cell_at(old_floors[index],int(tile.x),int(tile.y))
	if old.surfaceId==tile.surfaceId and old.get("unfinished")==tile.get("unfinished"):return 0
	return int(rates.floors[tile.surfaceId])+(int(rates.framingCents) if old.get("unfinished",false) else 0)

func wall_price(index:int,rows:Array) -> int:
	var total:=0
	for w in rows:
		var old:Dictionary=old_walls[index].get(wall_key(w),{}) if index<old_walls.size() else {}
		if old and old.wallStyleId==w.wallStyleId and old.openingType==w.openingType:continue
		total+=int(rates.walls[w.wallStyleId])+int(rates.openings[w.openingType])
	return total

# Quote the final draft, including credit for replacing an unsaved stroke.
# A demolition can cancel pending work, never refund an already saved wall.
func preview_bill(tool:String,finish:String,stroke:Dictionary) -> int:
	if not rates or not stroke or tool=="switch" or state.home.tenure!="own":return costs
	if tool=="garage":return int(stroke.get("quote",costs))
	var key:=[tool,finish,level,stroke.get("area"),stroke.get("a"),stroke.get("b"),stroke.get("seed")]
	if key==preview_key:return preview_cents
	preview_key=key
	preview_cents=costs
	if plan.get("sparse",false) and (stroke.get("key")=="cells" or stroke.has("area")):
		var price:=0 if finish=="bare" else int(rates.floors[finish])
		preview_cents+=price*(stroke.members.size() if stroke.has("members") else stroke.area.get_area())
		for tile in plan.cells:
			var pos:=Vector2i(tile.x,tile.y)
			if (stroke.members.has(pos.x+pos.y*limit.size.x) if stroke.has("members") else stroke.area.has_point(pos)):
				preview_cents-=tile_price(level,tile)
		if level<old_floors.size():
			for tile in old_floors[level].cells:
				var pos:=Vector2i(tile.x,tile.y)
				if tile.surfaceId==finish and (stroke.members.has(pos.x+pos.y*limit.size.x) if stroke.has("members") else stroke.area.has_point(pos)):
					preview_cents-=price
	elif stroke.get("key")=="cells":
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
	return not sales.is_empty() or yard_dirty() or floors!=old_floors

func yard_dirty() -> bool:
	return yard!=state.get("outside",{}).get("exterior",{})

# The garden tools copy only when about to change the design. Store the
# previous immutable design alongside the floor and furniture history.
func set_yard(design:Dictionary) -> void:
	if not state.has("outside") or design==yard:return
	remember()
	yard=design

static func pack_paving(storey:Dictionary) -> Dictionary:
	if not storey.get("sparse") or storey.cells.size()<1024:return storey
	var packed:=storey.duplicate()
	var runs:=[]
	var width:=int(storey.width)
	var end:=-1
	for tile in storey.cells:
		var start:=int(tile.y)*width+int(tile.x)
		if start==end and runs[-1][2]==tile.surfaceId:runs[-1][1]+=1
		else:runs.append([start,1,tile.surfaceId])
		end=start+1
	packed.erase("cells")
	packed.tileRuns=runs
	return packed

func payload(compact:=false) -> Dictionary:
	var layout:Dictionary=floors[0].duplicate()
	if old_floors[0].get("garage") and not layout.has("garage"):layout.garage=null
	if floors.size()>1:
		layout.upperFloors=floors.slice(1)
		# The server fills omitted fields from the saved floor (or a blank
		# slab). Keep every index so adding a flight is an explicit edit.
		if compact:
			for i in range(1,floors.size()):
				var floor_plan:Dictionary=floors[i]
				var base:Dictionary=old_floors[i] if i<old_floors.size() else blank_floor
				if floor_plan.cells==base.cells and floor_plan.walls==base.walls and floor_plan.switches==base.switches:
					layout.upperFloors[i-1]={} if floor_plan.objects==base.objects else {"objects":floor_plan.objects}
				else:layout.upperFloors[i-1]=pack_paving(floor_plan)
	if compact:layout=pack_paving(layout)
	var data:={"action":"save","regionId":state.regionId,"area":state.get("area","suburb"),"version":state.version,
		"expectedCents":-costs,"layout":layout}
	if sales:
		data.saleIds=sales.keys()
		data.expectedSaleCents=sale_cents
	if yard_dirty():data.outside={"version":state.outside.version,"exterior":yard}
	return data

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
	var pending_yard:=yard if yard_dirty() else {}
	if pending_yard:
		if latest.home.siteId!=state.home.siteId:return false
		var remote_yard:Dictionary=latest.get("outside",{}).get("exterior",{})
		if remote_yard!=state.outside.exterior and remote_yard!=pending_yard:return false
		# With only outdoor edits there is no need to merge pieces. Keep
		# the full server plan, including moves between floors.
		if not sales and floors==old_floors:
			setup(latest)
			set_yard(pending_yard)
			return true
	var prior:=old_floors
	var remote:=split(latest.home.layout)
	if remote.size()!=prior.size() or floors.size()!=prior.size():return false
	if remote[0].get("stairs")!=prior[0].get("stairs"):return false
	if sales and latest.inventory!=state.inventory:return false
	var pending_sales:=sales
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
	if merged!=floors or pending_sales or (pending_yard and pending_yard!=yard):
		remember()
		floors=merged
		sales=pending_sales
		if pending_yard:yard=pending_yard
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

func snapshot() -> Dictionary:
	return {"floors":floors,"level":level,"sales":sales,"yard":yard}

func remember() -> void:
	changes.remember(snapshot())

func commit(key:String,rows:Array,transferred_id:="",sold_id:="") -> void:
	if key!="objects" and state.home.tenure!="own":return
	if plan[key]==rows:return
	# A stroke replaces one array. Immutable tile and segment records let
	# even a large repaint share the untouched arrays with its undo history.
	remember()
	if sold_id:
		sales=sales.duplicate()
		sales[sold_id]=sale_value(sold_id)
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
	if not (changes.can_redo() if forward else changes.can_undo()):return
	var previous:=changes.redo(snapshot()) if forward else changes.undo(snapshot())
	floors=previous.floors
	sales=previous.sales
	yard=previous.yard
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

func sale_value(id:String) -> int:
	if id.begins_with("deed-") or state.home.tenure not in ["own","rent"] or not owned.has(id) or sales.has(id):return 0
	var def:Dictionary=catalog[owned[id]]
	return 0 if def.get("rewardOnly",false) else floori(float(def.priceCents)*.5)

func sell(id:String) -> bool:
	if not sale_value(id):return false
	var rows:Array=plan.objects.filter(func(obj):return obj.id!=id)
	if rows.size()==plan.objects.size():return false
	commit("objects",rows,"",id)
	return true

func move(obj:Dictionary,remove:=false) -> void:
	if sales.has(obj.id):return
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

func collection_size() -> int:
	# The draft already includes pending purchases and excludes pending sales.
	return placed+stored.size()

func purchase_issue(id:String,from_storage:bool) -> String:
	if not from_storage and catalog[id].get("auctionOnly",false):return "World auction exclusive. Win a piece and place it from Storage."
	if not from_storage and catalog[id].get("rewardOnly",false):return "Earn a Legendary piece every 3 qualifying work hours. Place it from Storage."
	if not from_storage and collection_size()>=state.storageLimit:return "Furniture limit reached. Sell a piece or cancel a purchase first."
	if placed>=state.home.objectLimit:return "Home limit reached. Store a piece first."
	if not from_storage:
		var gap:=costs+int(catalog[id].priceCents)-int(state.cashCents)
		if gap>0:return "You need %s more."%UI.money(gap)
	return ""

func placement_issue(obj:Dictionary,eye:=Vector2.INF) -> String:
	if sales.has(obj.id):return "Undo the pending sale before placing this piece."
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
	if plan.get("garage") and garage_lane(plan.garage).intersects(bounds):return "Keep the garage and driveway clear."
	if plan.get("buildSite",false) and not plan.get("sparse",false) and not level and bounds.intersects(Rect2(Vector2(entry),Vector2.ONE)):return "Keep the entrance clear."
	var moving:=false
	for other in plan.objects:
		if other.id==obj.id:moving=true
		elif carpet(obj)==carpet(other) and footprint(other).intersects(bounds):return "That space is occupied."
	for y in range(floori(bounds.position.y),ceili(bounds.end.y)):
		for x in range(floori(bounds.position.x),ceili(bounds.end.x)):
			if cell_at(plan,x,y).get("unfinished",false):return "Finish the floor in Build before furnishing."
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
	if finish=="bare":return tile.merged({"surfaceId":"pattern-cement","unfinished":true},true)
	var painted:=tile.merged({"surfaceId":finish},true)
	painted.erase("unfinished")
	return painted

# Sparse floors are immutable sorted rows, shared by quote, preview, undo
# and the live room. Unbuilt soil never consumes a per-tile dictionary.
static func cell_at(storey:Dictionary,x:int,y:int) -> Dictionary:
	var cells:Array=storey.cells
	var width:=int(storey.width)
	var index:=y*width+x
	if not storey.get("sparse",false):return cells[index]
	var low:=0
	var high:=cells.size()
	while low<high:
		var mid:=(low+high)>>1
		var tile:Dictionary=cells[mid]
		var key:=int(tile.y)*width+int(tile.x)
		if key==index:return tile
		if key<index:low=mid+1
		else:high=mid
	return {"x":x,"y":y,"surfaceId":"pattern-cement","unfinished":true}

func paint_sparse(area:Rect2i,finish:String,members:Dictionary={},only_bare:=false) -> Array:
	var cells:={}
	var width:=limit.size.x
	for tile in plan.cells:
		cells[int(tile.x)+int(tile.y)*width]=tile
	if members:
		for i:int in members:
			if finish=="bare":cells.erase(i)
			else:cells[i]={"x":i%width,"y":floori(float(i)/width),"surfaceId":finish}
	else:
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var i:int=y*width+x
				if finish=="bare":cells.erase(i)
				elif not only_bare or not cells.has(i):cells[i]={"x":x,"y":y,"surfaceId":finish}
	cells.sort()
	return cells.values()

func repaint(area:Rect2i,finish:String) -> void:
	if state.home.tenure!="own":return
	if plan.get("sparse",false):
		commit("cells",paint_sparse(area.intersection(limit),finish))
		return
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
	var selection:=Brush.room(start,plan.walls,limit,false,finish if key=="walls" else "")
	if selection.issue:return selection
	var members:Dictionary=selection.members
	var boundary:Dictionary=selection.boundary
	var rows:Array=plan[key].duplicate()
	if key=="cells" and plan.get("sparse",false):
		rows=paint_sparse(Rect2i(),finish,members)
	elif key=="cells":
		for i in members:rows[i]=finished(rows[i],finish)
	else:
		for i in boundary:rows[i]=boundary[i]
	room_brush={"seed":start_index,"members":members,"boundary":boundary,"key":key,
		"finish":finish,"rows":rows,"issue":""}
	return room_brush

func nearest_panel(point:Vector2,reach:float) -> Dictionary:
	return Brush.nearest_panel(plan.walls,point,reach)

func switch_stroke(point:Vector2,existing:Array) -> Dictionary:
	var result:={"a":point,"b":point,"wall":{},"rows":existing,"issue":"","removing":false}
	if state.home.tenure!="own":
		result.issue="Only owners can change light switches."
		return result
	result.merge(nearest_panel(point,.53),true)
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
	if kind=="door":start=Brush.opening_anchor(plan.walls,start)
	var section:=Brush.wall(start,end,kind,limit.size)
	var across:bool=section.across
	var outer:bool=section.outer
	var edge:String=section.edge
	var tile:int=section.tile
	var line:int=section.line
	var low:int=section.low
	var high:int=section.high
	var result:={"a":section.a,"b":section.b,"issue":"","rows":[]}
	if state.home.tenure!="own":result.issue="Rental walls are fixed."
	elif high<low or line<0 or line>(limit.size.y if across else limit.size.x):result.issue="Choose a grid edge."
	elif outer and kind=="door" and level:result.issue="Exterior doors must be on the ground floor."
	elif outer and kind=="door" and apartment():result.issue="Use the apartment door on the landing."
	elif outer and not plan.get("buildSite",false) and kind not in ["solid","window","door"]:result.issue="Replace the opening with a wall to close it."
	elif not outer and kind=="window" and not plan.get("buildSite",false):result.issue="Choose an exterior wall for a window."
	elif not plan.get("sparse",false) and not level and across and line==limit.size.y and low<=entry.x and high>=entry.x:
		if not plan.get("buildSite",false) or kind=="window":result.issue="Keep the front door clear."
	if result.issue:return result
	result.exterior_door=outer and kind=="door"
	if kind=="erase":result.removed=[]
	for wall in plan.walls:
		var pos:=int(wall.x if across else wall.y)
		if wall.edge==edge and (wall.y if across else wall.x)==tile and pos>=low and pos<=high:
			if kind=="erase":result.removed.append(wall)
			continue
		result.rows.append(wall)
	if kind=="erase":return result
	for pos in range(low,high+1):
		var wall:={"x":pos if across else tile,"y":tile if across else pos,
			"edge":edge,"openingType":kind,"wallStyleId":finish}
		if not plan.get("sparse",false) and not level and across and line==limit.size.y and pos==entry.x:
			wall.openingType="door"
			result.exterior_door=true
		if stairwell.has_area():
			var a:=Vector2i(wall.x,wall.y)
			var b:Vector2i=a+SIDES[EDGES.find(edge)]
			if (stairwell.has_point(a) and stairwell.has_point(b)) or (kind=="door" and (stairwell.has_point(a) or stairwell.has_point(b))):
				result.issue="Keep the stairwell clear."
				return result
		for obj in plan.objects:
			result.issue=crossing(footprint(obj),wall)
			if result.issue:return result
		if plan.get("garage") and crosses_drive(plan.garage,wall):
			result.issue="Leave the driveway clear or move the garage door."
			return result
		result.rows.append(wall)
	return result

func garage_lane(g:Dictionary) -> Rect2:
	var depth:=int(g.get("depth",14))
	var apron:=mini(limit.size.y,int(g.y)+int(depth)) if plan.get("sparse",false) else limit.size.y
	return Rect2(g.x,g.y-depth,g.get("width",8),apron-g.y+depth)

func crosses_drive(g:Dictionary,w:Dictionary) -> bool:
	var horizontal:bool=w.edge in ["south","north"]
	var x:int=int(w.x)+int(w.edge=="east")
	var y:int=int(w.y)+int(w.edge=="south")
	var lane:=garage_lane(g)
	if y>=lane.end.y and lane.end.y<limit.size.y:return false
	if horizontal:return x>=lane.position.x and x<lane.end.x and y>lane.position.y
	return x>lane.position.x and x<lane.end.x and y>=lane.position.y

func garage_stroke(point:Vector2) -> Dictionary:
	var shape:String=state.home.parcel.shape if state.home.get("parcel") else state.get("outside",{}).get("parcelShape","single")
	var fit:=minf(1.,minf((56. if shape in ["wide","block"] else 28.)/limit.size.x,(54. if shape in ["deep","corner","block"] else 26.)/limit.size.y))
	if state.home.get("cityLot"):fit=1.
	var span:=ceili(8./fit-.00001)
	var depth:=ceili(14./fit-.00001)
	var x:=roundi(point.x-span*.5)
	var y:=roundi(point.y)
	var g:={"x":x,"y":y}
	if span!=8 or depth!=14:
		g.width=span
		g.depth=depth
	var bay:=Rect2i(x,y-depth,span,depth)
	var result:={"area":bay,"garage":g,"issue":"","quote":costs}
	if level or state.home.tenure!="own" or not plan.get("buildSite",false) or not limit.encloses(bay):
		result.issue="Place the door with %d × %d tiles behind it inside the lot."%[span,depth]
		return result
	var lane:=garage_lane(g)
	if lane.intersects(Rect2(stairwell)) and stairwell.has_area():
		result.issue="The stairs block this bay."
		return result
	for obj in plan.objects:
		if lane.intersects(footprint(obj)):
			result.issue="Move furniture out of the bay and driveway."
			return result
	var walls:=[]
	for w in plan.walls:
		if w.edge=="south" and w.y+1==y and w.x>=x and w.x<x+span:continue
		if crosses_drive(g,w):
			result.issue="A wall crosses the bay or driveway."
			return result
		walls.append(w)
	var sparse:bool=plan.get("sparse",false)
	var cells:Array=paint_sparse(Rect2i(x,y-depth,span,depth),"pattern-cement",{},true) if sparse else plan.cells.duplicate()
	for j in range(y-depth,y):
		for i in range(x,x+span):
			var index:int=j*limit.size.x+i
			var tile:=cell_at(plan,i,j)
			if tile.get("unfinished",false):
				var poured:=finished(tile,"pattern-cement")
				if not sparse:cells[index]=poured
				if rates:result.quote+=tile_price(0,poured)-tile_price(0,tile)
	if rates:result.quote+=wall_price(0,walls)-wall_price(0,plan.walls)
	result.cells=cells
	result.walls=walls
	return result

func set_garage(change:Dictionary) -> void:
	if level or state.home.tenure!="own" or not plan.get("buildSite",false):return
	if change and (change.get("issue","") or not change.has("walls")):return
	remember()
	floors=floors.duplicate()
	var next:=plan.duplicate()
	if not change:next.erase("garage")
	else:
		next.garage=change.garage
		next.cells=change.cells
		next.walls=change.walls
		var hosts:=index_walls(next.walls)
		next.switches=plan.switches.filter(func(item):return hosts.has(wall_key(item)))
	floors[0]=next
	account()

const DoorProfile=preload("res://scripts/home_door.gd")
const Movement=preload("res://scripts/movement.gd")

# Quarter-metre coordinates are independent of wall facing. A draft used
# before the room loads must cut exactly the same jambs as a furnished room.
func wall_sections(rendered_cuts:Variant=null) -> Dictionary:
	var spans:={}
	for wall in plan.walls:
		var normal:Vector2i=SIDES[EDGES.find(wall.edge)]
		var at:=Vector2i(wall.x*2+1,wall.y*2+1)+normal
		spans[at]={"open":wall.openingType=="door","wall":wall}
	var cuts:Dictionary=DoorProfile.for_spans(spans,limit.size,1.) if rendered_cuts==null else rendered_cuts
	var panels:={}
	var sections:Array[Rect2]=[]
	for at:Vector2i in spans:
		var step:=Vector2i(2,0) if at.x%2 else Vector2i(0,2)
		var door:bool=spans[at].open
		if door and (at.x==0 or at.y==0 or at.x==limit.size.x*2 or at.y==limit.size.y*2):continue
		var end:=at
		if door:
			if spans.get(at-step,{}).get("open",false):continue
			while spans.get(end+step,{}).get("open",false):end+=step
		var before:=DoorProfile.edge_offset(cuts,at,-step)
		var after:=DoorProfile.edge_offset(cuts,end,step)
		var axis:=Vector2(step)*.5
		var a:=Vector2(at)*.25-axis*(.25+before)
		var b:=Vector2(end)*.25+axis*(.25+after)
		if door:
			# Each post takes 14.2% of the shared model's total width.
			var jamb:=(b-a)*.142
			sections.append(Rect2(a,jamb))
			sections.append(Rect2(b-jamb,jamb))
		elif not is_zero_approx(before) or not is_zero_approx(after):
			panels[wall_key(spans[at].wall)]=true
			sections.append(Rect2(a,b-a))
	return {"panels":panels,"segments":sections}

func collision(shape:Dictionary={}) -> Dictionary:
	if shape.is_empty():shape=wall_sections()
	var tiles:=PackedInt32Array()
	tiles.resize(limit.get_area())
	for wall in plan.walls:
		if wall.openingType=="door" or shape.panels.has(wall_key(wall)):continue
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
	for span:Rect2 in shape.segments:
		var r:float=Movement.WALL_RADIUS
		boxes.append([span.position.x*2.-r,span.position.y*2.-r,span.end.x*2.+r,span.end.y*2.+r])
	return {"width":limit.size.x,"height":limit.size.y,"speed":4.8,"cells":tiles,"boxes":boxes}

static func center_index(point:Vector2i,stride:int) -> int:
	return point.x*2+1+(point.y*2+1)*stride

func flood(blocked:PackedByteArray,stride:int,start_cell:Vector2i,exterior:Array[int]) -> PackedByteArray:
	var result:=blocked.duplicate()
	var start:=center_index(start_cell,stride)
	var todo:=PackedInt32Array()
	todo.resize(result.size())
	var n:=0
	for source_cell:int in ([start] if level or not plan.get("sparse",false) else exterior):
		if result[source_cell]:continue
		todo[n]=source_cell
		n+=1
		result[source_cell]=2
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
	paths.resize(floors.size())
	for index in floors.size():
		# Changing furniture on one floor must not re-flood all the others.
		if not paths[index] or not is_same(paths[index].plan,floors[index]) or paths[index].area!=stairwell:
			level=index
			paths[index]={"plan":plan,"area":stairwell,"issue":access_issue()}
		var message:String=paths[index].issue
		if message:
			level=active
			return ("Floor %d   ·   "%(index+1) if floors.size()>1 else "")+message
	level=active
	return ""

func access_issue(preview:Dictionary={}) -> String:
	if plan.get("garage"):
		var lane:=garage_lane(plan.garage)
		if stairwell.has_area() and lane.intersects(Rect2(stairwell)):return "Move the stairs clear of the driveway."
		for y in range(int(lane.position.y),int(plan.garage.y)):
			for x in range(int(lane.position.x),int(lane.end.x)):
				if cell_at(plan,x,y).get("unfinished",false):return "Finish the garage floor or remove the door."
	for obj in plan.objects:
		var bounds:=footprint(obj)
		for y in range(floori(bounds.position.y),ceili(bounds.end.y)):
			for x in range(floori(bounds.position.x),ceili(bounds.end.x)):
				if cell_at(plan,x,y).get("unfinished",false):return "Move furniture off bare ground."
	if not preview and not plan.walls and not plan.objects and limit.size.x>steps.size.x and limit.size.y>steps.size.y:return ""
	var obstacles:Array[Rect2]=[]
	for obj in plan.objects+[preview]:
		if not obj or carpet(obj) or (preview and obj.id==preview.id and not is_same(obj,preview)):continue
		obstacles.append(footprint(obj))
	var grid:=preload("res://scripts/home_envelope.gd").Grid.new(limit.size,plan.walls,obstacles+[Rect2(stairwell),Rect2(Vector2(entry),Vector2.ONE)])
	var size:=grid.span()
	var origin:=grid.point(entry)
	var shaft:=Rect2i(grid.point(steps.position),steps.size)
	var stride:=2*size.x+1
	var height:=2*size.y
	var blocked:=PackedByteArray()
	blocked.resize(stride*(height+1))
	for item in plan.walls:
		if item.openingType=="door":continue
		var wall:=grid.wall(item)
		var i:=2*((int(wall.y)+int(wall.edge=="south"))*stride+int(wall.x)+int(wall.edge=="east"))
		var step:=stride if wall.edge in ["east","west"] else 1
		for j in 3:blocked[i+step*j]=1
	var exterior:Array[int]=[]
	for x in stride:
		if x%2 and not blocked[x]:exterior.append(x+stride)
		if x%2 and not blocked[height*stride+x]:exterior.append((height-1)*stride+x)
		blocked[x]=1
		blocked[height*stride+x]=1
	for y in height:
		if y%2 and not blocked[y*stride]:exterior.append(y*stride+1)
		if y%2 and not blocked[(y+1)*stride-1]:exterior.append((y+1)*stride-2)
		blocked[y*stride]=1
		blocked[(y+1)*stride-1]=1
	var required:Array[Vector2i]=[]
	if not preview:
		if level:
			for tile in plan.cells:
				if not tile.get("unfinished",false):required.append(grid.point(Vector2i(tile.x,tile.y)))
		else:
			for y in size.y:
				for x in size.x:required.append(Vector2i(x,y))
		var empty:=flood(blocked,stride,origin,exterior)
		for at in required:
			if empty[center_index(at,stride)]!=2:return "Add a door to each enclosed room."
	if shaft.has_area():
		for x in range(shaft.position.x*2,shaft.end.x*2+1):
			for y in range(shaft.position.y*2,shaft.end.y*2+1):blocked[x+y*stride]=1
		if not preview:
			var standing:=flood(blocked,stride,origin,exterior)
			for at in required:
				if not shaft.has_point(at) and standing[center_index(at,stride)]!=2:return "Keep a path around the stairs."
	for rect in obstacles:
		var tile:=Vector2i(rect.position.floor())
		rect.position+=Vector2(grid.point(tile)-tile)
		for x in range(int(rect.position.x*2),int(rect.end.x*2)+1):
			for y in range(int(rect.position.y*2),int(rect.end.y*2)+1):blocked[x+y*stride]=1
	var open:=flood(blocked,stride,origin,exterior)
	for x in range(shaft.position.x,shaft.end.x):
		if open[center_index(Vector2i(x,shaft.end.y),stride)]!=2:return "Leave a path to the stairs."
	for wall in plan.walls:
		if wall.openingType!="door":continue
		var a:=Vector2i(wall.x,wall.y)
		var b:Vector2i=a+SIDES[EDGES.find(wall.edge)]
		if open[center_index(grid.point(a),stride)]!=2 or (limit.has_point(b) and open[center_index(grid.point(b),stride)]!=2):return "Leave a path to every doorway."
	return ""
