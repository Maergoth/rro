extends RefCounted
## An immutable set of differences from the last server layout. A brush
## gesture makes one history entry. Repainting, moving or cancelling a
## purchase replaces its pending change, including the treasury estimate.
const Site=preload("res://scripts/commercial_site_draft.gd")
var site:Site
var level:=0
const History=preload("res://scripts/construction_history.gd")
const Fit=preload("res://scripts/builder_fit.gd")
const Brush=preload("res://scripts/construction_brush.gd")
const EDGES:Array=Brush.EDGES
const SIDES:Array=Brush.SIDES
const OPEN:=["door","service-door","arch"]
const RESERVED:=["restroom","janitor"]

var plan:Dictionary={}
var cost:=0
var _history:=History.new()
var _base:Dictionary
var _catalog:Dictionary
var _materials:Dictionary
var _cells:Dictionary={}
var _walls:Dictionary={}
var _objects:Dictionary={}
var _connections:Dictionary={}
var _changes:Dictionary={"cells":{},"walls":{},"objects":{}}
var _serial:=0

func setup(layout:Dictionary,catalog:Dictionary,materials:Dictionary,goods:Dictionary={}) -> void:
	_base=layout
	site=null
	if layout.has("site") or layout.get("lotDraft",false):
		site=Site.new()
		site.setup(layout,catalog,materials,goods)
	_catalog=catalog
	_materials=materials
	_cells={}
	_walls={}
	_objects={}
	_connections={}
	for tile:Dictionary in layout.cells:_cells[Vector2i(tile.x,tile.y)]=tile
	for wall:Dictionary in layout.walls:_walls[_edge(wall)]=wall
	for row:Dictionary in layout.objects:_objects[row.id]=row
	for link:Dictionary in layout.get("connections",[]):_connections[_edge(link)]=true
	discard()

func discard() -> void:
	_history.clear()
	_changes={"cells":{},"walls":{},"objects":{}}
	level=0
	cost=0
	plan=_base
	if site:
		_changes.site=site.original
		_project(_changes)

func dirty() -> bool:
	return (site!=null and _changes.site!=site.original) or not (_changes.cells.is_empty() and _changes.walls.is_empty() and _changes.objects.is_empty())

func can_undo() -> bool:
	return _history.can_undo()

func can_redo() -> bool:
	return _history.can_redo()

func _snapshot() -> Dictionary:
	return {"level":level,"changes":_changes}

func _restore(previous:Dictionary) -> void:
	level=previous.level
	_project(previous.changes)

func undo() -> void:
	if can_undo():_restore(_history.undo(_snapshot()))

func redo() -> void:
	if can_redo():_restore(_history.redo(_snapshot()))

func go_level(target:int) -> bool:
	if not site or target<0 or target>=_changes.site.floors.size():return false
	level=target
	_project(_changes)
	return true

func object_level(id:String) -> int:
	var row:Dictionary=_changes.objects.get(id,_objects.get(id,{}))
	return int(row.get("level",0)) if row else -1

func save_issue() -> String:
	return site.issue(_changes.site) if site else ""

func yard_issue(rect:Rect2,skip_prop:String) -> String:
	return site.yard_issue(_changes.site,plan,rect,skip_prop)

func quote(action:String,data:Dictionary) -> Dictionary:
	var next:=_changes.duplicate()
	var issue:=_edit(next,action,data)
	return {"issue":issue,"cost":_total(next)-cost if issue.is_empty() else 0}

func stage(action:String,data:Dictionary) -> String:
	var next:=_changes.duplicate()
	var issue:=_edit(next,action,data)
	if issue:return issue
	if _total(next)>_base.treasuryCents:return "Insufficient restaurant funds."
	_history.remember(_snapshot())
	if action=="place":_serial+=1
	if site:
		site.serial+=1
		if action=="level":level=next.site.floors.size()-1
	_project(next)
	return ""

