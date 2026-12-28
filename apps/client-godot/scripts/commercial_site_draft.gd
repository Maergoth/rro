extends RefCounted
## One sparse plan per deed, indexed on the same half-metre grid as homes.
## Copy only the touched floor and collection so a stroke can be undone as
## a unit, including new stair landings, parking fittings and ground work.
const Brush=preload("res://scripts/construction_brush.gd")
const Fit=preload("res://scripts/builder_fit.gd")
const FLIGHT:=Vector2i(3,8)
const STAIR_COST:=100000
const SLOTS:=["space","front","side"]
const OPENINGS:=["door","arch","service-door"]
const MAX_LEVELS:=4
var original:Dictionary
var size:Vector2i
var lot:Dictionary
var catalog:Dictionary
var materials:Dictionary
var supplies:Dictionary={}
var bay_prices:Dictionary={}
var surfaces:Dictionary={}
var serial:=0

static func edge(row:Dictionary) -> Vector3i:
	return Vector3i(int(row.x)+int(row.edge=="east"),int(row.y)+int(row.edge=="south"),int(row.edge in ["east","west"]))

static func bay_bounds(bay:Dictionary) -> Rect2i:
	return Rect2i(Vector2i(bay.x,bay.y),Vector2i(17,8) if int(bay.rotation)%180 else Vector2i(8,17))

static func flight(s:Dictionary) -> Rect2i:
	return Rect2i(Vector2i(s.x,s.y),FLIGHT)

static func footprint(obj:Dictionary) -> Rect2i:
	var span:=Vector2i(obj.width,obj.height)
	if int(obj.rotation)%180:span=Vector2i(span.y,span.x)
	return Rect2i(Vector2i(obj.x,obj.y),span)

func setup(data:Dictionary,items:Dictionary,finishes:Dictionary,goods:Dictionary) -> void:
	lot=data.lot
	size=Vector2i(lot.width,lot.height)
	catalog=items
	materials=finishes
	surfaces=data.get("floorTypes",{})
	for item in goods.values():
		if not item.has("ground"):continue
		for v in item.variants:supplies[v.key]={"span":item.ground,"price":v.priceCents}
	for opt in data.get("parkingOptions",[]):bay_prices[opt.sku]=opt
	var site:Dictionary=data.get("site",{})
	original={"floors":[_index(data,false)],"stairs":site.get("stairs",[]),"bays":{},"outside":{},"clear":{}}
	for storey in site.get("upper",[]):original.floors.append(_index(storey,true))
	for bay:Dictionary in data.parking:
		if not bay.space or bay.get("blocked",false):continue
		var index:=int(bay.index)
		var stored:=bay.duplicate()
		stored.index=index
		if not bay.has("y"):stored.merge({"x":index*8,"y":size.y-17,"rotation":0},true)
		stored.merge({"vehicle":"","blocked":false,"front":"","side":""})
		original.bays[index]=stored
	for obj in data.outside:original.outside[obj.id]=obj

func _index(data:Dictionary,upper:bool) -> Dictionary:
	var storey:={"cells":{},"walls":{},"objects":{}}
	for tile:Dictionary in data.cells:storey.cells[Vector2i(tile.x,tile.y)]=tile
	for wall:Dictionary in data.walls:storey.walls[edge(wall)]=wall
	if upper:
		for item:Dictionary in data.objects:
			storey.objects[item.id]=catalog[item.definitionId].merged({"rank":1,"state":"operational","wear":0},true).merged(item,true)
	return storey

