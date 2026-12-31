extends RefCounted
## Follow the same connected road graph as Maps. Only steer and operate the
## pedals. The driver's normal contact solver still owns every metre travelled.
var goal:=Vector2.INF
var points:=PackedVector2Array()
var index:=1
var blocked_time:=0.
var reversing:=false
var finish:=""
var curb_side:=Vector2.ZERO
const Junction=preload("res://scripts/city_junction.gd")
var controls:={}
var flow
const Survey=preload("res://scripts/city_survey.gd")

func review_parking(city) -> bool:
	return curb_side==Vector2.ZERO or not Survey.blocks_frontage(Survey.occupied_curbs(city),points[-1],curb_side)

func add(point:Vector2) -> void:
	if points.is_empty() or points[-1].distance_squared_to(point)>.04:points.append(point)

# At a junction the pin may lie on a bridge, a short turn or the inside
# half of a boulevard. Try the last few streets on the route in order,
# keeping the final walk short. Never designate the travel lane as a bay.
func parking_end(city,route:PackedVector2Array) -> Vector2:
	var survey=city.traffic.survey
	var target:=route[-1]
	var fronts:=Survey.occupied_curbs(city)
	var walked:=0.
	for i in range(route.size()-1,0,-1):
		var a:=route[i-1]
		var b:=route[i]
		if walked>48.:break
		walked+=a.distance_to(b)
		if a.distance_to(b)<.1:continue
		var axis:=a.direction_to(b)
		var outward:Vector2=-axis.orthogonal()*float(city.traffic.side)
		var hit:Dictionary=survey.nearest_road(a.lerp(b,.5))
		if hit.edge<0 or hit.distance>.05:continue
		var bay:Vector2=survey.curb_bay(hit.edge,target,outward,city.car,axis,a,fronts)
		if not bay.is_finite():continue
		curb_side=outward
		route.resize(i+1)
		route[i]=bay-outward*Survey.BAY_OFFSET
		return bay
	return Vector2.INF

func plan(city,stop:Dictionary) -> bool:
	flow=city.traffic
	controls.clear()
	var nav=city.directions
	var start:Vector2=city.car.center
	goal=Vector2(stop.x,stop.z)
	var approach:PackedVector2Array=nav._service_route(goal,true)
	var access:PackedVector2Array=nav._approach(nav._estate(goal),goal)
	var departure:PackedVector2Array=nav._approach(nav._estate(start),start)
	var first:Dictionary=nav._street_hit(departure[0])
	var last:Dictionary=nav._street_hit(approach[0] if approach else access[0])
	var route:PackedVector2Array=nav.streets.route(first,last)
	if route.is_empty():return false
	var curb:=Vector2.INF
	if not approach:
		curb=parking_end(city,route)
		if not curb.is_finite():
			finish="No clear bay near that pin. Choose a nearby stop in Maps."
			return false
	departure.reverse()
	for point in departure:add(point)
	var side:float=city.traffic.side
	# Offset bends as well as straights. The approach and exit points
	# let the steering cut a smooth radius through a junction.
	var forward:=Vector2.ZERO
	for i in range(1,route.size()):
		var a:=route[i-1]
		var b:=route[i]
		var length:=a.distance_to(b)
		if length<.1:continue
		forward=a.direction_to(b)
		var across:Vector2=-forward.orthogonal()*side
		var lane:Vector2=across*city.traffic.LANE
		var trim:=minf(3.,length*.22)
		if i>1 or start.distance_to(a)>7.:add(a+forward*trim+lane)
		if i==route.size()-1 and not approach:
			# End on the shoulder before the pedestrian section of the
			# directions. Never drive through a gate, sign or front door.
			if length>16.:add(b-forward*13.+lane)
			add(curb-forward*minf(3.,length*.24))
			add(curb)
			continue
		add(b-forward*trim+lane)
		if i<route.size()-1:
			var survey=flow.survey
			for edge in survey.streets.get(survey.page(b),[]):
				var link:Array=survey.edges[edge]
				for finish_index in 2:
					if survey.nodes[link[finish_index]].distance_squared_to(b)>.01:continue
					if survey.nodes[link[1-finish_index]].direction_to(b).dot(forward)<.994:continue
					var rule:=Junction.approach(survey,edge,finish_index,flow.side)
					if rule:controls[points.size()-1]=rule
	for point in approach:add(point)
	if points.size()<2 or start.distance_to(points[-1])<2.:return false
	var to_first:=start.direction_to(points[1])
	reversing=city.car.direction().dot(to_first)<-.6 and absf(city.car.speed)<1.
	return true