func _edit(next:Dictionary,action:String,data:Dictionary) -> String:
	if site and action not in ["place","move","sell"]:
		next.site=_changes.site.duplicate()
		var problem:=site.edit(next.site,level,plan,action,data)
		if problem:return problem
		return "That already matches the plan." if next.site==_changes.site else ""
	var field:="cells" if action=="floor" else "walls" if action=="wall" else "objects"
	next[field]=_changes[field].duplicate()
	var issue:String
	match action:
		"floor":issue=_paint(next.cells,data)
		"wall":issue=_draw_walls(next.walls,data)
		"place","move","sell":issue=_furnish(next.objects,action,data)
		_:return "Finish this draft before making that change."
	if issue:return issue
	if next[field]==_changes[field]:return "That already matches the plan."
	return ""

func _paint(changes:Dictionary,data:Dictionary) -> String:
	var finish:String=data.get("surfaceId","")
	if not _materials.has(finish) or (_base.has("floorTypes") and not _base.floorTypes.has(finish)):
		return "Choose a floor surface."
	var points:Array=data.get("cells",[])
	if data.has("area"):
		if points:return "Select just one floor area."
		var area:Dictionary=data.area
		var rect:=Rect2i(area.x,area.y,area.width,area.height)
		if not rect.has_area() or not Rect2i(0,0,plan.width,plan.height).encloses(rect):
			return "Keep the floor inside the building."
		points=[]
		for y in range(rect.position.y,rect.end.y):
			for x in range(rect.position.x,rect.end.x):points.append({"x":x,"y":y})
	if not points:return "Choose a floor area."
	for tile:Dictionary in points:
		var p:=Vector2i(tile.x,tile.y)
		var original:Dictionary=_cells.get(p,{})
		if not original:return "Keep the floor inside the building."
		if original.surfaceId==finish:
			changes.erase(p)
			continue
		var row:=original.duplicate()
		row.surfaceId=finish
		if original.get("roomTag") not in RESERVED:
			row.roomTag=_materials[finish].get("spaceType",_base.get("floorTypes",{}).get(finish,original.get("roomTag")))
		changes[p]=row
	return ""

# Opposite faces of one physical segment always address its saved side.
static func _edge(row:Dictionary) -> Vector3i:
	return Vector3i(int(row.x)+int(row.edge=="east"),int(row.y)+int(row.edge=="south"),int(row.edge in ["east","west"]))

func _draw_walls(changes:Dictionary,data:Dictionary) -> String:
	for section:Dictionary in data.get("walls",[data]):
		var edge:String=section.get("edge","")
		var length:=int(section.get("length",1))
		if edge not in EDGES or length<1 or length>64:return "Choose a valid wall segment."
		var across:=edge in ["north","south"]
		for i in length:
			var at:=Vector2i(section.x,section.y)+(Vector2i.RIGHT if across else Vector2i.DOWN)*i
			var issue:=_wall(changes,at,edge,section.get("openingType","solid"),section.get("wallStyleId",""),data.has("walls"))
			if issue:return issue
	if _base.get("entrance") and _entrance(_walls.merged(changes,true)).is_empty():
		return "Open another exterior door before closing the last entrance."
	return ""

func _entrance(walls:Dictionary) -> Dictionary:
	# The server chooses a door, arch or service entrance in that order,
	# then the topmost and leftmost opening. Keep the walk preview aligned.
	var best:Dictionary={}
	var score:=INF
	for wall:Dictionary in walls.values():
		if wall.openingType not in OPEN:continue
		var step:Vector2i=SIDES[EDGES.find(wall.edge)]
		if _cells.has(Vector2i(wall.x,wall.y)+step):continue
		var priority:=["door","arch","service-door"].find(wall.openingType)
		var value:float=(priority*plan.height+wall.y)*plan.width+wall.x
		if value<score:
			score=value
			best={"x":wall.x+.5,"y":wall.y+.5,"edge":wall.edge}
	return best

