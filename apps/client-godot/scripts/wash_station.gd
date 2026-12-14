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
var stain_data:Dictionary={}
var hp:Dictionary={}
var contact:Dictionary={}
var scour:=false
var new_stroke:=true
var hp_left:=0
var hp_start:=0
var _phase:=0
var base_radius:=32
var load_items:Array=[]
var wash_together:=false
var brush:=Vector2(-100,-100)
var dragging:=false
var next_sound:=0
var pan_wash:=false
var surface: String=""
var surface_name: String=""
var marks: Array[Vector2]=[]

func setup(challenge: Dictionary, phase: int) -> void:
	super.setup(challenge,phase)
	pan_wash=challenge.get("panWash",false)
	surface=str(challenge.get("surface","")).get_slice(":",0)
	surface_name=challenge.get("surfaceName","Work surface")
	radius=int(challenge.scrubRadius)
	_phase=phase
	base_radius=radius
	load_items=challenge.get("washLoad",[])
	wash_together=challenge.get("washTogether",false)
	remaining.clear()
	stain_data=challenge.get("stains",{})
	hp={}
	contact={}
	scour=false
	new_stroke=true
	hp_start=0
	for code in _sequence:
		var dot:=unpack_dot(code)
		if stain_data:
			hp[dot]=int(stain_data.hp[remaining.size()])
			hp_start+=int(hp[dot])
		remaining.append(dot)
	hp_left=hp_start
	marks.clear()
	if surface:
		# Decorate existing contact points. A mark vanishes on the exact
		# stroke that clears it from the receipt, including partial wipes.
		for point in remaining:
			if not marks.any(func(p):return point.distance_to(p)<64):marks.append(point)
	instruction="Drag the sponge over the food until the plate is clean." if _kind=="scrub" else "Drag the mop through every puddle to dry the floor."
	if pan_wash:instruction="Scrub the seared bits out of the pan. The rack can’t remove them."
	if stain_data:instruction="Sweep across the food. Scrub faded stains again or switch to the scouring pad."
	if surface:
		instruction="Drag the sponge over every stain on the %s."%surface_name.to_lower()
		if surface=="floor":instruction="Sweep the mop across the footprints and tracked-in dirt."
	if load_items:
		instruction="Wash all three pieces before sorting." if wash_together else "Drag across the food. Scrub faded marks again or use the scouring pad."
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_ALL
	if not mouse_exited.is_connected(_leave_surface):mouse_exited.connect(_leave_surface)

static func unpack_dot(code: int) -> Vector2:
	return Vector2(code%512,code>>9)

func _leave_surface() -> void:
	dragging=false
	brush=Vector2(-100,-100)

