extends Control
## Public appearance comes solely from shift presences. Only the current
## player's filtered snapshot contains their conversations and mute state.
const UI=preload("res://scripts/atlas_ui.gd")
const Gear=preload("res://scripts/work_gear.gd")
const Room=preload("res://scripts/iso_room.gd")
const NAVY=Color("103652")
const SEA=Color("007c79")
const MUTED=Color("486881")
const ICE=Color("e6f3f7")
const WHITE=Color("fafefe")
const MINT=Color("bcf5df")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
var game
var people: Button
var catalog:={}
var personal:={}
var presences:={}
var inbox: Array=[]
var muted: Array=[]
var seen:={}
var unread:={}
var drafts:={}
var me: String
var peer: String
var mode:=""
var previous_views:Array[String]=[]
var card: Panel
var shade: ColorRect
var input: LineEdit
var log_view: ScrollContainer
var send: Button
var mute: Button
var subtitle: Label
var chat_error: Label
var pending:={}
var message_wait:={}
var viewer
var chosen:=""
var caption: Label
var summary: Label
var item_buttons:={}
var actions: Array=[]
var anchor:=Vector2.ZERO

func setup(host,bar: Container,before_open:=Callable()) -> void:
	game=host
	me=str(game.bootstrap.character.id)
	name="Social"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	z_index=50
	hide()
	for item in game.bootstrap.content.roleEquipment.items:catalog[item.id]=item
	for item in game.bootstrap.character.get("styleShop",{}).get("catalog",[]):personal[item.id]=item
	people=Button.new()
	people.name="People"
	people.tooltip_text="Examine players and read direct messages. You can also right-click a player on the floor."
	bar.add_child(people)
	# A guest opens People from a flyout that temporarily blocks floor input.
	if before_open.is_valid():people.pressed.connect(before_open)
	people.pressed.connect(roster)
	resized.connect(layout)
	add_to_group("ui_scale_views")
	game.realtime.command_acknowledged.connect(accepted)
	game.realtime.command_rejected.connect(rejected)
	game.realtime.realtime_error.connect(disconnect_chat)
	sync(game.latest_snapshot)

func job(person: Dictionary) -> String:
	if not person:return "Left the shift"
	return "Guest" if person.kind=="guest" else Gear.role(str(person.roleId))

func other(row: Dictionary) -> String:
	return row.toId if row.fromId==me else row.fromId

func person_name(id: String) -> String:
	if presences.has(id):return presences[id].name
	for row in inbox:
		if row.fromId==id:return row.fromName
		if row.toId==id:return row.toName
	return "Former player"

func signature(person: Dictionary) -> int:
	return hash([person.get("roleId"),person.get("creator"),person.get("equippedItemIds"),person.get("accessories"),person.get("name")])

func sync(state: Dictionary) -> void:
	var old:=signature(presences.get(peer,{}))
	var previous:=hash([presences.keys(),inbox,muted])
	presences.clear()
	for person in state.get("presences",[]):presences[person.characterId]=person
	var data: Dictionary=state.get("social",{})
	inbox=data.get("messages",[])
	muted=data.get("mutedIds",[])
	var available:={}
	for row in inbox:
		available[row.id]=true
		if not seen.has(row.id) and row.toId==me and row.fromId not in muted and not (mode=="chat" and row.fromId==peer):
			unread[row.id]=row.fromId
	for id in unread.keys():
		if not available.has(id):unread.erase(id)
	seen=available
	badge()
	var changed:=previous!=hash([presences.keys(),inbox,muted])
	if mode=="chat" and changed:refresh_chat()
	if mode=="roster" and changed:roster()
	if mode in ["menu","examine"]:
		if not presences.has(peer):
			close()
			game.show_status("That player left the shift.")
		elif old!=signature(presences[peer]):
			if mode=="menu":player_menu(peer,get_global_transform()*anchor)
			else:examine()
		elif changed:update_mute()

func badge() -> void:
	people.text="People   ·   %d new"%unread.size() if unread else "People"
	people.add_theme_color_override("font_color",UI.GOLD if unread else WHITE)

