extends RefCounted
## Map the ordinary six-space public court and the true restaurant floor
## into a surveyed district. Both remain in metres, including side streets.
const Front=preload("res://scripts/restaurant_front.gd")
const Parking=preload("res://scripts/public_parking.gd")
const BAY_INSET:=5.25
const DOOR_INSET:=2.
const HANDOFF_BAY:=4
const COURIER:=Vector2(3.8,2.0069) # length, width in metres

static func point(pair:Array) -> Vector2:
	return Vector2(pair[0],pair[1])

static func project(frame:Transform3D,p:Vector2) -> Vector2:
	var v:=frame*Vector3(p.x,0.,p.y)
	return Vector2(v.x,v.z)

static func rectangle(frame:Transform3D,r:Rect2) -> Rect2:
	# Cardinal rotations take opposite corners to opposite corners.
	var a:=project(frame,r.position)
	return Rect2(a,project(frame,r.end)-a).abs()

static func mount(local:Vector2,back:Vector2,gate:Vector2,_area:Rect2) -> Transform3D:
	# The survey already reserves this door and the full parking court.
	var x:=Vector3(back.y,0.,-back.x)
	var z:=Vector3(back.x,0.,back.y)
	var axes:=Basis(x,Vector3.UP,z)
	var frame:=Transform3D(axes,Vector3(gate.x,0.,gate.y)-axes*Vector3(local.x,0.,local.y))
	return frame

static func plan(walk:Dictionary) -> Dictionary:
	var route:Dictionary=walk.access
	var pavement:Array[Vector2]=[]
	for waypoint in route.path:pavement.append(point(waypoint))
	var parking_normal:=point(route.parkingNormal)
	var door_normal:=point(route.doorNormal)
	var court:={"id":walk.venue.park,"kind":"parking","name":"Public parking","x":10.,"z":30.,"facing":1}
	# PublicParking.court lays a 13.92 m slab inside this 14 m reserve.
	var slab:=Rect2(6.,20.,14.,14.)
	# Bay four faces the road. The first four spaces point sideways, into
	# a cross street which isn't necessarily present on the new map.
	var slot:=Parking.slot(court,HANDOFF_BAY)
	var local_bay:=Vector2(slot.x,slot.z)
	var parking_frame:=mount(local_bay,parking_normal,pavement[0]-parking_normal*BAY_INSET,slab)
	var bay:=project(parking_frame,local_bay)
	var exit:=bay+parking_normal.orthogonal()*(COURIER.y*.5+.65)
	var departure:Array[Vector2]=[bay,pavement[0],point(route.driveway)]

	var layout:Dictionary=walk.room.layout
	var full:=Vector2(layout.width,layout.height)*.5
	var pad:=Rect2(Vector2(120.,120.),Vector2(full.y,full.x) if layout.entrance.edge in ["west","east"] else full)
	var restaurant:Dictionary=walk.room.restaurant.merged({"kind":"restaurant","x":pad.get_center().x,"z":pad.position.y+3.38,
		"facing":-1,"cityEnvelope":pad,"buildWidth":layout.width,"buildHeight":layout.height,
		"entrance":layout.entrance,"lit":true,"accessible":true,"accepting":true,"mine":false,"roleId":""})
	restaurant.style=int(walk.venue.cell)
	var front:=Front.plan(restaurant)
	var restaurant_frame:=mount(front.door,-door_normal,pavement[-1]-door_normal*DOOR_INSET,pad)
	var door:=project(restaurant_frame,front.door)
	var walk_normal:=door_normal
	if layout.has("site"):
		# Anchor the whole deed at the survey, independent of which door is
		# open. city-guest-parking.ts projects each marked bay the same way.
		var anchor:=pavement[-1]-door_normal*DOOR_INSET
		restaurant_frame=mount(Vector2(full.x*.5,full.y),door_normal,anchor,pad)
		front.frame=Transform3D.IDENTITY
		front.bounds=Rect2(Vector2.ZERO,full)
		var n:Vector2={"west":Vector2.LEFT,"east":Vector2.RIGHT,"north":Vector2.UP,"south":Vector2.DOWN}.get(layout.entrance.get("edge"),Vector2.DOWN)
		var tile:=Vector2(layout.entrance.get("x",layout.width*.5),layout.entrance.get("y",layout.height-.5))
		door=project(restaurant_frame,(tile+n*.5)*.5)
		walk_normal=(project(restaurant_frame,n)-project(restaurant_frame,Vector2.ZERO)).normalized()
	var host:=Vector2.INF
	for obj in layout.objects:
		if obj.definitionId not in ["host-stand","host-stand-pro"]:continue
		var span:=Vector2(obj.width,obj.height)
		if int(obj.rotation)%180==90:span=Vector2(span.y,span.x)
		host=project(restaurant_frame*front.frame,(Vector2(obj.x,obj.y)+span*.5)*.5)
		break
	# Preserve every marked crossing. Stop just inside the threshold, on
	# the customer side of the counter, rather than inside the furniture.
	var path:Array[Vector2]=[exit,exit+parking_normal*2.75,bay+parking_normal*BAY_INSET]
	for p in pavement:
		if path[-1]!=p:path.append(p)
	var approach:=pavement[-1] if layout.has("site") else door+door_normal*DOOR_INSET
	if path[-1]!=approach:path.append(approach)
	path.append(door)
	path.append(door-walk_normal*.42)
	return {"restaurant":restaurant,"parking":court,"restaurant_frame":restaurant_frame,"parking_frame":parking_frame,
		"restaurant_bounds":rectangle(restaurant_frame,front.bounds),"parking_bounds":rectangle(parking_frame,slab),
		"bay":bay,"slot":slot,"exit":exit,"departure":departure,"door":door,"front":walk_normal,"host":host,"path":path}
