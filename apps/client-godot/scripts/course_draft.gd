extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## One temporary POS draft across the speakers in a course. The caller
## owns its lifetime. Only the server's menu IDs and the operator's choices
## enter it. No speech, inferred answers or notepad text are stored.
const UI=preload("res://scripts/atlas_ui.gd")
const Plan=preload("res://scripts/host_floor.gd")
const INK:=Color("103e5d")
const SEA:=Color("087471")
const MINT:=Color("b6eedc")
const PALE:=Color("e3f2f6")
const WHITE:=Color("fbfeff")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const PER_PAGE:=9

var pad
var draft:Dictionary
var speaker_seats:Array[int]=[]
var seats:Array[int]=[]
var categories:Array=[]
var seat:=0
var page:=0
var final_line:=false
var table:Button
var review:Button
var seat_bar:Control
var seat_buttons:Dictionary={}
var cover:Panel
var heading:Label
var notepad_hint:Label
var plan:Plan
var table_list:ScrollContainer
var back:Button
var list:VBoxContainer
var scroll:ScrollContainer

# Keep unsent selections only on this player's shift panel. A released order
# can be resumed at either device, but a different ticket, party, seat list
# or menu must never inherit the contents, even at the same table.
func resume(game,task:Dictionary,order:Dictionary) -> Dictionary:
	var board:Node=game.current_task_panel
	var parked:Dictionary=board.get_meta("paused_courses",{})
	if not parked:return {}
	var stored:Dictionary=parked.get(task.id,{})
	parked.erase(task.id)
	for key in parked.keys():
		if not game.latest_snapshot.get("tasks",[]).any(func(t):return t.id==key):
			parked.erase(key)
	if stored and stored.owner==game.bootstrap.character.id and stored.party==task.partyId and \
		stored.part==order.part and stored.seats==order.courseSeats and stored.menu==order.menu:
		return stored.draft
	return {}

func pause_entry(game,task:Dictionary) -> void:
	if not draft.get("seats") or not task.get("partyId"):return
	var board:Node=game.current_task_panel
	var parked:Dictionary=board.get_meta("paused_courses",{})
	parked[task.id]={"owner":game.bootstrap.character.id,"party":task.partyId,"part":pad.order.part,
		"seats":pad.order.courseSeats,"menu":pad.order.menu,"draft":draft}
	board.set_meta("paused_courses",parked)

func _button(parent:Control,rect:Rect2,title:String,callable:Callable) -> Button:
	var b:=UI.button(parent,rect,title,callable,16)
	b.focus_mode=FOCUS_NONE
	UI.skin(b,PALE,Color.TRANSPARENT,MINT,13)
	for property in ["font_color","font_hover_color","font_pressed_color","font_disabled_color"]:
		b.add_theme_color_override(property,INK)
	return b

func setup(owner_pad,snapshot:Dictionary,shared:Dictionary) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	pad=owner_pad
	draft=shared
	draft.merge({"seats":{},"laughs":{}})
	# The POS lists seat numbers in order. Reactions and submission still
	# follow the original speakers, even when a later seat spoke first.
	for n in pad.order.courseSeats:speaker_seats.append(int(n))
	seats=speaker_seats.duplicate()
	seats.sort()
	categories=pad.tabs.keys()
	final_line=pad.deferred or pad.order.get("courseLast",false)
	if pad.deferred and pad.table_info():draft.tableNumber=pad.table_info().tableNumber
	pad.table_number.text=str(draft.tableNumber) if draft.get("tableNumber") else ""
	table=_button(self,Rect2(6,480,231,40),"Select table",show_map)
	review=_button(self,Rect2(6,527,231,42),"Review course",show_review)
	seat_bar=Control.new()
	UI.place(self,seat_bar,Rect2(258,90,694,40))
	if pad.later and not final_line:
		pad.later.text="Next guest"
		pad.later.tooltip_text="Hear the next guest."
		pad.later.position.x=612.
		pad.later.size.x=324.
		UI.skin(pad.later,Color("bbee68"),Color.TRANSPARENT,Color("caf487"),24)
		notepad_hint=UI.text(self,Rect2(258,518,346,42),Bindings.hint("N   ·   Type in your notepad"),17,WHITE,730,CENTER)
	pad.send.text="Send course"
	cover=Panel.new()
	cover.add_theme_stylebox_override("panel",UI.box(INK,Color.TRANSPARENT,20))
	UI.place(self,cover,Rect2(254,87,702,381))
	heading=UI.text(cover,Rect2(18,4,666,39),"",18,WHITE,790)
	back=_button(cover,Rect2(533,7,154,32),"Back to seats",show_review)
	if (not pad.deferred or not draft.get("tableNumber")) and snapshot.get("hostStand",{}).get("floorTables") and snapshot.get("layout",{}).has("objects"):
		plan=Plan.new()
		UI.place(cover,plan,Rect2(6,45,554,336))
		plan.setup(null,snapshot,true)
		plan.table_selected.connect(_table_selected)
		# The portable screen is small. Provide full-sized touch targets
		# beside the map even when a large restaurant has tiny two-tops.
		table_list=ScrollContainer.new()
		table_list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		UI.place(cover,table_list,Rect2(568,45,122,324))
		var buttons:=VBoxContainer.new()
		buttons.size_flags_horizontal=SIZE_EXPAND_FILL
		table_list.add_child(buttons)
		var tables:Array=snapshot.hostStand.floorTables.filter(func(t):return t.get("sat",false))
		tables.sort_custom(func(a,b):return a.label.naturalnocasecmp_to(b.label)<0)
		for row in tables:
			var button:=_button(buttons,Rect2(),row.label,plan.select.bind(row.tableObjectId))
			button.custom_minimum_size.y=42
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(cover,scroll,Rect2(12,47,678,321))
	list=VBoxContainer.new()
	list.add_theme_constant_override("separation",6)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(list)
	if draft.get("tableNumber"):show_review()
	else:show_map()