func close() -> void:
	if is_instance_valid(input) and mode=="chat":drafts[peer]=input.text
	previous_views.clear()
	mode=""
	hide()
	clear_card()
	if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=false

func clear_card() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	input=null
	mute=null
	viewer=null
	card=null
	actions.clear()
	item_buttons.clear()

func _input(event: InputEvent) -> void:
	if mode and event.is_action_pressed("ui_cancel"):
		go_back()
		get_viewport().set_input_as_handled()

func go_back() -> void:
	while previous_views:
		var prior:String=previous_views.pop_back()
		if prior=="roster":
			roster()
			return
		if not presences.has(peer):continue
		if prior=="menu":player_menu(peer,get_global_transform()*anchor)
		else:examine()
		return
	close()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close()
		accept_event()

func refresh_ui_scale() -> void:
	layout()

func layout() -> void:
	if not is_instance_valid(card):return
	var factor:=minf(preload("res://scripts/video_settings.gd").ui_scale(),minf((size.x-32.)/card.size.x,(size.y-32.)/card.size.y))
	card.scale=Vector2.ONE*factor
	var extent:=card.size*factor
	card.position=((size-extent)*.5).round()
	if mode=="menu":
		var x:=anchor.x+54.
		if x+extent.x>size.x-16:x=anchor.x-extent.x-54.
		card.position=Vector2(x,anchor.y-50.).clamp(Vector2.ONE*12.,size-extent-Vector2.ONE*12.).round()

func panel(parent: Control,rect: Rect2,fill: Color,radius:=18) -> Panel:
	var node:=Panel.new()
	UI.place(parent,node,rect)
	node.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	return node

func begin(next: String,span: Vector2) -> void:
	if mode=="chat" and is_instance_valid(input):drafts[peer]=input.text
	# Snapshot refreshes rebuild the current card. Only descend when the
	# player opens a detail card, never when repainting or returning.
	if next in ["menu","roster"]:previous_views.clear()
	elif mode in ["menu","roster"] or (mode=="examine" and next=="chat"):
		previous_views.append(mode)
	clear_card()
	mode=next
	game.send_movement(Vector2.ZERO)
	game.current_floor.visits_blocked=true
	show()
	shade=UI.block(self,Rect2(Vector2.ZERO,size),Color("05253a18") if mode=="menu" else Color("05253aa8"))
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card=panel(self,Rect2(Vector2.ZERO,span),WHITE,28)
	var border:=UI.box(WHITE,Color("b4d8e3"),28,2)
	border.shadow_color=Color("00203544")
	border.shadow_size=18
	border.shadow_offset=Vector2(0,7)
	card.add_theme_stylebox_override("panel",border)
	layout()
	var exit:=button("Close","",Rect2(span.x-58,16,40,40),close,ICE)
	UI.mark(exit,"close",10,10,20,NAVY)
	exit.tooltip_text="Close" if previous_views else "Close   ·   Esc"

func button(key: String,title: String,rect: Rect2,action: Callable,fill:=ICE) -> Button:
	var b:=UI.button(card,rect,title,action,17)
	b.name=key
	UI.skin(b,fill,Color.TRANSPARENT,fill.darkened(.06),19)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,NAVY)
	b.add_theme_color_override("font_disabled_color",MUTED)
	return b

func update_mute() -> void:
	if is_instance_valid(mute):
		mute.text="Unmute" if peer in muted else "Mute"
		mute.tooltip_text="Restore private messaging." if peer in muted else "Stop messages between these characters, including future shifts."
		mute.disabled=peer in pending.values()
	for b in actions:
		if is_instance_valid(b):b.disabled=peer in muted

func player_menu(id: String,at: Vector2) -> void:
	if not presences.has(id):return
	peer=id
	anchor=get_global_transform().affine_inverse()*at
	begin("menu",Vector2(273,144 if peer==me else 248))
	var person: Dictionary=presences[id]
	UI.text(card,Rect2(20,11,192,35),person.name,23,NAVY,840)
	UI.text(card,Rect2(20,46,231,23),job(person)+("   ·   You" if peer==me else ""),16,SEA,700)
	button("Examine","Examine",Rect2(16,82,241,45),examine,MINT)
	if peer!=me:
		actions.append(button("Message","Message",Rect2(16,134,241,45),conversation.bind(id)))
		mute=button("Mute","Mute",Rect2(16,186,241,45),toggle_mute)
		update_mute()

