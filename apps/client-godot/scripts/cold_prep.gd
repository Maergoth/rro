extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## One batch on the bench. All measurements stay local until the cook sends it.
signal cancelled
signal finished(grams:Array,turns:float)
const UI=preload("res://scripts/atlas_ui.gd")
const SIZE:=Vector2(822,502)
const CENTER:=Vector2(598,243)
const RADIUS:=157.
const INK:=Color("113f4b")
const SEA:=Color("0b777b")
var side_id:String
var recipe:Dictionary
var goals:Array[int]=[]
var amounts:Array[float]=[]
var colors:Array[Color]=[]
var target:=0
var turns:=0.
var choices:Array=[]
var send:Button
var held:=-1
var dispensing:=0.
var dragging:=false
var cursor:=Vector2.ZERO
var sweep:=0.
var prior_turns:=0.
var rotation_offset:=0.
var font:=UI.font(720)

func setup(side:Dictionary,count:int) -> void:
	side_id=side.sideId
	recipe=side.prep
	target=int(recipe.turns)+count-1
	UI.text(self,Rect2(25,8,650,49),"%s  × %d"%[side.label,count],25,UI.PAPER,770)
	var back:=UI.button(self,Rect2(706,13,92,37),"Back",cancelled.emit,16)
	UI.skin(back,INK,Color("579897"),SEA,15)
	for i in recipe.ingredients.size():
		var part:Dictionary=recipe.ingredients[i]
		goals.append(int(part.grams)*count)
		colors.append(Color(part.color))
		amounts.append(0.)
		var bin:=UI.button(self,_bin(i),"",_start.bind(i))
		bin.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
		bin.tooltip_text="Hold to add "+str(part.label)
		UI.skin(bin,Color.TRANSPARENT,Color.TRANSPARENT,Color("bfffe515"),12)
		bin.add_theme_stylebox_override("pressed",UI.box(Color("fff5c517"),UI.GOLD,12,2))
		bin.button_up.connect(_stop)
		choices.append(bin)
	send=UI.button(self,Rect2(616,442,181,43),"Send to pass",_finish,18)
	UI.skin(send,SEA,UI.MINT,Color("138c83"),16)
	send.disabled=true
	var reset:=UI.button(self,Rect2(463,442,141,43),"Start over",_reset,16)
	UI.skin(reset,INK,Color("579897"),SEA,16)
	choices.append_array([send,reset,back])
	set_process(false)

func _bin(i:int) -> Rect2:
	var step:float=369./recipe.ingredients.size()
	return Rect2(22,62+step*i,353,step-8)

func _reset() -> void:
	amounts.fill(0.)
	turns=0.
	rotation_offset=0.
	send.disabled=true
	_stop()

func _start(i:int) -> void:
	if dragging:return
	held=i
	dispensing=0.
	get_tree().call_group("rro_audio","play_effect","paper")
	set_process(true)
	queue_redraw()

func _stop() -> void:
	held=-1
	dragging=false
	set_process(false)
	queue_redraw()

func _input(event:InputEvent) -> void:
	# E on a focused well is sent by the floor picker as a pressed signal.
	if held>=0 and event is InputEventKey and not event.pressed and Bindings.code(event)==KEY_E:_stop()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_stop()

func _process(delta:float) -> void:
	if held<0:return
	# A pinch and a full scoop dispense at different rates. A frame hitch
	# cannot dump an entire well into the bowl.
	var dt:=minf(.06,delta)
	dispensing+=dt
	var goal:=float(goals[held])
	var rate:=goal/(.59+.092*sqrt(goal))
	amounts[held]=minf(goal*3.,amounts[held]+rate*dt)
	if amounts[held]>=goal*3.:_stop()
	queue_redraw()

func _complete() -> bool:
	for amount in amounts:
		if roundi(amount)<1:return false
	return true

