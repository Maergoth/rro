extends Control
## High Tide. Head-to-head play sends compact runs of controls. The active
## player predicts contacts and corrects only when the server diverges.
const UI=preload("res://scripts/atlas_ui.gd")
const Field=preload("res://scripts/pinball_field.gd")
const STEP:=1./240.
const GRAVITY:=1080.
const RADIUS:=10.
const MAX_SPEED:=1630.
const REST:=Vector2(870,573)
const LIGHTS:=[Vector2(529,217),Vector2(612,311),Vector2(695,217)]
const PIVOTS:=[Vector2(502,594),Vector2(722,594)]
const ARM:=84.
const REST_ANGLE:=.43
const STROKE:=-.51
const KEY_L:=1
const KEY_R:=2
const KEY_FIRE:=4
const FIRE_RECT:=Rect2(944,534,309,133)
enum { READY, ROLLING, LOST, OVER }
var sound
var seat:=-1
var inputs:Array=[]
var correcting:=false
var watching:=false:
	set(value):
		watching=value
		focus_mode=FOCUS_NONE if value else FOCUS_ALL
		mouse_filter=MOUSE_FILTER_IGNORE if value else MOUSE_FILTER_STOP
		if value:release_all()
		queue_redraw()
var phase:=READY
var score:=0
var best:=0
var ball_number:=1
var position_ball:=REST
var velocity:=Vector2.ZERO
var power:=0.
var gate:=false
var skill_lit:=false
var multiplier:=1
var lamps:=0
var angles:=[REST_ANGLE,REST_ANGLE]
var lit:=[0.,0.,0.,0.,0.]
var shimmer:=0.
var saved:=false
var saver:=0.
var delay:=0.
var idle:=0.
var held_keys:=0
var held_mouse:=0
var charging:=false
var elapsed:=0.
var rails:Array[Vector4]=[]
var slings:Array[PackedVector2Array]=[]
var trail:=PackedVector2Array()
static var tones:Dictionary={}
const CUES:=["spring","flip","wood","ring","drain","award"]
var contact_at:=0
var high_water:=0
var flash:=0.
var record:=0
var start_pos:=REST
var start_speed:=Vector2.ZERO
var next_pos:=REST
var next_speed:=Vector2.ZERO
var next_angles:=[REST_ANGLE,REST_ANGLE]
var blend:=1.
var sampled:=false
var face:=Field.new()

func _ready() -> void:
	size=Vector2(1280,720)
	clip_contents=true
	focus_mode=FOCUS_NONE if watching else FOCUS_ALL
	mouse_filter=MOUSE_FILTER_IGNORE if watching else MOUSE_FILTER_STOP
	for i in 36:
		var a:=-PI+PI*i/36.
		var b:=-PI+PI*(i+1)/36.
		wall(Vector2(638,220)+Vector2(256,191)*Vector2.from_angle(a),Vector2(638,220)+Vector2(256,191)*Vector2.from_angle(b))
	for i in 2:
		var pivot:Vector2=PIVOTS[i]
		var sign_x:=2*i-1
		var edge:=612+230*sign_x
		wall(Vector2(382,220) if not i else Vector2(edge,187),Vector2(edge,518))
		wall(Vector2(edge,518),pivot)
		var v:=PackedVector2Array([Vector2(612+sign_x*147,406),Vector2(612+sign_x*90,539),Vector2(612+sign_x*176,480)])
		slings.append(v)
		wall(v[1],v[2])
		wall(v[2],v[0])
		wall(Vector2(612+sign_x*45,120),Vector2(612+sign_x*45,147))
	wall(Vector2(894,220),Vector2(894,679))
	wall(Vector2(842,518),Vector2(842,679))
	face.size=size
	face.show_behind_parent=true
	face.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(face)
	face.prepare(self)
	# The cabinet retains no global shortcuts while closed or out of focus.
	focus_exited.connect(release_all)
	if not watching:grab_focus.call_deferred()
	queue_redraw()

func wall(a:Vector2,b:Vector2) -> void:
	rails.append(Vector4(a.x,a.y,b.x,b.y))

func set_seat(player:int,read_only:bool,frame:Array) -> void:
	seat=player
	inputs.clear()
	watching=true
	sampled=false
	score=0
	ball_number=3 if player>=0 else 1
	multiplier=1
	lamps=0
	saved=false
	saver=0.
	delay=0.
	elapsed=0.
	lit.fill(0.)
	angles.fill(REST_ANGLE)
	record=0
	high_water=0
	flash=0.
	serve()
	if frame:accept_state(frame)
	watching=read_only
	if not watching:grab_focus()

