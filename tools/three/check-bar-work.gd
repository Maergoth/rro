extends SceneTree
## Self-contained world workstation and POS smoke test. No accounts or saves.
const Work=preload("res://scripts/bar_work.gd")
const Orders=preload("res://scripts/pos_orders.gd")
const Plan=preload("res://scripts/host_floor.gd")
var current_floor:=preload("res://scripts/restaurant_floor.gd").new()
var iso:=preload("res://scripts/iso_room.gd").new()
var current_shift_id:="test"
var realtime
var sent:=[]
var latest_snapshot:Dictionary
var bootstrap:={"character":{"id":"bartender"}}
var notebook
var panel:=Work.new()
var api
var practice_recipe:Dictionary
var lesson:Dictionary
var interrupted:Dictionary

func post_json(path:String,data:Dictionary,reply:Callable) -> void:
	assert(path=="/v1/character/practice")
	if data.has("inputs"):
		lesson=data
		if data.kind=="pour" and not interrupted:
			interrupted=data.duplicate(true)
			reply.call(false,{"error":{"message":"Interrupted"}},0)
			return
		reply.call(true,{"success":true,"matchPercent":100,"outcome":"Ready to serve.","restedGranted":1000},200)
	elif data.get("kind")=="pour":
		assert(data.drinkId=="berry" and data.menuId=="house")
		reply.call(true,{"challenge":{"recipe":{"id":"house"},"kind":"pour"},"drink":{"slot":"berry","well":practice_recipe},
			"example":"selected","started":1},200)
	elif data.has("kind"):
		reply.call(true,{"challenge":{"recipe":practice_recipe,"kind":"blend"},"example":"sample","started":1},200)
	elif not data.has("roleId"):
		reply.call(true,{"menu":{"variations":{"berry":"island"},"mains":["house"],"drinks":["berry"],
			"choices":[{"id":"house","label":"House burger","difficulty":"Easy","courses":1,"cut":"Burger","crust":"Golden",
				"garnish":[],"method":"Grill","side":"Fries","phaseCounts":{"prep":1,"sear":1,"inspect":3,"tray":1}}],
			"drinkChoices":[{"id":"berry","label":"Island punch","weight":10,"steps":5,"station":"well","ml":180,
				"mix":practice_recipe.ingredients,"garnish":"Lime","blendMs":3400}]}},200)
	else:reply.call(true,{"menu":{},"kinds":["draw","mix","blend"]},200)

signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,message:String)

func send_command(event:String,shift:String,payload:Dictionary) -> String:
	assert(shift==current_shift_id)
	sent.append([event,payload.duplicate(true)])
	return str(sent.size())

func send_movement(direction:Vector2) -> void:
	assert(direction==Vector2.ZERO)

func _initialize() -> void:
	run.call_deferred()

func layout() -> Dictionary:
	var cells:Array=[]
	for y in 12:
		for x in 14:
			cells.append({"x":x,"y":y,"surfaceId":"sealed-concrete"})
	var objects:=[{"id":"well","definitionId":"bar-well","x":5,"y":4,"rotation":0}]
	return {"width":14,"height":12,"cells":cells,"walls":[],"objects":objects,
		"collision":{"width":14,"height":12,"cells":[],"boxes":[]},"entrance":{"x":2.5,"y":.5,"edge":"north"},
		"lot":{"area":"City","width":14,"height":12}}

func shot(label:String) -> void:
	for i in 3:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://../../run/models")
	DirAccess.make_dir_recursive_absolute(dir)
	assert(root.get_texture().get_image().save_png(dir.path_join("bar-"+label+".png"))==OK)

func pointer(point:Vector2,button:int=0,down:=false) -> void:
	var event:InputEventMouse=InputEventMouseButton.new() if button else InputEventMouseMotion.new()
	event.position=panel.stage.get_global_transform_with_canvas()*point
	if button:
		event.button_index=button
		event.pressed=down
	panel._input(event)

