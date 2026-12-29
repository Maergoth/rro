extends SceneTree
## No account, network or saved room. Aim the real floor HUD at both
## order targets and the runner side, including a rotated, wider upgrade.
const Orders=preload("res://scripts/bar_tickets.gd")
const Work=preload("res://scripts/bar_work.gd")
const Taps=preload("res://scripts/dispenser_art.gd")
var shift_bar:Control
var fps_counter:Control
var current_floor:=preload("res://scripts/restaurant_floor.gd").new()
var iso:=preload("res://scripts/iso_room.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var sound:=preload("res://scripts/sound.gd").new()
var bootstrap:={"character":{"id":"worker","training":{"roles":[{"id":"bartender","bar":{}}]}}}
var realtime
var current_shift_id:="fixture"
var visit_note
var notebook
var current_task_panel
var latest_snapshot:Dictionary
var panel:Work
var sent:=[]
var pickup:=""
var bar:={"tickets":[],"ready":[],"inventory":[]}
var base:={"id":"base","definitionId":"bar-well","x":2,"y":4,"rotation":0,"rank":1,"width":4,"height":2}
var upgrade:={"id":"pro","definitionId":"bar-well","x":9,"y":3,"rotation":90,"rank":5,"width":5,"height":2}

signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,message:String)

func send_command(event:String,shift:String,payload:Dictionary) -> String:
	assert(shift==current_shift_id)
	sent.append([event,payload.duplicate(true)])
	return str(sent.size())

func send_movement(direction:Vector2) -> void:
	assert(direction==Vector2.ZERO)

func open_bar(id:String) -> void:
	panel=Work.new()
	root.add_child(panel)
	panel.setup(self,id)
	panel.camera.update(.5)

func begin_activity(task:Dictionary) -> void:
	pickup=task.id

func _initialize() -> void:
	run.call_deferred()

func layout() -> Dictionary:
	var cells:=[]
	for y in 12:
		for x in 15:cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
	return {"width":15,"height":12,"cells":cells,"walls":[],"objects":[base,upgrade],
		"collision":{"width":15,"height":12,"cells":[],"boxes":[]},"entrance":{"x":2.5,"y":.5,"edge":"north"},
		"lot":{"area":"City","width":15,"height":12},"walkToWork":true,"interactionRadius":1.15,
		"interactionPoints":{"base":[{"x":4,"y":6.5}],"base:pickup":[{"x":4,"y":3.5}],
			"pro":[{"x":8.5,"y":4.5},{"x":8.5,"y":5.5},{"x":8.5,"y":6.5}],"pro:pickup":[{"x":11.5,"y":5.5}]}}

func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args():return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var dir:=OS.get_cmdline_user_args()[0]
	assert(root.get_texture().get_image().save_png(dir.path_join("printer-"+label+".png"))==OK)

func update() -> void:
	latest_snapshot.serverTime+=150
	iso.update_snapshot(latest_snapshot)
	hud.refresh(latest_snapshot)

func aim(id:String,at:Vector3,offset:=Vector3(0,1.61,.94),fov:=54.) -> void:
	var model:Node3D=iso.placed[id]
	var eye:=model.transform*offset
	current_floor.motion.position=Vector2(eye.x,eye.z)*2.
	iso.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	iso.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	iso.lens.near=.035
	iso.lens.fov=fov
	iso.lens.global_position=eye
	iso.lens.look_at(model.transform*at)
	hud.focus=hud._hover()

func click() -> void:
	assert(hud.focus and hud._in_reach(hud.focus))
	hud.app_active=true
	hud.looking=true
	var event:=InputEventMouseButton.new()
	event.pressed=true
	event.button_index=MOUSE_BUTTON_LEFT
	hud._input(event)

func ticket(id:String,label:String,seat:int,deadline:int,frozen:=false) -> Dictionary:
	return {"id":id,"label":label,"seat":seat,"dueAt":deadline,"tableLabel":"T12" if seat<3 else "T41",
		"server":"Nina","claimedByCharacterId":null,"wellId":null,
		"recipe":{"glass":"hurricane" if frozen else "mug","color":"f7aa31","garnish":"",
			"blendMs":2650 if frozen else 0,"temperature":"frozen" if frozen else "hot",
			"modifiers":[] if frozen else ["whipped-cream"],"alcoholic":false,
			"ingredients":[{"id":"coffee","label":"Coffee","ml":90,"mlPerSec":90}]}}

