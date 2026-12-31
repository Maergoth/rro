extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Table actions float over the scene. The floor keeps the full viewport,
## including when the book is raised or the roster is open.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const Header=preload("res://scripts/play_header.gd")
var bar:Header
var sheet:Control
var book:Button
var seat:Button
var checkout:Button
var receipt:VBoxContainer
var check_total:Label
var terms:Label
var settle:Button
var stay:Button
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
	bar=Header.new()
	add_child(bar)
	bar.build(title,"guest")
	regional=bar.readout("RegionalClock","")
	bar.personal(open_sheet.bind("duty_character"),open_sheet.bind("field_inventory"))
	trigger=bar.menu("Table" if dining else "Visit",toggle)
	trigger.name="TableOptions"
	trigger.tooltip_text="Table options" if dining else "Visit options"
	add_child(card)
	card.custom_minimum_size.x=328 if dining else 434
	card.mouse_filter=MOUSE_FILTER_STOP
	var surface:=UI.box(bar.NAVY,Color("59898e"),14)
	surface.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel",surface)
	card.add_child(stack)
	stack.add_theme_constant_override("separation",9)
	if dining:
		book=menu_item("Menu",menu_book,"M")
		seat=menu_item("Stand up",change_seat,"F")
		checkout=UI.button(bar.row,Rect2(),"Pay & leave",review_check,17)
		checkout.name="GuestCheckout"
		bar._style_button(checkout)
		checkout.add_theme_color_override("font_color",GOLD)
		receipt=VBoxContainer.new()
		receipt.name="GuestReceipt"
		receipt.add_theme_constant_override("separation",13)
		receipt.custom_minimum_size.x=342
		card.add_child(receipt)
		receipt.hide()
		UI.text(receipt,Rect2(),"Your check",26,GOLD,750,HORIZONTAL_ALIGNMENT_LEFT,true)
		check_total=UI.text(receipt,Rect2(),"",19,PAPER,720)
		terms=UI.text(receipt,Rect2(),"",16,PAPER)
		terms.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		terms.clip_text=false
		settle=UI.button(receipt,Rect2(),"Leave restaurant",_settle,17)
		settle.name="ConfirmCheckout"
		stay=UI.button(receipt,Rect2(),"Stay at the table",close,17)
		for b:Button in [settle,stay]:bar._style_button(b)
		stay.focus_mode=FOCUS_ALL
		settle.focus_mode=FOCUS_ALL
		UI.skin(settle,Color("006657"),Color("82d5b5"),Color("107969"))
	if host.bootstrap.character.get("phone",false):
		menu_item("Tablet" if host.bootstrap.character.get("phoneModel")=="harbor" else "Phone",phone,"P")
	if not dining:
		var person:Dictionary=host.bootstrap.character
		wallet=UI.text(stack,Rect2(),"%s  ·  LV %d  ·  $%.2f"%[person.name,person.level,person.cashCents/100.],16,PAPER,650)
		notice=UI.text(stack,Rect2(),"",15,GOLD)
		notice.clip_text=false
		notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(actions)
	actions.add_theme_constant_override("separation",8)
	card.hide()
	if dining:_build_invitation()
	resized.connect(refresh_ui_scale)
	card.resized.connect(refresh_ui_scale)
	add_to_group("ui_scale_views")
	refresh_ui_scale()

func menu_item(caption:String,callback:Callable,shortcut:String) -> Button:
	var b:=Button.new()
	b.text=caption
	b.pressed.connect(callback)
	stack.add_child(b)
	bar._style_button(b,shortcut)
	return b

func refresh_ui_scale() -> void:
	if not size.x or not size.y:return
	for p in [card,invitation]:
		if not p.is_inside_tree() or not p.size.x or not p.size.y:continue
		var top:=bar.position.y+bar.size.y*bar.scale.y+11.
		var zoom:=minf(Layout.factor(),minf((size.x-36.)/p.size.x,(size.y-28.)/p.size.y))
		p.scale=Vector2.ONE*zoom
		var h:float=p.size.y*zoom
		if top+h>size.y:top=maxf(0.,bar.position.y-11.-h)
		p.position=Vector2(18. if p==invitation else size.x-p.size.x*zoom-18.,top)
		Layout.place(p,"invitation" if p==invitation else "guest_card",size)

func open_sheet(file:String) -> void:
	if is_instance_valid(sheet):return
	if card.visible:close()
	if game.floor_dialog_open():return
	sheet=bar.panel_for(file)
	game.current_floor.visits_blocked=true
	game.add_child(sheet)
	sheet.setup(game)
	sheet.tree_exited.connect(resume,CONNECT_ONE_SHOT)

