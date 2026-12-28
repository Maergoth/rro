extends RefCounted
## Physical clearance is a placement rule. A blocked work face is a warning.
## Rebuild the local grid on layout changes, never on cursor movement.
const EDGES:=["east","south","west","north"]
const STEP:=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]

var plan:Dictionary={}
var reserved:Dictionary={}
var partitions:Dictionary={}
var free:Dictionary={}
var room:=Rect2i()
var aisles:Array[PackedInt32Array]=[]
var walkable:=PackedByteArray()
var entry:=-1
var landings:Array[int]=[]
var sizes:Dictionary={}
var last:Array=[]
var warning:=false
var status:=""
var marks:Dictionary={}
var working:Array[Array]=[]
var cut_off:=0

func _index(cell:Vector2i) -> int:
	return cell.x+cell.y*room.size.x if room.has_point(cell) else -1

func _block(rect:Rect2i,walking:bool) -> void:
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var pos:=Vector2i(x,y)
			free.erase(pos)
			if walking and room.has_point(pos):walkable[_index(pos)]=0

func _edge(a:Vector2i,b:Vector2i) -> bool:
	return int(partitions.get(a.min(b),0)) & (1 if a.x!=b.x else 2) != 0

func prepare(data:Dictionary) -> void:
	plan=data
	room=Rect2i(0,0,data.width,data.height)
	last.clear()
	sizes.clear()
	reserved.clear()
	landings.clear()
	partitions.clear()
	free.clear()
	aisles.clear()
	aisles.resize(room.get_area())
	walkable.resize(room.get_area())
	# Ground outside the walls can join two detached rooms. It supports
	# walking but never counts as a floor for equipment.
	walkable.fill(1 if data.has("site") and not data.get("level",0) else 0)
	var door:Dictionary=data.get("entrance",{})
	entry=_index(Vector2i(door.get("x",-1),door.get("y",-1)))
	for c in data.get("cells",[]):
		var tile:=Vector2i(c.x,c.y)
		if c.get("walkable",true):
			walkable[_index(tile)]=1
			free[tile]=true
		else:walkable[_index(tile)]=0
		if not c.get("walkable",true) or c.get("roomTag")=="restroom":reserved[tile]=true
	for w in data.get("walls",[]):
		var a:=Vector2i(w.x,w.y)
		var b:Vector2i=a+STEP[EDGES.find(w.edge)]
		if w.openingType in ["door","arch","service-door"]:
			reserved[a]=true
			reserved[b]=true
		else:
			var cell:=a.min(b)
			partitions[cell]=int(partitions.get(cell,0))|(1 if a.x!=b.x else 2)
	# A slid table owns its original footprint but only blocks walking at its new one.
	var slides:={}
	for slide in data.get("tableSlides",[]):slides[slide.id]=Vector2i(slide.x,slide.y)
	var stations:=[]
	for o in data.objects:
		var dims:=Vector2i(o.width,o.height)
		if int(o.rotation)%180:dims=Vector2i(dims.y,dims.x)
		_block(Rect2i(Vector2i(o.x,o.y),dims),not slides.has(o.id))
		if slides.has(o.id):
			_block(Rect2i(slides[o.id],dims),true)
			for x in dims.x:
				for y in dims.y:reserved[slides[o.id]+Vector2i(x,y)]=true
		if o.get("access") and o.get("state")!="broken" and o.get("wear",0)<100:
			stations.append([o,Rect2i(slides.get(o.id,Vector2i(o.x,o.y)),dims)])
	if data.has("site"):
		for stairs in data.site.stairs:
			if data.get("level",0) not in [int(stairs.level),int(stairs.level)+1]:continue
			if data.get("level",0)==int(stairs.level)+1:
				landings.append(_index(Vector2i(stairs.x+1,stairs.y)))
			for y in 8:
				for x in 3:
					var tile:=Vector2i(stairs.x+x,stairs.y+y)
					reserved[tile]=true
					if y>0 and y<7:walkable[_index(tile)]=0
		for area:Rect2i in data.get("blockedYard",[]):
			_block(area,true)
			for y in range(area.position.y,area.end.y):
				for x in range(area.position.x,area.end.x):reserved[Vector2i(x,y)]=true
	for n in walkable.size():
		if not walkable[n]:continue
		var tile:=Vector2i(n%room.size.x,floori(float(n)/room.size.x))
		for step in [Vector2i.LEFT,Vector2i.UP]:
			var other:Vector2i=tile+step
			var j:=_index(other)
			if j>=0 and walkable[j] and not _edge(tile,other):
				aisles[n].append(j)
				aisles[j].append(n)
	for tile in reserved:free.erase(tile)
	for c in data.get("connections",[]):
		free.erase(Vector2i(c.x,c.y))
		free.erase(Vector2i(c.nx,c.ny))
	if data.get("restroom"):
		var wc:Dictionary=data.restroom
		_block(Rect2i(wc.x,wc.y,wc.width,wc.height),false)
		if data.get("janitorDock"):_block(Rect2i(data.janitorDock.x-1,data.janitorDock.y-1,2,2),false)
	# Only flag newly lost access. A pre-existing blocked counter must not
	# turn every unrelated purchase amber.
	working.clear()
	if stations and entry>=0 and walkable[entry]:
		var reached:=_reach(Rect2i())
		for pair in stations:
			var model:Dictionary=pair[0]
			var sides:=_faces(model,pair[1],model.rotation,reached,false)
			var faces:=_required(model,sides)
			if not faces.has([]):working.append(faces)

