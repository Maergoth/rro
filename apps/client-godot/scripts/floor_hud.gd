extends Control
const Clearance=preload("res://scripts/shift_clearance.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
## The room is the work surface. Only a selected place shows its own orders.
const Walking=preload("res://scripts/local_walk.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Hitches:=preload("res://scripts/frame_hitches.gd")
const HostFloor=preload("res://scripts/host_floor.gd")
const StaffMenu=preload("res://scripts/staff_menu.gd")
const SectionColors=preload("res://scripts/section_colors.gd")
const ShiftLayout=preload("res://scripts/shift_layout.gd")
const PosOrders=preload("res://scripts/pos_orders.gd")
const GuestId=preload("res://scripts/guest_id.gd")
const HeldDevice=preload("res://scripts/held_order_device.gd")
const FaceHint=preload("res://scripts/face_hint.gd")
const GrillQueue=preload("res://scripts/grill_queue.gd")
const Tickets=preload("res://scripts/kitchen_tickets.gd")
const StockPicker=preload("res://scripts/stock_picker.gd")
const SideBatches=preload("res://scripts/side_batches.gd")
const BarTickets=preload("res://scripts/bar_tickets.gd")
const INK:=Color("102b39")
const SEA:=Color("087478")
const GOLD:=Color("ffd38a")
const WHITE:=Color("fff8e9")
var dragging_light:=false
var care_pending:=false
var light_position:=0.
var light_travel:=80.
const STATIONS:={"pool-table":"Billiards","dart-board":"Darts","pinball":"Pinball","range":"Grill","prep":"Prep counter","convection-oven":"Convection oven","bain-marie":"Bain-marie","host-stand":"Host stand","pass":"Pass","service-station":"Drinks","bar-well":"Bar well","dish-machine":"Dish pit","three-comp-sink":"Kitchen sink","pos-terminal":"POS terminal"}
const INSPECT_ONLY:={"dry-storage-rack":"dry storage","walkin-rack":"walk-in stock","mop-sink":"mop sink",
	"chemical-cabinet":"cleaning supplies","recycling":"recycling","glass-rack-system":"glass rack","linen-storage":"linens"}
var game
var room
const FloorEquipment=preload("res://scripts/floor_equipment.gd")
var equipment:FloorEquipment
var pickups:=preload("res://scripts/drink_pickup.gd").new()
var timers:=preload("res://scripts/egg_timer.gd").new()
var shift_toggle:Button
var shift_strip:Control
var looking:=false
const Greeting=preload("res://scripts/host_greeting.gd")
var greetings:Greeting
var buckets:=preload("res://scripts/bar_buckets.gd").new()
var app_active:=true
var info: Label
var layouts:=ShiftLayout.new()
var active_role:=""
var profile:Dictionary
var panel_bounds:Dictionary
const EXIT_HOLD:=.7
var exit_progress:=-1.
var face_name:=FaceHint.new()
var crew_caption:=preload("res://scripts/crew_caption.gd").new()
const TapService=preload("res://scripts/tap_service.gd")
const Dispenser=preload("res://scripts/dispenser_art.gd")
var picker: Panel
var menu_copy:StaffMenu
var handheld:HeldDevice
var line_tickets:Tickets
var actions:Array[Button]=[]
var sheet: Control
var data: Dictionary
var snapshot_ticks:=-1
var events: Array=[]
var focus: Dictionary={}
var rings:Array[MeshInstance3D]=[]
var ring_mesh:ImmediateMesh
var ring_paint:StandardMaterial3D
var hint_object:=""
var hint_left:=0.
var flash:=0.
var look_speed:=.0026
var meter_font:=UI.font(850)
var hover_font:=UI.font(710)
var hover_box:=UI.box(INK,Color("4e7380"),13)
var last_draw:=Vector4(-1.,-1.,-1.,-1.)

func setup(host,view,queue: Control) -> void:
	game=host
	room=view
	equipment=room.iso.equipment
	buckets.setup(host,room.iso)
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The legacy panel still holds task state used by the station games.
	queue.hide()
	add_child(face_name)
	add_child(crew_caption)
	greetings=Greeting.new()
	add_child(greetings)
	greetings.setup(host)
	if is_instance_valid(room.iso):room.iso.bar_art.training=BarTickets.skills(game.bootstrap.character)
	if game.realtime.has_signal("connected_to_world"):
		game.realtime.connected_to_world.connect(crew_caption.reset)
		game.realtime.connected_to_world.connect(_reconnect_bar)
	info=UI.text(self,Rect2(),"",17,WHITE,720,HORIZONTAL_ALIGNMENT_CENTER)
	info.mouse_filter=MOUSE_FILTER_IGNORE
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_stylebox_override("normal",UI.box(Color("102b39bd"),Color("71b7ac96"),18))
	resized.connect(_layout)
	add_to_group("ui_scale_views")
	layouts.read()
	refresh(room.snapshot)
	_enter_first_person()
	_layout.call_deferred()

func _reconnect_bar() -> void:
	buckets.reset()
	if greetings:greetings.reset()
	if is_instance_valid(room) and is_instance_valid(room.iso):room.iso.bar_art.reconnect()

func refresh_ui_scale() -> void:
	layouts.read()
	apply_layout()

func apply_layout() -> void:
	active_role=str(game.get("current_role_id"))
	profile=layouts.profiles[active_role] if active_role in layouts.profiles else ShiftLayout.profile()
	_layout()

func _layout() -> void:
	if not is_instance_valid(info) or profile.is_empty():return
	panel_bounds=ShiftLayout.geometry(profile,size)
	info.add_theme_font_size_override("font_size",panel_bounds.prompt.pt)
	info.size=panel_bounds.prompt.bounds.size
	info.position=panel_bounds.prompt.bounds.position
	crew_caption.configure(panel_bounds.crew,profile.crew.filter==1)
	queue_redraw()

func _sheet(file:String) -> void:
	if is_instance_valid(sheet):return
	var path:="res://scripts/"+file+".gd"
	if not ResourceLoader.exists(path):return
	_close_shift_menu()
	_unlock()
	_close_picker()
	sheet=load(path).new()
	game.add_child(sheet)
	sheet.setup(game)
	sheet.tree_exiting.connect(func():
		if is_instance_valid(room):room.set_process(true))
	room.set_process(false)

var staff_table:=""
var hand_wash:=preload("res://scripts/hand_wash.gd").new()
var seat_request:=false
var face_table:=false

func _staff_seat(table:="") -> void:
	if seat_request:return
	seat_request=true
	var shift:String=game.current_shift_id
	# Seating uses HTTP and can overtake the previous walk on the socket.
	# Let the server finish that walk before it locks the training seat.
	if table:
		game.send_movement(Vector2.ZERO)
		var deadline:=Time.get_ticks_msec()+4000
		while game.realtime.has_inputs():
			if Time.get_ticks_msec()>=deadline:
				seat_request=false
				game.show_status("Still waiting for your last move. Try sitting again.")
				return
			await get_tree().process_frame
			if not is_inside_tree() or game.current_shift_id!=shift:return
	var body:={"shiftId":shift}
	if table:body.sit=table
	else:body.leave=true
	game.api.post_json("/v1/character/practice",body,func(ok:bool,result:Dictionary,_code:int):
		seat_request=false
		if not is_inside_tree() or game.current_shift_id!=shift:return
		if not ok:game.show_status(result.get("error",{}).get("message","Couldn't change seats. Try again."))
		elif table:
			# The reply can arrive before the next trainingTables snapshot.
			staff_table=table
			face_table=true
			_close_picker()
			game.show_status("Seated at "+str(result.tableLabel))
		else:game.show_status("Table returned to service."))

func refresh(s:Dictionary) -> void:
	var sample:=Time.get_ticks_usec()
	if profile.is_empty() or active_role!=str(game.get("current_role_id")):apply_layout()
	crew_caption.sync(s,room.local_id)
	if s.get("vitals",{}).get("at",0)!=data.get("vitals",{}).get("at",0):flash=1.6
	if snapshot_ticks<0 or s.get("serverTime")!=data.get("serverTime"):
		snapshot_ticks=Time.get_ticks_msec()
	data=s
	buckets.sync(s.get("bar",{}),room.local_id)
	if greetings:greetings.sync(s,active_role)
	if s.has("hygiene") or hand_wash.until:
		if hand_wash.sync(s):game.show_status("Wash interrupted. Return to the sink to start again.")
	var occupied:={}
	for seat in s.get("trainingTables",[]):occupied[seat.tableObjectId]=seat.characterId
	var mine:String=str(occupied.find_key(room.local_id)) if room.local_id in occupied.values() else ""
	if mine!=staff_table:
		staff_table=mine
		face_table=not mine.is_empty()
		_close_picker()
	if s.get("vitals",{}).get("exhausted"):_close_picker()
	events=[]
	sample=Hitches.record(&"hud_release",sample)
	timers.refresh(game,room.iso,s)
	sample=Hitches.record(&"hud_equipment",sample)
	var pos:Dictionary=s.layout.get("pos",{})
	var tablets:bool=pos.get("tablets",false)
	var requests:bool=_guest_requests()
	var tables:={}
	for p in s.get("parties",[]):
		if p.get("tableObjectId"):tables[p.tableObjectId]=p
		for t in p.get("tables",[]):tables[t.tableObjectId]=p
	# Index once per tick. A joined party can occupy several tables, and a
	# written destination can name a table outside that party. Preserve the
	# server's order even when the server is carrying a free-pour tray.
	var seats:={}
	for id in tables:
		var party_id:String=tables[id].id
		if not seats.has(party_id):seats[party_id]=[]
		seats[party_id].append(id)
	var by_table:={}
	var by_station:={}
	var pos_jobs:={}
	var clean_job:Dictionary={}
	var available:={}
	var seen:={}
	var wipes:={}
	var deliveries:={}
	var can_jobs:={}
	var carried_tray:=""
	var ranges:={}
	for unit in s.get("kitchen",{}).get("appliances",[]):ranges[unit.id]=true
	for job in s.get("tasks",[]):
		if _can_discard(job):carried_tray=job.id
		if not _available(job):continue
		var station:=_station(job)
		available[job.id]=station
		if job.context.get("writtenTableId") and job.get("challengeKind")=="tray" and station=="table":
			var written:String=job.context.writtenTableId
			if not deliveries.has(written):deliveries[written]=[]
			deliveries[written].append(job)
		if job.context.get("canId"):
			seen[job.id]=true
			if job.context.get("bagCarried"):
				var pad=s.layout.get("dumpster")
				if pad and pad.get("target"):
					var bin:Dictionary=pad.target
					var center:=Vector3(bin.x*.5,.78,bin.y*.5)
					var extent:=Vector3(.91,.62,.36) if bin.dy else Vector3(.36,.62,.91)
					events.append({"key":"dumpster","title":"Take out trash","party":"","point":center,
						"stand":bin.stand,"bounds":AABB(center-extent,extent*2.),"jobs":[job]})
			elif not job.context.get("trashBag"):
				can_jobs[job.context.canId]=job
			elif job.context.get("worldPosition"):
				var origin:Dictionary=job.context.worldPosition
				events.append({"key":"trash","title":"Trash bag","party":"",
					"point":Vector3(origin.x*.5,origin.get("elevation",0.)+.29,origin.y*.5),"elevation":origin.get("elevation",0.),"reach":2.35,"jobs":[job]})
			continue
		var surface:String=job.context.get("surface","")
		if surface.begins_with("table:") or surface.begins_with("chairs:"):
			var furniture:=surface.substr(surface.find(":")+1)
			if not wipes.has(furniture):wipes[furniture]=[]
			wipes[furniture].append(job)
		if data.get("pourMenu") and job.get("challengeKind")=="pour" and job.context.get("deliverGlass") and not job.context.get("freePour") and not job.phaseIndex and not job.get("claimedByCharacterId"):
			seen[job.id]=true
			continue
		if job.context.get("cleanLoad"):
			if not job.context.get("cleanCarried"):seen[job.id]=true
			if not clean_job or job.context.get("cleanCarried"):clean_job=job
			if station=="dish-machine":continue
		if job.context.get("cleanup")=="spills" or station in ["restroom","table-cleaning"]:continue
		if station=="table":
			var loose:=_loose_drink(job)
			var targets:Array=tables.keys() if loose else seats.get(job.get("partyId"),[])
			var prebus=job.context.get("prebus",{}).get("party")
			if not loose and prebus and prebus!=job.get("partyId"):targets=targets+seats.get(prebus,[])
			var destination=job.context.get("writtenTableId")
			if destination and job.get("challengeKind")=="tray" and destination not in targets:targets=targets+[destination]
			for id in targets:
				if not by_table.has(id):by_table[id]=[]
				by_table[id].append(job)
		else:
			if station=="pos":
				if not tablets:pos_jobs[job.get("partyId")]="order" if job.context.get("deferredOrder") else "check"
				station="pos-terminal"
			if not by_station.has(station):by_station[station]=[]
			by_station[station].append(job)
	sample=Hitches.record(&"hud_index",sample)
	var active_pit:String=s.get("cleanup",{}).get("pit",{}).get("machineId","")
	var fixtures:Array=s.layout.objects
	for fixture in s.layout.objects:
		if fixture.definitionId=="bar-pair":
			if is_same(fixtures,s.layout.objects):fixtures=fixtures.duplicate()
			fixtures.append(fixture.merged({"id":fixture.id+"/2"},true))
	for obj in fixtures:
		var model_id:String=obj.id.trim_suffix("/2")
		if not room.iso.placed.has(model_id):continue
		var party:Dictionary=tables.get(obj.id,{})
		var key:String="table" if party or deliveries.has(obj.id) else obj.definitionId
		if key=="prep-table-refrigerated":key="prep"
		if key=="expo-pass-heated":key="pass"
		if key in ["office-desk","manager-console"]:key="computer"
		if key=="bar-well" and (not s.get("bar",{}).has("tickets") or not BarTickets.available(obj,s.layout)):continue
		if key in ["prep","pass","service-station"] and (obj.get("state")=="broken" or obj.get("wear",0)>=100):continue
		if not party and wipes.has(obj.id) and not deliveries.has(obj.id):key="table-cleaning"
		if ranges.has(obj.id):key="range"
		if not party and active_pit:
			if obj.id==active_pit:key="dish-machine"
			elif key=="dish-machine":continue
		var mapped:bool=s.layout.get("interactionPoints",{}).has(obj.id)
		var inspect:=INSPECT_ONLY.has(key)
		if inspect and (not mapped or not s.layout.interactionPoints[obj.id]):continue
		if mapped and not inspect and not party and not STATIONS.has(key) and key!="table-cleaning":
			var entry:Dictionary=room.iso.library.index[room.iso.placed[model_id].get_meta("model_key")]
			if entry.get("seats"):key="table"
		var table:bool=key in ["table","table-cleaning"]
		if not inspect and not STATIONS.has(key) and key!="computer" and not table:continue
		var point:Vector3=room.iso.placed[model_id].position
		var elevation:float=float(obj.get("level",0))*Walking.STOREY
		point.y=elevation+(.75 if table else .91)
		if obj.definitionId=="bar-pair":point+=room.iso.placed[model_id].basis.x*(.375 if obj.id!=model_id else -.375)
		var title:String=STATIONS.get(key,"Table")
		if obj.definitionId=="prep-table-refrigerated":title="Refrigerated prep table"
		if obj.definitionId=="expo-pass-heated":title="Heated pass"
		if key=="computer":title="Company computer"
		var def:Dictionary=room.furniture_definition(obj.definitionId) if (not obj.has("width") or not obj.has("height")) and room.has_method("furniture_definition") else {}
		var reach:=1.85+maxf(float(obj.get("width",def.get("width",1))),float(obj.get("height",def.get("height",1))))*.5
		var event:={"key":key,"title":title,"point":point,"elevation":elevation,"party":party.get("id",""),"jobs":[],"reach":reach,"objectId":obj.id}
		var terminal:=key=="pos-terminal"
		if terminal and (obj.id not in pos.get("terminalIds",[]) or not mapped):continue
		if terminal or table and tablets:
			event.requests=requests
			event.tablet=tablets
		var model:Node3D=room.iso.placed[model_id]
		if terminal:event.terminal=true
		if mapped or key in ParlorArt.SIZES:
			# Hit the worktop across its full rotated footprint, even from the wrong side.
			var shape:Dictionary=room.iso.library.index[model.get_meta("model_key")]
			var size_3d:=Vector3(shape.footprint[0]*.5,.81 if table else float(shape.max[2]),shape.footprint[1]*.5)
			var lift:=float(model.get_meta("base_height",0.))
			var corner:=Vector3(-size_3d.x*.5,-lift,-size_3d.z*.5)
			size_3d.y+=lift
			if obj.definitionId=="bar-pair":
				size_3d.x*=.5
				size_3d.y=.95
				if obj.id!=model_id:corner.x=0.
			event.bounds=model.transform*AABB(corner,size_3d)
			if key=="bar-well":
				event.order_bounds=BarTickets.targets(model)
				if s.get("softDrinks"):event.gun_bounds=model.transform*Dispenser.GUN_HIT
			if not obj.has("width"):event.reach=1.85+maxf(size_3d.x,size_3d.z)
		if key in ["service-station","bar-well"]:event.capacity=Dispenser.capacity(obj)
		if inspect:
			event.title="Check "+INSPECT_ONLY[key]
			event.broken=obj.get("state")=="broken" or obj.get("wear",0)>=100
			events.append(event)
			continue
		if table and not party:
			event.jobs=wipes.get(obj.id,[])+deliveries.get(obj.id,[])
			if event.jobs:
				if not mapped:event.reach=event.jobs[0].get("stop",{}).get("reach",2.5)
				if deliveries.has(obj.id):event.title=deliveries[obj.id][0].context.get("ticketLabel","Table")
			elif mapped and s.get("shift",{}).get("state")=="open" and obj.id not in occupied and not obj.definitionId.begins_with("bar-"):
				event.sit=true
				event.title="Sit down"
			else:event.preview=true
			events.append(event)
			continue
		if ranges.has(obj.id):event.applianceId=obj.id
		if party:event.canCheckIn=party.get("canCheckIn",false) and not party.get("checkedIn",false)
		if party and s.has("bar"):
			event.shortages=s.bar.orders.filter(func(ticket):return ticket.partyId==party.id and ticket.has("shortage"))
		if party and pos_jobs.has(party.id):event.pos_job=pos_jobs[party.id]
		var jobs:Array=by_table.get(obj.id,[]) if key=="table" else by_station.get(key,[])
		for t in jobs:
			if key=="bar-well" and t.context.get("barWell")!=obj.id:continue
			if key=="service-station" and t.context.get("dispenserId",obj.id)!=obj.id:continue
			if terminal and not tablets and obj.id not in t.stop.get("objectIds",[]):continue
			if key in ["prep","service-station","pass"] and t.get("stop") and t.stop.get("objectIds") and obj.id not in t.stop.objectIds:continue
			if t.context.get("escort"):
				if obj.id!=party.tableObjectId:continue
				event.title="Place menus" if t.context.escort.has("sittingAt") else "Seat guests"
				event.reach=t.get("stop",{}).get("reach",reach)
			event.jobs.append(t)
			seen[t.id]=true
		if key=="dish-machine" and clean_job:event.jobs.append(clean_job)
		events.append(event)
	# Some small venues share work surfaces. Keep otherwise orphaned
	# tickets at the nearest relevant station without revealing hidden calls.
	var restroom_jobs: Array=[]
	for t in s.get("tasks",[]):
		if seen.has(t.id) or not available.has(t.id):continue
		if t.context.has("checkCents") or t.context.get("cleanup")=="spills" or available[t.id] in ["table-cleaning","pos"]:continue
		if available[t.id]=="restroom":
			restroom_jobs.append(t)
			continue
		var nearest:Dictionary={}
		for place in events:
			if place.key in ParlorArt.SIZES or INSPECT_ONLY.has(place.key) or place.key in ["table","table-cleaning","pos-terminal","computer"]:continue
			if not nearest or place.key=="host-stand":nearest=place
			if t.ownerRoleId in ["cook","chef"] and place.key=="range":
				nearest=place
				break
		if nearest:nearest.jobs.append(t)
	# A can is a physical destination even when empty or being sorted by someone else.
	# The tied bag is a separate prop and never a drop-off point.
	for can in s.get("cleanup",{}).get("cans",[]):
		var sorting:Dictionary=can_jobs.get(can.id,{})
		if not sorting and not carried_tray:continue
		var base:=Vector3(can.x*.5,can.get("elevation",0.),can.y*.5)
		events.append({"key":"trash","title":"Trash can","party":"","elevation":base.y,"canId":can.id,"trayId":carried_tray,
			"point":base+Vector3.UP*.39,"reach":2.35,"bounds":AABB(base-Vector3(.22,0,.22),Vector3(.44,.61,.44)),
			"jobs":[sorting] if sorting else []})
	if s.layout.get("restroom"):
		var sinks:Array=s.layout.restroom.get("sinks",[s.layout.restroom.sink])
		for index in sinks.size():
			var point:Dictionary=sinks[index]
			events.append({"key":"restroom","title":"Restroom","basin":index,"point":Vector3(point.x,1.4,point.y)*.5,"jobs":restroom_jobs,"party":""})
	var available_at_dock:=false
	for tool in equipment.bays:
		var bay:Dictionary=equipment.bays[tool]
		if not bay.get("objectId"):
			available_at_dock=true
			continue
		var holding=equipment.held.find_key(room.local_id)
		if holding and holding!=tool or not holding and equipment.held.has(tool):continue
		events.append({"key":"tools","tool":tool,"title":("Return " if holding else "Take ")+equipment.TOOLS[tool],
			"point":Vector3(bay.x*.5,bay.get("elevation",0.)+.53,bay.y*.5),"elevation":bay.get("elevation",0.),"objectId":bay.objectId,"jobs":[],"party":""})
	if available_at_dock and s.layout.get("janitorDock"):
		events.append({"key":"tools","title":"Cleaning station","point":equipment.dock+Vector3.UP*.73,"jobs":[],"party":""})
	var light:Dictionary={}
	if s.layout.get("lightSwitch"):
		var wall:Dictionary=s.layout.lightSwitch
		var center:=Vector3(wall.x*.5,1.18,wall.y*.5)
		var extent:=Vector3(.13,.16,.13)
		light={"key":"light-switch","title":"Light switch","point":center,"bounds":AABB(center-extent,2.*extent),
			"front":Vector2(wall.dx,wall.dy),"level":int(s.shift.lightLevel),"jobs":[],"party":""}
		events.append(light)
	pickups.sync(self)
	sample=Hitches.record(&"hud_targets",sample)
	if is_instance_valid(menu_copy):
		# Keep their page through ordinary arrivals and floor plan changes.
		# The stand itself is refreshed from current events on return.
		if not _menu_stand():_close_picker()
	elif picker is GuestId:
		var guest_party:String=picker.party
		if not events.any(func(o):return o.get("party")==guest_party and _in_reach(o)):_close_picker()
		elif not picker.pending:picker.refresh_seats(_unchecked(guest_party))
	elif picker is TapService:
		if not events.any(func(o):return o.get("objectId")==picker.unit and _in_reach(o)):_close_picker()
		else:picker.sync()
	elif picker is SideBatches:
		if not _side_reach(picker.appliance):_close_picker()
		else:picker.refresh(data,picker.mode=="prep" and _preparing_side())
	elif picker is StockPicker:
		if not _inside_cooler() or data.get("stockCarry"):_close_picker()
		elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):picker.refresh(data.drawers)
	elif is_instance_valid(picker) and picker.has_meta("shortage"):
		var glass:Dictionary=picker.get_meta("shortage")
		if not events.any(func(event):return glass in event.get("shortages",[]) and _in_reach(event)):_close_picker()
	elif is_instance_valid(picker) and picker.has_meta("recook"):
		if not _pass_in_reach(picker.get_meta("recook").passId):_close_picker()
	elif is_instance_valid(picker) and picker.has_meta("ids"):
		var ids:Array=picker.get_meta("ids")
		if picker.has_meta("pit_counts"):picker.get_meta("pit_counts").text=_pit_counts()
		if picker.has_meta("party"):
			# A teammate can check in or finish the drink order while this menu is open.
			var current:Dictionary={}
			for place in events:
				if place.party==picker.get_meta("party") and place.point==picker.get_meta("point"):
					current=place
					break
			if not current or not _in_reach(current):
				_close_picker()
			elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and (current.get("shortages",[])!=picker.get_meta("shortages",[]) or current.canCheckIn!=picker.get_meta("checkin") or ids!=current.jobs.map(func(t):return t.id) or picker.get_meta("pos")!=_pos_state(current)):
				_select(current,true)
		elif picker.has_meta("can_id"):
			var can:Dictionary=_can_in_reach(picker.get_meta("can_id"))
			if not can or can.trayId!=picker.get_meta("tray_id"):_close_picker()
			elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and ids!=can.jobs.map(func(t):return t.id):
				_select(can,true)
		elif picker.has_meta("tablet_map"):
			if not tablets:_close_picker()
			elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and (_plan_changed(s) or picker.get_meta("pos")!=_pos_state(_tablet())):
				_select(_tablet(),true)
		elif picker.has_meta("counter"):
			# Refresh arrivals in place, even when the last party is seated.
			# Never swap a button under a held click.
			var found:=false
			for place in events:
				if place.get("objectId")!=picker.get_meta("counter"):continue
				found=true
				if not _in_reach(place):
					_close_picker()
					break
				var changed:bool=ids!=place.jobs.map(func(t):return t.id) or picker.get_meta("pos")!=_pos_state(place)
				if picker.has_meta("drink_counts"):
					changed=changed or picker.get_meta("drink_counts")!=_drink_counts(place.jobs)
				if place.key=="host-stand" or place.get("terminal"):
					changed=changed or _plan_changed(s)
				if place.key=="host-stand":
					changed=changed or picker.get_meta("clog",false)!=_reported_clog() or picker.get_meta("host_staff",false)!=_host_employee()
					changed=changed or picker.has_meta("menu_button")!=_server_on_duty()
				if place.key=="pass":changed=changed or picker.get_meta("sides",[])!=data.get("kitchen",{}).get("sideOrders",[])
				if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
					if changed:_select(place,true)
					elif place.key in ["prep","pass"]:_refresh_kitchen(place)
				break
			if not found:_close_picker()
		elif picker.has_meta("grill"):
			var prior:Dictionary=picker.get_meta("grill")
			var current:=_grill_signature()
			if prior!=current and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				for place in events:
					if place.key=="range":
						_select(place,true)
						break
		elif not ids.is_empty() and not s.get("tasks",[]).any(func(t):return ids.has(t.id) and _available(t)):
			_close_picker()
			game.show_status("This ticket was picked up or completed.")
	queue_redraw()
	Hitches.record(&"hud_picker",sample)

func _available(t:Dictionary) -> bool:
	if t.context.get("panActive"):return GrillQueue.can_take(data.get("kitchen",{}),t.id,room.local_id)
	return not t.get("claimedByCharacterId") or t.claimedByCharacterId==room.local_id

func _guest_requests() -> bool:
	return data.get("parties",[]).any(func(p):return p.get("checkInRequest"))

func _pos_state(place:Dictionary) -> Array:
	var can_card:bool=place.get("key")=="table" and place.get("party") and not _unchecked(place.party).is_empty()
	return [place.get("terminal"),place.get("tablet"),place.get("requests"),place.get("pos_job"),can_card]

func _plan_changed(snapshot:Dictionary) -> bool:
	if picker.has_meta("checks") and picker.get_meta("checks")!=[snapshot.has("posChecks"),snapshot.get("posChecks",[])]:return true
	if picker.has_meta("round"):
		var choice:Dictionary=picker.get_meta("round")
		if choice.get("data",[])!=PosOrders.round_data(snapshot,choice.get("party","")):return true
	if picker.has_meta("tablet_map") and picker.get_meta("ids")!=_tablet().jobs.map(func(t):return t.id):return true
	if picker.get_meta("rotation",{})!=snapshot.get("hostStand",{}):return true
	if picker.has_meta("wipes") and picker.get_meta("wipes")!=HostFloor.wipes(snapshot):return true
	if picker.has_node("HostFloor"):picker.get_node("HostFloor").update_layout(room,snapshot.layout)
	return false

func _tablet() -> Dictionary:
	var tickets:Array=data.get("tasks",[]).filter(func(t):return _available(t) and _station(t)=="pos")
	return {"key":"service-tablet","title":"Handheld POS","jobs":tickets,"tablet":true,"requests":_guest_requests()}

func open_tablet() -> void:
	if data.get("layout",{}).get("pos",{}).get("tablets"):_select(_tablet())

func open_requests(place:Dictionary={}) -> void:
	if not _guest_requests():return
	var pos:Dictionary=data.layout.get("pos",{})
	var id:String=""
	if not pos.get("tablets"):
		id=place.get("objectId","")
		if id not in pos.get("terminalIds",[]) or not _in_reach(place):return
	_close_picker()
	_close_shift_menu()
	preload("res://scripts/guest_requests.gd").open(game,id)

func _station(t:Dictionary) -> String:
	var ctx:Dictionary=t.context
	if not ctx.get("practice"):
		if ctx.has("checkCents"):
			return "pos" if t.get("stop") and t.stop.get("objectIds") else "table"
		if ctx.get("deferredOrder") and (data.layout.get("pos",{}).get("tablets") or (t.get("stop") and t.stop.get("objectIds"))):return "pos"
	if ctx.get("escort"):return "table"
	if ctx.get("canId"):return "dumpster" if ctx.get("bagCarried") else "trash"
	if ctx.get("cleanCarried"):
		return "pass" if data.layout.objects.any(func(o):return o.definitionId in ["pass","expo-pass-heated"]) else "service-station"
	var surface:String=ctx.get("surface","")
	if surface.begins_with("table:") or surface.begins_with("chairs:"):return "table-cleaning"
	if data.get("layout",{}).get("restroom") and (surface in ["restroom","restroom-supplies"] or (ctx.get("cleanup")=="maintenance" and not ctx.get("damageReport"))):return "restroom"
	if surface:
		return {"floor":"host-stand","drinks":"service-station","host":"host-stand","grill":"range","pass":"pass","sink":"dish-machine","prep":"prep"}.get(surface,"dish-machine")
	match t.get("challengeKind"):
		"sear":return "range"
		"prep":return "prep"
		"inspect":return "pass"
		"tray":
			if _drink_pickup(t):return "bar-well" if ctx.get("barWell") else "service-station"
			return "table" if ctx.get("drinkOnly") or t.phaseIndex>0 else "pass"
		"pour":return "service-station"
		"scrub","trash","spill","maintenance","rack":return "dish-machine"
		"seat","staff","dispatch":return "host-stand"
	return "table"

func _drink_pickup(t:Dictionary) -> bool:
	return data.layout.get("walkToWork",false) and t.context.get("drinkOnly",false) and not t.context.get("drinkCarried",false)

func _food_drop(t:Dictionary) -> bool:
	return t.get("challengeKind")=="tray" and t.phaseIndex>0 and not t.context.get("drinkOnly")

func _loose_drink(job:Dictionary) -> bool:
	var c:Dictionary=job.context
	if not c.get("freePour") or not c.get("drinkCarried"):return false
	if job.get("partyId") and not c.get("looseBar"):return false
	return not c.get("partialDelivery") and not c.get("firstHandoffAt") and not c.get("handedOut",[]).any(func(seat):return bool(seat))

# Let the server compare the actual recipes and ready orders for this table.
# Never offer a partially served tray, mixed course or another worker's food.
func _meal_offer(party:String) -> String:
	if not party or not data.layout.get("walkToWork"):return ""
	for t in data.get("tasks",[]):
		if t.get("claimedByCharacterId")!=room.local_id or not t.get("partyId") or t.partyId==party:continue
		if t.get("activityId")!="server-delivery-seat-match" or not _food_drop(t) or t.phaseIndex!=1:continue
		var c:Dictionary=t.context
		if c.get("includeDrink") or c.get("practice") or c.get("guestChallenge") or c.get("rivalry") or t.get("rivalry"):continue
		if c.get("partialDelivery") or c.get("firstHandoffAt") or c.get("handedOut"):continue
		return t.id
	return ""

func _can_discard(t:Dictionary) -> bool:
	if t.get("activityId")!="server-delivery-seat-match" or t.get("claimedByCharacterId")!=room.local_id:return false
	if t.context.get("practice") or t.context.get("guestChallenge"):return false
	if not (t.phaseIndex>0 or t.context.get("drinkCarried")):return false
	var given:Array=t.context.get("handedOut",[])
	return given.is_empty() or 0 in given

func _can_in_reach(id:String) -> Dictionary:
	for place in events:
		if place.get("canId")==id and _in_reach(place):return place
	return {}

func _pit_counts() -> String:
	var counts:Dictionary=data.get("cleanup",{})
	var pit:Dictionary=counts.get("pit",{})
	var pans:="   ·   Pans %d"%int(counts.pans) if counts.get("pans",0) else ""
	if pit:
		var line:="Dirty %d/%d   ·   Clean %d/%d"%[pit.dirty,pit.dirtyCapacity,pit.clean,pit.cleanCapacity]
		if pit.waiting:line+="   ·   Queued %d"%int(pit.waiting)
		return line+pans
	return "Dirty dishes   %d   ·   Waste   %d"%[counts.get("dishes",0),counts.get("trash",0)]+pans

func _reported_clog() -> bool:
	return data.get("tasks",[]).any(func(t):return t.context.get("cleanup")=="maintenance" and t.context.get("reporter") and not t.context.get("damageReport"))

func _computer(id:String) -> void:
	_close_picker()
	_close_shift_menu()
	_unlock()
	preload("res://scripts/company_computer.gd").open(game,id)

func _check_action(party:String,action:String,percent:int,total:int,place:Dictionary) -> void:
	if place.has("point") and not _in_reach(place):return
	var payload:={"partyId":party,"action":action,"totalCents":total,"percent":percent}
	if place.has("objectId"):payload.objectId=place.objectId
	game.realtime.send_command("table.receipt",game.current_shift_id,payload)

# Only total the latest stock / cleanup snapshot when someone checks the fixture.
func _fixture_status(place:Dictionary) -> String:
	if place.broken:return str(INSPECT_ONLY[place.key]).capitalize()+" · Needs repair"
	var cleanup:Dictionary=data.get("cleanup",{})
	match place.key:
		"dry-storage-rack":
			if not data.has("pantry"):return "Dry storage adds capacity and keeps ingredients organized."
			var whole:=0
			for item in data.get("pantry",[]):whole+=int(item.whole)
			return "Dry storage adds capacity · Pantry stock · %d whole ingredients"%whole
		"walkin-rack":
			if not data.get("drawers"):return "Walk-in shelving adds storage and helps rotate stock."
			var reserve:={"protein":0,"produce":0}
			for drawer in data.get("drawers",[]):
				for item in drawer.items:reserve[drawer.kind]+=int(item.reserve)
			return "Walk-in reserve · %d cuts · %d produce portions"%[reserve.protein,reserve.produce]
		"mop-sink":
			var mop:="Mop in use" if equipment.held.has("mop") else "Mop available" if equipment.bays.has("mop") else "No mop"
			return "Mop sink · %s · Spills to clean · %d"%[mop,cleanup.get("spills",0)]
		"chemical-cabinet":
			var report:="Cleaning supplies · Sanitation %d/100"%data.restaurant.sanitation
			if data.get("sanitation"):report+=" · Stations to clean · %d"%data.sanitation.stations.size()
			return report
		"recycling":
			var used:=0
			var capacity:=0
			for can in cleanup.get("cans",[]):
				used+=int(can.count)
				capacity+=int(can.capacity)
			return "Recycling helps sanitation · Kitchen waste bins · %d/%d used"%[used,capacity] if capacity else "Recycling helps sanitation."
		"glass-rack-system":
			var pit=cleanup.get("pit")
			if not pit:return "The glass rack helps keep glassware clean."
			return "Glass rack helps sanitation · Dish pit · %d dirty · %d clean"%[pit.get("dirty",0),pit.get("clean",0)]
		"linen-storage":
			var tables:={}
			for job in data.get("tasks",[]):
				var surface:String=job.context.get("surface","")
				if surface.begins_with("table:") or surface.begins_with("chairs:"):tables[surface.get_slice(":",1)]=true
			return "Linens help turn tables · Tables needing cleanup · %d"%tables.size()
	return ""

const ParlorArt=preload("res://scripts/parlor_art.gd")
func _unchecked(party:String) -> Array:
	var available:=[]
	if not data.get("posChecks",[]).any(func(b):return b.partyId==party and b.get("canOrderBar",false)):return []
	var round_data:=PosOrders.round_data(data,party)
	if not round_data or not round_data[0].any(func(item):return item.alcoholic and item.get("available",true)):return []
	for p in data.parties:
		if p.id!=party:continue
		for n in range(1,int(p.size)+1):
			if not round_data[1].any(func(row):return int(row.seat)==n):available.append(n)
	return available

func _ask_id(place:Dictionary) -> void:
	if not _in_reach(place):return
	var seats:=_unchecked(place.party)
	if not seats:return
	_close_picker()
	picker=GuestId.new()
	add_child(picker)
	picker.returned.connect(_close_picker)
	picker.seats(game,place.party,seats)

func _select(place:Dictionary,refreshing:=false) -> void:
	if place.get("preview"):return
	if place.has("point") and not _in_reach(place):return
	if place.get("upkeep"):
		if refreshing:return
		_close_picker()
		if place.get("complete"):
			game.show_status(place.title)
			return
		game.send_movement(Vector2.ZERO)
		game.realtime.send_command("floor.restroom",game.current_shift_id,{"surface":place.upkeep})
		return
	if place.key=="restroom" and not place.jobs and not refreshing:
		_wash_hands()
		return
	if place.key=="tray-stack":
		if refreshing:return
		_close_picker()
		if place.operation=="blocked":
			game.show_status(place.title)
			return
		game.send_movement(Vector2.ZERO)
		game.realtime.send_command("floor.tray",game.current_shift_id,{"objectId":place.objectId,"size":place.size,"operation":place.operation})
		return
	if place.get("sit"):
		if not refreshing:_staff_seat(place.objectId)
		return
	if INSPECT_ONLY.has(place.key):
		game.show_status(_fixture_status(place))
		return
	if place.key in ParlorArt.SIZES:
		game.play_parlor(place.objectId,place.key)
		return
	if place.key=="computer":
		_computer(place.objectId)
		return
	if place.has("pickup"):
		pickups.take(self,place,Input.is_key_pressed(KEY_SHIFT))
		return
	if place.key=="bar-well":
		var point:Vector3=place.point
		if _at_object(place.objectId,Vector2(point.x,point.z)*2.,place.reach):
			_close_picker()
			if data.get("bar",{}).get("ice",{}).get(place.objectId,{}).get("crackedAt"):
				game.show_status("Glass in Ice · Aim at the skull to see which bucket to bring.")
				return
			if place.get("soda_gun") and _dispense(place,true):return
			game.open_bar(place.objectId)
			return
		game.show_status("Aim at a glass or a ticket to pick it up." if place.get("glasses") else "No glasses ready for pickup.")
		return
	if place.key=="service-station" and data.get("softDrinks") and not refreshing and not _tray_spaces_used() and place.jobs.all(func(job):return _drink_pickup(job)):
		if _dispense(place,false):return
	if place.key=="service-station" and place.get("glasses") and not refreshing and (_tray_spaces_used() or not data.get("pourMenu")) and place.jobs.all(func(job):return _drink_pickup(job)):
		game.show_status("Aim at a glass or a ticket to pick it up.")
		return
	if place.get("tool"):
		_equipment(place.tool,"return" if equipment.held.get(place.tool)==room.local_id else "take")
		return
	if place.key=="light-switch":
		# E and F remain a one-handed alternative to dragging the physical knob.
		_set_light((int(data.shift.lightLevel)+1)%3)
		return
	if place.key=="walk-in" or _drawer_target(place):
		_stock(place)
		return
	if place.key=="convection-oven":
		_close_shift_menu()
		_side_picker(place.objectId,"bake")
		return
	if _grill_in_use(place):return
	# Preserve the action itself when a new ticket appears above it.
	var prior:=picker.get_viewport().gui_get_focus_owner() if refreshing else get_viewport().gui_get_focus_owner()
	var restore:String=prior.get_meta("action_id","") if refreshing and prior in actions else ""
	var selected:String=picker.get_node("HostFloor").selected if refreshing and picker.has_node("HostFloor") else ""
	var round_state:Dictionary=picker.get_meta("round",{}) if refreshing else {}
	_close_shift_menu()
	_close_picker()
	_unlock()
	if place.get("applianceId") and not refreshing and game.has_method("open_grill"):
		game.open_grill(place.applianceId)
		return
	var jobs:Array=place.jobs
	if place.key=="table" and not refreshing:
		var loose:=""
		for job in jobs:
			if job.get("challengeKind")!="tray" or job.get("claimedByCharacterId")!=room.local_id:continue
			if _food_drop(job) and (job.get("partyId")==place.party or job.context.get("writtenTableId")==place.objectId):
				_start(job.id,place.objectId)
				return
			if not job.context.get("drinkOnly"):continue
			# Resume a partial round here before matching another pour on the same tray.
			if job.get("partyId") and job.partyId==place.party and (job.phaseIndex>0 or job.context.get("drinkCarried")):
				_start(job.id,place.objectId)
				return
			if not loose and _loose_drink(job):loose=job.id
		var offer:=loose if loose else _meal_offer(place.party)
		if offer:
			game.realtime.send_command("table.serve",game.current_shift_id,{"taskId":offer,"objectId":place.objectId})
			return
	for job in jobs:
		if job.context.get("escort"):
			game.begin_activity(job)
			return
	var spot:String=place.party if place.key=="table" else "kitchen" if place.key=="range" else ""
	var tubs:Array=data.get("busTubs",[]).filter(func(t):return t.workerId==room.local_id)
	var drop:bool=place.key=="dish-machine" and not tubs.is_empty()
	var sink:bool=place.key in ["dish-machine","three-comp-sink","restroom"]
	var pit:bool=place.key=="dish-machine" or place.get("pit",false)
	var clog:bool=place.key=="host-stand" and _reported_clog()
	var can_read:bool=place.key=="host-stand" and _server_on_duty()
	var extras:=int(sink)+int(drop)+int(place.key in ["prep","bain-marie"])+int(jobs.any(func(t):return t.has("rackSteps")))
	if place.get("trayId"):extras+=1
	var cold:bool=place.key=="prep" and data.get("kitchen",{}).get("sideOrders",[]).any(func(s):return not s.hot)
	if cold:extras+=1
	if place.get("canCheckIn"):extras+=1
	var can_card:bool=place.key=="table" and not spot.is_empty() and not _unchecked(spot).is_empty()
	if can_card:extras+=1
	extras+=place.get("shortages",[]).size()
	extras+=int(place.get("requests",false))+int(place.has("pos_job"))
	extras+=int(pit)+int(clog)+int(can_read)
	var amount:=3 if place.key=="tools" else jobs.size()+extras
	var bar:bool=place.key=="service-station" and not data.get("pourMenu",[]).is_empty()
	var rail:bool=place.key in ["service-station","bar-well"]
	var aboard:=_tray_spaces_used() if rail else 0
	if rail:amount-=jobs.filter(_drink_pickup).size()
	if bar:
		extras+=1
		amount+=data.pourMenu.size() if not aboard else 1
	if place.get("details"):amount+=1
	var grill:bool=place.key=="range"
	if grill:amount+=1+data.get("kitchen",{}).get("burners",[]).size()
	var work=game.get("current_task_panel")
	if is_instance_valid(work):
		for t in jobs:
			amount+=work.available_perks(t).size()
			if _can_call(t):amount+=1
	if place.key=="pass":amount+=1
	var height:=float(76+clampi(amount,1,5)*52+(52 if spot else 0))
	var terminal:bool=place.get("terminal",false) or place.key=="service-tablet"
	var portable:bool=place.key=="service-tablet" and room.first_person and is_instance_valid(room.iso)
	var stand:Dictionary=data.get("hostStand",{}) if place.key=="host-stand" or terminal else {}
	var show_plan:bool=not stand.get("floorTables",[]).is_empty()
	var large_plan:bool=stand.get("floorTables",[]).size()>16
	var stacked:bool=show_plan and not portable and size.x<850.
	var plan_width:=minf(size.x-414.,1000. if large_plan else 704.) if show_plan and not stacked else 0.
	var panel_width:=minf(644.,size.x-24.) if stacked else 378.+plan_width
	var row_y:=57.
	if show_plan:
		height=minf(size.y-84.,690. if stacked else 788. if large_plan else 596.)
		if portable:
			plan_width=650. if large_plan else 538.
			panel_width=378.+plan_width
			height=710. if large_plan else 640.
		if stacked:row_y+=minf(height*.57,(panel_width-32.)*.67+44.)
	elif stand:
		height=minf(maxf(224.,size.y-92.),height+93)
	picker=Panel.new()
	picker.add_theme_stylebox_override("panel",UI.box(Color("102b39fa"),Color("7dc9bf"),24,2))
	var where:=size*.5
	where.x=clampf(where.x-190,12,size.x-390)
	where.y=clampf(where.y-45,56,size.y-height-15)
	if show_plan:where=Vector2((size.x-panel_width)*.5,maxf(60.,(size.y-height)*.5))
	if bar:
		height=minf(size.y-96.,76.+amount*52.)
		where=Vector2(18.,maxf(64.,(size.y-height)*.5))
		picker.add_theme_stylebox_override("panel",UI.box(Color("102b39d9"),Color.TRANSPARENT,18))
	if portable:
		handheld=HeldDevice.new()
		handheld.raised=true
		add_child(handheld)
		picker.size=Vector2(panel_width,height)
		handheld.mount(room,picker,false)
	else:
		UI.place(self,picker,Rect2(where,Vector2(panel_width,height)))
		picker.set_meta("natural_y",where.y)
	picker.set_meta("ids",jobs.map(func(t):return t.id))
	if place.get("canId"):
		picker.set_meta("can_id",place.canId)
		picker.set_meta("tray_id",place.trayId)
	if place.key in ["prep","pass"]:
		picker.set_meta("counter",place.objectId)
		_refresh_kitchen(place)
	if place.key=="pass":
		picker.set_meta("sides",data.get("kitchen",{}).get("sideOrders",[]))
	picker.set_meta("pos",_pos_state(place))
	if rail or place.key in ["host-stand","dish-machine"] or place.get("terminal"):picker.set_meta("counter",place.objectId)
	if rail:picker.set_meta("drink_counts",_drink_counts(jobs))
	if place.key=="table" and place.party and place.has("point"):
		picker.set_meta("party",spot)
		picker.set_meta("point",place.point)
		picker.set_meta("checkin",place.get("canCheckIn",false))
		picker.set_meta("shortages",place.get("shortages",[]))
	if grill:picker.set_meta("grill",_grill_signature())
	if stand:
		picker.set_meta("rotation",stand)
		picker.set_meta("wipes",HostFloor.wipes(data))
	if place.key=="host-stand":picker.set_meta("host_staff",_host_employee())
	if terminal:
		picker.set_meta("checks",[data.has("posChecks"),data.get("posChecks",[])])
	if place.key=="service-tablet":picker.set_meta("tablet_map",true)
	var heading:=UI.text(picker,Rect2(20,8,290,46),"Pour drinks" if bar else place.title,23,GOLD,820)
	var font:=heading.get_theme_font("font")
	var width:=font.get_string_size(place.title,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
	if width>290.:heading.add_theme_font_size_override("font_size",maxi(15,floori(23.*290./width)))
	UI.skin(UI.button(picker,Rect2(panel_width-59.,10,44,42),"×",_close_picker,25),INK,INK,SEA,19)
	var plan:HostFloor
	if show_plan:
		plan=HostFloor.new()
		var plan_size:=Vector2(panel_width-36.,row_y-67.) if stacked else Vector2(plan_width-24.,height-74.)
		UI.place(picker,plan,Rect2(Vector2(18,57),plan_size))
		plan.single_selection=not terminal
		plan.setup(room,data,true)
		var edge:=panel_width-67. if stacked else plan_width-8.
		UI.text(picker,Rect2(edge-260,8,260,46),"%d of %d tables empty"%[plan.available,plan.tables.size()],18,WHITE,660,HORIZONTAL_ALIGNMENT_RIGHT)
		if not stacked:
			UI.text(picker,Rect2(plan_width+14,8,280,46),"Table orders" if terminal else "Table list",22,GOLD,800)
			UI.block(picker,Rect2(plan_width+2,20,1,height-40),Color("3c5a6b"))
	var scroll:=ScrollContainer.new()
	scroll.follow_focus=true
	var row_x:=(panel_width-350.)*.5 if stacked else plan_width+14.
	var bounds:=Rect2(row_x,row_y,350,height-row_y-8.)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",6)
	scroll.add_child(rows)
	var header:=rows
	if show_plan and not stacked and bounds.size.y>=420.:
		# Keep the section key and the selected table's action in sight
		# while scrolling through a long list of tables or checks.
		var column:=VBoxContainer.new()
		UI.place(picker,column,bounds)
		header=VBoxContainer.new()
		header.add_theme_constant_override("separation",6)
		column.add_child(header)
		scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
	else:UI.place(picker,scroll,bounds)
	if show_plan:_section_key(header,stand,not terminal)
	if can_read:
		_choice(header,"Read guest menu",_read_menu,false)
		actions.back().name="ReadMenu"
		picker.set_meta("menu_button",actions.back())
	if terminal and show_plan:
		var orders:=PosOrders.new()
		rows.add_child(orders)
		picker.set_meta("orders",orders)
		picker.set_meta("round",round_state)
		orders.bind_rounds(game,place,round_state)
		orders.start_task.connect(_start)
		orders.check_action.connect(_check_action.bind(place))
		orders.setup(plan,data,selected,jobs)
		plan.table_selected.connect(func(_ids):scroll.scroll_vertical=0)
	if grill:_grill_status(rows)
	if aboard:_host_line(rows,"%d / %d tray spaces  ·  1 plate uses 2"%[aboard,_tray_capacity()],GOLD)
	elif bar and data.get("softDrinks"):
		_choice(rows,"Use dispenser",_dispense.bind(place,false),true)
	elif bar:
		for drink in data.pourMenu:_choice(rows,drink.label,_pour.bind(drink.id),true)
	if place.get("details"):_host_line(rows,place.details,WHITE)
	if pit:
		_host_line(rows,_pit_counts(),WHITE)
		picker.set_meta("pit_counts",rows.get_child(-1))
	if clog:
		picker.set_meta("clog",true)
		_host_line(rows,"Guest reported a clogged drain",GOLD)
	if place.key=="tools":
		var mine=equipment.held.find_key(room.local_id)
		for tool in equipment.TOOLS:
			if not equipment.bays.has(tool) or equipment.bays[tool].get("objectId"):continue
			var label:String=equipment.TOOLS[tool]
			if mine==tool:_choice(rows,"Return "+label,_equipment.bind(tool,"return"),true)
			elif not equipment.held.has(tool) and not mine:_choice(rows,"Take "+label,_equipment.bind(tool,"take"),true)
			else:
				var note:=Label.new()
				note.text=label+("   ·   In use" if equipment.held.has(tool) else "")
				rows.add_child(note)
		_focus_action(restore)
		return
	if place.get("trayId"):_choice(rows,"Discard tray contents",_discard.bind(place.canId,place.trayId),true)
	if drop:_choice(rows,"Unload dirty dishes",_unload,true)
	if sink:_choice(rows,"Wash hands",_wash_hands,data.get("hygiene",{}).get("dirty",false))
	if place.key=="prep":_choice(rows,"Prep ingredients",_prep,false)
	if place.key=="pass":_choice(rows,"Recook",_request_recook.bind(place.objectId),false)
	for order in place.get("shortages",[]):
		_choice(rows,"Seat %d   ·   %s unavailable"%[order.seat,order.label],_shortage.bind(order),true)
	if place.key=="bain-marie":_choice(rows,"Store sides",_side_picker.bind(place.objectId),false)
	if cold:_choice(rows,"Cold sides",_side_picker.bind(place.objectId,"prep"),false)
	if spot:
		var check:="Check table" if place.key=="table" else "Check "+str(place.title)
		if data.parties.any(func(p):return p.id==spot and p.get("drinksServed",false)):
			check="Check on guests & refills"
		_choice(rows,check,_check.bind(spot),false)
	if place.get("canCheckIn"):_choice(rows,"Manager check-in",_check_in.bind(place),false)
	if can_card:_choice(rows,"Ask for ID",_ask_id.bind(place),false)
	if place.get("requests"):_choice(rows,"Guest requests",open_requests.bind(place),true)
	if place.has("pos_job"):
		var action:="Enter the order" if place.pos_job=="order" else "Print the check"
		_host_line(rows,action+" at a POS terminal.",GOLD)
	for t in jobs:
		if t.context.has("checkCents") and _station(t)=="pos":
			if not (terminal and show_plan):_host_line(rows,"Print the check at a POS terminal, then return to the guests.",GOLD)
			continue
		if show_plan and terminal and t.context.get("deferredOrder"):continue
		var label:=str(t.context.get("event",t.label))
		var activity:String=t.get("activityId","")
		if pit and t.context.get("cleanCarried"):
			_host_line(rows,"Return clean dishes to storage",GOLD)
			continue
		if t.context.get("cleanLoad"):label="Store clean dishes" if t.context.get("cleanCarried") else "Pick up clean dishes"
		if t.context.get("drinkOnly"):
			if _drink_pickup(t) and rail:continue
			label="Serve drinks" if not _drink_pickup(t) else _drink_label(t)
			if t.context.get("freePour") and not _drink_pickup(t):label+="  ·  "+str(t.context.drinkLabel)
		elif t.context.get("freePour"):label="Pour "+str(t.context.drinkLabel)
		elif t.challengeKind=="tray":label="Deliver food" if t.phaseIndex else "Load tray"
		elif t.challengeKind=="sear":label="Check pan" if t.context.get("panActive") else "Start cooking"
		elif t.context.get("deferredOrder"):label="Enter order"
		elif t.context.has("checkCents"):label="Present check   ·   $%.2f"%(int(t.context.checkCents)/100.)
		elif activity=="server-contextual-greeting":label="Take Drink Order" if t.phaseIndex>0 else "Greet"
		elif activity=="server-seat-order":label="Take Order"
		for p in data.parties:
			if t.get("partyId")==p.id and place.key!="table":
				var destination:=str(t.context.get("ticketLabel",p.tableLabel))
				label="Seat party of %d"%int(p.size) if t.context.get("seating") else destination+"   ·   "+label
		if t.phaseIndex>0 and t.challengeKind!="tray" and not t.context.get("deferredOrder") and activity not in ["server-contextual-greeting","server-seat-order"]:
			label="Resume "+label.to_lower()
		if grill and t.challengeKind=="sear" and is_instance_valid(work):
			label+="   ·   "+work.order_label(t.context)
		if t.get("activityId")=="chef-plate-inspection" and t.context.get("sideOrders"):
			var missing:=SideBatches.missing(t.context.sideOrders,data.get("kitchen",{}).get("sideOrders",[]))
			if missing:
				_host_line(rows,label,WHITE)
				for side in missing:_host_line(rows,side,GOLD)
				continue
		if place.key!="table" or not (_food_drop(t) or t.context.get("drinkCarried")):
			_choice(rows,label,_start.bind(t.id,place.get("objectId","")),true)
		if t.get("rackSteps"):_choice(rows,"Wash a rack",_rack.bind(t),false)
		# Retain active abilities and manager cover at their actual station.
		if is_instance_valid(work):
			for perk in work.available_perks(t):
				_choice(rows,"%s  ×%d"%[perk.label,work.uses[perk.id]],_ability.bind(t.id,perk.id),false)
			if _can_call(t):
				var called:bool=work.called_ticket==t.id
				_choice(rows,"Cancel help request" if called else "Call for help",_help.bind(t.id,called),false)
	if stand and not terminal:
		if plan:_host_book(rows,header,plan,selected)
		else:_host_line(rows,"No tables",WHITE)
	elif not show_plan and not jobs and not spot and not extras and not place.get("details"):
		UI.text(picker,Rect2(20,60,340,38),"No tables" if place.key=="host-stand" else "Nothing waiting",17,WHITE,560)
	_focus_action(restore)

func _refresh_kitchen(place:Dictionary) -> void:
	var kitchen:Dictionary=data.get("kitchen",{})
	var tickets:Array=kitchen.get("tickets",[])
	var allowed:={}
	for task in place.jobs:
		if not _available(task):continue
		var sides:Array=task.context.get("sideOrders",[])
		if task.get("activityId")=="chef-plate-inspection" and sides and SideBatches.missing(sides,kitchen.get("sideOrders",[])):continue
		allowed[task.id]=str(task.label)
	if place.key=="pass":tickets=Tickets.for_pass(tickets,allowed)
	if tickets.is_empty() or size.x<670:
		if is_instance_valid(line_tickets):
			picker.position.x=picker.get_meta("solo_x")
			line_tickets.hide()
			line_tickets.queue_free()
			line_tickets=null
		return
	var cols:=clampi(floori((size.x-picker.size.x-54.)/270.),1,3)
	if not is_instance_valid(line_tickets):
		line_tickets=Tickets.new()
		var width:=minf(size.x-picker.size.x-52.,cols*305.)
		var left:=(size.x-picker.size.x-14.-width)*.5
		picker.set_meta("solo_x",picker.position.x)
		picker.position.x=left+width+14.
		var h:=minf(746.,size.y-106.)
		UI.place(picker,line_tickets,Rect2(left-picker.position.x,(size.y-h)*.5+18.-picker.position.y,width,h))
		line_tickets.picked.connect(_start.bind(place.objectId))
	line_tickets.update_queue(tickets,allowed,"",int(data.serverTime),cols)

func _focus_action(restore:String) -> void:
	if actions.is_empty():return
	var selected:=actions.front() as Button
	for button in actions:
		if button.disabled:continue
		if selected.disabled:selected=button
		if button.get_meta("action_id")==restore:
			selected=button
			break
	selected.grab_focus()

func _menu_key(event:InputEventKey,buttons:Array) -> bool:
	if not event.pressed:return false
	var confirm:=Bindings.code(event)==KEY_E
	if not confirm and event.keycode not in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:return false
	get_viewport().set_input_as_handled()
	if confirm and event.echo:return true
	var choices:=buttons.filter(func(b):return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled)
	if choices.is_empty():
		if confirm and is_instance_valid(picker):_close_picker()
		return true
	var index:=choices.find(choices[0].get_viewport().gui_get_focus_owner())
	if confirm:
		# A released focus or an invalidated action must not trigger a
		# different option unless there's only one possible choice.
		if index>=0 or choices.size()==1:choices[maxi(0,index)].pressed.emit()
		else:choices[0].grab_focus()
	else:
		var step:=-1 if event.keycode in [KEY_UP,KEY_LEFT] else 1
		var next:=posmod(index+step,choices.size()) if index>=0 else 0
		choices[next].grab_focus()
	return true

func _can_call(task:Dictionary) -> bool:
	return game.current_role_id=="manager" and not task.get("claimedByCharacterId") and data.shift.state=="open"

func _grill_signature() -> Dictionary:
	var jobs:=[]
	for t in data.get("tasks",[]):
		if _station(t)=="range":jobs.append([t.id,t.get("claimedByCharacterId"),t.get("phaseIndex")])
	return {"jobs":jobs,"kitchen":data.get("kitchen",{})}

func _grill_status(rows:VBoxContainer) -> void:
	var line:Dictionary=data.get("kitchen",{})
	var capacity:=int(line.get("capacity",0))
	var available:=int(line.get("available",0))
	_host_line(rows,"%d of %d burners free"%[available,capacity] if capacity else "No working burners",WHITE if available else GOLD)
	for slot in line.get("burners",[]):
		var who:String="You" if slot.workerId==room.local_id else slot.workerName
		_host_line(rows,"Burner %d   ·   %s"%[slot.slot,who],Color("8de2d2"))

func _ability(id:String,perk:String) -> void:
	_close_picker()
	game.current_task_panel.perk_requested.emit(id,perk)

func _help(id:String,called:bool) -> void:
	_close_picker()
	game.current_task_panel.cover_requested.emit(id,called)

func _host_line(rows:VBoxContainer,value:String,color:Color,font_size:=16) -> void:
	var line:=Label.new()
	line.custom_minimum_size=Vector2(330,27)
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.text=value
	line.add_theme_font_override("font",UI.font(680))
	line.add_theme_font_size_override("font_size",font_size)
	line.add_theme_color_override("font_color",color)
	rows.add_child(line)

func _section_key(rows:VBoxContainer,stand:Dictionary,show_mine:bool) -> void:
	var servers:Array=stand.get("rotation",[]).duplicate()
	if not servers:
		_host_line(rows,"No servers on duty",GOLD,17)
		return
	# Keep swatches in the same order as the office, independent of seating turns.
	servers.sort_custom(func(a,b):return a.get("sectionIndex",-1)<b.get("sectionIndex",-1))
	var key:=GridContainer.new()
	key.name="SectionKey"
	key.columns=2
	key.add_theme_constant_override("h_separation",8)
	key.add_theme_constant_override("v_separation",5)
	rows.add_child(key)
	for server in servers:
		var swatch:=Panel.new()
		swatch.custom_minimum_size=Vector2(161,31)
		swatch.add_theme_stylebox_override("panel",UI.box(SectionColors.section_color(server.get("sectionIndex",-1)),Color.TRANSPARENT,9))
		key.add_child(swatch)
		var who:String="You" if server.id==room.local_id else server.name
		UI.text(swatch,Rect2(6,0,149,31),who,16,INK,790,HORIZONTAL_ALIGNMENT_CENTER)
		swatch.tooltip_text=server.name
	if not show_mine:return
	var mine:=PackedStringArray()
	for t in stand.floorTables:
		if t.get("serverId")==room.local_id:mine.append(t.label)
	if mine:_host_line(rows,"Your tables   "+", ".join(mine),Color("8de2d2"),16)

func _host_employee() -> bool:
	return data.get("presences",[]).any(func(p):return p.characterId==room.local_id and p.get("kind")=="employee")

func _server_on_duty() -> bool:
	return data.get("shift",{}).get("state")=="open" and data.get("presences",[]).any(
		func(p):return p.characterId==room.local_id and p.get("kind")=="employee" and p.get("roleId")=="server")

func _menu_stand() -> Dictionary:
	if not is_instance_valid(picker) or not picker.has_meta("menu_button") or not _server_on_duty():return {}
	if is_instance_valid(menu_copy) and data.shift.id!=menu_copy.visit.shiftId:return {}
	for place in events:
		if place.key=="host-stand" and place.objectId==picker.get_meta("counter") and _in_reach(place):return place
	return {}

func _hands_busy() -> bool:
	var actor:Dictionary=room.iso.actors.get(room.local_id,{})
	return actor.has("tub") or actor.has("serving") or equipment.held.find_key(room.local_id)!=null

func _read_menu() -> void:
	if _dialog_open() or _reviewing() or not _menu_stand() or is_instance_valid(menu_copy):return
	if _hands_busy():
		game.show_status("Free your hands before picking up a menu.")
		return
	var button:Button=picker.get_meta("menu_button")
	if button.disabled:return
	button.disabled=true
	button.text="Getting menu…"
	game.api.get_json("/v1/restaurants/%s/menu/guest"%data.shift.restaurantId,_menu_ready.bind(picker.get_instance_id()))

func _menu_ready(ok:bool,copy:Dictionary,_code:int,source:int) -> void:
	if not is_instance_valid(picker) or picker.get_instance_id()!=source:return
	var button:Button=picker.get_meta("menu_button")
	button.text="Read guest menu"
	button.disabled=false
	if not ok or _dialog_open() or _reviewing() or _hands_busy() or not _menu_stand():return
	if copy.get("shiftId")!=data.shift.id or not copy.get("menu"):
		game.show_status("The guest menu isn't available right now.")
		return
	picker.hide()
	menu_copy=StaffMenu.new()
	room.add_child(menu_copy)
	menu_copy.returned.connect(_return_menu)
	menu_copy.setup(room,data.restaurant.name,copy)

func _return_menu() -> void:
	var place:=_menu_stand()
	if not place:
		_close_picker()
		return
	_select(place,true)
	if is_instance_valid(picker) and picker.has_meta("menu_button"):picker.get_meta("menu_button").grab_focus()

func _host_book(rows:VBoxContainer,header:VBoxContainer,plan:HostFloor,selected:String) -> void:
	var toggle:Button
	if picker.get_meta("host_staff",false):
		_choice(header,"Select a table to block or unblock",_block_table.bind(plan),true)
		toggle=actions.back()
		toggle.name="HostBlock"
		toggle.set_meta("action_id","host.block")
		toggle.disabled=true
		toggle.add_theme_color_override("font_disabled_color",Color("cee8ed"))
		toggle.tooltip_text="NPC hosts skip blocked tables. Players can still seat guests there."
	var table_rows:={}
	for id in plan.tables:
		var t:Dictionary=plan.tables[id]
		var b:=UI.button(rows,Rect2(),"",plan.select.bind(id))
		b.custom_minimum_size=Vector2(330,34)
		UI.skin(b,Color("1c3c4d"),Color.TRANSPARENT,Color("275367"),8)
		UI.block(b,Rect2(7,6,6,22),SectionColors.section_color(t.sectionIndex))
		UI.text(b,Rect2(21,0,55,34),t.label,16,WHITE,790)
		var who:String="You" if t.serverId==room.local_id else t.serverName if t.serverName else "Unassigned"
		UI.text(b,Rect2(77,0,133,34),who,15,WHITE,650)
		UI.text(b,Rect2(211,0,109,34),HostFloor.status_text(t),15,WHITE,760,HORIZONTAL_ALIGNMENT_RIGHT)
		b.tooltip_text="%s   ·   %d seats   ·   %s   ·   %s"%[t.label,t.seats,who,HostFloor.status_text(t)]
		b.set_meta("action_id","table/"+id)
		actions.append(b)
		table_rows[id]=b
	plan.table_selected.connect(func(_ids:Array):
		if not plan.selected:return
		var chosen:Dictionary=plan.tables[plan.selected]
		for id in table_rows:
			table_rows[id].add_theme_stylebox_override("normal",UI.box(Color("275367") if id==plan.selected else Color("1c3c4d"),Color.TRANSPARENT,8))
		if rows!=header:rows.get_parent().call_deferred("ensure_control_visible",table_rows[plan.selected])
		if toggle:
			toggle.disabled=false
			toggle.text=("Unblock " if chosen.blocked else "Block ")+chosen.label+"   ·   "+str(chosen.seats)+" seats"
			toggle.grab_focus())
	if selected:plan.select(selected)

func _block_table(plan:HostFloor) -> void:
	if not is_instance_valid(picker) or plan.get_parent()!=picker or not plan.selected:return
	if not _host_employee() or not station_in_reach("host-stand"):return
	var id:=plan.selected
	var blocked:bool=plan.tables[id].blocked
	# Don't invert a teammate's newer change underneath a held mouse click.
	for t in data.get("hostStand",{}).get("floorTables",[]):
		if t.tableObjectId==id and t.get("blocked",false)==blocked:
			game.realtime.send_command("host.block",game.current_shift_id,{"tableObjectId":id,"blocked":not blocked})
			return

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
	b.add_theme_stylebox_override("focus",UI.box(Color("ffd38a18"),GOLD,15,3))
	b.add_theme_color_override("font_focus_color",WHITE)
	var args:=cb.get_bound_arguments()
	var token:String=str(args[0].get("id",args[0].get("party",""))) if args and args[0] is Dictionary else str(args)
	b.set_meta("action_id",str(cb.get_method())+"/"+token)
	actions.append(b)

func _equipment(tool:String,operation:String) -> void:
	_close_picker()
	game.realtime.send_command("floor.tool",game.current_shift_id,{"tool":tool,"operation":operation})

func _wash_hands() -> void:
	_close_picker()
	game.realtime.send_command("hygiene.wash",game.current_shift_id,{})

func fountain_in_reach() -> String:
	for place in events:
		if place.key=="service-station" and _in_reach(place):return place.objectId
	return ""

func open_drinks() -> bool:
	if data.get("vitals",{}).get("exhausted") or not data.get("pourMenu"):return false
	for place in events:
		if place.key=="service-station" and _in_reach(place):
			game.show_status("Drink ready. Aim at the glass or pour another.")
			return true
	return false

func _tray_worker() -> Dictionary:
	for p in data.get("presences",[]):
		if p.characterId==room.local_id:return p
	return {}

func _tray_capacity() -> int:
	var worker:=_tray_worker()
	if worker.get("trayAt"):return 0
	return {"large":8,"small":4}.get(worker.get("traySize",""),1)

func _require_tray(spaces:int,single_plate:=false) -> bool:
	if not data.get("layout",{}).get("walkToWork"):return true
	var capacity:=_tray_capacity()
	if spaces<=capacity or (capacity==1 and single_plate and spaces==2):return true
	if not capacity:game.show_status("Pick up your tray where you set it down.")
	elif capacity==8 or spaces>8:game.show_status("Large tray  ·  8 drinks or 4 plates. Serve some before adding more.")
	elif capacity==4 or spaces>4:game.show_status("Small tray  ·  4 drinks or 2 plates. Take a large tray at the kitchen pass.")
	else:game.show_status("One item by hand. Take a small tray at the drinks station or a large tray at the kitchen pass.")
	return false

func _meal_fits(t:Dictionary) -> bool:
	if t.get("challengeKind")!="tray" or t.context.get("practice") or t.context.get("guestChallenge"):return true
	if t.get("phaseIndex",0)>0 or t.context.get("drinkCarried"):return _require_tray(1)
	var used:=_tray_spaces_used()
	if t.context.get("drinkOnly"):return _require_tray(used+int(t.context.get("drinkTray",1)))
	var plates:=int(t.context.get("quantity",1))
	return _require_tray(used+2*plates+int(bool(t.context.get("includeDrink",false))),plates==1)

func _tray_event(place:Dictionary,hit:Dictionary) -> Dictionary:
	var worker:=_tray_worker()
	var picked_size:String=hit.size
	var operation:="take"
	var title:="Take large tray  ·  8 drinks or 4 plates" if picked_size=="large" else "Take small tray  ·  4 drinks or 2 plates"
	if worker.get("trayAt"):
		operation="lift" if worker.trayAt==place.objectId and hit.owner==room.local_id else "blocked"
		title="Pick up your "+picked_size+" tray" if operation=="lift" else "Pick up the tray you set down first."
	elif worker.get("traySize") and (not hit.owner or not _tray_spaces_used()):
		operation="return"
		picked_size=worker.traySize
		title=("Put down your " if _tray_spaces_used() else "Return empty ")+picked_size+" tray"
	elif hit.owner:
		operation="blocked"
		title="Another server's tray"
	return {"key":"tray-stack","elevation":place.get("elevation",0.),"title":title,"size":picked_size,"operation":operation,"point":place.point,
		"objectId":place.objectId,"reach":place.reach,"jobs":[],"party":""}

func _tray_spaces_used() -> int:
	var used:=0
	for task in data.get("tasks",[]):
		if task.get("claimedByCharacterId")!=room.local_id:continue
		var ctx:Dictionary=task.context
		var glasses:=bool(ctx.get("drinkOnly",false))
		if glasses and not ctx.get("drinkCarried"):continue
		if not glasses and not _food_drop(task):continue
		var plates:=0 if glasses else int(ctx.get("quantity",1))
		var drinks:=int(ctx.get("drinkTray",1)) if glasses else int(bool(ctx.get("includeDrink",false)))
		var given:Array=ctx.get("handedOut",[])
		for i in plates+drinks:
			if i>=given.size() or not given[i]:used+=2 if i<plates else 1
	return used

func _drink_counts(jobs:Array) -> Array:
	return [_tray_spaces_used(),jobs.map(func(t):return t.context.get("drinkTray",0))]

func _drink_label(task:Dictionary) -> String:
	var ctx:Dictionary=task.context
	var label:="%d × %s"%[int(ctx.get("drinkTray",1)),str(ctx.get("drinkLabel","Drinks"))]
	if task.get("partyId"):
		for party in data.get("parties",[]):
			if party.id==task.partyId:return label+"  ·  "+str(party.tableLabel)
	return label

func _drink_batch(jobs:Array,capacity:=8,first:="") -> Dictionary:
	# Keep the selected order and fit whole rounds around it.
	var groups:={0:[]}
	if first:
		var chosen:=jobs.filter(func(t):return t.id==first and t.get("state")=="open" and not t.phaseIndex)
		if not chosen:return {}
		var used:=int(chosen[0].context.get("drinkTray",0))
		if used<=0 or used>=capacity:return {}
		groups={used:[first]}
	var best:=0
	for task in jobs:
		var ctx:Dictionary=task.context
		if task.id==first or task.get("challengeKind")!="tray" or task.phaseIndex!=0 or task.get("state")!="open" or not _drink_pickup(task):continue
		if ctx.get("guestChallenge") or ctx.get("practice"):continue
		if ctx.get("freePour"):
			if (not ctx.get("dispenserId") and ctx.get("pouredBy")!=room.local_id) or task.get("partyId"):continue
		elif not task.get("partyId"):continue
		var n:=int(ctx.get("drinkTray",0))
		if n<1 or n>=capacity:continue
		for count in range(capacity-n,-1,-1):
			if not groups.has(count) or groups.get(count+n,[]).size()>groups[count].size():continue
			groups[count+n]=groups[count]+[task.id]
			if count>0:best=maxi(best,count+n)
	return {"ids":groups[best],"count":best} if best else {}

func _dispense(place:Dictionary,gun:bool) -> bool:
	_close_picker()
	_close_shift_menu()
	_unlock()
	var taps:=TapService.new()
	picker=taps
	add_child(taps)
	if taps.start(self,place,gun):return true
	_close_picker()
	return false

func _pour(id:String) -> void:
	_close_picker()
	if station_in_reach("service-station"):
		game.realtime.send_command("floor.pour",game.current_shift_id,{"drink":id})

func _unload() -> void:
	_close_picker()
	game.realtime.send_command("floor.unload",game.current_shift_id,{})

func _discard(can_id:String,task_id:String) -> void:
	_close_picker()
	var can:=_can_in_reach(can_id)
	if can and can.trayId==task_id and not data.get("vitals",{}).get("exhausted"):
		game.realtime.send_command("floor.discard",game.current_shift_id,{"taskId":task_id,"canId":can_id})

func _prep() -> void:
	_close_picker()
	game.open_portions()

func _side_reach(id:String) -> bool:
	if data.get("vitals",{}).get("exhausted"):return false
	if not id:return station_in_reach("prep")
	return events.any(func(place):return place.get("objectId")==id and _in_reach(place))

func _preparing_side() -> bool:
	return data.get("kitchen",{}).get("sidePans",[]).any(func(p):return not p.hot and p.state=="cooking" and (p.workerId==room.local_id or p.applianceId==picker.appliance))

func _shortage(order:Dictionary) -> void:
	_close_picker()
	var box_size:=Vector2(minf(454.,size.x-30.),minf(465.,size.y-42.))
	picker=Panel.new()
	picker.name="DrinkShortage"
	picker.set_meta("shortage",order)
	picker.add_theme_stylebox_override("panel",UI.box(INK,GOLD,22,2))
	UI.place(self,picker,Rect2((size-box_size)*.5,box_size))
	var stack:=VBoxContainer.new()
	UI.place(picker,stack,Rect2(Vector2(18,14),box_size-Vector2(36,28)))
	var title:=Label.new()
	title.text="Seat %d   ·   %s"%[order.seat,order.label]
	title.add_theme_color_override("font_color",GOLD)
	title.add_theme_font_size_override("font_size",21)
	stack.add_child(title)
	var note:=Label.new()
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.text="Out of %s. Offer a nonalcoholic drink at the same price. Waiting or switching keeps the original order time."%order.shortage
	stack.add_child(note)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	stack.add_child(scroll)
	var rows:=VBoxContainer.new()
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for item in data.bar.menu:
		if not item.alcoholic and item.available and item.id!=order.original:
			_choice(rows,"Offer "+str(item.label),_resolve_shortage.bind(order,"substitute",item.id),false)
	if not order.waiting:_choice(stack,"Wait for stock",_resolve_shortage.bind(order,"wait"),false)
	_choice(stack,"Cancel and remove from bill",_resolve_shortage.bind(order,"refund"),false)
	_choice(stack,"Back",_picker_back,false)
	_focus_action("")

func _resolve_shortage(order:Dictionary,action:String,drink:="") -> void:
	_close_picker()
	game.realtime.send_command("bar.resolve",game.current_shift_id,{"partyId":order.partyId,
		"ticketId":order.id,"original":order.original,"action":action,"drinkId":drink})

func _pass_in_reach(id:String) -> Dictionary:
	for place in events:
		if place.key=="pass" and place.objectId==id and _in_reach(place):return place
	return {}

func _request_recook(id:String) -> void:
	if not _pass_in_reach(id):return
	picker.set_meta("recook_request",game.realtime.send_command("kitchen.recook",game.current_shift_id,{"objectId":id}))

func recook_choices(id:String,result:Dictionary) -> void:
	if not is_instance_valid(picker) or picker.get_meta("recook_request","")!=id or not _pass_in_reach(result.passId):return
	if not result.recookChoices:
		game.show_status("No plated meals to remake. Dropped trays already go back to the kitchen.")
		return
	_choose_plate(result)

func _choose_plate(result:Dictionary,party:="",dish:Dictionary={}) -> void:
	_close_picker()
	var panel_size:=Vector2(minf(464.,size.x-20.),minf(474.,size.y-42.))
	picker=Panel.new()
	picker.name="Recook"
	picker.set_meta("recook",result)
	picker.set_meta("selected_table",party)
	picker.set_meta("selected_plate",dish)
	picker.add_theme_stylebox_override("panel",UI.box(INK,GOLD,22,2))
	UI.place(self,picker,Rect2((size-panel_size)*.5,panel_size))
	var stack:=VBoxContainer.new()
	UI.place(picker,stack,Rect2(Vector2(18,14),panel_size-Vector2(36,28)))
	var title:=Label.new()
	title.text="Recook   ·   "+("Choose a table" if not party else "Choose a plate" if not dish else "Reason for return")
	title.add_theme_font_override("font",UI.font(780))
	title.add_theme_font_size_override("font_size",22)
	title.add_theme_color_override("font_color",GOLD)
	stack.add_child(title)
	var note:=Label.new()
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.text="Replaces a served dish at no extra charge. Spilled trays already return to the kitchen." if not dish else "%s  ·  Seat %d  ·  %s\nThe kitchen will remake this plate at no charge."%[dish.table,dish.seat,dish.label]
	stack.add_child(note)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	stack.add_child(scroll)
	var rows:=VBoxContainer.new()
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(rows)
	if dish:
		_choice(rows,"Spilled",_send_recook.bind(result.passId,dish,"spill"),false)
		_choice(rows,"Poor quality",_send_recook.bind(result.passId,dish,"quality"),false)
	else:
		var tables:={}
		for row in result.recookChoices:
			if not party:
				if tables.has(row.partyId):continue
				tables[row.partyId]=true
				_choice(rows,str(row.table),_choose_plate.bind(result,row.partyId),false)
			elif row.partyId==party:
				var detail:="Seat %d   ·   %s"%[row.seat,row.label]+("   ·   "+str(row.side) if row.side else "")
				_choice(rows,detail,_choose_plate.bind(result,party,row),false)
				actions.back().tooltip_text=detail
	_choice(stack,"Back",_picker_back,false)
	_focus_action("")

func _send_recook(id:String,dish:Dictionary,reason:String) -> void:
	_close_picker()
	if not _pass_in_reach(id):return
	game.realtime.send_command("kitchen.recook",game.current_shift_id,{"objectId":id,"partyId":dish.partyId,
		"deliveryId":dish.deliveryId,"seat":dish.seat,"plate":dish.plate,"reason":reason})

func _side_picker(appliance_id:="",mode:="store") -> void:
	_close_picker()
	if not _side_reach(appliance_id):return
	_unlock()
	var panel:=SideBatches.new()
	panel.worker=room.local_id
	picker=panel
	var bounds:=Vector2(380.,minf(720.,size.y-100.))
	UI.place(self,panel,Rect2((size-bounds)*.5,bounds))
	panel.dismissed.connect(_close_picker)
	panel.requested.connect(func(payload):
		if payload.action=="relief" or _side_reach(appliance_id):
			game.realtime.send_command("kitchen.side",game.current_shift_id,payload))
	panel.setup(mode if appliance_id else "prep",appliance_id)
	panel.refresh(data,panel.mode=="prep" and _preparing_side())

func _inside_cooler() -> bool:
	var area=data.layout.get("walkIn")
	if not area or not data.get("drawers") or not _same_floor(area):return false
	return Rect2(area.x,area.y,area.width,area.height).has_point(room.motion.position)

func _drawer_target(place:Dictionary) -> bool:
	var carry=data.get("stockCarry")
	return carry!=null and not carry.is_empty() and place.get("key")==("range" if carry.kind=="protein" else "prep")

func _stock(place:Dictionary) -> void:
	if place.key=="walk-in" and not _inside_cooler():return
	if data.get("stockCarry"):
		game.realtime.send_command("floor.stock",game.current_shift_id,{"action":"return" if place.key=="walk-in" else "drop"})
		return
	if place.key!="walk-in":return
	_unlock()
	_close_picker()
	var panel:=StockPicker.new()
	picker=panel
	add_child(panel)
	panel.dismissed.connect(_close_picker)
	panel.picked.connect(_pickup_stock)
	panel.setup(data.drawers,size)

func _pickup_stock(kind:String,item:String,count:int) -> void:
	_close_picker()
	if _inside_cooler() and not data.get("stockCarry") and not data.get("vitals",{}).get("exhausted"):
		game.realtime.send_command("floor.stock",game.current_shift_id,{"action":"pick","kind":kind,"item":item,"count":count})

func _set_light(level:int) -> void:
	if data.get("vitals",{}).get("exhausted") or not station_in_reach("light-switch"):return
	if data.shift.lightLevel!=level:game.realtime.send_command("lighting.set",game.current_shift_id,{"level":level})

func _start_dimmer() -> void:
	if not _in_reach(focus) or data.get("vitals",{}).get("exhausted"):return
	dragging_light=true
	light_position=float(data.shift.lightLevel)
	var lens:Camera3D=room.iso.lens
	var center:Vector3=focus.point
	var pixels:=lens.unproject_position(center+Vector3.UP*.053).distance_to(lens.unproject_position(center-Vector3.UP*.053))
	light_travel=maxf(48.,pixels*size.y/maxf(1.,lens.get_viewport().get_visible_rect().size.y))

func _end_dimmer(commit:bool) -> void:
	if not dragging_light:return
	dragging_light=false
	var valid:bool=commit and not input_blocked() and station_in_reach("light-switch") and not data.get("vitals",{}).get("exhausted")
	var target:=roundi(light_position) if valid else int(data.shift.lightLevel)
	room.iso.light_level=target
	room.iso.preview_dimmer(target)
	if valid:_set_light(target)

# Map positions are half-metre cells. Match floor-work.near on the server,
# including walls stored on either side of an edge and opaque windows.
func _same_floor(place:Dictionary) -> bool:
	var height=room.motion.get("elevation")
	return absf(float(height if height!=null else 0.)-float(place.get("elevation",0.)))<.01

func _reachable(target:Vector2,reach:float) -> bool:
	var origin:Vector2=room.motion.position
	if origin.distance_to(target)>reach:return false
	var floor_plan:Dictionary=data.layout
	if not _same_floor({}):
		var level:=roundi(room.motion.elevation/Walking.STOREY)
		var upper:Array=floor_plan.get("site",{}).get("upper",[])
		if level<1 or level>upper.size() or absf(level*Walking.STOREY-room.motion.elevation)>.01:return false
		floor_plan=upper[level-1]
	return FaceHint.clear_line(origin,target,floor_plan.get("walls",[]))

func _at_object(id:String,center:Vector2,reach:float) -> bool:
	var points=data.layout.get("interactionPoints",{}).get(id)
	# No entry means a loose item or older snapshot. An empty entry means
	# all working sides are blocked and the center must never unlock it.
	if points==null:return _reachable(center,reach)
	for p in points:
		if _same_floor(p) and _reachable(Vector2(p.x,p.y),data.layout.interactionRadius) and _reachable(center,reach):return true
	return false

func _in_reach(place:Dictionary) -> bool:
	if not _same_floor(place):return false
	if place.get("key")=="walk-in":return _inside_cooler()
	if place.get("key")=="dumpster":
		var pos:Vector2=room.motion.position
		var stand:Array=place.stand
		return pos.x>=stand[0] and pos.y>=stand[1] and pos.x<=stand[2] and pos.y<=stand[3]
	var p:Vector3=place.point
	if place.key=="bar-well" and _at_object(place.objectId+":pickup",Vector2(p.x,p.z)*2.,place.reach):return true
	if place.key=="light-switch":
		var center:=Vector2(p.x,p.z)*2.
		var offset:Vector2=room.motion.position-center
		return offset.dot(place.front)>0. and _reachable(center,3.)
	return _at_object(place.get("objectId",""),Vector2(p.x,p.z)*2.,float(place.get("reach",2.55 if place.key=="tools" else 2.5)))

func _at_stop(stop:Dictionary) -> bool:
	# A party can span joined tables. Surface cleaning still names a single object.
	var ids:Array=stop.get("tableIds",stop.get("objectIds",[]))
	if ids:
		for place in events:
			if place.get("objectId") in ids and _in_reach(place):return true
	return _same_floor(stop) and _at_object(stop.get("objectId",""),Vector2(stop.x,stop.y),float(stop.reach))

func station_in_reach(key:String) -> bool:
	return events.any(func(place):return place.key==key and _in_reach(place))

func stove_in_reach(id:String="") -> String:
	for place in events:
		if place.get("applianceId") and (not id or place.applianceId==id) and _in_reach(place) and not _grill_in_use(place):
			return place.applianceId
	return ""

func _grill_in_use(place:Dictionary) -> bool:
	return place.has("applianceId") and GrillQueue.in_use(data.get("kitchen",{}),place.applianceId,room.local_id)

func _rack(task:Dictionary) -> void:
	_close_picker()
	game.current_task_panel.start_rack(task)

func can_start(t:Dictionary) -> bool:
	if data.get("vitals",{}).get("exhausted"):return false
	if not _meal_fits(t):return false
	if t.context.has("checkCents") and data.layout.get("walkToWork") and not t.context.get("practice"):
		if _station(t)=="pos":
			game.show_status("Print the check at a POS terminal first.")
			return false
		if not t.get("stop") or not _at_stop(t.stop):
			game.show_status("Take the check to the guests.")
			return false
	if t.context.get("panActive"):
		if not _available(t) or (t.get("stop") and not _at_stop(t.stop)):return false
	elif t.get("challengeKind")=="sear" and t.get("applianceId"):
		if stove_in_reach(t.applianceId).is_empty():return false
	elif t.get("challengeKind")=="sear" and data.get("kitchen",{}).get("appliances"):
		if stove_in_reach().is_empty():return false
	elif _station(t)=="pos" and data.layout.get("pos",{}).get("tablets"):
		pass
	elif t.get("challengeKind")!="sear" or stove_in_reach().is_empty():
		if t.get("stop") and not _at_stop(t.stop):return false
	var wet:bool=t.context.get("cleanup")=="spills"
	var held=equipment.held.find_key(room.local_id)
	if held and not (wet if held=="mop" else t.context.get("surface")=="floor"):
		game.show_status("Return the "+str(equipment.TOOLS[held]).to_lower()+" to the cleaning station.")
		return false
	if wet and held!="mop":
		game.show_status("Get the mop bucket from the cleaning station.")
		return false
	return true

func _check_in(table:Dictionary) -> void:
	_close_picker()
	for place in events:
		if place.party==table.party and place.point==table.point and place.get("canCheckIn") and _in_reach(place):
			game.realtime.send_command("table.checkin",game.current_shift_id,{"partyId":table.party})
			return

func _check(id:String) -> void:
	_close_picker()
	if not room.can_visit() or not room.visits.badges.has(id):
		game.show_status("Checks are available during service.")
		return
	room.request_visit(id)
	game.show_status("Checking grill…" if id=="kitchen" else "Checking table…")

func _start(id:String,object_id:String="") -> void:
	var portable:=is_instance_valid(handheld)
	_close_picker()
	for t in data.tasks:
		if t.id==id and _available(t):
			if not _meal_fits(t):return
			if object_id and object_id==t.context.get("writtenTableId") and t.challengeKind=="tray" and _station(t)=="table":
				for place in events:
					if place.get("objectId")==object_id and place.party!=t.partyId:
						if _in_reach(place):game.realtime.send_command("table.redirect",game.current_shift_id,{"taskId":id})
						return
			game.begin_activity(t.merged({"viaTablet":true}) if portable else t)
			return
	game.show_status("That job is already covered.")

func open_ticket(id:String,inspected:=false) -> bool:
	for t in data.tasks:
		if t.id!=id:continue
		var key:=_station(t)
		var title:String=STATIONS.get(key,"Table" if key=="table-cleaning" else "Floor")
		var details:=""
		if inspected and t.ownerRoleId in ["cook","chef"]:
			if is_instance_valid(game.current_task_panel) and (t.context.get("mealLabel") or t.context.get("menuId")):
				details=game.current_task_panel.order_label(t.context)
			var stamp:String=t.context.get("checkedTime","")
			if stamp:details+=("   ·   " if details else "")+stamp+" at check"
		if not _available(t):
			var worker_name:="Another worker"
			for person in data.get("presences",[]):
				if person.characterId==t.claimedByCharacterId:worker_name=person.name
			for slot in data.get("kitchen",{}).get("burners",[]):
				if slot.taskId==t.id:worker_name="%s on burner %d"%[slot.workerName,slot.slot]
			details+=("\n" if details else "")+"In progress   ·   "+worker_name
		_select({"jobs":[t] if _available(t) else [],"title":title,"key":"ticket","party":"","details":details,
			"pit":t.context.get("cleanup") in ["dishes","trash"]})
		return true
	return false

func _close_picker() -> void:
	if is_instance_valid(picker) and picker is TapService:picker.leave()
	if is_instance_valid(picker) and picker is SideBatches:picker.leave_bowl()
	if is_instance_valid(menu_copy):
		menu_copy.queue_free()
		menu_copy=null
		room.mouse_default_cursor_shape=CURSOR_ARROW
	actions.clear()
	line_tickets=null
	if is_instance_valid(handheld):
		handheld.hide()
		handheld.queue_free()
		handheld=null
	if is_instance_valid(picker):
		picker.hide()
		picker.queue_free()
		picker=null

func _picker_back() -> void:
	if picker.has_meta("shortage"):
		var order:Dictionary=picker.get_meta("shortage")
		_close_picker()
		for place in events:
			if order in place.get("shortages",[]) and _in_reach(place):
				_select(place)
				break
		return
	if picker.has_meta("recook"):
		var receipt:Dictionary=picker.get_meta("recook")
		if picker.get_meta("selected_plate"):_choose_plate(receipt,picker.get_meta("selected_table"))
		elif picker.get_meta("selected_table"):_choose_plate(receipt)
		else:
			var place:=_pass_in_reach(receipt.passId)
			if place:_select(place)
			else:_close_picker()
		return
	if picker is SideBatches and is_instance_valid(picker.bowl):
		picker.bowl.cancelled.emit()
		return
	if picker.has_meta("orders") and picker.get_meta("orders").step_back():return
	_close_picker()

func _restroom_aim(place:Dictionary,lens:Camera3D) -> Dictionary:
	var state:Dictionary=data.get("sanitation",{}).get("restroom",{})
	if not state:return place
	var center:Vector3=place.point
	var ray:Vector3=-lens.basis.z
	# Pump and cabinet stay distinct from the tap, including empty dispensers.
	var pumps:Array=room.iso.washroom.pumps
	if pumps.size()>place.basin and is_instance_valid(pumps[place.basin]):
		var pump:Vector3=pumps[place.basin].global_position
		if AABB(pump-Vector3(.103,.02,.103),Vector3(.206,.26,.206)).intersects_ray(lens.position,ray)!=null:
			var full:bool=mini(state.paper,mini(state.towels,state.soap))>=state.capacity
			var title:="Supplies full" if full else "Restock"
			title+="   ·   Soap %d   Towels %d   Paper %d   / %d"%[state.soap,state.towels,state.paper,state.capacity]
			return place.merged({"title":title,"upkeep":"restroom-supplies","complete":full},true)
	var span:=Vector3(.89,.64,.52) if data.layout.restroom.get("stalls") else Vector3(.52,.64,.89)
	var base:=Vector3(center.x,.33,center.z)
	if ray.y<-.01 and (lens.position+ray*((.82-lens.position.y)/ray.y)-center).length()>.32 and AABB(base-span*.5,span).intersects_ray(lens.position,ray)!=null:
		return place.merged({"title":"Clean restroom   ·   %d%% clean"%state.cleanliness,"upkeep":"restroom","complete":state.cleanliness>=100},true)
	return place.merged({"title":"Wash hands   ·   Aim at the pump to restock or below the sink to clean" if not place.jobs else "Restroom"},true)

func _hover() -> Dictionary:
	if _inside_cooler():
		var carry=data.get("stockCarry")
		return {"key":"walk-in","title":"Return %s ×%d"%[carry.label,carry.count] if carry else "Walk-in stock","jobs":[]}
	var selected:Dictionary={}
	var lens:Camera3D=room.iso.lens
	var closest:=4.5
	for place in events:
		if not _same_floor(place):continue
		var point:Vector3=place.point
		if place.has("glasses") and lens.position.distance_squared_to(point)<9. and _in_reach(place):
			var hit:=pickups.aimed(place,lens)
			if hit and hit.hit_distance<closest:
				closest=hit.hit_distance
				selected=hit
				continue
		if place.has("bounds"):
			if place.key in ["pass","service-station"] and data.get("layout",{}).get("walkToWork"):
				var tray:Dictionary=room.iso.serving_trays.hit(place.objectId,lens)
				if tray and tray.distance<closest and _reachable(Vector2(point.x,point.z)*2.,INF):
					closest=tray.distance
					selected=_tray_event(place,tray)
					continue
			if place.has("gun_bounds") and _at_object(place.objectId,Vector2(point.x,point.z)*2.,place.reach):
				var gun=place.gun_bounds.intersects_ray(lens.position,-lens.basis.z)
				if gun!=null and lens.position.distance_to(gun)<closest:
					closest=lens.position.distance_to(gun)
					selected=place.merged({"title":"Use soda gun","soda_gun":true},true)
					continue
			var hit=place.bounds.intersects_ray(lens.position,-lens.basis.z)
			var title:=""
			if place.has("order_bounds"):
				for target in place.order_bounds:
					var part=place.order_bounds[target].intersects_ray(lens.position,-lens.basis.z)
					if part==null:continue
					if hit==null or lens.position.distance_squared_to(part)<lens.position.distance_squared_to(hit):hit=part
					title=target
			if hit==null:continue
			var distance:=lens.position.distance_to(hit)
			if distance>=closest or not _reachable(Vector2(point.x,point.z)*2.,INF):continue
			closest=distance
			selected=place
			if title and _at_object(place.objectId,Vector2(point.x,point.z)*2.,place.reach):
				selected=place.merged({"title":title},true)
			continue
		var ray:=point-lens.position
		var depth:float=ray.dot(-lens.basis.z)
		if depth<0 or depth>2.25 or depth>=closest:continue
		var d:=ray.cross(lens.basis.z).length()+depth*.035
		if d<(.76 if place.key=="restroom" else .58) and _in_reach(place):
			closest=depth
			selected=_restroom_aim(place,lens) if place.key=="restroom" else place
	# The dial projects a few centimetres out from the worktop. Never target
	# it through another object or through the appliance's back.
	for id in timers.dials:
		if selected and selected.get("objectId")!=id:continue
		if not timers.hit(id,lens.global_position,-lens.global_basis.z):continue
		for place in events:
			if place.get("objectId")==id and _in_reach(place):
				return {"key":"egg-timer","objectId":id,"point":place.point,"reach":place.reach,"jobs":[],"title":timers.title(id)}
	return selected

# One flat, depth-tested annulus shared by all markers. Its outer edge is
# the server's actual radius. Keep the floor texture visible underneath.
func _new_ring() -> MeshInstance3D:
	if not ring_mesh:
		ring_paint=StandardMaterial3D.new()
		ring_paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		ring_mesh=ImmediateMesh.new()
		ring_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,ring_paint)
		for i in 49:
			var radial:=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/48.)
			ring_mesh.surface_add_vertex(radial*.965)
			ring_mesh.surface_add_vertex(radial)
		ring_mesh.surface_end()
	var ring:=MeshInstance3D.new()
	ring.mesh=ring_mesh
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.iso.room.add_child(ring)
	return ring

