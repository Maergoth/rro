extends SceneTree
## Run directly against the client with --script ../../tools/three/check-parlor-pool.gd
## An offscreen run can append -- <capture-directory>.
const Pool=preload("res://scripts/parlor_pool.gd")
const Rack=Pool.Rack
var play:=Pool.new()
var observer:=Pool.new()
var errors:Array[String]=[]
var output:=""

func _initialize() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var args:=OS.get_cmdline_user_args()
	if args:output=args[0]
	run.call_deferred()

func check(value:bool,message:String) -> void:
	if not value:
		errors.append(message)
		push_error(message)

func shot(name:String) -> void:
	if DisplayServer.get_name()=="headless" or not output:return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png"))==OK,"Screenshot "+name)

func click(board:Control,at:Vector2,press:=true,button:=MOUSE_BUTTON_LEFT) -> void:
	var event:=InputEventMouseButton.new()
	event.position=at
	event.pressed=press
	event.button_index=button
	board._gui_input(event)

func key(board:Control,code:Key,press:bool) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=press
	board._gui_input(event)

func solve(rack:Rack) -> void:
	for i in 100:
		if rack.phase!=Rack.Phase.ROLL:break
		rack.advance(.085)
	check(rack.phase!=Rack.Phase.ROLL,"Motion converged")

func practice(two:=false) -> Rack:
	var rack:=Rack.new()
	rack.rack(two)
	rack.shots=1
	rack.p.fill(Vector2.ZERO)
	rack.p[9]=Vector2(640,160)
	rack.p[0]=Vector2(640,370)
	rack.target=9
	return rack

func rules() -> void:
	var eight:=Rack.new()
	eight.eight=true
	eight.rack(true)
	check(eight.p.size()==16 and eight.p[8].y==360 and eight.legal(14) and not eight.legal(8),"Eight-ball formation and open table")
	eight.shots=2
	eight.first=12
	eight.pots.append(12)
	eight.p[12]=Vector2.ZERO
	eight.down=1
	eight.settle()
	check(eight.solids==2 and eight.turn==0 and eight.legal(9) and not eight.legal(2),"Claim stripes with a legal pot")
	eight.first=8
	eight.p[8]=Vector2.ZERO
	eight.settle()
	check(eight.result==Rack.Result.EARLY and eight.turn==1,"Early eight loses")
	eight.rack(true)
	eight.shots=3
	eight.solids=1
	eight.target=8
	eight.first=8
	eight.p[8]=Vector2.ZERO
	eight.down=1
	eight.settle()
	check(eight.phase==Rack.Phase.OVER and eight.result==Rack.Result.WIN and eight.turn==0,"Clear group then win on the eight")
	var solo:=practice()
	solo.strike(Vector2.UP,.4)
	solve(solo)
	check(solo.phase==Rack.Phase.OVER and solo.result==Rack.Result.WIN,"Legal nine in a side pocket wins")
	var duo:=practice(true)
	duo.p[1]=Vector2(640.,227.)
	duo.target=1
	duo.strike(Vector2.UP,.54)
	solve(duo)
	check(duo.phase==Rack.Phase.OVER and duo.result==Rack.Result.WIN and duo.turn==0,"Legal combination wins")
	var wrong:=practice(true)
	wrong.p[1]=Vector2(756,321)
	wrong.target=1
	wrong.strike(Vector2.UP,.4)
	solve(wrong)
	check(wrong.result==Rack.Result.WRONG and wrong.phase==Rack.Phase.HAND and wrong.turn==1,"Illegal combination passes the turn")
	check(wrong.p[9]==Rack.FOOT and not wrong.place(wrong.p[9]) and not wrong.place(Vector2.ZERO),"Re-spot the nine and reject overlaps")
	check(wrong.place(Vector2(580,380)) and not wrong.place(Vector2(500,300)),"Place cue ball once")
	var scratch:=practice()
	scratch.strike(Vector2.DOWN,.53)
	solve(scratch)
	check(scratch.result==Rack.Result.SCRATCH and scratch.phase==Rack.Phase.HAND,"Scratch")
	var failed:=practice()
	failed.shots=Rack.LIMIT-1
	failed.strike(Vector2.LEFT,.1)
	solve(failed)
	check(failed.phase==Rack.Phase.OVER and failed.result==Rack.Result.OUT,"Solo shot limit")
	var small:=practice()
	small.p[0]=small.p[9]+Vector2.DOWN*33.
	small.strike(Vector2.UP,.04)
	solve(small)
	check(small.result==Rack.Result.NO_RAIL and small.phase==Rack.Phase.HAND,"Object must reach a rail")
	var weak:=Rack.new()
	weak.strike(Vector2.RIGHT,.31)
	solve(weak)
	check(weak.result==Rack.Result.SOFT_BREAK,"Soft break")
	var three:=practice(true)
	three.fouls[0]=2
	three.strike(Vector2.LEFT,.08)
	solve(three)
	check(three.result==Rack.Result.THREE and three.turn==1,"Three consecutive fouls lose")
	var rail:=practice(true)
	rail.p[9]=Vector2(720,220)
	rail.strike(Vector2(80,-150).normalized(),.44)
	solve(rail)
	check(rail.result==Rack.Result.PLAY and rail.turn==1,"Legal miss changes player")

