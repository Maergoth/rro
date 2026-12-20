extends Control
## Stroke packets start the local solver. A settled packet reconciles a
## close collision or pocket that resolved differently on another device.
const Rack=preload("res://scripts/parlor_rack.gd")
const Felt=preload("res://scripts/parlor_felt.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const FRAME:=Rect2(0,0,1280,720)
const FORMAT:=Rect2(826,9,94,36)
const MODE:=Rect2(930,9,148,36)
const RESET:=Rect2(1088,9,116,36)
const RULES:=Rect2(1214,9,42,36)
const NO:=Rect2(422,393,204,45)
const YES:=Rect2(654,393,204,45)
const AGAIN:=Rect2(538,393,204,45)
const COLORS:=["fff7d9","f6b623","256bcf","ea4640","8553c8","f87928","2aaa68","9d3348","23283b","ffd158",
	"256bcf","ea4640","8553c8","f87928","2aaa68","9d3348"]
const CREAM:=Color("fff1cd")
const GOLD:=Color("ffc071")
const MINT:=Color("87e4bd")
const WARN:=Color("ff9886")
const INK:=Color("0c212a")
const TIME:=.16
enum Dialog {NONE, RESTART, SWITCH, HOW, CHANGE}
var table:=Rack.new()
var names:=["You","Guest"]
var stroke:Dictionary={}
var stroke_start_ms:=0
var shared_stroke:=false
var wait_for_result:=false
var replaying:=false
var catch_up:=0
var sound
var seat:=-1
var watching:=false:
	set(value):
		watching=value
		mouse_filter=MOUSE_FILTER_IGNORE if value else MOUSE_FILTER_STOP
		if value:cancel()
		queue_redraw()
var dialog:=Dialog.NONE
var axis:=Vector2.RIGHT
var pointer:=Vector2.ZERO
var anchor:=Vector2.ZERO
var pulling:=false
var from_cue:=false
var charging:=false
var power:=0.
var preview:=Vector2.ZERO
var label:=UI.font(780)
var body:=UI.font(620)
var title:=UI.font(800,true)
var start:=PackedVector2Array()
var tangent:=PackedVector2Array()
var goal:=PackedVector2Array()
var clock:=TIME
var ready_state:=false
var volume:=[0.,0.,0.,0.]
var players:Array[AudioStreamPlayer]=[]
static var sounds:Array[AudioStreamWAV]=[]

func _ready() -> void:
	clip_contents=true
	focus_mode=FOCUS_ALL if not watching else FOCUS_NONE
	var felt:=Felt.new()
	felt.table=table
	felt.show_behind_parent=true
	add_child(felt)
	if not watching:
		grab_focus()
		enable_audio()
	focus_exited.connect(cancel)
	visibility_changed.connect(cancel)
	set_process(watching and ready_state)

func enable_audio() -> void:
	if not players.is_empty():return
	table.impact.connect(impact)
	if sounds.is_empty():
		for i in 4:sounds.append(sample(i))
	for audio in sounds:
		var player:=AudioStreamPlayer.new()
		player.stream=audio
		add_child(player)
		players.append(player)

func set_seat(player:int,read_only:bool,frame:Array) -> void:
	wait_for_result=false
	stroke.clear()
	replaying=false
	seat=player
	dialog=Dialog.NONE
	watching=true
	focus_mode=FOCUS_NONE
	ready_state=false
	if frame:accept_state(frame)
	if read_only:return
	# Always take the actual final coordinates, never an interpolated pose.
	watching=false
	if frame:
		table.debt=0.
		cancel()
	else:restart(seat>=0)
	enable_audio()
	focus_mode=FOCUS_ALL
	grab_focus()

func _exit_tree() -> void:
	for player in players:player.stop()

# Short resonant transients for maple, phenolic resin, rubber and leather.
func sample(kind:int) -> AudioStreamWAV:
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=22050
	var freq:float=[780.,1680.,311.,169.][kind]
	var decay:float=[68.,112.,55.,27.][kind]
	var data:=PackedByteArray()
	data.resize(2*ceili(6.*clip.mix_rate/decay))
	var rng:=RandomNumberGenerator.new()
	rng.seed=532+kind
	for i in data.size()>>1:
		var t:=float(i)/clip.mix_rate
		var hit:=t*freq*TAU
		var tone:=.39*sin(hit)+.25*sin(hit*1.61)+.14*sin(hit*2.74)
		tone+=rng.randf_range(-.2,.2)*exp(-t*280.)
		data.encode_s16(i*2,roundi(32766.*tone*exp(-t*decay)))
	clip.data=data
	return clip

func impact(kind:int,speed:float) -> void:
	if watching or players.is_empty():return
	var player:=players[kind]
	var gain:=clampf(sqrt(speed/1700.),.07,.88)
	if kind==Rack.Sound.DROP:gain=maxf(.45,gain)
	if player.playing and player.get_playback_position()<.025 and gain<=volume[kind]:return
	volume[kind]=gain
	player.volume_db=sound.level("effects",gain) if is_instance_valid(sound) else linear_to_db(gain*.55)
	player.pitch_scale=.94+.12*gain
	player.play()

func cancel() -> void:
	pulling=false
	charging=false
	power=0.
	set_process(table.phase==Rack.Phase.ROLL and not watching)
	queue_redraw()

func restart(two:bool) -> void:
	if watching:return
	stroke.clear()
	dialog=Dialog.NONE
	table.rack(two)
	axis=Vector2.RIGHT
	preview=Vector2.ZERO
	cancel()

func release() -> void:
	if not watching and (pulling or charging) and power>=.035 and not axis.is_zero_approx():
		var input:=[roundi(axis.angle()*10000.),roundi(power*1000.),roundi(table.p[0].x*8.),roundi(table.p[0].y*8.)]
		stroke={"shot":input}
		stroke_start_ms=Time.get_ticks_msec()
		shared_stroke=false
		if seat<0:stroke.before=pack_state()
		wait_for_result=seat>=0
		table.strike(Vector2.from_angle(input[0]/10000.),input[1]/1000.)
	cancel()

func play_replay(packet:Dictionary) -> void:
	if not watching or not packet.get("before") or packet.get("shot",[]).size()!=4:return
	ready_state=false
	accept_state(packet.before)
	if not ready_state or table.phase!=Rack.Phase.AIM:return
	var input:Array=packet.shot
	table.debt=0.
	table.strike(Vector2.from_angle(input[0]/10000.),input[1]/1000.)
	catch_up=clampi(floori(float(packet.elapsed)*.24),0,3000)
	replaying=true
	set_process(true)

func aim(at:Vector2) -> void:
	pointer=at
	if watching:return
	if table.phase==Rack.Phase.HAND:
		preview=at if Rack.FIELD.has_point(at) else Vector2.ZERO
	elif table.phase==Rack.Phase.AIM and not charging:
		if pulling:
			var pull:=anchor-at
			if from_cue and pull.length()>4.:axis=pull.normalized()
			power=clampf(pull.dot(axis)/158.,0.,1.)
		elif at.distance_to(table.p[0])>Rack.R and Rack.FIELD.has_point(at):
			axis=(at-table.p[0]).normalized()
	queue_redraw()

func press(at:Vector2) -> void:
	grab_focus()
	if dialog!=Dialog.NONE:
		if dialog!=Dialog.HOW and YES.has_point(at):
			if dialog==Dialog.CHANGE:table.eight=not table.eight
			restart(not table.duo if dialog==Dialog.SWITCH else table.duo)
		else:dialog=Dialog.NONE
		return
	if table.phase==Rack.Phase.ROLL:return
	if RULES.has_point(at):
		dialog=Dialog.HOW
	elif seat<0 and FORMAT.has_point(at):
		if not table.shots or table.phase==Rack.Phase.OVER:
			table.eight=not table.eight
			restart(table.duo)
		else:dialog=Dialog.CHANGE
	elif seat<0 and MODE.has_point(at):
		if not table.shots or table.phase==Rack.Phase.OVER:restart(not table.duo)
		else:dialog=Dialog.SWITCH
	elif seat<0 and RESET.has_point(at):
		if not table.shots or table.phase==Rack.Phase.OVER:restart(table.duo)
		else:dialog=Dialog.RESTART
	elif table.phase==Rack.Phase.OVER:
		if seat<0 and AGAIN.has_point(at):restart(table.duo)
	elif table.phase==Rack.Phase.HAND:
		if table.place(at):axis=(table.p[table.target]-at).normalized()
	elif Rack.FIELD.has_point(at):
		anchor=at
		from_cue=anchor.distance_to(table.p[0])<=Rack.R*1.4
		pulling=true

func _gui_input(event:InputEvent) -> void:
	if watching or wait_for_result or (seat>=0 and (table.turn!=seat or table.phase==Rack.Phase.OVER)):return
	if event is InputEventMouseMotion:
		aim(event.position)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			dialog=Dialog.NONE
			cancel()
		elif event.button_index==MOUSE_BUTTON_LEFT and not charging:
			aim(event.position)
			if event.pressed:press(event.position)
			elif pulling:release()
			queue_redraw()
		else:return
	elif event is InputEventKey:
		if event.keycode==KEY_ESCAPE:return
		if not pulling and dialog==Dialog.NONE and table.phase==Rack.Phase.AIM:
			if event.keycode==KEY_SPACE:
				if not event.echo:
					if event.pressed:
						charging=true
						set_process(true)
					elif charging:release()
			elif event.keycode in [KEY_LEFT,KEY_RIGHT]:
				if event.pressed:
					var step:=.001 if event.shift_pressed else .007
					axis=axis.rotated(step if event.keycode==KEY_RIGHT else -step).normalized()
					queue_redraw()
			else:return
	else:return
	accept_event()

func _process(delta:float) -> void:
	if watching:
		if replaying:
			var steps:=mini(catch_up,48)
			catch_up-=steps
			for i in steps:
				if table.phase==Rack.Phase.ROLL:table.step()
			table.advance(delta)
			set_process(table.phase==Rack.Phase.ROLL)
			queue_redraw()
			return
		if ready_state and clock<TIME:
			clock+=delta
			interpolate(minf(clock/TIME,1.))
			queue_redraw()
		if clock>=TIME:set_process(false)
		return
	if charging:
		power=minf(1.,power+delta*.88)
	elif table.phase==Rack.Phase.ROLL:
		table.advance(delta)
		if table.phase!=Rack.Phase.ROLL:
			set_process(false)
			preview=pointer
			if table.phase==Rack.Phase.AIM:axis=(table.p[table.target]-table.p[0]).normalized()
	queue_redraw()

# Version, game state, aim, cue placement, positions, and solids seat in eight-ball.
func pack_state() -> Array:
	var packet:=[1,int(table.duo),table.turn,table.shots,table.phase,table.result,table.target,table.fouls[0],table.fouls[1],
		roundi(axis.x*10000.),roundi(axis.y*10000.),roundi(power*1000.),roundi(preview.x*8.),roundi(preview.y*8.),int(pulling or charging),table.down]
	for i in table.p.size():
		packet.append_array([roundi(table.p[i].x*8.),roundi(table.p[i].y*8.),roundi(table.v[i].x),roundi(table.v[i].y)])
	if table.eight:packet.append(table.solids)
	return packet

func accept_state(state:Array) -> void:
	if not watching or state.size() not in [56,81]:return
	for x in state:
		if not (x is int or x is float) or not is_finite(float(x)) or absf(x)>20000.:return
	var eight:=state.size()==81
	if state[0]!=1 or state[2]<0 or state[2]>1 or state[4]<0 or state[4]>Rack.Phase.OVER or state[5]<0 or state[5]>Rack.Result.EARLY or state[6]<1 or state[6]>(15 if eight else 9):return
	if replaying or table.eight!=eight:ready_state=false
	replaying=false
	table.eight=eight
	table.solids=int(state[80]) if eight else 0
	table.p.resize(16 if eight else 10)
	table.v.resize(table.p.size())
	var animate:bool=ready_state and table.shots<=state[3] and (table.phase==Rack.Phase.ROLL or state[4]==Rack.Phase.ROLL)
	table.duo=bool(state[1])
	table.turn=int(state[2])
	table.shots=int(state[3])
	table.phase=int(state[4]) as Rack.Phase
	table.result=int(state[5]) as Rack.Result
	table.target=int(state[6])
	table.fouls=[int(state[7]),int(state[8])]
	axis=Vector2(state[9],state[10]).normalized()
	power=clampf(state[11]*.001,0.,1.)
	preview=Vector2(state[12],state[13])/8.
	pulling=bool(state[14])
	table.down=int(state[15])
	start=table.p.duplicate()
	tangent=table.v.duplicate()
	goal.resize(table.p.size())
	for i in table.p.size():
		var off:int=16+i*4
		goal[i]=Vector2(state[off],state[off+1])/8.
		table.v[i]=Vector2(state[off+2],state[off+3])
		if not animate or goal[i]==Vector2.ZERO or start[i]==Vector2.ZERO:
			start[i]=goal[i]
			table.p[i]=goal[i]
	ready_state=true
	clock=0. if animate else TIME
	set_process(animate)
	queue_redraw()

func interpolate(t:float) -> void:
	# Cubic Hermite at the host's snapshot cadence. Limit tangents at
	# collisions so a reversal never sends a ball through the rail.
	for i in table.p.size():
		var gap:=goal[i]-start[i]
		if gap==Vector2.ZERO:continue
		var a:=(tangent[i]*TIME).limit_length(gap.length())
		var b:Vector2=(table.v[i]*TIME).limit_length(gap.length())
		var point:Vector2=start[i]+gap*t*t*(3.-2.*t)+t*(1.-t)*(a*(1.-t)-b*t)
		table.p[i]=point.clamp(start[i].min(goal[i]),start[i].max(goal[i]))

func text_box(area:Rect2,line:String,size_px:int,tint:Color,font:Font,alignment:=HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var pen:=area.position+Vector2(0.,floorf((area.size.y-font.get_height(size_px))*.5)+font.get_ascent(size_px))
	draw_string(font,pen,line,alignment,area.size.x,size_px,tint)

func button(area:Rect2,line:String,primary:=false) -> void:
	var fill:=GOLD if primary else Color("1c3841")
	if area.has_point(pointer):fill=fill.lightened(.14)
	draw_style_box(UI.box(fill,Color.TRANSPARENT,11),area)
	text_box(area,line,17,INK if primary else CREAM,label)

func sphere(at:Vector2,number:int,r:float) -> void:
	var tint:=Color(COLORS[number])
	draw_circle(at,r,Color("163535"),true,-1,true)
	draw_circle(at,r*.96,tint.darkened(.38),true,-1,true)
	draw_circle(at-Vector2(.05,.115)*r,r*.863,tint,true,-1,true)
	draw_circle(at-Vector2(.12,.20)*r,r*.69,tint.lightened(.055),true,-1,true)
	if number>=9:
		for s in [-1.,1.]:
			var half:=PackedVector2Array()
			for i in 11:
				var a:float=s*(PI*.5+.175*(i-5))
				half.append(at+Vector2.from_angle(a)*r*.95)
			draw_colored_polygon(half,CREAM if s<0. else CREAM.darkened(.26))
	if number>0:
		draw_circle(at,r*.534,Color("fffbeb"),true,-1,true)
		text_box(Rect2(at-Vector2.ONE*r,Vector2.ONE*2.*r),str(number),roundi(r*.91),Color("192832"),label)
	draw_circle(at-Vector2(.41,.6)*r,r*.148,Color("ffffffcc"),true,-1,true)
	draw_arc(at,r*.818,3.94,4.76,9,Color("ffffff88"),1.,true)

func aim_line(at:Vector2,direction:Vector2,length:float,tone:Color) -> void:
	if direction.length_squared()<=.001:return
	var end:=clampf(length,0.,1100.)
	for dim in 2:
		var value:=direction[dim]
		if absf(value)<.0001:continue
		var limit:float=Rack.FIELD.end[dim] if value>0. else Rack.FIELD.position[dim]
		end=minf(end,(limit-at[dim])/value)
	if end>0.:draw_line(at,at+direction*end,tone,2.,true)

func trajectory() -> void:
	var strike:=table.guide(axis)
	var cue:Vector2=table.p[0]
	var tip:Vector2=strike.point
	var n:Vector2=strike.normal
	var tone:=MINT if table.legal(strike.number) else CREAM if strike.number<0 else WARN
	var distance:float=pow(table.shot_speed(power),2.)/(2.*Rack.DRAG)
	var short:bool=power>.035 and distance<cue.distance_to(tip)
	if short:
		tip=cue+axis*distance
		tone=GOLD
	if cue.distance_to(tip)>Rack.R*2.:
		draw_dashed_line(cue+axis*Rack.R,tip-axis*Rack.R,Color(CREAM,.69),2.,9.,true,true)
	draw_circle(tip,Rack.R,Color(tone,.16),true,-1,true)
	draw_arc(tip,Rack.R,0.,TAU,36,tone,1.75,true)
	if not short and strike.number>0:
		aim_line(table.p[strike.number],-n,90.,tone)
		var remainder:=axis.slide(n)
		aim_line(tip,remainder.normalized(),remainder.length()*76.,Color(CREAM,.71))
	elif not short and strike.number<0:aim_line(tip,axis.bounce(n),94.,Color(CREAM,.76))
	var handle:Vector2=cue-axis*(Rack.R+5.+power*59.)
	draw_set_transform(handle,axis.angle())
	draw_line(Vector2(-315,5),Vector2(0,5),Color("051e2677"),10.,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-318,-7),Vector2(-5,-3),Vector2(-5,3),Vector2(-318,7)]),Color("d69b61"))
	draw_line(Vector2(-314,-3),Vector2(-5,-1),Color("ffdc93"),2.,true)
	draw_line(Vector2(-319,0),Vector2(-170,0),Color("613733"),13.,true)
	draw_line(Vector2(-269,0),Vector2(-203,0),Color("1a2e35"),13.,true)
	for i in [-320,-273,-201,-172,-164]:
		draw_line(Vector2(i,-6),Vector2(i,6),GOLD,3.,true)
	draw_rect(Rect2(-14,-3,12,6),CREAM)
	draw_rect(Rect2(-3,-3,3,6),Color("7cbeb5"))
	draw_set_transform(Vector2.ZERO)

