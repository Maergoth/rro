extends RefCounted
const Bindings=preload("res://scripts/control_bindings.gd")
## Read only the requests returned to this employee in the private shift view.
const UI=preload("res://scripts/atlas_ui.gd")

static func _key(event:InputEvent,button:Button) -> void:
	if event is InputEventKey and event.pressed and Bindings.code(event)==KEY_E:
		button.accept_event()
		if not event.echo:button.pressed.emit()

static func _resolve(game,dialog:Control,party_id:String,object_id:String) -> void:
	if dialog.is_queued_for_deletion():return
	game.realtime.send_command("table.resolve",game.current_shift_id,{"partyId":party_id,"objectId":object_id})
	dialog.queue_free()

static func open(game,object_id:String,guest:Dictionary={}) -> void:
	if game.has_node("GuestRequests"):return
	var dialog:=Control.new()
	dialog.name="GuestRequests"
	UI.place(game,dialog,Rect2(0,0,1600,900))
	dialog.mouse_filter=Control.MOUSE_FILTER_STOP
	var rows: Array=[]
	if not guest.is_empty():rows.append(guest)
	else:
		for party in game.latest_snapshot.parties:
			if party.get("checkInRequest"):rows.append(party.checkInRequest)
	var height:=minf(550.,maxf(140.,rows.size()*86.))
	var panel:=Panel.new()
	UI.place(dialog,panel,Rect2(448,390-height*.5,704,height+120))
	panel.add_theme_stylebox_override("panel",UI.box(Color("102b39"),Color("77bfb4"),22,2))
	UI.text(panel,Rect2(26,10,548,55),"Guest requests" if guest.is_empty() else "Table %s   ·   Seat %d"%[guest.tableLabel,guest.seat],25,UI.GOLD,760)
	var done:=UI.button(panel,Rect2(575,14,110,44),"Close",dialog.queue_free,18)
	done.grab_focus()
	done.gui_input.connect(_key.bind(done))
	if not guest.is_empty():
		var quote:="“Could you have the %s remade?”" if guest.kind=="remake" else "“Could you take the %s off my bill?”"
		UI.text(panel,Rect2(26,74,650,62),quote%guest.dish,22,UI.PAPER,660).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		UI.text(panel,Rect2(26,160,650,50),"Handle this request at the POS.",18,Color("b6f0d6"),530)
		return
	var scroll:=ScrollContainer.new()
	UI.place(panel,scroll,Rect2(19,78,672,height))
	var body:=Control.new()
	body.custom_minimum_size=Vector2(640,rows.size()*86.)
	scroll.add_child(body)
	if rows.is_empty():UI.text(body,Rect2(10,10,500,40),"No pending requests",18)
	for i in rows.size():
		var order:Dictionary=rows[i]
		var y:=i*86
		UI.text(body,Rect2(8,y,360,31),"%s    ·    Seat %d"%[order.tableLabel,order.seat],17,UI.GOLD,650)
		UI.text(body,Rect2(8,y+31,370,42),order.dish,19,UI.PAPER,630)
		var label:="Send remake" if order.kind=="remake" else "Remove $%.2f"%(order.creditCents*.01)
		var button:=UI.button(body,Rect2(392,y+8,242,54),label,_resolve.bind(game,dialog,order.partyId,object_id),18)
		UI.skin(button,Color("01777b"),Color.TRANSPARENT,Color("00978c"),18)
		button.gui_input.connect(_key.bind(button))
		if i==0:button.grab_focus()