func _gui_input(event: InputEvent) -> void:
	if _done:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and stain_data and Rect2(600,323,336,96).has_point(event.position):
			scour=event.position.x>=768
			radius=base_radius-(11 if scour else 0)
			dragging=false
			queue_redraw()
			accept_event()
			return
		new_stroke=true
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
		if event.keycode==KEY_SPACE and not event.echo:new_stroke=true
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
	if not stain_data.is_empty():
		if new_stroke:contact.clear()
		var changed:=false
		var exited:=false
		for i in range(before-1,-1,-1):
			var spot:=remaining[i]
			if p.distance_squared_to(spot)>radius*radius:
				if contact.erase(spot):exited=true
				continue
			if contact.has(spot):continue
			var impact:=int(stain_data.scour if scour else stain_data.power)
			hp_left-=mini(hp[spot],impact)
			hp[spot]-=impact
			if not changed:_effects.append({"p":ORIGIN+spot,"time":_time})
			changed=true
			if hp[spot]>0:contact[spot]=true
			else:remaining.remove_at(i)
		if not changed and not exited:return
		_inputs.append(int(p.y)*512+int(p.x)+(1<<18 if new_stroke else 0)+(1<<19 if scour else 0))
		new_stroke=false
		if changed and Time.get_ticks_msec()>=next_sound:
			get_tree().call_group("rro_audio","play_effect","sponge")
			next_sound=Time.get_ticks_msec()+130
		if remaining.is_empty():_finish()
		return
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
	var dish:=_kind=="scrub" and surface!="floor"
	_tiles()
	if load_items:
		_round(Rect2(50,18,450,417),Color("385869"),25)
		for line in 20:
			draw_line(Vector2(61,32+line*20),Vector2(490,32+line*20),Color("57798c"),6,true)
		for i in load_items.size():
			var pos:Vector2=ORIGIN+[Vector2(125,117),Vector2(326,140),Vector2(220,328)][i]
			var type:=int(load_items[i])
			if type==0:
				draw_circle(pos,87,INK)
				draw_circle(pos,83,PAPER)
				draw_arc(pos,70,0,TAU,48,Color("f5a84c"),3.,true)
			elif type==1:
				draw_circle(pos+Vector2(65,0),36,Color("a8e6df"))
				draw_circle(pos+Vector2(65,0),22,INK)
				_round(Rect2(pos-Vector2(68,64),Vector2(136,128)),Color("77c8bd"),24,INK)
				_oval(pos-Vector2(0,50),59,14,PAPER)
			else:
				draw_line(pos-Vector2(0,36),pos+Vector2(0,69),Color("acd0ea"),18,true)
				_oval(pos-Vector2(0,40),35,49,PAPER)
				_oval(pos-Vector2(0,40),28,42,Color("93b2c2"))
			if not wash_together:
				if i>_phase:draw_circle(pos,94,Color("385869aa"),true,-1,true)
				elif i<_phase or _done:
					var tick:=pos+Vector2(57,47)
					draw_circle(tick,20,SEA,true,-1,true)
					draw_line(tick+Vector2(-9,0),tick+Vector2(-2,7),PAPER,4,true)
					draw_line(tick+Vector2(-2,7),tick+Vector2(10,-7),PAPER,4,true)
				else:draw_arc(pos,94,0,TAU,56,MINT,4,true)
	elif surface:_work_area()
	elif dish:_plate()
	else:_floor_tiles()
	var paint: Color=SAUCE[_variant] if dish else SPILL[_variant]
	if surface=="floor":paint=Color("855434")
	if surface=="drinks":paint=Color("d95c88")
	if surface=="chairs":paint=Color("ffd051")
	if surface=="host":paint=Color("71452c")
	if surface in ["sink","restroom"]:paint=Color("35847f")
	for mark in remaining:
		var tint:Color=paint
		if stain_data:
			if int(hp[mark])<80:tint.a=.23
			elif hp[mark]>100:tint=tint.darkened(.34)
		_stain(ORIGIN+mark,tint,dish)
	for mark in marks:
		if remaining.has(mark):_detail_mark(ORIGIN+mark)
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

# The marks in the server challenge all fit inside the central 330 × 330
# square. Keep the drain, hardware and clean props well outside it.
func _work_area() -> void:
	match surface:
		"floor":
			_floor_tiles()
			_round(Rect2(0,0,560,26),INK,7)
			_round(Rect2(4,4,552,9),Color("cedde4"),4)
			for i in 11:draw_line(Vector2(19+i*52,15),Vector2(19+i*52,24),SHADOW,5)
		"chairs":
			for x in [49,456]:
				_round(Rect2(x,8,55,431),Color("975734"),16,INK,4)
				_round(Rect2(x+10,16,12,403),Color("e3a86c"),6)
			_round(Rect2(35,30,490,425),Color("7f2936"),65,INK,5)
			_round(Rect2(44,34,472,397),Color("db675d"),60,Color("ffd1a8"),4)
			_round(Rect2(57,44,446,377),Color("b94c55"),51,Color("7f2936"),3)
			for i in 22:
				for y in [55,408]:
					draw_line(Vector2(109+i*16,y),Vector2(118+i*16,y),Color("ffbc92"),2,true)
		"prep","host":
			var wood:=Color("ffd298") if surface=="prep" else Color("945c3c")
			_round(Rect2(5,13,550,440),wood.darkened(.33),29,INK,4)
			_round(Rect2(5,9,550,427),wood,29,INK,4)
			for i in 17:
				var x:=27+i*31
				draw_line(Vector2(x,14),Vector2(x,427),Color("68331811"),17)
				draw_line(Vector2(x+4,28+i*19),Vector2(x+4,85+i*19),Color("ffeed743"),3,true)
			_round(Rect2(25,27,510,390),Color.TRANSPARENT,18,wood.darkened(.22),4)
			if surface=="prep":
				_round(Rect2(48,129,31,190),INK,16)
				_round(Rect2(51,136,25,181),Color("9fdbdb"),13)
			else:
				_round(Rect2(43,62,54,117),PAPER,7,INK)
				for i in 7:draw_line(Vector2(52,84+11*i),Vector2(86,84+11*i),SHADOW,4)
				for r in [43,36,25,10]:
					var color: Color=INK if r==43 or r==10 else PEACH if r==25 else Color("de9929")
					draw_circle(Vector2(486,86),r,color,true,-1,true)
				draw_arc(Vector2(486,86),28,3.4,4.6,12,PAPER,4,true)
		"grill":
			_round(Rect2(2,2,556,456),Color("27334a"),25,INK,4)
			for i in 18:
				var x:=17+i*29
				_round(Rect2(x,18,17,424),Color("4d5868"),8,Color("0e2332"),3)
				draw_line(Vector2(x+5,24),Vector2(x+5,436),Color("8596a8"),2,true)
		_:
			_steel_counter()

