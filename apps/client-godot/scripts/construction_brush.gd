extends RefCounted
## Geometry in half-metre tiles. A drag represents the same cells and edges in
## any building. Tenure, prices, protected doors and equipment are site rules.
const SIDES:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const EDGES:=["north","east","south","west"]

static func area(start:Vector2,point:Vector2,extent:Vector2i) -> Rect2i:
	var last:=extent-Vector2i.ONE
	var a:=Vector2i(start.floor()).clamp(Vector2i.ZERO,last)
	var b:=Vector2i(point.floor()).clamp(Vector2i.ZERO,last)
	return Rect2i(a.min(b),abs(a-b)+Vector2i.ONE)

static func vertex(point:Vector2,extent:Vector2i) -> Vector2:
	var size_tiles:=Vector2(extent)
	var node:=point.round().clamp(Vector2.ZERO,size_tiles)
	# Break half-tile ties toward the perimeter.
	for axis in 2:
		if point[axis]<.501:node[axis]=0.
		elif point[axis]>size_tiles[axis]-.501:node[axis]=size_tiles[axis]
	return node

# An opening replaces a panel. Close to a corner an empty, perpendicular
# grid line can be closer than the panel under the pointer. Use the mounted
# edges first, with a centre-distance tie break at the end of a run.
static func nearest_panel(walls:Array,point:Vector2,reach:float) -> Dictionary:
	var best:=reach*reach
	var centre:=INF
	var result:={}
	for panel in walls:
		var start:=Vector2(panel.x+int(panel.edge=="east"),panel.y+int(panel.edge=="south"))
		var end:=start+(Vector2.DOWN if panel.edge in ["east","west"] else Vector2.RIGHT)
		var distance:=point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,start,end))
		if distance>best:continue
		var offset:=point.distance_squared_to((start+end)*.5)
		if is_equal_approx(distance,best) and offset>=centre:continue
		best=distance
		centre=offset
		result={"a":start,"b":end,"wall":panel}
	return result

static func opening_anchor(walls:Array,point:Vector2) -> Vector2:
	var panel:=nearest_panel(walls,point,.4)
	return (panel.a+panel.b)*.5 if panel else point

static func wall(start:Vector2,end:Vector2,kind:String,extent:Vector2i) -> Dictionary:
	var across:=absf(start.y-roundf(start.y))<=absf(start.x-roundf(start.x))
	# At a junction the drag disambiguates the edge. A click still picks
	# one segment. Openings always snap to the original wall.
	var delta:=end-start
	var junction:=kind in ["solid","erase"] and start.distance_to(start.round())<.38 and delta.length()>.22
	if junction:across=absf(delta.x)>=absf(delta.y)
	var line:=roundi(start.y if across else start.x)
	var outer:=line<=0 or line>=(extent.y if across else extent.x)
	var edge:=("north" if line==0 else "south") if across else ("west" if line==0 else "east")
	var tile:=maxi(0,line-1)
	var last:=(extent.x if across else extent.y)-1
	var anchor:=clampi(floori(start.x if across else start.y),0,last)
	var stop:=anchor if kind in ["door","service-door","arch"] else clampi(floori(end.x if across else end.y),0,last)
	var low:=mini(anchor,stop)
	var high:=maxi(anchor,stop)
	if junction:
		var vertex:=clampi(roundi(start.x if across else start.y),0,last+1)
		var direction:=1 if (delta.x if across else delta.y)>0. else -1
		var target:=clampi(vertex+direction*maxi(1,roundi(absf((end.x if across else end.y)-vertex))),0,last+1)
		low=mini(vertex,target)
		high=maxi(vertex,target)-1
	return {"across":across,"line":line,"outer":outer,"edge":edge,"tile":tile,"low":low,"high":high,
		"a":Vector2(low,line) if across else Vector2(line,low),
		"b":Vector2(high+1,line) if across else Vector2(line,high+1)}

static func contains(members:Dictionary,cell:Vector2i,extent:Vector2i) -> bool:
	# An out-of-range column must never wrap onto an adjacent row.
	return Rect2i(Vector2i.ZERO,extent).has_point(cell) and members.has(cell.x+cell.y*extent.x)

# Furniture never splits a room. Doors, arches and windows separate finishes
# even when open. Commercial plans have an implicit enclosing shell.
static func room(start:Vector2i,walls:Array,limit:Rect2i,shell:=false,paint:="") -> Dictionary:
	if not limit.has_point(start):return {"issue":"Aim inside the room."}
	var start_index:=start.x+start.y*limit.size.x
	var edges:={}
	for i in walls.size():
		var w:Dictionary=walls[i]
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
			if not limit.has_point(next):
				if shell:continue
				return {"issue":"Enclose the room first."}
			var index:=next.x+next.y*limit.size.x
			if not members.has(index):
				members[index]=true
				queue.append(next)
	if paint:
		# A room stroke carries only solid panels. Keep the existing ID, side
		# and orientation even if a partition was built from the other room.
		for i in boundary.keys():
			var wall:Dictionary=walls[i]
			if wall.openingType=="solid":
				boundary[i]=wall.merged({"wallStyleId":paint},true)
			else:boundary.erase(i)
		if not boundary:return {"issue":"No solid walls to paint here."}
	return {"members":members,"boundary":boundary,"issue":""}
