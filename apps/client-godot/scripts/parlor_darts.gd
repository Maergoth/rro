extends Control
## Three darts per visit. A networked game verifies each release on the server.
const Board=preload("res://scripts/parlor_dartboard.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const SOLO:=Rect2(986,67,86,42)
const PAIR:=Rect2(1078,67,126,42)
const ADVANCE:=Rect2(769,562,433,58)
const RESET:=Rect2(1082,630,120,39)
const LEVEL:=.58
const ZONE:=.04
const AIR_TIME:=.25
const MINT:=Color("8eeaca")
const GOLD:=Color("ffc477")
const INK:=Color("102934")
const SUB:=Color("b3cbc9")
const RED:=Color("ff977f")
enum { AIM, WINDUP, FLIGHT, TURN, BUST, WON }
var watching:=false
var seat:=-1
var names:=["You","Guest"]
var releases:Array=[]
var last_release:Array=[]
var sound
var phase:=AIM
var duo:=false
var turn:=0
var scores:=[301,301]
var darts:=[0,0]
var round_no:=1
var initial:=301
var hits:Array[int]=[]
var points:Array[Vector2]=[]
var clock:=0.
var charge:=0.
var held:=0.
var flight:=0.
var aim:Vector2=Board.CENTER
var target:Vector2=Board.CENTER
var hover:=Vector2.ZERO
var reticle:Vector2=Board.CENTER
var action:=-1
var confirm_time:=0.
var flash:=0.
var route:=""
var sampled:=false
var blend:=1.
var old_aim:Vector2=Board.CENTER
var next_aim:Vector2=Board.CENTER
var old_power:=0.
var next_power:=0.
var regular:=UI.font(620)
var heavy:=UI.font(850)
var title:=UI.font(810,true)
var boxes:={}
var cues:={}

func _ready() -> void:
	size=Vector2(1280,720)
	clip_contents=true
	focus_mode=FOCUS_NONE if watching else FOCUS_ALL
	mouse_filter=MOUSE_FILTER_IGNORE if watching else MOUSE_FILTER_STOP
	var board:=Board.new()
	board.show_behind_parent=true
	add_child(board)
	focus_exited.connect(cancel_throw)
	if sound:
		for cue in ["throw","hit","miss","bust","win"]:cues[cue]=make_cue(cue)

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:cancel_throw()

func set_seat(player:int,read_only:bool,frame:Array) -> void:
	seat=player
	releases.clear()
	focus_mode=FOCUS_NONE
	watching=true
	action=-1
	sampled=false
	flash=0.
	held=0.
	held_by_mouse=false
	aim=Board.CENTER
	reticle=aim
	blend=1.
	restart(seat>=0)
	if frame:accept_state(frame)
	watching=read_only
	mouse_filter=MOUSE_FILTER_IGNORE if watching else MOUSE_FILTER_STOP
	if not watching:
		focus_mode=FOCUS_ALL
		grab_focus()
	queue_redraw()

func cancel_throw() -> void:
	if not watching and phase==WINDUP:
		phase=AIM
		charge=0.

func restart(pair:bool) -> void:
	duo=pair
	turn=0
	scores=[301,301]
	darts=[0,0]
	round_no=1
	begin_turn()

func begin_turn() -> void:
	phase=AIM
	charge=0.
	flight=0.
	hits.clear()
	points.clear()
	initial=scores[turn]
	action=-1
	route=checkout(initial,3)

func advance() -> void:
	if phase==WON:restart(duo)
	elif phase==TURN or phase==BUST:
		if duo:turn=1-turn
		if turn==0:round_no+=1
		begin_turn()

# Shortest playable route. Try the highest triples first, then leave a double.
static func checkout(left:int,count:int) -> String:
	if left<2 or count<1 or left>50+(count-1)*60:return ""
	if left==50:return "Bull"
	if left<=40 and left%2==0:return "D"+str(left>>1)
	for length in range(2,count+1):
		for bed in [220,219,218,217,216,215,214,213,212,211,210,209,208,207,206,205,204,203,202,201,
				20,19,18,17,16,15,14,13,12,11,10,9,8,7,6,5,4,3,2,1,25,125]:
			var tail:=checkout(left-Board.score(bed),length-1)
			if not tail.is_empty():return Board.mark(bed)+"  ›  "+tail
	return ""

func ask_reset(which:int) -> void:
	if seat>=0:return
	if which==action or phase==WON or darts[0]+darts[1]==0:
		restart(duo if which==2 else which==1)
	else:
		action=which
		confirm_time=3.

func _gui_input(event:InputEvent) -> void:
	if watching or phase==FLIGHT or (seat>=0 and (turn!=seat or phase==WON)):return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		hover=event.position
		mouse_default_cursor_shape=CURSOR_CROSS if hover.x<716. else CURSOR_ARROW
		if hover.x<716. and phase<=WINDUP:aim=Board.CENTER+(hover-Board.CENTER).limit_length(304.)
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			cancel_throw()
			action=-1
		if event.button_index!=MOUSE_BUTTON_LEFT:return
		if not event.pressed:
			if held_by_mouse:
				if hover.x<716.:release_dart()
				else:cancel_throw()
		elif phase!=WINDUP:
			grab_focus()
			if SOLO.has_point(hover) and duo:ask_reset(0)
			elif PAIR.has_point(hover) and not duo:ask_reset(1)
			elif RESET.has_point(hover):ask_reset(2)
			elif phase>=TURN and (hover.x<716. or ADVANCE.has_point(hover)):advance()
			elif hover.distance_to(Board.CENTER)<=304.:wind_up(true)
		accept_event()
	elif event is InputEventKey and not event.echo:
		match event.keycode:
			KEY_LEFT,KEY_RIGHT,KEY_DOWN,KEY_UP:pass
			KEY_ENTER, KEY_KP_ENTER:
				if event.pressed:advance()
			KEY_SPACE:
				if event.pressed:
					if phase>=TURN:advance()
					elif phase==AIM:wind_up(false)
				elif not held_by_mouse:release_dart()
			KEY_R:
				if event.pressed and phase!=WINDUP:ask_reset(2)
			_:return
		accept_event()

var held_by_mouse:=false
func wind_up(mouse:bool) -> void:
	action=-1
	phase=WINDUP
	held_by_mouse=mouse
	held=0.
	charge=0.

# Relative drop at the regulation throwing distance, calibrated to a level
# 7.4 m/s throw. The green band represents the player's natural compensation.
static func drop(power:float) -> float:
	var error:=signf(power-LEVEL)*maxf(0.,absf(power-LEVEL)-ZONE)
	var speed:=7.4+error*2.3
	return .5*9.81*2.37*2.37*(1./(speed*speed)-1./(7.4*7.4))*1000.*Board.MM

func release_dart() -> void:
	if phase!=WINDUP:return
	if seat>=0:
		last_release=[roundi(reticle.x*10.),roundi(reticle.y*10.),roundi(charge*1000.)]
		reticle=Vector2(last_release[0],last_release[1])*.1
		charge=last_release[2]*.001
	target=reticle+Vector2.DOWN*drop(charge)
	phase=FLIGHT
	flight=0.
	play("throw",.9+charge*.2)

func land() -> void:
	if seat>=0:releases.append_array(last_release)
	var id:=Board.bed(target)
	hits.append(id)
	points.append(target)
	darts[turn]+=1
	var left:int=scores[turn]-Board.score(id)
	if left<0 or left==1 or (left==0 and (id<100 or id>=200)):
		scores[turn]=initial
		phase=BUST
	else:
		scores[turn]=left
		phase=WON if left==0 else TURN if hits.size()==3 else AIM
	charge=0.
	route=checkout(scores[turn],3-hits.size())
	impact()

func impact() -> void:
	flash=.35
	play("hit" if hits.back() else "miss",1.+.04*hits.size())
	if phase==BUST:play("bust")
	if phase==WON:play("win")

func _process(delta:float) -> void:
	if not is_visible_in_tree():return
	clock+=delta
	if flash>0.:flash=maxf(0.,flash-delta)
	if watching:
		if blend<1.:
			blend=minf(1.,blend+delta*6.)
			reticle=old_aim.lerp(next_aim,blend)
			charge=lerpf(old_power,next_power,blend)
	else:
		if action>=0:
			confirm_time-=delta
			if confirm_time<=0.:action=-1
		if phase<=WINDUP:
			if has_focus():
				var axis:=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
				aim=Board.CENTER+(aim-Board.CENTER+axis*delta*(38. if Input.is_key_pressed(KEY_SHIFT) else 208.)).limit_length(304.)
			reticle=aim+Vector2(5.6*sin(clock*2.3)+1.8*sin(clock*4.7),4.9*sin(clock*3.1)+2.7*cos(clock*2.1))
			if phase==WINDUP:
				held+=delta
				charge=pingpong(held*.93,1.)
	if phase==FLIGHT:
		flight=minf(1.,flight+delta/AIR_TIME)
		if flight>=1. and not watching:land()
	queue_redraw()

func pack_state() -> Array:
	var frame:=[1,phase,int(duo),turn,scores[0],scores[1],initial,round_no,darts[0],darts[1],
		roundi(charge*1000),roundi(flight*1000),roundi(reticle.x*10),roundi(reticle.y*10),roundi(target.x*10),roundi(target.y*10),hits.size()]
	for i in hits.size():frame.append_array([hits[i],roundi(points[i].x*10),roundi(points[i].y*10)])
	return frame

func accept_state(state:Array) -> void:
	if not watching or state.size()<17 or state.size()>26:return
	for x in state:
		if not (x is float or x is int) or not is_finite(x) or absf(x)>1000000 or x!=int(x):return
	if state[0]!=1 or state[1]<AIM or state[1]>WON or state[2]<0 or state[2]>1 or state[3]<0 or state[3]>state[2]:return
	if state[16]<0 or state.size()!=17+3*state[16]:return
	for i in int(state[16]):
		var id:=int(state[17+3*i])
		if not (id==0 or id==25 or id==125 or (id>0 and id<=220 and id%100>=1 and id%100<=20)):return
	var old_phase:=phase
	var old_count:int=darts[0]+darts[1]
	phase=int(state[1])
	duo=bool(state[2])
	turn=int(state[3])
	scores=[clampi(state[4],0,301),clampi(state[5],0,301)]
	initial=clampi(state[6],2,301)
	round_no=clampi(state[7],1,99999)
	darts=[clampi(state[8],0,99999),clampi(state[9],0,99999)]
	next_power=clampf(state[10]*.001,0.,1.)
	flight=clampf(state[11]*.001,0.,1.)
	next_aim=Vector2(state[12],state[13]).clamp(Vector2.ZERO,Vector2(7200,7200))*.1
	target=Vector2(state[14],state[15]).clamp(Vector2(0,-4000),Vector2(7200,12000))*.1
	old_aim=reticle if sampled else next_aim
	old_power=charge if sampled and old_phase==phase else next_power
	blend=0.
	hits.clear()
	points.clear()
	for i in int(state[16]):
		hits.append(int(state[17+3*i]))
		points.append(Vector2(state[18+3*i],state[19+3*i]).clamp(Vector2(0,-4000),Vector2(7200,12000))*.1)
	route=checkout(scores[turn],3-hits.size())
	if sampled:
		if old_phase!=FLIGHT and phase==FLIGHT:play("throw")
		if darts[0]+darts[1]>old_count and not hits.is_empty():impact()
	sampled=true
	queue_redraw()

func play(cue:String,pitch:=1.) -> void:
	if not sound or not cues.has(cue) or not is_inside_tree():return
	var level:float=sound.level("effects",.44*sound.duck)
	if level< -70.:return
	var speaker:=AudioStreamPlayer.new()
	speaker.stream=cues[cue]
	speaker.volume_db=level
	speaker.pitch_scale=pitch
	add_child(speaker)
	speaker.finished.connect(speaker.queue_free)
	speaker.play()

static func make_cue(cue:String) -> AudioStreamWAV:
	var rate:=16000
	var count:=int({"throw":.17,"hit":.13,"miss":.21,"bust":.38,"win":.54}[cue]*rate)
	var data:=PackedByteArray()
	data.resize(count*2)
	for i in count:
		var t:=float(i)/rate
		var noise:=sin(i*239.3+sin(i*142.7)*13.)
		var value:=0.
		match cue:
			"throw":value=(.25*noise+.06*sin(TAU*t*(1020.-t*2400.)))*sin(PI*i/count)
			"hit":value=.61*sin(TAU*t*185.)*exp(-42.*t)+.55*noise*exp(-128.*t)+.18*sin(TAU*t*441.)*exp(-55.*t)
			"miss":value=(.57*sin(TAU*t*108.)+.22*noise)*exp(-26.*t)
			"bust":value=.46*sin(TAU*t*(310.-258.*t))*exp(-8.*t)
			"win":
				for k in 4:
					var age:=t-.075*k
					if age>0.:value+=.44*sin(TAU*age*[392.,493.88,587.33,784.][k])*exp(-13.*age)
		data.encode_s16(i*2,roundi(clampf(value,-1.,1.)*30000.))
	var clip:=AudioStreamWAV.new()
	clip.mix_rate=rate
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.data=data
	return clip

func box(rect:Rect2,tint:Color,edge:=Color.TRANSPARENT,radius:=12,line:=1) -> void:
	var key:=[tint,edge,radius,line]
	if not boxes.has(key):boxes[key]=UI.box(tint,edge,radius,line)
	draw_style_box(boxes[key],rect)

func text(x:float,y:float,width:float,caption:String,pt:int,tint:=UI.PAPER,font:Font=regular) -> void:
	draw_string(font,Vector2(x,y),caption,HORIZONTAL_ALIGNMENT_CENTER,width,pt,tint)

func dart(point:Vector2,tilt:float,extent:float,tint:Color) -> void:
	draw_set_transform(point,tilt,Vector2.ONE*extent)
	draw_line(Vector2.ZERO,Vector2(67,9),Color("040b1488"),6.,true)
	draw_line(Vector2.ZERO,Vector2(23,0),Board.BLACK,3.,true)
	draw_line(Vector2.ZERO,Vector2(23,0),Color("dfedea"),1.3,true)
	draw_line(Vector2(35,0),Vector2(65,0),Board.BLACK,5.,true)
	draw_line(Vector2(35,-.3),Vector2(65,-.3),Color("beb9ac"),2.,true)
	draw_line(Vector2(13,0),Vector2(41,0),Board.BLACK,9.,true)
	draw_line(Vector2(14,0),Vector2(40,0),GOLD,6.5,true)
	for i in range(17,40,4):
		draw_line(Vector2(i,-3.2),Vector2(i,3.2),Color("784025"),1.5,true)
	draw_line(Vector2(14,-1.5),Vector2(40,-1.5),Color("fff9dcad"),1.2,true)
	draw_colored_polygon(PackedVector2Array([Vector2(49,0),Vector2(62,-11),Vector2(74,-8),Vector2(69,0),
		Vector2(74,9),Vector2(62,11)]),Board.BLACK)
	for side in [-1.,1.]:
		draw_colored_polygon(PackedVector2Array([Vector2(50,0),Vector2(62,-9*side),Vector2(72,-7*side),Vector2(68,0)]),
			tint if side>0 else tint.darkened(.29))
		draw_line(Vector2(65,-7*side),Vector2(61,0),UI.PAPER,1.4,true)
	draw_line(Vector2(49,0),Vector2(69,0),Color("fff0ce"),1.7,true)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var tint:=MINT if turn==0 else GOLD
	for i in points.size():
		var point:=points[i]
		var new_hit:=i==points.size()-1 and flash>0.
		if new_hit:draw_arc(point,29.-flash*64.,0.,TAU,48,Color(tint,flash*2.7),2.,true)
		dart(point,-.93+.32*i+(.06*sin(flash*75.)*flash if new_hit else 0.),.9,tint)
	if phase==FLIGHT:
		var f:=1.-(1.-flight)*(1.-flight)
		var origin:=Vector2(554,782)
		dart(origin.lerp(target,f)-Vector2.DOWN*(sin(f*PI)*112.),lerpf(1.12,-.93+.32*hits.size(),f),lerpf(2.1,.9,f),tint)
	elif phase<=WINDUP and (not watching or sampled):
		var color:Color=MINT if phase==WINDUP and absf(charge-LEVEL)<=ZONE else UI.PAPER
		draw_arc(reticle,12.,0.,TAU,40,Board.BLACK,4.,true)
		draw_arc(reticle,12.,0.,TAU,40,color,1.9,true)
		for axis in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_line(reticle+axis*6.,reticle+axis*20.,Board.BLACK,4.,true)
			draw_line(reticle+axis*6.,reticle+axis*20.,color,1.7,true)
		draw_circle(reticle,2.8,Board.BLACK)
		draw_circle(reticle,1.8,color)
	draw_panel(tint)

func draw_panel(tint:Color) -> void:
	box(Rect2(730,38,516,664),Color("0e0f1788"),Color.TRANSPARENT,26)
	box(Rect2(726,28,516,664),INK,Board.BRASS,24,4)
	box(Rect2(737,39,494,642),Color.TRANSPARENT,Color("7a6850"),16)
	text(751,104,132,"301",59,GOLD,title)
	text(874,84,90,"DOUBLE",16,SUB,heavy)
	text(874,104,90,"OUT",16,SUB,heavy)
	for pair in [false,true]:
		var active:bool=pair==duo
		var bounds:=PAIR if pair else SOLO
		if watching or seat>=0:
			if active:text(986,95,218,"2 players" if pair else "Solo",20,tint,heavy)
			continue
		box(bounds,Board.CREAM if active else Color("324953") if bounds.has_point(hover) else INK,Board.CREAM if active else Color("607880"))
		text(bounds.position.x,95,bounds.size.x,("Switch?" if action==int(pair) else "Pass & play" if pair else "Solo"),17,INK if active else SUB,heavy)
	draw_line(Vector2(769,130),Vector2(1202,130),Color("46616a"))
	text(769,163,433,"ROUND %d"%round_no,18,SUB,heavy)
	if duo:
		for i in 2:
			var accent:=MINT if i==0 else GOLD
			var x:=769+222*i
			box(Rect2(x,179,211,135),Color("1a3b43") if turn==i else Color("112531"),accent if turn==i else Color("2c4550"),13,2)
			text(x,208,211,str(names[i]),18,accent,heavy)
			text(x,275,211,str(scores[i]),69,UI.PAPER if turn==i else SUB,heavy)
			text(x,300,211,"%d dart%s"%[darts[i],"" if darts[i]==1 else "s"],16,SUB)
	else:
		text(769,268,433,str(scores[turn]),108,MINT,heavy)
		text(769,304,433,"%d dart%s thrown"%[darts[0],"" if darts[0]==1 else "s"],19,SUB)
	for i in 3:
		var x:=769+148*i
		var on:=i==hits.size() and phase<=FLIGHT
		box(Rect2(x,333,137,70),Color("0c1e2b"),tint if on else Color("3a555e"),11,2)
		if i<hits.size():
			var id:=hits[i]
			text(x,357,137,Board.mark(id),17,SUB)
			text(x,390,137,str(Board.score(id)),31,RED if phase==BUST else tint,heavy)
		else:dart(Vector2(x+36,375),-.22,.91,tint if on else Color("506a76"))
	var hint:="Finish on a double or the bull" if route.is_empty() else "Out    "+route
	var label:="Hold to throw   ·   Release in green"
	if watching:label="Aiming" if phase==AIM else "Drawing back" if phase==WINDUP else "Throwing"
	if phase==TURN:
		hint="%d points this turn"%(initial-scores[turn])
		label="Pass to "+str(names[1-turn]) if duo else "Collect darts"
	elif phase==BUST:
		hint="Bust   ·   Back to %d"%initial
		label="Pass to "+str(names[1-turn]) if duo else "Collect darts"
	elif phase==WON:
		hint=(str(names[turn])+" wins!" if duo else "Checked out!")+"   ·   %d darts"%darts[turn]
		label="Play again"
	var can_pass:=phase>=TURN and not watching and (seat<0 or turn==seat and phase!=WON)
	if phase>=TURN and not can_pass:label="Game over" if phase==WON else "Collecting darts"
	text(752,447,465,hint,22,RED if phase==BUST else tint if phase==WON or route else UI.PAPER,heavy)
	draw_line(Vector2(769,466),Vector2(1202,466),Color("46616a"))
	box(Rect2(769,491,433,18),Color("051721"),Color("50707b"),8)
	box(Rect2(772,494,427,12),Color("be7353"),Color.TRANSPARENT,6)
	draw_rect(Rect2(772+(LEVEL-ZONE)*427,491,ZONE*854.,18),MINT)
	var needle:=772+427*charge
	draw_line(Vector2(needle,484),Vector2(needle,516),Board.BLACK,9.)
	draw_line(Vector2(needle,485),Vector2(needle,515),UI.PAPER,5.)
	text(760,540,55,"Low",17,SUB)
	text(772+427*LEVEL-45,540,90,"Level",17,MINT,heavy)
	text(1153,540,55,"High",17,SUB)
	if can_pass:box(ADVANCE,tint.lightened(.12) if ADVANCE.has_point(hover) else tint)
	text(769,598,433,label,22,INK if can_pass else UI.PAPER,heavy)
	if not watching:
		text(757,655,295,"Mouse or arrows + Space" if action<0 else "Tap again to start over",17,SUB)
		if seat>=0:return
		box(RESET,Color("34525b") if RESET.has_point(hover) else INK,Color("4c6973"),9)
		text(1082,655,120,"Restart?" if action==2 else "Restart",17,RED if action==2 else SUB,heavy)