func stress() -> void:
	var t0:=Time.get_ticks_usec()
	var escaped:=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=4532
	for i in 240:
		var r:=practice()
		r.p[9]=Vector2(510,304)
		var pocket:Vector2=r.POCKETS[i%6]
		var aim:Vector2=(pocket+Vector2(rng.randf_range(-56.,56.),rng.randf_range(-45.,45.))-r.p[0]).normalized()
		r.strike(aim,rng.randf_range(.35,1.))
		for frame in 74:
			r.advance(.09)
			if r.p[0]!=Vector2.ZERO and not Rack.FIELD.grow(20.).has_point(r.p[0]):
				escaped+=1
				break
			if r.phase!=Rack.Phase.ROLL:break
	check(escaped==0,"%d shots escaped the table"%escaped)
	var solve_ms:=(Time.get_ticks_usec()-t0)/240000.
	t0=Time.get_ticks_usec()
	for n in 10:
		var rack:=Rack.new()
		rack.strike(Vector2.RIGHT,1.)
		for i in 500:
			rack.step()
	print("Pool physics  ",solve_ms," ms / complete shot   ",(Time.get_ticks_usec()-t0)/5000.," µs / full rack step")

func run() -> void:
	seed(1137)
	var t0:=Time.get_ticks_usec()
	play.size=Vector2(1280,720)
	root.add_child(play)
	print("Pool first setup ",(Time.get_ticks_usec()-t0)*.001," ms")
	var r:=play.table
	var hand:=Vector2(839,360)
	check(r.guide(Vector2.RIGHT).number==1 and r.guide(Vector2.UP).number==-1,"First contact forecast")
	await shot("pool-table")
	click(play,Pool.RULES.get_center())
	await shot("pool-rules")
	click(play,Pool.AGAIN.get_center())
	check(play.dialog==Pool.Dialog.NONE,"Rules close")
	click(play,Pool.MODE.get_center())
	check(r.duo,"Local two-player mode")
	click(play,hand)
	play.aim(hand-Vector2(130,0))
	await shot("pool-aim")
	check(play.power>.79 and play.pulling,"Draw cue")
	click(play,hand,true,MOUSE_BUTTON_RIGHT)
	check(not play.pulling and not r.shots,"Abort stroke")
	click(play,hand)
	click(play,hand-Vector2(165,0),false)
	check(r.phase==Rack.Phase.ROLL and r.shots==1,"Mouse release strikes")
	observer.watching=true
	observer.size=play.size
	observer.hide()
	root.add_child(observer)
	var packet:=play.pack_state()
	print("Pool break snapshot bytes ",JSON.stringify(packet).length())
	check(packet.size()==56 and JSON.stringify(packet).length()<2048,"Packet budget")
	observer.accept_state(JSON.parse_string(JSON.stringify(packet)))
	var old:=observer.table.p[0]
	play._process(.08)
	observer.accept_state(play.pack_state())
	observer._process(.08)
	check(observer.table.p[0].x>old.x and observer.table.p[0].x<r.p[0].x,"Spectator interpolation")
	observer._process(.09)
	check(observer.table.p[0].distance_to(r.p[0])<.16,"Viewer settles at host position")
	observer.accept_state([1,2,3])
	packet[6]=99
	observer.accept_state(packet)
	check(observer.table.target==1,"Reject malformed packets")
	solve(r)
	check(r.first==1 and r.railed>0 and r.result!=Rack.Result.SOFT_BREAK,"Full break spreads the rack")
	observer.accept_state(play.pack_state())
	observer._process(.2)
	play.hide()
	observer.show()
	await shot("pool-spectator")
	click(observer,hand)
	key(observer,KEY_SPACE,true)
	check(not observer.pulling and not observer.charging and observer.table.shots==1,"Observers cannot shoot")
	observer.hide()
	play.show()
	click(play,Pool.RESET.get_center())
	check(play.dialog==Pool.Dialog.RESTART,"Re-rack needs confirmation")
	click(play,Pool.NO.get_center())
	check(r.shots==1 and play.dialog==Pool.Dialog.NONE,"Cancel leaves layout intact")
	click(play,Pool.RESET.get_center())
	click(play,Pool.YES.get_center())
	check(not r.shots and r.duo,"Reset preserves game mode")
	key(play,KEY_LEFT,true)
	key(play,KEY_SPACE,true)
	play._process(.4)
	play.cancel()
	key(play,KEY_SPACE,false)
	check(not r.shots and play.axis.y<0.,"Interrupted keyboard stroke")
	key(play,KEY_SPACE,true)
	play._process(.82)
	key(play,KEY_SPACE,false)
	check(r.shots==1 and r.phase==Rack.Phase.ROLL,"Keyboard strike")
	solve(r)
	r.phase=Rack.Phase.HAND
	r.result=Rack.Result.SCRATCH
	r.p[0]=Vector2.ZERO
	play.aim(Vector2(406,312))
	await shot("pool-hand")
	click(play,r.p[1])
	check(r.phase==Rack.Phase.HAND,"Blocked placement")
	click(play,Vector2(421,341))
	check(r.phase==Rack.Phase.AIM,"Ball in hand")
	r.phase=Rack.Phase.OVER
	r.result=Rack.Result.WIN
	play.queue_redraw()
	await shot("pool-win")
	click(play,Pool.AGAIN.get_center())
	check(not r.shots and r.phase==Rack.Phase.AIM,"Restart from win")
	click(play,Pool.FORMAT.get_center())
	check(r.eight and play.pack_state().size()==81,"Switch rule sets")
	key(play,KEY_SPACE,true)
	play._process(.55)
	key(play,KEY_SPACE,false)
	var replay:Dictionary=play.stroke.duplicate(true)
	replay.elapsed=125
	observer.play_replay(replay)
	observer._process(.025)
	check(observer.replaying and observer.table.p[0].x>r.HEAD.x,"Late spectator advances from strike time")
	solve(r)
	observer.accept_state(play.pack_state())
	check(not observer.replaying and observer.table.p==r.p and observer.table.phase==r.phase,"Reconcile all sixteen balls at rest")
	rules()
	stress()
	play.queue_free()
	observer.queue_free()
	await process_frame
	await create_timer(.08).timeout
	print("Pool checks ",errors)
	quit(0 if errors.is_empty() else 1)