func roster() -> void:
	if not mode and (game.current_floor.visits_blocked or not game.current_floor.is_processing()):return
	begin("roster",Vector2(585,530))
	UI.text(card,Rect2(26,14,457,46),"People on shift",30,NAVY,820,0,true)
	UI.text(card,Rect2(27,65,525,34),"Right-click a player on the floor for quick actions.",16,MUTED,590)
	var scroll:=ScrollContainer.new()
	UI.place(card,scroll,Rect2(20,109,545,391))
	var list:=VBoxContainer.new()
	scroll.add_child(list)
	list.add_theme_constant_override("separation",8)
	var ids:=presences.keys()
	for row in inbox:
		if other(row) not in ids:ids.append(other(row))
	for id in muted:
		if id not in ids:ids.append(id)
	for id in ids:
		var cell:=panel(list,Rect2(0,0,520,75),ICE)
		cell.custom_minimum_size=Vector2(520,75)
		var person: Dictionary=presences.get(id,{})
		var notes:=job(person)
		if id==me:notes+="   ·   You"
		elif id in muted:notes+="   ·   Muted"
		elif id in unread.values():notes+="   ·   New message"
		UI.text(cell,Rect2(16,6,255,34),person_name(id),19,NAVY,800)
		UI.text(cell,Rect2(16,39,261,26),notes,15,SEA,680)
		if person:
			var b:=UI.button(cell,Rect2(277,14,111,46),"Examine",inspect_id.bind(id))
			UI.skin(b,NAVY,NAVY,SEA,22)
		if id!=me:
			var dm:=UI.button(cell,Rect2(397,14,114,46),"Chat" if id not in muted else "Muted",conversation.bind(id))
			UI.skin(dm,SEA,SEA,NAVY,22)

func inspect_id(id: String) -> void:
	peer=id
	examine()

func examine() -> void:
	if not presences.has(peer):
		close()
		return
	var p: Dictionary=presences[peer]
	begin("examine",Vector2(1030,699))
	UI.text(card,Rect2(28,12,455,53),p.name,34,NAVY,830,0,true)
	UI.text(card,Rect2(30,68,448,31),job(p)+("   ·   You" if peer==me else ""),18,SEA,770)
	button("Roster","People",Rect2(604,23,103,43),roster)
	if peer!=me:
		actions.append(button("Message","Message",Rect2(716,23,119,43),conversation.bind(peer),MINT))
		mute=button("Mute","Mute",Rect2(845,23,108,43),toggle_mute)
		update_mute()
	panel(card,Rect2(23,112,393,559),Color("d7ecee"),27)
	if Room.available():
		viewer=load("res://scripts/gear_view.gd").new()
		UI.place(card,viewer,Rect2(36,136,367,472))
		viewer.show_person(p)
		var outfit:=button("Outfit","Outfit",Rect2(41,611,88,44),select_item.bind(""),WHITE)
		outfit.tooltip_text="Return to full outfit"
		UI.text(card,Rect2(138,608,267,50),"Drag to turn    ·    Scroll to zoom",15,MUTED,660,CENTER)
	else:
		UI.text(card,Rect2(41,321,357,65),"3D preview unavailable",21,MUTED,680,CENTER)
	var kit: Array=p.get("equippedItemIds",[])
	var equipped: Array=[]
	for id in kit:
		if catalog.has(id):equipped.append(catalog[id])
	var scroll:=ScrollContainer.new()
	UI.place(card,scroll,Rect2(438,114,573,345))
	var list:=VBoxContainer.new()
	scroll.add_child(list)
	list.add_theme_constant_override("separation",8)
	for item in equipped:
		var row:=Button.new()
		row.name="Item_"+item.id
		row.custom_minimum_size=Vector2(548,78)
		list.add_child(row)
		var tint:=Gear.tint(item)
		var edition: Dictionary=item.get("edition",{})
		var stat: String=Gear.grade(item)
		if edition:
			var count:=0
			for member in edition.members:
				if member.id in kit:count+=1
			if edition.required>1:stat+="   ·   %s   %d / 4"%[edition.setName,count]
			else:stat+="   ·   "+edition.slotLabel
			row.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
			row.pressed.connect(select_item.bind(item.id))
			if item.restaurantOnly:stat+="   ·   On loan"
			row.tooltip_text="Examine in 3D" if viewer else "View effects"
			item_buttons[item.id]=row
			UI.mark(row,"right",505,26,24,tint)
		else:
			row.tooltip_text=item.get("description","")
			UI.skin(row,ICE,Color.TRANSPARENT,ICE,19)
			row.focus_mode=FOCUS_NONE
		Gear.icon(row,item,Rect2(10,4,75,70))
		UI.text(row,Rect2(101,7,394,33),item.name,20,NAVY,790)
		UI.text(row,Rect2(101,39,397,30),stat,16,tint,690)
	if not equipped:UI.text(card,Rect2(451,115,544,80),"No work gear equipped",21,MUTED,700)
	panel(card,Rect2(438,472,548,153),Color("eef2fa"),22)
	caption=UI.text(card,Rect2(458,478,510,41),"",20,NAVY,820)
	summary=UI.text(card,Rect2(458,525,510,91),"",16,MUTED,640)
	summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	var extras:=PackedStringArray()
	for id in p.get("accessories",[]):
		if personal.has(id):extras.append(str(personal[id].get("name",personal[id].get("label",id.capitalize()))))
	var more:=UI.text(card,Rect2(439,631,552,40),"Also wearing    "+", ".join(extras) if extras else "",15,MUTED,650)
	if extras:
		more.mouse_filter=MOUSE_FILTER_STOP
		more.tooltip_text=", ".join(extras)
	select_item("")

