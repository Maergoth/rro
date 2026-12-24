extends RefCounted
## All motion is measured in the well's local metres. The two stacked capsules
## follow bar_well's labelled cylinder and its much narrower pour spout.
const SHAPES:=[Vector3(.043,.161,.044),Vector3(.18,.291,.019)]
const BREAK_SPEED:=2.6
const STEP:=.012
var rack:=PackedVector3Array()
var contact:=-1
var point:=Vector3.ZERO
var broken:=false
var _last_move:=0

func setup(model:Node3D) -> void:
	rack.clear()
	for i in 7:
		var bottle:=model.get_node_or_null("Bottle"+str(i)) as Node3D
		if not bottle:break
		rack.append(bottle.position)
	reset()

func reset() -> void:
	contact=-1
	broken=false
	_last_move=Time.get_ticks_usec()

func _touch(index:int,pose:Transform3D,prior:Transform3D,rate:float,latched:int) -> bool:
	var top:=pose.origin+pose.basis.y*.31
	var bounds:=AABB(pose.origin,Vector3.ZERO).expand(top).grow(.089)
	for other in rack.size():
		if index==other:continue
		var base:=rack[other]
		if base.x<bounds.position.x or base.x>bounds.end.x or base.z<bounds.position.z or base.z>bounds.end.z:continue
		if base.y>bounds.end.y or base.y+.31<bounds.position.y:continue
		for a:Vector3 in SHAPES:
			for b:Vector3 in SHAPES:
				var pair:=Geometry3D.get_closest_points_between_segments(
					pose.origin+pose.basis.y*a.x,pose.origin+pose.basis.y*a.y,
					base+Vector3.UP*b.x,base+Vector3.UP*b.y)
				var offset:=pair[1]-pair[0]
				if offset.length_squared()>=pow(a.z+b.z,2):continue
				var normal:=offset.normalized()
				point=pair[0]+normal*a.z
				var height:=(pair[0]-pose.origin).dot(pose.basis.y)
				var displacement:=pair[0]-(prior.origin+prior.basis.y*height)
				# Sliding a bottle along its neighbour and pushing an existing
				# contact are harmless. Only an incoming normal impact counts.
				broken=latched!=other and displacement.dot(normal)*rate>=BREAK_SPEED
				contact=other
				return true
	return false

func move(index:int,start:Transform3D,goal:Transform3D,hand_distance:float) -> Transform3D:
	if start.is_equal_approx(goal):return goal
	var now:=Time.get_ticks_usec()
	var dt:=maxf(.008,(now-_last_move)*.000001)
	_last_move=now
	var latched:=contact
	contact=-1
	# The pouring lane is in front of the row. No narrow-phase queries
	# there, even with a high polling rate or a fast sweep across the well.
	if rack.is_empty() or minf(start.origin.z,goal.origin.z)>rack[0].z+.09:return goal
	# Include angular travel of the tip. Even a single event that jumps
	# across a whole bottle cannot tunnel through the neck.
	var travel:=start.origin.distance_to(goal.origin)+.31*start.basis.y.angle_to(goal.basis.y)
	var steps:=maxi(1,ceili(travel/STEP))
	var rate:=steps*minf(1./dt,hand_distance/maxf(.001,travel*dt))
	var prior:=start
	for step in steps:
		var pose:=start.interpolate_with(goal,(step+1.)/steps)
		if _touch(index,pose,prior,rate,latched):return prior
		prior=pose
	return goal