func _fits(start:Vector2i,dims:Vector2i) -> bool:
	if not room.encloses(Rect2i(start,dims)):return false
	for y in dims.y:
		for x in dims.x:
			var tile:=start+Vector2i(x,y)
			if not free.has(tile):return false
			var mask:=int(partitions.get(tile,0))
			if (mask&1 and x+1<dims.x) or (mask&2 and y+1<dims.y):return false
	return true

func has_space(offer:Dictionary) -> bool:
	if not plan.get("cells"):return not plan.has("site")
	var w:=int(offer.width)
	var h:=int(offer.height)
	var dims:=Vector2i(mini(w,h),maxi(w,h))
	if not sizes.has(dims):
		sizes[dims]=false
		for tile:Vector2i in free:
			if _fits(tile,dims) or (w!=h and _fits(tile,Vector2i(dims.y,dims.x))):
				sizes[dims]=true
				break
	return sizes[dims]

# One flood for every work face. 0 is blocked, 1 is unvisited, 2 is reachable.
func _reach(rect:Rect2i) -> PackedByteArray:
	var reached:=walkable.duplicate()
	for x in rect.size.x:
		for y in rect.size.y:reached[_index(rect.position+Vector2i(x,y))]=0
	if not reached[entry]:return reached
	var queue:Array[int]=[entry]
	reached[entry]=2
	# Two separate upper wings can each have a staircase. The server checks
	# that their lower landings are reachable through the complete layout.
	for tile in landings:
		if tile>=0 and reached[tile]==1:
			queue.append(tile)
			reached[tile]=2
	for n in queue:
		for i in aisles[n]:
			if reached[i]==1:
				reached[i]=2
				queue.append(i)
	return reached

func inspect(offer:Dictionary,rect:Rect2i,rotation:int) -> void:
	var key:=[offer.get("offerId",""),rect,rotation]
	if last==key:return
	last=key
	marks.clear()
	status=""
	warning=false
	cut_off=0
	var access=offer.get("access")
	if not access and working.is_empty():return
	if entry<0 or not walkable[entry]:
		status="No entrance to check access"
		warning=true
		return
	var reached:=_reach(rect)
	if access:
		var sides:=_faces(offer,rect,rotation,reached,true)
		warning=_required(offer,sides).has([])
		status=_summary(offer,sides)
	for routes in working:
		if _blocked(routes,reached):cut_off+=1
	if cut_off:
		status=(status+"   ·   " if warning else "")+("Cuts off 1 fixture" if cut_off==1 else "Cuts off %d fixtures"%cut_off)
		warning=true

func _blocked(routes:Array,reached:PackedByteArray) -> bool:
	for choices in routes:
		var open:=false
		for n in choices:
			if reached[n]==2:
				open=true
				break
		if not open:
			for n in choices:marks[Vector2(n%room.size.x,int(n/room.size.x))+Vector2(.5,.5)]=false
			return true
	return false

func _faces(model:Dictionary,rect:Rect2i,rotation:int,reached:PackedByteArray,highlight:bool) -> Array:
	var access=model.access
	var table:=access is Array
	var turn:=posmod(roundi(rotation/90.),4)
	var available:=[[],[],[],[]]
	for side in 4:
		if not table and side!=1 and (side!=3 or access=="front"):continue
		var facing:=posmod(side+turn,4)
		var step:Vector2i=STEP[facing]
		var across:=Vector2i(abs(step.y),abs(step.x))
		var length:=rect.size.x if step.y else rect.size.y
		var start:=rect.position+Vector2i(rect.size.x if step.x>0 else mini(0,step.x),rect.size.y if step.y>0 else mini(0,step.y))
		for i in length:
			if table and not (int(access[side]) & (1<<i)):continue
			var tile:=start+across*i
			var n:=_index(tile)
			var reachable:=n>=0 and reached[n]==2 and not _edge(tile,tile-step)
			if highlight:marks[Vector2(tile)+Vector2(.5,.5)-Vector2(step)*.29]=reachable
			if reachable:available[side].append(n)
	return available

# Each group needs at least one reachable tile. Stools need every guest tile.
func _required(model:Dictionary,sides:Array) -> Array:
	if model.access is Array:return [sides[0]+sides[1]+sides[2]+sides[3]]
	if model.access=="pass":return [sides[1]+sides[3]]
	if model.access=="well":return [sides[1],sides[3]]
	var routes:=[sides[1]]
	if model.access=="stools":
		if sides[3].size()!=int(model.width):return [[]]
		for tile in sides[3]:routes.append([tile])
	return routes

func _summary(model:Dictionary,sides:Array) -> String:
	if model.access is Array:return "No serving aisle" if warning else "Table accessible"
	var front:bool=not sides[1].is_empty()
	var back:bool=not sides[3].is_empty()
	match model.access:
		"well":return ("Mix clear" if front else "Mix blocked")+("   ·   Pickup clear" if back else "   ·   Pickup blocked")
		"stools":return ("Service clear" if front else "Service blocked")+("   ·   Stools clear" if sides[3].size()==int(model.width) else "   ·   Stools blocked")
		"pass":return "Both sides clear" if front and back else "Front only" if front else "Back only" if back else "Both sides blocked"
	return "Front accessible" if front else "Front blocked"
