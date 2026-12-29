extends SceneTree
signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,message:String)
var bootstrap:Dictionary
var authenticated:=false
const HostFloor=preload("res://scripts/host_floor.gd")
const SectionColors=preload("res://scripts/section_colors.gd")
var room:=preload("res://scripts/restaurant_floor.gd").new()
var current_floor=room
var hud:=preload("res://scripts/floor_hud.gd").new()
var current_role_id:="server"
var current_shift_id:="test"
var realtime
var clock_offset:=0
var sent:Array=[]
var api
var menu_reply:Callable
var latest_snapshot:Dictionary
var status:=""
func show_status(text:String) -> void:status=text

func get_json(path:String,callback:Callable) -> void:
	assert(path=="/v1/restaurants/%s/menu/guest"%hud.data.shift.restaurantId)
	menu_reply=callback
func send_command(kind:String,_shift:String,payload:Dictionary) -> String:
	sent.append([kind,payload])
	return "1"
func floor_dialog_open() -> bool:return false

func _initialize() -> void:run.call_deferred()

func approach(key:String,party:="") -> void:
	var place:Dictionary=hud.events.filter(func(e):return e.key==key and (not party or e.party==party)).front()
	var spot:=Vector2.INF
	for cell in room.iso.coworkers.cells:
		room.motion.position=Vector2(cell)+Vector2(.5,.5)
		if not hud._in_reach(place):continue
		spot=room.motion.position
		# Prefer an open position when staff are already at the counter.
		if not hud.data.layout.crewPositions.any(func(p):return spot.distance_to(Vector2(p.x,p.y))<.9):break
	assert(spot.is_finite(),"No approach to "+key)
	room.motion.position=spot
	var ray:Vector3=place.point-Vector3(spot.x*.5,preload("res://scripts/local_walk.gd").EYE,spot.y*.5)
	room.look_yaw=atan2(-ray.x,-ray.z)
	room.look_pitch=asin(ray.normalized().y)
	room.iso.refresh_camera()
	hud._select(place)

func capture(label:String) -> void:
	for i in 6:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://../../run/models")
	if OS.has_environment("RRO_HUD_CAPTURE_DIR"):dir=OS.get_environment("RRO_HUD_CAPTURE_DIR")
	assert(root.get_texture().get_image().save_png(dir.path_join(label+".png"))==OK)

func has_text(value:String) -> bool:
	return hud.picker.find_children("*","Label",true,false).any(func(l):return value in l.text)

func action(title:String) -> Button:
	return hud.picker.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with(title)).front()

func click(id:String) -> void:
	var plan=hud.picker.get_node("HostFloor")
	var pos:Vector2=plan._px(plan.tables[id].grid).get_center()+plan.global_position
	if hud.handheld:pos=hud.handheld.to_screen(pos)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=pos
		event.pressed=down
		root.push_input(event,true)
	await process_frame
	assert(plan.selected==id)

func drag_line(text:String,target:Vector2) -> void:
	var source:Label=hud.picker.find_children("*","Label",true,false).filter(func(l):return text in l.text).front()
	var start:Vector2=source.get_global_rect().get_center()
	if hud.handheld:
		start=hud.handheld.to_screen(start)
		target=hud.handheld.to_screen(target)
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.button_mask=MOUSE_BUTTON_MASK_LEFT
	press.position=start
	press.pressed=true
	root.push_input(press,true)
	var previous:=start
	for point in [start+Vector2(20.,0.),target]:
		var move:=InputEventMouseMotion.new()
		move.button_mask=MOUSE_BUTTON_MASK_LEFT
		move.position=point
		move.relative=point-previous
		previous=point
		root.push_input(move,true)
		await process_frame
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_LEFT
	release.position=target
	root.push_input(release,true)
	await process_frame

