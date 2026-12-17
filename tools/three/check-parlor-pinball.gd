extends SceneTree
## Isolated High Tide playthrough with projected inputs and a spectator.
const Pin=preload("res://scripts/parlor_pinball.gd")
var errors:=[]
var cabinet:=Pin.new()
var guest:=Pin.new()
var output:=""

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

func key(k:Key,down:bool) -> void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.pressed=down
	root.push_input(e,true)

func click(p:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=p
	e.global_position=p
	root.push_input(e,true)

func tick(c,seconds:float) -> void:
	var n:=roundi(seconds*60)
	for i in n:c._process(1./60.)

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
		check(cabinet.velocity.y<0,"bumper eject")
	check(cabinet.multiplier>=2 and cabinet.score>=3000,"three lights raise the stake")
	await shot("bonus")
	cabinet.position_ball=Vector2(567.,590.)
	cabinet.velocity=Vector2(0,220.)
	key(KEY_LEFT,true)
	tick(cabinet,.066)
	check(cabinet.velocity.y< -410. and cabinet.angles[0]<0.,"flipper transfers velocity")
	key(KEY_LEFT,false)
	click(Vector2(999,451),true)
	tick(cabinet,.1)
	check(cabinet.angles[1]<0. and cabinet.angles[0]>0.,"right bat by mouse")
	click(Vector2(999,451),false)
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
		cabinet.serve()
		cabinet.score=0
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
	cabinet.free()
	guest.free()
	mixer.free()
	for frame in 8:await process_frame
	print("Pinball checks ",errors)
	quit(1 if errors else 0)