func resume() -> void:
	sheet=null
	if is_inside_tree() and is_instance_valid(game.current_floor):game.current_floor.visits_blocked=game._blocking_panel_open()

func menu_book() -> void:
	close()
	if is_instance_valid(game.guest_orders):game.guest_orders.toggle_book()

func phone() -> void:
	close()
	game.shift_phone()

func change_seat() -> void:
	close()
	game.current_floor.guest_view.toggle_seat()

func sync_controls() -> void:
	if not dining or not is_instance_valid(game.current_floor):return
	var visit=game.current_floor.guest_view
	book.visible=is_instance_valid(game.guest_orders) and game.guest_orders.available
	if book.visible:book.text="Lower menu" if game.guest_orders.raised else "Read menu"
	seat.visible=is_instance_valid(visit) and visit.seat_button.visible
	if seat.visible:seat.text="Return to seat" if visit.walking else "Stand up"

func _build_invitation() -> void:
	invitation.name="TableInvitation"
	add_child(invitation)
	invitation.resized.connect(refresh_ui_scale)
	invitation.custom_minimum_size.x=290
	var skin:=UI.box(bar.NAVY,Color("59898e"),14)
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

func review_check() -> void:
	if not dining or game.leaving_shift:return
	if card.visible:close()
	if game.floor_dialog_open():return
	stack.hide()
	receipt.show()
	settle.text="Leave restaurant"
	card.size=Vector2.ZERO
	toggle()
	sync_table(game.latest_snapshot.get("visit",{}))
	stay.grab_focus()

func _settle() -> void:
	if not receipt.visible or game.leaving_shift:return
	settle.disabled=true
	stay.disabled=true
	settle.text="Settling…"
	game.request_leave_shift()

func checkout_failed(reason:String) -> void:
	stay.disabled=false
	settle.disabled=false
	settle.text="Try again"
	terms.text=reason

func sync_table(v:Dictionary) -> void:
	if card.visible:sync_controls()
	if not dining:return
	if receipt.visible and not game.leaving_shift and settle.text!="Try again":
		var prepaid:=0
		var pending:=0
		for line:Dictionary in v.get("lines",[]):
			if line.get("refunded",false):continue
			prepaid+=int(line.priceCents)
			if not line.get("delivered",false):pending+=int(line.priceCents)
		var finished:bool=v.get("stage","") in ["paid","closed"]
		check_total.text=("Settled    " if finished else "Already paid    ")+UI.money(int(v.get("total",0)) if finished else prepaid)
		terms.text="You can leave now. Nothing else is due."
		if pending and not finished:
			terms.text="Undelivered items are refunded when your check closes. No second charge."
		if v.has("seat") and not finished:terms.text+=" Your companions can stay and finish their meal."
		settle.text="Leave restaurant"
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
	people.reparent(bar.row,false)
	bar._style_button(people)
	bar.row.move_child(trigger,-1)
	for button:Button in actions.get_children():
		button.size_flags_horizontal=SIZE_EXPAND_FILL
		bar._style_button(button)
		button.pressed.connect(close)
	if not dining:toggle()

func toggle() -> void:
	if card.visible:
		close()
		return
	if game.floor_dialog_open():return
	sync_controls()
	card.show()
	bar.expanded(not dining or not receipt.visible)
	refresh_ui_scale()
	mouse_filter=MOUSE_FILTER_STOP
	if dining:game.current_floor.visits_blocked=true

func close() -> void:
	if dining and game.leaving_shift:return
	card.hide()
	if dining:
		receipt.hide()
		stack.show()
		card.size=Vector2.ZERO
	bar.expanded(false)
	mouse_filter=MOUSE_FILTER_IGNORE
	if dining and is_instance_valid(game.current_floor):
		game.current_floor.visits_blocked=game._blocking_panel_open()

func _input(event:InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not is_visible_in_tree():return
	if dining and receipt.visible:
		if event.is_action_pressed("ui_cancel") or Bindings.code(event)==KEY_TAB:
			close()
			get_viewport().set_input_as_handled()
		return
	if event.get_modifiers_mask() or (game.floor_dialog_open() and not card.visible):return
	if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:return
	match Bindings.code(event):
		KEY_TAB:toggle()
		KEY_I:open_sheet("field_inventory")
		KEY_C:open_sheet("duty_character")
		KEY_M:
			if not dining or not card.visible or not book.visible:return
			menu_book()
		KEY_F:
			if not dining or not card.visible or not seat.visible:return
			change_seat()
		_:return
	get_viewport().set_input_as_handled()

func _gui_input(event:InputEvent) -> void:
	if card.visible and event is InputEventMouseButton and event.pressed:
		close()
		accept_event()