func check_table_shapes() -> void:
	var plan:=HostFloor.new()
	root.add_child(plan)
	plan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout:={"width":43,"height":13,"walls":[],"cells":[],"objects":[]}
	var stand:={"floorTables":[null,{}],"tables":[]}
	var models:=Node3D.new()
	var view:={"placed":{},"library":room.iso.library,"map_hash":0,"diners":preload("res://scripts/live_diners.gd").new()}
	for row in 2:
		for count in range(2,9):
			var sku:=("table-round-" if row==0 else "table-square-")+str(count)
			var span:=3 if count<4 else 4 if count<6 else 5
			var entry:={"id":sku,"definitionId":sku,"width":span,"height":span,"x":1+(count-2)*6,"y":1+row*6,"rotation":row*90}
			layout.objects.append(entry)
			stand.floorTables.append({"tableObjectId":sku,"label":"T%d"%(row*7+count-1),"seats":count,"partyId":null,
				"sectionIndex":count-2,"held":count%2==0,"sat":count%3==0,"blocked":count>5})
			view.placed[sku]=room.iso.place_furniture(models,sku,Vector3.ZERO,entry)
	plan.setup(room,{"layout":layout,"hostStand":stand},true)
	var crew:=preload("res://scripts/live_coworkers.gd").new()
	crew._build(view,layout)
	assert(crew.stations.dining.size()==14)
	await capture("career-table-shapes")
	for i in layout.objects.size():
		var id:String=layout.objects[i].id
		var table:Dictionary=plan.tables[id]
		assert(table.round_top==(i<7) and table.chairs.size()==i%7+2)
		assert(plan._hitboxes.has(id))
		assert(crew._target(view,{"roleId":"manager","slotIndex":i,"npc":{"activityId":"","tableObjectId":""}})==id)
		for pose:Transform2D in table.chairs:
			assert(table.grid.has_point(table.grid.get_center()+pose.origin))
	assert(plan.tables["table-square-2"].chairs[0].origin.normalized().is_equal_approx(Vector2.RIGHT))
	assert(HostFloor.status_text(plan.tables["table-round-2"])=="Held")
	assert(HostFloor.status_text(plan.tables["table-round-5"])=="Empty")
	assert(plan.available==2)
	assert(HostFloor.status_text(plan.tables["table-round-3"])=="Sat")
	assert(HostFloor.status_text(plan.tables["table-round-6"])=="Sat · Blocked")
	assert(HostFloor.status_text(plan.tables["table-round-8"])=="Blocked")
	models.free()
	plan.queue_free()

func key_press(code:int) -> void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.pressed=down
		root.push_input(event,true)
	await process_frame

func press_choice(text:String) -> void:
	await process_frame
	await process_frame
	var button:=action(text)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=button.get_global_rect().get_center()
		e.pressed=down
		root.push_input(e,true)

func check_at_table(updated:Dictionary,party:String) -> void:
	latest_snapshot=updated
	var before:=sent.size()
	var doc:={"partyId":party,"seat":2,"number":"822CBF35C112","photoKey":party+"/1",
		"today":"2026-12-27","born":"1991-07-01","expires":"2027-01-03"}
	hud._close_picker()
	approach("table",party)
	await press_choice("Ask for ID")
	await press_choice("Seat 2")
	assert(sent.size()==before+1 and sent.back()==["bar.id",{"partyId":party,"seat":2}])
	command_rejected.emit("1","Wait for the guest to return.")
	assert(not hud.picker and "guest to return" in status)
	approach("table",party)
	await press_choice("Ask for ID")
	await press_choice("Seat 2")
	command_acknowledged.emit("1",{"idCard":doc})
	await press_choice("Hand back")
	assert(not hud.picker and sent.size()==before+2 and 2 in hud._unchecked(party))
	approach("table",party)
	await press_choice("Ask for ID")
	await key_press(KEY_RIGHT)
	await key_press(KEY_RIGHT)
	await key_press(KEY_E)
	assert(sent.size()==before+3 and sent.back()==["bar.id",{"partyId":party,"seat":2}])
	command_acknowledged.emit("1",{"idCard":doc})
	await press_choice("Accept ID")
	assert(sent.back()==["bar.id",{"partyId":party,"seat":2,"idNumber":doc.number,"idDecision":"accept"}])
	# Real shifts publish the updated snapshot before the decision receipt.
	updated.bar.ids=[{"partyId":party,"seat":2,"age":35,"allowed":true,"cutOff":false}]
	hud.refresh(updated)
	assert(hud.picker.pending)
	command_acknowledged.emit("1",{"idsChecked":true,"idResult":{"message":"ID verified."}})
	assert(not hud.picker and 2 not in hud._unchecked(party) and status=="ID verified.")
	approach("table",party)
	await press_choice("Ask for ID")
	assert(not hud.picker.seat_buttons.has(2))
	room.motion.position=Vector2(-10.,-10.)
	hud.refresh(updated)
	assert(not hud.picker)

