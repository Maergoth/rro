extends AcceptDialog
## Owner and employee view. Only fetch while open, outside the real-time floor stream.
const GOLD=Color("ffc870")
const MINT=Color("83dbb6")
const PAPER=Color("eee9dc")
const GREY=Color("abc4bd")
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
	endpoint="/v1/restaurants/%s/crew"%id
	title="Crew and regional guests"
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color("122a2c")
	panel.set_content_margin_all(16)
	add_theme_stylebox_override("panel",panel)
	exclusive=true
	get_ok_button().text="Back"
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	add_child(box)
	heading.text="Loading the current shift…"
	heading.add_theme_color_override("font_color",GOLD)
	heading.add_theme_font_size_override("font_size",21)
	box.add_child(heading)
	box.add_child(caption)
	goal.add_theme_color_override("font_color",GOLD)
	goal.clip_text=true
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
	tip.text="Service reviews, furnishings, cleanliness and the property affect the draw.\nEach arrival uses the same regional pool. Player visits are separate."
	tip.add_theme_color_override("font_color",GREY)
	box.add_child(tip)
	visibility_changed.connect(func():
		if not visible:queue_free())
	popup_centered_clamped(Vector2i(874,638),.94)
	add_child(timer)
	timer.wait_time=5
	timer.timeout.connect(refresh)
	timer.start()
	refresh()

func refresh() -> void:
	if busy or not visible:return
	busy=true
	http.get_json(endpoint,func(ok: bool,data: Dictionary,_code: int):
		busy=false
		if ok:display(data)
		else:heading.text="Could not load this crew. Check your employment.")

func row(values: Array,color:=PAPER) -> void:
	for i in 3:
		var l:=Label.new()
		l.text=str(values[i])
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x=150 if i==0 else 204
		l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color",color)
		grid.add_child(l)

func display(data: Dictionary) -> void:
	for ch in grid.get_children():
		grid.remove_child(ch)
		ch.queue_free()
	heading.text="%s    ·    %s"%[data.name,"Now serving" if data.open else "Between shifts"]
	caption.text="%d of %d regional guests left    ·    %d seated here this wave    ·    Resets in %d:%02d"%[data.remaining,data.budget,data.covers,floori(data.seconds/60.),int(data.seconds)%60]
	var progress: Dictionary=data.challenge
	var last=progress.record
	goal.visible=last!=null
	if last!=null:
		var match_label: String="Beat" if last.won==null else ("Cleared" if last.won else "Missed")
		var gate: String="%d of 3 wins to unlock paid challenges"%progress.wins if progress.protected else "Paid challenges unlocked"
		goal.text="%s %s   ·   %d jobs, %d+ quality, 1 review   ·   %s"%[match_label,last.name,last.needed,last.quality,gate]
		goal.tooltip_text=goal.text
	row(["Duty","Regular team","On shift"],MINT)
	for r in data.roles:
		var players: String=", ".join(r.working)
		var npc:int=int(r.capacity)-r.working.size()
		if npc>0:players+=("  +  " if players else "")+str(npc)+(" open" if players else " NPC")
		row([r.label,", ".join(r.team) if r.team else "—",players if data.open else "Closed"])
	row(["Open restaurants","Arrivals this wave","Current draw"],MINT)
	for place in data.rivals:
		row([place.name,int(place.covers),"%.1f%%"%place.share+("   ·   Full" if place.full else "")],GOLD if place.home else PAPER)
