extends RefCounted
## Both the GPS and driver follow the same streets. Only the final short stretch
## leaves the public street, to park or to walk across the pavement.
var line:=Curve2D.new()
var turns:=PackedFloat32Array()
var distance:=0.
var length:=0.
var speed:=0.
var slot:Dictionary={}
var heading:=0.
var first_road:=Vector2.ZERO
var lane_normal:=Vector2.ZERO
var departure_angle:=0.
var body_radius:=0.
var axle_angle:=0.
const LANE:=1.7
const Parking=preload("res://scripts/public_parking.gd")

static func target(place:Dictionary,driving:=true,selected:Dictionary={}) -> Vector2:
	var point:=Vector2(place.x,place.z)
	if driving and place.get("kind")!="pin":
		var bay:=selected if selected else Parking.destination(place,false,[])
		if bay:return Parking.entrance(bay)
	if place.get("kind")=="fuel" and not driving:return point+Vector2(-3.7,-10.)
	if place.get("kind")=="pin":
		var grid:=(point/40.).round()*40.
		if absf(grid.x-point.x)<absf(grid.y-point.y):point.x=grid.x
		else:point.y=grid.y
		return point
	return point+Vector2(0.,10.*place.facing)

static func streets(start:Vector2,end:Vector2) -> PackedVector2Array:
	var grid:Vector2=(start/40.).round()*40.
	# Addresses open on east-west roads but pins can be on either axis.
	# Work in a horizontal frame and swap back for vertical departures.
	var swap:=absf(start.x-grid.x)<absf(start.y-grid.y)
	if swap:
		start=Vector2(start.y,start.x)
		grid=Vector2(grid.y,grid.x)
		end=Vector2(end.y,end.x)
	var via:=PackedVector2Array([Vector2(start.x,grid.y)])
	if absf(end.y-roundf(end.y/40.)*40.)>.001:
		via.append(Vector2(end.x,grid.y))
	elif grid.y!=end.y:
		var crossing:=roundf(end.x/40.)*40.
		var other:=crossing+signf(end.x-crossing)*40.
		if absf(other-start.x)+absf(other-end.x)<absf(crossing-start.x)+absf(crossing-end.x):crossing=other
		via.append(Vector2(crossing,grid.y))
		via.append(Vector2(crossing,end.y))
	via.append(end)
	if swap:
		for i in via.size():via[i]=Vector2(via[i].y,via[i].x)
	return via