func _steel_counter() -> void:
	_round(Rect2(3,3,554,454),Color("7899a6"),30,INK,3)
	_round(Rect2(12,10,536,427),Color("dce8ee"),23,PAPER,4)
	if surface in ["sink","restroom"]:
		_round(Rect2(25,25,510,397),Color("aacbd4"),42,Color("7b9faa"),6)
		var drain:=Vector2(481,229)
		draw_circle(drain,35,INK,true,-1,true)
		draw_circle(drain,31,Color("dce8ee"),true,-1,true)
		for i in 8:draw_circle(drain+Vector2.from_angle(i*TAU/8)*19,5,INK,true,-1,true)
		draw_circle(drain,6,INK,true,-1,true)
	elif surface=="drinks":
		_round(Rect2(26,24,508,398),Color("2e5165"),22,INK,4)
		for x in 19:
			for y in 15:
				var dot_pos:=Vector2(46+26*x,40+26*y)
				draw_circle(dot_pos,6,Color("426680"),true,-1,true)
		for p in [Vector2(82,81),Vector2(482,361)]:
			draw_circle(p,40,Color("75b2c4"),true,-1,true)
			draw_circle(p,32,Color("41607b"),true,-1,true)
			draw_arc(p,38,0,TAU,38,PAPER,4,true)
			draw_arc(p,26,3.6,4.8,12,GLINT,4,true)
	else:
		_round(Rect2(32,21,496,22),INK,6)
		_round(Rect2(39,23,482,9),Color("a3bbc5"),3)
		for x in [47,458]:
			_round(Rect2(x,33,60,93),PAPER,5,Color("7b9faa"))
			for i in 6:draw_line(Vector2(x+9,54+11*i),Vector2(x+50,54+11*i),SHADOW,4)
			_round(Rect2(x+10,18,40,20),PEACH,5,INK)

func _plate() -> void:
	_round(Rect2(14,12,532,436),Color("67959c"),54,INK,3)
	_round(Rect2(24,21,512,415),Color("82bdc4"),48,Color("cce5e5"),4)
	for i in 24:
		var p:=Vector2(55+450*(i%2)+sin(i*32.)*19,61+fposmod(i*53-_time*8,339))
		draw_circle(p,4+i%6,Color("d6ffff9a"))
		draw_circle(p-Vector2(2,2),2,GLINT)
	draw_circle(CENTER+Vector2(4,7),209,SHADOW,true,-1,true)
	if pan_wash:
		for side in [-1,1]:
			var x: float=CENTER.x+side*213
			_round(Rect2(x-31,CENTER.y-48,62,96),Color("354256"),19,INK,4)
			_round(Rect2(x-16,CENTER.y-33,32,66),Color("82bdc4"),11,INK,4)
		draw_circle(CENTER,206,Color("202d40"),true,-1,true)
		draw_arc(CENTER,201,PI,TAU,90,Color("aabec4"),5,true)
		draw_arc(CENTER,201,0,PI,90,Color("596884"),5,true)
		draw_circle(CENTER,187,Color("455267"),true,-1,true)
		draw_circle(CENTER,167,Color("354256"),true,-1,true)
		draw_arc(CENTER,167,.6,2.67,64,Color("596884"),4,true)
		for side in [-1,1]:
			for y in [-24,24]:
				var pin:=CENTER+Vector2(side*178,y)
				draw_circle(pin,7,INK,true,-1,true)
				draw_circle(pin-Vector2(1,1),5,Color("b5c7cf"),true,-1,true)
		return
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

