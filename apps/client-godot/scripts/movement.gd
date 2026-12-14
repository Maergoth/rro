extends RefCounted

# Mirror the host's 60 Hz solver. The host only receives normalised controls.
# New snapshots replace the base position, then replay any samples in flight.
const HZ := 60
# Health per second, mirrored from the server's vitals.ts.
const STANDING_RECOVERY := 100.0 / 120.0
const WALKING_RECOVERY := 100.0 / 300.0
const FAST_DRAIN := 0.6
var map: Dictionary = {}
var position := Vector2.ZERO
var sequence := 0
var pending: Array[Vector2] = []
var energy:=100.
var pace:=1.
var fast:=false
var exhausted:=false
# Presentation only. Movement, collision and interaction always use position.
var frame_offset:=Vector2.ZERO
var correction:=Vector2.ZERO

func reconcile(collision: Dictionary, actor: Dictionary) -> void:
	var tracking:=not map.is_empty()
	var previous:=position+correction
	map = collision
	position = Vector2(actor.x,actor.y)
	var ack := int(actor.get("moveSeq",0))
	if ack >= sequence:
		sequence = ack
		pending.clear()
	else:
		var keep := sequence-ack
		if keep < pending.size():pending = pending.slice(pending.size()-keep)
		for vector in pending:step(vector)
	if tracking and previous.distance_squared_to(position)<.45*.45 and allowed(previous):
		correction=previous-position
	else:
		correction=Vector2.ZERO
		frame_offset=Vector2.ZERO

func eye_point(remainder:float,delta:float) -> Vector2:
	# Blend adjacent 60 Hz samples even at 120/144 Hz. Reconciliation only
	# softens small errors in open space, never a warp or a wall crossing.
	var point:=position-frame_offset*(1.-clampf(remainder*HZ,0.,1.))
	if not correction.is_zero_approx():
		correction*=exp(-24.*delta)
		if allowed(point+correction):return point+correction
		correction=Vector2.ZERO
	return point

# A remote walker follows only confirmed bends. Keep the end of the previous
# segment in the queue and use one speed for the full distance to the new
# endpoint. The small reserve absorbs normal variation around a one-second tick.
static func queue_walk(entry:Dictionary,points:Array,stamp:int) -> void:
	var last:=int(entry.get("walk_at",stamp-1000))
	if points.is_empty():
		if entry.path.is_empty():entry.walk_at=stamp
		return
	entry.walk_at=stamp
	entry.path.append_array(points)
	entry.goal=points.back()
	var start:Vector3=entry.actor.position
	var distance:=0.
	for stop:Vector3 in entry.path:
		distance+=start.distance_to(stop)
		start=stop
	if distance>18. or entry.path.size()>96:
		# Re-anchor after a long suspension instead of racing through a stale room.
		entry.actor.position=entry.goal
		entry.path.clear()
		return
	var seconds:=clampf((stamp-last)*.001,.1,1.) if stamp>last else 1.
	entry.walk_speed=clampf(distance/(seconds+.08),.05,3.)

static func track_player(entry:Dictionary,p:Dictionary,stamp:int,local:bool) -> void:
	var point:=Vector3(p.x,0,p.y)*.5
	var sequence_id:=int(p.get("moveSeq",0))
	var previous:=int(entry.get("move_seq",sequence_id))
	entry.move_seq=sequence_id
	if local or p.get("kind")=="guest":
		entry.path.clear()
		entry.goal=point
		return
	var points: Array[Vector3]=[]
	var last:Vector3=entry.goal
	for bend in p.get("movePath",[]):
		if int(bend[0])<=previous or int(bend[0])>=sequence_id:continue
		var next:=Vector3(bend[1],0,bend[2])*.5
		if last.distance_squared_to(next)>.000001:
			points.append(next)
			last=next
	if not point.is_equal_approx(last):points.append(point)
	queue_walk(entry,points,stamp)