func project(plan:Dictionary,state:Dictionary,level:int) -> void:
	plan.width=size.x
	plan.height=size.y
	plan.level=level
	plan.editLevel=level
	plan.lot=lot.duplicate()
	plan.lot.obstacles=lot.obstacles.filter(func(o):return not state.clear.has(o.id))
	plan.parking=state.bays.values() if level==0 else []
	plan.outside=state.outside.values() if level==0 else []
	plan.objectLimit=mini(300,maxi(24,floori(float(size.x*size.y)/6.)))
	plan.connections=[]
	plan.blockedYard=[]
	if not level:
		for r in _ground_blocks(state,false):
			plan.blockedYard.append(Rect2i(Vector2i(r.position.floor()),Vector2i(r.end.ceil()-r.position.floor())))
	plan.site={"upper":[],"stairs":state.stairs}
	plan.cells=state.floors[level].cells.values()
	plan.walls=state.floors[level].walls.values()
	for i in range(1,state.floors.size()):
		var storey:Dictionary=state.floors[i]
		plan.site.upper.append({"cells":storey.cells.values(),"walls":storey.walls.values(),"objects":storey.objects.values()})
	if level:
		plan.objects=state.floors[level].objects.values()
		plan.belowCells=state.floors[level-1].cells.values()
		plan.lot.obstacles=[]
		plan.entrance={}
		for key in ["restroom","janitorDock","walkIn","iceMachine","dumpster","tableSlides","rooms","switches","kitchen","area","openingChecklist","equipmentShop","activeDishMachineId"]:
			plan.erase(key)
		for s in state.stairs:
			if int(s.level)+1==level:
				plan.entrance={"x":s.x+1.5,"y":s.y+.5,"edge":"north"}
				break
	else:
		if not plan.cells.any(func(c):return c.get("roomTag")=="restroom"):
			plan.erase("restroom")
			plan.erase("janitorDock")
		plan.entrance=_entrance(state)
	plan.site.entrance=plan.entrance
	plan.erase("area")

# Keep the studio sign on the same street-accessible door as the server.
# Courtyards enclosed by walls and parked cars cannot be public approaches.
func _entrance(state:Dictionary) -> Dictionary:
	var ground:Dictionary=state.floors[0]
	if not ground.cells:return {}
	var limits:=Rect2i(Vector2i.ZERO,size)
	var blocked:={}
	for r in _ground_blocks(state,false):
		for y in range(floori(r.position.y),ceili(r.end.y)):
			for x in range(floori(r.position.x),ceili(r.end.x)):blocked[Vector2i(x,y)]=true
	for s in state.stairs:
		if s.level:continue
		for y in 8:
			for x in 3:blocked[Vector2i(s.x+x,s.y+y)]=true
	var yard:={}
	var queue:Array[Vector2i]=[]
	var barriers:={}
	for w in ground.walls.values():
		var key:Vector2i=Vector2i(w.x,w.y)*2+Brush.SIDES[Brush.EDGES.find(w.edge)]
		barriers[key]=w.openingType
	for y in size.y:
		for x in size.x:
			if x>0 and y>0 and x<size.x-1 and y<size.y-1:continue
			var p:=Vector2i(x,y)
			if blocked.has(p) or ground.cells.get(p,{}).get("roomTag","outdoor")!="outdoor":continue
			for step in Brush.SIDES:
				if limits.has_point(p+step) or barriers.has(p*2+step):continue
				yard[p]=true
				queue.append(p)
				break
	while queue:
		var p:Vector2i=queue.pop_back()
		for step in Brush.SIDES:
			var next:Vector2i=p+step
			if not limits.has_point(next) or yard.has(next) or blocked.has(next):continue
			if ground.cells.get(next,{}).get("roomTag","outdoor")!="outdoor":continue
			if barriers.has(p*2+step) and barriers[p*2+step] not in OPENINGS:continue
			yard[next]=true
			queue.append(next)
	var score:=-INF
	var best:={}
	for p:Vector2i in ground.cells:
		if blocked.has(p) or not ground.cells[p].get("walkable",true):continue
		for side in 4:
			var step:Vector2i=Brush.SIDES[side]
			if limits.has_point(p+step) and not yard.has(p+step):continue
			var opening:String=barriers.get(p*2+step,"")
			if opening and opening not in OPENINGS:continue
			var rank:=0 if not opening else 3-OPENINGS.find(opening)
			var priority:float=((rank*10+int(side==2))*size.y+p.y)*size.x-p.x
			if priority<=score:continue
			score=priority
			best={"x":p.x+.5,"y":p.y+.5,"edge":Brush.EDGES[side]}
	return best