func step_back() -> bool:
	if not draft.get("tableNumber") or (cover.visible and scroll.visible):return false
	show_review()
	return true

func show_map() -> void:
	if pad.pending:return
	cover.show()
	scroll.hide()
	back.visible=draft.has("tableNumber")
	if plan:
		plan.show()
		table_list.show()
	heading.text="Select a table" if plan else "Waiting for the floor plan…"
	refresh()

func _table_selected(ids:Array) -> void:
	if pad.pending or not ids:return
	var selected:Dictionary=plan.tables[plan.selected]
	if selected.status!=Plan.State.SAT:
		heading.text="Select a seated table"
		return
	var number:=int(str(selected.label).trim_prefix("T"))
	if number<1 or number>999:return
	draft.tableNumber=number
	pad.table_number.text=str(number)
	show_review()

func show_review() -> void:
	if pad.pending or not draft.get("tableNumber"):return
	cover.show()
	back.hide()
	if plan:
		plan.hide()
		table_list.hide()
	scroll.show()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	heading.text="Table %d   ·   Select a seat to enter or edit an order"%draft.tableNumber
	for number in seats:
		var button:=_button(list,Rect2(),"",select_seat.bind(number))
		button.custom_minimum_size.y=54
		UI.text(button,Rect2(8,0,90,54),"Seat %d"%number,17,INK,800,CENTER)
		var text:=_description(number) if draft.seats.has(number) else "Select order"
		var caption:=UI.text(button,Rect2(103,0,495,54),text,15,INK,650)
		caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		button.tooltip_text=text
		UI.text(button,Rect2(601,0,54,54),"✓" if _complete(number) else "›",20,SEA,820,CENTER)
	refresh()

func _page(index:int) -> void:
	page=index
	for child in seat_bar.get_children():
		seat_bar.remove_child(child)
		child.queue_free()
	seat_buttons.clear()
	UI.text(seat_bar,Rect2(0,0,49,40),"Seat",16,INK,760)
	var start:=page*PER_PAGE
	var count:=mini(seats.size()-start,PER_PAGE)
	var nav:=seats.size()>PER_PAGE
	var width:=minf(98.,(553. if nav else 645.)/count)
	if nav:
		_button(seat_bar,Rect2(49,0,39,40),"‹",_page.bind(page-1)).disabled=page==0
		_button(seat_bar,Rect2(649,0,39,40),"›",_page.bind(page+1)).disabled=start+count==seats.size()
	for i in count:
		var number:=seats[start+i]
		var box:=Rect2((94 if nav else 49)+i*width,0,width-5.,40)
		seat_buttons[number]=_button(seat_bar,box,str(number),select_seat.bind(number))
	refresh()

