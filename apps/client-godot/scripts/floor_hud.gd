extends Control
## The room is the work surface. Only a selected place shows its own orders.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("102b39")
const SEA:=Color("087478")
const GOLD:=Color("ffd38a")
const WHITE:=Color("fff8e9")
const STATIONS:={"range":"Grill","prep":"Prep counter","host-stand":"Host stand","pass":"Pass","service-station":"Drinks","dish-machine":"Dish pit"}
var game
var room
var panel: Control
var equipment:=preload("res://scripts/floor_equipment.gd").new()
var bar: HBoxContainer
var tickets: Button
var camera: Button
var info: Label
var picker: Panel
var sheet: Control
var data: Dictionary
var events: Array=[]
var focus: Dictionary={}
var flash:=0.
var look_speed:=.0026
var sweep:=0.
var highlights: Array[Vector2]=[]

func setup(host,view,queue: Control) -> void:
	game=host
	room=view
	panel=queue
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.hide()
	bar=HBoxContainer.new()
	bar.add_theme_constant_override("separation",6)
	add_child(bar)
	camera=_action("V   First person",toggle_camera)
	_action("C   Character",_sheet.bind("duty_character"))
	_action("N   Notes",_sheet.bind("server_notepad"))
	if game.current_role_id=="manager":_action("Manage floor",game.show_guest_care)
	tickets=_action("Tab   Tickets",toggle_tickets)
	info=UI.text(self,Rect2(),"",17,WHITE,720,HORIZONTAL_ALIGNMENT_CENTER)
	info.mouse_filter=MOUSE_FILTER_IGNORE
	info.add_theme_stylebox_override("normal",UI.box(Color("102b39ea"),Color("71b7ac"),18))
	resized.connect(_layout)
	refresh(room.snapshot)
	_layout.call_deferred()

func _layout() -> void:
	if not is_instance_valid(bar):return
	bar.reset_size()
	bar.position=Vector2(maxf(8,size.x-bar.size.x-14),12)
	room.status_3d.visible=false
	info.size=Vector2(minf(480,size.x-30),38)
	info.position=Vector2((size.x-info.size.x)/2,size.y-115)

func _action(title:String,cb:Callable) -> Button:
	var b:=Button.new()
	bar.add_child(b)
	b.text="  "+title+"  "
	b.focus_mode=FOCUS_NONE
	b.custom_minimum_size.y=39
	b.add_theme_font_override("font",UI.font(730))
	b.add_theme_font_size_override("font_size",16)
	UI.skin(b,INK,Color("418084"),SEA,19)
	b.pressed.connect(cb)
	return b

func toggle_tickets() -> void:
	_close_picker()
	_unlock()
	panel.visible=not panel.visible
	tickets.text="  Hide tickets  " if panel.visible else "  Tab   Tickets  "

func _sheet(file:String) -> void:
	if is_instance_valid(sheet):return
	var path:="res://scripts/"+file+".gd"
	if not ResourceLoader.exists(path):return
	_unlock()
	_close_picker()
	sheet=load(path).new()
	game.add_child(sheet)
	sheet.setup(game)
	sheet.tree_exiting.connect(func():
		if is_instance_valid(room):room.set_process(true))
	room.set_process(false)