func _clear_hint() -> void:
	if not hint_object:return
	hint_object=""
	hint_left=0.
	for ring in rings:
		if is_instance_valid(ring):ring.hide()

# A missed interaction briefly marks that object's working side. The player
# can look down to see the floor without moving the hint to a new target.
func _update_hint(delta:float) -> void:
	if not hint_object:return
	hint_left-=delta
	if hint_left<=0. or focus or not looking or data.get("vitals",{}).get("exhausted") or room.get_meta("placing_menus",false) or room.get_meta("overhead_grill",false):
		_clear_hint()
		return
	var place:Dictionary={}
	for event in events:
		if event.get("objectId")==hint_object:
			place=event
			break
	if not place or not _same_floor(place) or place.get("preview") or _grill_in_use(place) or _in_reach(place) or not _reachable(Vector2(place.point.x,place.point.z)*2.,INF):
		_clear_hint()
		return
	var used:=0
	for p in data.layout.get("interactionPoints",{}).get(hint_object,[]):
		if not _same_floor(p) or not _reachable(Vector2(p.x,p.y),INF):continue
		if used==rings.size():rings.append(_new_ring())
		elif not is_instance_valid(rings[used]):rings[used]=_new_ring()
		var ring:=rings[used]
		ring.position=Vector3(p.x*.5,p.get("elevation",0.)+.009,p.y*.5)
		ring.scale=Vector3.ONE*(data.layout.interactionRadius*.5)
		ring.show()
		used+=1
	if not used:
		_clear_hint()
		return
	ring_paint.albedo_color=Color(Color("ffe28c"),.23*minf(1.,hint_left/.48))
	for i in range(used,rings.size()):
		if is_instance_valid(rings[i]):rings[i].hide()

