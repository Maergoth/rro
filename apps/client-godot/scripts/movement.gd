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

func reconcile(collision: Dictionary, actor: Dictionary) -> void:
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

func sample(direction: Vector2,quick:=false) -> void:
	sequence+=1
	fast=quick and energy>=.1 and not direction.is_zero_approx()
	var vector:=direction*(1.55 if fast else 1.)
	pending.append(vector)
	step(vector)

func step(direction: Vector2) -> void:
	if not map:return
	if direction.is_zero_approx():
		energy=minf(100.,energy+STANDING_RECOVERY/HZ)
		return
	var before:=position
	var boost:=direction.length()>1.001 and energy>=.1
	var speed:=float(map.speed)*pace*(1.55 if boost else 1.)
	var offset := direction.limit_length(1.) * (speed/HZ)
	var nx := clampf(position.x+offset.x,.35,float(map.width)-.35)
	var ny := clampf(position.y+offset.y,.35,float(map.height)-.35)
	if nx!=position.x and allowed(Vector2(nx,position.y)):position.x=nx
	if ny!=position.y and allowed(Vector2(position.x,ny)):position.y=ny
	var travel:=before.distance_to(position)
	if boost and travel>0.:
		energy=maxf(0.,energy-travel*FAST_DRAIN/speed)
	else:
		energy=minf(100.,energy+(WALKING_RECOVERY if travel>0. else STANDING_RECOVERY)/HZ)

func allowed(target: Vector2) -> bool:
	var a := Vector2i(position.floor())
	var b := Vector2i(target.floor())
	var source := int(map.cells[a.y*int(map.width)+a.x])
	var dest := int(map.cells[b.y*int(map.width)+b.x])
	if dest&16:return false
	if b.x>a.x and (source&2 or dest&8):return false
	if b.x<a.x and (source&8 or dest&2):return false
	if b.y>a.y and (source&4 or dest&1):return false
	if b.y<a.y and (source&1 or dest&4):return false
	for point:Vector2 in map.get("people",[]):
		var dist:=target.distance_squared_to(point)
		if dist>=.64 or dist>=position.distance_squared_to(point)-.000000001:continue
		var c:=Vector2i(point.floor())
		var other:=int(map.cells[c.y*int(map.width)+c.x])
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