func _wall(changes:Dictionary,at:Vector2i,edge:String,opening:String,style:String,batch:bool) -> String:
	var side:=EDGES.find(edge)
	var other:Vector2i=at+SIDES[side]
	if not _cells.has(at):return "Keep the wall inside the building."
	var erase:=opening=="erase"
	if not erase and (not _materials.has(style) or _base.get("floorTypes",{}).has(style)):
		return "Choose a wall style."
	if not erase and opening not in OPEN and opening not in ["solid","window"]:return "Choose a wall opening."
	var row:={"x":at.x,"y":at.y,"edge":edge,"rotation":side*90,"openingType":opening,"wallStyleId":style}
	var key:=_edge(row)
	var original:Dictionary=_walls.get(key,{})
	if _connections.has(key) and opening not in OPEN:return "Keep the connecting door open."
	if erase and not _cells.has(other):return "Keep the exterior wall in place."
	if _cells[at].get("roomTag") in RESERVED or _cells.get(other,{}).get("roomTag") in RESERVED:
		# A room fill can include a fixed cubicle boundary. Leave its
		# existing finish alone while painting the rest of the room.
		if batch and opening=="solid" and original.get("openingType")=="solid":return ""
		return "Keep the restroom and supply station accessible."
	if erase and not original:
		changes.erase(key)
		return ""
	if original:
		if original.openingType==opening and original.wallStyleId==style:
			changes.erase(key)
			return ""
		row=original.merged({"openingType":opening,"wallStyleId":original.wallStyleId if erase else style},true)
	if not erase:
		for obj:Dictionary in plan.objects:
			var space:=_bounds(obj)
			var here:=space.has_point(at)
			var there:=space.has_point(other)
			if here and there:return "Move the furniture before drawing a wall through it."
			if (here or there) and opening in OPEN:return "Keep both sides of the doorway clear."
	changes[key]=row
	return ""

static func _bounds(obj:Dictionary) -> Rect2i:
	var span:=Vector2i(obj.width,obj.height)
	if int(obj.rotation)%180:span=Vector2i(span.y,span.x)
	return Rect2i(Vector2i(obj.x,obj.y),span)

func _find_offer(data:Dictionary) -> Dictionary:
	var sku:String=data.get("definitionId","")
	var rank:=int(data.get("rank",1))
	if not _catalog.has(sku):return {}
	for offer:Dictionary in plan.get("equipmentShop",{}).get("offers",[]):
		if offer.definitionId!=sku or int(offer.rank)!=rank:continue
		if data.get("offerId",offer.offerId)!=offer.offerId:return {}
		return offer
	if rank!=1 or data.has("offerId"):return {}
	return _catalog[sku].merged({"definitionId":sku,"rank":1},true)

func _furnish(changes:Dictionary,action:String,data:Dictionary) -> String:
	var id:String=data.get("id",data.get("objectId",""))
	var obj:Dictionary
	if action=="place":
		if plan.has("objectLimit") and plan.objects.size()>=plan.objectLimit:return "Indoor limit reached."
		var offer:=_find_offer(data)
		if not offer:return "That offer changed. Refresh the shop."
		if offer.get("stock")==0:return "Sold out."
		id="draft-"+str(_serial+1)
		obj=offer.merged({"id":id,"state":"operational","wear":0},true)
	else:
		obj=changes.get(id,_objects.get(id,{}))
		if not obj:return "Choose a placed piece."
		if action=="sell":
			if _objects.has(id):changes[id]={}
			else:changes.erase(id)
			return ""
	if site and action=="move" and int(obj.get("level",0))!=level and plan.objects.size()>=plan.objectLimit:
		return "Indoor limit reached."
	var rotation:=int(data.get("rotation",0))
	if rotation%90:return "Turn the piece by a quarter turn."
	obj=obj.merged({"x":data.x,"y":data.y,"rotation":posmod(rotation,360)},true)
	if site:obj.level=level
	var view:=plan.duplicate()
	view.objects=plan.objects.filter(func(row):return row.id!=id)
	var fit:=Fit.new()
	fit.prepare(view)
	var area:=_bounds(obj)
	if not fit._fits(area.position,area.size):return "Leave room for furniture, walls and entrances."
	if _objects.has(id) and int(_objects[id].get("level",0))==level and _objects[id].x==obj.x and _objects[id].y==obj.y and _objects[id].rotation==obj.rotation:
		changes.erase(id)
	else:changes[id]=obj
	return ""