func _menu_open() -> bool:
	return is_instance_valid(shift_strip) and shift_strip.visible

func _close_shift_menu() -> void:
	if _menu_open():shift_toggle.pressed.emit()

func _dialog_open() -> bool:
	if not app_active or not is_visible_in_tree() or room.visits_blocked or not room.is_processing():return true
	if is_instance_valid(sheet) or (game.has_method("floor_dialog_open") and game.floor_dialog_open()):return true
	var editor:=get_viewport().gui_get_focus_owner()
	return (editor is LineEdit or editor is TextEdit) and editor.is_visible_in_tree()

func input_blocked() -> bool:
	return seat_request or is_instance_valid(picker) or _menu_open() or _dialog_open() or _reviewing()

func turn_view(turn:Vector2) -> void:
	room.look_yaw-=turn.x*look_speed
	room.look_pitch=clampf(room.look_pitch-turn.y*look_speed,-1.35,1.23)

func _reviewing() -> bool:
	var note=game.get("visit_note")
	return is_instance_valid(note) and note.visible and note.reading.has("taskId")

func _enter_first_person() -> void:
	room.first_person=true
	room.visits.enter_first_person()
	room.iso.eye_level(true)
	equipment.perspective(room.iso,true)
	var toward:Vector2=room.iso.map_size*.5-room.motion.position*.5
	room.look_yaw=atan2(-toward.x,-toward.y)
	room.look_pitch=-.20
	_eye()
	if not input_blocked():_capture()

