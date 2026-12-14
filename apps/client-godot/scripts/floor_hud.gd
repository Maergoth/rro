extends Control
## The room is the work surface. Only a selected place shows its own orders.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("102b39")
const SEA:=Color("087478")
const GOLD:=Color("ffd38a")
const WHITE:=Color("fff8e9")
const STATIONS:={"range":"Grill","prep":"Prep counter","host-stand":"Host stand","pass":"Pass","service-station":"Drinks","dish-machine":"Dish pit","three-comp-sink":"Kitchen sink"}
var game
var room
var equipment:=preload("res://scripts/floor_equipment.gd").new()
var shift_toggle:Button
var shift_strip:Control
var looking:=false
var app_active:=true
var info: Label
var picker: Panel
var actions:Array[Button]=[]
var sheet: Control
var data: Dictionary
var events: Array=[]
var focus: Dictionary={}
var flash:=0.
var look_speed:=.0026

func setup(host,view,queue: Control) -> void:
	game=host
	room=view
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The legacy panel still holds task state used by the station games.
	queue.hide()
	info=UI.text(self,Rect2(),"",17,WHITE,720,HORIZONTAL_ALIGNMENT_CENTER)
	info.mouse_filter=MOUSE_FILTER_IGNORE
	info.add_theme_stylebox_override("normal",UI.box(Color("102b39bd"),Color("71b7ac96"),18))
	resized.connect(_layout)
	refresh(room.snapshot)
	_enter_first_person()
	_layout.call_deferred()

func _layout() -> void:
	if not is_instance_valid(info):return
	room.status_3d.visible=false
	info.size=Vector2(minf(480,size.x-30),38)
	info.position=Vector2((size.x-info.size.x)/2,size.y-74)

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