func headline() -> String:
	if table.phase==Rack.Phase.OVER:
		if table.result==Rack.Result.OUT:return "Out of shots"
		if table.duo:return str(names[table.turn])+" wins"
		if table.result==Rack.Result.EARLY:return "Rack lost"
		return "Rack cleared"
	if table.phase==Rack.Phase.ROLL:return "Break" if table.shots==1 else "Shot %d"%table.shots
	if table.phase==Rack.Phase.HAND:return "Ball in hand"
	if table.eight and table.target!=8:
		if not table.solids:return "Open table"
		return "Solids" if table.target<8 else "Stripes"
	if table.shots==0:return "Break on the 1"
	return "Hit the %d first"%table.target

func note() -> String:
	match table.result:
		Rack.Result.SCRATCH:return "Scratch"
		Rack.Result.MISS:return "No contact"
		Rack.Result.WRONG:return "Wrong ball first"
		Rack.Result.SOFT_BREAK:return "Break needs a pot or four balls to rails"
		Rack.Result.NO_RAIL:return "No rail after contact"
		Rack.Result.THREE:return "Three consecutive fouls"
		Rack.Result.OUT:return "The %d is still on the table"%(8 if table.eight else 9)
		Rack.Result.EARLY:return "Eight pocketed early or on a foul"
	return "%d shots"%table.shots if table.shots!=1 else "One shot"