var footsteps:=preload("res://scripts/footfalls.gd").new()

func _eye(delta:=0.) -> void:
	if room.get_meta("placing_menus",false):return
	if room.get_meta("overhead_grill",false):return
	var view=room.iso
	var lens:Camera3D=view.lens
	Walking.standing_lens(lens)
	var recovery:=clampf((room.down_until-Time.get_ticks_msec())/650.,0.,1.)
	var point:Vector2=room.motion.eye_point(room.step_time,delta)
	if delta>0. and not staff_table:footsteps.moved(point*.5,game.get("sound"))
	lens.position=Vector3(point.x*.5,room.motion.elevation+lerpf(Walking.EYE,.85,recovery),point.y*.5)
	if staff_table and view.actors.get(room.local_id,{}).has("seat"):
		var aim:Transform3D=view.actors[room.local_id].seat.aim
		lens.position=aim*Vector3(0,Walking.DINING_EYE,-.045)
		if face_table:
			room.look_yaw=atan2(-aim.basis.z.x,-aim.basis.z.z)
			room.look_pitch=-.11
			face_table=false
	lens.rotation=Vector3(room.look_pitch,room.look_yaw,0.)
	if hand_wash.until:hand_wash.animate(room,view)
	equipment.update(view,room.local_id)
	if view.actors.has(room.local_id):
		var worker:Dictionary=view.actors[room.local_id]
		worker.actor.hide()
		# The room animated before this frame's mouse look.
		if worker.has("serving"):view.serving_trays.pose(view,worker)
	view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)

