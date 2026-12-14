extends "res://scripts/kitchen_games.gd"
## A single dining table. Send the actual drop and brush positions.
const TUB:=Rect2(742,120,180,120)
const STACK:=Vector2(358,228)
const CLOTH:=Color("299995")
const GOLD:=Color("ffcd75")
var spots:Array[Vector2]=[]
var cleared:Dictionary={}
var plates:Array[Vector2]=[]
var banked:Dictionary={}
var held:Dictionary={}
var prebus:=false
var glow:Dictionary={}
var stack:=false
var linen:=false
var moving:=false
var wiping:=false
var cursor:=Vector2.ZERO

func setup(challenge:Dictionary,phase:int) -> void:
	_game=challenge
	_phase=phase
	size=Vector2(960,460)
	clip_contents=true
	set_process(false)
	set_process_input(false)
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	linen=challenge.turnover.spotless
	stack=int(challenge.turnover.covers)>0
	prebus=challenge.turnover.get("prebus",false)
	for i in challenge.turnover.get("piles",[]).size():
		var key:=int(challenge.sequence[i])
		plates.append(Vector2(key%1024,floori(key/1024.)))
	for i in range(plates.size()+int(stack),challenge.sequence.size()):
		var key:=int(challenge.sequence[i])
		spots.append(Vector2(key%1024,floori(key/1024.)))
	instruction="Hold and sweep the cloth across the crumbs at each place."
	if stack:instruction="Drag the plates to the bus tub, then wipe the crumbs."
	if plates:instruction="Sweep up empty plates and drop them in the tub. Then wipe the table."
	if prebus:instruction="Sweep empty plates into the tub. Leave guests with food to finish."
	if linen:instruction="The guests left it spotless. Drag along the center to lay a fresh runner."
	queue_redraw()

func _gui_input(event:InputEvent) -> void:
	if _done:return
	if event is InputEventMouseMotion:
		var prior:=cursor
		cursor=event.position
		if wiping:_sweep(prior,cursor)
		if moving:_collect(prior,cursor)
		if moving or wiping:queue_redraw()
		return
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return
	var prior:=cursor
	cursor=event.position
	if event.pressed:
		if stack:
			_collect(cursor,cursor)
			moving=not held.is_empty() if plates else cursor.distance_to(STACK)<=88
		else:
			wiping=true
			_sweep(cursor,cursor)
	elif moving:
		moving=false
		if TUB.has_point(cursor):
			for i in held:
				banked[i]=true
				_picks.append(held[i])
			if banked.size()==plates.size():
				_picks.append(_packed(cursor))
				stack=false
				if prebus:
					_done=true
					played.emit(_picks.duplicate())
			get_tree().call_group("rro_audio","play_effect","ceramic")
		held.clear()
	elif wiping:
		_sweep(prior,cursor)
		wiping=false
		if cleared.size()==spots.size():
			_done=true
			get_tree().call_group("rro_audio","play_effect","paper")
			played.emit(_picks.duplicate())
	queue_redraw()
	accept_event()

func _radius() -> int:
	return 36 if int(_game.turnover.guests)>6 else 64

func _collect(a:Vector2,b:Vector2) -> void:
	for i in plates.size():
		if held.has(i) or banked.has(i):continue
		var p:=plates[i]
		var hit:=Geometry2D.get_closest_point_to_segment(p,a,b).round() if a!=b else b.round()
		if hit.distance_to(p)>_radius():continue
		held[i]=_packed(hit)
		get_tree().call_group("rro_audio","play_effect","ceramic")

func _packed(point:Vector2) -> int:
	return 1024*roundi(point.y)+roundi(point.x)

func _sweep(a:Vector2,b:Vector2) -> void:
	# Keep fast swipes continuous, even if the cursor crossed the table
	# between frames. Keep only samples that clear a new mark.
	for i in spots.size():
		if cleared.has(i):continue
		var dot:=spots[i]
		var hit:Vector2=Geometry2D.get_closest_point_to_segment(dot,a,b).round() if a!=b else b.round()
		if hit.distance_to(dot)>_game.tolerance:continue
		cleared[i]=true
		if not linen:
			glow[i]=.45
			set_process(true)
		_picks.append(_packed(hit))

