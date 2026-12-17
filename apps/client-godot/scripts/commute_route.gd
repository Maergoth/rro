extends RefCounted
## Both the GPS and driver follow the same grid. Only the final short stretch
## leaves the public street, to park or to walk across the pavement.
var line:=Curve2D.new()
var turns:=PackedFloat32Array()
var distance:=0.
var length:=0.
var speed:=0.
var slot:Dictionary={}
var heading:=0.
const LANE:=1.7

static func streets(start:Vector2,end:Vector2) -> PackedVector2Array:
	var grid:Vector2=(start/40.).round()*40.
	var via:=PackedVector2Array()
	if absf(start.x-grid.x)<absf(start.y-grid.y):
		via.append(Vector2(grid.x,start.y))
		via.append(Vector2(grid.x,end.y))
	else:
		via.append(Vector2(start.x,grid.y))
		if grid.y!=end.y:
			# Aim for a crossing between the two addresses. If both addresses
			# face the same block, use whichever side street is closer.
			var crossing:=roundf(end.x/40.)*40.
			var other:=crossing+signf(end.x-crossing)*40.
			if absf(other-start.x)+absf(other-end.x)<absf(crossing-start.x)+absf(crossing-end.x):crossing=other
			via.append(Vector2(crossing,grid.y))
			via.append(Vector2(crossing,end.y))
	via.append(end)
	return via

static func right_lane(path:PackedVector2Array) -> PackedVector2Array:
	# Local +X is east, +Y is south. Intersect the offset lanes at each
	# corner before rounding it, so left turns follow the wider arc.
	var lanes:=PackedVector2Array()
	var previous:=Vector2.ZERO
	for i in range(1,path.size()):
		var delta:=path[i]-path[i-1]
		if delta.length()<.05:continue
		var offset:=Vector2(-delta.y,delta.x).normalized()*LANE
		lanes.append(path[i-1]+previous+offset)
		previous=offset
	if lanes:lanes.append(path[-1]+previous)
	return lanes

func plan(view) -> void:
	line=Curve2D.new()
	line.bake_interval=.35
	turns.clear()
	distance=0.
	speed=maxf(0.,view.speed)
	var destination:Dictionary=view.destination
	var end:Vector2=view.point(destination)+Vector2(0.,10.*destination.facing)
	slot={}
	if view.driving and destination.kind=="home" and destination.get("mine",false):
		slot=view.garage_slot(destination)
		end.x=slot.x
	var start:Vector2=view.position_2d
	var path:=streets(start,end)
	var via:=PackedVector2Array([start])
	if view.driving:
		path=right_lane(path)
		if path.size()<2:
			if not slot:slot=view.street_slot(end-Vector2(0.,2.8*destination.facing),view.yaw)
			line.add_point(start)
			length=0.
			heading=view.yaw
			return
		# Pull smoothly away from the curb instead of starting sideways.
		var delta:=path[1]-path[0]
		if delta.length()>7.:
			via.append(path[0]+delta.normalized()*minf(12.,delta.length()*.56))
	elif start.distance_to(path[0])>.05:via.append(path[0])
	for i in range(1,path.size()):
		if path[i].distance_to(via[-1])>.05:via.append(path[i])
	if not view.driving:via.append(view.door(destination))
	if via.size()==1:via.append(end)
	var heading_out:Vector2=path[1]-path[0]
	var pull_out:=heading_out.normalized()*minf(3.7,heading_out.length()*.25) if view.driving else Vector2.ZERO
	line.add_point(start,Vector2.ZERO,pull_out)
	for i in range(1,via.size()-1):
		var approach:=via[i]-via[i-1]
		var exit:=via[i+1]-via[i]
		var bend:=minf(4.9,minf(approach.length(),exit.length())*.43)
		var a:=approach.normalized()*bend
		var b:=exit.normalized()*bend
		line.add_point(via[i]-a,Vector2.ZERO,a*.61)
		if approach.dot(exit)<=.01:turns.append(line.get_baked_length()+bend*.8)
		line.add_point(via[i]+b,-b*.61)
	line.add_point(via[-1])
	length=line.get_baked_length()
	if view.driving and not slot:
		slot=view.street_slot(end-Vector2(0.,2.8*destination.facing),aim(length))
	heading=aim(0.)

func aim(at:float) -> float:
	var tangent:=line.sample_baked(minf(length,at+.77))-line.sample_baked(maxf(0.,at-.77))
	return -Vector2.UP.angle_to(tangent) if tangent.length_squared()>.000001 else 0.

func advance(view,dt:float) -> bool:
	if length<.08:return true
	var limit:=4.2 if not view.driving else 7.2 if view.bicycle else 20.
	# Brake ahead of the corner, keep moving through it, then accelerate.
	for corner in turns:
		if corner<distance-3.6:continue
		limit=minf(limit,sqrt(25.+15.*maxf(0.,corner-distance-4.)))
	limit=minf(limit,sqrt(.7+13.*(length-distance)))
	if view.driving:
		limit=view.activity.following_limit(view.position_2d,view.forward(view.yaw),view.car_length,limit)
	speed=move_toward(speed,limit,dt*(6.3 if speed<limit else 11.))
	distance=minf(length,distance+speed*dt)
	view.position_2d=line.sample_baked(distance)
	view.yaw=lerp_angle(view.yaw,aim(distance),1.-exp(-dt*14.))
	if view.driving:
		view.speed=speed
		view.car.position=Vector3(view.position_2d.x,0.,view.position_2d.y)
		view.car.rotation.y=view.yaw
	return distance>=length
