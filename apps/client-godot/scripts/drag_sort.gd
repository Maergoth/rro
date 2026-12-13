extends RefCounted
## The receipt maps source positions to destinations. Sorting right-to-left
## or filling the same container twice does not change how it is scored.
var items: Array[int]=[]
var drops: Array[int]=[]
var source_y:=0.
var slots: Array[Rect2]=[]
var dragging:=-1
var over:=-1
var point:=Vector2.ZERO
var next:=0
var keyboard:=false
var loaded:=false

func setup(order: Array,y: float,first_slot: Rect2,spacing: float) -> void:
	items.clear()
	slots.clear()
	drops.clear()
	dragging=-1
	over=-1
	keyboard=false
	next=0
	source_y=y
	for i in order.size():
		items.append(int(order[i]))
		drops.append(-1)
	for i in 3:
		slots.append(Rect2(first_slot.position+Vector2(i*spacing,0),first_slot.size))

func source(i: int) -> Vector2:
	return Vector2(480+(i-(items.size()-1)*.5)*317,source_y)

func hit(p: Vector2) -> int:
	for i in items.size():
		if drops[i]==-1 and p.distance_to(source(i))<81:return i
	return -1

func _move(p: Vector2) -> void:
	point=p
	over=-1
	for i in slots.size():
		if slots[i].has_point(p):
			over=i
			break

func _drop() -> void:
	if over>=0:
		drops[dragging]=over
		next=drops.find(-1)
		loaded=true
	dragging=-1
	over=-1

func handle(event:InputEvent) -> bool:
	loaded=false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		keyboard=false
		if event.pressed:
			dragging=hit(event.position)
			over=-1
		if dragging<0:return false
		_move(event.position)
		if not event.pressed:_drop()
		return true
	if event is InputEventMouseMotion and dragging>=0 and not keyboard:
		if event.button_mask&MOUSE_BUTTON_MASK_LEFT:_move(event.position)
		else:
			dragging=-1
			over=-1
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		# Keyboard operators pick up and place separately, just like a drag.
		if event.is_action_pressed("ui_accept"):
			keyboard=true
			if dragging<0:
				dragging=next
				_move(slots[0].get_center())
			else:_drop()
			return true
		if keyboard and dragging>=0 and (event.is_action_pressed("ui_right") or event.is_action_pressed("ui_left")):
			var shift:=1 if event.is_action_pressed("ui_right") else -1
			_move(slots[posmod(over+shift,3)].get_center())
			return true
	return false