func _process(delta:float) -> void:
	for i in glow.keys():
		glow[i]-=delta
		if glow[i]<=0:glow.erase(i)
	if not glow:set_process(false)
	queue_redraw()

func _draw() -> void:
	if _game.is_empty():return
	_box(Rect2(0,0,960,458),ICE,28)
	_box(Rect2(17,21,682,424),Color("8f5033"),44)
	_box(Rect2(17,12,682,424),Color("dc995d"),44,Color("ad613c"),4)
	_box(Rect2(27,22,662,404),Color("eeb478"),35,Color("ffd794"),3)
	for i in range(1,6):
		var h:int=22+i*67
		_line(Vector2(31,h),Vector2(685,h),Color("9a552242"),2)
		_line(Vector2(31,h+2),Vector2(685,h+2),Color("ffda98"),2)
	for i in 26:
		var rng_x:=67+(i*79)%410
		var p:=Vector2(rng_x,41+(i*103)%363)
		_line(p,p+Vector2(48+(i*71)%102,0),Color("ac663724"),3)
	if linen:_runner()
	else:
		for i in spots.size():
			if not cleared.has(i):_crumbs(spots[i],i)
		for i in glow:
			var t:=float(glow[i])/.45
			_oval(spots[i],32,22,Color(1,.97,.79,.31*t))
			var pos:=spots[i]+Vector2(8,-24*(1-t))
			_line(pos-Vector2(7,0)*t,pos+Vector2(7,0)*t,Color.WHITE,2)
			_line(pos-Vector2(0,8)*t,pos+Vector2(0,8)*t,Color.WHITE,2)
	_side()
	if stack and plates:
		_places()
	elif stack:
		if not moving:
			_line(STACK+Vector2(94,0),Vector2(660,228),Color("653d2280"),5)
			_line(Vector2(638,210),Vector2(660,228),Color("653d2280"),5)
			_line(Vector2(638,246),Vector2(660,228),Color("653d2280"),5)
		_plates(cursor if moving else STACK)
	elif wiping and not linen:
		_cloth(cursor)

func _places() -> void:
	var r:=_radius()
	if prebus:
		var n:=int(_game.turnover.guests)
		var top:=ceili(n*.5)
		for i in n:
			if i in _game.turnover.piles:continue
			var row:=top if i<top else n-top
			var place:=Vector2(358+((i%top)-(row-1)*.5)*minf(282,floorf(624./row)),135 if i<top else 321)
			_plate(place,r)
			_oval(place,r*.6,r*.38,Color("88412a"))
			for j in 4:
				_oval(place+Vector2(-r*.48+j*r*.18,-r*.36),r*.16,r*.13,Color("61aa66"))
			for j in 3:
				_oval(place+Vector2(-r*.28+j*r*.29,r*.37),r*.18,r*.15,GOLD)
	for i in plates.size():
		if banked.has(i) or held.has(i):continue
		_plate(plates[i],r)
		_crumbs(plates[i],i)
	if moving:
		for i in mini(held.size(),5):_plate(cursor-Vector2(0,i*7),r)
		_text(Rect2(cursor-Vector2(31,20),Vector2(62,40)),str(held.size()),24,INK)