func pointer(point:Vector2,button:int,down:bool) -> void:
	var mouse:=InputEventMouseButton.new()
	mouse.position=point
	mouse.button_index=button
	mouse.pressed=down
	root.push_input(mouse,true)

func check_gun() -> void:
	var sound:=preload("res://scripts/sound.gd").new()
	root.add_child(sound)
	sound.settings.muted=false
	sound.settings.effects=100
	var taps:=[]
	for i in 10:taps.append({"id":"pop"+str(i),"label":"Lemonade "+str(i),"ml":270,"msPerMl":6,"color":"ebc742"})
	latest_snapshot.softDrinks=taps
	update()
	shift_bar=Control.new()
	root.add_child(shift_bar)
	shift_bar.size=Vector2(1280,52)
	shift_bar.scale=Vector2(1.25,1.25)
	fps_counter=Control.new()
	root.add_child(fps_counter)
	fps_counter.position=Vector2(12,68)
	fps_counter.size=Vector2(322,34)
	for id in ["base","pro"]:
		var model:Node3D=iso.placed[id]
		var gun:MeshInstance3D=model.get_node("SodaGun")
		assert(not Taps.GUN_HIT.intersects(Orders.SLIP) and not Taps.GUN_HIT.intersects(Orders.CASE))
		assert(not (gun.transform*gun.get_aabb()).intersects(Orders.SLIP))
		aim(id,Orders.SLOT+Vector3.UP*.075,Vector3(.45,1.6,.83))
		assert(hud.focus.title=="Bar tickets")
		aim(id,Taps.GUN,Vector3(.41,1.6,.83))
		assert(hud.focus.get("soda_gun",false))
		click()
		var device=hud.picker
		assert(device and device.camera.gun and device.camera.cup.position==Taps.CUP)
		device._process(.6)
		assert(device.back.get_global_rect().position.y>fps_counter.get_global_rect().end.y)
		var bounds:Vector2=device.layout_controls()
		for corner in [Vector2.ZERO,device.size,Vector2(device.size.x,0),Vector2(0,device.size.y)]:
			device.follow(corner,bounds)
			assert(device.hint.get_rect().position.y>=bounds.x and device.hint.get_rect().end.y<=bounds.y)
			assert(device.hint.get_rect().position.x>=0 and device.hint.get_rect().end.x<=device.size.x)
		var target:Vector2=device.camera.point(1)
		pointer(target,MOUSE_BUTTON_LEFT,true)
		device._process(.016)
		assert(device.camera.held and not device.pressing() and not device.request)
		var drag:=InputEventMouseMotion.new()
		drag.position=device.camera.rim()
		drag.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(drag,true)
		assert(device.camera.aimed and absf(gun.position.x-Taps.CUP.x)<.001)
		assert(not (gun.transform*gun.get_aabb()).intersects(Orders.SLIP))
		var voice:AudioStreamPlayer=sound.voices[sound.voice]
		pointer(drag.position,MOUSE_BUTTON_RIGHT,true)
		assert(voice.playing and voice.stream==sound.library.soda_pour)
		assert(device.pressing() and sent.back()[0]=="floor.pour" and sent.back()[1].line==1)
		device.pressed-=810
		device._process(.016)
		assert(device.measure.visible and device.camera.stream.visible and device.camera.liquid.visible)
		assert(" / 270 ml" in device.measure.text)
		pointer(drag.position,MOUSE_BUTTON_RIGHT,false)
		assert(not voice.playing)
		assert(device.camera.held and not device.pressing())
		pointer(drag.position,MOUSE_BUTTON_LEFT,false)
		device._process(.6)
		assert(device.selecting and gun.position==Taps.GUN)
		hud._close_picker()
		await process_frame
	shift_bar.free()
	fps_counter.free()
	sound.free()
	sent.clear()
	latest_snapshot.erase("softDrinks")
	update()