func grab(i:int) -> void:
	var grip:=panel.gestures._local(panel.camera.bottle_at(i))
	pointer(grip)
	assert(panel.gestures.hover==i)
	pointer(grip,MOUSE_BUTTON_LEFT,true)
	assert(panel.gestures.held==i and panel.pressed==-1)
	assert(panel.camera._bottle.transform.is_equal_approx(panel.camera._rest))
	pointer(Vector2(25,20),MOUSE_BUTTON_RIGHT,true)
	assert(panel.pressed==-1)
	pointer(Vector2(25,20),MOUSE_BUTTON_RIGHT,false)
	# The stream should enter exactly where the pointer meets the opening,
	# even after crossing the center while pouring.
	var cam:=panel.camera
	var impact:=cam.rim+Vector3.RIGHT*cam.radius*.65
	var at:=panel.gestures._local(cam.anchor(impact))
	pointer(at)
	assert(panel.gestures.aimed and impact.distance_to(cam.landing)<.0001)
	pointer(at,MOUSE_BUTTON_RIGHT,true)
	assert(panel.pressed==i and cam._stream.visible)
	assert((cam._bottle.transform*(Vector3.UP*cam.NECK)).distance_to(impact+Vector3.UP*cam.DROP)<.0001)
	assert((cam._stream.position+Vector3.UP*cam._stream.scale.y*.5).distance_to(impact+Vector3.UP*cam.DROP)<.0001)
	pointer(panel.gestures.target)
	assert(cam.rim.distance_to(cam.landing)<.0001)

func return_to_rack() -> void:
	var hand:=panel.gestures
	assert(hand.returning and hand.held>=0 and panel.redo.disabled and not panel.camera._stream.visible)
	assert(not panel.camera._bottle.transform.is_equal_approx(panel.camera._rest))
	if not hand.carrying:pointer(hand._grip(),MOUSE_BUTTON_LEFT,true)
	pointer(hand.home)
	assert(hand.lowered_at>=0 and panel.camera._bottle.position.y>panel.camera._rest.origin.y)
	hand.lowered_at=Time.get_ticks_msec()-hand.SET_DOWN_MS
	hand.lower()
	assert(panel.camera._bottle.transform.is_equal_approx(panel.camera._rest))
	pointer(hand.home,MOUSE_BUTTON_LEFT,false)
	assert(hand.held<0 and not hand.returning and not hand.carrying)

func drag(from:Vector2,to:Vector2) -> void:
	pointer(from,MOUSE_BUTTON_LEFT,true)
	pointer(to)
	pointer(to,MOUSE_BUTTON_LEFT,false)

func tool(kind:String) -> Vector2:
	return panel.gestures._local(panel.camera.tool_at(kind))

func scoop() -> void:
	var n:int=panel.prep.scoops
	drag(tool("ice"),tool("rim"))
	assert(panel.prep.scoops==n+1)
	panel._process(.6)

func shake_drink() -> void:
	var rim:=tool("rim")
	pointer(tool("shaker"),MOUSE_BUTTON_LEFT,true)
	pointer(rim)
	assert(panel.prep.engaged)
	panel._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not panel.prep.held and panel._phase()=="shake")
	panel._process(.6)
	pointer(tool("shaker"),MOUSE_BUTTON_LEFT,true)
	pointer(rim)
	for i in panel.prep.shakes():
		panel.prep.last_stroke-=95
		pointer(rim+Vector2(80 if i%2==0 else -80,0))
		assert(panel.prep.strokes==i+1)
		pointer(rim+Vector2(79 if i%2==0 else -79,1))
		assert(panel.prep.strokes==i+1)
	pointer(rim,MOUSE_BUTTON_LEFT,false)
	assert(panel._phase()=="garnish")
	panel._process(.6)

func press(i:int,ms:int) -> void:
	var blend:bool=panel._phase()=="blend"
	if blend:panel.taps[i].button_down.emit()
	else:grab(i)
	assert(panel.pressed==i)
	panel.started=Time.get_ticks_msec()-ms
	if blend:panel.taps[i].button_up.emit()
	else:
		pointer(panel.gestures.target,MOUSE_BUTTON_RIGHT,false)
		return_to_rack()
	assert(panel.pressed<0)

