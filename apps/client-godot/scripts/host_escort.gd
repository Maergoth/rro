extends Control
## One host, one party. The diners' actual place settings define the reach
## targets. Only the paper and guests signal timing and accuracy.
const UI=preload("res://scripts/atlas_ui.gd")
const HostFloor=preload("res://scripts/host_floor.gd")
const HostRequest=preload("res://scripts/host_request.gd")
const SectionColors=preload("res://scripts/section_colors.gd")
const INK:=Color("102c39")
const GOLD:=Color("f3c779")
const BOOK:=Color("084447")
const HANDLE:=Rect2(731,752,138,130)
var activity
var room
var view
var plan:Dictionary
var party:String
var choices:Array=[]
var chart:Control
var floors:HBoxContainer
var level:=0
var occluders:Array[Node3D]=[]
var table_buttons:={}
var last_chart_table:=""
var highlight:=[]
var labels:={}
var floor_rows:={}
var stand:=Vector2.ZERO
var served:Dictionary={}
var keys:={}
var targets:Array=[]
var surfaces:Dictionary={}
var drag:=false
var mouse:=Vector2.ZERO
var home:={}
var elapsed:=0.
var ahead:=false
var closed:=false
var exit_button:Button
var easing:=.38
var submitted:=false
var request:HostRequest

func setup(window,task:Dictionary) -> void:
	activity=window
	room=activity.game.current_floor
	view=room.iso
	plan=task.challenge.seating
	party=task.partyId
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	exit_button=UI.button(self,Rect2(1392,88,164,47),"Step away",activity.return_ticket,17)
	UI.skin(exit_button,INK,INK,BOOK,20)
	var escort:Dictionary=task.context.get("escort",{})
	if not escort:
		if plan.get("question") and int(plan.question.until)>activity._server_time():
			request=HostRequest.new()
			request.setup(self,plan,func(index:int):_send("answer",{"choice":index}))
			return
		_choose_table()
		return
	if not escort.has("sittingAt") and plan.get("move"):
		request=HostRequest.new()
		request.setup(self,plan,_move)
		return
	_begin_menus(escort)

func _clear_request() -> void:
	if not is_instance_valid(request):return
	request.hide()
	request.queue_free()
	request=null

func _move(index:int) -> void:
	if index==0:
		_send("move",{"tableCode":plan.move.code})
	else:
		_clear_request()
		_begin_menus(activity.last_seen.context.escort)

func _begin_menus(escort:Dictionary) -> void:
	# Authoritative drops are restored from the party's seat props once the table loads.
	var camera:Camera3D=view.lens
	home={"pose":camera.global_transform,"near":camera.near,"fov":camera.fov,"high":view.interiors.high.visible}
	room.set_meta("placing_menus",true)
	tree_exiting.connect(restore)
	if not escort.has("sittingAt"):_send("seat")
	else:ahead=true