func _side() -> void:
	_box(Rect2(716,12,232,430),INK,28)
	_text(Rect2(722,30,220,33),"TABLE  "+str(_game.turnover.table),17,GOLD)
	_text(Rect2(722,60,220,45),"Bus tub" if stack else "Fresh linen" if linen else "Wiping cloth",24,PAPER)
	if stack:
		var highlight:=moving and TUB.has_point(cursor)
		_box(TUB,Color("81dcd8") if highlight else Color("76a6bc"),20,PAPER,2)
		_box(TUB.grow(-12),Color("177875") if highlight else Color("396984"),14,Color("255270"),3)
		_box(Rect2(798,125,68,6),INK,3)
		_box(Rect2(798,229,68,6),INK,3)
		_text(TUB,"Drop here",19,PAPER)
		var left:=plates.size()-banked.size() if plates else int(_game.turnover.covers)
		_text(Rect2(722,270,220,32),"%d left to clear"%left,19,PAPER)
		_text(Rect2(722,348,220,38),"Empty plates only" if prebus else "Then wipe the table",16,GOLD)
	elif prebus:
		_text(Rect2(722,165,220,50),"Dishes collected",19,GOLD)
	else:
		if linen:
			_box(Rect2(766,153,132,69),Color("9f4337"),10)
			_box(Rect2(766,146,132,65),Color("e37456"),10)
			for yy in [157,164]:_line(Vector2(766,yy),Vector2(898,yy),Color("fff1d3"),3)
			_box(Rect2(865,139,32,80),Color("f59976"),12)
			_oval(Vector2(881,145),16,7,Color("933f39"))
		else:_cloth(Vector2(832,179),1.62)
		var fraction:=float(cleared.size())/spots.size()
		_text(Rect2(722,261,220,50),"%d%%"%roundi(fraction*100),33,PAPER)
		_box(Rect2(748,321,168,12),Color("285974"),6)
		if fraction>0:_box(Rect2(748,321,168*fraction,12),Color("77dfbe"),6)
		_text(Rect2(722,351,220,40),"Ready" if fraction>=1 else "Lay the runner" if linen else "Wipe the crumbs",17,GOLD)

func _runner() -> void:
	_box(Rect2(79,180,558,96),Color("f8d797"),12,Color("fff1be"),2)
	_line(Vector2(112,228),Vector2(600,228),Color("bb7643"),4)
	for h in [-17,17]:_line(Vector2(581,228+h),Vector2(600,228),Color("bb7643"),4)
	for i in spots.size():
		if not cleared.has(i):continue
		var p:=spots[i]
		draw_rect(Rect2(p-Vector2(26,46),Vector2(52,92)),Color("c85642"))
		for h in [-36,-29,29,36]:draw_rect(Rect2(p+Vector2(-26,h),Vector2(52,3)),Color("fff1d3"))

func _plates(p:Vector2) -> void:
	for i in range(mini(int(_game.turnover.covers),4)):
		_plate(p-Vector2(0,7*i),72)
	_crumbs(p,4)
	_box(Rect2(p-Vector2(64,-43),Vector2(128,33)),SEA,16)
	_text(Rect2(p-Vector2(64,-43),Vector2(128,33)),"Drag to tub",15,PAPER)

func _crumbs(p:Vector2,index:int) -> void:
	if index%5==2:
		draw_arc(p,18,.22,5.5,30,Color("9b472eaa"),5,true)
		draw_arc(p,13,2.,4.5,16,Color("c57646"),2,true)
	for j in 4:
		var center:=p+Vector2.from_angle(index*2.6+j*1.75)*(6+j*3)
		var r:=float(3+(index+j*5)%5)
		_oval(center+Vector2(0,2),r+1,r*.72+1,Color("782e21"))
		_oval(center,r,r*.72,Color("c24922") if (index+j)%3==0 else Color("a96122"))
		_oval(center-Vector2(1,1),r*.6,r*.35,Color("ffe194"))

func _cloth(p:Vector2,k:=1.) -> void:
	draw_set_transform(p,-.19,Vector2.ONE*k)
	_box(Rect2(-38,-24,76,61),Color("153a51a4"),10)
	_box(Rect2(-39,-33,78,65),Color("76dacf"),10,PAPER,2)
	_box(Rect2(-38,-24,72,50),CLOTH,7)
	_box(Rect2(-42,-36,76,50),Color("a0f1e3"),9,PAPER,2)
	for y in [0,6]:_line(Vector2(-38,y),Vector2(30,y),CLOTH,3)
	draw_set_transform(Vector2.ZERO)