func refresh(s:Dictionary) -> void:
	if s.get("vitals",{}).get("at",0)!=data.get("vitals",{}).get("at",0):flash=1.6
	data=s
	events=[]
	equipment.sync(room.iso,s)
	var tables:={}
	for p in s.get("parties",[]):
		if p.get("tableObjectId"):tables[p.tableObjectId]=p
		for t in p.get("tables",[]):tables[t.tableObjectId]=p
	var seen:={}
	for obj in s.layout.objects:
		if not room.iso.placed.has(obj.id):continue
		var party:Dictionary=tables.get(obj.id,{})
		var key:String="table" if party else obj.definitionId
		if not party and not STATIONS.has(key):continue
		var point:Vector3=room.iso.placed[obj.id].position
		point.y=.75 if party else .91
		var title:String=party.get("tableLabel",STATIONS.get(key,"Table"))
		var event:={"key":key,"title":title,"point":point,"party":party.get("id",""),"jobs":[]}
		for t in s.get("tasks",[]):
			if not _available(t):continue
			var station:=_station(t)
			if t.context.get("cleanup")=="spills" or t.context.get("surface")=="restroom" or (t.context.get("cleanup")=="maintenance" and not t.context.get("damageReport") and s.layout.get("restroom")):continue
			if key=="table":
				if station!="table" or t.get("partyId",t.context.get("prebus",{}).get("party"))!=party.id and t.context.get("prebus",{}).get("party")!=party.id:continue
			elif key!=station:continue
			event.jobs.append(t)
			seen[t.id]=true
		events.append(event)
	# Some small venues share work surfaces. Keep otherwise orphaned
	# tickets at the nearest relevant station without revealing hidden calls.
	for t in s.get("tasks",[]):
		if seen.has(t.id) or not _available(t):continue
		if t.context.get("cleanup")=="spills":continue
		if s.layout.get("restroom") and (t.context.get("surface")=="restroom" or (t.context.get("cleanup")=="maintenance" and not t.context.get("damageReport"))):
			var r:Dictionary=s.layout.restroom.sink
			events.append({"key":"restroom","title":"Restroom","party":"","point":Vector3(r.x,1.4,r.y)*.5,"jobs":[t]})
			continue
		var nearest:Dictionary={}
		for place in events:
			if place.key=="table":continue
			if not nearest or place.key=="host-stand":nearest=place
			if t.ownerRoleId in ["cook","chef"] and place.key=="range":
				nearest=place
				break
		if nearest:nearest.jobs.append(t)
	if s.layout.get("restroom") and not events.any(func(e):return e.key=="restroom"):
		var point:Dictionary=s.layout.restroom.sink
		events.append({"key":"restroom","title":"Restroom sink","point":Vector3(point.x,1.4,point.y)*.5,"jobs":[],"party":""})
	if s.layout.get("janitorDock"):
		events.append({"key":"tools","title":"Cleaning station","point":equipment.dock+Vector3.UP*.73,"jobs":[],"party":""})
	if is_instance_valid(picker) and picker.has_meta("ids"):
		var ids:Array=picker.get_meta("ids")
		if not ids.is_empty() and not s.get("tasks",[]).any(func(t):return ids.has(t.id) and _available(t)):_close_picker()
	queue_redraw()

func _available(t:Dictionary) -> bool:
	return not t.get("claimedByCharacterId") or t.claimedByCharacterId==room.local_id

func _station(t:Dictionary) -> String:
	var ctx:Dictionary=t.context
	var surface:String=ctx.get("surface","")
	if surface:
		return {"floor":"host-stand","drinks":"service-station","host":"host-stand","grill":"range","pass":"pass","sink":"dish-machine","prep":"prep"}.get(surface,"dish-machine")
	match t.challengeKind:
		"sear":return "range"
		"prep":return "prep"
		"inspect":return "pass"
		"tray":
			if _drink_pickup(t):return "service-station"
			return "table" if ctx.get("drinkOnly") or t.phaseIndex>0 else "pass"
		"pour":return "service-station"
		"scrub","trash","spill","maintenance","rack":return "dish-machine"
		"seat","staff","dispatch":return "host-stand"
	return "table"

func _drink_pickup(t:Dictionary) -> bool:
	return data.layout.get("walkToWork",false) and t.context.get("drinkOnly",false) and not t.context.get("drinkCarried",false)