func total(state:Dictionary) -> int:
	var price:=0
	for i in state.floors.size():
		var storey:Dictionary=state.floors[i]
		var source:Dictionary=original.floors[i] if i<original.floors.size() else {"cells":{},"walls":{},"objects":{}}
		if not is_same(source.cells,storey.cells):
			for key in storey.cells:
				var finish:String=storey.cells[key].surfaceId
				if not source.cells.has(key):price+=int(lot.buildRate)
				if source.cells.get(key,{}).get("surfaceId")!=finish:price+=int(materials[finish].costCents)
		if not is_same(source.walls,storey.walls):
			for key in storey.walls:
				var row:Dictionary=storey.walls[key]
				var prev:Dictionary=source.walls.get(key,{})
				if row.openingType!=prev.get("openingType") or row.wallStyleId!=prev.get("wallStyleId"):price+=int(materials[row.wallStyleId].costCents)
		for id in storey.objects:
			if not source.objects.has(id):price+=int(catalog[storey.objects[id].definitionId].costCents)
	price+=maxi(0,state.stairs.size()-original.stairs.size())*STAIR_COST
	for index in state.bays:
		for socket in SLOTS:
			var sku:String=state.bays[index][socket]
			if sku and sku!=original.bays.get(index,{}).get(socket):price+=int(bay_prices[sku].priceCents)
	for id in state.outside:
		var sku:String=state.outside[id].sku
		if sku!=original.outside.get(id,{}).get("sku"):price+=int(supplies[sku].price)
	for ob in lot.obstacles:
		if state.clear.has(ob.id):price+=int(ob.costCents)
	return price

func edit(state:Dictionary,level:int,plan:Dictionary,action:String,data:Dictionary) -> String:
	match action:
		"lot":return _yard(state,plan,data)
		"parking":return _parking(state,plan,data)
		"level":
			state.floors=state.floors.duplicate()
			if data.get("remove",false):
				if not level or level!=state.floors.size()-1:return "Only the top floor can be removed."
				if state.floors[level].objects:return "Remove upstairs furniture first."
				state.floors.pop_back()
				state.stairs=state.stairs.filter(func(s):return int(s.level)<level-1)
			else:
				if state.floors.size()>=MAX_LEVELS:return "This building already has four levels."
				state.floors.append({"cells":{},"walls":{},"objects":{}})
			return ""
		"stairs":return _stairs(state,level,plan,data)
	var field:="cells" if action=="floor" else "walls" if action=="wall" else "objects"
	state.floors=state.floors.duplicate()
	var storey:Dictionary=state.floors[level].duplicate()
	state.floors[level]=storey
	storey[field]=storey[field].duplicate()
	match action:
		"floor":return _paint(state,level,plan,data)
		"wall":return _walls(state,level,plan,data)
		"place","move","sell":return _decorate(storey,plan,action,data)
	return "Unknown construction tool."

func _paint(state:Dictionary,level:int,plan:Dictionary,data:Dictionary) -> String:
	var storey:Dictionary=state.floors[level]
	var finish:String=data.get("surfaceId","")
	var erase:bool=data.get("erase",false)
	if not erase and (not materials.has(finish) or (surfaces and not surfaces.has(finish))):return "Choose a floor surface."
	var points:Array=data.get("cells",[])
	if data.has("area"):
		var a:Dictionary=data.area
		var area:=Rect2i(a.x,a.y,a.width,a.height)
		if not area.has_area() or not Rect2i(Vector2i.ZERO,size).encloses(area):return "Keep the floor on this lot."
		points=[]
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):points.append({"x":x,"y":y})
	var outdoor:bool=not erase and materials[finish].get("spaceType",surfaces.get(finish,""))=="outdoor"
	var blocks:Array[Rect2]=[]
	if not level and not erase:blocks=_ground_blocks(state,outdoor)
	var occupied:Array[Rect2i]=[]
	if erase:
		for o in plan.objects:occupied.append(footprint(o))
		for s in state.stairs:
			if level in [int(s.level),int(s.level)+1]:occupied.append(flight(s))
	for tile in points:
		var p:=Vector2i(tile.x,tile.y)
		if not Rect2i(Vector2i.ZERO,size).has_point(p):return "Keep the floor on this lot."
		if erase:
			if not storey.cells.has(p):continue
			if level+1<state.floors.size() and state.floors[level+1].cells.has(p):return "Remove the floor above first."
			for r in occupied:
				if r.has_point(p):return "Move the stairs or furniture clear first."
			storey.cells.erase(p)
			continue
		if level and not state.floors[level-1].cells.has(p):return "Build a supporting floor below first."
		for r:Rect2 in blocks:
			if r.intersects(Rect2(Vector2(p),Vector2.ONE)):return "Move the parking or patio item, or clear the obstacle."
		var row:Dictionary=storey.cells.get(p,{"x":p.x,"y":p.y,"walkable":1})
		if row.get("surfaceId")==finish:continue
		var replacement:=row.merged({"surfaceId":finish},true)
		if row.get("roomTag") not in ["restroom","janitor"]:replacement.roomTag=materials[finish].get("spaceType",surfaces.get(finish,"dining"))
		storey.cells[p]=replacement
	return ""

