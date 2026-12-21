extends Control
## Counter gestures are local. Send the graded recipe only when both pieces
## are on the pass or the glass has been handed to its actual counter guest.
const UI=preload("res://scripts/atlas_ui.gd")
const Printer=preload("res://scripts/bar_tickets.gd")
const NAVY:=Color("0e2735ed")
const SEA:=Color("0a665f")
const PAPER:=Color("fff5db")
const MINT:=Color("92f0d2")
const GOLD:=Color("ffd178")
const CUP:=1
const TICKET:=2
var face:=UI.font(740)
var work
var held:=-1
var aimed:=false
var cursor:=Vector2.ZERO
var dragging:=0
var staged:=0
var target:=Vector2.ZERO
var glass:=Vector2.ZERO
var ticket:=Vector2.ZERO
var rail:=Rect2()
var guest:=Rect2()
var complete:=false
var destination:=""

func setup(panel) -> void:
	work=panel
	name="CounterGestures"
	mouse_filter=MOUSE_FILTER_IGNORE
	panel.stage.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _local(at:Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse()*at

func _world(at:Vector2) -> Vector2:
	return get_global_transform_with_canvas()*at

func reset() -> void:
	if held>=0:work.camera._stow()
	held=-1
	aimed=false
	dragging=0
	staged=0
	destination=""
	complete=false
	work.camera.carry_glass(Vector2.INF)
	queue_redraw()

func layout() -> void:
	if not work.camera.settled or not work.active:return
	var cam=work.camera
	var base:Vector3=cam.JAR if work.recipe.blendMs else cam.MAT
	target=_local(cam.anchor(base+Vector3.UP*.15))
	glass=_local(cam.anchor(cam.MAT+Vector3.UP*.08))
	ticket=_local(cam.anchor(Printer.SLOT+Vector3.UP*.09))
	var middle:=_local(cam.anchor(Vector3(.445,1.05,-.35)))
	middle.x=clampf(middle.x,482,1116)
	middle.y=clampf(middle.y,196,425)
	rail=Rect2(middle-Vector2(145,54),Vector2(290,108))
	guest=Rect2()
	if not work.training and work.at_counter(work.active):
		var seat:=_local(cam.guest_anchor(work.active))
		if seat.x< -3000:seat=Vector2(495,175)
		seat=seat.clamp(Vector2(471,173),Vector2(1120,665))
		guest=Rect2(seat-Vector2(125,39),Vector2(250,78))
		if guest.intersects(rail.grow(15)) or guest.intersects(Rect2(glass-Vector2(120,110),Vector2(240,220))):
			guest.position=Vector2(350,143)
	complete=not work.training and work._phase()=="done" and not work.failed_measure
	if staged and work._slots()<=0:staged=0
	_place_cup()
	queue_redraw()

func _place_cup() -> void:
	var at:=Vector2.INF
	if dragging==CUP:at=_world(cursor)
	elif staged&CUP:at=_world(rail.get_center()+Vector2(-62,6))
	work.camera.carry_glass(at)

func pick(i:int) -> void:
	held=i
	get_tree().call_group("rro_audio","play_effect","glass_load")
	layout()
	move(get_local_mouse_position())

func move(at:Vector2) -> void:
	cursor=at
	if held>=0:
		var over:=target.distance_to(cursor)<=56.
		if work.pressed>=0:
			if not over:work._up(held)
			return
		aimed=over
		work.camera.carry_bottle(held,_world(at),aimed,work.recipe.blendMs>0)
		work.hint.text="Hold right click to pour" if aimed else "Aim at the "+("blender" if work.recipe.blendMs else "glass")
	elif dragging==CUP:_place_cup()
	queue_redraw()

func handle(event:InputEvent) -> bool:
	if not work.camera.settled or not work.active:return false
	if event is InputEventMouseMotion and (held>=0 or dragging):
		move(_local(event.position))
		return dragging!=0
	if not event is InputEventMouseButton:return false
	var at:=_local(event.position)
	if event.button_index==MOUSE_BUTTON_RIGHT and held>=0:
		if event.pressed:
			move(at)
			if aimed:work._down(held)
			else:work._message("Aim inside the ring before pouring.")
		elif work.pressed>=0:work._up(held)
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT:return false
	if held>=0 and event.pressed:
		work._stop()
		work._controls()
		work._paint()
		return true
	if not complete or work.keep.disabled:return false
	if event.pressed:
		if not (staged&CUP) and glass.distance_to(at)<76.:dragging=CUP
		elif not (staged&TICKET) and ticket.distance_to(at)<70.:dragging=TICKET
		else:return false
		move(at)
		return true
	if not dragging:return false
	var piece:=dragging
	dragging=0
	if piece==CUP and guest.has_area() and guest.has_point(at):
		destination="guest"
	elif rail.has_point(at) and work._slots()>0:
		staged|=piece
		get_tree().call_group("rro_audio","play_effect","glass_load" if piece==CUP else "paper")
		if staged==(CUP|TICKET):destination="pass"
	else:
		work._message("Drop on the drink pass"+(" or the ordering guest." if piece==CUP and guest.has_area() else "."))
	_place_cup()
	queue_redraw()
	if destination:work._keep()
	return true

func _tag(box:Rect2,caption:String,selected:bool=false) -> void:
	draw_style_box(UI.box(SEA if selected else NAVY,MINT if selected else GOLD,11,2),box)
	draw_string(face,box.position+Vector2(0,box.size.y*.5+6),caption,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,17,PAPER)

func _draw() -> void:
	if held>=0:
		var color:=MINT if aimed else GOLD
		draw_circle(target,54,Color(color,.11))
		draw_arc(target,54,0,TAU,52,color,3,true)
		_tag(Rect2(cursor+Vector2(-101,62),Vector2(202,36)),str(work.order[held].label),aimed)
	if not complete or work.keep.disabled:return
	var seat:="%s  ·  Seat %d"%[work.active.tableLabel,int(work.active.seat)]
	if work._slots()>0:
		draw_style_box(UI.box(Color("12353755"),MINT if rail.has_point(cursor) else PAPER,14,2),rail)
		var prompt:="Drink pass   ·   Glass + ticket"
		if staged&CUP:prompt="Drink pass   ·   Add ticket"
		elif staged&TICKET:prompt="Drink pass   ·   Add glass"
		_tag(Rect2(rail.position-Vector2(0,40),Vector2(rail.size.x,38)),prompt,rail.has_point(cursor))
	if guest.has_area():_tag(guest,"Serve  "+seat,dragging==CUP and guest.has_point(cursor))
	for item in [CUP,TICKET]:
		if (staged&item) or item==dragging or (item==TICKET and work._slots()<=0):continue
		var center:=glass if item==CUP else ticket
		draw_arc(center,54,0,TAU,48,GOLD,2,true)
		_tag(Rect2(center+Vector2(-68,57),Vector2(136,34)),"Drag glass" if item==CUP else "Drag ticket")
	if dragging==TICKET or (staged&TICKET):
		var pos:=cursor if dragging else rail.get_center()+Vector2(53.,0.)
		var rect:=Rect2(pos-Vector2(82,41),Vector2(164,82))
		draw_style_box(UI.box(PAPER,Color("d6c3a3"),4,1),rect)
		draw_string(face,pos+Vector2(-77,-15),seat,HORIZONTAL_ALIGNMENT_CENTER,154,16,SEA)
		draw_dashed_line(pos-Vector2(72,6),pos+Vector2(72,-6),SEA,1,5)
		draw_string(face,pos+Vector2(-77,15),str(work.active.label),HORIZONTAL_ALIGNMENT_CENTER,154,15,NAVY)
		for x in 28:draw_line(pos+Vector2(-54+4*x,23),pos+Vector2(-54+4*x,32),NAVY,1+x%3)