static func right_lane(path:PackedVector2Array,margin:=LANE) -> PackedVector2Array:
	# Local +X is east, +Y is south. Intersect the offset lanes at each
	# corner before rounding it, so left turns follow the wider arc.
	var lanes:=PackedVector2Array()
	var previous:=Vector2.ZERO
	for i in range(1,path.size()):
		var delta:=path[i]-path[i-1]
		if delta.length()<.05:continue
		var offset:=Vector2(-delta.y,delta.x).normalized()*margin
		var denom:=1.+previous.dot(offset)/(margin*margin)
		var shift:=(previous+offset)/denom if denom>.2 else offset
		lanes.append(path[i-1]+shift)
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
	slot=destination.get("slot",{}).duplicate() if view.driving and destination.get("kind")=="pin" else {}
	if view.driving and not slot:
		slot=Parking.destination(destination,view.bicycle,view.occupied_pumps) if destination.get("kind")=="fuel" else Parking.first(destination)
	var end:=target(destination,view.driving,slot)
	if view.driving and destination.get("kind")=="fuel" and not slot:end=Vector2(destination.x,destination.z-10.)
	if view.driving and not slot and destination.kind=="pin":
		slot=view.street_slot(Vector2(destination.x,destination.z),view.yaw)
		end=target(slot.merged({"kind":"pin"},true))
	if view.driving and destination.kind=="home" and destination.get("mine",false):
		slot=view.garage_slot(destination)
		end.x=slot.x
	var start:Vector2=view.position_2d
	var roads=view.get("roads")
	var path:PackedVector2Array=roads.path(start,end) if roads and roads.cells.x>0 else streets(start,end)
	var via:=PackedVector2Array([start])
	body_radius=0.
	var pull_out:=Vector2.ZERO
	if view.driving:
		first_road=path[0]
		path=right_lane(path)
		if path.size()<2:
			if not slot:slot=view.street_slot(end-Vector2(0.,2.8*destination.facing),view.yaw)
			line.add_point(start)
			length=0.
			heading=view.yaw
			return
		# Pull smoothly away from the curb instead of starting sideways.
		var delta:=path[1]-path[0]
		pull_out=delta.normalized()*minf(3.7,delta.length()*.25)
		var close_stop:=path.size()==2 and delta.length()<10.
		if close_stop:
			# A pin a few centimetres farther down the same curb should not
			# send the car sideways across both lanes before parking.
			var parallel:=start+delta
			path[1]=parallel.lerp(path[1],smoothstep(.5,10.,delta.length()))
			pull_out=delta*.34
		if delta.length()>.05 and start.distance_to(first_road)>LANE+.1 and "car_length" in view and "car_width" in view:
			lane_normal=delta.normalized().orthogonal()
			departure_angle=-Vector2.UP.angle_to(delta)
			body_radius=.47*Vector2(view.car_length,view.car_width).length()
			axle_angle=atan2(view.car_width,view.car_length)
		if not close_stop and delta.length()>7.:
			via.append(path[0]+delta.normalized()*minf(12.,delta.length()*.56))
	elif start.distance_to(path[0])>.05:via.append(path[0])
	for i in range(1,path.size()):
		if path[i].distance_to(via[-1])>.05:via.append(path[i])
	if not view.driving:
		if destination.get("kind")=="fuel":
			via.append(Vector2(end.x,destination.z+7.1))
			via.append(Vector2(destination.x,destination.z+7.1))
		via.append(view.door(destination))
	if via.size()==1:via.append(end)
	line.add_point(start,Vector2.ZERO,pull_out)
	var corners:=PackedVector2Array()
	for i in range(1,via.size()-1):
		var approach:=via[i]-via[i-1]
		var exit:=via[i+1]-via[i]
		var bend:=minf(4.9,minf(approach.length(),exit.length())*.43)
		var a:=approach.normalized()*bend
		var b:=exit.normalized()*bend
		line.add_point(via[i]-a,Vector2.ZERO,a*.61)
		if approach.normalized().dot(exit.normalized())<.98:corners.append(via[i]+(b-a)*.25)
		line.add_point(via[i]+b,-b*.61)
	line.add_point(via[-1])
	length=line.get_baked_length()
	# Find the brake points after baking once. Getting the length inside
	# the turn loop used to re-bake all previous highway curves each time.
	for p in corners:turns.append(line.get_closest_offset(p))
	if view.driving and not slot:
		slot=view.street_slot(end-Vector2(0.,2.8*destination.facing),aim(length))
	heading=curb_heading(start,aim(0.))

func curb_heading(at:Vector2,angle:float) -> float:
	# Pulling across the lane rotates the rear corner toward the curb.
	# Delay that rotation until there is space for the whole body between
	# the lane centre and the road edge, including at short first turns.
	if body_radius<=0.:return angle
	var clearance:=3.99-absf((at-first_road).dot(lane_normal))
	if clearance>=body_radius:return angle
	var yaw_limit:=maxf(0.,asin(maxf(0.,clearance)/body_radius)-axle_angle)
	return departure_angle+clampf(angle_difference(departure_angle,angle),-yaw_limit,yaw_limit)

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
	var next_angle:=lerp_angle(view.yaw,aim(distance),1.-exp(-dt*14.))
	if view.driving and distance<6.:next_angle=curb_heading(view.position_2d,next_angle)
	# A direction change just before a diagonal junction can leave a very
	# short first link. Turn through it without a one-frame camera pivot.
	view.yaw=rotate_toward(view.yaw,next_angle,dt*2.85)
	if view.driving:
		view.speed=speed
		view.car.position=Vector3(view.position_2d.x,0.,view.position_2d.y)
		view.car.rotation.y=view.yaw
	return distance>=length