func _select(place:Dictionary) -> void:
	_close_picker()
	_unlock()
	var jobs:Array=place.jobs
	var spot:String=place.party if place.key=="table" else "kitchen" if place.key=="range" else ""
	var tubs:Array=data.get("busTubs",[]).filter(func(t):return t.workerId==room.local_id)
	var drop:bool=place.key=="dish-machine" and not tubs.is_empty()
	var sink:bool=place.key in ["dish-machine","restroom"]
	var extras:=int(sink)+int(drop)+int(place.key=="prep")+int(jobs.any(func(t):return t.has("rackSteps")))
	var amount:=3 if place.key=="tools" else jobs.size()+extras
	var height:=float(76+mini(5,amount)*52+(52 if spot else 0))
	picker=Panel.new()
	picker.add_theme_stylebox_override("panel",UI.box(Color("102b39fa"),Color("7dc9bf"),24,2))
	var where:=Vector2(size.x*.5,size.y*.5) if room.first_person else get_local_mouse_position()
	where.x=clampf(where.x-190,12,size.x-390)
	where.y=clampf(where.y-45,56,size.y-height-15)
	UI.place(self,picker,Rect2(where,Vector2(378,height)))
	picker.set_meta("ids",jobs.map(func(t):return t.id))
	UI.text(picker,Rect2(20,8,290,46),place.title,23,GOLD,820)
	UI.skin(UI.button(picker,Rect2(319,10,44,42),"×",_close_picker,25),INK,INK,SEA,19)
	var scroll:=ScrollContainer.new()
	UI.place(picker,scroll,Rect2(14,57,350,height-65))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",6)
	scroll.add_child(rows)
	if place.key=="tools":
		var mine=equipment.held.find_key(room.local_id)
		for tool in equipment.TOOLS:
			var label:String=equipment.TOOLS[tool]
			if mine==tool:_choice(rows,"Return "+label,_equipment.bind(tool,"return"),true)
			elif not equipment.held.has(tool) and not mine:_choice(rows,"Take "+label,_equipment.bind(tool,"take"),true)
			else:
				var note:=Label.new()
				note.text=label+("   ·   In use" if equipment.held.has(tool) else "")
				rows.add_child(note)
		return
	if drop:_choice(rows,"Unload dirty dishes",_unload,true)
	if sink:_choice(rows,"Wash hands",_wash_hands,data.get("hygiene",{}).get("dirty",false))
	if place.key=="prep":_choice(rows,"Prep ingredients",_prep,false)
	if spot:_choice(rows,"Check "+str(place.title),_check.bind(spot),false)
	for t in jobs:
		var label:=str(t.context.get("event",t.label))
		if t.context.get("drinkOnly"):label="Pick up drinks" if _drink_pickup(t) else "Serve drinks"
		elif t.challengeKind=="tray":label="Serve food" if t.phaseIndex else "Load tray"
		elif t.challengeKind=="sear":label="Check pan" if t.context.get("panActive") else "Start cooking"
		for p in data.parties:
			if t.partyId==p.id and place.key!="table":label=str(p.tableLabel)+"   ·   "+label
		if t.phaseIndex>0 and t.challengeKind!="tray":label="Resume "+label.to_lower()
		_choice(rows,label,_start.bind(t.id),true)
		if t.get("rackSteps"):_choice(rows,"Wash a rack",_rack.bind(t),false)
	if not jobs and not spot and not extras:
		UI.text(picker,Rect2(20,42,340,28),"Nothing waiting",15,WHITE,560)

func _choice(rows:VBoxContainer,label:String,cb:Callable,active:bool) -> void:
	var b:=Button.new()
	b.text=label
	b.custom_minimum_size=Vector2(333,46)
	b.clip_text=true
	b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_override("font",UI.font(740))
	b.add_theme_font_size_override("font_size",17)
	b.pressed.connect(cb)
	rows.add_child(b)
	UI.skin(b,SEA if active else INK,Color("398b8a"),Color("157d86"),15)

func _equipment(tool:String,operation:String) -> void:
	_close_picker()
	game.realtime.send_command("floor.tool",game.current_shift_id,{"tool":tool,"operation":operation})

func _wash_hands() -> void:
	_close_picker()
	game.realtime.send_command("hygiene.wash",game.current_shift_id,{})

func _unload() -> void:
	_close_picker()
	game.realtime.send_command("floor.unload",game.current_shift_id,{})

func _prep() -> void:
	_close_picker()
	game.open_portions()

func _rack(task:Dictionary) -> void:
	_close_picker()
	game.current_task_panel.start_rack(task)

func can_start(t:Dictionary) -> bool:
	var wet:bool=t.context.get("cleanup")=="spills"
	var held=equipment.held.find_key(room.local_id)
	if held and not (wet if held=="mop" else t.context.get("surface")=="floor"):
		game.show_status("Return the "+str(equipment.TOOLS[held]).to_lower()+" to the cleaning station.")
		return false
	if wet and held!="mop":
		game.show_status("Get the mop bucket from the cleaning station.")
		return false
	var stop=t.get("stop")
	if stop and room.motion.position.distance_to(Vector2(stop.x,stop.y))>float(stop.reach)+.04:
		game.show_status("Walk to "+str(stop.label)+".")
		return false
	return true

func _check(id:String) -> void:
	_close_picker()
	if room.first_person:game.realtime.send_command("floor.check",game.current_shift_id,{"spotId":id})
	else:room.request_visit(id)

func _start(id:String) -> void:
	_close_picker()
	for t in data.tasks:
		if t.id==id and _available(t):
			game.begin_activity(t)
			return
	game.show_status("That job is already covered.")

