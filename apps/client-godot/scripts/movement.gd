extends RefCounted

# Mirror the host's 60 Hz solver. The host only receives normalised controls.
# New snapshots replace the base position, then replay any samples in flight.
const HZ := 60
const MAX_PENDING := 3*HZ
const WALL_RADIUS := .4
# Health per second, mirrored from the server's vitals.ts.
const FAST_DRAIN := 10.0 / 3600.0
var map: Dictionary = {}
const STOREY:=3.
const TOP_EDGE:=1.
const BOTTOM_EDGE:=7.
var elevation:=0.

static func _rise(dz:float) -> float:
	return (BOTTOM_EDGE-dz)*STOREY/(BOTTOM_EDGE-TOP_EDGE)

# Matches commercial-walk.ts. Landings are a tile deep at each end.
static func stair_height(flights:Array,target:Vector2,prior:float) -> float:
	var level:=roundf(prior/STOREY)*STOREY
	for flight:Dictionary in flights:
		var bottom:=float(flight.level)*STOREY
		if prior<bottom-.001 or prior>bottom+STOREY+.001:continue
		var dx:=target.x-float(flight.x)
		var dz:=target.y-float(flight.y)
		if dx<=0. or dx>=3. or dz<=TOP_EDGE or dz>=BOTTOM_EDGE:continue
		var h:=bottom+_rise(dz)
		return INF if absf(h-prior)>.20 or dx<.35 or dx>2.65 else h
	return level if absf(prior-level)<.20 else INF

func height_at(target:Vector2) -> float:
	return stair_height(map.stairs,target,elevation) if map.has("stairs") else 0.

func active_map() -> Dictionary:
	if not map.has("upper"):return map
	var level:=roundi(elevation/STOREY)
	return map.upper[level-1] if level>0 and level<=map.upper.size() else map
var position := Vector2.ZERO
var sequence := 0
var confirmed := -1
var pending: Array[Vector2] = []
var resyncing:=false
var energy:=100.
var energy_max:=100.
var pace:=1.
var fast:=false
var exhausted:=false
var zen:=false
# Presentation only. Movement, collision and interaction always use position.
var frame_offset:=Vector2.ZERO
var correction:=Vector2.ZERO

func reconcile(collision: Dictionary, actor: Dictionary) -> void:
	var ack := int(actor.get("moveSeq",0))
	# An older acknowledgement cannot be replayed once its input samples
	# have been retired. Rewinding to it produces a visible backward step.
	if ack<confirmed and not resyncing:return
	confirmed=ack
	var tracking:=not map.is_empty() and not resyncing
	# A rejected segment leaves a gap. Restart from this authoritative
	# presence without replaying or smoothing across the missing inputs.
	if resyncing:
		resyncing=false
		sequence=ack
		fast=false
	var previous:=position+correction
	map = collision
	elevation=float(actor.get("elevation",0.))
	position = Vector2(actor.x,actor.y)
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
	if not frame_offset.is_zero_approx() and _wall_contact(point):point=position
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

# A route can start partway through a step. The closest graph node is
# still ahead when it marks the transition between slope and level floor.
static func landing_turn(start:Vector3,corner:Vector3,next:Vector3) -> bool:
	return not is_equal_approx(start.y,corner.y) and is_equal_approx(corner.y,next.y)

# Public street snapshots omit the employee's movement history. Split the
# interpolated footprint at each landing once per packet, so even a single
# step spanning a whole flight follows both flat sections and the ramp.
static func _stair_bends(points:Array[Vector3],flights:Array,a:Vector3,b:Vector3) -> void:
	if is_equal_approx(a.y,b.y) or is_equal_approx(a.z,b.z):return
	for flight:Dictionary in flights:
		var bottom:=float(flight.level)*STOREY
		var da:=a.z*2.-float(flight.y)
		var db:=b.z*2.-float(flight.y)
		var first:=clampf(da,TOP_EDGE,BOTTOM_EDGE)
		var last:=clampf(db,TOP_EDGE,BOTTOM_EDGE)
		if first==last or (first==da and last==db):continue
		var h1:=bottom+_rise(first)
		var h2:=bottom+_rise(last)
		if absf(a.y-h1)>.001 or absf(b.y-h2)>.001:continue
		# Parallel flights can share these rows. Only bend the segment
		# when both ends of the sloped portion are inside this flight.
		var start:=a.lerp(b,inverse_lerp(da,db,first))
		var end:=a.lerp(b,inverse_lerp(da,db,last))
		var x:=float(flight.x)
		if minf(start.x,end.x)*2.<=x or maxf(start.x,end.x)*2.>=x+3.:continue
		if first!=da:points.append(Vector3(start.x,h1,start.z))
		if last!=db:points.append(Vector3(end.x,h2,end.z))
		return