func run() -> void:
	create_timer(15.).timeout.connect(quit.bind(1))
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
	var recipe:={"id":"island","ingredients":[{"id":"rum","label":"Rum","ml":45,"mlPerSec":45},
		{"id":"pineapple","label":"Pineapple","ml":120,"mlPerSec":90},{"id":"lime","label":"Lime","ml":15,"mlPerSec":45}],
		"blendMs":3400,"iceScoops":2,"garnish":"Lime","color":"ffab36","glass":"hurricane","alcoholic":true}
	var ticket:={"id":"A","drinkId":"island","tableLabel":"T12","seat":2,"label":"Island punch",
		"server":"Sasha","dueAt":81000,"recipe":recipe,"claimedByCharacterId":null,"wellId":null}
	var next:=ticket.duplicate(true)
	next.merge({"id":"B","tableLabel":"T4","seat":3,"label":"House red","dueAt":101000,"drinkId":"red-wine",
		"recipe":{"ingredients":[{"id":"red-wine","label":"House red","ml":150,"mlPerSec":90}],"color":"902748",
		"glass":"wine","blendMs":0,"garnish":"","alcoholic":true}},true)
	var bar:={"tickets":[next,ticket],"ready":[],"inventory":[{"id":"rum","label":"Rum","available":300,
		"capacity":2000,"reserve":4000,"unitMl":2000}]}
	latest_snapshot={"serverTime":4000,"shift":{"id":"test","openingQueue":[],"state":"open","openedAt":1000},
		"layout":layout(),"restaurant":{"ownerCharacterId":"lead","isNpc":true},"parties":[],"bar":bar}
	iso.update_snapshot(latest_snapshot)
	iso.eye_level(true)
	await process_frame
	root.add_child(panel)
	panel.setup(self,"well")
	panel.camera.update(.5)
	await process_frame
	assert(panel.rack[0].id=="A" and panel.rows[0].disabled==false)
	for i in 8:bar.ready.append({"wellId":"well"})
	panel.refresh(latest_snapshot)
	assert(not panel.rows[0].disabled and panel.row_servers[0].text=="Hand carry only")
	bar.ready.clear()
	bar.inventory[0].available=10
	panel.refresh(latest_snapshot)
	assert(panel.row_servers[0].text=="Load Rum")
	panel.rows[0].pressed.emit()
	assert(sent.is_empty() and panel.stock and panel.rack[0].id=="rum")
	bar.inventory[0].available=2000
	panel.refresh(latest_snapshot)
	assert(panel.rows[0].disabled and panel.row_status[0].text=="Full")
	bar.inventory[0].available=1000
	panel.refresh(latest_snapshot)
	assert(not panel.rows[0].disabled and panel.row_status[0].text=="Swap")
	assert(panel.row_servers[0].visible and panel.row_servers[0].text.contains("1000 ml"))
	panel.rows[0].pressed.emit()
	assert(sent.back()==["bar.restock",{"wellId":"well","item":"rum"}])
	command_acknowledged.emit("1",{"loadId":"first","durationMs":20000,"discardMl":980})
	assert(panel.refill_cancel.text.contains("980 ml"))
	assert(panel.refill_cancel.visible and panel.refill_cancel.text.contains("20s") and panel.rows[0].disabled)
	panel.refill_cancel.pressed.emit()
	assert(sent.back()[1].cancel and sent.back()[1].loadId=="first" and not panel.rows[0].disabled)
	sent.clear()
	panel.rows[0].pressed.emit()
	command_acknowledged.emit("1",{"loadId":"second","durationMs":20000})
	panel.rows[0].pressed.emit()
	panel._process(.01)
	assert(sent.size()==1 and panel.refill_cancel.visible)
	panel.refill.deadline=Time.get_ticks_msec()-1
	panel._process(.01)
	panel._process(.01)
	assert(sent.size()==2 and sent.back()==["bar.restock",{"wellId":"well","item":"rum","loadId":"second"}])
	command_acknowledged.emit("2",{"restocked":true})
	assert(panel.refill.is_empty() and not panel.refill_cancel.visible)
	sent.pop_back()
	bar.inventory[0].available=760
	panel.refresh(latest_snapshot)
	panel.tabs[0].pressed.emit()
	panel.rows[0].pressed.emit()
	assert(sent.back()==["bar.claim",{"wellId":"well","ticketId":"A"}])
	ticket.claimedByCharacterId="bartender"
	ticket.wellId="well"
	panel.refresh(latest_snapshot)
	command_acknowledged.emit("2",{})
	assert(panel._phase()=="pour" and panel.order[2].id=="rum")
	assert(not panel.tools.visible and panel.taps.all(func(b):return not b.visible))
	assert(panel.parts[0].text=="3   Rum" and panel.gestures.rack.size()==3)
	for size in [Vector2i(3840,2160),Vector2i(800,450),Vector2i(1280,720),Vector2i(1600,900)]:
		root.content_scale_size=size
		for i in 3:await process_frame
		assert(panel.size.is_equal_approx(Vector2(size)))
		assert(panel.recipe_name.tooltip_text==ticket.label and panel.recipe_name.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
		for control in [panel.slip,panel.left,panel.leave]:
			assert(panel.get_global_rect().grow(1.).encloses(control.get_global_rect()))
		for i in panel.gestures.rack.size():
			var grip:=panel.gestures._local(panel.camera.bottle_at(i))
			pointer(grip)
			assert(panel.gestures.hover==i,str([size,i,panel.gestures.hover]))
	print("Verified real bottle projection, hover targets and recipe slip from 800 to 3840 logical width.")
	panel.taps[0].button_down.emit()
	assert(panel.gestures.held==-1 and panel.pressed==-1)
	var spot:=panel.gestures._local(panel.camera.bottle_at(0))
	pointer(spot,MOUSE_BUTTON_LEFT,true)
	pointer(spot,MOUSE_BUTTON_LEFT,false)
	assert(panel.gestures.held==-1 and panel.pours.is_empty())
	grab(2)
	var outside:=panel.gestures._local(panel.camera.anchor(panel.camera.rim+Vector3.RIGHT*panel.camera.radius*1.1))
	pointer(outside)
	assert(panel.pressed<0 and panel.pours.size()==1 and panel.gestures.returning)
	pointer(outside,MOUSE_BUTTON_RIGHT,true)
	assert(panel.pressed<0 and panel.pours.size()==1)
	# A rushed drop pauses with the bottle still above the counter.
	pointer(panel.gestures.home)
	pointer(panel.gestures.home,MOUSE_BUTTON_LEFT,false)
	assert(not panel.gestures.carrying and panel.gestures.held==2)
	return_to_rack()
	panel.redo.pressed.emit()
	press(2,450)
	drag(tool("rim"),tool("sink"))
	assert(sent.size()==2 and not panel.pours)
	await shot("station")
	grab(2)
	panel._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(panel.pressed<0 and panel.gestures.held==2 and panel.pours.is_empty())
	return_to_rack()
	grab(2)
	panel.started=Time.get_ticks_msec()-600
	await shot("measure")
	panel.started=Time.get_ticks_msec()-1000
	pointer(panel.gestures.target,MOUSE_BUTTON_RIGHT,false)
	return_to_rack()
	press(1,1333)
	press(0,333)
	assert(panel._phase()=="ice")
	drag(tool("ice"),Vector2(700,400))
	assert(not panel.prep.scoops)
	scoop()
	assert(panel._phase()=="ice")
	scoop()
	assert(panel._phase()=="blend")
	panel._down(0)
	panel.started=Time.get_ticks_msec()-2300
	await shot("blend")
	panel.started=Time.get_ticks_msec()-3400
	panel._up(0)
	assert(panel._phase()=="garnish")
	panel._down(0)
	await shot("mixed")
	assert(not panel.keep.disabled and panel.garnish=="Lime")
	bar.inventory[0].available=0
	panel.refresh(latest_snapshot)
	assert(panel.keep.disabled and "Load Rum" in panel.hint.text)
	bar.inventory[0].available=760
	panel.refresh(latest_snapshot)
	assert(not panel.keep.disabled and panel.garnish=="Lime")
	var hand=panel.gestures
	assert(not panel.keep.visible)
	drag(hand.glass,Vector2(100,100))
	assert(not hand.staged and sent.size()==2)
	assert(hand.pads.size()==8)
	for i in 8:assert(hand.pad_at(hand.pads[i])==i+1)
	drag(hand.glass,hand.pads[0])
	assert(sent.size()==2 and hand.staged==hand.CUP and hand.slot==1)
	assert(panel.camera._cup.position==iso.bar_art._slot(0))
	drag(hand.ticket,hand.pads[1])
	assert(sent.size()==2 and hand.staged==hand.CUP)
	drag(hand.pads[0],hand.pads[5])
	assert(hand.slot==6 and sent.size()==2)
	bar.ready.append({"wellId":"well","slot":6})
	panel.refresh(latest_snapshot)
	assert(not hand.slot and not hand.staged)
	drag(hand.glass,hand.pads[5])
	assert(not hand.staged)
	drag(hand.glass,hand.pads[0])
	drag(hand.ticket,hand.pads[0])
	bar.ready.clear()
	assert(sent.back()[1].slot==1 and sent.back()[1].ticketSlot==1)
	assert(sent.size()==3 and sent.back()[0]=="bar.keep" and sent.back()[1].pours[1].id=="pineapple" and sent.back()[1].destination=="pass")
	command_rejected.emit("3","Measure again before serving.")
	assert(panel.keep.disabled and not panel.redo.disabled and panel.pours.size()==3)
	panel.redo.pressed.emit()
	assert(panel._phase()=="pour" and not panel.pours and not panel.blended and not panel.garnish)
	assert(panel.prep.scoops==0)
	scoop()
	scoop()
	for i in [2,1,0]:press(i,1000)
	press(0,3400)
	panel._down(0)
	assert(panel._phase()=="done")
	drag(hand.ticket,hand.pads[7])
	assert(hand.staged==hand.TICKET and sent.size()==3)
	drag(hand.glass,hand.pads[7])
	assert(sent.back()[1].slot==8 and sent.back()[1].ticketSlot==8)
	command_acknowledged.emit("4",{})
	bar.tickets.erase(ticket)
	panel.refresh(latest_snapshot)
	assert(sent.back()==["bar.claim",{"wellId":"well","ticketId":"B"}])
	next.wellId="well"
	next.counterWells=["well"]
	next.claimedByCharacterId="bartender"
	command_acknowledged.emit("5",{})
	panel.refresh(latest_snapshot)
	press(0,1667)
	assert(panel._phase()=="done")
	assert(not hand.guest.has_area())
	var stool:=Node3D.new()
	iso.room.add_child(stool)
	stool.global_position=panel.camera._rig.to_global(Vector3(-1.65,1.2,-.72))-Vector3.UP*1.12
	next.partyId="sitting"
	iso.diners.guests["sitting/2"]={"actor":stool}
	panel.refresh(latest_snapshot)
	panel._process(.5)
	assert(stool.visible and hand.guest.has_area())
	drag(hand.glass,hand.guest.get_center())
	assert(sent.size()==6 and sent.back()[1].destination=="guest" and sent.back()[1].seat==3)
	command_rejected.emit("6","Guest left")
	assert(not hand.staged and not hand.destination)
	iso.diners.guests.erase("sitting/2")
	stool.free()
	var edge:Vector2=hand._local(panel.get_global_transform_with_canvas()*Vector2(1,panel.size.y*.54))
	drag(hand.ticket,edge)
	assert(sent.size()==6 and not hand.staged)
	pointer(hand.glass,MOUSE_BUTTON_LEFT,true)
	pointer(edge)
	assert(sent.size()==7 and sent.back()[1].destination=="carry")
	command_rejected.emit("7","Hands full")
	assert(not hand.staged and not hand.destination and not panel.finished)
	drag(hand.glass,edge)
	command_acknowledged.emit("8",{"carrying":"walk-away"})
	assert(panel.finished and not current_floor.has_meta("overhead_grill") and sent.size()==8)
	await process_frame
	await _test_open_pour(recipe)
	_test_pos()
	current_floor.queue_free()
	await process_frame
	practice_recipe=recipe.merged({"label":"Island punch"})
	await _test_training()
	await create_timer(.3).timeout
	print("PASS Bar ticket routing, reserve, measurement, retries, blending, garnish, queue, release, age and receipt.")
	quit()

func _test_open_pour(recipe:Dictionary) -> void:
	sent.clear()
	var bar:Dictionary=latest_snapshot.bar
	bar.tickets=[]
	bar.menu=[{"id":"island","label":"Island punch","alcoholic":true,"frozen":true}]
	bar.offMenu=[{"id":"red-wine","label":"House red","alcoholic":true,"frozen":false}]
	panel=Work.new()
	root.add_child(panel)
	panel.setup(self,"well")
	panel.camera.update(.5)
	await process_frame
	panel.tabs[2].pressed.emit()
	assert(panel.rack.size()==2 and panel.rack[1].id=="red-wine")
	panel.rows[0].pressed.emit()
	assert(sent.back()==["bar.claim",{"wellId":"well","recipeId":"island"}])
	command_acknowledged.emit("1",{"ticketId":"solo","openPour":true})
	bar.preparing=[{"id":"solo","wellId":"well","openPour":true,"claimedByCharacterId":"bartender","recipe":recipe,"label":"Island punch"}]
	panel.refresh(latest_snapshot)
	assert(panel.active.openPour and panel._phase()=="pour")
	scoop()
	scoop()
	press(2,1000)
	press(1,1333)
	press(0,333)
	press(0,3400)
	panel._down(0)
	assert(panel._phase()=="done")
	var hand:=panel.gestures
	drag(hand.ticket,hand.pads[1])
	assert(not hand.staged and sent.size()==1)
	drag(hand.glass,hand._local(panel.get_global_transform_with_canvas()*Vector2(1,panel.size.y*.54)))
	assert(not hand.staged and sent.size()==1)
	drag(hand.glass,hand.hand.get_center())
	assert(sent.size()==2 and sent.back()[1].destination=="carry" and not sent.back()[1].has("slot"))
	command_rejected.emit("2","Hands full")
	sent.pop_back()
	drag(hand.glass,hand.pads[4])
	assert(sent.size()==2 and sent.back()[0]=="bar.keep")
	var mix:Dictionary=sent.back()[1]
	assert(mix.slot==5 and not mix.has("ticketSlot") and mix.destination=="pass" and mix.ticketId=="solo")
	command_acknowledged.emit("2",{"openPour":true,"slot":5})
	bar.preparing=[]
	bar.ready=[{"id":"solo","wellId":"well","slot":5,"openPour":true,"drinkId":"island","label":"Island punch","seat":0}]
	panel.refresh(latest_snapshot)
	assert(panel.rack[0].id=="solo" and panel.row_status[0].text=="Carry")
	panel.rows[0].pressed.emit()
	assert(sent.back()==["bar.claim",{"wellId":"well","preparedId":"solo","slot":5,"destination":"carry"}])
	command_rejected.emit("3","Hands full")
	sent.pop_back()
	drag(hand._local(panel.camera.anchor(panel.camera._view.bar_art._slot(4)+Vector3.UP*.066)),tool("sink"))
	assert(sent.back()==["bar.keep",{"wellId":"well","preparedId":"solo","slot":5,"destination":"discard"}])
	command_rejected.emit("3","A guest just ordered it.")
	bar.tickets=[{"id":"C","tableLabel":"Bar","seat":2,"label":"Island punch","recipe":recipe,
		"dueAt":80000,"preparedId":"solo","iceUnits":2}]
	bar.ice={"well":{"remaining":0}}
	bar.inventory[0].available=0
	panel.refresh(latest_snapshot)
	assert(panel.rows[0].disabled)
	panel.tabs[0].pressed.emit()
	assert(not panel.rows[0].disabled and panel.row_servers[0].text=="Pair with pad 5")
	panel.rows[0].pressed.emit()
	assert(sent.back()==["bar.claim",{"wellId":"well","ticketId":"C","preparedId":"solo","slot":5}])
	command_acknowledged.emit("4",{"paired":true,"slot":5})
	bar.tickets=[]
	bar.ready=[]
	panel.refresh(latest_snapshot)
	panel.tabs[2].pressed.emit()
	panel.rows[1].pressed.emit()
	panel.close()
	assert(sent.back()[0]=="bar.release" and sent.back()[1].recipeId=="red-wine")
	await process_frame

func _test_training() -> void:
	var n:=sent.size()
	api=self
	var hub:=preload("res://scripts/shift_hub.gd").new()
	hub.game=self
	root.add_child(hub)
	hub.info=Label.new()
	hub.add_child(hub.info)
	var drills:=preload("res://scripts/practice.gd").new()
	hub.add_child(drills)
	drills.size=Vector2(1600,900)
	drills.setup(hub,"bartender")
	drills.options.blend.pressed.emit()
	panel=drills.workspace
	await process_frame
	assert(panel.training and not panel.left.visible)
	scoop()
	scoop()
	press(2,1000)
	press(1,1333)
	press(0,333)
	press(0,3400)
	panel._down(0)
	panel.keep.pressed.emit()
	assert("Passed" in panel.assessment.text and abs(lesson.inputs.blendMs-3400)<20)
	assert(lesson.inputs.garnish=="Lime" and lesson.inputs.pours.size()==3)
	await shot("training")
	assert(panel.hint.text=="Practice complete")
	panel.retry_drill.emit()
	for i in 3:await process_frame
	assert(drills.workspace.training and drills.workspace.pours.is_empty())
	panel=drills.workspace
	panel.recipe=practice_recipe.merged({"id":"sunset","glass":"tall","blendMs":0,"iceScoops":1,"shakeStrokes":4},true)
	panel._recipe()
	panel._fresh()
	panel._process(.6)
	press(2,1000)
	scoop()
	press(1,1333)
	press(0,333)
	assert(panel._phase()=="shake")
	shake_drink()
	drills.leave()
	for i in 3:await process_frame
	assert(drills.panel.visible and drills.options.has("draw") and sent.size()==n)
	drills.free()
	var menu:=preload("res://scripts/menu_training.gd").new()
	hub.add_child(menu)
	menu.size=Vector2(1600,900)
	menu.setup_menu(hub,"test","Practice")
	assert("Bar well" in menu.note.text and "Blend 3.4 s" in menu.note.text)
	assert(menu.options.pour.get_node("Count").text=="5 steps")
	menu.options.pour.pressed.emit()
	panel=menu.workspace
	await process_frame
	assert(panel.training and panel.recipe.id=="island" and panel.leave.text=="Back to menu")
	scoop()
	scoop()
	press(2,1000)
	press(1,1333)
	press(0,333)
	press(0,3400)
	panel._down(0)
	panel.keep.pressed.emit()
	assert(panel.keep.text=="Retry check" and panel.redo.disabled and not panel.keep.disabled)
	assert(panel.pending=="recheck" and panel.pours.size()==3)
	panel.keep.pressed.emit()
	assert(lesson==interrupted)
	assert("Passed" in panel.assessment.text and lesson.example=="selected" and lesson.kind=="pour")
	assert(lesson.inputs.garnish=="Lime" and lesson.inputs.pours.size()==3 and sent.size()==n)
	menu.leave()
	for i in 3:await process_frame
	assert(menu.panel.visible and menu.selection.drinkId=="berry" and menu.kind=="")
	hub.queue_free()

func _test_pos() -> void:
	var plan:=Plan.new()
	root.add_child(plan)
	plan.tables={"T1":{"party":"g","label":"T1"}}
	plan.groups={"g":["T1"]}
	var controls:=Orders.new()
	root.add_child(controls)
	var state:Dictionary={}
	var data:Dictionary={"serverTime":1000,"hostStand":{"tables":[{"partyId":"g","tableLabel":"T1"}]},
		"posChecks":[{"partyId":"g","totalCents":2000,"coverCents":2000,"creditCents":0,
			"discountCents":0,"printedAt":null,"locked":false,"percent":0,"lines":[],"canOrderBar":true}],
		"parties":[{"id":"g","size":2}],"bar":{"menu":[
			{"id":"lager","label":"Lager","priceCents":820,"frozen":false,"alcoholic":true},
			{"id":"berry-shake","label":"Berry shake","priceCents":780,"frozen":true,"alcoholic":false}
		],"orders":[],"ids":[]}}
	controls.bind_rounds(self,{"objectId":"terminal"},state)
	controls.setup(plan,data,"T1")
	controls._select_round(true)
	controls._seat(2)
	var drink=func():return controls.find_children("*","Button",true,false).filter(func(b):return "Lager" in b.text)[0]
	assert(drink.call().disabled)
	assert(controls.find_children("*","Label",true,false).any(func(l):return "Check ID at the guest" in l.text))
	assert(not controls.find_children("*","Button",true,false).any(func(b):return "Check ID" in b.text))
	var n:=sent.size()
	controls._send_bar(2,"",false)
	assert(sent.size()==n and not state.get("pending"))
	data.bar.ids.append({"partyId":"g","seat":2,"age":30,"allowed":true,"cutOff":false})
	controls._show_table(["T1"])
	assert(not drink.call().disabled)
	drink.call().pressed.emit()
	assert(sent.back()==["bar.order",{"partyId":"g","seat":2,"objectId":"terminal","drinkId":"lager","verified":true}])
	command_acknowledged.emit(state.pending,{})
	data.bar.orders.append({"partyId":"g","seat":2,"label":"Lager","status":"mixing"})
	controls._show_table(["T1"])
	assert(controls.find_children("*","Button",true,false).all(func(b):return "Lager" not in b.text))
	assert(controls.find_children("*","Label",true,false).any(func(l):return "Mixing" in l.text))
	data.bar.orders[0].status="served"
	data.bar.ids[0].cutOff=true
	controls._show_table(["T1"])
	assert(drink.call().disabled)
	controls._category("Frozen")
	assert(not controls.find_children("*","Button",true,false).filter(func(b):return "Berry shake" in b.text)[0].disabled)
	data.bar.menu[1].available=false
	controls._show_table(["T1"])
	assert(controls.find_children("*","Button",true,false).filter(func(b):return "Sold out" in b.text)[0].disabled)
	data.posChecks[0].canOrderBar=false
	data.posChecks[0].seatCents=[1150,850]
	data.posChecks[0].coverCents=1500
	data.posChecks[0].lines=[{"label":"Steak","quantity":1,"seat":1.0,"totalCents":300},
		{"label":"Nachos","quantity":1,"shared":true,"totalCents":200},
		{"label":"Tea","quantity":1,"seat":2.0,"modifier":"Seat 2","totalCents":0}]
	controls._show_table(["T1"])
	assert(controls.find_children("*","Button",true,false).all(func(b):return b.text!="Bar round"))
	var has_line:=func(prefix:String):return controls.find_children("*","Label",true,false).any(func(l):return l.text.begins_with(prefix))
	assert(has_line.call("Steak") and has_line.call("Table · Nachos") and has_line.call("Tea"))
	assert(not has_line.call("    Seat 2"))
	assert(has_line.call("Seat 1     $11.50") and has_line.call("Seat 2     $8.50") and has_line.call("Total     $20.00"))
	assert(not has_line.call("Order history"))
	controls.queue_free()
	plan.queue_free()
	var payment=preload("res://scripts/table_service.gd").new()
	payment.service={"checkCents":2000,"guests":4,"seatCents":[300,1300,200,200]}
	payment.check_breaks.append(2)
	assert(payment._group_preview()=="$16.00    +    $4.00")
	payment.check_breaks[0]=1
	assert(payment._group_preview()=="$3.00    +    $17.00")
	payment.service.erase("seatCents")
	assert(payment._group_preview()=="$5.00    +    $15.00")
	payment.free()
	var visit=preload("res://scripts/table_service.gd").new()
	root.add_child(visit)
	var answer:=[]
	visit.played.connect(func(inputs):answer.append_array(inputs))
	visit.setup({"service":{"stage":"checkback","seats":[],"guests":2},
		"recipe":{"name":"Steak"},"sequence":[3]},0)
	assert(visit.sources.is_empty() and visit.targets.is_empty())
	visit.find_children("*","Button",true,false)[0].pressed.emit()
	assert(answer==[3])
	visit.queue_free()
