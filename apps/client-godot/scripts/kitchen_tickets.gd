extends Panel
## Paginated kitchen display shared by the cook line, prep and the pass.
## A button holds a task id, never its position in the live queue.
signal picked(id:String)
const UI=preload("res://scripts/atlas_ui.gd")
const PAPER:=Color("fffcf4")
const INK:=Color("172f3d")
const SUB:=Color("465f69")
const ADD:=Color("12649e")
const OMIT:=Color("ac3f38")
const GAP:=10.
const HEADER:=68.
const PAD:=12.
const LINE:=21.
var choices:Array[Button]=[]
var buttons:Dictionary={}
var pages:Array=[]
var page:=0
var columns:=1
var column_width:=0.
var cards:=Control.new()
var previous:Button
var forward:Button
var index_label:Label
var styles:=[]
var available:Dictionary={}
var current:=""
var offset:=0
var signature:Variant
var seen:={}
var last_clock:=-1
var body:=UI.font(650)
var bold:=UI.font(820)

func _ready() -> void:
	add_theme_stylebox_override("panel",UI.box(Color("102d3cfa"),Color("426371"),15))
	add_child(cards)
	previous=UI.button(self,Rect2(),"‹",_page.bind(-1),26)
	forward=UI.button(self,Rect2(),"›",_page.bind(1),26)
	index_label=UI.text(self,Rect2(),"",16,Color("dbeae8"),740,HORIZONTAL_ALIGNMENT_CENTER)
	for b in [previous,forward]:UI.skin(b,Color("1c495b"),Color("416574"),Color("256579"),9)
	set_process(false)

static func timer(ms:int) -> String:
	var secs:=ceili(absf(ms)*.001)
	return "%d:%02d"%[floori(secs/60.),secs%60]

static func for_pass(tickets:Array,allowed:Dictionary) -> Array:
	# Keep the course deadline and whole-table readiness. A single finished
	# seat should never turn the header to Send while the rest are cooking.
	var result:=[]
	for ticket in tickets:
		var items:Array=ticket.items.filter(func(item):return item.stage in ["plate","pass"] and allowed.has(item.taskId))
		if items.is_empty():continue
		var row:Dictionary=ticket.duplicate()
		row.items=items
		result.append(row)
	return result

static func urgency(ticket:Dictionary,now:int) -> Color:
	if ticket.get("recook"):return Color("ff8975")
	var portion:=clampf((now-float(ticket.orderedAt))/maxf(1.,ticket.dueAt-ticket.orderedAt),0.,1.)
	var mint:=Color("8edab3")
	var honey:=Color("ffcf78")
	var coral:=Color("ff8975")
	if portion<.55:return mint
	if portion<.85:return mint.lerp(honey,(portion-.55)/.3)
	return honey.lerp(coral,(portion-.85)/.15)

static func pulse(ticket:Dictionary,now:int,acknowledged:bool) -> float:
	if ticket.get("recook") or ticket.ready or now>=ticket.dueAt:return .5+.5*sin(now*.006)
	if ticket.started or acknowledged:return 0.
	return .5+.5*sin(now*.0035)

func _process(_delta:float) -> void:
	# Only visible ticket headers animate. Timers use server time.
	var now:=Time.get_ticks_msec()+offset
	var frame:=floori(now*.02)
	if frame==last_clock:return
	last_clock=frame
	for entry in styles:
		var t:Dictionary=entry.ticket
		var remaining:int=t.dueAt-now
		var tint:=urgency(t,now)
		var wave:=pulse(t,now,seen.has(t.id))
		var style:StyleBoxFlat=entry.style
		style.bg_color=tint.lerp(Color.WHITE,wave*.18)
		style.shadow_color=Color(tint,.46*wave)
		var clock:Label=entry.clock
		clock.text="NOW" if t.get("recook") else timer(remaining)
		entry.progress.size.x=(column_width-2.)*clampf(1.-remaining/maxf(1.,t.dueAt-t.orderedAt),0.,1.)
		entry.status.text="Send" if t.ready else "" if t.get("recook") else "Late" if remaining<0 else "Left"