static func track_player(entry:Dictionary,p:Dictionary,stamp:int,local:bool,flights:Array=[]) -> void:
	var point:=Vector3(p.x*.5,p.get("elevation",0.),p.y*.5)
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
		var next:=Vector3(bend[1]*.5,bend[3] if bend.size()>3 else 0.,bend[2]*.5)
		if last.distance_squared_to(next)>.000001:
			if flights:_stair_bends(points,flights,last,next)
			points.append(next)
			last=next
	if not point.is_equal_approx(last):
		if flights:_stair_bends(points,flights,last,point)
		points.append(point)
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
	if nx!=position.x and allowed(Vector2(nx,position.y)):
		position.x=nx
		if map.has("stairs"):elevation=height_at(position)
	if ny!=position.y and allowed(Vector2(position.x,ny)):
		position.y=ny
		if map.has("stairs"):elevation=height_at(position)
	var travel:=before.distance_to(position)
	if boost and travel>0. and not zen:
		energy=maxf(0.,energy-travel*FAST_DRAIN/speed)

func cell(tile: Vector2i) -> int:
	if tile.x<0 or tile.y<0 or tile.x>=map.width or tile.y>=map.height:return 0
	return int(active_map().cells[tile.y*int(map.width)+tile.x])

# Mirror movement.ts. The gap to a segment includes its rounded end, so
# running diagonally past a doorway can't put an eye inside the jamb.
func _closer(a:float,b:float,c:float,d:float) -> bool:
	var gap:=a*a+b*b
	return gap<WALL_RADIUS*WALL_RADIUS-.00001 and gap<c*c+d*d-.000000001

func _wall_contact(target:Vector2) -> bool:
	for j in range(floori(target.y-WALL_RADIUS),floori(target.y+WALL_RADIUS)+1):
		for i in range(floori(target.x-WALL_RADIUS),floori(target.x+WALL_RADIUS)+1):
			var mask:=cell(Vector2i(i,j))&15
			if not mask:continue
			var dx:=maxf(0.,maxf(i-target.x,target.x-i-1.))
			var dy:=maxf(0.,maxf(j-target.y,target.y-j-1.))
			var ox:=maxf(0.,maxf(i-position.x,position.x-i-1.))
			var oy:=maxf(0.,maxf(j-position.y,position.y-j-1.))
			if mask&1 and _closer(dx,target.y-j,ox,position.y-j):return true
			if mask&2 and _closer(target.x-i-1.,dy,position.x-i-1.,oy):return true
			if mask&4 and _closer(dx,target.y-j-1.,ox,position.y-j-1.):return true
			if mask&8 and _closer(target.x-i,dy,position.x-i,oy):return true
	return false

# Mirror movement.ts. The host supplies the signed tabletop radius, chair
# back distance and outward axes with half widths after the layout bounds.
func _rounded_depth(dx:float,dy:float,clearance:float) -> float:
	return clearance-(sqrt(dx*dx+dy*dy) if dx>0. and dy>0. else maxf(dx,dy))

func _table_depth(box:Array,point:Vector2) -> float:
	var x:float=point.x-(box[0]+box[2])*.5
	var y:float=point.y-(box[1]+box[3])*.5
	# A solid booth has a corner radius in place of a tabletop and chairs.
	if box.size()==5:
		var corner:float=box[4]
		return _rounded_depth(absf(x)-(box[2]-box[0])*.5+corner,absf(y)-(box[3]-box[1])*.5+corner,corner)
	var top:float=box[4]
	var depth:=WALL_RADIUS-top-sqrt(x*x+y*y) if top<0. else _rounded_depth(absf(x)-top,absf(y)-top,WALL_RADIUS)
	for i in range(6,box.size(),3):
		var u:float=box[i]
		var v:float=box[i+1]
		var along:=x*u+y*v
		if along<=0.:continue
		var across:=absf(x*v-y*u)
		depth=maxf(depth,_rounded_depth(along-box[5],across-box[i+2],.2))
	return depth

func allowed(target: Vector2) -> bool:
	var next:=height_at(target)
	if not is_finite(next):return false
	if (next>0. or not map.get("openLot",false)) and (target.x<.35 or target.y<.35 or target.x>float(map.width)-.35 or target.y>float(map.height)-.35):
		if next>0.:return false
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
	if _wall_contact(target):return false
	var person_index:=-1
	for point:Vector2 in map.get("people",[]):
		person_index+=1
		if map.has("personHeights") and absf(map.personHeights[person_index]-elevation)>.7:continue
		var dist:=target.distance_squared_to(point)
		if dist>=.64 or dist>=position.distance_squared_to(point)-.000000001:continue
		var c:=Vector2i(point.floor())
		var other:=cell(c)
		if c.x>a.x and (source&2 or other&8):continue
		if c.x<a.x and (source&8 or other&2):continue
		if c.y>a.y and (source&4 or other&1):continue
		if c.y<a.y and (source&1 or other&4):continue
		return false
	for box in active_map().boxes:
		if target.x>box[0] and target.y>box[1] and target.x<box[2] and target.y<box[3]:
			# Return a table after service without trapping someone inside it.
			if box.size()>4:
				var contact:=_table_depth(box,target)
				if contact>.0005 and contact>_table_depth(box,position):return false
				continue
			var depth:=minf(minf(target.x-box[0],target.y-box[1]),minf(box[2]-target.x,box[3]-target.y))
			var prior:=minf(minf(position.x-box[0],position.y-box[1]),minf(box[2]-position.x,box[3]-position.y))
			if depth>prior:return false
	return true
