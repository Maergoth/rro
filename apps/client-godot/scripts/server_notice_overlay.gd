extends CanvasLayer
## Visible across the entire game, including menus and physical work stations.
signal restart_complete
var root:Control
var restart_panel:PanelContainer
var restart_title:Label
var restart_detail:Label
var announcement_panel:PanelContainer
var announcement_text:Label
var pending:Array=[]
var seen:Dictionary={}
var shown_until:=0
var deadline:=0
var restart_id:=""
var reason:=""
var last_seconds:=-1
var was_waiting:=false

func _ready() -> void:
	layer=18
	root=Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var stack:=VBoxContainer.new()
	root.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	stack.offset_left=-330
	stack.offset_right=330
	stack.offset_top=18
	stack.offset_bottom=18
	stack.grow_vertical=Control.GROW_DIRECTION_END
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",8)
	restart_panel=_panel(stack,Color("e9b860"))
	var restart_box:=VBoxContainer.new()
	restart_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	restart_panel.add_child(restart_box)
	restart_title=_label(restart_box,25,Color("ffe3ac"))
	restart_detail=_label(restart_box,17,Color("f4f4ed"))
	announcement_panel=_panel(stack,Color("8edac4"))
	var announcement_box:=VBoxContainer.new()
	announcement_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	announcement_panel.add_child(announcement_box)
	_label(announcement_box,15,Color("8edac4")).text="SERVER ANNOUNCEMENT"
	announcement_text=_label(announcement_box,20,Color("f4f4ed"))
	restart_panel.hide()
	announcement_panel.hide()
	set_process(false)

func _panel(parent:Control,accent:Color) -> PanelContainer:
	var p:=PanelContainer.new()
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size.x=660
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("10293aef")
	style.border_color=accent
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left=18;style.content_margin_right=18
	style.content_margin_top=10;style.content_margin_bottom=10
	p.add_theme_stylebox_override("panel",style)
	parent.add_child(p)
	return p

func _label(parent:Control,size:int,color:Color) -> Label:
	var label:=Label.new()
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func receive(state:Dictionary) -> void:
	if not state.has("serverTime"):return
	var server_time:=int(state.serverTime)
	for a in state.get("announcements",[]):
		var id:=str(a.get("id",""))
		if id.is_empty() or seen.has(id) or int(a.get("expires",0))<=server_time:continue
		seen[id]=true
		pending.append(str(a.get("message","")))
	while seen.size()>128:seen.erase(seen.keys()[0])
	while pending.size()>12:pending.pop_front()
	var restart=state.get("restart")
	if restart is Dictionary:
		var id:=str(restart.id)
		if id!=restart_id:
			restart_id=id
			last_seconds=-1
			was_waiting=false
		reason=str(restart.reason)
		deadline=Time.get_ticks_msec()+maxi(0,int(restart.deadline)-server_time)
		restart_panel.show()
	elif not restart_id.is_empty():
		var completed:=was_waiting or Time.get_ticks_msec()>=deadline
		restart_id=""
		restart_panel.hide()
		pending.push_front("Server is back online." if completed else "Server restart cancelled.")
		if completed:restart_complete.emit()
		was_waiting=false
	if not pending.is_empty() and not announcement_panel.visible:_next()
	set_process(restart_panel.visible or announcement_panel.visible)

func _next() -> void:
	if pending.is_empty():announcement_panel.hide();return
	announcement_text.text=pending.pop_front()
	shown_until=Time.get_ticks_msec()+10000
	announcement_panel.show()

func _process(_delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if restart_panel.visible:
		var seconds:=maxi(0,ceili(float(deadline-now)/1000.0))
		if seconds!=last_seconds:
			last_seconds=seconds
			if seconds>0:
				restart_title.text="SERVER RESTART  ·  %d:%02d"%[floori(seconds/60.0),seconds%60]
				restart_detail.text=reason+"  ·  Finish your activity and save your notes."
			else:
				was_waiting=true
				restart_title.text="SERVER RESTARTING"
				restart_detail.text="Waiting for the world to come back online…"
	if announcement_panel.visible and now>=shown_until:_next()
	if not restart_panel.visible and not announcement_panel.visible:set_process(false)

func clear() -> void:
	pending.clear();seen.clear();restart_id="";was_waiting=false
	restart_panel.hide();announcement_panel.hide();set_process(false)