func _detail_mark(p: Vector2) -> void:
	match surface:
		"floor":
			draw_set_transform(p,sin(p.x)*.5)
			for i in 5:
				_round(Rect2(-9,-20+5*i,18,4),Color("522e1a"),2)
			_round(Rect2(-8,10,16,11),Color("522e1a"),4)
			draw_set_transform(Vector2.ZERO,0)
		"host":
			for i in 5:draw_arc(p,4+i*3,1.4,6.1,24,Color("f2c891"),1.6,true)
		"drinks":
			draw_arc(p,21,0,TAU,40,Color("922f60"),5,true)
			draw_arc(p,19,.5,3.9,24,Color("ffd5e1"),2,true)
		"sink","restroom":
			for j in 3:
				var q:=p+Vector2.from_angle(j*2.1)*10
				draw_arc(q,5+j,0,TAU,18,Color("8edcc6"),2,true)
				draw_circle(q-Vector2(2,2),2,PAPER)
		"prep","chairs":
			for j in 5:
				var q:=p+Vector2.from_angle(j*2.3)*15
				_oval(q,3+j%3,5,Color("62843b") if surface=="prep" else Color("ad591f"))
				_oval(q-Vector2(1,2),2,2,Color("ffe6ab"))

func _stain(p: Vector2, paint: Color, dish: bool) -> void:
	var rot:=fposmod(p.x*13+p.y,TAU)
	var r:=9+fposmod(p.x*3+p.y,4)
	if not dish:r+=1
	if surface in ["drinks","host","chairs","floor"]:r*=.63
	var base:=paint.lightened(.025*fposmod(p.x,3))
	draw_circle(p,r,base,true,-1,true)
	# Highlights and crumbs are anchored, so they never move during a stroke.
	if paint.a<.8 or int(p.x+p.y)%4:return
	draw_arc(p,r*.68,3.45,4.5,8,Color("fff2cdac"),2,true)
	draw_circle(p+Vector2.from_angle(rot)*r*1.45,2,base,true,-1,true)
	if dish and surface not in ["host","drinks","sink","restroom"]:
		_oval(p+Vector2(3,4),3,2,Color("f2bc62"))
		_oval(p-Vector2(2,0),2,3,Color("768541"))

func _tool(p: Vector2, factor: float, dish: bool) -> void:
	draw_set_transform(p,-.27,Vector2.ONE*factor)
	if dish and scour:
		_oval(Vector2.ZERO,31,24,INK)
		_oval(Vector2(0,-3),28,21,Color("869da9"))
		for i in 17:
			var loop:=Vector2(sin(i*4.7)*17,cos(i*2.94)*11-4)
			draw_arc(loop,8+i%5,0.,TAU,14,PAPER if i%2 else Color("465e76"),2,true)
	elif dish:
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
	if hp_start:portion=1.-float(hp_left)/hp_start
	_round(Rect2(588,18,360,424),Color("ecf7f8"),32)
	_oval(Vector2(768,151),85,10,SHADOW)
	_tool(Vector2(768,99+sin(_time*2)*3),1.65,dish)
	var subject:=surface_name if surface else "Pan" if pan_wash else "Plate" if dish else "Floor"
	if load_items:subject="Wash the rack" if wash_together else ["Plate","Cup","Spoon"][int(load_items[_phase])]
	_label(subject,588,212,360,26 if subject.length()<20 else 20,INK,true)
	_label("%d%% clean"%(100 if _done else floori(100*portion)),588,267,360,37,SEA,true)
	_round(Rect2(628,291,280,16),Color("bfdde0"),8)
	if portion>0:_round(Rect2(628,291,280*portion,16),SEA,8)
	if stain_data:
		for i in 2:
			var chosen:bool=(i==1)==scour
			var x:=603+168*i
			_round(Rect2(x,327,160,86),SEA if chosen else Color("d4e8ee"),18)
			_label("Scour" if i else "Sponge",x,361,160,20,PAPER if chosen else INK,true)
			_label("Stuck food" if i else "Wide strokes",x,391,160,16,PAPER if chosen else SEA)
		return
	var state: String="Ready!" if _done else "Drag to scrub" if dish else "Drag to mop"
	_label(state,588,363,360,21,INK)
	_label("",588,401,360,17,SEA)
