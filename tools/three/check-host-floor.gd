extends SceneTree
signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,message:String)
var bootstrap:Dictionary
var authenticated:=false
const HostFloor=preload("res://scripts/host_floor.gd")
const SectionColors=preload("res://scripts/section_colors.gd")
var room:=preload("res://scripts/restaurant_floor.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var current_role_id:="server"
var current_shift_id:="test"
var realtime
var clock_offset:=0
var sent:Array=[]
func send_command(kind:String,_shift:String,payload:Dictionary) -> String:
	sent.append([kind,payload])
	return "1"
func floor_dialog_open() -> bool:return false

func _initialize() -> void:run.call_deferred()

func approach(key:String) -> void:
	var place:Dictionary=hud.events.filter(func(e):return e.key==key).front()
	var spot:=Vector2.INF
	for cell in room.iso.coworkers.cells:
		room.motion.position=Vector2(cell)+Vector2(.5,.5)
		if not hud._in_reach(place):continue
		spot=room.motion.position
		# Prefer an open position when staff are already at the counter.
		if not hud.data.layout.crewPositions.any(func(p):return spot.distance_to(Vector2(p.x,p.y))<.9):break
	assert(spot.is_finite(),"No approach to "+key)
	room.motion.position=spot
	var ray:Vector3=place.point-Vector3(spot.x*.5,1.31,spot.y*.5)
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

func check_table_shapes() -> void:
	var plan:=HostFloor.new()
	root.add_child(plan)
	plan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout:={"width":43,"height":13,"walls":[],"cells":[],"objects":[]}
	var stand:={"floorTables":[],"tables":[]}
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
	assert(HostFloor.status_text(plan.tables["table-round-2"])=="Empty")
	assert(HostFloor.status_text(plan.tables["table-round-3"])=="Sat")
	assert(HostFloor.status_text(plan.tables["table-round-6"])=="Sat · Blocked")
	assert(HostFloor.status_text(plan.tables["table-round-8"])=="Blocked")
	models.free()
	plan.queue_free()

func run() -> void:
	create_timer(15.).timeout.connect(quit.bind(1))
	var file:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var data:Dictionary=file.active
	var panel:=Panel.new()
	root.add_child(panel)
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.local_id=data.presences[0].characterId
	bootstrap={"character":{"id":room.local_id}}
	room.set_content({"furniture":file.furniture})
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
	approach("host-stand")
	await capture("career-host-floor")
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
		assert(HostFloor.status_text(plan.tables[t.tableObjectId])==("Sat" if t.sat else "Empty"))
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
		assert(has_text("2 × Grilled salmon") and has_text("No onions") and has_text("1m ") and has_text("s ago"))
	await capture("career-pos-floor")
	await click(empty.tableObjectId)
	assert(has_text("No orders entered") and not has_text("salmon"))
	await click(file.joined[0])
	var updated:=data.duplicate(true)
	updated.posHistory.pop_back()
	hud.refresh(updated)
	assert(has_text("Lemonade") and not has_text("House salad"))
	var moving:=updated.duplicate(true)
	moving.erase("posHistory")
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
	action("Check ID").pressed.emit()
	assert(sent.back()==["bar.id",{"partyId":party,"seat":2}])
	hud.picker.find_child("PosOrders",true,false)._response("1",{})
	updated.bar.ids=[{"partyId":party,"seat":2,"age":35,"allowed":true,"cutOff":false}]
	hud.refresh(updated)
	await process_frame
	assert(has_text("Seat 2") and has_text("ID verified") and not action("Frozen island").disabled)
	await capture("pos-bar")
	action("Frozen island").pressed.emit()
	assert(sent.back()==["bar.order",{"partyId":party,"seat":2,"drinkId":"island","verified":true}])
	await check_table_shapes()
	print("Verified host and POS floor plans, section key, blocking and unblocking individual tables, joined checks, refresh and tablet orders")
	quit(0)