func _gui_input(event:InputEvent) -> void:
	if not event is InputEventMouse:return
	var p:Vector2=event.position-CENTER
	var inside:=p.length()<RADIUS+8. and _complete()
	mouse_default_cursor_shape=CURSOR_DRAG if inside else CURSOR_ARROW
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if not event.pressed:_stop()
		elif inside and held<0:
			dragging=true
			prior_turns=turns
			sweep=0.
			cursor=p
			queue_redraw()
		accept_event()
	elif dragging and event is InputEventMouseMotion:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			_stop()
			return
		# Ignore cuts across the middle, jumps and tiny circles. Retracing
		# the same arc in one stroke can't farm turns or undo overmixing.
		if inside and p.length()>42. and cursor.length()>42. and cursor.length()<RADIUS+8.:
			var step:=cursor.angle_to(p)
			if absf(step)<PI*.5:
				sweep+=step
				rotation_offset+=step
				var before:=floori(turns)
				turns=clampf(snappedf(prior_turns+absf(sweep)/TAU,.0001),turns,100.)
				if floori(turns)>before:get_tree().call_group("rro_audio","play_effect","ceramic")
				send.disabled=turns<.25
		cursor=p
		queue_redraw()
		accept_event()

func _finish() -> void:
	if turns<.25 or not _complete() or send.disabled:return
	send.disabled=true
	var grams:Array[int]=[]
	for amount in amounts:grams.append(roundi(amount))
	finished.emit(grams,turns)

func _piece(i:int,p:Vector2,angle:float,r:float,tone:float) -> void:
	var c:=colors[i].lightened(tone)
	# Keep the antialias fringe one canvas pixel wide even on the larger leaves.
	draw_set_transform(p,angle)
	match recipe.ingredients[i].shape:
		"leaf":
			var leaf:=PackedVector2Array([Vector2(-1.24,0),Vector2(-.57,-.59),Vector2(-.04,-.51),
				Vector2(.33,-.78),Vector2(.85,-.64),Vector2(.9,-.48),Vector2(1.21,-.26),Vector2(1.18,.23),
				Vector2(.73,.67),Vector2(.33,.54),Vector2(-.33,.69)])
			leaf=Transform2D(0.,Vector2.ONE*r,0.,Vector2.ZERO)*leaf
			draw_colored_polygon(leaf,c.darkened(.19))
			draw_colored_polygon(leaf.slice(0,8),c)
			draw_line(Vector2(-1.22,0)*r,Vector2(.89,.06)*r,c.lightened(.47),r*.1,true)
			for s in [-1.,1.]:
				draw_line(Vector2(-.1,0)*r,Vector2(.43,s*.45)*r,c.lightened(.31),r*.065,true)
		"shred":
			draw_line(Vector2(-r,0),Vector2(r,0),c.darkened(.21),.38*r,true)
			draw_line(Vector2(-r,-.075*r),Vector2(r,-.075*r),c,.24*r,true)
		"slice":
			draw_circle(Vector2.ZERO,r,c.darkened(.32),true,-1.,true)
			draw_circle(Vector2.ZERO,.85*r,c,true,-1.,true)
			for j in 3:draw_circle(Vector2.from_angle(j*TAU/3.)*.44*r,.115*r,c.lightened(.56))
		"dressing":
			draw_circle(Vector2.ZERO,r,c,true,-1.,true)
			draw_arc(Vector2.ZERO,.78*r,3.2,4.5,7,c.lightened(.45),.12*r,true)
		_:
			draw_rect(Rect2(-.8*r,-.77*r,1.6*r,1.72*r),c.darkened(.29))
			draw_rect(Rect2(-.8*r,-.77*r,1.6*r,1.37*r),c)
			draw_line(Vector2(-.63,-.58)*r,Vector2(.5,-.58)*r,c.lightened(.42),.13*r,true)
			draw_circle(Vector2(.35,.14)*r,r*.12,c.darkened(.14))
	draw_set_transform(Vector2.ZERO)

func _draw_well(i:int) -> void:
	var b:=_bin(i)
	var center:=b.position+Vector2(58,b.size.y*.5)
	draw_style_box(UI.box(Color("165168") if held==i else Color("113e53"),Color("356476"),12),b)
	draw_style_box(UI.box(Color("4d6570"),Color("becbca"),10,4),Rect2(center-Vector2(46,33),Vector2(92,66)))
	for j in 15:
		var at:=Vector2((j%5-2)*14.,(floori(j*.2)-1)*14.)
		_piece(i,center+at,1.47*j,10.+sin(j*5.),.055+.064*sin(j*2.1))
	var x:=b.position.x+120.
	var y:=center.y
	var amount:=roundi(amounts[i])
	draw_string(font,Vector2(x,y-7),recipe.ingredients[i].label,HORIZONTAL_ALIGNMENT_LEFT,213,18,UI.PAPER)
	draw_string(font,Vector2(x,y+19),"%d / %d g"%[amount,goals[i]],HORIZONTAL_ALIGNMENT_LEFT,120,15,UI.MINT)
	var meter:=Vector2(x+102.,y+9.)
	draw_rect(Rect2(meter,Vector2(112,9)),Color("062a3b"))
	var fill:=amounts[i]/goals[i]
	draw_rect(Rect2(meter,Vector2(minf(112,fill*86.),9)),UI.MINT if fill<=1.05 else Color("ff9a63"))
	draw_rect(Rect2(meter+Vector2(82,-4),Vector2(8,17)),Color("ffd17360"))
	draw_line(meter+Vector2(86,-4),meter+Vector2(86,13),UI.GOLD,2.)

