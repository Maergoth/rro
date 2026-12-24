extends "res://../../tools/three/check-bar-work.gd"
## Real projection, gestures and command callbacks. No server, saves or renderer.
var status:=""
var routes:=0

func show_status(message:String) -> void:
	status=message

func run() -> void:
	create_timer(20.).timeout.connect(quit.bind(1))
	realtime=self
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(current_floor)
	current_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_floor.iso=iso
	current_floor.add_child(iso)
	iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	iso.playable=true
	iso.set_process(false)
	practice_recipe={"id":"island","label":"Island punch","ingredients":[
		{"id":"rum","label":"Rum","ml":45,"mlPerSec":45},
		{"id":"pineapple","label":"Pineapple","ml":120,"mlPerSec":90},
		{"id":"lime","label":"Lime","ml":15,"mlPerSec":45}],
		"blendMs":3400,"garnish":"Lime","color":"ffab36","glass":"hurricane","alcoholic":true}
	root.add_child(panel)
	panel.setup_training(self,practice_recipe.duplicate(true))
	await process_frame
	panel._process(.01)
	var start:=Time.get_ticks_usec()
	_routes()
	var model:=panel.camera._rig.get_parent() as Node3D
	model.rotation.y=PI*.5
	model.scale.x=1.25
	panel.camera.update(0.)
	_routes()
	var duration:=Time.get_ticks_usec()-start
	_soft()
	_break(true)
	assert(panel.training and sent.is_empty())
	panel._process(1.)
	assert(not panel.pending and not panel.pours and panel.can_pick(2))
	assert(panel.camera._rig.get_parent().get_node("Bottle2").visible)
	panel.close()
	await process_frame
	await _shift()
	current_floor.queue_free()
	await process_frame
	print("PASS %d bottle routes (%d ms) · shared grip & return · soft stop · hard collision · practice · shift ice & recovery."%[routes,duration/1000])
	quit()

func _routes() -> void:
	var hand:=panel.gestures
	var cam:=panel.camera
	for profile in ["blend","rocks","wine","hurricane","tall"]:
		panel.recipe.blendMs=3400 if profile=="blend" else 0
		panel.recipe.glass=profile
		panel._recipe()
		for i in 3:
			for grip in ["base","label","body","cap"]:
				for steps in [1,3,30]:
					panel._fresh()
					var shape:Dictionary=hand.rack[i]
					var at:Vector2=shape[grip]
					assert(hand._hit(shape.cap-Vector2(0,26))==-1)
					assert(hand._hit(shape.label+Vector2.RIGHT*15.)==i)
					pointer(at,MOUSE_BUTTON_LEFT,true)
					assert(hand.held==i and hand.home==shape.label)
					assert(cam._bottle.transform.is_equal_approx(cam._rest))
					for j in steps:
						cam.motion._last_move=Time.get_ticks_usec()-16000
						pointer(at.lerp(hand.target,(j+1.)/steps))
						assert(cam.motion.contact<0 and not panel.pending)
					assert(hand.aimed)
					pointer(hand.target,MOUSE_BUTTON_RIGHT,true)
					assert(panel.pressed==i and cam._stream.visible)
					pointer(hand.target,MOUSE_BUTTON_RIGHT,false)
					for j in steps:
						cam.motion._last_move=Time.get_ticks_usec()-16000
						pointer(hand.target.lerp(at,(j+1.)/steps))
						assert(cam.motion.contact<0 and not panel.pending)
					assert(hand.lowered_at>=0)
					hand.lowered_at=Time.get_ticks_msec()-hand.SET_DOWN_MS
					pointer(at,MOUSE_BUTTON_LEFT,false)
					assert(hand.held<0 and not panel.pending and panel.pours.size()==1)
					routes+=1
	panel._fresh()

