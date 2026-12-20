extends SceneTree
## Isolated High Tide playthrough with projected inputs and a spectator.
const Pin=preload("res://scripts/parlor_pinball.gd")
var errors:=[]
var cabinet:=Pin.new()
var guest:=Pin.new()
var output:=""
var buttons:=0

func _initialize() -> void:
	call_deferred("run")

func shot(name:String) -> void:
	await process_frame
	await process_frame
	if output and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("arcade-"+name+".png"))

func check(ok:bool,message:String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func key(k:Key,down:bool,location:=0) -> void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.location=location
	e.pressed=down
	root.push_input(e,true)

func click(p:Vector2,down:bool,button:=MOUSE_BUTTON_LEFT) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	var bit:=1<<(button-1)
	if down:buttons|=bit
	else:buttons&=~bit
	e.button_mask=buttons
	e.pressed=down
	e.position=p
	e.global_position=p
	root.push_input(e,true)

func tick(c,seconds:float) -> void:
	var n:=roundi(seconds*60)
	for i in n:c._process(1./60.)

func controls() -> void:
	cabinet.position_ball=Vector2(612,398)
	cabinet.velocity=Vector2.ZERO
	cabinet.lamps=1
	tick(cabinet,.15)
	click(Vector2(1108,591),true)
	tick(cabinet,.08)
	check(cabinet.angles[0]<0. and cabinet.angles[1]>0. and cabinet.lamps==4,"left click operates left even over the launcher")
	click(Vector2(120,432),true,MOUSE_BUTTON_RIGHT)
	tick(cabinet,.08)
	check(cabinet.angles[0]<0. and cabinet.angles[1]<0. and cabinet.lamps==1,"independent right click and reverse lane change")
	click(Vector2(960,455),false)
	check(cabinet.held_mouse==Pin.KEY_R,"release only the left mouse button")
	click(Vector2(960,455),false,MOUSE_BUTTON_RIGHT)
	key(KEY_SHIFT,true,KEY_LOCATION_RIGHT)
	tick(cabinet,.15)
	check(cabinet.angles[1]<0. and cabinet.angles[0]>0.,"right Shift")
	key(KEY_SHIFT,true,KEY_LOCATION_LEFT)
	key(KEY_SHIFT,false,KEY_LOCATION_RIGHT)
	tick(cabinet,.15)
	check(cabinet.angles[0]<0. and cabinet.angles[1]>0.,"left Shift")
	key(KEY_A,true)
	key(KEY_A,false)
	check(cabinet.held_keys==Pin.KEY_L,"alias up preserves the held Shift")
	key(KEY_SHIFT,false,KEY_LOCATION_LEFT)
	key(KEY_D,true)
	cabinet._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not cabinet.held_keys and not cabinet.held_mouse and cabinet.key_sources.is_empty(),"clear on focus loss")
	key(KEY_D,false)

func bank(side:int,row:int) -> void:
	cabinet.position_ball=Vector2(807 if side else 417,Pin.BANK_Y[row])
	cabinet.velocity=Vector2(500 if side else -500,0)
	cabinet.step()