func select_item(id: String) -> void:
	chosen=id
	if viewer:viewer.show_piece(id)
	for key in item_buttons:
		var color:=Gear.tint(catalog[key])
		var tint_bg:=color.lerp(WHITE,.88)
		UI.skin(item_buttons[key],tint_bg if key==id else ICE,color if key==id else Color.TRANSPARENT,tint_bg,18)
	var kit: Array=presences[peer].get("equippedItemIds",[])
	var picked: Dictionary={}
	var active: Array=[]
	for key in item_buttons:
		var item: Dictionary=catalog[key]
		var edition: Dictionary=item.edition
		var count:=0
		for member in edition.members:
			if member.id in kit:count+=1
		var title: String=edition.setName if edition.required>1 else item.name
		if count>=edition.required and title not in active:active.append(title)
		if key==id or (not id and (not picked or count>=edition.required)):picked=item
	if picked:
		var ed: Dictionary=picked.edition
		var nameplate: String=ed.setName if ed.required>1 else picked.name
		caption.text=nameplate+("   ·   Active" if nameplate in active else "   ·   Needs 2 pieces")
		caption.add_theme_color_override("font_color",Gear.tint(picked))
		summary.text=ed.special+"\n"+ed.specialty
		if not id and active.size()>1:
			caption.text="Active bonuses"
			summary.text="   ·   ".join(active)+"\nSelect a piece to see its effects."
		elif not id and viewer:summary.text+="\nSelect a piece to see it in 3D."
		elif picked.restaurantOnly:summary.text+="\nOn loan from the supply closet."
	else:
		caption.text="Work gear"
		summary.text="No Epic set or Legendary item equipped."

func conversation(id: String) -> void:
	begin("chat",Vector2(607,571))
	peer=id
	UI.text(card,Rect2(25,14,299,45),person_name(id),26,NAVY,830)
	subtitle=UI.text(card,Rect2(26,56,535,35),"",16,MUTED,670)
	button("Roster","People",Rect2(316,17,96,42),roster)
	mute=button("Mute","Mute",Rect2(418,17,115,42),toggle_mute)
	panel(card,Rect2(22,103,563,317),ICE)
	log_view=ScrollContainer.new()
	UI.place(card,log_view,Rect2(34,114,540,294))
	log_view.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	input=LineEdit.new()
	UI.place(card,input,Rect2(22,440,437,56))
	input.max_length=240
	input.text=drafts.get(id,"")
	input.text_changed.connect(func(value: String):drafts[id]=value)
	input.text_submitted.connect(submit)
	send=button("Send","Send",Rect2(472,440,110,56),func():submit(input.text),MINT)
	chat_error=UI.text(card,Rect2(26,499,554,64),"",16,Color("ab342c"),630)
	chat_error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	refresh_chat()
	if input.editable:input.grab_focus()