func _capture() -> void:
	looking=app_active and preload("res://scripts/pointer_capture.gd").capture(self)

func _unlock() -> void:
	exit_progress=-1.
	face_name.hide()
	_clear_hint()
	looking=false
	if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	buckets.clear()
	_unlock()
	for ring in rings:
		if is_instance_valid(ring):ring.queue_free()
	rings.clear()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		timers.release(false)
		_end_dimmer(false)
		app_active=false
		_unlock()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:app_active=true

func _at_timer(id:String) -> bool:
	return events.any(func(place):return place.get("objectId")==id and _in_reach(place))

func _overhead_timer() -> String:
	if not room.get_meta("overhead_grill",false) or not timers.dials:return ""
	var activity=game.activity_window
	if not is_instance_valid(activity) or is_instance_valid(game.notebook) or not activity.stove_id or not activity.camera.settled:return ""
	return activity.stove_id

func _timer_input(event:InputEvent) -> bool:
	if timers.active:
		if event is InputEventMouseMotion:timers.drag(event.relative.y)
		elif event.is_action_pressed("ui_cancel"):timers.release(false)
		elif (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not timers.trigger) or (event is InputEventKey and Bindings.code(event)==timers.trigger):
			if not event.pressed:timers.release(_at_timer(timers.active))
		else:return false
		return true
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return false
	var id:=_overhead_timer()
	if not id or not _at_timer(id):return false
	var iso=room.iso
	var pixel:Vector2=iso.get_global_transform_with_canvas().affine_inverse()*event.position
	pixel=pixel/iso.size*Vector2(iso.viewport_3d.size)
	if not timers.hit(id,iso.lens.project_ray_origin(pixel),iso.lens.project_ray_normal(pixel)):return false
	timers.press(id)
	return true