func refresh(s:Dictionary) -> void:
	if s.get("vitals",{}).get("at",0)!=data.get("vitals",{}).get("at",0):flash=1.6
	data=s
	if s.get("vitals",{}).get("exhausted"):_close_picker()
	events=[]
	equipment.sync(room.iso,s,room.local_id)
	var tables:={}
	for p in s.get("parties",[]):
		if p.get("tableObjectId"):tables[p.tableObjectId]=p
		for t in p.get("tables",[]):tables[t.tableObjectId]=p
	var seen:={}
	var wipes:={}
	var ranges:={}
	for unit in s.get("kitchen",{}).get("appliances",[]):ranges[unit.id]=true
	for job in s.get("tasks",[]):
		if job.context.get("canId") and _available(job):
			seen[job.id]=true
			if job.context.get("bagCarried"):
				for door in s.layout.get("exits",[]):
					events.append({"key":"exit","title":"Take out trash","party":"","point":Vector3(door.x*.5,1.02,door.y*.5),
						"reach":door.reach,"jobs":[job],"exit":door})
			elif job.context.get("worldPosition"):
				var origin:Dictionary=job.context.worldPosition
				var bag:bool=job.context.get("trashBag",false)
				events.append({"key":"trash","title":"Trash bag" if bag else "Trash can","party":"",
					"point":Vector3(origin.x*.5,.29 if bag else .58,origin.y*.5),"reach":2.35,"jobs":[job]})
			continue
		var surface:String=job.context.get("surface","")
		if (surface.begins_with("table:") or surface.begins_with("chairs:")) and _available(job):
			var furniture:=surface.substr(surface.find(":")+1)
			if not wipes.has(furniture):wipes[furniture]=[]
			wipes[furniture].append(job)
	for obj in s.layout.objects:
		if not room.iso.placed.has(obj.id):continue
		var party:Dictionary=tables.get(obj.id,{})
		if not party and wipes.has(obj.id):
			events.append({"key":"table-cleaning","title":"Table","point":room.iso.placed[obj.id].position+Vector3.UP*.76,
				"party":"","jobs":wipes[obj.id],"reach":wipes[obj.id][0].get("stop",{}).get("reach",2.5)})
			continue
		var key:String="table" if party else obj.definitionId
		if ranges.has(obj.id):key="range"
		var active_pit:String=s.get("cleanup",{}).get("pit",{}).get("machineId","")
		if not party and active_pit:
			if obj.id==active_pit:key="dish-machine"
			elif key=="dish-machine":continue
		if not party and not STATIONS.has(key):continue
		var point:Vector3=room.iso.placed[obj.id].position
		point.y=.75 if party else .91
		var title:String=party.get("tableLabel",STATIONS.get(key,"Table"))
		var def:Dictionary=room.furniture_definition(obj.definitionId) if room.has_method("furniture_definition") else {}
		var reach:=1.85+maxf(float(def.get("width",1)),float(def.get("height",1)))*.5
		var event:={"key":key,"title":title,"point":point,"party":party.get("id",""),"jobs":[],"reach":reach}
		if ranges.has(obj.id):event.applianceId=obj.id
		if party:event.canCheckIn=party.get("canCheckIn",false) and not party.get("checkedIn",false)
		for t in s.get("tasks",[]):
			if not _available(t) or t.context.get("canId"):continue
			var station:=_station(t)
			if t.context.get("cleanup")=="spills" or station=="restroom":continue
			if key=="table":
				if station!="table" or t.get("partyId",t.context.get("prebus",{}).get("party"))!=party.id and t.context.get("prebus",{}).get("party")!=party.id:continue
			elif key!=station:continue
			if t.context.get("escort"):
				if obj.id!=party.tableObjectId:continue
				event.title=("Place menus   ·   " if t.context.escort.has("sittingAt") else "Seat guests   ·   ")+str(party.tableLabel)
				event.reach=t.get("stop",{}).get("reach",reach)
			event.jobs.append(t)
			seen[t.id]=true
		events.append(event)
	# Some small venues share work surfaces. Keep otherwise orphaned
	# tickets at the nearest relevant station without revealing hidden calls.
	var restroom_jobs: Array=[]
	for t in s.get("tasks",[]):
		if seen.has(t.id) or not _available(t):continue
		if t.context.get("cleanup")=="spills" or _station(t)=="table-cleaning":continue
		if _station(t)=="restroom":
			restroom_jobs.append(t)
			continue
		var nearest:Dictionary={}
		for place in events:
			if place.key=="table":continue
			if not nearest or place.key=="host-stand":nearest=place
			if t.ownerRoleId in ["cook","chef"] and place.key=="range":
				nearest=place
				break
		if nearest:nearest.jobs.append(t)
	if s.layout.get("restroom"):
		var point:Dictionary=s.layout.restroom.sink
		events.append({"key":"restroom","title":"Restroom","point":Vector3(point.x,1.4,point.y)*.5,"jobs":restroom_jobs,"party":""})
	if s.layout.get("janitorDock"):
		events.append({"key":"tools","title":"Cleaning station","point":equipment.dock+Vector3.UP*.73,"jobs":[],"party":""})
	if is_instance_valid(picker) and picker.has_meta("ids"):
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
			elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and (current.canCheckIn!=picker.get_meta("checkin") or ids!=current.jobs.map(func(t):return t.id)):
				_select(current,true)
		elif picker.get_meta("host_stand",false):
			# Refresh arrivals in place, even when the last party is seated.
			# Never swap a button under a held click.
			for place in events:
				if place.key!="host-stand":continue
				var changed:bool=ids!=place.jobs.map(func(t):return t.id) or picker.get_meta("rotation",{})!=s.get("hostStand",{})
				changed=changed or picker.get_meta("clog",false)!=_reported_clog()
				if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and changed:
					_select(place,true)
				break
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

func _available(t:Dictionary) -> bool:
	return not t.get("claimedByCharacterId") or t.claimedByCharacterId==room.local_id

func _station(t:Dictionary) -> String:
	var ctx:Dictionary=t.context
	if ctx.get("escort"):return "table"
	if ctx.get("canId"):return "exit" if ctx.get("bagCarried") else "trash"
	if ctx.get("cleanCarried"):
		return "pass" if data.layout.objects.any(func(o):return o.definitionId=="pass") else "service-station"
	var surface:String=ctx.get("surface","")
	if surface.begins_with("table:") or surface.begins_with("chairs:"):return "table-cleaning"
	if data.get("layout",{}).get("restroom") and (surface in ["restroom","restroom-supplies"] or (ctx.get("cleanup")=="maintenance" and not ctx.get("damageReport"))):return "restroom"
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