func _walls(state:Dictionary,level:int,plan:Dictionary,data:Dictionary) -> String:
	var layer:Dictionary=state.floors[level]
	var solids:Array[Rect2i]=[]
	for obj in plan.objects:solids.append(footprint(obj))
	if not level:
		for rect in _ground_blocks(state,false):solids.append(Rect2i(Vector2i(rect.position.floor()),Vector2i(rect.end.ceil()-rect.position.floor())))
	for s in state.stairs:
		if level in [int(s.level),int(s.level)+1]:solids.append(flight(s))
	for section:Dictionary in data.get("walls",[data]):
		var side:int=Brush.EDGES.find(section.get("edge",""))
		if side<0:return "Choose a wall edge."
		var opening:String=section.get("openingType","solid")
		var style:String=section.get("wallStyleId","")
		if opening!="erase" and (not materials.has(style) or surfaces.has(style)):return "Choose a wall style."
		var along:=Vector2i.DOWN if side%2 else Vector2i.RIGHT
		for i in int(section.get("length",1)):
			var p:=Vector2i(section.x,section.y)+along*i
			if not Rect2i(Vector2i.ZERO,size).has_point(p):return "Keep the wall on the lot."
			var q:Vector2i=p+Brush.SIDES[side]
			var row:={"x":p.x,"y":p.y,"edge":section.edge,"rotation":side*90,"openingType":opening,"wallStyleId":style}
			var key:=edge(row)
			if opening=="erase":
				layer.walls.erase(key)
				continue
			if level and not layer.cells.has(p) and not layer.cells.has(q):return "Add a floor beside the wall first."
			if not layer.cells.has(p) and layer.cells.has(q):
				row.merge({"x":q.x,"y":q.y,"edge":Brush.EDGES[(side+2)%4],"rotation":((side+2)%4)*90},true)
			if level and opening in OPENINGS and not (layer.cells.has(p) and layer.cells.has(q)):
				return "Leave a landing on both sides of an upstairs door."
			var prev:Dictionary=layer.walls.get(key,{})
			if prev.get("openingType")==opening and prev.get("wallStyleId")==style:continue
			for r in solids:
				if r.has_point(p) and r.has_point(q):return "Keep walls clear of stairs, parking and furniture."
				if opening in OPENINGS and (r.has_point(p) or r.has_point(q)):return "Keep both sides of the door clear."
			layer.walls[key]=row
	return ""

func _decorate(layer:Dictionary,plan:Dictionary,action:String,data:Dictionary) -> String:
	var id:String=data.get("id","")
	var obj:Dictionary
	if action=="place":
		var def:Dictionary=catalog.get(data.definitionId,{})
		if def.get("category")!="Decor" or data.get("rank",1)!=1:return "Use standard decorations upstairs."
		id="draft-decor-"+str(serial+1)
		obj=def.merged({"id":id,"definitionId":data.definitionId,"rank":1,"wear":0,"state":"operational"},true)
	else:
		obj=layer.objects.get(id,{})
		if not obj:return "Choose an upstairs furnishing."
		if action=="sell":
			layer.objects.erase(id)
			return ""
	obj=obj.merged({"x":data.x,"y":data.y,"rotation":data.rotation},true)
	var view:=plan.duplicate()
	view.objects=plan.objects.filter(func(o):return o.id!=id)
	var fit:=Fit.new()
	fit.prepare(view)
	var rect:=footprint(obj)
	if not fit._fits(rect.position,rect.size):return "Leave room for the stairs, walls and other pieces."
	layer.objects[id]=obj
	return ""