func _soft() -> void:
	var hand:=panel.gestures
	var cam:=panel.camera
	pointer(hand.rack[2].label,MOUSE_BUTTON_LEFT,true)
	var at:=hand._local(cam.bottle_at(1,Vector3.UP*.27))
	cam.motion._last_move=Time.get_ticks_usec()-1000000
	pointer(at)
	assert(cam.motion.contact==1 and hand.held==2 and not hand.aimed and "touching" in panel.hint.text)
	var stopped:=cam._bottle.position
	for i in 4:pointer(at)
	assert(hand.held==2 and not panel.pending and stopped.distance_to(cam._bottle.position)<.015)
	panel._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	return_to_rack()
	assert(not panel.pours and not sent)

func _break(during_pour:bool) -> void:
	var hand:=panel.gestures
	var cam:=panel.camera
	pointer(hand.rack[2].label,MOUSE_BUTTON_LEFT,true)
	if during_pour:
		pointer(hand.target)
		pointer(hand.target,MOUSE_BUTTON_RIGHT,true)
		assert(panel.pressed==2)
	cam.motion._last_move=Time.get_ticks_usec()-12000
	var hit:=hand._local(cam.bottle_at(1,Vector3.UP*.27))
	pointer(hit)
	assert(panel.operation=="break" and hand.held==-1 and panel.pressed==-1 and not cam._stream.visible)
	assert(not panel.can_pick(2) and not cam._rig.get_parent().get_node("Bottle2").visible)
	pointer(hit,MOUSE_BUTTON_LEFT,false)
	pointer(hit,MOUSE_BUTTON_LEFT,true)
	assert(hand.held==-1)

func _open() -> void:
	panel=Work.new()
	root.add_child(panel)
	panel.setup(self,"well")
	panel.camera.update(.5)
	await process_frame
	panel._process(.01)

func _shift() -> void:
	var job:={"id":"A","drinkId":"island","label":"Island punch","server":"Ada","tableLabel":"T1","seat":1,"dueAt":83000,
		"recipe":practice_recipe,"iceUnits":2,"claimedByCharacterId":null,"wellId":null}
	var ice:={"remaining":1,"capacity":36,"crackedAt":0,"hotLeft":0,"loadsLeft":3}
	var bar:={"inventory":[],"ready":[],"tickets":[job],"ice":{"well":ice}}
	latest_snapshot={"serverTime":4000,"shift":{"id":"test","openingQueue":[],"state":"open","openedAt":1000},
		"layout":layout(),"restaurant":{"ownerCharacterId":"lead","isNpc":true},"parties":[],"bar":bar}
	iso.update_snapshot(latest_snapshot)
	iso.eye_level(true)
	await process_frame
	await _open()
	assert(panel.rows[0].disabled and "ice" in panel.row_servers[0].text)
	panel._start_next=true
	panel.refresh(latest_snapshot)
	assert(sent.is_empty() and not panel._start_next)
	ice.remaining=2
	job.claimedByCharacterId="bartender"
	job.wellId="well"
	panel.refresh(latest_snapshot)
	assert(panel.can_pick(2))
	_break(false)
	assert(sent==[["bar.break",{"wellId":"well","ticketId":"A","item":"rum","index":2,"other":1}]])
	command_rejected.emit("1","Stock changed")
	assert(not panel.pending and panel.notice.text=="Stock changed" and panel.can_pick(2))
	assert(panel.camera._rig.get_parent().get_node("Bottle2").visible)
	_break(false)
	command_acknowledged.emit("2",{"broken":true,"wellId":"well"})
	panel._process(1.)
	assert(panel.finished and "hot water" in status and sent.size()==2)
	await process_frame
	await _open()
	_break(false)
	ice.crackedAt=4000
	ice.remaining=0
	ice.hotLeft=3
	job.claimedByCharacterId=null
	job.wellId=null
	panel.refresh(latest_snapshot)
	command_acknowledged.emit("3",{"broken":true,"wellId":"well"})
	panel._process(1.)
	assert(panel.finished and sent.size()==3 and "hot water" in status)
	await process_frame
	ice.hotLeft=0
	panel=Work.new()
	root.add_child(panel)
	panel.setup(self,"well")
	assert(panel.finished and "Bring ice" in status and sent.size()==3)