func page_click(name:String) -> void:
	var menu=hud.menu_copy
	while menu.fold_time<1. or menu.lift<.95:await process_frame
	while menu.fold_time<1.:await process_frame
	for i in 3:await process_frame
	var button:Button=menu.find_child(name,true,false)
	assert(is_instance_valid(button) and not button.disabled)
	var index:int=menu.surfaces.find(button.get_viewport())
	var center:=button.get_global_rect().get_center()
	var unit:Vector2=center/Vector2(menu.PAGE_SIZE)-Vector2(.5,.5)
	var world:Vector3=menu.leaves[index].to_global(Vector3(unit.x*menu.LEAF.x,-unit.y*menu.LEAF.y,0.))
	var point:Vector2=menu.camera.unproject_position(world)/Vector2(menu.camera.get_viewport().size)*menu.size
	var pos:Vector2=menu.get_global_transform_with_canvas()*point
	var hover:=InputEventMouseMotion.new()
	hover.position=pos
	hover.global_position=pos
	root.push_input(hover,true)
	await process_frame
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=pos
		event.global_position=pos
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)
	await process_frame

func check_menu(data:Dictionary,copy:Dictionary) -> void:
	api=self
	var other:=data.duplicate(true)
	other.presences[0].roleId="cook"
	hud.refresh(other)
	assert(not hud.picker.find_child("ReadMenu",true,false))
	hud.refresh(data)
	action("Read guest menu").pressed.emit()
	assert(action("Getting menu").disabled)
	menu_reply.call(false,{},503)
	assert(not action("Read guest menu").disabled)
	action("Read guest menu").pressed.emit()
	await key_press(KEY_ESCAPE)
	approach("host-stand")
	menu_reply.call(true,copy,200)
	assert(not hud.menu_copy,"A late reply must not take over a new picker")
	action("Read guest menu").pressed.emit()
	menu_reply.call(true,copy,200)
	var book=hud.menu_copy
	assert(book and book.venue==data.restaurant.name and book.visit==copy and book.camera==room.iso.lens)
	assert(not hud.picker.visible and hud.input_blocked())
	assert(not book.has_method("_send") and not book.find_child("ViewCheck",true,false))
	await page_click("NextPage")
	assert(book.spread==1 and book.fold_time<1.)
	await key_press(KEY_LEFT)
	assert(book.spread==0)
	await page_click("Page_main")
	assert(book.page=="main")
	var dish:Dictionary=book.spreads[book.spread].items.back()
	await page_click("Dish_"+dish.id)
	assert(book.chosen==dish and not book.find_child("PlaceOrder",true,false))
	var changed:=data.duplicate(true)
	changed.hostStand.floorTables[0].blocked=true
	hud.refresh(changed)
	assert(hud.menu_copy==book and book.chosen==dish)
	await capture("server-guest-menu")
	await page_click("Page_side")
	assert(book.page=="side")
	await page_click("ReturnMenu")
	assert(not hud.menu_copy and hud.picker.visible)
	action("Read guest menu").pressed.emit()
	menu_reply.call(true,copy,200)
	await key_press(KEY_ESCAPE)
	assert(not hud.menu_copy and hud.picker.visible and not room.iso.lens.has_node("HandheldMenu"))
	action("Read guest menu").pressed.emit()
	menu_reply.call(true,copy,200)
	hud.refresh(other)
	assert(not hud.menu_copy and not hud.picker)
	assert(sent.is_empty() and not room.guest_menu)
	await process_frame
	# Verify the same leaves still select a real order only for a guest.
	var guest=preload("res://scripts/dining_menu.gd").new()
	room.add_child(guest)
	var visit:Dictionary=copy.merged({"stage":"drink","partyId":"ref","revision":1,"size":1,"tableLabel":"T1",
		"total":0,"lines":[],"balance":10000,"takingOrder":true})
	guest.setup({"current_floor":room,"latest_snapshot":{"restaurant":data.restaurant,"visit":visit}})
	guest._pick(guest.spreads[0].items[0])
	assert(guest.chosen and guest.find_child("PlaceOrder",true,false))
	guest.step_page(1)
	assert(not guest.chosen and not guest.find_child("PlaceOrder",true,false))
	guest.queue_free()
	await process_frame
	hud.refresh(data)
	approach("host-stand")
	await process_frame
	print("Verified physical menu pickup, paging, guest isolation, role changes, delayed responses and return")

func prepare_floor(data:Dictionary,furniture:Array,worker:String) -> void:
	var panel:=Panel.new()
	root.add_child(panel)
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.local_id=worker
	bootstrap={"character":{"id":room.local_id}}
	room.set_content({"furniture":furniture})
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
	hud.setup(self,room,panel)
	await process_frame