static func advance_walk(entry:Dictionary,delta:float) -> float:
	var actor:Node3D=entry.actor
	var facing:float=entry.yaw
	var step:=delta*float(entry.get("walk_speed",1.))
	entry.travelled=0.
	while entry.path and step>0.:
		var offset:Vector3=entry.path[0]-actor.position
		var travel:=minf(step,offset.length())
		if travel>0.:facing=atan2(offset.x,offset.z)
		actor.position=actor.position.move_toward(entry.path[0],travel)
		step-=travel
		entry.travelled+=travel
		if travel>=offset.length():entry.path.pop_front()
	if entry.path.is_empty() and not actor.position.is_equal_approx(entry.goal):
		# Local motion is predicted every frame. It requires no network buffer.
		entry.travelled+=actor.position.distance_to(entry.goal)
		actor.position=entry.goal
	return facing

func sample(direction: Vector2,quick:=false) -> void:
	sequence+=1
	fast=not exhausted and quick and energy>=.1 and not direction.is_zero_approx()
	var vector:=direction*(1.55 if fast else 1.)
	pending.append(vector)
	var before:=position
	step(vector)
	frame_offset=position-before

func step(direction: Vector2) -> void:
	if not map:return
	if direction.is_zero_approx():
		if not exhausted:energy=minf(100.,energy+STANDING_RECOVERY/HZ)
		return
	var before:=position
	var boost:=not exhausted and direction.length()>1.001 and energy>=.1
	var speed:=float(map.speed)*pace*(1.55 if boost else 1.)
	var offset := direction.limit_length(1.) * (speed/HZ)
	var nx := position.x+offset.x
	var ny := position.y+offset.y
	if not map.has("pad"):
		nx=clampf(nx,.35,float(map.width)-.35)
		ny=clampf(ny,.35,float(map.height)-.35)
	if nx!=position.x and allowed(Vector2(nx,position.y)):position.x=nx
	if ny!=position.y and allowed(Vector2(position.x,ny)):position.y=ny
	var travel:=before.distance_to(position)
	if boost and travel>0.:
		energy=maxf(0.,energy-travel*FAST_DRAIN/speed)
	elif not exhausted:
		energy=minf(100.,energy+(WALKING_RECOVERY if travel>0. else STANDING_RECOVERY)/HZ)

func cell(tile: Vector2i) -> int:
	if tile.x<0 or tile.y<0 or tile.x>=map.width or tile.y>=map.height:return 0
	return int(map.cells[tile.y*int(map.width)+tile.x])

func allowed(target: Vector2) -> bool:
	if target.x<.35 or target.y<.35 or target.x>float(map.width)-.35 or target.y>float(map.height)-.35:
		var on_pad:=false
		for bounds in map.get("pad",[]):
			if target.x>=bounds[0] and target.y>=bounds[1] and target.x<=bounds[2] and target.y<=bounds[3]:
				on_pad=true
				break
		if not on_pad:return false
	var a := Vector2i(position.floor())
	var b := Vector2i(target.floor())
	var source := cell(a)
	var dest := cell(b)
	if dest&16:return false
	if b.x>a.x and (source&2 or dest&8):return false
	if b.x<a.x and (source&8 or dest&2):return false
	if b.y>a.y and (source&4 or dest&1):return false
	if b.y<a.y and (source&1 or dest&4):return false
	for point:Vector2 in map.get("people",[]):
		var dist:=target.distance_squared_to(point)
		if dist>=.64 or dist>=position.distance_squared_to(point)-.000000001:continue
		var c:=Vector2i(point.floor())
		var other:=cell(c)
		if c.x>a.x and (source&2 or other&8):continue
		if c.x<a.x and (source&8 or other&2):continue
		if c.y>a.y and (source&4 or other&1):continue
		if c.y<a.y and (source&1 or other&4):continue
		return false
	for box in map.boxes:
		if target.x>box[0] and target.y>box[1] and target.x<box[2] and target.y<box[3]:
			# Return a table after service without trapping someone inside it.
			var depth:=minf(minf(target.x-box[0],target.y-box[1]),minf(box[2]-target.x,box[3]-target.y))
			var prior:=minf(minf(position.x-box[0],position.y-box[1]),minf(box[2]-position.x,box[3]-position.y))
			if depth>prior:return false
	return true