func reconcile(frame:Array,snapshot:Array,predicted:Array) -> void:
	if watching or seat<0 or frame.size()!=26 or snapshot.size()!=16:return
	if predicted.size()==26 and predicted[1]==frame[1] and predicted[2]==frame[2] and absf(predicted[11]-frame[11])<=3. and absf(predicted[12]-frame[12])<=3.:return
	var keys:=held_keys
	var mouse:=held_mouse
	watching=true
	sampled=false
	accept_state(frame)
	position_ball=Vector2(snapshot[0],snapshot[1])
	velocity=Vector2(snapshot[2],snapshot[3])
	power=snapshot[4]
	saver=snapshot[5]
	delay=snapshot[6]
	idle=snapshot[7]
	angles=snapshot.slice(8,10)
	lit=snapshot.slice(10,15)
	charging=bool(snapshot[15])
	watching=false
	grab_focus()
	correcting=true
	for run:int in inputs:
		held_keys=run&7
		for tick in (run>>3):network_step()
	correcting=false
	held_keys=keys
	held_mouse=mouse

func release_all() -> void:
	held_keys=0
	held_mouse=0
	charging=false
	power=0.

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and not watching:release_all()

func _gui_input(event:InputEvent) -> void:
	if watching:return
	if event is InputEventKey:
		var key:=0
		match event.keycode:
			KEY_A,KEY_LEFT:key=KEY_L
			KEY_D,KEY_RIGHT:key=KEY_R
			KEY_SPACE,KEY_DOWN:key=KEY_FIRE
			_:return
		if not event.echo:
			if event.pressed:held_keys|=key
			else:held_keys&=~key
			if seat<0:check_plunger()
		accept_event()
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		if event.pressed:
			grab_focus()
			if event.button_index==MOUSE_BUTTON_RIGHT:held_mouse|=KEY_R
			elif FIRE_RECT.has_point(event.position) or (event.position.x>839. and event.position.x<911.):held_mouse|=KEY_FIRE
			else:held_mouse|=KEY_L if event.position.x<612 else KEY_R
		elif event.button_index==MOUSE_BUTTON_RIGHT:held_mouse&=~KEY_R
		else:held_mouse&=KEY_R if event.button_mask&MOUSE_BUTTON_MASK_RIGHT else 0
		if seat<0:check_plunger()
		accept_event()

func check_plunger() -> void:
	if phase==OVER and seat>=0:return
	var down:=bool((held_mouse|held_keys)&KEY_FIRE)
	if down and not charging:
		if phase==OVER:
			score=0
			ball_number=1
			multiplier=1
			lamps=0
			serve()
		charging=phase==READY
	elif not down and charging:
		charging=false
		if phase==READY:
			phase=ROLLING
			velocity=Vector2(0.,-1000.-605.*power)
			power=0.
			saver=4. if not saved else 0.
			chime("spring",.95)
	queue_redraw()

func serve() -> void:
	phase=READY
	velocity=Vector2.ZERO
	position_ball=REST
	gate=false
	skill_lit=false
	power=0.
	idle=0.
	trail.clear()

func _process(delta:float) -> void:
	if not is_visible_in_tree():return
	# Generate just one short sample per frame on first use. No release-
	# time synthesis and no per-cabinet copies of the PCM data.
	if sound and not watching and tones.size()<CUES.size():
		var cue:String=CUES[tones.size()]
		tones[cue]=make_cue(cue)
	shimmer+=delta
	if watching:
		if sampled:
			blend=minf(1.,blend+delta*6.)
			position_ball=start_pos.bezier_interpolate(start_pos+start_speed/18.,next_pos-next_speed/18.,next_pos,blend)
			for i in 2:angles[i]=move_toward(angles[i],next_angles[i],delta*11.)
			saver=maxf(0.,saver-delta)
	else:
		elapsed+=minf(delta,.10)
		while elapsed>=STEP:
			if seat>=0:
				var keys:=held_keys|held_mouse
				if inputs and (int(inputs[-1])&7)==keys:inputs[-1]+=8
				else:inputs.append(8|keys)
				network_step()
			else:step()
			elapsed-=STEP
	if phase==ROLLING:
		trail.append(position_ball)
		while trail.size()>8:trail.remove_at(0)
	elif trail.size():trail.clear()
	if seat<0 or watching:fade(delta)
	if phase==ROLLING or charging or flash or (held_keys|held_mouse) or int(shimmer*30.)!=int((shimmer-delta)*30.):queue_redraw()

func fade(delta:float) -> void:
	flash=maxf(0.,flash-delta)
	for k in lit.size():lit[k]=maxf(0.,lit[k]-delta)