func _pit_counts() -> String:
	var counts:Dictionary=data.get("cleanup",{})
	var pit:Dictionary=counts.get("pit",{})
	if pit:
		var line:="Dirty %d/%d   ·   Clean %d/%d"%[pit.dirty,pit.dirtyCapacity,pit.clean,pit.cleanCapacity]
		if pit.waiting:line+="   ·   Queued %d"%int(pit.waiting)
		return line
	return "Dirty dishes   %d   ·   Waste   %d"%[counts.get("dishes",0),counts.get("trash",0)]

func _reported_clog() -> bool:
	return data.get("tasks",[]).any(func(t):return t.context.get("cleanup")=="maintenance" and t.context.get("reporter") and not t.context.get("damageReport"))

func _select(place:Dictionary,refreshing:=false,other_actions:=false) -> void:
	if place.has("point") and not _in_reach(place):return
	# Preserve the action itself when a new ticket appears above it.
	var prior:=get_viewport().gui_get_focus_owner()
	var restore:String=prior.get_meta("action_id","") if refreshing and prior in actions else ""
	_close_shift_menu()
	_close_picker()
	_unlock()
	if place.get("applianceId") and not refreshing and not other_actions and game.has_method("open_grill"):
		game.open_grill(place.applianceId)
		return
	var jobs:Array=place.jobs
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
	var extras:=int(sink)+int(drop)+int(place.key=="prep")+int(jobs.any(func(t):return t.has("rackSteps")))
	if place.get("canCheckIn"):extras+=1
	extras+=int(pit)+int(clog)
	var amount:=3 if place.key=="tools" else jobs.size()+extras
	if place.get("details"):amount+=1
	var grill:bool=place.key=="range"
	if grill:amount+=1+data.get("kitchen",{}).get("burners",[]).size()
	var work=game.get("current_task_panel")
	if is_instance_valid(work):
		for t in jobs:
			amount+=work.available_perks(t).size()
			if _can_call(t):amount+=1
	var height:=float(76+clampi(amount,1,5)*52+(52 if spot else 0))
	var stand:Dictionary=data.get("hostStand",{}) if place.key=="host-stand" else {}
	if stand:
		height=minf(maxf(224.,size.y-92.),height+93+mini(5,stand.tables.size())*43)
	picker=Panel.new()
	picker.add_theme_stylebox_override("panel",UI.box(Color("102b39fa"),Color("7dc9bf"),24,2))
	var where:=size*.5
	where.x=clampf(where.x-190,12,size.x-390)
	where.y=clampf(where.y-45,56,size.y-height-15)
	UI.place(self,picker,Rect2(where,Vector2(378,height)))
	picker.set_meta("ids",jobs.map(func(t):return t.id))
	picker.set_meta("host_stand",place.key=="host-stand")
	if place.key=="table" and place.has("point"):
		picker.set_meta("party",spot)
		picker.set_meta("point",place.point)
		picker.set_meta("checkin",place.get("canCheckIn",false))
	if grill:picker.set_meta("grill",_grill_signature())
	if stand:picker.set_meta("rotation",stand)
	UI.text(picker,Rect2(20,8,290,46),place.title,23,GOLD,820)
	UI.skin(UI.button(picker,Rect2(319,10,44,42),"×",_close_picker,25),INK,INK,SEA,19)
	var scroll:=ScrollContainer.new()
	scroll.follow_focus=true
	UI.place(picker,scroll,Rect2(14,57,350,height-65))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",6)
	scroll.add_child(rows)
	if grill:_grill_status(rows)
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
			var label:String=equipment.TOOLS[tool]
			if mine==tool:_choice(rows,"Return "+label,_equipment.bind(tool,"return"),true)
			elif not equipment.held.has(tool) and not mine:_choice(rows,"Take "+label,_equipment.bind(tool,"take"),true)
			else:
				var note:=Label.new()
				note.text=label+("   ·   In use" if equipment.held.has(tool) else "")
				rows.add_child(note)
		_focus_action(restore)
		return
	if drop:_choice(rows,"Unload dirty dishes",_unload,true)
	if sink:_choice(rows,"Wash hands",_wash_hands,data.get("hygiene",{}).get("dirty",false))
	if place.key=="prep":_choice(rows,"Prep ingredients",_prep,false)
	if spot:
		var check:="Check "+str(place.title)
		if data.parties.any(func(p):return p.id==spot and p.get("drinksServed",false)):
			check="Check on guests & refills"
		_choice(rows,check,_check.bind(spot),false)
	if place.get("canCheckIn"):_choice(rows,"Manager check-in",_check_in.bind(place),false)
	for t in jobs:
		var label:=str(t.context.get("event",t.label))
		if t.context.get("bagCarried") and place.has("exit"):
			_choice(rows,"Take out trash",_take_out.bind(t.id,place.exit),true)
			continue
		if t.context.get("cleanLoad"):label="Store clean dishes" if t.context.get("cleanCarried") else "Pick up clean dishes"
		if t.context.get("drinkOnly"):label="Pick up drinks" if _drink_pickup(t) else "Serve drinks"
		elif t.challengeKind=="tray":label="Serve food" if t.phaseIndex else "Load tray"
		elif t.challengeKind=="sear":label="Check pan" if t.context.get("panActive") else "Start cooking"
		for p in data.parties:
			if t.partyId==p.id and place.key!="table":
				label="Seat party of %d"%int(p.size) if t.context.get("seating") else str(p.tableLabel)+"   ·   "+label
		if t.phaseIndex>0 and t.challengeKind!="tray":label="Resume "+label.to_lower()
		if grill and t.challengeKind=="sear" and is_instance_valid(work):
			label+="   ·   "+work.order_label(t.context)
		_choice(rows,label,_start.bind(t.id),true)
		if t.get("rackSteps"):_choice(rows,"Wash a rack",_rack.bind(t),false)
		# Retain active abilities and manager cover at their actual station.
		if is_instance_valid(work):
			for perk in work.available_perks(t):
				_choice(rows,"%s  ×%d"%[perk.label,work.uses[perk.id]],_ability.bind(t.id,perk.id),false)
			if _can_call(t):
				var called:bool=work.called_ticket==t.id
				_choice(rows,"Cancel help request" if called else "Call for help",_help.bind(t.id,called),false)
	if stand:
		_host_book(rows,stand)
	elif not jobs and not spot and not extras and not place.get("details"):
		UI.text(picker,Rect2(20,60,340,38),"No guests waiting" if place.key=="host-stand" else "Nothing waiting",17,WHITE,560)
	_focus_action(restore)