func refresh_chat() -> void:
	for id in unread.keys():
		if unread[id]==peer:unread.erase(id)
	badge()
	update_mute()
	subtitle.text="Direct messages   ·   Cleared when the shift ends"
	var away:=not presences.has(peer)
	var blocked:=peer in muted
	var busy:=message_wait.has(peer)
	input.editable=not away and not blocked and not busy
	input.placeholder_text="Player left the shift" if away else "Unmute to message" if blocked else "Message "+person_name(peer)
	send.disabled=not input.editable
	send.text="Sending…" if busy else "Send"
	for child in log_view.get_children():
		log_view.remove_child(child)
		child.queue_free()
	var list:=VBoxContainer.new()
	list.add_theme_constant_override("separation",9)
	log_view.add_child(list)
	for row in inbox:
		if other(row)!=peer:continue
		var mine: bool=row.fromId==me
		var line:=HBoxContainer.new()
		list.add_child(line)
		line.custom_minimum_size.x=512
		line.alignment=BoxContainer.ALIGNMENT_END if mine else BoxContainer.ALIGNMENT_BEGIN
		var bubble:=PanelContainer.new()
		var style:=UI.box(MINT if mine else WHITE,Color.TRANSPARENT,18)
		style.content_margin_left=15
		style.content_margin_right=15
		style.content_margin_top=10
		style.content_margin_bottom=10
		bubble.add_theme_stylebox_override("panel",style)
		line.add_child(bubble)
		var label:=Label.new()
		label.add_theme_font_override("font",UI.font(620))
		label.add_theme_font_size_override("font_size",17)
		label.add_theme_color_override("font_color",NAVY)
		label.text=row.text
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x=clampf(UI.font(620).get_string_size(row.text,0,-1,17).x+6,45,380)
		bubble.add_child(label)
	if not list.get_child_count():UI.text(list,Rect2(0,0,460,40),"Start a conversation",17,MUTED)
	scroll_end.call_deferred(log_view)

func scroll_end(view: ScrollContainer) -> void:
	await get_tree().process_frame
	if is_instance_valid(view):view.scroll_vertical=ceili(view.get_v_scroll_bar().max_value)

func submit(value: String) -> void:
	if not input.editable or value.strip_edges().is_empty():return
	var command: String=game.realtime.send_command("social.dm",game.current_shift_id,{"targetId":peer,"text":value})
	message_wait[peer]=command
	chat_error.text=""
	refresh_chat()

func toggle_mute() -> void:
	if peer in pending.values():return
	var command: String=game.realtime.send_command("social.mute",game.current_shift_id,{"targetId":peer,"muted":peer not in muted})
	pending[command]=peer
	update_mute()

func accepted(id: String,result: Dictionary) -> void:
	if pending.has(id):
		pending.erase(id)
		if result.targetId==peer and mode=="menu":close()
		else:update_mute()
	if result.get("sent") and message_wait.get(result.targetId)==id:
		message_wait.erase(result.targetId)
		drafts.erase(result.targetId)
		if mode=="chat" and result.targetId==peer:
			input.clear()
			refresh_chat()
			if input.editable:input.grab_focus()

func rejected(id: String,message: String) -> void:
	if pending.has(id):
		pending.erase(id)
		update_mute()
	if id in message_wait.values():
		var target: String=message_wait.find_key(id)
		message_wait.erase(target)
		if mode=="chat" and target==peer:
			chat_error.text=message
			refresh_chat()

func disconnect_chat(message: String) -> void:
	for id in pending.keys()+message_wait.values():rejected(id,message)