func features() -> void:
	cabinet.set_seat(-1,false,[])
	cabinet.phase=Pin.ROLLING
	cabinet.gate=true
	bank(0,0)
	check(cabinet.velocity.x>=659. and cabinet.drops==1 and cabinet.score==500,"target lights both rails and kicks back")
	bank(1,0)
	check(cabinet.score==500,"paired target stays down")
	bank(1,2)
	bank(0,1)
	check(cabinet.drops==7 and cabinet.beacon==Pin.BEACON_TIME and cabinet.score==1500,"three target pairs light a twelve second beacon")
	guest.accept_state(cabinet.pack_state())
	check(guest.beacon==Pin.BEACON_TIME and guest.drops==7,"spectator sees lit jackpot")
	cabinet.target(0)
	check(cabinet.beacon and not cabinet.jackpots,"wrong buoy does not collect")
	cabinet.target(1)
	check(cabinet.score==7100 and cabinet.saver==3. and cabinet.jackpots==1 and not cabinet.drops and not cabinet.beacon,"jackpot and save")
	check(cabinet.jackpot_value()==6000 and Pin.BEACONS[cabinet.jackpots%3]==0,"next buoy and prize")
	cabinet.drops=7
	cabinet.beacon=1
	cabinet.position_ball=Vector2(615,413)
	cabinet.velocity=Vector2.ZERO
	cabinet.step()
	check(not cabinet.beacon and not cabinet.drops,"expired chase re-arms targets")
	guest.accept_state(cabinet.pack_state().slice(0,26))
	check(not guest.drops and not guest.beacon,"older spectator frames clear bonus")
	cabinet.position_ball=Vector2(640.625,480.5)
	cabinet.velocity=Vector2(479,64)
	var escaped:=false
	for i in 240:
		cabinet.step()
		if cabinet.position_ball.y<380. or cabinet.position_ball.y>550.:
			escaped=true
			break
	check(escaped,"historical repeating sling orbit exits in under a second")
	cabinet.sling_chain=2
	cabinet.position_ball=Vector2(512,480)
	cabinet.velocity=Vector2(-500,0)
	cabinet.step()
	check(cabinet.velocity.x>0. and cabinet.velocity.y>0. and not cabinet.sling_chain,"third sling return feeds the flippers")
	cabinet.set_seat(-1,false,[])

func compare_runs() -> void:
	var path:=OS.get_environment("RRO_PINBALL_TRACES")
	var rows:=[]
	var longest:=0
	var wins:=0
	for charge in range(1,183):
		cabinet.set_seat(0,false,[])
		cabinet.held_keys=Pin.KEY_FIRE
		for i in charge:cabinet.network_step()
		cabinet.held_keys=0
		var samples:=[]
		for batch in 180:
			for t in 40:cabinet.network_step()
			if path:samples.append(cabinet.pack_state())
			longest=maxi(longest,batch+1)
			if cabinet.phase!=Pin.ROLLING:break
		check(cabinet.phase!=Pin.ROLLING,"unaided ball did not exit after charge "+str(charge))
		if cabinet.jackpots:wins+=1
		if path:rows.append(samples)
	check(wins>0,"jackpot reachable in ordinary play")
	print("182 powers, longest unattended shot ",longest/6.," s, jackpots on ",wins)
	if path:
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(rows))
		file.close()

