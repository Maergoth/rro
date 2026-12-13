extends "res://scripts/service_games.gd"
## Local sponge strokes, one bounded coverage receipt for the whole surface.
## Coordinates use the same logical 460 by 440 canvas at every display scale.
const ORIGIN:=Vector2(50,10)
const CENTER:=Vector2(280,230)
const FIELD:=Rect2(0,0,460,440)
const SAUCE:=[Color("bf552b"),Color("dc8c20"),Color("8c5033")]
const SPILL:=[Color("a65831"),Color("c13765"),Color("278eb9")]
var remaining: Array[Vector2]=[]
var radius:=32
var brush:=Vector2(-100,-100)
var dragging:=false
var next_sound:=0

func setup(challenge: Dictionary, phase: int) -> void:
	super.setup(challenge,phase)
	radius=int(challenge.scrubRadius)
	remaining.clear()
	for code in _sequence:remaining.append(unpack_dot(code))
	instruction="Drag the sponge over the food until the plate is clean." if _kind=="scrub" else "Drag the mop through every puddle to dry the floor."
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_ALL
	mouse_exited.connect(_leave_surface)

static func unpack_dot(code: int) -> Vector2:
	return Vector2(code%512,code>>9)

func _leave_surface() -> void:
	dragging=false
	brush=Vector2(-100,-100)

func _gui_input(event: InputEvent) -> void:
	if _done:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		dragging=event.pressed
		brush=event.position-ORIGIN
		if dragging:_wipe(brush)
		accept_event()
	elif event is InputEventMouseMotion:
		dragging=dragging and (event.button_mask&MOUSE_BUTTON_MASK_LEFT)!=0
		_move_brush(event.position-ORIGIN,dragging)
	elif event is InputEventKey and event.pressed:
		if event.keycode not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_SPACE]:return
		accept_event()
		if not FIELD.has_point(brush):brush=FIELD.size*.5
		var direction: Vector2={KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_UP:Vector2.UP,KEY_DOWN:Vector2.DOWN}.get(event.keycode,Vector2.ZERO)
		_move_brush((brush+direction*18).clamp(Vector2.ZERO,FIELD.size-Vector2.ONE),true)

func _move_brush(p: Vector2, wiping: bool) -> void:
	var old:=brush
	brush=p
	if not wiping:return
	# Interpolate fast swipes so the path is independent of mouse report rate.
	var count:=clampi(ceili(old.distance_to(p)/6.0),1,160)
	for i in range(1,count+1):
		_wipe(old.lerp(p,float(i)/count))
		if _done:break

func _wipe(point: Vector2) -> void:
	var p:=point.round()
	if _done or not FIELD.has_point(p):return
	var before:=remaining.size()
	for i in range(before-1,-1,-1):
		var dot_pos:=remaining[i]
		if p.distance_squared_to(dot_pos)>radius*radius:continue
		if before==remaining.size() or (before-remaining.size())%6==0:
			_effects.append({"p":ORIGIN+dot_pos,"time":_time})
		remaining.remove_at(i)
	if before==remaining.size():return
	# No idle frames, motion packets or client-supplied elapsed time.
	_inputs.append(int(p.y)*512+int(p.x))
	if Time.get_ticks_msec()>=next_sound:
		get_tree().call_group("rro_audio","play_effect","sponge" if _kind=="scrub" else "splash")
		next_sound=Time.get_ticks_msec()+130
	if remaining.is_empty():_finish()

func _draw() -> void:
	var dish:=_kind=="scrub"
	_tiles()
	if dish:_plate()
	else:_floor_tiles()
	var paint: Color=SAUCE[_variant] if dish else SPILL[_variant]
	for mark in remaining:
		_stain(ORIGIN+mark,paint,dish)
	for fx in _effects:
		var f:=clampf((_time-float(fx.time))/.44,0.,1.)
		for j in 4:
			var q: Vector2=fx.p+Vector2.from_angle(j*1.57+fx.p.x)*f*27-Vector2(0,21*f)
			draw_circle(q,(1.-f)*9,Color("77d3dce3"),true,-1,true)
			draw_circle(q-Vector2.ONE*(1.-f)*2,(1.-f)*4,PAPER,true,-1,true)
		_spark(fx.p,11*(1-f),SEA)
	var active:=FIELD.has_point(brush) and not _done
	if active:
		var point:=ORIGIN+brush
		draw_circle(point,radius,Color("00b2b42b"),true,-1,true)
		draw_arc(point,radius,0,TAU,64,INK,4,true)
		draw_arc(point,radius,0,TAU,64,Color("99f5ea"),2,true)
		if dragging:
			for i in 12:
				var t:=fposmod(_time*2.8+i*.37,1.)
				var dir:=Vector2.from_angle(i*2.4)
				var drop:=point+dir*radius*(.68+.54*t)
				draw_line(drop-dir*(6-5*t),drop,Color(.82,1.,1.,1.-t),3,true)
		_tool(point,radius/50.,dish)
	_progress(dish)

