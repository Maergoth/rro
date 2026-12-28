extends RefCounted
## The street and service room both operate the same hinge. A late or
## unattended guest pushes it open at the last moment and can never get stuck.
var leaf:Node3D
var hold:=0.
var center:=Vector3.ZERO
var fallback:Node3D
var last_open:=0

func bind(node:Node3D) -> void:
	if is_instance_valid(fallback):fallback.queue_free()
	fallback=null
	leaf=node
	hold=.8
	last_open=0

func sync(view,data:Dictionary) -> void:
	if data.layout.has("site"):
		# A custom site can have several open arches and service doors.
		# Never layer the starter restaurant's single leaf over them.
		if is_instance_valid(leaf):bind(null)
		return
	var entry:Dictionary=data.layout.get("entrance",{})
	if not entry.has("edge"):return
	var direction:Vector2={"north":Vector2.UP,"south":Vector2.DOWN,"west":Vector2.LEFT,"east":Vector2.RIGHT}[entry.edge]
	center=Vector3(entry.x+direction.x*.5,0.,entry.y+direction.y*.5)*.5
	var shift:Dictionary=data.get("shift",{})
	if shift.has("hostVisits") and not is_instance_valid(leaf):
		# Direct shift joins, including reconnects, can lack a retained street.
		var front:=preload("res://scripts/restaurant_front.gd").new()
		fallback=front
		view.room.add_child(front)
		front.position=center
		front.rotation.y=atan2(direction.x,direction.y)
		front.build_leaf(0.,0.,1.,"263546")
		leaf=front.leaf
	elif is_instance_valid(fallback):fallback.position=center
	for row in shift.get("hostVisits",[]):
		if row.get("openedAt") and row.openedAt>last_open:
			last_open=int(row.openedAt)
			hold=maxf(hold,5.-maxf(0.,(int(data.serverTime)-last_open)*.001))

func tick(view,delta:float) -> void:
	if not is_instance_valid(leaf):return
	hold=maxf(0.,hold-delta)
	if hold<=0.:
		for row in view.diners.guests.values():
			if row.path.is_empty() or row.sit>0.:continue
			var guest:Vector3=row.actor.position
			if guest.distance_squared_to(center)<.47:
				hold=1.
				break
	leaf.rotation.y=move_toward(leaf.rotation.y,-1.36 if hold>0. else 0.,delta*5.8)