func advance(car,dt:float) -> Vector3:
	# A moving look-ahead point follows the polyline without skipping
	# parallel streets, loops, or very short survey segments.
	var speed:=absf(float(car.speed))
	var here:Vector2=car.center
	var end:=points.size()-1
	while index<end:
		var incoming:=points[index]-points[index-1]
		if here.distance_to(points[index])>2.1 and incoming.dot(here-points[index])<0.:break
		index+=1
	var distance:=here.distance_to(points[index])
	var look:=clampf(3.2+speed*.48,3.2,9.)
	var aim:=points[index]
	var remaining:=distance
	var limit:=12.5
	var along:=points[index-1].direction_to(aim)
	for next in range(index+1,points.size()):
		if remaining>26.:break
		var direction:=points[next-1].direction_to(points[next])
		if direction.dot(along)<.91:limit=minf(limit,sqrt(10.+maxf(0.,remaining-4.)*11.))
		if remaining<look:aim=points[next-1].move_toward(points[next],look-remaining)
		remaining+=points[next-1].distance_to(points[next])
		along=direction
	if remaining<.85 and speed<.01:
		finish="Arrived. Check the parking space before getting out."
		return Vector3(0,0,1)
	var heading:Vector2=car.direction()
	var relative:=here.direction_to(aim)
	if reversing and (index>1 or distance<1.4 or heading.dot(relative)>-.15):reversing=false
	if reversing:limit=2.6
	elif heading.dot(relative)<.48:limit=minf(limit,2.9)
	var steering:=clampf(7.8*heading.cross(relative)/maxf(2.,here.distance_to(aim)),-1.,1.)
	if heading.dot(relative)<-.92 and not reversing:steering=1. if steering>=0. else -1.
	limit=minf(limit,sqrt(10.*maxf(0.,remaining-.48)))
	# Sample the stopping distance at most once per displayed frame.
	var travel:Vector2=-heading if reversing else heading
	var ahead:=.45+speed*.16+speed*speed/20.
	var check:=minf(1.6,ahead)
	var clear:=true
	while true:
		if not car.free_space(here+travel*check,heading):
			clear=false
			break
		if check>=ahead:break
		check=minf(check+1.6,ahead)
	# Stop on the approach, behind the crossing. A red light is a
	# planned wait and must never time out the driver's assistance.
	var waiting:=false
	if not reversing and controls.has(index):
		var rule:Dictionary=controls[index]
		var gap:float=here.distance_to(rule.center)-rule.line
		if Junction.must_wait(rule.group,flow.time,gap,speed,rule):
			limit=minf(limit,sqrt(12.*maxf(0.,gap-.36)))
			waiting=gap<2.
		elif gap<1.:controls.erase(index)
	if remaining<.85:limit=0.
	if not clear:limit=0.
	blocked_time=blocked_time+dt if speed<.15 and not waiting else 0.
	if blocked_time>6. or here.distance_to(Geometry2D.get_closest_point_to_segment(here,points[index-1],points[index]))>10.:
		finish="Auto paused. Take the wheel to rejoin the route."
		return Vector3(0,0,1)
	return Vector3(steering,limit/7. if reversing else -limit/27.,1. if limit<=0. or speed>limit+.35 else 0.)