func _plate() -> void:
	_round(Rect2(14,12,532,436),Color("67959c"),54,INK,3)
	_round(Rect2(24,21,512,415),Color("82bdc4"),48,Color("cce5e5"),4)
	for i in 24:
		var p:=Vector2(55+450*(i%2)+sin(i*32.)*19,61+fposmod(i*53-_time*8,339))
		draw_circle(p,4+i%6,Color("d6ffff9a"))
		draw_circle(p-Vector2(2,2),2,GLINT)
	draw_circle(CENTER+Vector2(4,7),209,SHADOW,true,-1,true)
	draw_circle(CENTER,207,PAPER,true,-1,true)
	draw_arc(CENTER,194,0,TAU,112,SEA,5,true)
	draw_arc(CENTER,186,0,TAU,112,Color("e7b150"),2,true)
	draw_circle(CENTER,166,ICE,true,-1,true)
	draw_arc(CENTER,165,PI,TAU,72,SHADOW,5,true)
	draw_circle(CENTER+Vector2(0,4),158,PAPER,true,-1,true)
	for i in 16:
		_spark(CENTER+Vector2.from_angle(i*TAU/16)*176,5,SEA)

func _floor_tiles() -> void:
	_round(Rect2(0,0,560,460),Color("81a6ae"),23)
	for y in 5:
		for x in 6:
			var p:=Vector2(5+92*x,5+91*y)
			_round(Rect2(p,Vector2(89,87)),Color("e1f0ed") if (x+y)%2 else Color("c0dadd"),8)
			draw_line(p+Vector2(11,8),p+Vector2(73,8),GLINT,3,true)

func _stain(p: Vector2, paint: Color, dish: bool) -> void:
	var rot:=fposmod(p.x*13+p.y,TAU)
	var r:=9+fposmod(p.x*3+p.y,4)
	if not dish:r+=1
	var base:=paint.lightened(.025*fposmod(p.x,3))
	draw_circle(p,r,base,true,-1,true)
	# Highlights and crumbs are anchored, so they never move during a stroke.
	if int(p.x+p.y)%4:return
	draw_arc(p,r*.68,3.45,4.5,8,Color("fff2cdac"),2,true)
	draw_circle(p+Vector2.from_angle(rot)*r*1.45,2,base,true,-1,true)
	if dish:
		_oval(p+Vector2(3,4),3,2,Color("f2bc62"))
		_oval(p-Vector2(2,0),2,3,Color("768541"))

func _tool(p: Vector2, factor: float, dish: bool) -> void:
	draw_set_transform(p,-.27,Vector2.ONE*factor)
	if dish:
		_round(Rect2(-37,-16,74,43),SEA,12,INK,2)
		_round(Rect2(-37,-24,74,40),Color("ffd456"),12,INK,2)
		for j in 9:
			draw_circle(Vector2(-28+7*j,-6+sin(j*5.)*10),2+j%2,Color("da9e14"),true,-1,true)
		for j in 5:
			var q:=Vector2(9+j*6,-18+sin(j*4.)*9)
			draw_circle(q,6+j%3*2,Color("99dfe7"),true,-1,true)
			draw_circle(q-Vector2(2,2),2,PAPER)
	else:
		for j in 11:
			draw_line(Vector2(-30+j*6,0),Vector2(-35+j*7,26+sin(j*11.)*5),PAPER,6,true)
		_round(Rect2(-4,-57,8,60),Color("ffbe4e"),4,INK)
		_round(Rect2(-36,-12,72,17),SEA,6,INK)
	draw_set_transform(Vector2.ZERO,0)

func _progress(dish: bool) -> void:
	var portion:=1.-float(remaining.size())/_sequence.size()
	_round(Rect2(588,18,360,424),Color("ecf7f8"),32)
	_oval(Vector2(768,151),85,10,SHADOW)
	_tool(Vector2(768,99+sin(_time*2)*3),1.65,dish)
	_label("Plate" if dish else "Floor",588,212,360,26,INK,true)
	_label("%d%% clean"%(100 if _done else floori(100*portion)),588,267,360,37,SEA,true)
	_round(Rect2(628,291,280,16),Color("bfdde0"),8)
	if portion>0:_round(Rect2(628,291,280*portion,16),SEA,8)
	var state: String="Ready!" if _done else "Drag to scrub" if dish else "Drag to mop"
	_label(state,588,363,360,21,INK)
	_label("Deep Scrub   ·   Rank %d"%roundi((radius-32)/8.) if radius>32 else "Any order",588,401,360,17,SEA)
