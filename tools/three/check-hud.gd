extends SceneTree
var room:=preload("res://scripts/restaurant_floor.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var current_role_id:="manager"
var bootstrap:={"character":{}}
var realtime
var current_shift_id:="test"
var status:=""
func show_status(message:String) -> void:status=message
var attempted:=""
var exits:=0
func send_movement(direction:Vector2) -> void:
	assert(direction==Vector2.ZERO)

func check_upkeep() -> void:
	var saved:=hud.data
	var lens:=room.iso.lens
	var pose:=lens.transform
	var start:=room.motion.position
	var basin:Dictionary=hud.events.filter(func(e):return e.key=="restroom")[0]
	approach(basin)
	hud.data=saved.merged({"sanitation":{"restroom":{"paper":9,"soap":3,"towels":7,"capacity":12,"cleanliness":53}}},true)
	var point:Vector3=basin.point
	lens.position=Vector3(room.motion.position.x*.5,1.62,room.motion.position.y*.5)
	lens.look_at(room.iso.washroom.pumps[basin.basin].global_position+Vector3.UP*.12)
	var supplies:=hud._restroom_aim(basin,lens)
	assert(supplies.get("upkeep")=="restroom-supplies" and "Soap 3" in supplies.title)
	hud._select(supplies)
	assert(attempted=="floor.restroom" and attempted_body.surface=="restroom-supplies")
	hud.data.sanitation.restroom.merge({"paper":12,"towels":12,"soap":12},true)
	attempted=""
	hud._select(hud._restroom_aim(basin,lens))
	assert(not attempted and "Supplies full" in status)
	lens.look_at(Vector3(point.x,.36,point.z))
	hud._select(hud._restroom_aim(basin,lens))
	assert(attempted=="floor.restroom" and attempted_body.surface=="restroom")
	lens.look_at(Vector3(point.x,.84,point.z))
	assert(not hud._restroom_aim(basin,lens).get("upkeep"))
	hud.data=saved
	lens.transform=pose
	room.motion.position=start
	attempted=""
	print("Pump restock, full supplies, cabinet cleaning and tap separation passed")

func exit_restaurant_to_street() -> void:
	exits+=1

func check_exit() -> void:
	var door:Dictionary=hud.data.layout.entrance
	var pt:=Vector2(door.x,door.y)
	var normal:Vector2={"north":Vector2.UP,"south":Vector2.DOWN,"west":Vector2.LEFT,"east":Vector2.RIGHT}[door.edge]
	var start:=room.motion.position
	var saved_events:Array=hud.events
	hud.events=[]
	room.motion.position=pt-normal
	room.look_yaw=atan2(-normal.x,-normal.y)
	room.look_pitch=0.
	hud._process(.01)
	assert(not hud._at_clock())
	var stand:Dictionary=saved_events.filter(func(e):return e.key=="host-stand")[0]
	hud.events=[stand]
	approach(stand)
	aim(stand,room.motion.position)
	assert(hud.info.visible and "Clock out" in hud.info.text,str(hud.info.text," / ",hud.focus))
	key(KEY_F)
	hud._process(.05)
	room.look_yaw+=PI
	hud._process(.05)
	assert(hud.exit_progress<0. and exits==0 and not hud._at_clock())
	aim(stand,room.motion.position)
	key(KEY_F)
	var up:=InputEventKey.new()
	up.keycode=KEY_F
	hud._input(up)
	assert(hud.exit_progress<0.)
	key(KEY_F)
	for i in 9:hud._process(.1)
	assert(exits==1)
	room.motion.position=start
	hud.events=saved_events

var attempted_body:={}
var started:=""
var drink_loads:Array=[]
func begin_activity(t:Dictionary) -> void:
	started=t.id
	drink_loads=t.get("drinkLoads",[])
var dialog_open:=false
var synthetic_focus:=true
var clock_offset:=0
var game_menu
var current_floor
func _blocking_panel_open() -> bool:return dialog_open or is_instance_valid(game_menu)
func floor_dialog_open() -> bool:return _blocking_panel_open()
func open_game_menu(restore:Callable) -> void:
	current_floor=room
	room.visits_blocked=true
	game_menu=preload("res://scripts/game_menu.gd").new()
	root.add_child(game_menu)
	game_menu.setup(self,restore)
signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,message:String)
func send_command(action:String,_shift:String,_body:Dictionary) -> String:
	# No acknowledgement. Even a rejected command must give control back.
	attempted=action
	attempted_body=_body
	return "sample-"+action
