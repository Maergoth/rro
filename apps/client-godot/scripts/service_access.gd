extends RefCounted
## Find curb cuts on the surveyed frontage. A station opposite a T junction
## must be able to share one entrance beyond the crossing instead of
## directing either pump lane through the middle of the intersection.
var center:Vector2
var gate:Vector2
var survey
var plots:Dictionary
var pitch:float
var junctions:=PackedVector2Array()
var crossings:=PackedVector2Array()
var landings:=PackedVector2Array()
var occupied:Array[Vector3]=[]
var entrances:Array[Vector3]=[]
var gates:Dictionary

func _init(atlas,site:Dictionary,pads:Dictionary,tile:float) -> void:
	center=Vector2(site.x,site.z)
	gate=Vector2(site.entrance[0],site.entrance[1])
	survey=atlas
	plots=pads
	pitch=tile
	gates={"kind":site.kind}
	for id:int in survey.edges_near(gate,42.):
		var e:Array=survey.edges[id]
		if e[3]:continue
		var a:Vector2=survey.nodes[e[0]]
		var b:Vector2=survey.nodes[e[1]]
		var marks:Vector4=survey.markings[id]
		if int(marks.y)&16:junctions.append(a)
		if int(marks.y)&32:junctions.append(b)
		var tangent:=a.direction_to(b)
		var inward:=tangent.orthogonal()
		for distance:float in [marks.z,marks.w]:
			if distance<0.:continue
			var crossing:=a+tangent*distance
			crossings.append(crossing)
			landings.append(crossing+inward*signf(inward.dot(center-crossing))*10.)

func _clear(a:Vector2,b:Vector2,r:float) -> bool:
	var box:=Rect2(a,Vector2.ZERO).expand(b).grow(r)
	if not survey._clear_access(box,center,plots,pitch):return false
	for t:float in [.25,.5,.75]:
		var p:=a.lerp(b,t)
		if survey.water_at(p) or survey.water_at(p+Vector2(r,0.)) or survey.water_at(p-Vector2(r,0.)):return false
	return true

func _walk(x:float,width:float) -> void:
	var start:=center+Vector2(x,-3.35)
	var foot:=gate+Vector2(x,0.)
	var end:Vector2=survey.nearest_road(foot).pos
	var road:=end
	var gap:=7.5
	# Land the walk at the zebra when it is within reach, including
	# crossings on a neighbouring segment at a turn.
	for i in crossings.size():
		var p:=crossings[i]
		var d:=p.distance_to(foot)
		if d>=gap:continue
		var shift:=landings[i]-start
		var depth:=shift.dot(landings[i].direction_to(p))
		if depth<2. or absf(shift.x)>depth*1.2:continue
		var projected:=landings[i]+shift*(2.35/depth)
		if not survey.inside_road(projected,8.) or not _clear(start,projected,width*.5):continue
		gap=d
		road=p
		end=projected
	if not _clear(start,end,width*.5):
		end=gate
		road=gate
	if not _clear(start,end,width*.5):return
	survey.pave(start,end,width,0,survey.SERVICE_LINK)
	occupied.append(Vector3(end.x,end.y,width*.5))
	entrances.append(Vector3(start.x,start.y,width*.5))
	gates.walk=PackedVector2Array([road,end,start]) if road!=end else PackedVector2Array([road,start])

func _space(p:Vector2,cut:Vector2,r:float) -> bool:
	for node:Vector2 in junctions:
		if p.distance_to(node)<11.+r:return false
	for i in crossings.size():
		var z:=crossings[i]
		var pair:=Geometry2D.get_closest_points_between_segments(p,cut,z,landings[i])
		if pair[0].distance_to(pair[1])<2.66+r:return false
	for i in occupied.size():
		var other:=occupied[i]
		var start:=entrances[i]
		var pair:=Geometry2D.get_closest_points_between_segments(p,cut,Vector2(other.x,other.y),Vector2(start.x,start.y))
		if pair[0].distance_to(pair[1])<other.z+r+.42:return false
	return true

func _drive(x:float,width:float,side:float) -> bool:
	var r:=width*.5
	var reach:=26.2 if gates.kind=="dealer" else 20.8
	var start:=center+Vector2(x,-3.35)
	# Prefer each lane's straight exit. Move along the frontage in
	# half metres. Outer exits enter the transverse aisle before turning.
	for step in 49:
		for delta:float in [1.,-1.]:
			if step==0 and delta<0.:continue
			var offset:=x+delta*side*.5*step
			if offset*side<0. or absf(offset)>reach-r:continue
			var hit:Dictionary=survey.nearest_road(gate+Vector2(offset,0.))
			if hit.distance>6.25 or absf(hit.direction.x)<.65:continue
			var edge:Array=survey.edges[hit.edge]
			if edge[3] or edge[2]>=5:continue
			var road:Vector2=hit.pos
			var direct:=absf(offset-x)<3.
			var cut:=start if direct else center+Vector2(offset,-6.9)
			if width<4.:
				# Keep the compact throat parallel to both crossings.
				cut.x=road.x-(cut.y-road.y)*hit.direction.y/hit.direction.x
			if not _space(road,cut,r):continue
			if not _clear(cut,road,r):continue
			survey.pave(cut,road,-width,0,survey.SERVICE_LINK)
			occupied.append(Vector3(road.x,road.y,r))
			entrances.append(Vector3(cut.x,cut.y,r))
			var route:=PackedVector2Array([road,cut])
			if not direct:
				route.append(center+Vector2(x,-6.9))
				route.append(start)
			gates.drive=route
			return true
	return false

func build() -> Dictionary:
	match gates.kind:
		"clinic":
			_walk(0.,2.9)
			for side:float in [-1.,1.]:_drive(17.*side,6.2,side)
			# On the shortest blocks a single shared lane fits between
			# the zebras while the two wide parking entrances do not.
			if not gates.has("drive") and not _drive(17.,3.6,1.):_drive(-17.,3.6,-1.)
		"dealer":
			for side:float in [-1.,1.]:_walk(4.73*side,1.83)
			if not _drive(0.,7.4,1.):_drive(0.,7.4,-1.)
		"fuel":
			for side:float in [-1.,1.]:_walk(9.45*side,1.92)
			for side:float in [-1.,1.]:_drive(3.7*side,5.,side)
	return gates