func _at_clock() -> bool:
	return room.first_person and focus.get("key")=="host-stand" and _in_reach(focus) and game.has_method("exit_restaurant_to_street")

func _input(event:InputEvent) -> void:
	if is_instance_valid(menu_copy):
		if _dialog_open():return
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE:_return_menu()
			else:menu_copy.book_key(Bindings.code(event))
		elif event is InputEventMouse:
			menu_copy.book_input(menu_copy.make_input_local(event))
			if is_instance_valid(menu_copy):room.mouse_default_cursor_shape=CURSOR_POINTING_HAND if menu_copy.points_at_control() else CURSOR_ARROW
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and Bindings.code(event)==KEY_F and not event.pressed and exit_progress>=0.:
		exit_progress=-1.
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if timers.dials and is_instance_valid(room) and _timer_input(event):
		get_viewport().set_input_as_handled()
		return
	if dragging_light:
		if event is InputEventMouseMotion:
			light_position=clampf(light_position-event.relative.y*2./light_travel,0.,2.)
			room.iso.preview_dimmer(light_position)
		elif event is InputEventMouseButton and not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:_end_dimmer(true)
		elif event.is_action_pressed("ui_cancel"):_end_dimmer(false)
		else:return
		get_viewport().set_input_as_handled()
		return
	if not is_instance_valid(room) or _dialog_open():return
	if event is InputEventKey and event.keycode==KEY_ESCAPE and event.pressed and not event.echo:
		if is_instance_valid(picker):_picker_back()
		elif _reviewing():game.visit_note.dismiss()
		elif _menu_open():_close_shift_menu()
		else:
			_unlock()
			game.open_game_menu(_capture)
		get_viewport().set_input_as_handled()
		return
	if _reviewing():
		var note=game.visit_note
		if event is InputEventKey and _menu_key(event,note.key_choices()):return
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not note.get_global_rect().has_point(event.position):
			note.dismiss()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo and Bindings.code(event)==KEY_F:
			if note.action.visible:note.respond()
			else:
				note.dismiss()
				_check("kitchen")
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(picker):
		if picker is GuestId:return
		if is_instance_valid(handheld):
			if event is InputEventMouse:
				var handled:=handheld.device_input(handheld.make_input_local(event))
				if not handled and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
					_close_picker()
					handled=true
				if handled:get_viewport().set_input_as_handled()
				return
			if event is InputEventKey:handheld.refresh()
		if picker is SideBatches and event is InputEventKey and _menu_key(event,picker.choices):return
		if picker is StockPicker and event is InputEventKey and picker.navigate(event):
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and _menu_key(event,actions+line_tickets.choices if is_instance_valid(line_tickets) else actions):return
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not picker.get_global_rect().has_point(event.position):
			_close_picker()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and Bindings.code(event)==KEY_I:
		_sheet("field_inventory")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_TAB and is_instance_valid(shift_toggle):
		_unlock()
		shift_toggle.pressed.emit()
		get_viewport().set_input_as_handled()
		return
	if _menu_open() or not looking:return
	if not staff_table and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		if buckets.act(room.motion.position,true):
			get_viewport().set_input_as_handled()
			return
	if staff_table and event is InputEventKey and event.pressed and not event.echo and Bindings.code(event) in [KEY_E,KEY_T]:
		if Bindings.code(event)==KEY_E:_staff_seat()
		else:game.open_staff(true)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		turn_view(event.relative)
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if focus.get("key")=="light-switch":_start_dimmer()
		else:_interact()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		var id:String=room.player_at(size*.5)
		if id:room.player_selected.emit(id,get_global_transform()*(size*.5))
	elif event is InputEventKey and event.pressed and not event.echo:
		match Bindings.code(event):
			KEY_C:_sheet("duty_character")
			KEY_H:_request_care()
			KEY_Z:
				if not greetings or not greetings.act(self):return
			KEY_E,KEY_F:
				if Bindings.code(event)==KEY_F and _at_clock():
					exit_progress=0.
				else:_interact(Bindings.code(event)==KEY_E,Bindings.code(event))
			_:return
	else:return
	get_viewport().set_input_as_handled()