func check_host_sizes(data:Dictionary) -> void:
	var previous:=root.size
	var canvas:=root.content_scale_size
	var id:String=data.hostStand.floorTables.back().tableObjectId
	for area in [Vector2i(800,450),Vector2i(3840,2160)]:
		root.size=area
		root.content_scale_size=area
		for i in 3:await process_frame
		assert(hud.size==Vector2(area))
		approach("host-stand")
		for i in 3:await process_frame
		var plan=hud.picker.get_node("HostFloor")
		assert(plan._hitboxes.has(id) and hud.get_global_rect().encloses(plan.get_global_rect()))
		await click(id)
		for i in 3:await process_frame
		var block:=hud.picker.find_child("HostBlock",true,false) as Button
		assert(plan.selected==id and not block.disabled)
		assert(hud.get_global_rect().encloses(block.get_global_rect()))
		var list:ScrollContainer=hud.picker.find_children("*","ScrollContainer",true,false).front()
		if list.is_ancestor_of(block):assert(list.get_global_rect().grow(1.).encloses(block.get_global_rect()))
		block.pressed.emit()
		assert(sent.back()[0]=="host.block" and sent.back()[1].tableObjectId==id)
		sent.clear()
		hud._close_picker()
	root.content_scale_size=canvas
	root.size=previous
	for i in 3:await process_frame
	print("Verified host map selection and visible block action at 800 × 450 and 3840 × 2160.")

