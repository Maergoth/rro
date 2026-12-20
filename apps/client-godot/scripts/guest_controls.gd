extends Control
## Table actions float over the scene. The floor keeps the full viewport,
## including when the book is raised or the roster is open.
const UI=preload("res://scripts/atlas_ui.gd")
const PAPER=Color("fff4dd")
const GOLD=Color("efd49d")
var game
var trigger:Button
var card:=PanelContainer.new()
var stack:=VBoxContainer.new()
var actions:=HBoxContainer.new()
var regional:Label
var wallet:Label
var notice:Label
var extra:ScrollContainer
var dining:bool
var invitation:=PanelContainer.new()
var table_text:Label
var primary:Button
var dismiss:Button
var table_request:Dictionary={}
var sent_at:=-2000

func setup(host,title:String,at_table:bool) -> void:
	game=host
	dining=at_table
	name="GuestControls"
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	trigger=UI.button(self,Rect2(0,0,46,40),"",toggle)
	trigger.name="TableOptions"
	trigger.tooltip_text="Table options"
	trigger.focus_mode=FOCUS_NONE
	trigger.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	UI.skin(trigger,Color("211c19ab"),Color.TRANSPARENT,Color("352c24f2"),20)
	trigger.set_anchors_preset(PRESET_TOP_RIGHT)
	trigger.offset_left=-64
	trigger.offset_right=-18
	trigger.offset_top=16
	trigger.offset_bottom=56
	trigger.draw.connect(func():
		if card.visible:
			trigger.draw_line(Vector2(17,14),Vector2(29,26),PAPER,2.,true)
			trigger.draw_line(Vector2(17,26),Vector2(29,14),PAPER,2.,true)
		else:
			for x in [14,23,32]:trigger.draw_circle(Vector2(x,20),2.4,PAPER,true,-1.,true))
	add_child(card)
	card.custom_minimum_size.x=328 if dining else 434
	card.mouse_filter=MOUSE_FILTER_STOP
	card.set_anchors_preset(PRESET_TOP_RIGHT)
	card.grow_horizontal=GROW_DIRECTION_BEGIN
	card.offset_right=-18
	card.offset_left=-346 if dining else -452
	card.offset_top=64
	card.offset_bottom=64
	var surface:=UI.box(Color("241f1bf5"),Color("f2d3964a"),18)
	surface.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel",surface)
	card.add_child(stack)
	stack.add_theme_constant_override("separation",9)
	var venue:=UI.text(stack,Rect2(),title,21,PAPER,750,HORIZONTAL_ALIGNMENT_LEFT,true)
	venue.clip_text=false
	venue.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	venue.custom_minimum_size.y=29
	regional=UI.text(stack,Rect2(),"",15,GOLD,650)
	if not dining:
		var person:Dictionary=host.bootstrap.character
		wallet=UI.text(stack,Rect2(),"%s  ·  LV %d  ·  $%.2f"%[person.name,person.level,person.cashCents/100.],16,PAPER,650)
		notice=UI.text(stack,Rect2(),"",15,GOLD)
		notice.clip_text=false
		notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(actions)
	actions.add_theme_constant_override("separation",8)
	trigger.hide()
	card.hide()
	if dining:_build_invitation()

func _build_invitation() -> void:
	invitation.name="TableInvitation"
	add_child(invitation)
	invitation.position=Vector2(18,16)
	invitation.custom_minimum_size.x=290
	var skin:=UI.box(Color("241f1bf5"),Color("f2d3964a"),14)
	skin.set_content_margin_all(12)
	invitation.add_theme_stylebox_override("panel",skin)
	var box:=VBoxContainer.new()
	invitation.add_child(box)
	table_text=UI.text(box,Rect2(),"",15,PAPER,650,HORIZONTAL_ALIGNMENT_LEFT,true)
	table_text.clip_text=false
	table_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var row:=HBoxContainer.new()
	box.add_child(row)
	primary=UI.button(row,Rect2(),"",_table_action.bind(true))
	dismiss=UI.button(row,Rect2(),"",_table_action.bind(false))
	for b:Button in [primary,dismiss]:
		b.custom_minimum_size.y=34
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		b.focus_mode=FOCUS_NONE
		b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size",15)
		UI.skin(b,Color("1d6861") if b==primary else Color("473d33"),Color.TRANSPARENT,Color("645543"),9)
	invitation.hide()
	if "latest_snapshot" in game:sync_table(game.latest_snapshot.get("visit",{}))

