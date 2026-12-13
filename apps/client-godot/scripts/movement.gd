extends RefCounted

# Mirror the host's 60 Hz solver. The host only receives normalised controls.
# New snapshots replace the base position, then replay any samples in flight.
const HZ := 60
var map: Dictionary = {}
var position := Vector2.ZERO
var sequence := 0
var pending: Array[Vector2] = []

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

func sample(direction: Vector2) -> void:
	sequence+=1
	pending.append(direction)
	step(direction)

func step(direction: Vector2) -> void:
	if not map or direction.is_zero_approx():return
	var offset := direction.limit_length(1.) * (float(map.speed)/HZ)
	var nx := clampf(position.x+offset.x,.35,float(map.width)-.35)
	var ny := clampf(position.y+offset.y,.35,float(map.height)-.35)
	if nx!=position.x and allowed(Vector2(nx,position.y)):position.x=nx
	if ny!=position.y and allowed(Vector2(position.x,ny)):position.y=ny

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
	for box in map.boxes:
		if target.x>box[0] and target.y>box[1] and target.x<box[2] and target.y<box[3]:return false
	return true