func _focus_action(restore:String) -> void:
	if actions.is_empty():return
	var selected:=actions.front() as Button
	for button in actions:
		if button.get_meta("action_id")==restore:
			selected=button
			break
	selected.grab_focus()

func _menu_key(event:InputEventKey,buttons:Array) -> bool:
	if not event.pressed:return false
	var confirm:=event.keycode==KEY_E
	if not confirm and event.keycode not in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:return false
	get_viewport().set_input_as_handled()
	if confirm and event.echo:return true
	var choices:=buttons.filter(func(b):return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled)
	if choices.is_empty():
		if confirm and is_instance_valid(picker):_close_picker()
		return true
	var index:=choices.find(get_viewport().gui_get_focus_owner())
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

func _host_book(rows:VBoxContainer,stand:Dictionary) -> void:
	var turns:=PackedStringArray()
	for server in stand.rotation:
		var who:String="You" if server.id==room.local_id else server.name
		turns.append("%s (%d)"%[who,int(server.turns)])
	_host_line(rows,"Next   "+ " › ".join(turns) if turns else "No servers on duty",GOLD,17)
	if not stand.tables:
		_host_line(rows,"No tables seated",WHITE)
		return
	_host_line(rows,"Table    /    Assigned    /    Greeted by",Color("8de2d2"),15)
	for table in stand.tables:
		var assigned:String="You" if table.serverId==room.local_id else str(table.serverName) if table.serverId else "Unassigned"
		var greet:String="You" if table.greeterId==room.local_id else str(table.greetedBy) if table.greeterId else "Waiting"
		_host_line(rows,"%s   ·   %s   ·   %s"%[table.tableLabel,assigned,greet],WHITE if table.greeterId else GOLD)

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