func _stock_manager() -> String:
	if face_name.nearby.is_empty() or not data.get("restaurant",{}).get("isNpc",false):return ""
	if data.shift.state!="open" or data.shift.get("closedTraining",false):return ""
	for slot in data.get("dutySlots",[]):
		if slot.get("staffing")!="npc" or not slot.get("npc") is Dictionary:continue
		if slot.npc.get("homeRoleId",slot.roleId)!="manager":continue
		var worker:Dictionary=room.iso.coworkers.crew.get(slot.id,{})
		if not worker or not is_instance_valid(worker.actor) or worker.actor not in face_name.nearby:continue
		var pos:Vector3=worker.actor.position
		if absf(pos.y-room.motion.elevation)<.45 and _reachable(Vector2(pos.x,pos.z)*2.,4.) and face_name.aimed_at(worker.actor,room):return slot.id
	return ""

func _care_action() -> String:
	var v:Dictionary=data.get("vitals",{})
	if not v:return ""
	var mount=v.get("firstAid")
	if mount and _same_floor(mount) and v.physical<v.get("physicalMax",100.):
		var at:=Vector2(mount.x,mount.y)
		var normal:=Vector2(mount.dx,mount.dy)
		var gap:Vector2=room.motion.position-at
		if gap.length_squared()<=9. and (normal.is_zero_approx() or gap.dot(normal)>0.) and _reachable(at+normal*.10,3.1):
			return "first-aid"
	if v.get("recoverySpot") and v.mental<v.get("mentalMax",100.):return "mental"
	return ""