func _choose_table() -> void:
	_clear_request()
	var options:Array=plan.get("choices",[])
	if not options:options=[plan]
	var panel:=Panel.new()
	var rows:=mini(7,options.size())
	var height:=maxf(442.,96.+rows*62.)
	panel.add_theme_stylebox_override("panel",UI.box(Color("102c39f5"),Color("416574"),21,1))
	UI.place(self,panel,Rect2(370,(900.-height)*.5,860,height))
	chart=Control.new()
	chart.gui_input.connect(_chart_input)
	UI.place(panel,chart,Rect2(411,20,429,height-40.))
	chart.draw.connect(_floor_chart)
	var count:=1+int(activity.game.latest_snapshot.layout.get("site",{}).get("upper",[]).size())
	floors=HostFloor.floor_tabs(chart,count,_show_floor)
	HostFloor.mark_floor(floors,level)
	for obj in activity.game.latest_snapshot.layout.objects:
		if obj.definitionId=="host-stand" and view.placed.has(obj.id):
			var p:Vector3=view.placed[obj.id].position
			stand=Vector2(p.x,p.z)
	UI.text(panel,Rect2(26,10,222,54),"Party of %d"%int(plan.guests),24,GOLD,820)
	var list:=ScrollContainer.new()
	UI.place(panel,list,Rect2(19,72,390,rows*62))
	var rows_box:=VBoxContainer.new()
	rows_box.add_theme_constant_override("separation",6)
	list.add_child(rows_box)
	for choice in options:
		var label:="%s   ·   %d seats"%[choice.table,int(choice.capacity)]
		if choice.get("dirty"):label+="   ·   Dirty"
		var button:=Button.new()
		rows_box.add_child(button)
		button.custom_minimum_size=Vector2(362,56)
		button.text=label
		button.set_meta("caption",label)
		button.add_theme_font_override("font",UI.font(700))
		button.add_theme_font_size_override("font_size",19)
		UI.skin(button,BOOK,Color("377579"),Color("116b6f"),12)
		var members:Array=choice.get("members",[])
		if not members and choice.get("object"):members=[{"tableObjectId":choice.object,"label":choice.table}]
		var group:=[]
		for member in members:
			labels[member.tableObjectId]=member.label
			group.append(member.tableObjectId)
		if floors and group and view.diners.tables.has(group[0]):
			var number:=1+roundi(view.diners.tables[group[0]].model.position.y/3.)
			button.set_meta("caption","F%d   ·   %s"%[number,label])
			button.text=button.get_meta("caption")
			button.add_theme_font_size_override("font_size",17)
		button.focus_entered.connect(_mark.bind(group))
		button.mouse_entered.connect(_mark.bind(group))
		button.mouse_exited.connect(_focus_choice)
		button.set_meta("group",group)
		button.pressed.connect(_lead.bind(choice.get("code",0)))
		choices.append(button)
	if plan.get("canDecline"):
		var decline:Button=activity.add_turn_away(panel,Rect2(250,16,131,42))
		decline.focus_entered.connect(_mark.bind([]))
		choices.append(decline)
	refresh_floor()
	choices.front().grab_focus()

# A second host may mark a table while this party is choosing. Keep the
# original choice codes and focus so an advisory mark never cancels a lead.
func refresh_floor() -> void:
	if not is_instance_valid(chart) or submitted:return
	var updated:={}
	for row in activity.game.latest_snapshot.get("hostStand",{}).get("floorTables",[]):
		updated[row.tableObjectId]=row
	if updated==floor_rows:return
	floor_rows=updated
	for button in choices:
		if not button.has_meta("group"):continue
		var group:Array=button.get_meta("group")
		var blocked:=group.any(func(id):return floor_rows.get(id,{}).get("blocked",false))
		var caption:String=button.get_meta("caption")
		button.text=caption+("   ·   Blocked" if blocked else "")
		var font:Font=button.get_theme_font("font")
		button.add_theme_font_size_override("font_size",17 if font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x>340 else 19)
		var hints:=PackedStringArray()
		for id in group:
			var row:Dictionary=floor_rows.get(id,{})
			if row:hints.append("%s   ·   %s%s"%[row.label,row.get("serverName") if row.get("serverName") else "Unassigned","   ·   Blocked" if row.get("blocked") else ""])
		button.tooltip_text="\n".join(hints)
	chart.queue_redraw()

func _focus_choice() -> void:
	var current:=get_viewport().gui_get_focus_owner()
	if current in choices:_mark(current.get_meta("group",[]))

func _show_floor(index:int) -> void:
	level=index
	table_buttons.clear()
	HostFloor.mark_floor(floors,index)
	chart.queue_redraw()

func _mark(group:Array) -> void:
	highlight=group
	if floors and group and view.diners.tables.has(group[0]):
		_show_floor(roundi(view.diners.tables[group[0]].model.position.y/3.))
	chart.queue_redraw()