func _unload() -> void:
	_close_picker()
	game.realtime.send_command("floor.unload",game.current_shift_id,{})

func _take_out(task_id:String,door:Dictionary) -> void:
	_close_picker()
	game.realtime.send_command("floor.unload",game.current_shift_id,{"bagTaskId":task_id,"x":door.x,"y":door.y})

func _prep() -> void:
	_close_picker()
	game.open_portions()

# Map positions are half-metre cells. Match floor-work.near on the server,
# including walls stored on either side of an edge and opaque windows.
func _reachable(target:Vector2,reach:float) -> bool:
	var origin:Vector2=room.motion.position
	var offset:=target-origin
	if offset.length()>reach:return false
	for wall in data.layout.get("walls",[]):
		if wall.openingType in ["door","service-door","arch"]:continue
		var vertical:bool=wall.edge in ["west","east"]
		var distance:=offset.x if vertical else offset.y
		if is_zero_approx(distance):continue
		var edge:=float(wall.x if vertical else wall.y)+float(wall.edge in ["east","south"])
		var t:float=(edge-(origin.x if vertical else origin.y))/distance
		if t<=0. or t>=1.:continue
		var along:float=origin.y+offset.y*t-wall.y if vertical else origin.x+offset.x*t-wall.x
		if along>=0. and along<=1.:return false
	return true

func _in_reach(place:Dictionary) -> bool:
	var p:Vector3=place.point
	return _reachable(Vector2(p.x,p.z)*2.,float(place.get("reach",2.55 if place.key=="tools" else 2.5)))

func station_in_reach(key:String) -> bool:
	return events.any(func(place):return place.key==key and _in_reach(place))

func stove_in_reach(id:String="") -> String:
	for place in events:
		if place.get("applianceId") and (not id or place.applianceId==id) and _in_reach(place):
			return place.applianceId
	return ""

func stove_actions(id:String) -> void:
	for place in events:
		if place.get("applianceId")==id:
			_select(place,false,true)
			return

func _rack(task:Dictionary) -> void:
	_close_picker()
	game.current_task_panel.start_rack(task)

func can_start(t:Dictionary) -> bool:
	if data.get("vitals",{}).get("exhausted"):return false
	var wet:bool=t.context.get("cleanup")=="spills"
	var held=equipment.held.find_key(room.local_id)
	if held and not (wet if held=="mop" else t.context.get("surface")=="floor"):
		game.show_status("Return the "+str(equipment.TOOLS[held]).to_lower()+" to the cleaning station.")
		return false
	if wet and held!="mop":
		game.show_status("Get the mop bucket from the cleaning station.")
		return false
	if t.get("challengeKind")=="sear" and not stove_in_reach().is_empty():return true
	var stop=t.get("stop")
	if stop and not _reachable(Vector2(stop.x,stop.y),float(stop.reach)):
		game.show_status("Walk to "+str(stop.label)+".")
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

func _start(id:String) -> void:
	_close_picker()
	for t in data.tasks:
		if t.id==id and _available(t):
			game.begin_activity(t)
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
			var owner:="Another worker"
			for person in data.get("presences",[]):
				if person.characterId==t.claimedByCharacterId:owner=person.name
			for slot in data.get("kitchen",{}).get("burners",[]):
				if slot.taskId==t.id:owner="%s on burner %d"%[slot.workerName,slot.slot]
			details+=("\n" if details else "")+"In progress   ·   "+owner
		_select({"jobs":[t] if _available(t) else [],"title":title,"key":"ticket","party":"","details":details,
			"pit":t.context.get("cleanup") in ["dishes","trash"]})
		return true
	return false

