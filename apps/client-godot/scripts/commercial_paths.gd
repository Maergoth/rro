extends RefCounted
## Shared ground routes for street pedestrians and indoor diners. The
## additional ring represents the public walk surrounding a private deed.
const Brush=preload("res://scripts/construction_brush.gd")
const SOLID:=16

# Merge adjacent solid cells once at placement time. Preserve cutouts,
# detached buildings and driveways even on a lot with thousands of tiles.
static func vehicle_solids(layout:Dictionary) -> Array[Rect2]:
	var width:=int(layout.width)
	var height:=int(layout.height)
	var filled:=PackedByteArray()
	filled.resize(width*height)
	for tile in layout.cells:
		if tile.roomTag!="outdoor":filled[int(tile.y)*width+int(tile.x)]=1
	var result:Array[Rect2]=[]
	var last:={}
	for y in height:
		var row:={}
		var x:=0
		while x<width:
			if not filled[y*width+x]:
				x+=1
				continue
			var start:=x
			while x<width and filled[y*width+x]:x+=1
			var key:=Vector2i(start,x)
			if last.has(key):
				var index:int=last[key]
				result[index].size.y+=.5
				row[key]=index
			else:
				row[key]=result.size()
				result.append(Rect2(start*.5,y*.5,(x-start)*.5,.5))
		last=row
	return result

static func ground(layout:Dictionary) -> PackedByteArray:
	var map:Dictionary=layout.collision
	var w:=int(map.width)
	var h:=int(map.height)
	var cells:=PackedByteArray(map.cells)
	for box in map.boxes:
		var left:=maxi(0,floori(box[0]-.5)+1)
		var right:=mini(w,ceili(box[2]-.5))
		for y in range(maxi(0,floori(box[1]-.5)+1),mini(h,ceili(box[3]-.5))):
			for x in range(left,right):cells[y*w+x]|=SOLID
	if not layout.has("site"):return cells
	for flight in layout.site.stairs:
		if flight.level:continue
		for y in range(1,7):
			for x in 3:cells[(int(flight.y)+y)*w+int(flight.x)+x]|=SOLID
	for bay in layout.get("parking",[]):
		if not bay.space or not bay.has("y"):continue
		var span:=Vector2i(17,8) if int(bay.rotation)%180 else Vector2i(8,17)
		for y in span.y:
			for x in span.x:cells[(int(bay.y)+y)*w+int(bay.x)+x]|=SOLID
	return cells

static func center(cell:Vector2i) -> Vector3:
	return Vector3(cell.x+.5,0.,cell.y+.5)*.5

static func approach(layout:Dictionary) -> Array[Vector3]:
	var result:Array[Vector3]=[]
	if not layout.has("site") or not layout.has("collision") or not layout.entrance:return result
	var w:=int(layout.width)
	var h:=int(layout.height)
	var cells:=ground(layout)
	for tile in layout.cells:
		if tile.roomTag!="outdoor":cells[int(tile.y)*w+int(tile.x)]|=SOLID
	var door:Dictionary=layout.entrance
	var face:int=Brush.EDGES.find(door.edge)
	var goal:=Vector2i(door.x,door.y)+Vector2i(Brush.SIDES[face])
	var from:=Vector2i(w>>1,h)
	var lot:=Rect2i(0,0,w,h)
	var walk:=lot.grow(1)
	var parents:={from:from}
	var queue:Array[Vector2i]=[from]
	var cursor:=0
	while cursor<queue.size() and not parents.has(goal):
		var p:=queue[cursor]
		cursor+=1
		var mask:=cells[p.x+p.y*w] if lot.has_point(p) else 0
		for i in 4:
			if mask&(1<<i):continue
			var q:Vector2i=p+Brush.SIDES[i]
			if not walk.has_point(q) or parents.has(q):continue
			if lot.has_point(q) and cells[q.x+q.y*w]&(SOLID|(1<<((i+2)%4))):continue
			parents[q]=p
			queue.append(q)
	if not parents.has(goal):return result
	# Keep only bends so the actor never stops at an intermediate tile.
	var last:=Vector2i.ZERO
	while goal!=from:
		var parent:Vector2i=parents[goal]
		if parent-goal!=last:result.append(center(goal))
		last=parent-goal
		goal=parent
	result.append(center(from))
	result.reverse()
	return result