# The join snapshot arrives before the socket clock. Both care and washing
# expire at server timestamps, never at milliseconds since game startup.
func _server_now() -> int:
	var live=game.get("realtime")
	var ticks:=Time.get_ticks_msec()
	if is_instance_valid(live) and live.get("authenticated") and live.clock_offset:
		return ticks+int(live.clock_offset)
	var stamp:=int(data.get("serverTime",0))
	if stamp<=0:return 0
	return stamp+maxi(0,ticks-snapshot_ticks) if snapshot_ticks>=0 else stamp

func _care_label(action:String) -> String:
	if care_pending:return "Taking a break…"
	var now:=_server_now()
	var wait:=ceili((int(data.vitals.get("careUntil",0))-now)*.001)
	if now>0 and wait>0:return "Next break in %ds"%wait
	return Bindings.hint("H  First aid  +5 physical" if action=="first-aid" else "H  Take a break  +5 mental")

func _request_care() -> void:
	if care_pending or staff_table:return
	var action:=_care_action()
	if not action:
		game.show_status("Use the kit above the light switch, or take a mental break in the walk-in or on the service pad.")
		return
	var shift:String=game.current_shift_id
	care_pending=true
	game.api.request_json(preload("res://scripts/health_strip.gd").PATH,HTTPClient.METHOD_POST,{"action":action,"shiftId":shift},_cared.bind(shift,action),true)

func _cared(ok:bool,result:Dictionary,_status:int,shift:String,action:String) -> void:
	care_pending=false
	if not is_inside_tree() or game.current_shift_id!=shift:return
	if not ok:
		game.show_status(result.get("error",{}).get("message","Couldn’t take a break. Try again."))
		return
	preload("res://scripts/health_strip.gd").sync(game,result)
	if int(result.vitals.bodyAt)>=int(data.vitals.get("bodyAt",0)):
		data.vitals=result.vitals
		game.latest_snapshot.vitals=result.vitals
		room.motion.energy=result.vitals.physical
		room.motion.exhausted=result.vitals.exhausted
		queue_redraw()
	game.show_status("First aid applied" if action=="first-aid" else "Mental break complete")

func _interact(show_hint:=true,key:=0) -> void:
	_clear_hint()
	if staff_table:return
	if focus.get("key")=="first-aid":
		_request_care()
		return
	if data.get("vitals",{}).get("exhausted"):return
	if buckets.act(room.motion.position):return
	if focus.get("objectId") and not _in_reach(focus):focus={}
	if focus.get("key")=="manager-stock":
		if _stock_manager()==focus.slot:
			game.realtime.send_command("manager.stock",game.current_shift_id,{"slot":focus.slot})
	elif focus.get("key")=="egg-timer":timers.press(focus.objectId,key)
	elif focus.get("key")=="dumpster":
		# A new snapshot can remove the carried bag between aiming and clicking.
		for place in events:
			if place.key=="dumpster" and place.jobs[0].id==focus.jobs[0].id and _in_reach(place):
				game.realtime.send_command("floor.unload",game.current_shift_id,{"bagTaskId":place.jobs[0].id,"target":"dumpster"})
				break
	elif focus.get("canId"):
		var can:=_can_in_reach(focus.canId)
		if can:_select(can)
	elif focus.has("id"):open_ticket(focus.id)
	elif focus:_select(focus)
	elif show_hint:
		var target:=_hover()
		if not target.get("objectId"):return
		hint_object=target.objectId
		hint_left=.95
		_update_hint(0.)

func _fit_picker() -> void:
	if not is_instance_valid(picker) or picker is TapService or picker is GuestId or picker.get_parent()!=self:return
	var limits:=Clearance.band(self,game)
	var y:float=picker.get_meta("natural_y",(size.y-picker.size.y)*.5)
	Clearance.fit(picker,limits,y)
	if is_instance_valid(line_tickets):
		# The ticket rail is a sibling in screen space but parented to the
		# picker for dismissal. Its top and bottom may extend beyond it.
		var rail_limits:Vector2=(limits-Vector2.ONE*picker.position.y)/picker.scale.y
		Clearance.fit(line_tickets,rail_limits,((size.y-line_tickets.size.y)*.5+18.-picker.position.y)/picker.scale.y)

func _process(delta:float) -> void:
	_fit_picker()
	if not is_instance_valid(room) or not is_instance_valid(room.iso):return
	var stamp:=Time.get_ticks_usec()
	# Reconcile from the visible UI every frame. Rejection, timeout, dismissal
	# and success all return control without waiting for another floor click.
	if app_active and _dialog_open():_close_shift_menu()
	if app_active and is_instance_valid(menu_copy) and (_dialog_open() or _menu_open() or _hands_busy()):_close_picker()
	var blocked:=input_blocked()
	if crew_caption.pending:crew_caption.update(self,blocked,delta)
	if timers.dials:
		if timers.active and (not _at_timer(timers.active) or (blocked and _overhead_timer()!=timers.active)):
			timers.release(false)
		timers.tick()
	if dragging_light:
		if blocked or not station_in_reach("light-switch"):_end_dimmer(false)
		else:room.iso.preview_dimmer(light_position)
	if blocked:_unlock()
	else:_capture()
	_eye(delta)
	stamp=Hitches.record(&"camera",stamp)
	focus={}
	info.hide()
	var hovered:Dictionary={}
	var vitals:Dictionary=data.get("vitals",{})
	if not blocked and staff_table:
		info.text=Bindings.hint("Seated   ·   T  Training   ·   E  Stand up")
		info.show()
		face_name.hide()
	elif not blocked and vitals.get("exhausted"):
		face_name.hide()
		info.text="Use the first aid kit above the light switch" if vitals.physical<=0 else "Take a break in the walk-in or on the outdoor pad"
		info.show()
	elif not blocked:
		if room.get_meta("placing_menus",false) or room.get_meta("overhead_grill",false):
			face_name.hide()
			face_name.nearby.clear()
		else:face_name.track(room,size*.5)
		hovered=_hover()
		if hovered and not hovered.get("preview") and _in_reach(hovered) and (_drawer_target(hovered) or not _grill_in_use(hovered)):focus=hovered
		if focus.get("sit"):
			info.text=Bindings.hint("E   Sit down   ·   Rest or train")
			info.show()
		var lens:Camera3D=room.iso.lens
		for key in room.iso.events.targets:
			if focus.has("pickup") or focus.get("upkeep") or focus.get("key") in ["walk-in","egg-timer"] or focus.get("canId") or _drawer_target(focus):break
			var obj:Node3D=room.iso.events.props.get(key)
			if not is_instance_valid(obj):continue
			var ray:=obj.position-lens.position
			if ray.length()<2.4 and ray.dot(-lens.basis.z)>0. and ray.cross(lens.basis.z).length()<.26 and _reachable(Vector2(obj.position.x,obj.position.z)*2.,4.5):
				var stop:Dictionary={}
				for ticket in data.tasks:
					if ticket.id==room.iso.events.targets[key] and ticket.get("stop"):stop=ticket.stop
				if stop and not _at_stop(stop):continue
				focus={"id":room.iso.events.targets[key],"title":"Inspect","jobs":[]}
				break
		var manager:=_stock_manager()
		if manager and not focus.has("pickup"):focus={"key":"manager-stock","slot":manager,"title":"Ask manager to check stock","jobs":[]}
		if focus:
			info.text=Bindings.hint("E   ")+str(focus.title)
			if focus.get("key")=="egg-timer":info.text=str(focus.title)
			if focus.get("key")=="light-switch":info.text="Drag   ·   Lights"
			if _drawer_target(focus):info.text=Bindings.hint("E   Stock %s ×%d")%[data.stockCarry.label,data.stockCarry.count]
			# The preference applies only to ordinary focus hints. An ongoing
			# action, clock-out, recovery or hygiene cue always keeps its text.
			info.visible=profile.prompt.filter==0 or focus.get("key")=="egg-timer" or _drawer_target(focus)
		elif _grill_in_use(hovered):
			info.text="Grill   ·   In use"
			info.show()
	if not blocked and not staff_table:
		var action:=_care_action()
		if action:
			var aimed:=false
			if action=="first-aid" and focus.get("key")!="light-switch" and is_instance_valid(room.iso.interiors.kit):
				var lens:Camera3D=room.iso.lens
				var to_kit:Vector3=room.iso.interiors.kit.position-lens.position
				aimed=to_kit.dot(-lens.basis.z)>0. and to_kit.cross(lens.basis.z).length()<.18
			if aimed:focus={"key":"first-aid"}
			var hint:=_care_label(action)
			if aimed and not care_pending:hint=hint.replace(Bindings.hint("H  "),Bindings.hint("E  "))
			info.text=hint if aimed or not info.visible or vitals.exhausted else info.text+"   ·   "+hint
			info.show()
	var at_exit:bool=not blocked and not staff_table and _at_clock()
	if at_exit:
		info.text=Bindings.hint("E   Host stand     ·     Hold F   Clock out")
		info.show()
	if exit_progress>=0.:
		queue_redraw()
		if not at_exit:exit_progress=-1.
		else:
			exit_progress+=minf(delta,.1)
			if exit_progress>=EXIT_HOLD:
				_unlock()
				game.exit_restaurant_to_street()
				return
	if hint_object and hovered and hovered.get("objectId")!=hint_object:_clear_hint()
	else:_update_hint(delta)
	var hygiene:Dictionary=data.get("hygiene",{})
	if not blocked and hygiene and not vitals.get("exhausted"):
		var now_ms:=_server_now()
		var left:=float(hygiene.washingUntil)-now_ms
		if now_ms>0 and left>0:
			info.text=hand_wash.stage(left)+"   ·   %ds   ·   Stay at the sink"%ceili(left*.001)
			info.show()
		elif hygiene.dirty and not focus.get("upkeep") and focus.get("key","") in ["dish-machine","three-comp-sink","restroom"]:
			info.text=Bindings.hint("E   ")+str(focus.title)+"   ·   Wash hands"
			info.show()
	var bucket_hint:=buckets.update(self,data.get("bar",{}),not blocked and looking and not staff_table and not vitals.get("exhausted"))
	if bucket_hint:
		info.text=Bindings.hint(bucket_hint)
		info.show()
	if greetings and (active_role=="host-busser" or greetings.visible):
		greetings.tick(self,not blocked and looking and not staff_table and not bucket_hint and not vitals.get("exhausted") and not hygiene.get("washingUntil"))
	Hitches.record(&"reticle",stamp)
	flash=maxf(0.,flash-delta)
	# Snapshot changes already invalidate the meters in refresh(). Between
	# packets keep their draw commands until prediction or the reticle changes.
	var covered:bool=room.get_meta("placing_menus",false) or room.get_meta("overhead_grill",false)
	var reticle:=2 if focus else 1
	if not looking:reticle=0
	if covered:reticle=-1
	var tooltip:=0
	if _menu_open():
		tooltip=3
		if _orb_hovered(panel_bounds.physical.center,panel_bounds.physical.factor):tooltip=1
		elif _orb_hovered(panel_bounds.mental.center,panel_bounds.mental.factor):tooltip=2
	var drawing:=Vector4(reticle,room.motion.energy,float(flash>0.),tooltip)
	if drawing!=last_draw:
		last_draw=drawing
		queue_redraw()

func _draw() -> void:
	if room.get_meta("placing_menus",false):return
	if not is_instance_valid(room) or data.is_empty():return
	if room.get_meta("overhead_grill",false):return
	if looking:
		draw_circle(size*.5,5,INK)
		draw_circle(size*.5,3,GOLD if focus else WHITE)
		if exit_progress>0.:draw_arc(size*.5,14.,-PI*.5,-PI*.5+TAU*exit_progress/EXIT_HOLD,42,GOLD,3.,true)
	var health:Dictionary=data.get("vitals",{})
	if health.is_empty():return
	_orb("physical","Physical Health",room.motion.energy,health.physicalCost,Color("f44750"),Color("762339"),health.get("physicalMax",100.))
	_orb("mental","Mental Health",health.mental,health.mentalCost,Color("32bfea"),Color("23529b"),health.get("mentalMax",100.))

static func health_text(value:float,cap:float) -> String:
	var current:=str(ceili(clampf(value,0.,cap)))
	return current if cap==100. else current+"/"+str(int(cap))

func _orb(key:String,label:String,value:float,cost:float,light:Color,deep:Color,cap:=100.) -> void:
	if not ShiftLayout.meter_visible(profile[key].filter,value,cap,flash>0 and cost>=1,data.vitals.get("exhausted",false),_menu_open()):return
	var center:Vector2=panel_bounds[key].center
	var factor:float=panel_bounds[key].factor
	draw_set_transform(center,0.,Vector2.ONE*factor)
	var p:=Vector2.ZERO
	var radius:=42.
	value=clampf(value,0.,cap)
	draw_circle(p,52,Color("0c2130"))
	draw_arc(p,48,0,TAU,80,Color("deb673"),2.5,true)
	draw_circle(p,radius,Color("1b394c"))
	var fill:=radius-2.*radius*value/maxf(1.,cap)
	for i in range(-42,43):
		var half:=sqrt(radius*radius-i*i)
		if i<fill:continue
		var shade:=deep.lerp(light,clampf(1.-(i-fill)*.012,0.,1.))
		draw_line(p+Vector2(-half,i),p+Vector2(half,i),shade,1.5)
	draw_arc(p,38,3.61,4.88,20,Color("ffffff89"),3.,true)
	draw_arc(p,39,.18,1.18,20,Color("ffffff45"),2.,true)
	draw_circle(p+Vector2(-22,-19),4.,Color("ffffffb9"))
	var f:=meter_font
	var n:=health_text(value,cap)
	var pt:=26
	if cap!=100.:
		pt=17 if n.length()>6 else 20
	draw_string_outline(f,p+Vector2(-40,9),n,HORIZONTAL_ALIGNMENT_CENTER,80,pt,5,INK)
	draw_string(f,p+Vector2(-40,9),n,HORIZONTAL_ALIGNMENT_CENTER,80,pt,WHITE)
	# Players can swap the meters. Identify a low pool even without color or hover.
	if value<=cap*.25:
		var name_line:="Physical" if key=="physical" else "Mental"
		draw_string_outline(f,p+Vector2(-39,-13),name_line,HORIZONTAL_ALIGNMENT_CENTER,78,13,3,INK)
		draw_string(f,p+Vector2(-39,-13),name_line,HORIZONTAL_ALIGNMENT_CENTER,78,13,WHITE)
	if _orb_hovered(center,factor):
		draw_style_box(hover_box,Rect2(p+Vector2(-76,38),Vector2(152,29)))
		draw_string(hover_font,p+Vector2(-76,58),label,HORIZONTAL_ALIGNMENT_CENTER,152,15,WHITE)
	if flash>0 and cost>=1:
		draw_string_outline(f,p+Vector2(-45,-62),"−%d"%roundi(cost),HORIZONTAL_ALIGNMENT_CENTER,90,19,4,INK)
		draw_string(f,p+Vector2(-45,-62),"−%d"%roundi(cost),HORIZONTAL_ALIGNMENT_CENTER,90,19,GOLD)
	draw_set_transform(Vector2.ZERO)

func _orb_hovered(center:Vector2,factor:=1.) -> bool:
	return _menu_open() and app_active and not looking and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE \
		and center.distance_squared_to(get_local_mouse_position())<=52.*52.*factor*factor