func _chart_input(event:InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:return
	# On a dense plan, the padding around nearby tables can overlap.
	# Pick the closest center so the table under the pointer always wins.
	var table:=""
	var distance:=INF
	for key in table_buttons:
		var rect:Rect2=table_buttons[key]
		if not rect.has_point(event.position):continue
		var d:=rect.get_center().distance_squared_to(event.position)
		if d<distance:
			distance=d
			table=key
	if not table:return
	var matches:=choices.filter(func(button):return table in button.get_meta("group",[]))
	if not matches:return
	chart.accept_event()
	# Cycle combined options here. Confirm the highlighted choice in the list.
	if matches.size()==1:
		last_chart_table=""
		matches.front().pressed.emit()
	else:
		var index:=matches.find(get_viewport().gui_get_focus_owner()) if table==last_chart_table else -1
		last_chart_table=table
		matches[(index+1)%matches.size()].grab_focus()

func _floor_chart() -> void:
	table_buttons.clear()
	# The same room coordinates used by the diners. Keep occupied tables
	# visible as landmarks without giving away the state of every table.
	chart.draw_style_box(UI.box(Color("0c222c"),Color("315260"),16,1),Rect2(Vector2.ZERO,chart.size))
	var landmarks:={}
	if not level:landmarks[stand]="Stand"
	for flight in activity.game.latest_snapshot.layout.get("site",{}).get("stairs",[]):
		if int(flight.level) in [level,level-1]:
			landmarks[Vector2(flight.x+1.5,flight.y+4.)*.5]="Up" if int(flight.level)==level else "Down"
	var area:=Rect2(landmarks.keys()[0] if landmarks else stand,Vector2.ZERO)
	for point in landmarks:area=area.expand(point)
	var points:={}
	for key in view.diners.tables:
		var p:Vector3=view.diners.tables[key].model.position
		if roundi(p.y/3.)!=level:continue
		if view.diners.tables[key].entry.get("counter",false):
			p+=view.diners.tables[key].model.basis.x*view.diners.tables[key].entry.seats[0].x*.5
		points[key]=Vector2(p.x,p.z)
		area=area.expand(points[key])
	var header:=40. if floors else 0.
	var scale_factor:=minf((chart.size.x-92.)/maxf(.1,area.size.x),(chart.size.y-header-106.)/maxf(.1,area.size.y))
	var center:=(chart.size+Vector2.DOWN*header)*.5-area.get_center()*scale_factor
	var f:=UI.font(740)
	var width:=clampf(scale_factor*1.2,30.,56.)
	for key in points:
		var selected:bool=key in highlight
		var spot:Vector2=center+points[key]*scale_factor
		var counter:bool=view.diners.tables[key].entry.get("counter",false)
		var box:=Vector2(minf(width,scale_factor*.73),minf(34.,scale_factor*.73)) if counter else Vector2(width,34)
		var table:=Rect2(spot-box*.5,box)
		var row:Dictionary=floor_rows.get(key,{})
		var color:=SectionColors.section_color(int(row.get("sectionIndex",-1)))
		var fill:=color if labels.has(key) else color.darkened(.69)
		var seats:Array=view.diners.tables[key].entry.seats
		var model:Node3D=view.diners.tables[key].model
		for seat in seats:
			var delta:Vector3=model.basis*view.library.hip(seat)
			var chair:=Vector2(delta.x,delta.z)*minf(scale_factor,46.)
			chart.draw_circle(spot+chair,4.5,fill)
		if selected:chart.draw_style_box(UI.box(INK,GOLD,11,3),table.grow(5.))
		chart.draw_style_box(UI.box(fill,Color.TRANSPARENT,8),table)
		if labels.has(key):
			table_buttons[key]=table.grow(6.)
			chart.draw_string(f,table.position+Vector2(0,box.y*.5+5),labels[key],HORIZONTAL_ALIGNMENT_CENTER,box.x,mini(15,floori(box.x*.48)),INK)
		if row.get("blocked"):
			HostFloor.draw_marker(chart,Vector2(table.end.x,table.position.y),HostFloor.State.BLOCKED,6.)
	for point:Vector2 in landmarks:
		var desk:=center+point*scale_factor
		chart.draw_circle(desk,6,GOLD)
		chart.draw_string(f,desk+Vector2(-40,24),landmarks[point],HORIZONTAL_ALIGNMENT_CENTER,80,14,GOLD)

func _lead(code:int) -> void:
	if submitted:return
	submitted=true
	if is_instance_valid(activity.turn_away):activity.turn_away.disabled=true
	_send("lead",{"tableCode":code})

func _send(stage:String,extra:Dictionary={}) -> void:
	var game=activity.game
	var payload:={"taskId":activity.task_id,"phase":activity.phase,"escort":stage}
	payload.merge(extra)
	activity.waiting=true
	activity.command=game.realtime.send_command("task.action",game.current_shift_id,payload)
	keys[activity.command]=true

func receipt(key:String,data:Dictionary) -> void:
	keys.erase(key)
	if closed:return
	if data.get("answered"):
		activity.waiting=false
		if is_instance_valid(request):request.answer(data,_choose_table)
	elif data.get("moveUnavailable"):
		_clear_request()
		activity.game.show_status("That table is no longer available. The guests will stay here.")
		_begin_menus(activity.last_seen.context.escort)
	elif data.get("leading"):
		if data.get("moved"):activity.game.show_status("Lead the guests to %s, then hand out menus."%data.table)
		activity.close()
	elif data.get("seatingNow"):
		ahead=true
		activity.waiting=false
	elif data.get("completed"):
		activity.finished=true
		closed=true
		exit_button.hide()
		drag=false
		queue_redraw()
		restore()
		activity.continue_button=UI.button(self,Rect2(711,764,178,59),"Continue   E",activity.dismiss_result,18)
		UI.skin(activity.continue_button,BOOK,BOOK,Color("007c84"),24)

func _locate() -> bool:
	if targets.size()==int(plan.guests):return true
	targets.clear()
	surfaces.clear()
	for i in int(plan.guests):
		var g:Dictionary=view.diners.guests.get(party+"/"+str(i),{})
		if not g or not is_instance_valid(g.plate):return false
		targets.append(g)
		# Keep drops on the wood, including unoccupied places on a four-top.
		var booking:Dictionary=view.diners.tables[g.table]
		var model:Node3D=booking.model
		var center:=Vector2(model.position.x,model.position.z)
		var point:=Vector2(g.plate.position.x,g.plate.position.z)
		var radius:Vector2=(point-center).abs()+Vector2(.115,.115)
		radius=radius.max(Vector2(.28,.28))
		if booking.entry.has("top_radius"):
			radius=Vector2.ONE*booking.entry.top_radius
		elif booking.entry.get("counter",false):
			var shifted:=model.transform*Vector3(0,0,.22)
			center=Vector2(shifted.x,shifted.z)
			radius=Vector2(booking.entry.max[0],.28).rotated(-model.rotation.y).abs()
		elif booking.entry.id=="banquette":
			var shifted:=model.transform*Vector3(0,0,.06)
			center=Vector2(shifted.x,shifted.z)
			radius=Vector2(1.14*model.scale.x,.29*model.scale.z).rotated(-model.rotation.y).abs()
		var bounds:=Rect2(center-radius,radius*2.)
		surfaces[g.table]=surfaces[g.table].merge(bounds) if surfaces.has(g.table) else bounds
		for drop_data in activity.last_seen.context.get("escort",{}).get("menus",[]):
			if int(drop_data.seat)==i:served[i]=point+Vector2(drop_data.x,drop_data.z)*.001
	return true

func _hide(node:Node3D) -> void:
	if not is_instance_valid(node) or not node.visible:return
	if not occluders.has(node):occluders.append(node)
	node.hide()

func _process(delta:float) -> void:
	if is_instance_valid(request) and not closed:
		request.update_time(activity._server_time())
		return
	if not home or not ahead or closed:return
	if not is_instance_valid(view):return
	if not _locate():return
	var bounds:Rect2=surfaces.values()[0]
	for surface in surfaces.values():bounds=bounds.merge(surface)
	var center:Vector2=bounds.get_center()
	var camera:Camera3D=view.lens
	var wide:=bounds.size.x>=bounds.size.y
	var right:=Vector3.RIGHT if wide else Vector3.BACK
	var above:=Basis(right,Vector3.UP.cross(right),Vector3.UP)
	var span:Vector2=bounds.size if wide else Vector2(bounds.size.y,bounds.size.x)
	var aspect:float=view.size.x/maxf(1.,view.size.y)
	var distance:=maxf(span.y+1.48,(span.x+1.55)/aspect)/(2.*tan(deg_to_rad(23.)))
	var pose:=Transform3D(above,Vector3(center.x,targets[0].plate.position.y+.005+distance,center.y)+above.y*.06)
	elapsed+=delta
	var t:=smoothstep(0.,easing,elapsed)
	if not occluders:preload("res://scripts/grill_camera.gd").clear_overhead(view,targets[0].plate.global_position,_hide)
	camera.global_transform=home.pose.interpolate_with(view.room.global_transform*pose,t)
	camera.near=lerpf(home.near,maxf(.05,distance-1.23),t)
	camera.fov=lerpf(home.fov,46.,t)
	if elapsed-delta<easing:queue_redraw()

func restore() -> void:
	if not home:return
	for node in occluders:
		if is_instance_valid(node):node.show()
	occluders.clear()
	if is_instance_valid(view):
		view.lens.global_transform=home.pose
		view.lens.near=home.near
		view.lens.fov=home.fov
		view.interiors.high.visible=home.high
	if is_instance_valid(room):room.remove_meta("placing_menus")
	home.clear()

func _input(event:InputEvent) -> void:
	if closed or not is_visible_in_tree():return
	if is_instance_valid(request):
		if event is InputEventKey:request.key(event,room.floor_hud)
		return
	if choices and event is InputEventKey:
		if get_viewport().gui_get_focus_owner() is TextEdit:return
		room.floor_hud._menu_key(event,choices)
		return
	if elapsed<easing or submitted:return
	if event is InputEventMouse:event=make_input_local(event)
	if event is InputEventMouseMotion and drag:
		mouse=event.position
		queue_redraw()
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		mouse=event.position
		if event.pressed and HANDLE.has_point(mouse):drag=true
		elif not event.pressed and drag:
			drag=false
			drop(mouse)
		else:return
		queue_redraw()
		get_viewport().set_input_as_handled()

func drop(point:Vector2) -> void:
	if submitted or not ahead or elapsed<easing or not _locate():return
	var relative:Transform2D=view.get_global_transform_with_canvas().affine_inverse()*get_global_transform_with_canvas()
	var pixel:Vector2=(relative*point)/view.size*Vector2(view.viewport_3d.size)
	var lens:Camera3D=view.lens
	var hit=Plane(Vector3.UP,targets[0].plate.global_position.y+.013).intersects_ray(lens.project_ray_origin(pixel),lens.project_ray_normal(pixel))
	if hit==null:return
	hit=view.room.to_local(hit)
	var spot:=Vector2(hit.x,hit.z)
	var on_top:=false
	for table in surfaces:
		var surface:Rect2=surfaces[table]
		if not surface.has_point(spot):continue
		if view.diners.tables[table].entry.get("round_top",false) and surface.get_center().distance_to(spot)>surface.size.x*.5:continue
		on_top=true
		break
	if not on_top:return
	var best:=-1
	var gap:=INF
	var offset:=Vector2.ZERO
	for i in targets.size():
		if served.has(i):continue
		var pos:Vector3=targets[i].plate.position
		var difference:=spot-Vector2(pos.x,pos.z)
		if difference.length_squared()<gap:
			best=i
			gap=difference.length_squared()
			offset=difference
	if best<0:return
	var g:Dictionary=targets[best]
	var x:=roundi(offset.x*1000.)
	var z:=roundi(offset.y*1000.)
	var height:=0
	for seat in served:
		if served[seat].distance_to(spot)<.19:height+=1
	g.paper.place_menu({"x":x,"z":z,"stack":height})
	served[best]=spot
	submitted=served.size()==int(plan.guests)
	exit_button.disabled=submitted
	activity.release.disabled=submitted
	_send("menu",{"inputs":[best,x,z,g.sit>=.93]})
	queue_redraw()

func _cover(pos:Vector2,amount:float) -> void:
	draw_set_transform(pos,0,Vector2.ONE*amount)
	draw_style_box(UI.box(Color("031a2580"),Color.TRANSPARENT,7),Rect2(-43,-52,97,119))
	draw_style_box(UI.box(BOOK,Color("1f6766"),6,2),Rect2(-48,-60,96,120))
	draw_rect(Rect2(-40,-52,80,104),GOLD,false,1.4)
	draw_string(UI.font(820,true),Vector2(-40,6),"MENU",HORIZONTAL_ALIGNMENT_CENTER,80,18,GOLD)
	for y in [-24.,24.]:
		draw_line(Vector2(-16,y),Vector2(16,y),GOLD,1.2)
		draw_circle(Vector2(0,y),3,GOLD)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if closed or elapsed<easing:return
	var count:=int(plan.guests)-served.size()-int(drag)
	for i in range(mini(count,5)-1,-1,-1):_cover(HANDLE.get_center()+Vector2(i*3.,i*3.),.95)
	if drag:_cover(mouse,.8)