func _stairs(state:Dictionary,level:int,plan:Dictionary,data:Dictionary) -> String:
	var point:=Vector2i(data.x,data.y)
	if data.get("remove",false):
		for s in state.stairs:
			if level in [int(s.level),int(s.level)+1] and flight(s).has_point(point):
				state.stairs=state.stairs.duplicate()
				state.stairs.erase(s)
				return ""
		return "Click an existing flight."
	if level>=MAX_LEVELS-1:return "Build the stairs from the floor below."
	var area:=Rect2i(point,FLIGHT)
	if not Rect2i(Vector2i.ZERO,size).encloses(area):return "Keep both landings on the lot."
	for s in state.stairs:
		if absi(level-int(s.level))<=1 and flight(s).intersects(area):return "Leave both landings clear."
	var floor_a:Dictionary=state.floors[level]
	state.floors=state.floors.duplicate()
	if state.floors.size()==level+1:state.floors.append({"cells":{},"walls":{},"objects":{}})
	var floor_b:Dictionary=state.floors[level+1].duplicate()
	floor_b.cells=floor_b.cells.duplicate()
	state.floors[level+1]=floor_b
	for obj in plan.objects+floor_b.objects.values():
		if footprint(obj).intersects(area):return "Move furniture away from the stairs."
	for w in floor_a.walls.values()+floor_b.walls.values():
		if _crosses(area,w):return "Remove walls and openings across the flight."
	for y in range(point.y,area.end.y):
		for x in range(point.x,area.end.x):
			var p:=Vector2i(x,y)
			if not floor_a.cells.has(p):return "Lay the 3 × 8 base before adding stairs."
			var tile:Dictionary=floor_a.cells[p]
			if tile.get("roomTag") in ["restroom","janitor"]:return "Keep service areas clear."
			if not floor_b.cells.has(p):floor_b.cells[p]={"x":x,"y":y,"surfaceId":tile.surfaceId,"roomTag":tile.get("roomTag","dining"),"walkable":1}
	state.stairs=state.stairs.duplicate()
	state.stairs.append({"x":point.x,"y":point.y,"level":level})
	return ""

static func _crosses(r:Rect2i,w:Dictionary) -> bool:
	var p:=Vector2i(w.x,w.y)
	var q:Vector2i=p+Brush.SIDES[Brush.EDGES.find(w.edge)]
	return (r.has_point(p) and r.has_point(q)) or (w.openingType in OPENINGS and (r.has_point(p) or r.has_point(q)))

func _prop(item:Dictionary) -> Rect2:
	var extent:Array=supplies[item.sku].span
	var span:=Vector2(extent[0],extent[1]) if not int(item.rotation)%180 else Vector2(extent[1],extent[0])
	return Rect2(Vector2(item.x,item.z)*2.-span,span*2.)

func _ground_blocks(state:Dictionary,patio:bool,skip_prop:="",skip_bay:=-1) -> Array[Rect2]:
	var result:Array[Rect2]=[]
	for ob in lot.obstacles:
		if not state.clear.has(ob.id):result.append(Rect2(ob.x*2.-ob.span,ob.z*2.-ob.span,ob.span*2.,ob.span*2.))
	if not patio:
		for bay in state.bays.values():
			if bay.index!=skip_bay:result.append(Rect2(bay_bounds(bay)))
		for obj in state.outside.values():
			if obj.id!=skip_prop:result.append(_prop(obj))
	return result

func yard_issue(state:Dictionary,plan:Dictionary,rect:Rect2,skip_prop:="",skip_bay:=-1) -> String:
	if plan.get("level",0):return "Place parking and patio furniture at ground level."
	if not Rect2(Vector2.ZERO,Vector2(size)).encloses(rect):return "Keep this on the lot."
	for area in _ground_blocks(state,false,skip_prop,skip_bay):
		if area.intersects(rect):return "Leave space around parking, obstacles and patio items."
	var grid:=Rect2i(Vector2i(rect.position.floor()),Vector2i(rect.end.ceil()-rect.position.floor()))
	var ground:Dictionary=state.floors[0]
	for y in range(grid.position.y,grid.end.y):
		for x in range(grid.position.x,grid.end.x):
			var tile:Dictionary=ground.cells.get(Vector2i(x,y),{})
			if tile and tile.get("roomTag",surfaces.get(tile.surfaceId))!="outdoor":return "Place on bare ground or an outdoor surface."
	for w in ground.walls.values():
		if _crosses(grid,w):return "Keep entrances and walls clear."
	for obj in plan.objects:
		if footprint(obj).intersects(grid):return "Move the furniture clear."
	for s in state.stairs:
		if not s.level and flight(s).intersects(grid):return "Keep the stairs clear."
	return ""

