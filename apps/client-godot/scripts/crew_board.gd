extends AcceptDialog
## Owner and employee view. Only fetch while open, outside the real-time floor stream.
const GOLD=Color("ffc870")
const MINT=Color("83dbb6")
const PAPER=Color("eee9dc")
const GREY=Color("abc4bd")
const Face=preload("res://scripts/crew_face.gd")
var house:String
var roles:Array=[]
var rivals:Array=[]
var serving:=false
var templates:Dictionary={}
var pending:Array[Face]=[]
var gear:Face.Gear
var grid:=GridContainer.new()
var heading:=Label.new()
var caption:=Label.new()
var goal:=Label.new()
var timer:=Timer.new()
var endpoint: String
var http
var busy:=false

func open_board(api,id: String) -> void:
	http=api
	house=id
	endpoint="/v1/restaurants/%s/crew"%id
	set_process(false)
	title="Crew and regional guests"
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color("122a2c")
	panel.set_content_margin_all(16)
	add_theme_stylebox_override("panel",panel)
	exclusive=true
	# Fit the screen before laying out the wrapping caption and role rows.
	# Their minimum width can otherwise collapse to the single Back button.
	wrap_controls=false
	get_ok_button().text="Back"
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	add_child(box)
	heading.text="Loading the current shift…"
	heading.clip_text=true
	heading.mouse_filter=Control.MOUSE_FILTER_PASS
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_theme_color_override("font_color",GOLD)
	heading.add_theme_font_size_override("font_size",21)
	box.add_child(heading)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(caption)
	goal.add_theme_color_override("font_color",GOLD)
	goal.clip_text=true
	goal.mouse_filter=Control.MOUSE_FILTER_PASS
	goal.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	goal.hide()
	box.add_child(goal)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	grid.columns=3
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",9)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var tip:=Label.new()
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip.text="Hover over a portrait for a name. Gold rings mark NPCs and mint rings mark players.\nRegional arrivals depend on reviews, furnishings, cleanliness and the property."
	tip.add_theme_color_override("font_color",GREY)
	box.add_child(tip)
	visibility_changed.connect(func():
		if not visible:queue_free())
	get_parent().get_viewport().size_changed.connect(_fit)
	_fit()
	popup_centered(min_size)
	_fit()
	add_child(timer)
	timer.wait_time=5
	timer.timeout.connect(refresh)
	timer.start()
	refresh()

func _fit() -> void:
	var area:=Vector2i(get_parent().get_viewport().get_visible_rect().size)
	min_size=Vector2i(874,638).min((area-Vector2i(24,60)).max(Vector2i.ONE))
	size=min_size
	if visible and is_embedded():position=(area-size)/2+Vector2i(0,14)

func refresh() -> void:
	if busy or not visible:return
	busy=true
	http.get_json(endpoint,func(ok: bool,data: Dictionary,_code: int):
		if not is_instance_valid(self) or not visible:return
		busy=false
		if ok:display(data)
		else:heading.text="Could not load this crew. Check your employment.")

func row(values: Array,color:=PAPER) -> void:
	for i in 3:
		if values[i] is Control:
			grid.add_child(values[i])
			continue
		var l:=Label.new()
		l.text=str(values[i])
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x=150 if i==0 else 204
		l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color",color)
		grid.add_child(l)

func _lineup(role:Dictionary):
	if not serving:return "Closed"
	# Compatibility with old servers that only identify players. Do not
	# invent faces or guess that every empty slot has a worker.
	if not role.has("faces"):return ", ".join(role.working) if role.working else "—"
	var strip:=HFlowContainer.new()
	strip.custom_minimum_size.x=204
	strip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for person in role.faces:
		var badge:=Face.new()
		badge.setup(house,person)
		strip.add_child(badge)
		pending.append(badge)
	if role.vacancies or role.faces.is_empty():
		var openings:=Label.new()
		openings.add_theme_color_override("font_color",GREY)
		openings.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		openings.text="%d open"%role.vacancies if role.vacancies else "Reassigned"
		strip.add_child(openings)
	return strip

func _process(_delta:float) -> void:
	if not visible or pending.is_empty():
		set_process(false)
		return
	var badge:Face=pending.pop_front()
	if not badge.person.npc and not gear:gear=Face.Gear.new()
	badge.develop(templates,gear)
	if pending.is_empty():set_process(false)

func _trim(keep:int) -> void:
	while grid.get_child_count()>keep:
		var ch:=grid.get_child(-1)
		grid.remove_child(ch)
		ch.queue_free()

func display(data: Dictionary) -> void:
	heading.text="%s    ·    %s"%[data.name,"Now serving" if data.open else "Between shifts"]
	heading.tooltip_text=heading.text
	caption.text="%d of %d regional guests left    ·    %d seated here this wave    ·    Resets in %d:%02d"%[data.remaining,data.budget,data.covers,floori(data.seconds/60.),int(data.seconds)%60]
	var progress: Dictionary=data.challenge
	var last=progress.record
	goal.visible=last!=null
	if last!=null:
		var match_label: String="Beat" if last.won==null else ("Cleared" if last.won else "Missed")
		var gate: String="%d of 3 wins to unlock paid challenges"%progress.wins if progress.protected else "Paid challenges unlocked"
		goal.text="%s %s   ·   %d jobs, %d+ quality, 1 review   ·   %s"%[match_label,last.name,last.needed,last.quality,gate]
		goal.tooltip_text=goal.text
	# A changing regional pool must not invalidate portraits or their tooltips.
	if serving!=data.open or roles!=data.roles or grid.get_child_count()==0:
		pending.clear()
		_trim(0)
		serving=data.open
		roles=data.roles.duplicate(true)
		row(["Duty","Regular team","On shift"],MINT)
		for r in roles:row([r.label,", ".join(r.team) if r.team else "—",_lineup(r)])
		row(["Open restaurants","Arrivals this wave","Current draw"],MINT)
		set_process(not pending.is_empty())
	elif rivals==data.rivals:return
	_trim((roles.size()+2)*3)
	rivals=data.rivals.duplicate(true)
	for place in data.rivals:
		row([place.name,int(place.covers),"%.1f%%"%place.share+("   ·   Full" if place.full else "")],GOLD if place.home else PAPER)