func _wrap(lines:Array,caption:String,tint:Color,primary:=false) -> void:
	var text:=caption.strip_edges()
	if text.is_empty():return
	var width:=column_width-51.
	var face:=bold if primary else body
	var pts:=17 if primary else 16
	while text:
		var end:=text.length()
		if face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x>width:
			var fit:=1
			while fit<end and face.get_string_size(text.left(fit+1),HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x<=width:fit+=1
			var boundary:=text.left(fit+1).rfind(" ")
			end=boundary if boundary>0 else fit
		lines.append({"text":text.left(end),"primary":primary,"color":tint,"pt":pts})
		text=text.substr(end).strip_edges()

func _mods(lines:Array,mods:Array) -> void:
	for mod in mods:
		var text:=str(mod).strip_edges()
		var removal:=text.to_lower().begins_with("no ") or text.begins_with("−") or text.begins_with("-")
		_wrap(lines,text,OMIT if removal else ADD)

func _lines(item:Dictionary) -> Array:
	var lines:=[]
	if item.get("recook"):_wrap(lines,"REMAKE",OMIT,true)
	_wrap(lines,item.name,INK,true)
	_wrap(lines,item.get("temperature",""),ADD)
	_mods(lines,item.get("modifiers",[]))
	if item.get("side"):
		_wrap(lines,"+ "+str(item.side),SUB)
		_mods(lines,item.get("sideModifiers",[]))
	return lines

func _paginate(tickets:Array) -> void:
	pages=[[]]
	var limit:=size.y-62.
	var col:=0
	var y:=PAD
	for t in tickets:
		# Keep a party together when its complete ticket fits a fresh column.
		var sections:=[]
		var full:=HEADER
		for item in t.items:
			var lines:=_lines(item)
			sections.append(lines)
			full+=lines.size()*LINE+18.
		if full<=limit-PAD and y+full>limit:y=limit
		var start:=true
		var card:Dictionary={}
		for i in t.items.size():
			var item:Dictionary=t.items[i]
			var lines:Array=sections[i]
			while lines:
				var needed:=lines.size()*LINE+18.
				if y+needed+(HEADER if start else 0.)>limit and y>PAD:
					col+=1
					if col>=columns:
						pages.append([])
						col=0
					y=PAD
					start=true
				if start:
					card={"ticket":t,"at":Vector2(PAD+col*(column_width+GAP),y),"rows":[]}
					pages.back().append(card)
					y+=HEADER
					start=false
				var count:=clampi(floori((limit-y-18.)/LINE),1,lines.size())
				var h:=LINE*count+18.
				card.rows.append({"item":item,"lines":lines.slice(0,count),"y":y-card.at.y,"h":h})
				lines=lines.slice(count)
				y+=h
				card.height=y-card.at.y
		y+=GAP

func update_queue(rows:Array,allowed:Dictionary,focus:String,server_time:int,cols:=1) -> void:
	offset=server_time-Time.get_ticks_msec()
	var key:=hash([rows,allowed,focus,size,cols])
	if key==signature:return
	signature=key
	var follow:=focus!=current and not focus.is_empty()
	current=focus
	available=allowed
	columns=cols
	column_width=floorf((size.x-2*PAD-(columns-1)*GAP)/columns)
	var anchor:=""
	if pages and pages[page]:anchor=pages[page][0].ticket.id
	var keys:={}
	for t in rows:
		keys[t.id]=true
		if t.started:seen[t.id]=true
	for id in seen.keys():
		if not keys.has(id):seen.erase(id)
	_paginate(rows)
	page=mini(page,pages.size()-1)
	# Preserve a cook's place when a previous table leaves the queue.
	if page>0 and anchor and not pages[page].any(func(c):return c.ticket.id==anchor):
		for i in pages.size():
			if pages[i].any(func(c):return c.ticket.id==anchor):
				page=i
				break
	if follow:
		for i in pages.size():
			if pages[i].any(func(c):return c.rows.any(func(row):return row.item.taskId==focus)):
				page=i
				break
	_render()

func _page(delta:int) -> void:
	page=clampi(page+delta,0,pages.size()-1)
	_render()

func _gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			_page(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			accept_event()

func _choose(ticket:String,task:String) -> void:
	if not available.has(task):return
	seen[ticket]=true
	picked.emit(task)

func _render() -> void:
	var prior:=get_viewport().gui_get_focus_owner()
	var keep:=str(prior.get_meta("ticket_task","")) if is_instance_valid(prior) else ""
	for child in cards.get_children():
		child.hide()
		child.queue_free()
	buttons.clear()
	choices.clear()
	styles.clear()
	cards.size=size-Vector2(0,55)
	cards.mouse_filter=MOUSE_FILTER_IGNORE
	for card in pages[page]:_card(card)
	if pages[page].is_empty():
		UI.text(cards,Rect2(0,24,size.x,41),"No orders waiting",17,UI.MINT,660,HORIZONTAL_ALIGNMENT_CENTER)
	var x:=size.x*.5
	previous.position=Vector2(x-99,size.y-48)
	forward.position=Vector2(x+47,size.y-48)
	for b in [previous,forward]:b.size=Vector2(52,36)
	previous.disabled=page==0
	forward.disabled=page>=pages.size()-1
	index_label.position=Vector2(x-46,size.y-48)
	index_label.size=Vector2(92,36)
	index_label.text="%d / %d"%[page+1,pages.size()]
	for node in [previous,forward,index_label]:node.visible=pages.size()>1
	choices.append_array([previous,forward])
	if keep and buttons.has(keep) and not buttons[keep].disabled:buttons[keep].grab_focus()
	last_clock=-1
	set_process(not styles.is_empty())
	_process(0.)

func _card(card:Dictionary) -> void:
	var ticket:Dictionary=card.ticket
	var w:=column_width
	var paper:=Panel.new()
	paper.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,9))
	UI.place(cards,paper,Rect2(card.at,Vector2(w,card.height)))
	var head:=Button.new()
	UI.place(paper,head,Rect2(0,0,w,HEADER))
	var style:=UI.box(Color.WHITE,Color.TRANSPARENT,9)
	style.corner_radius_bottom_left=0
	style.corner_radius_bottom_right=0
	style.shadow_size=7
	for state in ["normal","disabled","hover","pressed"]:head.add_theme_stylebox_override(state,style)
	head.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,8,2))
	head.disabled=true
	var table:=str(ticket.table)
	var server:=str(ticket.server)
	var tab:=UI.text(head,Rect2(11,3,w-89,29),table,20,INK,870)
	var tab_w:=minf(w-92,ceilf(tab.get_theme_font("font").get_string_size(table,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x))
	tab.size.x=tab_w+2.
	var name_w:=w-tab_w-85.
	UI.text(head,Rect2(tab_w+19,4,name_w,28),server,15,INK,650)
	head.tooltip_text=table+"  ·  "+server
	var clock:=UI.text(head,Rect2(w-81,3,72,29),"",18,INK,840,HORIZONTAL_ALIGNMENT_RIGHT)
	var status:=UI.text(head,Rect2(w-83,32,73,26),"",15,INK,640,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(head,Rect2(11,32,w-84,26),str(ticket.course).to_upper(),14,INK,800)
	UI.block(head,Rect2(1,HEADER-5,w-2,4),Color("172f3d15"))
	var progress:=UI.block(head,Rect2(1,HEADER-5,1,4),Color("172f3d8a"))
	styles.append({"ticket":ticket,"style":style,"clock":clock,"status":status,"progress":progress})
	for row in card.rows:
		var item:Dictionary=row.item
		var id:=str(item.taskId)
		var active:=not id.is_empty() and current==id
		var can_pick:=available.has(id)
		if can_pick and head.disabled:
			head.disabled=false
			head.mouse_default_cursor_shape=CURSOR_POINTING_HAND
			head.pressed.connect(_choose.bind(ticket.id,id))
		var b:=Button.new()
		UI.place(paper,b,Rect2(1,row.y,w-2,row.h))
		b.set_meta("ticket_task",id)
		b.disabled=not can_pick
		var number:=int(item.seat)
		b.tooltip_text="Seat %d"%number
		if id:buttons[id]=b
		if can_pick:
			b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
			b.pressed.connect(_choose.bind(ticket.id,id))
			choices.append(b)
			if available[id]:b.tooltip_text+="  ·  "+str(available[id])
		var fill:=Color("fff1cf") if active else Color("e3f3ee") if item.ready else Color.TRANSPARENT
		UI.skin(b,fill,Color.TRANSPARENT,Color("e6f4f9"),6)
		b.add_theme_stylebox_override("disabled",UI.box(fill,Color.TRANSPARENT,5))
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,ADD,6,2))
		var seat_color:=Color("167360") if item.ready else Color("a45915") if active else INK
		var seat:=UI.text(b,Rect2(7,9,25,24),str(number),15,Color.WHITE,810,HORIZONTAL_ALIGNMENT_CENTER)
		seat.add_theme_stylebox_override("normal",UI.box(seat_color,Color.TRANSPARENT,6))
		if item.started or active:
			UI.block(b,Rect2(0,3,3,row.h-6),seat_color)
		for i in row.lines.size():
			var line:Dictionary=row.lines[i]
			var label:=UI.text(b,Rect2(38,8+i*LINE,w-47,LINE),line.text,line.pt,line.color,650)
			label.add_theme_font_override("font",bold if line.primary else body)
		if row!=card.rows.back():UI.block(b,Rect2(8,row.h-1,w-18,1),Color("d6dcd9"))