func sale_value(id:String) -> int:
	if not _objects.has(id):return int(_changes.objects.get(id,{}).get("costCents",0))
	var obj:Dictionary=_objects[id]
	if obj.get("rank")==10 or id.begins_with("pos_"):return 0
	var price:int=obj.get("costCents",_catalog.get(obj.definitionId,{}).get("costCents",0))
	return maxi(0,roundi(price*.4*(1.-float(obj.get("wear",0))/150.)))

func _total(next:Dictionary) -> int:
	var cents:=site.total(next.site) if site else 0
	for row:Dictionary in next.cells.values():cents+=int(_materials[row.surfaceId].costCents)
	for row:Dictionary in next.walls.values():
		if row.openingType!="erase":cents+=int(_materials[row.wallStyleId].costCents)
	for id:String in next.objects:
		var obj:Dictionary=next.objects[id]
		if not obj:cents-=sale_value(id)
		elif not _objects.has(id):cents+=int(obj.costCents)
	return cents

func _project(next:Dictionary) -> void:
	_changes=next
	cost=_total(next)
	if not site and not dirty():
		plan=_base
		return
	plan=_base.duplicate()
	plan.treasuryCents=int(_base.treasuryCents)-cost
	if next.cells:
		plan.cells=[]
		for p in _cells:plan.cells.append(next.cells.get(p,_cells[p]))
	if next.walls:
		var wall_map:=_walls.merged(next.walls,true)
		plan.walls=wall_map.values().filter(func(wall):return wall.openingType!="erase")
		plan.entrance=_entrance(wall_map)
	if next.objects:
		var all_items:=_objects.merged(next.objects,true)
		plan.objects=all_items.values().filter(func(obj):return not obj.is_empty())
		_project_stock()

	if site:site.project(plan,next.site,level)

func _project_stock() -> void:
	if not plan.get("equipmentShop"):return
	var used:={}
	var upkeep:=0
	for id:String in _changes.objects:
		var obj:Dictionary=_changes.objects[id]
		if not obj:
			upkeep-=int(_catalog.get(_objects[id].definitionId,{}).get("upkeepCents",0))
		elif not _objects.has(id):
			upkeep+=int(obj.get("upkeepCents",0))
			if obj.has("offerId"):used[obj.offerId]=int(used.get(obj.offerId,0))+1
	var shop:Dictionary=_base.equipmentShop.duplicate(true)
	for offer:Dictionary in shop.offers:
		if offer.get("stock")==null or not used.has(offer.offerId):continue
		offer.stock-=used[offer.offerId]
		if offer.get("owned"):offer.owned-=used[offer.offerId]
	if shop.has("monthlyCents"):shop.monthlyCents=maxi(0,int(shop.monthlyCents)+upkeep)
	plan.equipmentShop=shop

func payload() -> Dictionary:
	var result:={"draftVersion":_base.get("draftVersion",""),"cells":[],"walls":[],"objects":[]}
	if site:result.site=site.payload(_changes.site)
	for tile:Dictionary in _changes.cells.values():
		result.cells.append({"x":tile.x,"y":tile.y,"surfaceId":tile.surfaceId})
	for wall:Dictionary in _changes.walls.values():
		result.walls.append({"x":wall.x,"y":wall.y,"edge":wall.edge,"rotation":wall.get("rotation",EDGES.find(wall.edge)*90),
			"wallStyleId":wall.wallStyleId,"openingType":wall.openingType})
	for id:String in _changes.objects:
		var obj:Dictionary=_changes.objects[id]
		if not obj:
			result.objects.append({"action":"sell","objectId":id})
			continue
		var item:={"x":obj.x,"y":obj.y,"rotation":obj.rotation}
		if site:item.level=int(obj.get("level",0))
		if _objects.has(id):item.merge({"action":"move","objectId":id})
		else:
			item.merge({"action":"place","definitionId":obj.definitionId,"rank":obj.rank})
			if obj.has("offerId"):item.offerId=obj.offerId
		result.objects.append(item)
	return result