func status() -> void:
	draw_rect(Rect2(0,0,1280,52),Color("091922"))
	draw_rect(Rect2(0,668,1280,52),Color("091922"))
	var who:=str(names[table.turn]) if table.duo else "Solo   %d / %d"%[table.shots,Rack.LIMIT]
	if table.duo and not table.eight and table.fouls[table.turn]==2:who+="  •  2 fouls"
	text_box(Rect2(24,5,194,42),who,19,GOLD,label,HORIZONTAL_ALIGNMENT_LEFT)
	text_box(Rect2(220,5,242,42),headline(),20,CREAM,label,HORIZONTAL_ALIGNMENT_LEFT)
	for i in range(1,table.p.size()):
		var at:=Vector2(419+i*26,26) if table.eight else Vector2(465+i*35,26)
		if table.p[i]==Vector2.ZERO:
			draw_circle(at,11.,Color("1b323d"),true,-1,true)
			draw_polyline(PackedVector2Array([at+Vector2(-4,0),at+Vector2(-1,3),at+Vector2(5,-3)]),MINT,2.,true)
		else:
			if table.legal(i):draw_arc(at,12. if table.eight else 16.,0.,TAU,36,MINT,2.,true)
			sphere(at,i,11. if table.eight else 13.)
	if seat>=0:
		if not watching and table.phase in [Rack.Phase.AIM,Rack.Phase.HAND]:button(RULES,"?")
	elif watching:text_box(Rect2(1000,6,244,40),"Spectating",18,MINT,label,HORIZONTAL_ALIGNMENT_RIGHT)
	elif table.phase!=Rack.Phase.ROLL:
		button(FORMAT,"8-ball  ↔" if table.eight else "9-ball  ↔")
		button(MODE,"Solo" if table.duo else "Pass & play")
		button(RESET,"Re-rack")
		button(RULES,"?")
	var bar:=Rect2(914,690,324,10)
	var hint:=""
	if table.phase==Rack.Phase.HAND:
		hint=note()+"     ·     "+("Placing the cue ball" if watching else "Click to place the cue ball")
	elif table.phase==Rack.Phase.ROLL:
		hint="On the break" if table.shots==1 else ""
	elif table.phase==Rack.Phase.AIM and not watching:
		if pulling and power<.035:hint="Pull away from the target to set power"
		elif charging or pulling:hint="Release to shoot      ·      Right-click to cancel"
		else:hint="Aim with the mouse      ·      Pull back and release to shoot"
	if table.phase==Rack.Phase.ROLL and table.down>0:
		hint="%d down"%table.down
	if table.phase==Rack.Phase.AIM:
		text_box(Rect2(812,673,90,42),"Power",16,CREAM,label)
		draw_style_box(UI.box(Color("294551"),Color.TRANSPARENT,5),bar)
		if power>.01:
			var fill:=Rect2(bar.position,Vector2(bar.size.x*power,10))
			draw_style_box(UI.box(MINT if power<.72 else GOLD,Color.TRANSPARENT,5),fill)
		for i in 3:draw_rect(Rect2(bar.position+Vector2(81*(i+1),0.),Vector2(2.,10.)),INK)
	text_box(Rect2(36,673,766,42),hint,18,CREAM,body,HORIZONTAL_ALIGNMENT_LEFT)