func key(code:Key,repeat:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.echo=repeat
	event.pressed=true
	if is_instance_valid(game_menu):game_menu._input(event)
	else:hud._input(event)

func approach(place:Dictionary) -> void:
	# Pick a walkable aisle square in reach, with no partition in the way.
	for cell in room.iso.coworkers.cells:
		room.motion.position=Vector2(cell)+Vector2(.5,.5)
		if hud._in_reach(place):return
	assert(false,"Could not reach "+str(place.title))

func aim(place:Dictionary,from:Vector2) -> void:
	room.motion.position=from
	var ray:Vector3=place.point-Vector3(from.x*.5,preload("res://scripts/local_walk.gd").EYE,from.y*.5)
	room.look_yaw=atan2(-ray.x,-ray.z)
	room.look_pitch=asin(ray.normalized().y)
	hud._process(.016)

func check_direction(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	# The mirrored point behind the grill can be inside the walk-in.
	# Isolate the work sides here, and test the cooler separately.
	s.layout.erase("walkIn")
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	s.parties[0].tableLabel="T4+T7+T5"
	s.parties[0].size=9
	s.parties[0].drinksServed=false
	hud.refresh(s)
	var original:=room.motion.position
	var places:=hud.events
	for kind in ["table","range"]:
		var place:Dictionary=places.filter(func(e):return e.key==kind).front()
		var spots:Array=s.layout.interactionPoints[place.objectId]
		assert(not spots.is_empty())
		var point:=Vector2(spots[0].x,spots[0].y)
		var center:=Vector2(place.point.x,place.point.z)*2.
		# Isolate one counter so no intervening furniture can steal the ray.
		hud.events=[place]
		s.layout.interactionPoints[place.objectId]=[spots[0]]
		s.layout.walls=[]
		var stop:={"objectId":place.objectId,"x":center.x,"y":center.y,"reach":place.reach}
		var behind:=2.*center-point
		aim(place,behind)
		assert(hud.focus.is_empty() and not hud.info.visible and not hud.hint_object)
		assert(not hud.can_start({"context":{},"stop":stop}))
		key(KEY_E,true)
		assert(not hud.hint_object and hud.rings.all(func(r):return not r.visible))
		key(KEY_E)
		assert(not is_instance_valid(hud.picker) and room.motion.position==behind and attempted=="")
		assert(hud.rings[0].visible and is_equal_approx(hud.rings[0].scale.x,s.layout.interactionRadius*.5))
		assert(hud.rings[0].cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var alpha:float=hud.ring_paint.albedo_color.a
		assert(alpha>0. and alpha<=.25 and not hud.ring_paint.no_depth_test)
		hud._process(.72)
		assert(hud.ring_paint.albedo_color.a<alpha)
		hud._process(.3)
		assert(not hud.rings[0].visible and not hud.hint_object)
		# Aiming alone never renews the hint, including in front of a distant object.
		var away:=center+(point-center).normalized()*5.
		# The grill's central worktop sits below the nominal action prompt.
		var worktop:Dictionary=place.duplicate()
		worktop.point.y=place.bounds.end.y*.85
		aim(worktop,away)
		assert(not hud.focus and not hud.rings[0].visible)
		hud._input(click)
		assert(hud.rings[0].visible and room.motion.position==away and attempted=="")
		if DisplayServer.get_name()!="headless":await capture("missed-"+kind)
		key(KEY_ESCAPE)
		assert(is_instance_valid(game_menu) and not hud.rings[0].visible)
		key(KEY_E)
		hud._input(click)
		assert(not hud.hint_object and attempted=="")
		key(KEY_ESCAPE)
		aim(worktop,away)
		assert(not hud.rings[0].visible)
		hud._input(click)
		assert(hud.rings[0].visible)
		aim(place,point)
		assert(hud.focus==place and hud.info.text.begins_with("E ") and not hud.rings[0].visible)
		assert(hud._at_stop(stop))
		if kind=="table":
			hud.profile.prompt.filter=1
			aim(place,point)
			assert(not hud.info.visible and hud.focus==place)
			var saved_hygiene:Dictionary=s.get("hygiene",{})
			s.hygiene={"washingUntil":hud._server_now()+10000,"dirty":true}
			aim(place,point)
			assert(hud.info.visible and "Stay at the sink" in hud.info.text)
			s.hygiene=saved_hygiene
			hud.profile.prompt.filter=0
			key(KEY_E)
			assert(not hud.hint_object and not hud.rings[0].visible)
			var labels:=hud.picker.find_children("*","Label",true,false)
			assert(labels.any(func(l):return l.text=="Table"))
			assert(not labels.any(func(l):return l.text.contains("T4") or l.text.contains("Party of")))
			assert(hud.actions[0].text=="Check table")
			key(KEY_ESCAPE)
		else:assert(hud.stove_in_reach(place.objectId)==place.objectId)
		var edge:="east" if center.x>point.x else "west"
		if absf(center.y-point.y)>absf(center.x-point.x):edge="south" if center.y>point.y else "north"
		s.layout.walls=[{"x":floori(point.x),"y":floori(point.y),"edge":edge,"openingType":"solid"}]
		aim(place,point)
		key(KEY_E)
		hud._input(click)
		assert(not hud.rings[0].visible and hud.focus.is_empty() and not hud._at_stop(stop))
		# From behind the counter the object is visible but its working side is occluded.
		aim(place,behind)
		key(KEY_E)
		assert(not hud.rings[0].visible and not hud.hint_object)
		s.layout.walls=[]
		place.preview=true
		aim(place,behind)
		hud._input(click)
		assert(not hud.hint_object and not hud.rings[0].visible)
		place.erase("preview")
		if kind=="range":
			var burners:Array=s.kitchen.burners
			s.kitchen.burners=[{"applianceId":place.objectId,"workerId":"someone","attended":true}]
			aim(place,behind)
			key(KEY_E)
			assert(not hud.hint_object and not hud.rings[0].visible)
			s.kitchen.burners=burners
		s.layout.interactionPoints[place.objectId]=[]
		aim(place,point)
		key(KEY_E)
		assert(not hud.rings[0].visible and not hud._in_reach(place))
		assert(not is_instance_valid(hud.picker) and not attempted and not started)
	room.motion.position=original
	hud.refresh(data)

func check_switch(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	# The saved venue's real switch must be accessible from its room.
	var panel:Dictionary=hud.events.filter(func(place):return place.key=="light-switch").front()
	var wall:Dictionary=data.layout.lightSwitch
	aim(panel,Vector2(wall.x,wall.y)+Vector2(wall.dx,wall.dy)*.5)
	assert(hud.focus==panel and not hud.hint_object,str(hud.focus.get("key","")," / ",hud.info.text," / ",hud.hint_object))
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	hud._input(press)
	assert(hud.dragging_light and not is_instance_valid(hud.picker))
	if DisplayServer.get_name()!="headless":await capture("light-switch")
	key(KEY_ESCAPE)
	# Isolate a known edge to test exact distance, occlusion and approach direction.
	s.layout.lightSwitch={"x":6.5,"y":4,"dx":0,"dy":1}
	s.shift.lightLevel=1
	s.layout.walls=[{"x":6,"y":4,"edge":"north","openingType":"solid"}]
	hud.refresh(s)
	var light:Dictionary=hud.events.filter(func(place):return place.key=="light-switch").front()
	assert(light.point==Vector3(3.25,1.18,2.))
	hud.events=[light]
	for away in [Vector2(6.5,3),Vector2(6.5,7.01)]:
		aim(light,away)
		key(KEY_E)
		assert(not hud.focus and not hud.hint_object and not attempted and not is_instance_valid(hud.picker))
	s.layout.walls.append({"x":6,"y":5,"edge":"north","openingType":"solid"})
	aim(light,Vector2(6.5,6.))
	key(KEY_E)
	assert(not hud.focus and not hud.hint_object and not attempted)
	s.layout.walls.pop_back()
	aim(light,Vector2(6.5,7.))
	assert(hud.focus==light)
	hud._input(press)
	var drag:=InputEventMouseMotion.new()
	drag.relative=Vector2(0,-hud.light_travel)
	var pitch:float=room.look_pitch
	hud._input(drag)
	assert(not attempted and room.look_pitch==pitch and hud.light_position==2.)
	var release:=press.duplicate() as InputEventMouseButton
	release.pressed=false
	hud._input(release)
	assert(attempted=="lighting.set" and attempted_body=={"level":2})
	assert(not is_instance_valid(hud.picker) and not hud.hint_object)
	attempted=""
	aim(light,Vector2(6.5,6.))
	assert(hud.looking)
	hud._input(press)
	# Leaving the room mid-drag cancels the preview and respects the latest snapshot.
	s.shift.lightLevel=2
	hud.refresh(s)
	drag.relative=Vector2(0,hud.light_travel)
	hud._input(drag)
	room.motion.position=Vector2(6.5,3.)
	hud._input(release)
	assert(not attempted and not hud.dragging_light and not is_instance_valid(hud.picker))
	room.motion.position=original
	hud.refresh(data)
	hud._process(.016)

func check_pos(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var terminals:Array=s.layout.pos.terminalIds
	assert(terminals.size() in [1,2] and not s.layout.pos.tablets)
	var guest:Dictionary=s.parties[0]
	guest.checkInRequest={"partyId":guest.id}
	var place:Dictionary=hud.events.filter(func(e):return e.get("objectId")==terminals[0]).front()
	var stop:={"objectId":terminals[0],"objectIds":terminals,"x":place.point.x*2.,"y":place.point.z*2.,"reach":place.reach}
	s.posChecks=[{"partyId":guest.id,"totalCents":1100,"creditCents":0,"discountCents":0,"percent":0,
		"printedAt":null,"lines":[],"locked":false,"ready":true}]
	s.tasks=[{"id":"check","partyId":guest.id,"label":"Payment","challengeKind":"payment","phaseIndex":0,"context":{"checkCents":1100},"stop":stop},
		{"id":"deferred","partyId":guest.id,"activityId":"server-seat-order","label":"Order","challengeKind":"conversation","phaseIndex":1,
		"context":{"deferredOrder":true},"stop":stop}]
	hud.refresh(s)
	var table:Dictionary=hud.events.filter(func(e):return e.party==guest.id).front()
	assert(table.jobs.is_empty() and not table.get("requests"))
	var counters:=hud.events.filter(func(e):return e.get("terminal"))
	assert(counters.size()==terminals.size())
	assert(not hud.events.any(func(e):return e.key in ["host-stand","service-station"] and e.jobs))
	for counter in counters:
		var screen:Node3D=room.iso.placed[counter.objectId]
		assert(screen.visible and counter.key=="pos-terminal" and counter.title=="POS terminal")
		var spots:Array=s.layout.interactionPoints[counter.objectId]
		assert(spots.size()==1)
		var front:=Vector2(spots[0].x,spots[0].y)
		var center:=Vector2(counter.point.x,counter.point.z)*2.
		var walls:Array=s.layout.walls
		s.layout.walls=[]
		hud.events=[counter]
		aim(counter,center*2.-front)
		assert(not hud.focus and not hud.hint_object)
		key(KEY_E)
		assert(hud.hint_object==counter.objectId and not hud.can_start(s.tasks[0]) and not attempted)
		s.layout.walls=walls
		hud.refresh(s)
		if DisplayServer.get_name()!="headless":
			hud._process(1.)
			aim(counter,center+(front-center).normalized()*3.8)
			await capture("career-pos-"+str(terminals.find(counter.objectId)))
		aim(counter,front)
		assert(hud.focus.get("objectId")==counter.objectId and not hud.hint_object,str(counter.objectId," input blocked=",hud.input_blocked()," looking=",hud.looking," focused=",hud.focus.get("objectId")," hint=",hud.hint_object))
		assert(not hud.can_start(s.tasks[0]) and hud.can_start(s.tasks[1]))
		key(KEY_E)
		assert(hud.actions.any(func(b):return b.text=="Guest requests"))
		assert(not hud.picker.find_children("*","Button",true,false).any(func(b):return b.text=="Company computer"))
		hud.picker.get_node("HostFloor").select(table.objectId)
		var orders:=hud.picker.find_child("PosOrders",true,false)
		var buttons:=orders.find_children("*","Button",true,false)
		assert(not buttons.any(func(b):return b.text=="Split & settle"))
		for label in ["Print check","Enter order","Discount"]:
			assert(buttons.any(func(b):return b.text==label),"Missing POS option "+label)
		key(KEY_ESCAPE)
		assert(is_instance_valid(hud.picker) and hud.picker.get_node("HostFloor").selected.is_empty())
		key(KEY_ESCAPE)
		assert(not is_instance_valid(hud.picker))
	s.tasks.resize(1)
	s.posChecks[0].printedAt=s.serverTime
	s.tasks[0].stop={"objectId":table.objectId,"x":table.point.x*2.,"y":table.point.z*2.,"reach":table.reach}
	hud.refresh(s)
	table=hud.events.filter(func(e):return e.party==guest.id).front()
	assert(table.jobs==s.tasks and not hud.can_start(s.tasks[0]))
	var kiosk:Dictionary=hud.events.filter(func(e):return e.get("terminal")).front()
	approach(kiosk)
	hud._select(kiosk)
	hud.picker.get_node("HostFloor").select(table.objectId)
	assert(hud.picker.find_children("*","Label",true,false).any(func(l):return l.text.begins_with("Present the check at ")))
	assert(not hud.picker.find_children("*","Button",true,false).any(func(b):return b.text=="Split & settle"))
	hud._close_picker()
	s.layout.pos.tablets=true
	s.posChecks[0].printedAt=null
	hud.refresh(s)
	assert(hud.events.filter(func(e):return e.get("terminal")).size()==terminals.size())
	assert(not hud.can_start(s.tasks[0]))
	table=hud.events.filter(func(e):return e.party==guest.id).front()
	approach(table)
	assert(hud.can_start(s.tasks[0]) and table.jobs==s.tasks and table.requests)
	hud.open_tablet()
	assert(hud.picker.has_meta("tablet_map"))
	assert(not hud.picker.find_children("*","Button",true,false).any(func(b):return b.text=="Company computer"))
	hud.picker.get_node("HostFloor").select(table.objectId)
	assert(not hud.picker.find_children("*","Button",true,false).any(func(b):return b.text=="Split & settle"))
	hud._close_picker()
	hud._select(table)
	assert(hud.actions.any(func(b):return b.text=="Guest requests"))
	var present=hud.actions.filter(func(b):return b.text=="Present check   ·   $11.00").front()
	present.pressed.emit()
	assert(started=="check")
	started=""
	check_payment(guest)

	room.motion.position=original
	hud.refresh(data)

func check_payment(guest:Dictionary) -> void:
	var before:=Vector2(room.look_yaw,room.look_pitch)
	for grouped in [false,true]:
		var payment=preload("res://scripts/tableside_payment.gd").new()
		var labels:={}
		labels[guest.id]=guest.tableLabel
		payment.activity={"game":{"current_floor":room,"current_task_panel":{"table_names":labels}},"last_seen":{"partyId":guest.id}}
		root.add_child(payment)
		payment.set_meta("party_id",guest.id)
		var request:={"stage":"payment","checkCents":1100,"guests":4,"seats":[1],"seatCents":[200,500,100,300]}
		if grouped:request.checks=[{"from":1,"to":2},{"from":3,"to":4}]
		var answer:=[]
		payment.played.connect(func(choices):answer.append(choices))
		payment.setup({"recipe":{},"sequence":[2,int(grouped)],"service":request},0)
		payment._process(.7)
		assert(payment.bubble.visible and payment.bubble.text and payment.seat==1)
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		click.position=payment.targets[0].get_center()
		payment._gui_input(click)
		assert(answer.is_empty())
		click.position=payment.sources[1].get_center()
		payment._gui_input(click)
		if grouped:assert(payment._payment_preview()=="$7.00    +    $4.00")
		else:assert(payment._payment_preview()=="2 × $5.50")
		click.position=payment.targets[int(grouped)].get_center()
		payment._gui_input(click)
		payment._gui_input(click)
		assert(answer==[[2,int(grouped)]])
		payment.free()
		assert(Vector2(room.look_yaw,room.look_pitch)==before)

func check_badge_projection() -> void:
	# Behind the camera the projected head is lower than the feet. The
	# map overlay must handle both orientations without negative rectangles.
	var lens:=Camera3D.new()
	lens.fov=73.
	lens.position=Vector3(0.,preload("res://scripts/local_walk.gd").EYE,0.)
	root.add_child(lens)
	var check:=preload("res://scripts/floor_checks.gd").new()
	root.add_child(check)
	check.worker_id=room.local_id
	check.size=Vector2(1600,900)
	var scale:=check.size/root.get_visible_rect().size
	check.project=func(p:Vector2,h:float):return lens.unproject_position(Vector3(p.x,h,p.y))*scale
	var state:={"presences":[{"characterId":room.local_id,"kind":"employee","x":0.,"y":0.}],
		"checkSpots":[{"id":"visit","x":0.,"y":4.,"label":"Table","kind":"table"}]}
	for depth in [4.,-4.]:
		state.checkSpots[0].y=depth
		var head:Vector2=check.project.call(Vector2(0.,depth),1.96)
		var feet:Vector2=check.project.call(Vector2(0.,depth),0.)
		assert((head.y>feet.y)==(depth>0.))
		check.update_state(state.duplicate(true))
		assert(check.badges.visit.visible)
	check.size=Vector2(12.,40.)
	check.place_badges()
	assert(not check.badges.visit.visible)
	check.free()
	lens.free()
	# In first person a fresh spot remains available to E, while camera
	# changes, new snapshots and dialog closure never wake the map overlay.
	var updates:=[0]
	var project:=room.visits.project
	room.visits.project=func(_p,_h):
		updates[0]+=1
		return Vector2.ZERO
	room.visits.update_state(state)
	room.visits.set_blocked(true)
	room.visits.set_blocked(false)
	room.visits.place_badges()
	assert(room.can_visit() and room.visits.badges.has("visit"))
	assert(not room.visits.visible and updates[0]==0)
	room.visits.project=project
	room.visits.update_state(room.snapshot)

func check_cached_meters() -> void:
	if DisplayServer.get_name()=="headless":return
	var draws:=[0]
	var count:=func():draws[0]+=1
	hud.flash=0.
	await RenderingServer.frame_post_draw
	hud.draw.connect(count)
	for i in 3:await RenderingServer.frame_post_draw
	assert(draws[0]==0,"Unchanged meters redrawn while standing still")
	hud.flash=1.
	await RenderingServer.frame_post_draw
	assert(draws[0]==1,"Missing cost flash")
	hud.flash=0.
	await RenderingServer.frame_post_draw
	assert(draws[0]==2,"Cost flash never cleared")
	hud.draw.disconnect(count)

const Capture=preload("res://scripts/pointer_capture.gd")
func check_mouse_bounds() -> void:
	var display:=Rect2i(0,0,3840,2160)
	var centered:=Rect2i(1120,630,1600,900)
	assert(Capture.mode(true,centered,display)==Input.MOUSE_MODE_CAPTURED)
	assert(Capture.mode(false,centered,display)==Input.MOUSE_MODE_VISIBLE)
	assert(Capture.mode(true,Rect2i(3307,1788,1600,900),display)==Input.MOUSE_MODE_VISIBLE)
	assert(Capture.mode(true,Rect2i(3487,1890,1059,595),display)==Input.MOUSE_MODE_VISIBLE)
	# A monitor to the left of the primary one uses negative desktop coordinates.
	var secondary:=Rect2i(-1920,0,1920,1080)
	assert(Capture.mode(true,Rect2i(-1760,90,1600,900),secondary)==Input.MOUSE_MODE_CAPTURED)
	assert(Capture.mode(true,Rect2i(-2730,90,1600,900),secondary)==Input.MOUSE_MODE_VISIBLE)

func check_look(active:bool) -> void:
	await process_frame
	await process_frame
	assert(hud.looking==active)
	assert(Capture.simulated(hud))
	assert(Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED)
	var old:=room.look_yaw
	var turn:=InputEventMouseMotion.new()
	turn.relative=Vector2(30,0)
	hud._input(turn)
	assert((old!=room.look_yaw)==active)

func check_stock(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var area:Dictionary=s.layout.walkIn
	var inside:=Vector2(area.x+.5,area.y+.5)
	s.drawers=[
		{"kind":"protein","capacity":80,"used":75,"held":3,"items":[
			{"id":"patty","label":"Patty","reserve":12,"ready":2,"space":3},
			{"id":"steak","label":"Steak","reserve":0,"ready":23,"space":3}]},
		{"kind":"produce","capacity":80,"used":78,"held":1,"items":[
			{"id":"onion","label":"Sliced onions","reserve":10,"ready":39,"space":2},
			{"id":"tomato","label":"Sliced tomatoes","reserve":4,"ready":0,"space":1}]}]
	attempted=""
	room.motion.position=inside
	hud.refresh(s)
	hud._process(.016)
	assert(hud.focus.key=="walk-in")
	key(KEY_E)
	var panel=hud.picker
	assert(panel.item=="patty" and panel.count==1 and panel.limit==8 and "2 free" in panel.capacity.text)
	key(KEY_RIGHT)
	assert(panel.count==2 and "Other stock" in panel.summary.text)
	key(KEY_DOWN)
	assert(panel.take.disabled)
	key(KEY_E)
	assert(attempted=="")
	key(KEY_TAB)
	assert(panel.item=="tomato" and panel.limit==4)
	key(KEY_UP)
	assert(panel.item=="onion" and panel.limit==0)
	key(KEY_DOWN)
	panel.maximum.pressed.emit()
	assert(panel.count==4)
	s.drawers[1].items[1].reserve=2
	hud.refresh(s)
	assert(panel.count==2)
	key(KEY_E,true)
	assert(attempted=="")
	key(KEY_E)
	assert(attempted=="floor.stock" and attempted_body=={"action":"pick","kind":"produce","item":"tomato","count":2})
	assert(not is_instance_valid(hud.picker) and room.motion.position==inside)
	for kind in ["produce","protein"]:
		s.stockCarry={"kind":kind,"label":"Portions","count":2,"item":"tomato" if kind=="produce" else "patty","workerId":room.local_id}
		hud.refresh(s)
		hud._process(.016)
		key(KEY_E)
		assert(attempted_body=={"action":"return"})
		attempted=""
		var station:Dictionary=hud.events.filter(func(e):return e.key==("prep" if kind=="produce" else "range")).front()
		hud.events=[station]
		hud._select(station)
		assert(attempted=="")
		if kind=="protein":
			s.kitchen.burners=[{"workerId":"chef","attended":true,"applianceId":station.applianceId}]
			assert(hud._grill_in_use(station))
		approach(station)
		var standing:=room.motion.position
		aim(station,standing)
		assert(hud.focus==station and "Stock" in hud.info.text)
		key(KEY_E)
		assert(attempted=="floor.stock" and attempted_body=={"action":"drop"} and room.motion.position==standing)
		room.motion.position=inside
	s.erase("stockCarry")
	hud.refresh(s)
	hud._process(.016)
	key(KEY_E)
	assert(is_instance_valid(hud.picker))
	attempted=""
	room.motion.position=Vector2(area.x-1.,area.y)
	key(KEY_E)
	assert(attempted=="" and not is_instance_valid(hud.picker))
	attempted_body={}
	room.motion.position=original
	hud.refresh(data)
	hud._process(.016)

func check_pass_tickets(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var window:Dictionary=s.layout.objects.filter(func(obj):return obj.definitionId=="pass").front()
	window.definitionId="expo-pass-heated"
	var fries:={"sideId":"fries","label":"Fries","hot":true,"needed":1,"ready":0,"cooking":1}
	s.kitchen.sideOrders=[fries]
	s.tasks=[{"id":"waiting","activityId":"chef-plate-inspection","challengeKind":"inspect","label":"Plate","phaseIndex":0,
			"context":{"sideOrders":[fries.duplicate()]}},
		{"id":"tray","challengeKind":"tray","label":"Deliver","phaseIndex":0,"context":{}}]
	var course:={"id":"T1/Entree","server":"Jo","table":"T1","course":"Entree","ready":false,"started":true,
		"dueAt":s.serverTime+20000,"orderedAt":s.serverTime-120000,"items":[]}
	for step in [["board","prep"],["grill","heat"],["partner","held"],["waiting","plate"],["tray","pass"]]:
		course.items.append({"taskId":step[0],"stage":step[1],"name":"Steak","seat":course.items.size()+1,
			"started":true,"ready":step[1]=="pass"})
	s.kitchen.tickets=[course]
	hud.refresh(s)
	var place:Dictionary=hud.events.filter(func(e):return e.key=="pass").front()
	approach(place)
	hud._select(place)
	assert(hud.line_tickets.buttons.keys()==["tray"])
	assert(hud.line_tickets.styles.front().status.text!="Send")
	assert(hud.picker.find_children("*","Label",true,false).any(func(l):return l.text.contains("Fries")))
	assert(course.items.size()==5)
	s.kitchen.sideOrders=[fries.merged({"ready":1,"cooking":0},true)]
	hud.refresh(s)
	assert(hud.line_tickets.buttons.keys()==["waiting","tray"])
	assert(hud.actions.any(func(b):return b.text=="Plate"))
	s.tasks=[]
	hud.refresh(s)
	assert(not is_instance_valid(hud.line_tickets))
	key(KEY_ESCAPE)
	var prep:Dictionary=hud.events.filter(func(e):return e.key=="prep").front()
	approach(prep)
	hud._select(prep)
	assert(hud.line_tickets.buttons.size()==5)
	key(KEY_ESCAPE)
	room.motion.position=original
	hud.refresh(data)

func check_kitchen_stations(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var counter:Dictionary=s.layout.objects.filter(func(obj):return obj.definitionId=="prep").front()
	# Keep the fixture's existing model, work side and walls while exercising both station keys.
	counter.definitionId="prep-table-refrigerated"
	var stop:={"objectId":"elsewhere","objectIds":["elsewhere",counter.id],"x":0.,"y":0.,"reach":2.}
	s.tasks=[{"id":"batch","challengeKind":"prep","activityId":"cook-knife-prep","context":{},"stop":stop,
		"phaseIndex":0,"label":"Prep","ownerRoleId":"cook"}]
	hud.refresh(s)
	var prep:Dictionary=hud.events.filter(func(p):return p.get("objectId")==counter.id).front()
	assert(prep.key=="prep" and prep.title=="Refrigerated prep table" and prep.jobs==s.tasks)
	approach(prep)
	assert(hud.can_start(s.tasks[0]))
	s.tasks=[]
	hud.refresh(s)
	hud._select(hud.events.filter(func(p):return p.get("objectId")==counter.id).front())
	assert(hud.actions.any(func(b):return b.text=="Prep ingredients"))
	key(KEY_ESCAPE)
	counter.definitionId="convection-oven"
	s.kitchen.ovens=[{"id":counter.id,"count":2}]
	s.kitchen.sideOrders=[{"sideId":"asparagus","label":"Charred asparagus","hot":true,"bakeable":true,"seconds":135,
		"needed":0,"ready":0,"cooking":0}]
	s.kitchen.sidePans=[]
	hud.refresh(s)
	var oven:Dictionary=hud.events.filter(func(p):return p.get("objectId")==counter.id).front()
	assert(oven.key=="convection-oven")
	approach(oven)
	hud._select(oven)
	assert(hud.picker.mode=="bake" and hud.picker.choices.size()==4)
	hud.picker.choices[1].pressed.emit()
	assert(attempted=="kitchen.side" and attempted_body=={"action":"bake","applianceId":counter.id,"position":1,"count":2,"sideId":"asparagus"})
	attempted=""
	attempted_body={}
	room.motion.position=original
	key(KEY_ESCAPE)
	hud.refresh(data)
	hud._process(.016)

func check_clean_loads(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	s.tasks=[]
	for i in 3:
		s.tasks.append({"id":"clean-"+str(i),"label":"Store clean dishes","challengeKind":"rack",
			"phaseIndex":0,"ownerRoleId":"dishwasher","context":{"cleanup":"storage","cleanLoad":[i]}})
	s.tasks[0].claimedByCharacterId="another-worker"
	hud.refresh(s)
	var pit:Dictionary=hud.events.filter(func(e):return e.key=="dish-machine").front()
	assert(pit.jobs.size()==1 and pit.jobs[0].id=="clean-1")
	assert(hud.events.filter(func(e):return e.jobs.any(func(j):return j.id.begins_with("clean-"))).size()==1)
	approach(pit)
	hud._select(pit)
	var pickups:=func():return hud.actions.filter(func(b):return b.text=="Pick up clean dishes")
	assert(pickups.call().size()==1)
	s.tasks[1].claimedByCharacterId="second-worker"
	hud.refresh(s)
	assert(pickups.call().size()==1)
	started=""
	pickups.call().front().pressed.emit()
	assert(started=="clean-2")
	s.tasks[1].erase("claimedByCharacterId")
	s.tasks[2].claimedByCharacterId=room.local_id
	s.tasks[2].context.cleanCarried=true
	hud.refresh(s)
	pit=hud.events.filter(func(e):return e.key=="dish-machine").front()
	hud._select(pit)
	assert(pickups.call().is_empty())
	assert(hud.picker.find_children("*","Label",true,false).any(func(l):return l.text=="Return clean dishes to storage"))
	key(KEY_ESCAPE)
	var storage:Dictionary=hud.events.filter(func(e):return e.key in ["pass","service-station"] and e.jobs.any(func(j):return j.id=="clean-2")).front()
	approach(storage)
	hud._select(storage)
	started=""
	hud.actions.filter(func(b):return b.text=="Store clean dishes").front().pressed.emit()
	assert(started=="clean-2")
	started=""
	room.motion.position=original
	hud.refresh(data)

func check_dumpster(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var bin:Dictionary=s.layout.dumpster.target
	var stand:Array=bin.stand
	var tile:=Vector2((stand[0]+stand[2])*.5,(stand[1]+stand[3])*.5)
	var away:=tile-Vector2(bin.dx,bin.dy)*1.65
	s.tasks=[{"id":"carried-bag","label":"Take out trash","challengeKind":"trash","phaseIndex":0,
		"claimedByCharacterId":room.local_id,"context":{"canId":"can","trashBag":true,"bagCarried":true}}]
	hud.refresh(s)
	var place:Dictionary=hud.events.filter(func(e):return e.key=="dumpster").front()
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	attempted=""
	aim(place,away)
	assert(hud._hover().get("key")=="dumpster" and not hud._in_reach(place) and not hud.focus)
	hud._input(click)
	assert(attempted=="" and not is_instance_valid(hud.picker))
	aim(place,tile)
	assert(hud.focus.get("key")=="dumpster" and hud.info.text.contains("Take out trash"))
	hud._input(click)
	assert(attempted=="floor.unload" and attempted_body=={"bagTaskId":"carried-bag","target":"dumpster"})
	assert(not is_instance_valid(hud.picker))
	attempted=""
	room.motion.position=away
	hud._input(click)
	assert(attempted=="")
	aim(place,tile)
	hud.refresh(data)
	hud._input(click)
	assert(attempted=="")
	room.motion.position=original

func check_table_actions(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var party:Dictionary=s.parties.front()
	for step in [["server-contextual-greeting",0,"Greet"],["server-contextual-greeting",1,"Take Drink Order"],
			["server-seat-order",0,"Take Order"],["server-seat-order",1,"Take Order"]]:
		var id:="%s-%d"%[step[0],step[1]]
		s.tasks=[{"id":id,"partyId":party.id,"activityId":step[0],"phaseIndex":step[1],
			"challengeKind":"order","label":"Contextual greeting" if step[0]=="server-contextual-greeting" else "Seat order",
			"context":{"conversation":true}}]
		hud.refresh(s)
		var table:Dictionary=hud.events.filter(func(e):return e.party==party.id).front()
		approach(table)
		hud._select(table)
		var choices:=hud.actions.filter(func(button):return button.text==step[2])
		assert(choices.size()==1,"Missing table action "+step[2])
		choices.front().pressed.emit()
		assert(started==id)
		started=""
	room.motion.position=original
	hud.refresh(data)

func use_place(place:Dictionary) -> void:
	approach(place)
	hud.events=[place]
	aim(place,room.motion.position)
	assert(hud.focus==place)
	key(KEY_E)

func check_discard(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var ticket:={"id":"tray","partyId":s.parties.front().id,"label":"Meal","challengeKind":"tray",
		"phaseIndex":1,"activityId":"server-delivery-seat-match","claimedByCharacterId":room.local_id,"context":{}}
	var cans:Array=s.cleanup.cans
	assert(cans.size()>=2)
	var sort:={"id":"scrape","challengeKind":"trash","label":"Sort waste","phaseIndex":0,
		"context":{"canId":cans[0].id,"worldPosition":{"x":cans[0].x,"y":cans[0].y}}}
	s.tasks=[ticket,sort]
	for context in [{},{"handedOut":[0,2]},{"recook":true,"reorderStage":"deliver"},
			{"drinkOnly":true,"drinkCarried":true,"freePour":true,"drinkLabel":"Orange"}]:
		ticket.context=context
		ticket.phaseIndex=0 if context.get("drinkCarried") else 1
		sort.claimedByCharacterId="coworker" if context.get("recook") else null
		hud.refresh(s)
		var places:Array=hud.events.filter(func(e):return e.get("canId"))
		assert(places.size()==cans.size())
		if context.is_empty():
			# With all other fixtures enabled, every real bin must be aimable.
			for place in places:
				var found:=false
				for cell in room.iso.coworkers.cells:
					var here:=Vector2(cell)+Vector2(.5,.5)
					var distance:=here.distance_to(Vector2(place.point.x,place.point.z)*2.)
					if distance<.7 or distance>2.35:continue
					aim(place,here)
					if hud.focus.get("canId")==place.canId:
						found=true
						break
				assert(found,"Can hidden by a nearby station: "+place.canId)
		for place in places:
			use_place(place)
			assert(hud.actions.front().text=="Discard tray contents")
			assert(hud.actions.size()==(2 if place.canId==cans[0].id and not sort.claimedByCharacterId else 1))
			key(KEY_E)
			assert(not is_instance_valid(hud.picker) and not started)
			assert(attempted=="floor.discard" and attempted_body=={"taskId":"tray","canId":place.canId})
			attempted=""
	# The click must still be valid if the worker moved or the task expired.
	var can:Dictionary=hud.events.front()
	use_place(can)
	room.motion.position=Vector2(-10,-10)
	key(KEY_E)
	assert(not attempted and not is_instance_valid(hud.picker))
	var point:=Vector2(can.point.x,can.point.z)*2.
	var wall:={"x":point.x-.5,"y":point.y-.5,"edge":"west","openingType":"solid"}
	s.layout.walls.append(wall)
	aim(can,point-Vector2.RIGHT)
	key(KEY_E)
	assert(not hud.focus and not attempted and not is_instance_valid(hud.picker))
	s.layout.walls.pop_back()
	use_place(can)
	s.tasks=[sort]
	hud.refresh(s)
	assert(not is_instance_valid(hud.picker) and not attempted)
	hud._discard(can.canId,"tray")
	assert(not attempted)
	# A tray waiting at the pass, someone else's tray and practice food
	# should leave the existing sort action alone.
	s.tasks=[sort,ticket]
	for context in [{},{"practice":true},{"guestChallenge":true},{"handedOut":[1,2]},{"recook":true}]:
		ticket.context=context
		ticket.phaseIndex=1 if context else 0
		ticket.claimedByCharacterId="coworker" if context.get("recook") else room.local_id
		hud.refresh(s)
		assert(not hud.events.any(func(e):return e.get("trayId")))
		use_place(hud.events.filter(func(e):return e.get("canId")).front())
		assert(hud.actions.size()==1 and hud.actions.front().text=="Sort waste")
		key(KEY_ESCAPE)
	room.motion.position=original
	hud.refresh(data)

func check_destinations(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var party:Dictionary=s.parties.front()
	var correct:Dictionary=hud.events.filter(func(e):return e.party==party.id).front()
	# Open-service empty tables may already be available for staff seating.
	var wrong:Dictionary=hud.events.filter(func(e):return e.get("sit") or e.get("preview")).front()
	var ticket:={"id":"tray","partyId":party.id,"label":"Meal","challengeKind":"tray","phaseIndex":0,
		"context":{"writtenTableId":wrong.objectId,"ticketLabel":"T42","guestCount":4}}
	s.tasks=[ticket]
	hud.refresh(s)
	var window:Dictionary=hud.events.filter(func(e):return e.key=="pass").front()
	approach(window)
	hud._select(window)
	assert(hud.actions.any(func(b):return b.text.contains("T42") and not b.text.contains("guests")))
	key(KEY_ESCAPE)
	ticket.phaseIndex=1
	ticket.claimedByCharacterId=room.local_id
	for place in [wrong,correct]:
		hud.refresh(s)
		var target:Dictionary=hud.events.filter(func(e):return e.get("objectId")==place.objectId).front()
		use_place(target)
		assert(not is_instance_valid(hud.picker))
		if place==wrong:
			assert(started=="" and attempted=="table.redirect" and attempted_body=={"taskId":"tray"})
		else:assert(started=="tray" and attempted=="")
		attempted=""
		started=""
	for context in [{"handedOut":[0,2]},{"recook":true,"reorderStage":"deliver"},{"drinkOnly":true,"drinkCarried":true}]:
		ticket.context=context
		hud.refresh(s)
		use_place(hud.events.filter(func(e):return e.party==party.id).front())
		assert(not is_instance_valid(hud.picker) and started=="tray" and not attempted)
		started=""
	# The table has a customer but the carried batch belongs to someone else.
	# Only the server knows whether an interchangeable order is at the pass.
	var other:=ticket.merged({"activityId":"server-delivery-seat-match","ownerRoleId":"server","partyId":"neighbor","id":"alternate","context":{}},true)
	s.tasks=[other]
	hud.refresh(s)
	use_place(hud.events.filter(func(e):return e.party==party.id).front())
	assert(not is_instance_valid(hud.picker) and not started and attempted=="table.serve")
	assert(attempted_body=={"taskId":"alternate","objectId":correct.objectId})
	attempted=""
	s.tasks=[other,ticket]
	hud.refresh(s)
	use_place(hud.events.filter(func(e):return e.party==party.id).front())
	assert(started=="tray" and not attempted and not hud.picker)
	started=""
	for excluded in ["practice","guestChallenge","includeDrink","drinkOnly","handedOut","partialDelivery"]:
		other.context={excluded:[1,0] if excluded=="handedOut" else true}
		assert(not hud._meal_offer(party.id))
	s.tasks=[ticket]
	# A replacement follows the original party to both ends of joined tables.
	party.tables=[{"tableObjectId":correct.objectId},{"tableObjectId":wrong.objectId}]
	ticket.context={"recook":true,"reorderStage":"deliver","writtenTableId":correct.objectId}
	ticket.stop={"tableIds":[correct.objectId,wrong.objectId],"x":correct.point.x*2.,"y":correct.point.z*2.,"reach":correct.reach}
	hud.refresh(s)
	use_place(hud.events.filter(func(e):return e.get("objectId")==wrong.objectId).front())
	assert(hud.can_start(ticket) and not is_instance_valid(hud.picker))
	assert(started=="tray" and not attempted)
	started=""
	ticket.claimedByCharacterId="coworker"
	hud.refresh(s)
	use_place(hud.events.filter(func(e):return e.party==party.id).front())
	assert(is_instance_valid(hud.picker) and not started and not attempted)
	assert(not hud.actions.any(func(b):return b.text=="Deliver food"))
	key(KEY_ESCAPE)
	room.motion.position=original
	hud.refresh(data)

func gun_click(device,at:Vector2,down:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	event.position=at
	device._input(event)

func gun_ice(device,iced:bool) -> void:
	var cam=device.camera
	assert(device.choosing_ice and cam.ice_transition==1.)
	var bin:Vector2=cam.tool_at("ice")
	var bowl:Vector2=cam.tool_at("scoop")
	var glass:Vector2=cam.rim()
	assert(cam.on_tool("ice",bin) and cam.on_tool("scoop",bowl))
	var prior=hud.data.get("bar")
	for state in [{"remaining":0},{"remaining":1,"crackedAt":4200}]:
		hud.data.bar={"ice":{device.unit:state}}
		gun_click(device,bin,true)
		gun_click(device,bin,false)
		assert(device.alert and not device.loaded and not device.scooping)
	if prior==null:hud.data.erase("bar")
	else:hud.data.bar=prior
	gun_click(device,bowl,true)
	gun_click(device,glass,false)
	assert(device.ice_scoops==0 and device.choosing_ice)
	device._process(.4)
	gun_click(device,bin,true)
	assert(device.scooping and device.loaded)
	device.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not device.scooping and device.ice_scoops==0 and not cam.implements.cargo.visible)
	if iced:
		gun_click(device,bowl,true)
		var drag:=InputEventMouseMotion.new()
		drag.position=bin
		device._input(drag)
		assert(device.loaded and cam.implements.cargo.visible)
		gun_click(device,glass,false)
	else:
		gun_click(device,glass,true)
		gun_click(device,glass,false)
	device._process(.6)
	assert(not device.choosing_ice and cam.ice_transition==0.)
	assert(cam.implements.cup_ice.visible==iced and device.ice_scoops==int(iced))

func check_hand_carry(device,gun:bool,limit:int) -> void:
	var canvas:Transform2D=device.get_global_transform_with_canvas()
	var cam=device.camera
	var drop:Vector2=canvas*device.hand.get_center()
	device._process(.2)
	var pickup:Vector2=canvas*device.grip
	assert(device.get_rect().encloses(device.hand) and device.get_rect().has_point(device.grip))
	assert(not device.pads.any(func(b):return b.get_rect().intersects(device.hand)))
	gun_click(device,drop,true)
	gun_click(device,drop,false)
	assert(not device.dragging and not device.carry and not device.committing)
	gun_click(device,pickup,true)
	assert(device.dragging)
	device.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not device.dragging and device.selecting and not device.committing)
	gun_click(device,pickup,true)
	gun_click(device,canvas*Vector2(14,14),false)
	assert(not device.dragging and device.alert and not device.committing)
	for i in 8:device.disabled_pads[i]=true
	device._process(.2)
	gun_click(device,pickup,true)
	var drag:=InputEventMouseMotion.new()
	drag.position=drop
	device._input(drag)
	device._process(.03)
	var carried:Vector2=cam.anchor(cam.cup.position+Vector3.UP*cam.HEIGHT*.5)
	assert(carried.distance_to(drop)<1. and not device.committing,str(carried," ",drop))
	gun_click(device,drop,false)
	device._process(.01)
	assert(device.carry and device.committing and attempted=="task.action")
	assert(attempted_body.destination=="carry" and not attempted_body.has("tapSlot"))
	assert(attempted_body.get("iceScoops",-1)==(int(limit==10) if gun else -1))
	if limit==10:
		command_acknowledged.emit("sample-task.action",{"carrying":"tap"})
		assert(not hud.picker and "Carrying" in status and not room.get_meta("overhead_grill"))
	else:
		command_rejected.emit("sample-task.action","Hands full")
		device._process(.1)
		assert(not device.carry and device.alert=="Hands full" and cam.pad==-1 and not device.committing)
		if gun:
			var sink:Vector2=cam.tool_at("sink")
			assert(device.get_rect().has_point(canvas.affine_inverse()*sink) and cam.on_tool("sink",sink))
			gun_click(device,canvas*device.grip,true)
			gun_click(device,sink,false)
			assert(not device.selecting and attempted=="task.release" and device.alert=="Glass emptied.")
		hud._close_picker()
		assert(attempted=="task.release" and not room.get_meta("overhead_grill"))

func check_free_pour(data:Dictionary) -> void:
	var s:=data.duplicate(true)
	var original:=room.motion.position
	var party:Dictionary=s.parties.front()
	s.erase("softDrinks")
	s.pourMenu=[{"id":"orange","label":"Orange fizz"},{"id":"lime","label":"Lime soda"}]
	s.tasks=[{"id":"unmade","partyId":party.id,"label":"Drinks","challengeKind":"pour",
		"phaseIndex":0,"context":{"deliverGlass":true}}]
	hud.refresh(s)
	var bar:Dictionary=hud.events.filter(func(e):return e.key=="service-station").front()
	use_place(bar)
	assert(hud.fountain_in_reach()==bar.objectId and hud.picker.position.x<32.)
	assert(hud.actions.size()==2 and hud.actions[1].text=="Lime soda")
	hud.actions[1].pressed.emit()
	assert(attempted=="floor.pour" and attempted_body=={"drink":"lime"} and not started)
	attempted=""
	await check_fountain(bar)
	var options:=[]
	for i in 10:options.append({"id":"pop"+str(i),"label":"Soda "+str(i),"color":"8eb3aa","ml":250,"msPerMl":5})
	for gun in [false,true]:
		for limit in [4,10]:
			hud.data.softDrinks=options
			bar.capacity=limit
			# A gun needs a real bar for the hook, bin and drip mat.
			var dispenser:Node3D=room.iso.placed[bar.objectId]
			var well:Node3D
			if gun:
				well=room.iso.bar_art.place(dispenser.get_parent(),dispenser.position,5 if limit==10 else 1)
				well.rotation.y=PI*.5
				well.scale.x=1.25 if limit==10 else 1.
				room.iso.placed[bar.objectId]=well
			assert(hud._dispense(bar,gun))
			var device=hud.picker
			device._process(.5)
			assert(device.lines.size()==limit)
			for i in limit:
				var target:Vector2=device.get_global_transform_with_canvas().affine_inverse()*device.camera.point(i)
				assert(device.lines[i].get_rect().has_point(target) and device.get_rect().has_point(target))
			var right:=InputEventMouseButton.new()
			right.button_index=MOUSE_BUTTON_RIGHT
			right.pressed=true
			if gun:
				right.position=device.camera.rim()
				device._input(right)
				assert(not device.pressing())
			device.lines.back().button_down.emit()
			if gun:
				assert(device.camera.held and not device.request and not device.pressing())
				device._input(right)
				assert(device.pressing() and device.camera.aimed)
			assert(attempted_body.line==limit-1 and attempted_body.drink==options.back().id if limit==10 else attempted_body.drink=="pop3")
			device.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			assert(not device.pressing() and not device.selecting)
			device._process(.5)
			if gun:gun_ice(device,limit==10)
			device.lines[1].button_down.emit()
			if gun:
				right.position=device.camera.anchor(device.Art.GUN)
				device._input(right)
				device.pressed-=120
				right.pressed=false
				device._input(right)
				assert(device.missed_ms>=120 and device.held_ms==0 and device.camera.held)
				right.position=device.camera.rim()
				right.pressed=true
				device._input(right)
				device.pressed-=400
				device._process(.01)
				assert(device.measure.visible and device.measure.text.contains("250 ml") and device.camera.liquid.visible)
				right.pressed=false
				device._input(right)
				assert(not device.pressing() and not device.selecting and device.camera.held)
				right.pressed=true
				device._input(right)
			device.pressed=Time.get_ticks_msec()-1220
			command_acknowledged.emit("sample-floor.pour",{"taskId":"tap"})
			if gun:
				var drop:=InputEventMouseButton.new()
				drop.button_index=MOUSE_BUTTON_LEFT
				drop.pressed=false
				device._input(drop)
				assert(not device.camera.held and not device.pressing())
			else:device.lines[1].button_up.emit()
			device._process(.5)
			assert(device.selecting and device.camera.cup.visible and device.pads[7].visible)
			if gun:
				var saved_bar=hud.data.get("bar")
				hud.data.bar={"ready":[{"wellId":bar.objectId,"slot":1},{"wellId":"different","slot":2}]}
				device.sync()
				device._process(.01)
				assert(not device.pads[0].visible and device.pads[1].visible)
				if saved_bar==null:hud.data.erase("bar")
				else:hud.data.bar=saved_bar
			for pad in device.pads:assert(device.get_rect().has_point(pad.get_rect().get_center()))
			hud.data.tasks.append({"id":"tap","steps":[{"actions":["pour"]}]})
			device.pads[7].pressed.emit()
			device._process(.01)
			assert(attempted=="task.action" and attempted_body.tapSlot==8)
			assert(attempted_body.get("iceScoops",-1)==(int(limit==10) if gun else -1))
			if gun:
				var trace:Dictionary=attempted_body.pours[0]
				assert(trace.inputs[1]>=1620 and trace.elapsedMs>=trace.inputs[1]+120)
			command_rejected.emit("sample-task.action","Occupied")
			assert(not device.committing and device.selecting)
			check_hand_carry(device,gun,limit)
			hud.data.tasks.pop_back()
			if gun:
				room.iso.placed[bar.objectId]=dispenser
				well.queue_free()
			attempted=""
			await process_frame
	hud.data.erase("softDrinks")
	var lime:={"id":"lime","state":"open","label":"Drinks","phaseIndex":0,"challengeKind":"tray","partyId":null,
		"context":{"drinkOnly":true,"freePour":true,"pouredBy":room.local_id,"drinkLabel":"Lime soda","drinkTray":2}}
	var orange:=lime.duplicate(true)
	orange.id="orange"
	orange.context.drinkLabel="Orange fizz"
	orange.context.drinkTray=3
	var other:=lime.duplicate(true)
	other.id="another"
	other.context.pouredBy="another"
	s.tasks=[other,lime]
	hud.refresh(s)
	approach(bar)
	assert(hud.open_drinks() and not is_instance_valid(hud.picker))
	assert(status.contains("Drink ready"))
	s.presences=[{"characterId":room.local_id,"traySize":"large","kind":"employee"}]
	s.tasks.append(orange)
	hud.refresh(s)
	bar=hud.events.filter(func(e):return e.key=="service-station").front()
	assert(bar.glasses.size()==2 and bar.glasses[0].title.contains("2 × Lime soda"))
	assert(hud._drink_batch(bar.rounds,8,"orange")=={"ids":["orange","lime"],"count":5})
	# The target is the actual glass or the little printed ticket below it.
	var at:Vector3=bar.glasses[1].paper.get_center()
	room.iso.lens.look_at(at)
	var stale:=hud.pickups.aimed(bar,room.iso.lens)
	assert(stale.pickup=="orange" and stale.title.contains("Orange fizz"))
	s.tasks.pop_back()
	hud.refresh(s)
	hud._select(stale)
	assert(not started and not attempted and not is_instance_valid(hud.picker))
	s.tasks.append(orange)
	hud.refresh(s)
	bar=hud.events.filter(func(e):return e.key=="service-station").front()
	var current:=hud.pickups.aimed(bar,room.iso.lens)
	hud.pickups.take(hud,current,true)
	assert(not is_instance_valid(hud.picker) and started=="orange" and drink_loads==["lime"] and not orange.has("drinkLoads"))
	started=""
	hud._select(current)
	assert(started=="orange" and drink_loads.is_empty())
	started=""
	s.presences[0].traySize="small"
	hud.pickups.take(hud,current,true)
	assert(started=="orange" and drink_loads.is_empty())
	started=""
	s.presences[0].erase("traySize")
	hud._select(current)
	assert(not started and "kitchen pass" in status)
	s.presences[0].traySize="large"
	var large:=lime.duplicate(true)
	large.id="large"
	large.context.drinkTray=6
	assert(hud._drink_batch([orange,lime,large])=={"ids":["lime","large"],"count":8})
	assert(hud._drink_batch([orange,large]).is_empty())
	large.state="claimed"
	assert(hud._drink_batch([lime,large]).is_empty())
	# Each drink at a well can be its own ticket for a particular seat.
	var cold:=lime.duplicate(true)
	cold.partyId=party.id
	cold.context={"barGlass":"A","barWell":"B","drinkLabel":"Peach tea","drinkOnly":true,"drinkTray":1}
	var hot:=cold.duplicate(true)
	hot.id="hot"
	hot.context.barGlass="C"
	hot.context.drinkLabel="Vanilla latte"
	assert(hud._drink_batch([cold,hot],2)=={"ids":["lime","hot"],"count":2})
	assert(hud._drink_batch([cold,hot],1).is_empty())
	assert(hud._drink_label(hot).contains("Vanilla latte"))
	var rail:=bar.duplicate(true)
	rail.key="bar-well"
	rail.objectId="B"
	rail.jobs=[cold,hot]
	s.layout.interactionPoints["B"]=[]
	s.layout.interactionPoints["B:pickup"]=[{"x":room.motion.position.x,"y":room.motion.position.y}]
	hud.events=[rail]
	# Resolve both physical cups of one shared task without counting the
	# task twice or routing a click to a different free coaster.
	var well:Node3D=room.iso.bar_art.place(room.iso.room,rail.point)
	room.iso.placed.B=well
	room.iso.bar_art.stations.B=well.get_meta("rail")
	cold.context.barGlasses=["A","A2"]
	cold.context.drinkTray=2
	var drinks:=[]
	for n in 3:
		drinks.append({"wellId":"B","id":["A","C","A2"][n],"slot":[2,4,7][n],"drinkId":"peach-tea",
			"glass":"tall","color":"ab874a","label":"Vanilla latte" if n==1 else "Peach tea","tableLabel":"T6","seat":n+1})
	room.iso.bar_art.sync(room.iso,{"bar":{"ready":drinks}})
	hud.pickups.sync(hud)
	assert(rail.glasses.size()==3 and rail.rounds.size()==2)
	var before:Transform3D=room.iso.lens.global_transform
	room.iso.lens.global_position=well.to_global(Vector3(.3,1.58,-1.2))
	room.iso.lens.look_at(well.get_node("Pickup7").global_position+Vector3.UP*.07)
	var selected:=hud.pickups.aimed(rail,room.iso.lens)
	assert(selected.pickup==cold.id and selected.title.contains("Seat 3"))
	hud.pickups.take(hud,selected,true)
	room.iso.lens.global_transform=before
	room.iso.placed.erase("B")
	room.iso.bar_art.stations.erase("B")
	well.free()
	assert(not is_instance_valid(hud.picker) and started=="lime" and drink_loads==["hot"])
	started=""
	var job:={"id":"loose","label":"Drinks","phaseIndex":1,"challengeKind":"tray","partyId":null,
		"claimedByCharacterId":room.local_id,"context":{"drinkOnly":true,"freePour":true,
		"drinkLabel":"Lime soda","drinkCarried":true,"seatPlan":{"seats":[],"targets":[],"sides":[]}}}
	s.tasks=[job,job.duplicate(true)]
	s.tasks[1].id="second"
	hud.refresh(s)
	var target:Dictionary=hud.events.filter(func(e):return e.party==party.id).front()
	use_place(target)
	assert(not is_instance_valid(hud.picker) and not started and attempted=="table.serve")
	assert(attempted_body=={"taskId":"loose","objectId":target.objectId})
	# Keep tray after inspecting a different table leaves the cocktail in hand.
	job.partyId="first-table"
	job.context.looseBar=true
	attempted=""
	hud.refresh(s)
	use_place(hud.events.filter(func(e):return e.party==party.id).front())
	assert(not started and attempted=="table.serve" and attempted_body.taskId=="loose")
	job.context.handedOut=[1]
	assert(not hud._loose_drink(job))
	job.context.erase("handedOut")
	job.context.erase("looseBar")
	job.partyId=null
	attempted=""
	s.tasks[1].partyId=party.id
	s.tasks[1].context.handedOut=[1,0]
	s.tasks[1].context.drinkTray=2
	hud.refresh(s)
	assert(hud._tray_spaces_used()==2)
	use_place(hud.events.filter(func(e):return e.party==party.id).front())
	assert(not is_instance_valid(hud.picker) and not attempted and started=="second")
	started=""
	room.motion.position=original
	hud.refresh(data)

func check_fountain(bar:Dictionary) -> void:
	var camera:=preload("res://scripts/fountain_camera.gd").new()
	var controls:=preload("res://scripts/fountain_pour.gd").new()
	var lens:=room.iso.lens
	var before:=lens.global_transform
	var fov:=lens.fov
	var near_plane:=lens.near
	var processing:=room.is_processing()
	dialog_open=true
	room.set_process(false)
	room.set_meta("overhead_grill",true)
	assert(camera.begin(room,bar.objectId,Rect2(296,182,1008,498)))
	assert(camera.cup.get_parent()==room.iso.placed[bar.objectId])
	camera.update(.41)
	assert(camera.settled and not lens.global_transform.is_equal_approx(before))
	var logged:=[]
	root.add_child(controls)
	controls.size=root.get_visible_rect().size
	controls.mouse_filter=Control.MOUSE_FILTER_IGNORE
	controls.played.connect(func(inputs):logged.append(inputs))
	var recipe:={"kind":"pour","variant":2,"target":1200,"tolerance":130,"sequence":[],
		"recipe":{"ml":240,"phase":0},"mix":{"slots":[0],"parts":[{"label":"Lime soda","ml":240,"msPerMl":5,"color":"7bc838"}]}}
	controls.setup(recipe,0)
	controls.bind_fountain(camera)
	controls._process(0.)
	var tap:Button=controls.buttons.front()
	var tap_position:=camera.point(1)
	assert(tap.visible and tap.get_global_rect().has_point(tap_position))
	assert(controls.get_global_rect().encloses(tap.get_global_rect()))
	assert(not camera.liquid.visible and not camera.stream.visible and camera.band.visible)
	tap.button_down.emit()
	await create_timer(.15).timeout
	var start:float=camera.liquid.scale.y
	assert(camera.stream.visible and camera.liquid.visible and start>0.)
	await create_timer(.37).timeout
	assert(camera.liquid.scale.y>start and camera.liquid.scale.y<camera.HEIGHT)
	var rim:Vector2=room.iso.get_global_transform_with_canvas()*room.iso.project_to_floor(camera.cup.to_global(Vector3.UP*camera.HEIGHT))
	assert(absf(rim.x-tap_position.x)<14. and rim.y>tap_position.y)
	assert(is_equal_approx(camera.liquid.scale.y+camera.stream.scale.y,camera.SPOUT-camera.BOTTOM))
	await capture("fountain-proof")
	tap.button_up.emit()
	await process_frame
	assert(logged.size()==1 and logged[0][0]==0 and logged[0][1]>=350)
	assert(not camera.stream.visible and camera.liquid.visible)
	controls.free()
	camera.finish()
	assert(not is_instance_valid(camera.cup) and not camera.active and lens.global_transform.is_equal_approx(before))
	assert(is_equal_approx(lens.fov,fov) and is_equal_approx(lens.near,near_plane))
	room.remove_meta("overhead_grill")
	room.set_process(processing)
	dialog_open=false

func check_doorway() -> void:
	assert(not room.iso.passages.is_empty())
	var door:Dictionary=room.iso.passages.front()
	var previous:=room.motion.position
	var entrance:Vector3=door.at+door.normal*.72
	room.motion.position=Vector2(entrance.x,entrance.z)*2.
	room.look_yaw=atan2(door.normal.x,door.normal.z)
	room.look_pitch=0.
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	for i in 4:
		await process_frame
		var before:=room.iso.lens.transform
		hud._input(click)
		room.iso.refresh_camera()
		room.iso._see_through()
		assert(room.iso.lens.transform.is_equal_approx(before))
		assert(not door.faded)
		assert(not is_instance_valid(hud.picker))
	room.motion.position=previous
	room.look_pitch=-.20
func _initialize() -> void:
	root.unfocusable=true
	if DisplayServer.get_name()!="headless":
		# Windows may constrain an offscreen window. Render the whole 16:9
		# HUD to its design viewport even when the native window is smaller.
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size=Vector2i(1600,900)
	run.call_deferred()
func show_guest_care() -> void:
	pass
func capture(label:String) -> void:
	for i in 6:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://../../run/models")
	if OS.has_environment("RRO_HUD_CAPTURE_DIR"):dir=OS.get_environment("RRO_HUD_CAPTURE_DIR")
	assert(root.get_texture().get_image().save_png(dir.path_join(label+".png"))==OK)
func run() -> void:
	create_timer(17.).timeout.connect(quit.bind(1))
	check_mouse_bounds()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])).active
	var panel:=Panel.new()
	root.add_child(panel)
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.local_id=data.presences[0].characterId
	room.set_snapshot(data)
	assert(room.enable_3d())
	room.enable_visits(room.local_id)
	room.floor_hud=hud
	room.add_child(hud)
	realtime=self
	hud.shift_strip=Control.new()
	root.add_child(hud.shift_strip)
	hud.shift_strip.hide()
	hud.shift_toggle=Button.new()
	root.add_child(hud.shift_toggle)
	hud.shift_toggle.pressed.connect(func():hud.shift_strip.visible=not hud.shift_strip.visible)
	hud.setup(self,room,panel)
	assert(not panel.visible)
	if DisplayServer.get_name()!="headless":
		# The offscreen window can receive a delayed focus loss or a live
		# mouse event midway through a replay. Only inject fixture inputs.
		hud.set_process_input(false)
		process_frame.connect(func():
			if hud.app_active!=synthetic_focus:
				hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN if synthetic_focus else Node.NOTIFICATION_APPLICATION_FOCUS_OUT))
	await check_look(true)
	check_badge_projection()
	await check_cached_meters()
	assert(room.first_person and room.iso.lens.projection==Camera3D.PROJECTION_PERSPECTIVE)
	key(KEY_V)
	room.iso.refresh_camera()
	assert(room.first_person and room.iso.lens.projection==Camera3D.PROJECTION_PERSPECTIVE)
	assert(hud.events.size()>=4)
	await check_direction(data)
	await check_switch(data)
	await check_pos(data)
	check_table_actions(data)
	check_destinations(data)
	check_discard(data)
	await check_free_pour(data)
	check_clean_loads(data)
	check_dumpster(data)
	check_stock(data)
	check_pass_tickets(data)
	check_kitchen_stations(data)
	assert(not preload("res://scripts/sound.gd").EFFECTS.has("step"))
	await check_doorway()
	check_upkeep()
	hud.profile.prompt.filter=1
	check_exit()
	hud.profile.prompt.filter=0
	var stand:=hud.events.filter(func(e):return e.key=="host-stand")
	assert(not stand.is_empty())
	var seated:=data.duplicate(true)
	seated.hostStand={"rotation":[{"id":"server","name":"Ada","turns":1,"sectionIndex":0}],
		"floorTables":[{"tableObjectId":data.parties[0].tableObjectId,"label":"T7","seats":4,"sat":true,"blocked":false,
			"serverId":"server","serverName":"Ada","sectionIndex":0,"partyId":data.parties[0].id}],
		"tables":[{"tableLabel":"T7","serverId":"server","serverName":"Ada","greeterId":null,"greetedBy":null}]}
	hud.refresh(seated)
	approach(stand.front())
	hud._select(stand.front())
	assert(hud.picker.find_children("*","Label",true,false).any(func(label):return label.text=="Sat"))
	var welcomed:=seated.duplicate(true)
	welcomed.hostStand.tables[0].greeterId="helper"
	welcomed.hostStand.tables[0].greetedBy="Cole"
	hud.refresh(welcomed)
	assert(hud.picker.find_children("*","Label",true,false).any(func(label):return label.text=="Sat"))
	assert(not hud.picker.find_children("*","Label",true,false).any(func(label):return "Cole" in label.text or "Waiting" in label.text))
	key(KEY_ESCAPE)
	var empty:=data.duplicate(true)
	var top:String=empty.parties[0].tableObjectId
	empty.parties=[]
	empty.tasks=[{"id":"wipe","label":"Wipe table","challengeKind":"scrub","phaseIndex":0,"context":{"surface":"table:"+top}}]
	hud.refresh(empty)
	var cleanup:Array=hud.events.filter(func(e):return e.jobs.any(func(j):return j.id=="wipe"))
	assert(cleanup.size()==1 and cleanup[0].key=="table-cleaning")
	approach(cleanup[0])
	hud._select(cleanup[0])
	assert(hud.picker.find_children("*","Button",true,false).any(func(b):return b.text=="Wipe table"))
	key(KEY_ESCAPE)
	var guests:=data.duplicate(true)
	var party:Dictionary=guests.parties.front()
	party.canCheckIn=true
	hud.refresh(guests)
	var table:Dictionary=hud.events.filter(func(e):return e.party==party.id).front()
	approach(table)
	hud._select(table)
	var check_in:=func():return hud.picker.find_children("*","Button",true,false).filter(func(b):return b.text=="Manager check-in")
	assert(check_in.call().size()==1)
	# The tip lead can change while deciding. A stale click must stay local.
	party.canCheckIn=false
	hud.refresh(guests)
	assert(check_in.call().is_empty())
	hud._check_in(table)
	assert(attempted!="table.checkin")
	await check_look(true)
	party.canCheckIn=true
	hud.refresh(guests)
	hud.focus=table
	key(KEY_E)
	assert(root.gui_get_focus_owner()==hud.actions[0])
	key(KEY_E,true)
	assert(is_instance_valid(hud.picker) and attempted!="table.checkin")
	key(KEY_DOWN)
	assert(root.gui_get_focus_owner()==check_in.call().front())
	key(KEY_UP)
	assert(root.gui_get_focus_owner()==hud.actions[0])
	key(KEY_RIGHT)
	assert(root.gui_get_focus_owner()==check_in.call().front())
	key(KEY_E)
	assert(attempted=="table.checkin" and attempted_body=={"partyId":party.id})
	party.checkedIn=true
	hud.refresh(guests)
	hud._select(hud.events.filter(func(e):return e.party==party.id).front())
	assert(check_in.call().is_empty())
	key(KEY_ESCAPE)
	hud.refresh(data)
	await check_look(true)
	await capture("career-floor")
	var jobs:=hud.events.filter(func(e):return not e.jobs.is_empty())
	assert(not jobs.is_empty())
	approach(jobs[0])
	hud._select(jobs[0])
	assert(is_instance_valid(hud.picker))
	await check_look(false)
	key(KEY_ESCAPE)
	assert(not is_instance_valid(hud.picker) and not hud.shift_strip.visible)
	await check_look(true)
	key(KEY_TAB)
	assert(hud.shift_strip.visible)
	key(KEY_ESCAPE)
	assert(not hud.shift_strip.visible and not is_instance_valid(game_menu))
	await check_look(true)
	key(KEY_ESCAPE)
	assert(is_instance_valid(game_menu) and not hud.shift_strip.visible)
	await check_look(false)
	key(KEY_ESCAPE)
	await check_look(true)
	var sinks:=hud.events.filter(func(e):return e.key=="dish-machine")
	approach(sinks[0])
	var dish_data:Dictionary=data.duplicate(true)
	dish_data.erase("floorHints")
	dish_data.cleanup={"dishes":3,"trash":7}
	hud.refresh(dish_data)
	var basin:Dictionary=sinks[0].duplicate()
	basin.jobs=[]
	hud.focus=basin
	key(KEY_E)
	assert(hud.actions.size()==1 and hud.actions[0].text=="Wash hands")
	assert(hud.picker.get_meta("pit_counts").text=="Dirty dishes   3   ·   Waste   7")
	dish_data.cleanup.dishes=9
	hud.refresh(dish_data)
	assert(hud.picker.get_meta("pit_counts").text=="Dirty dishes   9   ·   Waste   7")
	await check_look(false)
	key(KEY_E)
	assert(attempted=="hygiene.wash")
	await check_look(true)
	dialog_open=true
	await check_look(false)
	dialog_open=false
	await check_look(true)
	room.visits_blocked=true
	await check_look(false)
	room.visits_blocked=false
	await check_look(true)
	synthetic_focus=false
	hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await check_look(false)
	synthetic_focus=true
	hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await check_look(true)
	var dest:Vector3=room.iso.map_size.x*.5*Vector3.RIGHT+room.iso.map_size.y*.5*Vector3.BACK
	var point:=Vector3(room.motion.position.x*.5,0,room.motion.position.y*.5)
	var offset:=dest-point
	room.look_yaw=atan2(-offset.x,-offset.z)
	assert(room.first_person)
	assert(not room.iso.actors[room.local_id].actor.visible)
	await capture("career-first-person")
	assert(not panel.visible)
	await check_faces(data)
	print("Verified floor HUD, face labels, missed interaction hints, first-person lock, offscreen cursor safety, doorway clicks, silent movement, Escape, menu, rejected wash, dialogs and focus changes")
	quit()

func aim_face(actor,from:Vector2,local:=Vector3(0.,1.615,.12)) -> void:
	aim({"point":hud.face_name.head_pose(actor)*local},from)

func check_passing_tray(actor,who:String,from:Vector2,carrier:Dictionary,stock:String) -> void:
	var view=room.iso
	aim_face(actor,from)
	var hint=hud.face_name
	assert(hint.visible and hint.text==who)
	assert(Rect2(Vector2.ZERO,hud.size).encloses(hint.get_global_rect()))
	var middle:Vector3=view.lens.global_position.lerp(hint.hit,.5)
	var pixel:Vector2=view.size*.5
	var previous=carrier.get("serving")
	var tray:MeshInstance3D=view.serving_trays.make_load(view.dressing,{},{
		"traySize":stock,"drinkOnly":true,"drinks":[{"id":"water"}]})
	carrier.serving=tray
	# Move the actual meshes across a stationary sight line. Clear space
	# beside the glass and an item behind the diner must not hide a name.
	tray.global_position=middle+Vector3.LEFT*.4
	hint.track(room,pixel)
	assert(hint.visible and hint.text==who)
	tray.global_position=middle-tray.get_aabb().get_center()
	hint.track(room,pixel)
	assert(not hint.visible,"Name visible through a carried tray")
	tray.position.x+=.8
	hint.track(room,pixel)
	assert(hint.visible and hint.text==who)
	var glass:MeshInstance3D=tray.get_child(0)
	tray.global_position=middle-glass.transform*glass.get_aabb().get_center()
	hint.track(room,pixel)
	assert(not hint.visible,"Name visible through a carried glass")
	glass.hide()
	hint.track(room,pixel)
	assert(hint.visible and hint.text==who)
	glass.show()
	tray.global_position=hint.hit+view.lens.global_basis.z*-.5
	hint.track(room,pixel)
	assert(hint.visible and hint.text==who)
	if previous:carrier.serving=previous
	else:carrier.erase("serving")
	tray.free()

func check_faces(data:Dictionary) -> void:
	# Freeze only the world animation for repeatable head turns and occlusion.
	var view=room.iso
	view.set_process(false)
	for group in [view.coworkers.crew,view.diners.guests]:
		for entry in group.values():entry.actor.hide()
	var slot:Dictionary=data.dutySlots.filter(func(row):return row.get("npc") and view.coworkers.crew.has(row.id)).front()
	var staff=view.coworkers.crew[slot.id].actor
	var diner=view.diners.guests.values().front().actor
	var from:=Vector2(8.,7.)
	staff.position=Vector3(4.,0.,1.9)
	staff.rotation=Vector3.ZERO
	staff.pose(0,0.)
	staff.show()
	aim_face(staff,from)
	assert(hud.face_name.visible and hud.face_name.text==slot.npc.name)
	if DisplayServer.get_name()!="headless":await capture("employee-face")
	# Keep the same actor and camera while changing who can authorize stock.
	var original:Dictionary=hud.data
	var venue:Dictionary=data.duplicate(true)
	var boss:Dictionary=venue.dutySlots.filter(func(row):return row.id==slot.id).front()
	boss.npc.homeRoleId="manager"
	venue.shift.state="open"
	venue.shift.closedTraining=false
	hud.data=venue
	aim_face(staff,from)
	assert(hud.focus.get("key")!="manager-stock")
	venue.restaurant.isNpc=true
	aim_face(staff,from)
	assert(hud.focus.get("key")=="manager-stock" and hud.info.text.contains("stock"))
	key(KEY_E)
	assert(attempted=="manager.stock" and attempted_body=={"slot":slot.id})
	aim_face(staff,from+Vector2.DOWN*2.)
	assert(hud.focus.get("key")!="manager-stock")
	venue.shift.closedTraining=true
	aim_face(staff,from)
	assert(hud.focus.get("key")!="manager-stock")
	venue.shift.closedTraining=false
	aim({"point":staff.position+Vector3.UP*.84},from)
	assert(not hud.face_name.visible)
	aim_face(staff,from,Vector3(0.,1.724,.087))
	assert(not hud.face_name.visible)
	staff.rotation.y=PI
	aim_face(staff,from,Vector3(0.,1.615,-.105))
	assert(not hud.face_name.visible)
	assert(hud.focus.get("key")=="manager-stock")
	staff.rotation.y=0.
	staff.orient("Head",Basis(Vector3.UP,.45))
	aim_face(staff,from)
	assert(hud.face_name.visible and hud.face_name.text==slot.npc.name)
	var walls:Array=room.snapshot.layout.walls
	room.snapshot.layout.walls=[{"x":8,"y":5,"edge":"north","openingType":"solid"}]
	aim_face(staff,from)
	assert(not hud.face_name.visible)
	assert(hud.focus.get("key")!="manager-stock")
	room.snapshot.layout.walls=walls
	var cabinet:=Node3D.new()
	view.dressing.add_child(cabinet)
	var wood:=MeshInstance3D.new()
	wood.mesh=BoxMesh.new()
	cabinet.add_child(wood)
	cabinet.position=Vector3(4.,1.2,2.8)
	view.placed["test-blocker"]=cabinet
	aim_face(staff,from)
	assert(not hud.face_name.visible)
	assert(hud.focus.get("key")!="manager-stock")
	hud.data=original
	cabinet.position.y=.15
	aim_face(staff,from)
	assert(hud.face_name.visible)
	view.placed.erase("test-blocker")
	cabinet.free()
	# Aim directly through a stack, then beside it and over it. The handoff
	# label and the empty part of the shelf must not suppress a visible face.
	var tray_model:=Node3D.new()
	view.dressing.add_child(tray_model)
	for fountain in [false,true]:
		var stack:Dictionary=view.serving_trays._rack(tray_model,fountain)
		view.serving_trays.stacks["sight-test"]=stack
		var middle:Vector3=view.lens.global_position.lerp(hud.face_name.hit,.5)
		tray_model.global_position=middle-stack.node.position-stack.pile.get_center()
		aim_face(staff,from)
		assert(not hud.face_name.visible)
		tray_model.position.x+=.36
		aim_face(staff,from)
		assert(hud.face_name.visible)
		tray_model.position+=Vector3(-.36,-.16,0)
		aim_face(staff,from)
		assert(hud.face_name.visible)
		view.serving_trays.stacks.erase("sight-test")
		stack.node.free()
	tray_model.free()
	diner.show()
	diner.position=Vector3(4.,0.,2.72)
	diner.rotation=Vector3(0.,PI,0.)
	diner.pose(0,0.)
	aim_face(staff,from)
	assert(not hud.face_name.visible)
	diner.rotation.y=0.
	aim_face(diner,from)
	var named:Dictionary=view.diners.guests.values().front()
	assert(hud.face_name.visible and hud.face_name.text==named.display_name and named.display_name!="Customer")
	if DisplayServer.get_name()=="headless":
		var previous:=root.size
		var canvas:=root.content_scale_size
		for area in [Vector2i(800,450),Vector2i(3840,2160)]:
			root.content_scale_size=area
			root.size=area
			for i in 3:await process_frame
			assert(hud.size==Vector2(area))
			diner.hide()
			check_passing_tray(staff,slot.npc.name,from,view.coworkers.crew[slot.id],"large")
			diner.show()
			check_passing_tray(diner,named.display_name,from,view.actors[room.local_id],"small")
			assert(hud.face_name.visible and hud.face_name.text==named.display_name)
			assert(hud.face_name.get_theme_font_size("font_size")== (16 if area.x==800 else 32))
			assert(Rect2(Vector2.ZERO,hud.size).encloses(hud.face_name.get_global_rect()))
			check_upkeep()
		root.content_scale_size=canvas
		root.size=previous
		for i in 3:await process_frame
		aim_face(diner,from)
		print("Verified guest and crew names behind moving trays and restroom controls at 800 × 450 and 3840 × 2160.")
	if DisplayServer.get_name()!="headless":await capture("customer-face")
	# A player at the same position should be identified by the public name
	# the shift already exposes, whichever seat or role they have.
	var guest_id=view.diners.guests.keys().front()
	var guest:Dictionary=view.diners.guests[guest_id]
	view.diners.guests.erase(guest_id)
	view.actors["visitor"]={"actor":diner}
	var player:={"name":"Rory Chen","characterId":"visitor","kind":"guest"}
	room.snapshot.presences.append(player)
	aim_face(diner,from)
	assert(hud.face_name.visible and hud.face_name.text==player.name)
	player.kind="employee"
	aim_face(diner,from)
	assert(hud.face_name.visible and hud.face_name.text==player.name)
	# Guests have a free pointer and can aim off the centre of the screen.
	diner.position.x+=.27
	var cursor:Vector2=view.project_to_floor(hud.face_name.head_pose(diner)*Vector3(0.,1.615,.12))
	assert(cursor.distance_to(hud.size*.5)>50. and hud.face_name.identify(room,cursor)==player.name)
	view.actors.erase("visitor")
	room.snapshot.presences.pop_back()
	view.diners.guests[guest_id]=guest
	dialog_open=true
	hud._process(.016)
	assert(not hud.face_name.visible)