func network_step() -> void:
	fade(STEP)
	if phase==READY:check_plunger()
	step()
	if phase==ROLLING:
		position_ball=position_ball.snappedf(.0625)
		velocity=velocity.snappedf(.0625)

func step() -> void:
	if phase==LOST:
		delay-=STEP
		if delay<=0.:
			if saved:serve()
			elif ball_number==3:phase=OVER
			else:
				ball_number+=1
				serve()
	var angular:=Vector2.ZERO
	for hand in 2:
		var down:=bool((held_keys|held_mouse)&(1<<hand))
		var previous:float=angles[hand]
		if down and previous==REST_ANGLE:chime("flip",1. if hand else .89)
		angles[hand]=move_toward(previous,STROKE if down else REST_ANGLE,(14. if down else 8.5)*STEP)
		angular[hand]=(angles[hand]-previous)/STEP*(1. if hand==0 else -1.)
	if phase==READY:
		if charging:power=minf(1.,power+STEP*1.32)
		position_ball=REST+Vector2.DOWN*power*52.
		return
	if phase!=ROLLING:return
	saver=maxf(0.,saver-STEP)
	velocity.y+=GRAVITY*STEP
	velocity*=1.-.045*STEP
	var y_before:=position_ball.y
	position_ball+=velocity*STEP
	if position_ball.x<826.:gate=true
	if not skill_lit and y_before<135. and position_ball.y>=135. and absf(position_ball.x-612.)<43.:
		skill_lit=true
		points(750)
		chime("award",1.38)
	if not gate and position_ball.x>=852. and position_ball.y>=REST.y and velocity.y>0.:
		serve()
		chime("wood",.84)
		return
	if position_ball.y>678.:
		phase=LOST
		delay=1.3
		saved=saver>0.
		chime("drain",1.48 if saved else .94)
		return
	for rail in rails:
		# Skip distant segments. The fastest ball moves under 7 pixels per
		# substep, shorter than its radius even at the very top of the arc.
		if maxf(rail.y,rail.w)+15.<position_ball.y or minf(rail.y,rail.w)-15.>position_ball.y:continue
		if hit(Vector2(rail.x,rail.y),Vector2(rail.z,rail.w),4.,.78)>156.:
			var now:=Time.get_ticks_msec()
			if now>=contact_at:
				contact_at=now+90
				chime("wood",1.)
	if gate:hit(Vector2(842,187),Vector2(890,186),3.,.56)
	for i in LIGHTS.size():
		var c:Vector2=LIGHTS[i]
		var impact:=hit(c,c,31.,.8)
		if impact>3.:
			kick((position_ball-c).normalized(),610.)
			if lit[i]<.06:target(i)
	for i in 2:
		var triangle:=slings[i]
		if hit(triangle[0],triangle[1],5.,.87)>7.:
			kick((position_ball-Geometry2D.get_closest_point_to_segment(position_ball,triangle[0],triangle[1])).normalized(),525.)
			if lit[i+3]<.06:
				lit[i+3]=.23
				points(75)
				chime("ring",.54+.04*i)
		# Match velocity to the point of contact on the moving bat.
		var pivot:Vector2=PIVOTS[i]
		if position_ball.distance_squared_to(pivot)>12200.:continue
		var tip:=bat_tip(i)
		var near:=Geometry2D.get_closest_point_to_segment(position_ball,pivot,tip)-pivot
		var moving:=Vector2(-near.y,near.x)*angular[i]
		hit(pivot,tip,10.,.53,moving)
	velocity=velocity.limit_length(MAX_SPEED)
	# Unstick a ball balanced precisely on a post or against a barrier.
	idle=idle+STEP if velocity.length_squared()<28.*28. else 0.
	if idle>1.9 and not (held_keys|held_mouse):
		velocity=Vector2(-92. if position_ball.x>612 else 92.,-205.)
		idle=0.

func bat_tip(i:int) -> Vector2:
	var angle:float=angles[i]
	return PIVOTS[i]+Vector2(cos(angle)*(1-2*i),sin(angle))*ARM

func hit(a:Vector2,b:Vector2,width:float,bounce:float,moving:=Vector2.ZERO) -> float:
	var nearest:=a if a==b else Geometry2D.get_closest_point_to_segment(position_ball,a,b)
	var normal:=position_ball-nearest
	var radius:=RADIUS+width
	if normal.length_squared()>=radius*radius:return 0.
	normal=normal.normalized() if normal else Vector2.UP
	position_ball=nearest+normal*(radius+.001)
	var impact:float=(moving-velocity).dot(normal)
	if impact<=0.:return 0.
	velocity+=normal*(1.+bounce)*impact
	return impact

func kick(normal:Vector2,force:float) -> void:
	velocity+=normal*maxf(0.,force-velocity.dot(normal))