func open_ticket(id:String) -> bool:
	for t in data.tasks:
		if t.id==id and _available(t):
			_select({"jobs":[t],"title":STATIONS.get(_station(t),"Floor"),"key":"prop","party":""})
			return true
	return false

func _close_picker() -> void:
	if is_instance_valid(picker):
		picker.hide()
		picker.queue_free()
		picker=null

func pick_world(at:Vector2) -> bool:
	if is_instance_valid(picker):
		_close_picker()
		return true
	if room.first_person:
		_capture()
		return true
	var place:=_near(at)
	if not place:return false
	_select(place)
	return true

func _near(at:Vector2) -> Dictionary:
	var selected:Dictionary={}
	var lens:Camera3D=room.iso.lens
	var limit:=48.
	var eye:bool=room.first_person
	if eye:limit=.58
	for place in events:
		var point:Vector3=place.point
		var d:=0.
		if eye:
			var ray:=point-lens.position
			var depth:float=ray.dot(-lens.basis.z)
			if depth<0 or depth>2.25:continue
			d=ray.cross(lens.basis.z).length()+depth*.035
		else:d=room.iso.project_to_floor(point).distance_to(at)
		if d<limit:
			limit=d
			selected=place
	return selected

func input_blocked() -> bool:
	var editor:=get_viewport().gui_get_focus_owner()
	return is_instance_valid(picker) or is_instance_valid(sheet) or editor is LineEdit or editor is TextEdit

func toggle_camera() -> void:
	if not is_instance_valid(room.iso):return
	_close_picker()
	room.first_person=not room.first_person
	room.iso.eye_level(room.first_person)
	equipment.perspective(room.iso,room.first_person)
	var lens:Camera3D=room.iso.lens
	room.visits.visible=not room.first_person
	if room.first_person:
		room.look_yaw=room.iso.angle
		room.look_pitch=-.20
		camera.text="  V   Isometric  "
		_capture()
		_eye()
	else:
		_unlock()
		camera.text="  V   First person  "
		lens.projection=Camera3D.PROJECTION_ORTHOGONAL
		lens.keep_aspect=Camera3D.KEEP_WIDTH
		lens.near=.05
		if room.iso.actors.has(room.local_id):room.iso.actors[room.local_id].actor.show()
		room.iso.refresh_camera()
		highlights=[]
	_layout()

func _eye() -> void:
	var view=room.iso
	var lens:Camera3D=view.lens
	room.visits.hide()
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.fov=73.
	lens.near=.035
	var recovery:=clampf((room.down_until-Time.get_ticks_msec())/650.,0.,1.)
	lens.position=Vector3(room.motion.position.x*.5,1.31-.46*recovery,room.motion.position.y*.5)
	lens.rotation=Vector3(room.look_pitch,room.look_yaw,0.)
	if view.actors.has(room.local_id):view.actors[room.local_id].actor.hide()
	for segment in view.walls:segment[0].visible=true
	view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)

func _capture() -> void:
	if room.first_person and not room.visits_blocked:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _unlock() -> void:
	if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	_unlock()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_unlock()

func _input(event:InputEvent) -> void:
	if not is_instance_valid(room) or room.visits_blocked or not room.is_processing() or not is_visible_in_tree():return
	if is_instance_valid(picker) and event is InputEventKey and event.keycode==KEY_ESCAPE:
		_close_picker()
		get_viewport().set_input_as_handled()
		return
	if input_blocked():return
	var captured:bool=Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and room.first_person
	if captured and event is InputEventMouseMotion:
		room.look_yaw-=event.relative.x*look_speed
		room.look_pitch=clampf(room.look_pitch-event.relative.y*look_speed,-1.35,1.23)
	elif captured and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		_interact()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_V:toggle_camera()
			KEY_C:_sheet("duty_character")
			KEY_N:_sheet("server_notepad")
			KEY_TAB:toggle_tickets()
			KEY_ESCAPE:
				if not captured:return
				_unlock()
			KEY_E,KEY_F:
				if not captured:return
				_interact()
			_:return
	else:return
	get_viewport().set_input_as_handled()

func _interact() -> void:
	if focus.has("id"):open_ticket(focus.id)
	elif focus:_select(focus)