func card() -> void:
	draw_rect(FRAME,Color("051421aa"))
	if dialog==Dialog.HOW:
		draw_style_box(UI.box(INK,Color("bc8853"),22,2),Rect2(260,139,760,442))
		text_box(Rect2(310,164,660,58),"Eight-ball" if table.eight else "Nine-ball",35,GOLD,title)
		var rules:=[
			"Hit the lowest number first. Pocket the 9 legally to win.",
			"On the break, pocket a ball or send four object balls to rails.",
			"Then every shot needs a pot or a rail after contact.",
			"Scratch or foul and the next player places the cue ball.",
			"Solo gives you 20 shots. With two players, a pot keeps",
			"your turn and three consecutive fouls lose the rack.",
			"Fine aim with ← and →. Hold Space to charge, release to shoot."
		]
		if table.eight:
			rules[0]="The first legal pot after the break sets solids and stripes."
			rules[1]="Pot a ball or send four to rails on the break. Re-spot the 8."
			rules[2]="Hit your group first, then pot or reach a rail. A foul gives"
			rules[3]="ball in hand. Pot your own to keep shooting. Clear your"
			rules[4]="group before the 8. An early or fouled 8 loses the rack."
			rules[5]="Playing solo? Clear all fourteen, then the 8, in 20 shots."
		for i in rules.size():
			text_box(Rect2(303,236+34*i,674,36),rules[i],19,MINT if i==6 else CREAM,body)
		button(Rect2(542,504,196,46),"Back to table",true)
		return
	draw_style_box(UI.box(INK,Color("bc8853"),22,2),Rect2(372,249,536,223))
	var again:=dialog==Dialog.NONE
	var top:="Play solo?" if table.duo else "Play with a friend?"
	if dialog==Dialog.RESTART:top="Re-rack?"
	if dialog==Dialog.CHANGE:top="Switch to nine-ball?" if table.eight else "Switch to eight-ball?"
	text_box(Rect2(395,270,490,57),headline() if again else top,34,GOLD,title)
	text_box(Rect2(395,325,490,44),note() if again else "This ends the current rack.",20,CREAM,body)
	if again:
		if seat<0 and not watching:button(AGAIN,"New rack",true)
	else:
		button(NO,"Keep playing")
		button(YES,"New rack",true)

func _draw() -> void:
	if watching and not ready_state:
		text_box(FRAME,"Waiting for the table…",23,CREAM,label)
		return
	if table.phase==Rack.Phase.AIM:trajectory()
	for point in table.p:
		if point!=Vector2.ZERO:
			draw_circle(point+Vector2(2.,4.),Rack.R+2.,Color("051d2444"),true,-1,true)
			draw_circle(point+Vector2(1.,2.),Rack.R,Color("03191c88"),true,-1,true)
	for i in table.p.size():
		if table.p[i]!=Vector2.ZERO:sphere(table.p[i],i,Rack.R)
	if table.phase==Rack.Phase.HAND and Rack.FIELD.has_point(preview):
		var valid:=table.free_at(preview)
		if valid:sphere(preview,0,Rack.R)
		draw_arc(preview,Rack.R+2.,0.,TAU,32,MINT if valid else WARN,2.,true)
	status()
	if dialog!=Dialog.NONE or table.phase==Rack.Phase.OVER:card()