func run() -> void:
	create_timer(15.).timeout.connect(quit.bind(1))
	var file:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var data:Dictionary=file.active
	await prepare_floor(data,file.furniture,data.presences[0].characterId)
	if DisplayServer.get_name()=="headless":await check_host_sizes(data)
	approach("host-stand")
	await capture("career-host-floor")
	if file.has("menu"):await check_menu(data,file.menu)
	var plan=hud.picker.get_node("HostFloor")
	assert(plan.available>0 and plan.tables.size()==data.hostStand.floorTables.size())
	assert(has_text("Table list") and has_text("Your tables") and has_text("Sat") and has_text("Empty"))
	for value in ["Waiting","Greeted","Reserved","Turns","Lemonade"]:assert(not has_text(value))
	var key:=hud.picker.find_child("SectionKey",true,false)
	assert(key.get_child_count()==data.hostStand.rotation.size())
	for server in data.hostStand.rotation:
		var label:String="You" if server.id==room.local_id else server.name
		var swatch:Panel=key.get_children().filter(func(p):return p.get_child(0).text==label).front()
		assert(swatch.get_theme_stylebox("panel").bg_color==SectionColors.section_color(server.sectionIndex))
	for t in data.hostStand.floorTables:
		assert(plan.tables[t.tableObjectId].label==t.label)
		assert(plan.tables[t.tableObjectId].sectionIndex==t.sectionIndex)
		assert(HostFloor.status_text(plan.tables[t.tableObjectId])==("Sat" if t.sat else "Held" if t.held else "Empty"))
	for s in data.layout.tableSlides:
		assert(plan.tables[s.id].grid.position==Vector2(s.x,s.y))
	var empty:Dictionary=data.hostStand.floorTables.filter(func(t):return not t.held).front()
	var table_id:String=empty.tableObjectId
	assert(hud.picker.find_child("HostBlock",true,false).disabled)
	await click(table_id)
	action("Block "+empty.label).pressed.emit()
	assert(sent==[["host.block",{"tableObjectId":table_id,"blocked":true}]])
	var marked:=data.duplicate(true)
	for t in marked.hostStand.floorTables:
		if t.tableObjectId in [file.joined[0],table_id]:t.blocked=true
	hud.refresh(marked)
	await capture("career-host-blocked")
	plan=hud.picker.get_node("HostFloor")
	assert(plan.selected==table_id and has_text("Blocked") and has_text("Sat · Blocked"))
	assert("Blocked" in plan._get_tooltip(plan._hitboxes[table_id].get_center()))
	action("Unblock "+empty.label).pressed.emit()
	assert(sent.back()==["host.block",{"tableObjectId":table_id,"blocked":false}])
	if plan.tables.size()>16:
		await click(data.hostStand.floorTables.back().tableObjectId)
		await process_frame
		var block:=hud.picker.find_child("HostBlock",true,false)
		var swatches:=hud.picker.find_child("SectionKey",true,false)
		var list:ScrollContainer=hud.picker.find_children("*","ScrollContainer",true,false).front()
		assert(list.scroll_vertical>0 and swatches.get_global_rect().end.y<=block.global_position.y)
		assert(block.get_global_rect().end.y<=list.global_position.y)
	await click(file.joined[0])
	assert(plan._selection()==[file.joined[0]])
	if plan.tables.size()>16:await capture("career-host-joined")
	action("Unblock "+plan.tables[file.joined[0]].label).pressed.emit()
	assert(sent.back()==["host.block",{"tableObjectId":file.joined[0],"blocked":false}])
	sent.clear()
	var viewer:=marked.duplicate(true)
	viewer.presences[0].kind="customer"
	hud.refresh(viewer)
	assert(not hud.picker.find_child("HostBlock",true,false))
	assert(hud.picker.get_node("HostFloor").selected==file.joined[0])
	hud._close_picker()
	hud.refresh(data)
	approach("pos-terminal")
	await process_frame
	await process_frame
	assert(has_text("Select a table") and not has_text("Lemonade"))
	assert(hud.picker.find_child("SectionKey",true,false) and not hud.picker.find_child("HostBlock",true,false))
	for id in file.joined:
		await click(id)
		assert(has_text("2 × Grilled salmon") and has_text("No onions") and not has_text("Order history"))
		assert(has_text("Seat 1     $22.00") and has_text("Seat 2     $11.00"))
	await process_frame
	var second=hud.picker.find_children("*","Label",true,false).filter(func(l):return l.text.begins_with("Seat 2     ")).front()
	await drag_line("Lemonade",second.get_global_rect().get_center())
	assert(sent.size()==1 and sent[0][1].lineId=="a" and sent[0][1].seat==2 and sent[0][1].action=="move")
	command_rejected.emit("1","Check changed.")
	assert(has_text("Check changed."))
	sent.clear()
	await capture("career-pos-floor")
	await click(empty.tableObjectId)
	assert(has_text("No orders entered") and not has_text("salmon"))
	await click(file.joined[0])
	var updated:=data.duplicate(true)
	updated.posChecks[0].lines.pop_back()
	updated.posChecks[0].totalCents-=400
	updated.posChecks[0].seatCents[2]-=400
	hud.refresh(updated)
	assert(has_text("Lemonade") and not has_text("House salad"))
	var moving:=updated.duplicate(true)
	moving.erase("posChecks")
	hud.refresh(moving)
	assert(has_text("Checking orders") and not has_text("Lemonade"))
	hud.refresh(updated)
	assert(has_text("Lemonade"))
	hud._close_picker()
	updated.layout.pos.tablets=true
	hud.refresh(updated)
	hud.open_tablet()
	await process_frame
	await process_frame
	await click(file.joined[1])
	assert(has_text("Handheld POS") and has_text("Grilled salmon"))
	await process_frame
	var tablet_plan=hud.picker.get_node("HostFloor")
	var other:String=updated.posChecks[1].partyId
	var target=tablet_plan.tables[tablet_plan.groups[other][0]]
	var at:Vector2=tablet_plan._px(target.grid).get_center()+tablet_plan.global_position
	await drag_line("Lemonade",at)
	assert(has_text("Move Lemonade"))
	action("Cancel").pressed.emit()
	assert(sent.is_empty() and has_text("OPEN CHECK"))
	await process_frame
	await drag_line("Lemonade",at)
	action("Seat 2").pressed.emit()
	assert(sent.size()==1 and sent[0][1].toPartyId==other and sent[0][1].seat==2 and sent[0][1].revision==0)
	command_acknowledged.emit("1",{"moved":true})
	assert(has_text("Moved Lemonade"))
	sent.clear()
	var party:String=hud.picker.get_node("HostFloor").tables[file.joined[1]].party
	updated.posChecks=[{"partyId":party,"printedAt":null,"totalCents":4810,"coverCents":4610,"creditCents":0,"percent":0,
		"discountCents":0,"locked":false,"lines":[{"label":"Lemonade","quantity":2,"totalCents":200}]}]
	hud.refresh(updated)
	await process_frame
	assert(has_text("OPEN CHECK") and has_text("$48.10"))
	var buttons:=hud.picker.find_children("*","Button",true,false)
	buttons.filter(func(b):return b.text=="Print check").front().pressed.emit()
	assert(sent[0][0]=="table.receipt" and sent[0][1].partyId==party and sent[0][1].totalCents==4810)
	buttons.filter(func(b):return b.text=="Discount").front().pressed.emit()
	buttons.filter(func(b):return b.text.begins_with("10%")).front().pressed.emit()
	assert(sent[1][1].action=="discount" and sent[1][1].percent==10)
	await capture("pos-receipt")
	updated.posChecks[0].canOrderBar=true
	updated.bar={"menu":[
		{"id":"lager","label":"Lager","priceCents":540,"frozen":false,"alcoholic":true},
		{"id":"rum-cola","label":"Rum & cola","priceCents":680,"frozen":false,"alcoholic":true},
		{"id":"island","label":"Frozen island punch","priceCents":1190,"frozen":true,"alcoholic":true},
		{"id":"berry-shake","label":"Berry shake","priceCents":620,"frozen":true,"alcoholic":false}],
		"orders":[],"ids":[]}
	hud.refresh(updated)
	await process_frame
	action("Bar round").pressed.emit()
	action("›").pressed.emit()
	action("Frozen").pressed.emit()
	assert(action("Frozen island").disabled and not action("Berry shake").disabled)
	assert(has_text("Check ID at the guest"))
	assert(2 in hud._unchecked(party))
	await check_at_table(updated,party)
	hud.open_tablet()
	await process_frame
	await process_frame
	await click(file.joined[1])
	action("Bar round").pressed.emit()
	action("›").pressed.emit()
	action("Frozen").pressed.emit()
	await process_frame
	assert(has_text("Seat 2") and has_text("ID verified") and not action("Frozen island").disabled)
	await capture("pos-bar")
	action("Frozen island").pressed.emit()
	assert(sent.back()==["bar.order",{"partyId":party,"seat":2,"drinkId":"island","verified":true}])
	await check_table_shapes()
	await check_crew_mop(data.duplicate(true))
	print("Verified host and POS floor plans, section key, blocking and unblocking individual tables, joined checks, refresh and tablet orders")
	quit(0)