func points(value:int) -> void:
	high_water=value*multiplier
	score=mini(99999999,score+high_water)
	flash=.5
	best=maxi(best,score)
	record+=1

func target(i:int) -> void:
	lit[i]=.27
	lamps|=1<<i
	if lamps==7:
		points(2500)
		lamps=0
		multiplier=mini(5,multiplier+1)
		lit.fill(.36)
		chime("award",1.)
	else:
		points(300)
		chime("ring",[1.,1.25,1.5][i])

func pack_state() -> Array:
	var frame:=[1,phase,score,best,ball_number,multiplier,lamps,int(gate),int(saved),roundi(power*100.),roundi(saver*100.),
		roundi(position_ball.x*10.),roundi(position_ball.y*10.),roundi(velocity.x),roundi(velocity.y),
		roundi(angles[0]*1000.),roundi(angles[1]*1000.),record,high_water,roundi(flash*100.)]
	for light in lit:frame.append(roundi(light*100.))
	frame.append(int(skill_lit))
	return frame

func accept_state(state:Array) -> void:
	if not watching or state.size()!=26:return
	for x in state:
		if not (x is float or x is int) or not is_finite(x):return
	if state[0]!=1:return
	skill_lit=bool(state[25])
	var prior:=phase
	phase=clampi(state[1],READY,OVER)
	score=clampi(state[2],0,99999999)
	best=clampi(state[3],0,99999999)
	ball_number=clampi(state[4],1,3)
	multiplier=clampi(state[5],1,5)
	lamps=clampi(state[6],0,7)
	gate=state[7]!=0
	saved=state[8]!=0
	power=clampf(state[9]/100.,0.,1.)
	saver=clampf(state[10]/100.,0.,4.)
	next_pos=Vector2(state[11],state[12]).clamp(Vector2(3750,230),Vector2(9000,6960))*.1
	next_speed=Vector2(state[13],state[14]).limit_length(MAX_SPEED)
	for i in 2:
		next_angles[i]=clampf(state[15+i]/1000.,STROKE,REST_ANGLE)
		if not sampled:angles[i]=next_angles[i]
	record=int(state[17])
	high_water=clampi(state[18],0,12500)
	flash=clampf(state[19]/100.,0.,.5)
	for i in lit.size():lit[i]=clampf(state[20+i]/100.,0.,.36)
	var snap:=not sampled or prior!=phase or position_ball.distance_squared_to(next_pos)>300.*300.
	start_pos=next_pos if snap else position_ball
	start_speed=Vector2.ZERO if snap else velocity
	velocity=next_speed
	blend=1. if snap else 0.
	position_ball=start_pos
	sampled=true
	queue_redraw()

func chime(cue:String,pitch:float) -> void:
	if correcting or not sound or not tones.has(cue) or not is_inside_tree():return
	var level:float=sound.level("effects",.36*sound.duck)
	if level< -70.:return
	var source:=AudioStreamPlayer.new()
	source.stream=tones[cue]
	source.pitch_scale=pitch
	source.volume_db=level
	add_child(source)
	source.finished.connect(source.queue_free)
	source.play()

func make_cue(cue:String) -> AudioStreamWAV:
	# Tiny original one-shots. Build once when a player approaches the table.
	var rate:=12000
	var length:float={"flip":.09,"spring":.22,"ring":.28,"award":.47,"drain":.37,"wood":.08}[cue]
	var n:=int(length*rate)
	var data:=PackedByteArray()
	data.resize(2*n)
	for i in n:
		var t:=float(i)/rate
		var amp:=0.
		match cue:
			"spring":amp=sin(TAU*t*(175.+t*920.))*.47+sin(i*216.14+sin(i*89.)*47.)*.25
			"flip":amp=sin(TAU*t*145.)*.63+sin(i*216.14+sin(i*89.)*47.)*.33
			"wood":amp=sin(TAU*t*215.)*.26+sin(i*216.14+sin(i*89.)*47.)*.1
			"drain":amp=sin(TAU*t*(340.-355.*t))*.54
			"ring":amp=sin(TAU*t*702.)*.54+sin(TAU*t*1408.)*.15
			"award":
				var note:=mini(3,floori(t/.082))
				var age:=t-.082*note
				amp=sin(TAU*age*[523.25,659.25,784.,1046.5][note])*exp(-age*28.)*.56
		var gain:=1. if cue=="award" else exp(-5.*i/n)
		data.encode_s16(2*i,roundi(amp*gain*minf(1.,t*1500.)*30000.))
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=rate
	clip.data=data
	return clip

func _draw() -> void:
	face.instruments(self)