func _close_picker() -> void:
	actions.clear()
	if is_instance_valid(picker):
		picker.hide()
		picker.queue_free()
		picker=null

func _near() -> Dictionary:
	var selected:Dictionary={}
	var lens:Camera3D=room.iso.lens
	var limit:=.58
	for place in events:
		var point:Vector3=place.point
		var ray:=point-lens.position
		var depth:float=ray.dot(-lens.basis.z)
		if depth<0 or depth>2.25:continue
		var d:=ray.cross(lens.basis.z).length()+depth*.035
		if d<limit and _in_reach(place):
			limit=d
			selected=place
	return selected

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
	return is_instance_valid(picker) or _menu_open() or _dialog_open() or _reviewing()

func _reviewing() -> bool:
	var note=game.get("visit_note")
	return is_instance_valid(note) and note.visible and note.reading.has("taskId")

func _enter_first_person() -> void:
	room.first_person=true
	room.iso.eye_level(true)
	equipment.perspective(room.iso,true)
	var toward:Vector2=room.iso.map_size*.5-room.motion.position*.5
	room.look_yaw=atan2(-toward.x,-toward.y)
	room.look_pitch=-.20
	_eye()
	if not input_blocked():_capture()

func _eye(delta:=0.) -> void:
	if room.get_meta("placing_menus",false):return
	if room.get_meta("overhead_grill",false):return
	var view=room.iso
	var lens:Camera3D=view.lens
	room.visits.hide()
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.fov=73.
	lens.near=.035
	var recovery:=clampf((room.down_until-Time.get_ticks_msec())/650.,0.,1.)
	var point:Vector2=room.motion.eye_point(room.step_time,delta)
	lens.position=Vector3(point.x*.5,1.31-.46*recovery,point.y*.5)
	lens.rotation=Vector3(room.look_pitch,room.look_yaw,0.)
	equipment.update(view,room.local_id)
	if view.actors.has(room.local_id):view.actors[room.local_id].actor.hide()
	for segment in view.walls:segment[0].visible=true
	view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*view.sunlight.basis.z)

func _capture() -> void:
	looking=true
	if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _unlock() -> void:
	looking=false
	if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	_unlock()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		app_active=false
		_unlock()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:app_active=true

func _input(event:InputEvent) -> void:
	if not is_instance_valid(room) or _dialog_open():return
	if event is InputEventKey and event.keycode==KEY_ESCAPE and event.pressed and not event.echo:
		if is_instance_valid(picker):_close_picker()
		elif _reviewing():game.visit_note.dismiss()
		elif is_instance_valid(shift_toggle):
			_unlock()
			shift_toggle.pressed.emit()
		get_viewport().set_input_as_handled()
		return
	if _reviewing():
		var note=game.visit_note
		if event is InputEventKey and _menu_key(event,note.key_choices()):return
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not note.get_global_rect().has_point(event.position):
			note.dismiss()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F:
			if note.action.visible:note.respond()
			else:
				note.dismiss()
				_check("kitchen")
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(picker):
		if event is InputEventKey and _menu_key(event,actions):return
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not picker.get_global_rect().has_point(event.position):
			_close_picker()
			get_viewport().set_input_as_handled()
		return
	if _menu_open() or not looking:return
	if event is InputEventMouseMotion:
		room.look_yaw-=event.relative.x*look_speed
		room.look_pitch=clampf(room.look_pitch-event.relative.y*look_speed,-1.35,1.23)
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		_interact()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		var id:String=room.player_at(size*.5)
		if id:room.player_selected.emit(id,get_global_transform()*(size*.5))
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C:_sheet("duty_character")
			KEY_N:_sheet("server_notepad")
			KEY_E,KEY_F:_interact()
			_:return
	else:return
	get_viewport().set_input_as_handled()

func _interact() -> void:
	if data.get("vitals",{}).get("exhausted"):return
	if focus.has("id"):open_ticket(focus.id)
	elif focus:_select(focus)