func _parking(state:Dictionary,plan:Dictionary,data:Dictionary) -> String:
	var index:=int(data.get("bay",-1))
	if index<0:
		index=0
		while state.bays.has(index):index+=1
		if index>255:return "No more parking spaces fit."
	var bay:Dictionary=state.bays.get(index,{"index":index,"vehicle":"","blocked":false,"space":"","front":"","side":"","rotation":0}).duplicate()
	if bay.vehicle:return "Wait for the vehicle to leave."
	state.bays=state.bays.duplicate()
	var slot:String=data.get("slot","space")
	if slot not in SLOTS:return "Choose a valid parking fitting."
	if data.get("remove",false):
		if slot=="space":state.bays.erase(index)
		else:
			bay[slot]=""
			state.bays[index]=bay
		return ""
	if data.has("sku"):
		if bay_prices.get(data.sku,{}).get("slot")!=slot:return "Choose a parking style."
		bay[slot]=data.sku
	if data.has("x"):bay.merge({"x":data.x,"y":data.y,"rotation":int(data.rotation)},true)
	if not bay.space or not bay.has("x"):return "Choose a space on the lot."
	var issue:=yard_issue(state,plan,Rect2(bay_bounds(bay)),"",index)
	if issue:return issue
	state.bays[index]=bay
	return ""

func _yard(state:Dictionary,plan:Dictionary,data:Dictionary) -> String:
	var id:String=data.get("id","")
	if data.action=="clear":
		state.clear=state.clear.duplicate()
		state.clear[id]=true
		return ""
	state.outside=state.outside.duplicate()
	var obj:Dictionary=state.outside.get(id,{}).duplicate()
	match data.action:
		"remove":
			state.outside.erase(id)
			return ""
		"place":
			if state.outside.size()>=plan.get("outdoorLimit",96):return "Patio limit reached."
			id="draft-prop-"+str(serial+1)
			obj={"id":id,"sku":data.sku,"x":data.x,"z":data.z,"rotation":data.rotation}
		"swap":obj.sku=data.sku
		"move":obj.merge({"x":data.x,"z":data.z,"rotation":data.rotation},true)
		_:return "Choose a yard action."
	if not supplies.has(obj.sku):return "Choose a patio item."
	var issue:=yard_issue(state,plan,_prop(obj),id)
	if issue:return issue
	state.outside[id]=obj
	return ""

func issue(state:Dictionary) -> String:
	for i in range(1,state.floors.size()):
		if state.floors[i].cells.is_empty():return "Build floor %d or remove it."%(i+1)
		if not state.stairs.any(func(s):return s.level==i-1):return "Place stairs from floor %d to floor %d."%[i,i+1]
	return ""

func payload(state:Dictionary) -> Dictionary:
	var result:={"floors":[],"stairs":state.stairs,"bays":[],"outside":state.outside.values(),"clear":state.clear.keys()}
	for storey in state.floors:
		var layer:={"cells":[],"walls":[],"objects":[]}
		for c in storey.cells.values():layer.cells.append({"x":c.x,"y":c.y,"surfaceId":c.surfaceId})
		for w in storey.walls.values():layer.walls.append({"x":w.x,"y":w.y,"edge":w.edge,"openingType":w.openingType,"wallStyleId":w.wallStyleId})
		for obj in storey.objects.values():
			layer.objects.append({"id":obj.id,"definitionId":obj.definitionId,"x":obj.x,"y":obj.y,"rotation":obj.rotation})
		result.floors.append(layer)
	for b in state.bays.values():
		result.bays.append({"index":b.index,"x":b.x,"y":b.y,"rotation":b.rotation,"space":b.space,"front":b.front,"side":b.side})
	return result