func _process(delta:float) -> void:
	if not is_instance_valid(room) or not is_instance_valid(room.iso):return
	var blocked:bool=room.visits_blocked or not room.is_processing() or input_blocked()
	equipment.update(room.iso)
	if blocked:_unlock()
	if room.first_person:_eye()
	room.status_3d.hide()
	focus={}
	info.hide()
	if not blocked:
		focus=_near(get_local_mouse_position())
		if room.first_person:
			var lens:Camera3D=room.iso.lens
			for key in room.iso.events.targets:
				var obj:Node3D=room.iso.events.props.get(key)
				if not is_instance_valid(obj):continue
				var ray:=obj.position-lens.position
				if ray.length()<2.4 and ray.dot(-lens.basis.z)>0. and ray.cross(lens.basis.z).length()<.26:
					focus={"id":room.iso.events.targets[key],"title":"Inspect","jobs":[]}
					break
		if room.first_person or focus:
			var hint:="Click to look   ·   V   Isometric"
			if not room.first_person or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
				hint=""
				if focus:hint=("E   " if room.first_person else "")+str(focus.title)+("   •" if focus.jobs.size() else "")
			info.text=hint
			info.visible=not hint.is_empty()
	var hygiene:Dictionary=data.get("hygiene",{})
	if not blocked and hygiene:
		var live=game.get("realtime")
		var now_ms:=Time.get_ticks_msec()+int(live.clock_offset) if is_instance_valid(live) else int(data.get("serverTime",0))
		var left:=float(hygiene.washingUntil)-now_ms
		if left>0:
			info.text="Washing hands   ·   %ds"%ceili(left*.001)
			info.show()
		elif hygiene.dirty and not info.visible:
			info.text="Wash hands"
			info.show()
	flash=maxf(0.,flash-delta)
	sweep+=delta
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(room) or data.is_empty():return
	if room.first_person and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		draw_circle(size*.5,5,INK)
		draw_circle(size*.5,3,GOLD if focus else WHITE)
	elif not room.first_person and not is_instance_valid(picker):
		for place in events:
			if place.jobs.is_empty() or place.key=="table":continue
			var point:Vector2=room.iso.project_to_floor(place.point+Vector3.UP*.25)
			if point.y<70 or point.y>size.y-100:continue
			draw_circle(point,9,INK)
			draw_circle(point,4.+sin(sweep*4.),GOLD)
	var health:Dictionary=data.get("vitals",{})
	if health.is_empty():return
	_orb(Vector2(91,size.y-80),"Physical Health",room.motion.energy,health.physicalCost,Color("f44750"),Color("762339"))
	_orb(Vector2(size.x-91,size.y-80),"Mental Health",health.mental,health.mentalCost,Color("32bfea"),Color("23529b"))

func _orb(p:Vector2,label:String,value:float,cost:float,light:Color,deep:Color) -> void:
	var radius:=42.
	draw_circle(p,52,Color("0c2130"))
	draw_arc(p,48,0,TAU,80,Color("deb673"),2.5,true)
	draw_circle(p,radius,Color("1b394c"))
	var fill:=radius-2.*radius*clampf(value*.01,0.,1.)
	for i in range(-42,43):
		var half:=sqrt(radius*radius-i*i)
		if i<fill:continue
		var shade:=deep.lerp(light,clampf(1.-(i-fill)*.012,0.,1.))
		draw_line(p+Vector2(-half,i),p+Vector2(half,i),shade,1.5)
	draw_arc(p,38,3.61,4.88,20,Color("ffffff89"),3.,true)
	draw_arc(p,39,.18,1.18,20,Color("ffffff45"),2.,true)
	draw_circle(p+Vector2(-22,-19),4.,Color("ffffffb9"))
	var f=UI.font(850)
	var n:=str(ceili(value))
	draw_string_outline(f,p+Vector2(-40,10),n,HORIZONTAL_ALIGNMENT_CENTER,80,26,5,INK)
	draw_string(f,p+Vector2(-40,10),n,HORIZONTAL_ALIGNMENT_CENTER,80,26,WHITE)
	draw_style_box(UI.box(INK,Color("4e7380"),13),Rect2(p+Vector2(-76,38),Vector2(152,29)))
	draw_string(UI.font(710),p+Vector2(-76,58),label,HORIZONTAL_ALIGNMENT_CENTER,152,15,WHITE)
	if flash>0 and cost>=1:
		draw_string_outline(f,p+Vector2(-45,-62),"−%d"%roundi(cost),HORIZONTAL_ALIGNMENT_CENTER,90,19,4,INK)
		draw_string(f,p+Vector2(-45,-62),"−%d"%roundi(cost),HORIZONTAL_ALIGNMENT_CENTER,90,19,GOLD)
