extends RefCounted
## Preview pending changes through the garden camera. This is the same compact
## elevation format as the street uses. Never send preview data to the server.
const Draft=preload("res://scripts/home_draft.gd")

static func from_draft(draft:Draft) -> Dictionary:
	var base:Dictionary=draft.state.outside.get("snapshot",draft.state.get("snapshot",{}))
	var levels:Array=[]
	var doors:=[[],[],[],[]]
	var steps:Dictionary=draft.floors[0].get("stairs",{})
	var width:=draft.limit.size.x
	var height:=draft.limit.size.y
	for index in draft.floors.size():
		var plan:Dictionary=draft.floors[index]
		if index<base.get("levels",[]).size() and index<draft.old_floors.size() and is_same(plan,draft.old_floors[index]):
			levels.append(base.levels[index].duplicate())
			if not index and base.get("doors",[]):doors=base.doors
		else:
			levels.append(elevation(draft,index,doors))
		if steps:levels[-1].steps=[steps.x,steps.y]
	var snapshot:={"width":width,"height":height,"levels":levels,"doors":doors}
	if draft.floors[0].get("buildSite",false):snapshot.buildSite=true
	return snapshot

static func elevation(draft:Draft,index:int,doors:Array) -> Dictionary:
	var plan:Dictionary=draft.floors[index]
	var level:={"windows":[[],[],[],[]],"walls":[],"stripes":[],"pieces":[],"controls":[],"lining":[],"gaps":[]}
	var built:=[{},{},{},{}]
	var width:=draft.limit.size.x
	var height:=draft.limit.size.y
	for wall in plan.walls:
		var side:int=Draft.EDGES.find(wall.edge)
		var tile:=int(wall.y if side%2 else wall.x)
		var style:String=wall.wallStyleId
		if [wall.y,width-1-wall.x,height-1-wall.y,wall.x][side]==0:
			built[side][tile]=style
			if wall.openingType=="window":level.windows[side].append(tile)
			elif not index and wall.openingType=="door" and (side!=2 or tile!=floori(width*.5)):
				doors[side].append(tile)
		elif wall.openingType=="solid":
			if side==1:level.walls.append([wall.x+1,wall.y,0,1,style])
			elif side==2:level.walls.append([wall.x,wall.y+1,1,0,style])
	for side in 4:
		level.windows[side].sort()
		for tile in (height if side%2 else width):
			if built[side].has(tile):
				var style:String=built[side][tile]
				if style!="painted-plaster":level.lining.append([side,tile,1,style])
			elif plan.get("buildSite",false):
				var gaps:Array=level.gaps
				if gaps and gaps[-1][0]==side and gaps[-1][1]+gaps[-1][2]==tile:gaps[-1][2]+=1
				else:gaps.append([side,tile,1])
	for cell in plan.cells:
		var finish:String=("site-slab" if index else "site-earth") if cell.get("unfinished",false) else cell.surfaceId
		var rows:Array=level.stripes
		if rows and rows[-1][1]==cell.y and rows[-1][0]+rows[-1][2]==cell.x and rows[-1][3]==finish:rows[-1][2]+=1
		else:rows.append([cell.x,cell.y,1,finish])
	for obj in plan.objects:
		var def:Dictionary=draft.catalog[obj.definitionId]
		var center:=draft.footprint(obj).get_center()
		var item:=[obj.definitionId,center.x,center.y,obj.rotation,def.width,def.height]
		if def.get("family",""):
			item.append(def.category)
			if def.get("collection",""):item.append(def.collection)
		level.pieces.append(item)
	for button in plan.switches:level.controls.append(button.y*width+button.x)
	return level
