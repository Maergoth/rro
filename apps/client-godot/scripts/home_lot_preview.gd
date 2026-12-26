extends RefCounted
## The shared plan already contains the real furniture, tiles and walls.
## Only the front step needs a ground floor opening. The roof and siding
## tool temporarily adds the remaining elevations over that same plan.
const Draft=preload("res://scripts/home_draft.gd")

static func shell(draft:Draft,roof:bool) -> Dictionary:
	var doors:=[[],[],[],[]]
	var levels:Array=[]
	for index in (draft.floors.size() if roof else 1):
		levels.append(elevation(draft,index,doors))
	return {"width":draft.limit.size.x,"height":draft.limit.size.y,"levels":levels,
		"doors":doors,"buildSite":draft.floors[0].get("buildSite",false)}

static func elevation(draft:Draft,index:int,doors:Array) -> Dictionary:
	var plan:Dictionary=draft.floors[index]
	var windows:=[[],[],[],[]]
	var gaps:Array=[]
	var built:=[{},{},{},{}]
	var width:=draft.limit.size.x
	var height:=draft.limit.size.y
	for wall in plan.walls:
		var side:int=Draft.EDGES.find(wall.edge)
		if [wall.y,width-1-wall.x,height-1-wall.y,wall.x][side]!=0:continue
		var tile:=int(wall.y if side%2 else wall.x)
		built[side][tile]=true
		if wall.openingType=="window":windows[side].append(tile)
		elif not index and wall.openingType=="door" and (side!=2 or tile!=floori(width*.5)):
			doors[side].append(tile)
	for side in 4:
		windows[side].sort()
		if not plan.get("buildSite",false):continue
		for tile in (height if side%2 else width):
			if built[side].has(tile):continue
			if gaps and gaps[-1][0]==side and gaps[-1][1]+gaps[-1][2]==tile:gaps[-1][2]+=1
			else:gaps.append([side,tile,1])
	return {"windows":windows,"gaps":gaps}