func select_seat(number:int) -> void:
	if pad.pending or not draft.get("tableNumber") or number not in seats:return
	seat=number
	cover.hide()
	pad.pair={}
	pad.saved_scroll.clear()
	pad.section=""
	# Restore by menu slot and label. A different speaker can have a
	# different order of modifiers, or a different set of menu options.
	var entries:Dictionary=draft.seats.get(seat,{})
	for key in entries:
		var entry:Dictionary=entries[key]
		var index:int=pad.menu.find_custom(func(row):return row.id==entry.id and row.category==key)
		if index<0:continue
		var option:int=pad.menu[index].modifiers.find(entry.modifier)
		pad.pair[key]={"item":index,"change":option}
	_page(floori(float(seats.find(number))/PER_PAGE))
	pad.browse(categories[0])

func remember(category:String,row:Dictionary,option:int) -> void:
	if seat<1 or category not in categories:return
	if not draft.seats.has(seat):draft.seats[seat]={}
	draft.seats[seat][category]={"id":row.id,"label":row.label,"change":option,
		"modifier":row.modifiers[option] if option>=0 else "As served",
		"ready":option>=0 or row.modifiers.is_empty()}
	pad.pair[category]={"item":pad.item,"change":option}

func record_laugh(ms:int) -> void:
	draft.laughs[speaker_seats[int(pad.order.courseLine)]]=ms

func _complete(number:int) -> bool:
	var entries:Dictionary=draft.seats.get(number,{})
	for category in categories:
		if not entries.get(category,{}).get("ready",false):return false
	return true

func _description(number:int) -> String:
	var parts:=PackedStringArray()
	var entries:Dictionary=draft.seats.get(number,{})
	for category in categories:
		var entry:Dictionary=entries.get(category,{})
		if not entry:
			parts.append("Choose a side" if category=="sides" else "Choose an entrée" if category=="entrees" else "Select order")
		else:
			var text:String=entry.label
			if not entry.ready:text+=" / Choose an option"
			elif entry.modifier!="As served":text+=" / "+entry.modifier
			parts.append(text)
	return "   +   ".join(parts)

func summary() -> String:
	if pad.needs_ids:return "Alcohol   ·   21+"
	if not draft.get("tableNumber"):return "Choose a table to start the course."
	if cover.visible:return "Check each seat before sending." if final_line else "You can edit any seat before sending."
	return "Seat %d   ·   "%seat+_description(seat)

func refresh() -> void:
	var selected:bool=bool(draft.get("tableNumber",0))
	table.text=("Table %d"%draft.tableNumber+("   ·   Change" if not pad.deferred else "")) if selected else "Select table"
	table.disabled=pad.pending or not plan or (pad.deferred and selected)
	review.disabled=pad.pending or not selected
	var complete_count:=0
	for number in seats:
		var complete:=_complete(number)
		if complete:complete_count+=1
		if seat_buttons.has(number):
			var button:Button=seat_buttons[number]
			button.text=str(number)+("  ✓" if complete else "")
			button.disabled=pad.pending
			button.tooltip_text=_description(number)
			UI.skin(button,MINT if number==seat else PALE,SEA if number==seat else Color.TRANSPARENT,MINT,13)
	review.text="Review course   ·   %d/%d"%[complete_count,seats.size()]
	if notepad_hint:notepad_hint.visible=not pad.needs_ids
	if pad.later and final_line:
		pad.later.text="Re-enter at POS" if draft.seats else "Finish listening"
		pad.later.tooltip_text="Discard this draft and enter the course at the terminal." if draft.seats else "Enter the course at the terminal."
	pad.send.visible=final_line and not pad.needs_ids
	pad.send.disabled=pad.pending or pad.finished or pad.needs_ids or not final_line or not selected or complete_count!=seats.size()
	pad.send.tooltip_text="Enter every seat before sending." if complete_count<seats.size() else ""
	if pad.ticket_label:
		pad.ticket_label.text=summary()
		pad.ticket_label.tooltip_text=pad.ticket_label.text
	for key in categories:
		var done:bool=draft.seats.get(seat,{}).get(key,{}).get("ready",false)
		pad.tabs[key].text=pad.CATEGORIES[key]+("   ✓" if done else "")

func course_lines() -> Array:
	if pad.send.disabled or not final_line:return []
	var lines:Array=[]
	for number in speaker_seats:
		if not _complete(number):return []
		var choices:Dictionary=draft.seats[number]
		var main:Dictionary=choices[categories[0]]
		var line:={"seat":number,"inputs":[main.id,main.change,draft.laughs.get(number,-1)],"modifier":main.modifier}
		if pad.paired:
			line.inputs.append_array([choices.sides.id,choices.sides.change])
			line.sideModifier=choices.sides.modifier
		lines.append(line)
	return lines