func _draw_bowl() -> void:
	draw_style_box(UI.box(Color("c78247"),Color("925727"),20,3),Rect2(393,62,405,361))
	for j in 12:
		var y:=80.+29.*j
		draw_line(Vector2(398,y),Vector2(793,y),Color("86462250"),2.)
		var x:=402.+posmod(37*j,325)
		draw_line(Vector2(x,y+7),Vector2(x+56,y+7),Color("ffda9a60"),2.)
	draw_circle(CENTER+Vector2(2,7),RADIUS+7,Color("60271072"),true,-1.,true)
	draw_circle(CENTER,RADIUS+7,Color("fff5d9"),true,-1.,true)
	draw_circle(CENTER,RADIUS,Color("176069"),false,3.,true)
	draw_circle(CENTER,RADIUS-7,Color("b6ccc8"),true,-1.,true)
	draw_circle(CENTER+Vector2(0,5),RADIUS-14,Color("e6ede4"),true,-1.,true)
	var mixed:=smoothstep(0.,float(target),turns)
	for i in amounts.size():
		var large:=int(recipe.ingredients[i].grams)>=50
		var fill:=minf(1.45,amounts[i]/goals[i])
		var radius:=21. if large else 12.
		if recipe.ingredients[i].shape=="dressing" and not large:radius=6.5
		var start:=Vector2.from_angle(i*TAU/amounts.size())*(40. if large else 62.)
		for j in ceili(fill*(39. if large else 18.)):
			var angle:=2.4*j+1.17*i+rotation_offset*(.65+.085*sin(j*.78))
			var spread:=(j*17+i*11)%37/37.
			var p:=start.rotated(rotation_offset)*(1.-mixed)+Vector2.from_angle(angle)*sqrt(spread)*lerpf(76. if large else 43.,114.,mixed)
			_piece(i,CENTER+p.limit_length(115),angle*.76,radius*(1.+.15*cos(j)),.04+.074*sin(j*1.7))
	if held>=0:
		for j in 3:
			var a:=fposmod(dispensing*2.1+j/3.,1.)
			var pos:=_bin(held).get_center().lerp(CENTER,a)+Vector2.UP*(54.*sin(PI*a))
			_piece(held,pos,a*5.,9.,.12)
	if dragging:
		var tip:=CENTER+cursor.limit_length(RADIUS-25.)
		var end:=tip+Vector2(80,94)
		draw_line(tip,end,Color("563c29"),15.,true)
		draw_circle(end,7.5,Color("563c29"),true,-1.,true)
		draw_line(tip,end,Color("e5b573"),10.,true)
		draw_circle(end,5.,Color("e5b573"),true,-1.,true)
		draw_circle(tip,18.,Color("87512d"),true,-1.,true)
		draw_circle(tip,15.,Color("d09a54"),true,-1.,true)
		draw_circle(tip,11.,Color("a36535"),true,-1.,true)
	if _complete():
		var arc:=minf(1.,turns/target)*TAU
		draw_arc(CENTER,RADIUS,-PI*.5,-PI*.5+arc,88,UI.GOLD if turns>target+.2 else SEA.lightened(.45),7.,true)

func _draw() -> void:
	if not recipe:return
	for i in amounts.size():_draw_well(i)
	_draw_bowl()
	var caption:="Drag around the bowl" if _complete() else "Hold to portion"
	draw_string(font,Vector2(26,470),caption,HORIZONTAL_ALIGNMENT_LEFT,222,17,UI.PAPER)
	draw_string(font,Vector2(253,470),"%.1f / %d turns"%[turns,target],HORIZONTAL_ALIGNMENT_LEFT,187,17,UI.MINT)