func check_crew_mop(data:Dictionary) -> void:
	var view=room.iso
	var gear=hud.equipment
	hud._close_picker()
	hud.set_process(false)
	hud.hide()
	room.set_process(false)
	var slot:Dictionary=data.dutySlots.filter(func(s):return s.get("staffing")=="npc" and s.get("npc") is Dictionary).front()
	var location:Dictionary=data.layout.crewPositions.filter(func(p):return p.id==slot.id).front()
	location.x=6.5
	location.y=5.5
	slot.npc.activityId="dishwasher-breakage-containment"
	slot.npc.workSpot={"x":6.5,"y":6.8}
	slot.npc.partner=""
	data.layout.tools=[{"worker":"npc/"+slot.id,"tool":"mop","mopping":false}]
	view.update_snapshot(data,room.local_id)
	var crew:Dictionary=view.coworkers.crew[slot.id]
	crew.path.clear()
	crew.actor.position=crew.goal
	crew.actor.rotation.y=0.
	var bucket:Node3D=gear.models.mop
	var mop:Node3D=bucket.get_node("StringMop")
	var camera:Camera3D=view.lens
	camera.position=crew.goal+Vector3(-1.46,1.35,1.8)
	camera.look_at(crew.actor.global_position+Vector3.UP*.77,Vector3.UP)
	assert(gear==view.equipment and gear.held.mop=="npc/"+slot.id)
	assert(not hud._hands_busy() and bucket.visible)
	for i in 60:view.coworkers.animate(view,1./60.)
	assert(bucket.position.distance_to(crew.goal)<.55 and mop.global_position.y>.10)
	data.layout.tools[0].mopping=true
	view.update_snapshot(data,room.local_id)
	for i in 75:view.coworkers.animate(view,1./60.)
	var start:=mop.global_position
	assert(start.y<.04 and start.distance_to(crew.actor.global_position)>.45)
	# Each worker has a different phase. Two samples can straddle a turn
	# and land in the same spot even when the mop covered the whole floor.
	var sweep:=AABB(start,Vector3.ZERO)
	for i in 120:
		view.coworkers.animate(view,1./60.)
		sweep=sweep.expand(mop.global_position)
	assert(sweep.size.length()>.4 and sweep.end.y<.04)
	await capture("npc-mop")
	data.layout.tools=[]
	view.update_snapshot(data,room.local_id)
	assert(not gear.held.has("mop") and not crew.has("mop") and mop.position.is_equal_approx(Vector3(-.08,.13,0)))
	print("Verified NPC bucket pickup, mop strokes, shared ownership and return")