func _process(delta:float) -> void:
	if not is_instance_valid(room) or not is_instance_valid(room.iso):return
	# Reconcile from the visible UI every frame. Rejection, timeout, dismissal
	# and success all return control without waiting for another floor click.
	if app_active and _dialog_open():_close_shift_menu()
	var blocked:=input_blocked()
	if blocked:_unlock()
	else:_capture()
	_eye(delta)
	room.status_3d.hide()
	focus={}
	info.hide()
	var vitals:Dictionary=data.get("vitals",{})
	if not blocked and vitals.get("exhausted"):
		var until:=int(vitals.get("recoveryUntil",0))
		if until>0:
			var live=game.get("realtime")
			var now:=Time.get_ticks_msec()+int(live.clock_offset) if is_instance_valid(live) else int(data.serverTime)
			var seconds:=clampi(ceili((until-now)*.001),0,300)
			info.text="Stay still   ·   %s   ·   %d:%02d"%["Walk-in" if vitals.recoverySpot=="walkIn" else "Dumpster pad",seconds/60,seconds%60]
		else:info.text="Rest for 5 min in the walk-in or by the dumpster"
		info.show()
	elif not blocked:
		focus=_near()
		var lens:Camera3D=room.iso.lens
		for key in room.iso.events.targets:
			var obj:Node3D=room.iso.events.props.get(key)
			if not is_instance_valid(obj):continue
			var ray:=obj.position-lens.position
			if ray.length()<2.4 and ray.dot(-lens.basis.z)>0. and ray.cross(lens.basis.z).length()<.26 and _reachable(Vector2(obj.position.x,obj.position.z)*2.,4.5):
				var stop:Dictionary={}
				for ticket in data.tasks:
					if ticket.id==room.iso.events.targets[key] and ticket.get("stop"):stop=ticket.stop
				if stop and not _reachable(Vector2(stop.x,stop.y),float(stop.reach)):continue
				focus={"id":room.iso.events.targets[key],"title":"Inspect","jobs":[]}
				break
		if focus:
			info.text="E   "+str(focus.title)
			info.show()
	var hygiene:Dictionary=data.get("hygiene",{})
	if not blocked and hygiene and not vitals.get("exhausted"):
		var live=game.get("realtime")
		var now_ms:=Time.get_ticks_msec()+int(live.clock_offset) if is_instance_valid(live) else int(data.get("serverTime",0))
		var left:=float(hygiene.washingUntil)-now_ms
		if left>0:
			info.text="Washing hands   ·   %ds"%ceili(left*.001)
			info.show()
		elif hygiene.dirty and focus.get("key","") in ["dish-machine","three-comp-sink","restroom"]:
			info.text="E   "+str(focus.title)+"   ·   Wash hands"
	flash=maxf(0.,flash-delta)
	queue_redraw()

func _draw() -> void:
	if room.get_meta("placing_menus",false):return
	if not is_instance_valid(room) or data.is_empty():return
	if room.get_meta("overhead_grill",false):return
	if looking:
		draw_circle(size*.5,5,INK)
		draw_circle(size*.5,3,GOLD if focus else WHITE)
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
	if _orb_hovered(p):
		draw_style_box(UI.box(INK,Color("4e7380"),13),Rect2(p+Vector2(-76,38),Vector2(152,29)))
		draw_string(UI.font(710),p+Vector2(-76,58),label,HORIZONTAL_ALIGNMENT_CENTER,152,15,WHITE)
	if flash>0 and cost>=1:
		draw_string_outline(f,p+Vector2(-45,-62),"−%d"%roundi(cost),HORIZONTAL_ALIGNMENT_CENTER,90,19,4,INK)
		draw_string(f,p+Vector2(-45,-62),"−%d"%roundi(cost),HORIZONTAL_ALIGNMENT_CENTER,90,19,GOLD)

func _orb_hovered(center:Vector2) -> bool:
	return _menu_open() and app_active and not looking and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE \
		and center.distance_squared_to(get_local_mouse_position())<=52.*52.
