extends SceneTree
var room:=preload("res://scripts/restaurant_floor.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var current_role_id:="manager"
var realtime
var current_shift_id:="test"
var attempted:=""
var attempted_body:={}
var dialog_open:=false
var clock_offset:=0
func floor_dialog_open() -> bool:return dialog_open
func send_command(action:String,_shift:String,_body:Dictionary) -> void:
	# No acknowledgement. Even a rejected command must give control back.
	attempted=action
	attempted_body=_body
func key(code:Key,repeat:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.echo=repeat
	event.pressed=true
	hud._input(event)

func approach(place:Dictionary) -> void:
	# Pick a walkable aisle square in reach, with no partition in the way.
	for cell in room.iso.coworkers.cells:
		room.motion.position=Vector2(cell)+Vector2(.5,.5)
		if hud._in_reach(place):return
	assert(false,"Could not reach "+str(place.title))
func check_look(active:bool) -> void:
	await process_frame
	await process_frame
	assert(hud.looking==active)
	if DisplayServer.get_name()!="headless":
		assert((Input.mouse_mode==Input.MOUSE_MODE_CAPTURED)==active)
	var old:=room.look_yaw
	var turn:=InputEventMouseMotion.new()
	turn.relative=Vector2(30,0)
	hud._input(turn)
	assert((old!=room.look_yaw)==active)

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
	run.call_deferred()
func show_guest_care() -> void:
	pass
func capture(label:String) -> void:
	for i in 6:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://../../run/models")
	assert(root.get_texture().get_image().save_png(dir.path_join(label+".png"))==OK)
func run() -> void:
	create_timer(17.).timeout.connect(quit.bind(1))
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])).active
	var panel:=Panel.new()
	root.add_child(panel)
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.local_id=data.presences[0].characterId
	room.set_snapshot(data)
	assert(room.toggle_iso())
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
	await check_look(true)
	assert(room.first_person and room.iso.lens.projection==Camera3D.PROJECTION_PERSPECTIVE)
	key(KEY_V)
	room.iso.refresh_camera()
	assert(room.first_person and room.iso.lens.projection==Camera3D.PROJECTION_PERSPECTIVE)
	assert(hud.events.size()>=4)
	assert(not preload("res://scripts/sound.gd").EFFECTS.has("step"))
	await check_doorway()
	var stand:=hud.events.filter(func(e):return e.key=="host-stand")
	assert(not stand.is_empty())
	var seated:=data.duplicate(true)
	seated.hostStand={"rotation":[{"id":"server","name":"Ada","turns":1}],
		"tables":[{"tableLabel":"T7","serverId":"server","serverName":"Ada","greeterId":null,"greetedBy":null}]}
	hud.refresh(seated)
	approach(stand.front())
	hud._select(stand.front())
	assert(hud.picker.find_children("*","Label",true,false).any(func(label):return label.text=="T7   ·   Ada   ·   Waiting"))
	var welcomed:=seated.duplicate(true)
	welcomed.hostStand.tables[0].greeterId="helper"
	welcomed.hostStand.tables[0].greetedBy="Cole"
	hud.refresh(welcomed)
	assert(hud.picker.find_children("*","Label",true,false).any(func(label):return label.text=="T7   ·   Ada   ·   Cole"))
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
	key(KEY_ESCAPE)
	assert(hud.shift_strip.visible)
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
	hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await check_look(false)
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
	print("Verified floor HUD, first-person lock, doorway clicks, silent movement, Escape, menu, rejected wash, dialogs and focus changes")
	quit()