func run() -> void:
	create_timer(25.).timeout.connect(quit.bind(1))
	realtime=self
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(sound)
	root.add_child(current_floor)
	current_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_floor.iso=iso
	current_floor.add_child(iso)
	current_floor.local_id="worker"
	iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	iso.playable=true
	iso.set_process(false)
	current_floor.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.game=self
	hud.room=current_floor
	hud.equipment=iso.equipment
	hud.add_child(hud.crew_caption)
	hud.add_child(hud.face_name)
	hud.set_process(false)
	latest_snapshot={"layout":layout(),"shift":{"id":current_shift_id,"state":"open"},"bar":bar,
		"serverTime":40000,"restaurant":{"ownerCharacterId":"owner","isNpc":false},"tasks":[],"parties":[]}
	update()
	iso.eye_level(true)
	await process_frame
	var printer:Orders=iso.bar_art.orders
	var plain:Node3D=iso.placed.base
	var pro:Node3D=iso.placed.pro
	var paper:MeshInstance3D=pro.get_node("Receipt")
	var screen:MeshInstance3D=pro.get_node("OrderDisplay")
	assert(not plain.has_node("OrderDisplay") and screen.visible and not paper.visible)
	aim("pro",Orders.SCREEN,Vector3(-.41,1.62,.59),34.)
	await shot("idle")
	assert(hud.focus.title=="Drink orders")
	click()
	assert(panel.idle.visible and panel.well_id=="pro" and not sent)
	panel.close()
	await process_frame
	aim("pro",Orders.SLOT)
	var hot:=ticket("A","Caffè mocha",1,18000)
	var frozen:=ticket("B","Strawberry milkshake",2,59000,true)
	bar.tickets=[hot,frozen,ticket("C","Mango smoothie",4,95000,true),ticket("D","Vanilla latte",5,111000)]
	bar.tickets[2].claimedByCharacterId="coworker"
	bar.tickets[2].wellId="base"
	update()
	assert(paper.visible and plain.get_node("Receipt").visible and printer.count==4)
	assert(printer.rows[0].status[0]=="Queued" and printer.rows[1].status[0]=="Queued" and printer.rows[2].status[0]=="Mixing")
	assert(sound.last_fx.has("room/bar_print"))
	var player:AudioStreamPlayer3D=sound.room_sources.back()
	assert(player.stream==sound.library.ticket_print and player.position.is_equal_approx(pro.transform*Orders.SLOT))
	await check_gun()
	sound.last_fx.erase("room/bar_print")
	var bottle:={"id":"coffee","label":"Coffee","available":0,"reserve":0,"incoming":0}
	bar.inventory=[bottle]
	update()
	assert(printer.rows[0].status[0]=="Out" and printer.rows[2].status[0]=="Mixing")
	bottle.incoming=1000
	update()
	assert(printer.rows[0].status[0]=="En route")
	bottle.reserve=1000
	update()
	assert(printer.rows[0].status[0]=="Load")
	bar.inventory=[]
	update()
	assert(printer.rows[0].status[0]=="Queued" and not sound.last_fx.has("room/bar_print"))
	hot.claimedByCharacterId="worker"
	hot.wellId="pro"
	update()
	hot.claimedByCharacterId=null
	hot.wellId=null
	update()
	assert(not sound.last_fx.has("room/bar_print"))
	await create_timer(.46).timeout
	aim("pro",Vector3(0,1.2,.02),Vector3(.17,1.75,1.66),46.)
	await shot("pro")
	aim("base",Vector3(0,1.11,.02),Vector3(-.42,1.75,1.49),49.)
	await shot("base")
	aim("pro",Orders.SLOT+Vector3(0,.079,-.012),Vector3(.58,1.42,.73),39.)
	await shot("ticket")
	assert(hud.focus.title=="Bar tickets")
	click()
	assert(not panel.rows[0].disabled and panel.row_status[0].text=="Queued" and panel.row_status[1].text=="Queued")
	assert(panel.row_status[0].get_theme_color("font_color")==panel.row_status[1].get_theme_color("font_color"))
	panel.rows[0].pressed.emit()
	assert(sent.back()==["bar.claim",{"wellId":"pro","ticketId":"A"}])
	hot.claimedByCharacterId="worker"
	hot.wellId="pro"
	panel.refresh(latest_snapshot)
	command_acknowledged.emit("1",{})
	assert(panel.active.id=="A" and "Whipped Cream" in panel.recipe_note.text)
	await shot("work")
	panel.close()
	hot.claimedByCharacterId=null
	hot.wellId=null
	await process_frame
	aim("base",Orders.SLOT+Vector3(0,-.049,.05))
	assert(hud.focus.title=="Ticket printer")
	click()
	assert(panel.well_id=="base" and panel.rows[0].disabled)
	panel.close()
	await process_frame
	var skills:Dictionary=bootstrap.character.training.roles[0].bar
	skills.quick=1
	assert(not Orders.can_time(skills,{"context":{"drinkOnly":true}}))
	assert(not Orders.can_time(skills,{"recipe":null}))
	iso.bar_art.training=Orders.skills(bootstrap.character)
	update()
	assert(printer.rows[0].status[0].begins_with("−") and printer.rows[1].status[0]=="Queued")
	assert(Orders.can_time(skills,{"context":{"servingDetails":{"temperature":"hot"}}}))
	assert(not Orders.can_time(skills,{"context":{"servingDetails":{"temperature":"frozen"}}}))
	skills.onTimeBlend=1
	update()
	assert(":" in printer.rows[1].status[0])
	aim("pro",Orders.SCREEN,Vector3(-.46,1.62,.68),34.)
	await shot("trained")
	click()
	assert(panel.row_status[0].text.begins_with("−") and ":" in panel.row_status[1].text)
	panel.close()
	await process_frame
	hud._reconnect_bar()
	bar.tickets.append(ticket("E","Iced latte",4,150000))
	update()
	assert(printer.count==5 and not sound.last_fx.has("room/bar_print"))
	upgrade.wear=100
	update()
	assert(not screen.visible and not paper.visible and plain.get_node("Receipt").visible)
	upgrade.wear=0
	update()
	latest_snapshot.erase("bar")
	update()
	assert(not paper.visible and not screen.visible and not printer.rows and not hud.events)
	latest_snapshot.bar=bar
	update()
	assert(screen.visible and paper.visible and not sound.last_fx.has("room/bar_print"))
	var began:=Time.get_ticks_usec()
	for i in 1000:iso.bar_art.sync(iso,latest_snapshot)
	print("Bar snapshot mean (µs): ",(Time.get_ticks_usec()-began)/1000.)
	bar.tickets.clear()
	bar.ready=[{"id":"A","glass":"rocks","color":"e27c21","garnish":"","drinkId":"latte","wellId":"pro","slot":1}]
	latest_snapshot.tasks=[{"id":"pickup","label":"Pick up","activityId":"server-delivery-seat-match","challengeKind":"tray","partyId":"group",
		"context":{"barWell":"pro","drinkOnly":true,"drinkLabel":"Latte","barGlass":"A"},"phaseIndex":0}]
	update()
	assert(not paper.visible and not plain.get_node("Receipt").visible and printer.count==0)
	assert(pro.get_node("Pickup1/PassSlip/Seat").is_visible_in_tree())
	var stale:=latest_snapshot.duplicate(true)
	stale.serverTime-=700
	stale.bar.tickets.append(hot)
	iso.bar_art.sync(iso,stale)
	assert(not paper.visible and printer.count==0)
	aim("pro",pro.get_node("Pickup1").position,Vector3(0,1.61,-.96))
	assert(hud.focus.get("pickup")=="pickup")
	click()
	assert(pickup=="pickup")
	bar.ready.clear()
	update()
	assert(not paper.visible and not plain.get_node("Receipt").visible and not printer.rows)
	bar.tickets=[hot]
	update()
	assert(paper.visible and not sound.last_fx.has("room/bar_print"))
	latest_snapshot.shift.state="closed"
	update()
	assert(not paper.visible and not screen.visible)
	# Let the audio mixer release the sampled printer cue before teardown.
	for source in sound.room_sources:
		if is_instance_valid(source):source.stop()
	await create_timer(.44).timeout
	current_floor.queue_free()
	sound.queue_free()
	for i in 3:await process_frame
	print("PASS bar hardware, spatial clicks, mix, privacy, skill clocks, dedup, wear and pickup")
	quit()
