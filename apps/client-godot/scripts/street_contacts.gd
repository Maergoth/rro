extends RefCounted
## Narrow phase for one local vehicle. Traffic follows the map's cardinal
## axes. Test the two road axes and both player axes to clear tight corners.
var half_length:float
var half_width:float
var facing:Vector2
var reach:Vector2
var at:Vector2
var previous:Vector2
var obstacle_speed:=0.
var last_hit:=-2000
var recoil:=0.

func touches(center:Vector2,half:Vector2) -> bool:
	var v:=center-at
	var axis:=facing.abs()
	return absf(v.x)<reach.x+half.x and absf(v.y)<reach.y+half.y and \
		absf(v.dot(facing))<half_length+half.dot(axis) and \
		absf(v.cross(facing))<half_width+half.dot(Vector2(axis.y,axis.x))

func group(actors:Array[Dictionary],walking:bool) -> bool:
	for other in actors:
		if not other.node.visible:continue
		var p:Vector2=other.point
		if p.distance_squared_to(at)>49.:continue
		var dir:Vector2=other.dir
		var half:=Vector2(.25,.25) if walking else (dir.abs()*float(other.length)+dir.orthogonal().abs()*float(other.width))*.49
		if not touches(p,half):continue
		# A moving peer may have drifted into contact between frames.
		# Always allow a retreat, even from a stopped pedestrian.
		if (p-at).dot(at-previous)<0.:continue
		obstacle_speed=dir.dot(facing)*float(other.speed)
		return true
	return false

func contact(view,next:Vector2,angle:float,spawning:=false) -> String:
	obstacle_speed=0.
	# A test-drive handoff crosses the curb in one step. There is no
	# retreat direction yet, so reject even traffic approaching from behind.
	previous=next if spawning else view.position_2d
	at=next
	half_length=view.car_length*.48
	half_width=view.car_width*.48
	facing=view.forward(angle)
	reach=facing.abs()*half_length+facing.orthogonal().abs()*half_width
	var bounds:=Rect2(Vector2.ZERO,view.extent)
	var vehicle:=Rect2(at-reach,reach*2.)
	if not bounds.grow(view.ROAD_HALF-.1).encloses(vehicle):
		# Only an owned car can sink and be recovered offshore.
		if spawning or view.bicycle or not view.roads or not view.vehicle_id or (view.dealer and view.dealer.seated) or not bounds.grow(16.).encloses(vehicle):
			return "District boundary"
	var start:=Vector2i(((at-reach)/view.BLOCK).floor())
	var end:=Vector2i(((at+reach)/view.BLOCK).floor())
	for x in range(start.x,end.x+1):
		for z in range(start.y,end.y+1):
			var key:=Vector2i(x,z)
			var block=view.batches.get(key)
			if not block:
				if x<0 or z<0 or x*view.BLOCK>=view.extent.x or z*view.BLOCK>=view.extent.y:continue
				return "Street loading"
			for box:Rect2 in block.solids:
				if touches(box.get_center(),box.size*.5):return "Obstacle"
			if block.dealer_lot:
				for box:Rect2 in block.dealer_lot.bounds.values():
					if touches(box.get_center(),box.size*.5):return "Parked car"
	if group(view.activity.cars,false):return "Vehicle"
	if group(view.activity.customers.cars,false):return "Parked car"
	if group(view.activity.walkers,true):return "Pedestrian"
	return ""

func stop(view,what:String) -> void:
	var velocity:float=view.speed
	view.speed=0.
	if what in ["District boundary","Street loading"]:
		view.hud.tell(what)
		return
	var mph:=mini(80,roundi(absf(velocity-obstacle_speed)*2.23694))
	var now:=Time.get_ticks_msec()
	if now-last_hit<1800 or absf(velocity)<.45:return
	last_hit=now
	var strength:=clampf(mph/60.,.06,1.)
	recoil=signf(velocity)*strength
	view.sound_drive.impact(strength)
	view.hud.tell(what+"   ·   "+str(mph)+" mph impact")
	if mph>=4 and not view.bicycle and not (view.dealer and view.dealer.seated):
		view.garage_request.emit({"action":"impact","sku":view.vehicle_id,"mph":mph})

func jolt(lens:Camera3D,delta:float) -> void:
	if is_zero_approx(recoil):return
	lens.position-=lens.basis.z*recoil*.105
	lens.rotate_object_local(Vector3.RIGHT,-recoil*.05)
	recoil=move_toward(recoil,0.,delta*4.4)