func run() -> void:
	if OS.get_cmdline_user_args():output=OS.get_cmdline_user_args()[0]
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var mixer:=preload("res://scripts/sound.gd").new()
	root.add_child(mixer)
	cabinet.sound=mixer
	var began:=Time.get_ticks_usec()
	root.add_child(cabinet)
	print("Initial assembly ",Time.get_ticks_usec()-began," us")
	cabinet.set_process(false)
	await shot("ready")
	click(Vector2(1108,591),true)
	tick(cabinet,.80)
	check(cabinet.power>.72,"physical spring pull")
	await shot("pull")
	click(Vector2(1108,591),false)
	check(cabinet.velocity.y < -1400 and cabinet.phase==Pin.ROLLING,"first shot")
	var state:=cabinet.pack_state()
	var bytes:=JSON.stringify(state).length()
	check(bytes<2048 and state.all(func(n):return n is int),"compact frame")
	guest.watching=true
	root.add_child(guest)
	guest.hide()
	guest.set_process(false)
	guest.accept_state(JSON.parse_string(JSON.stringify(state)))
	check(guest.pack_state()==state,"spectator roundtrip")
	var initial:=guest.pack_state()
	guest.accept_state([1,"bad"])
	guest.accept_state([1])
	var hostile:=state.duplicate()
	hostile[12]="invalid"
	guest.accept_state(hostile)
	var input:=InputEventKey.new()
	input.pressed=true
	input.keycode=KEY_SPACE
	guest._gui_input(input)
	check(initial==guest.pack_state() and not guest.held_keys,"read only, rejects malformed frames")
	tick(cabinet,.18)
	guest.accept_state(cabinet.pack_state())
	cabinet.hide()
	guest.show()
	var before:=guest.position_ball
	tick(guest,.07)
	check(guest.position_ball!=before and guest.position_ball!=cabinet.position_ball,"spectator interpolation")
	tick(guest,.13)
	check(guest.position_ball.distance_to(cabinet.position_ball)<.12,"spectator catches up")
	await shot("watch")
	guest.hide()
	cabinet.show()
	cabinet.grab_focus()
	var speed:=0.
	var struck:=false
	for i in 600:
		tick(cabinet,1./60.)
		speed=maxf(speed,cabinet.velocity.length())
		if not struck and cabinet.score:
			struck=true
			await shot("buoy")
		if cabinet.phase!=Pin.ROLLING:break
	print("First shot ",cabinet.score," speed ",speed," gate ",cabinet.gate)
	check(cabinet.gate and struck,"launch clears one way gate and scores")
	for n in 3:
		cabinet.position_ball=Pin.LIGHTS[n]+Vector2(0,-40.)
		cabinet.velocity=Vector2.DOWN*410.
		cabinet.phase=Pin.ROLLING
		cabinet.lit.fill(0.)
		cabinet.step()
		check(cabinet.velocity.y< -970.,"bumper eject")
	check(cabinet.multiplier>=2 and cabinet.score>=3000,"three lights raise the stake")
	await shot("bonus")
	cabinet.position_ball=Vector2(567.,590.)
	cabinet.velocity=Vector2(0,220.)
	key(KEY_LEFT,true)
	tick(cabinet,.066)
	check(cabinet.velocity.y< -410. and cabinet.angles[0]<0.,"flipper transfers velocity")
	key(KEY_LEFT,false)
	controls()
	features()
	cabinet.ball_number=1
	for i in 4:
		cabinet.velocity=Vector2.DOWN*475.
		cabinet.position_ball=Vector2(612.,663.)
		cabinet.saver=.8 if i==0 else 0.
		cabinet.phase=Pin.ROLLING
		tick(cabinet,1.6)
		if i==0:check(cabinet.ball_number==1 and cabinet.saved,"one early save")
	check(cabinet.phase==Pin.OVER and cabinet.ball_number==3,"drain and game over")
	await shot("over")
	key(KEY_SPACE,true)
	tick(cabinet,.3)
	key(KEY_SPACE,false)
	check(cabinet.ball_number==1 and cabinet.phase==Pin.ROLLING and not cabinet.score and cabinet.best,"replay")
	cabinet.sound=null
	var strong:=0
	var stuck:=0
	var probed:=0
	var started:=Time.get_ticks_usec()
	for i in 31:
		cabinet.set_seat(-1,false,[])
		cabinet.power=i/30.
		cabinet.position_ball+=Vector2.DOWN*52.*cabinet.power
		cabinet.charging=true
		cabinet.check_plunger()
		for frame in 900:
			tick(cabinet,1./60.)
			probed+=1
			if cabinet.phase!=Pin.ROLLING:break
			var p:=cabinet.position_ball
			if p.x<380. or p.x>898. or p.y<27.:
				check(false,"containment "+str(i)+" "+str(p))
				break
		if cabinet.phase==Pin.ROLLING:stuck+=1
		if cabinet.score:strong+=1
	print("Shot test ",strong," scored / 31   active after 15s ",stuck,"   avg frame ",(Time.get_ticks_usec()-started)/maxi(1,probed)," us   snapshot ",bytes," bytes")
	check(strong>=12 and stuck<8,"range of playable shots")
	compare_runs()
	cabinet.free()
	guest.free()
	mixer.free()
	for frame in 8:await process_frame
	print("Pinball checks ",errors)
	quit(1 if errors else 0)