func sync_table(v:Dictionary) -> void:
	if not dining:return
	var offer:Dictionary=v.get("invitation",{})
	var waiting:bool=v.get("waitingForOthers",false)
	invitation.visible=not offer.is_empty() or waiting
	if not invitation.visible:return
	invitation.size=Vector2.ZERO
	primary.visible=not waiting
	dismiss.visible=offer.get("incoming",false)
	if waiting:
		table_text.text="Your check is requested. Waiting for your table." if v.stage=="settling" else "Order received. Waiting for your table."
		return
	table_request={"partyId":v.partyId,"characterId":offer.characterId,"id":offer.get("id","")}
	if offer.get("incoming",false):
		table_text.text="%s invited you to %s. Each guest pays their own check."%[offer.name,offer.table]
		primary.text="Join table"
		dismiss.text="Decline"
	elif offer.has("id"):
		table_text.text="Waiting for %s to join your table."%offer.name
		primary.text="Cancel invitation"
	else:
		table_text.text="Dine with %s at your table?"%offer.name
		primary.text="Invite before ordering"

func _table_action(accept:bool) -> void:
	if Time.get_ticks_msec()-sent_at<400:return
	var action:="invite" if not table_request.id else "cancel"
	if dismiss.visible:action="accept" if accept else "decline"
	var key:String=game.realtime.send_command("guest.table",game.current_shift_id,table_request.merged({"action":action}))
	if key:sent_at=Time.get_ticks_msec()
	else:table_text.text="Still connecting. Please try again."

func orders_panel() -> PanelContainer:
	# Challenge visits have a separate order form. Keep it dismissible
	# and scrollable on short windows without taking space from the room.
	extra=ScrollContainer.new()
	extra.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	extra.follow_focus=true
	stack.add_child(extra)
	resized.connect(fit_orders)
	fit_orders()
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	extra.add_child(panel)
	return panel

func fit_orders() -> void:
	extra.custom_minimum_size.y=clampf(size.y-278.,120.,670.)
	card.size.y=0.

func finish(people:Button) -> void:
	actions.move_child(people,0)
	for button:Button in actions.get_children():
		button.focus_mode=FOCUS_NONE
		button.mouse_default_cursor_shape=CURSOR_POINTING_HAND
		button.custom_minimum_size.y=41
		button.size_flags_horizontal=SIZE_EXPAND_FILL
		button.add_theme_font_override("font",UI.font(680))
		button.add_theme_font_size_override("font_size",16)
		UI.skin(button,Color("473d33"),Color.TRANSPARENT,Color("645543"),10)
		if button!=people:button.pressed.connect(close)
	if not dining:toggle()

func toggle() -> void:
	if card.visible:
		close()
		return
	card.show()
	trigger.show()
	trigger.queue_redraw()
	mouse_filter=MOUSE_FILTER_STOP
	if dining:game.current_floor.visits_blocked=true

func close() -> void:
	card.hide()
	trigger.hide()
	trigger.queue_redraw()
	mouse_filter=MOUSE_FILTER_IGNORE
	if dining and is_instance_valid(game.current_floor):
		game.current_floor.visits_blocked=game._blocking_panel_open()

func _input(event:InputEvent) -> void:
	if not event is InputEventMouseMotion or card.visible or not is_visible_in_tree():return
	var p:Vector2=make_input_local(event).position
	trigger.visible=not event.button_mask and p.x>size.x-110. and p.y<90.

func _gui_input(event:InputEvent) -> void:
	if card.visible and event is InputEventMouseButton and event.pressed:
		close()
		accept_event()
