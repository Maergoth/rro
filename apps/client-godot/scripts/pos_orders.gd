extends VBoxContainer
signal start_task(id:String)
signal check_action(party:String,action:String,percent:int,total:int)
## One server-issued check per seated party, even across joined tables.
const UI=preload("res://scripts/atlas_ui.gd")
const MINT:=Color("8de2d2")
const PAPER:=Color("edf6ee")
const GOLD:=Color("ffd38a")
var tables:Dictionary
var party_labels:Dictionary={}
var loaded:bool
var checks:Dictionary={}
var jobs:Array=[]
var round_state:Dictionary={}
var snapshot_data:Dictionary={}
var game
var terminal:Dictionary={}
var _selected:Array=[]
var floor_plan:Control
var discount_choices:HBoxContainer

func step_back() -> bool:
	if round_state.has("move"):
		_cancel_move()
	elif is_instance_valid(discount_choices) and discount_choices.visible:
		discount_choices.hide()
	elif round_state.get("open",false):
		_select_round(false)
	elif _selected:
		floor_plan.select("")
	else:return false
	return true

func bind_rounds(host,place:Dictionary,state:Dictionary) -> void:
	game=host
	terminal=place
	round_state=state
	if is_instance_valid(game.realtime) and game.realtime.has_signal("command_acknowledged"):
		game.realtime.command_acknowledged.connect(_response)
		game.realtime.command_rejected.connect(_response)

# Watch the selected check. A new glass at another table must not interrupt
# the operator choosing a drink or checking an ID.
static func round_data(snapshot:Dictionary,party:String) -> Array:
	var bar:Dictionary=snapshot.get("bar",{})
	if not party or not bar:return []
	return [bar.get("menu",[]),bar.get("ids",[]).filter(func(r):return r.partyId==party),
		bar.get("orders",[]).filter(func(r):return r.partyId==party)]

func setup(plan,snapshot:Dictionary,selection:String,tickets:Array=[]) -> void:
	name="PosOrders"
	custom_minimum_size.x=330
	add_theme_constant_override("separation",8)
	tables=plan.tables
	floor_plan=plan
	snapshot_data=snapshot
	for row in snapshot.hostStand.tables:
		party_labels[row.partyId]=row.tableLabel.replace("+"," + ")
	loaded=snapshot.has("posChecks")
	jobs=tickets
	for bill in snapshot.get("posChecks",[]):checks[bill.partyId]=bill
	plan.set_drag_forwarding(Callable(),_can_drop_table,_drop_table)
	plan.table_selected.connect(_show_table)
	plan.select(selection)

func _line(container:Container,value:String,tint:Color,pt:int,width:int) -> Label:
	var line:=Label.new()
	line.custom_minimum_size.x=width
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.text=value
	line.add_theme_font_override("font",UI.font(720))
	line.add_theme_font_size_override("font_size",pt)
	line.add_theme_color_override("font_color",tint)
	container.add_child(line)
	return line

func _action(parent:Control,caption:String,handler:Callable,accent:=false) -> Button:
	var btn:=UI.button(parent,Rect2(),caption,handler,16)
	btn.custom_minimum_size=Vector2(0,41)
	btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	UI.skin(btn,Color("13776d") if accent else Color("204a5d"),Color("459489"),Color("286879"),10)
	for key in ["font_color","font_pressed_color","font_hover_color"]:btn.add_theme_color_override(key,PAPER)
	return btn

func _receipt(party:String,bill:Dictionary) -> void:
	var total:=int(bill.totalCents)
	var printed:bool=bill.get("printedAt")!=null
	var strip:=VBoxContainer.new()
	var slip:=PanelContainer.new()
	var bg:=UI.box(Color("fff9e9"),Color("e4c987"),6)
	bg.set_content_margin_all(12)
	slip.add_theme_stylebox_override("panel",bg)
	add_child(slip)
	slip.add_child(strip)
	var ink:=Color("173747")
	var seats:Array=bill.get("seatCents",[])
	var title:="PRINTED CHECK" if printed else "OPEN CHECK"
	_line(strip,title,Color("197365"),15,302)
	if bill.get("ready"):
		var hint:="Print this check, then take it to the guests."
		if bill.locked:hint="Payment in progress with the guests."
		elif printed or snapshot_data.layout.get("pos",{}).get("tablets"):
			hint="Present the check at %s."%party_labels.get(party,"the table")
		_line(strip,hint,Color("197365"),16,302)
	if bill.get("editable",false) and bill.get("lines"):
		_line(strip,"Drag an item to a seat or a table on the plan.",Color("526875"),14,302)
	if bill.get("coverCents",0):_line(strip,"Meal cover     $%.2f"%(bill.coverCents/100.),ink,16,302)
	if bill.get("legacyCents",0):_line(strip,"House orders     $%.2f"%(bill.legacyCents/100.),ink,16,302)
	var grouped:={}
	for entry in bill.get("lines",[]):
		var seat:=int(entry.get("seat",0))
		if not grouped.has(seat):grouped[seat]=[]
		grouped[seat].append(entry)
	for seat in range(seats.size()+1):
		if seat>0:
			var header:=_line(strip,"Seat %d     $%.2f"%[seat,int(seats[seat-1])/100.],ink,16,302)
			var band:=UI.box(Color("dfeee7"),Color.TRANSPARENT,5)
			band.set_content_margin_all(5)
			header.add_theme_stylebox_override("normal",band)
			header.mouse_filter=MOUSE_FILTER_PASS
			header.set_drag_forwarding(Callable(),_can_drop_seat.bind(seat),_drop_seat.bind(seat))
		for entry in grouped.get(seat,[]):
			_charge(strip,entry,bill,seat)
	if bill.get("creditCents",0):_line(strip,"Credits     −$%.2f"%(bill.creditCents/100.),ink,16,302)
	if bill.percent:_line(strip,"Discount %d%%     −$%.2f"%[int(bill.percent),bill.discountCents/100.],Color("197365"),16,302)
	if bill.has("requestedChecks"):
		_line(strip,"Requested checks",Color("197365"),15,302)
		for group in bill.requestedChecks:
			var places:="Seat %d"%group.from if group.from==group.to else "Seats %d–%d"%[group.from,group.to]
			_line(strip,"%s     $%.2f"%[places,int(group.cents)/100.],ink,15,302)
	_line(strip,"Total     $%.2f"%(total/100.),ink,22,302)
	var actions:=HBoxContainer.new()
	add_child(actions)
	_action(actions,"Reprint" if printed else "Print check",check_action.emit.bind(party,"print",0,total),not printed)
	if not bill.percent and not bill.get("recoveryCents",0) and not bill.locked and total>0:
		var opts:=HBoxContainer.new()
		discount_choices=opts
		add_child(opts)
		var discount:=_action(actions,"Discount",func():opts.visible=not opts.visible)
		discount.tooltip_text="One discount per check. The restaurant covers it."
		opts.hide()
		for percent:int in [5,10,20]:
			var cents:=roundi(total*percent/100.)
			var btn:=_action(opts,"%d%%  −$%.2f"%[percent,cents/100.],check_action.emit.bind(party,"discount",percent,total))
			btn.disabled=cents==0
			btn.tooltip_text="Apply once. The guests can gain up to %d happiness."%int(percent*.4)

func _charge(strip:VBoxContainer,entry:Dictionary,bill:Dictionary,seat:int) -> void:
	var label:=str(entry.label)
	if int(entry.quantity)>1:label="%d × %s"%[entry.quantity,label]
	elif not seat:label="Table · "+label
	var price:="Included" if not entry.totalCents else "$%.2f"%(int(entry.totalCents)/100.)
	var movable:bool=bill.get("editable",false) and entry.has("lineId") and not round_state.get("pending")
	var row:=_line(strip,("≡  " if movable else "")+label+"    "+price,Color("173747"),15,302)
	if entry.get("refunded",false):_line(strip,"    Refunded",Color("9b4826"),14,302)
	if entry.get("modifier") and entry.modifier!="As served" and entry.modifier!="Seat %d"%seat:
		_line(strip,"    "+entry.modifier,Color("516674"),14,302)
	if not movable:return
	row.custom_minimum_size.y=27
	row.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	row.mouse_filter=MOUSE_FILTER_PASS
	row.mouse_default_cursor_shape=CURSOR_DRAG
	row.tooltip_text="Drag to a seat heading or another open table"
	row.set_drag_forwarding(_lift.bind(entry,row),_can_drop_seat.bind(seat),_drop_seat.bind(seat))

func _lift(_point:Vector2,entry:Dictionary,row:Control) -> Dictionary:
	var tag:=Label.new()
	tag.text="%s    $%.2f"%[entry.label,int(entry.totalCents)/100.]
	tag.add_theme_font_override("font",UI.font(720))
	tag.add_theme_color_override("font_color",PAPER)
	var skin:=UI.box(Color("115864"),MINT,9,2)
	skin.set_content_margin_all(10)
	tag.add_theme_stylebox_override("normal",skin)
	row.set_drag_preview(tag)
	return {"partyId":round_state.party,"lineId":entry.lineId,"revision":entry.revision,
		"totalCents":checks[round_state.party].totalCents,"from":int(entry.get("seat",0)),"label":entry.label}

func _valid_move(data:Variant,destination:String) -> bool:
	if not data is Dictionary or data.get("partyId")!=round_state.get("party") or round_state.get("pending"):return false
	if not checks.get(destination,{}).get("editable",false):return false
	var source:Dictionary=checks.get(data.partyId,{})
	if not source.get("editable",false) or source.totalCents!=data.get("totalCents"):return false
	for entry in source.lines:
		if entry.has("lineId") and entry.lineId==data.get("lineId") and entry.revision==data.get("revision"):return true
	return false

func _can_drop_seat(_point:Vector2,data:Variant,seat:int) -> bool:
	return seat>0 and _valid_move(data,round_state.party) and seat!=data.from

func _drop_seat(point:Vector2,data:Variant,seat:int) -> void:
	if _can_drop_seat(point,data,seat):_move(data,round_state.party,seat)

func _can_drop_table(point:Vector2,data:Variant) -> bool:
	var id:String=floor_plan._table_at(point)
	floor_plan._hover(id)
	return not id.is_empty() and _valid_move(data,str(tables[id].party))

func _drop_table(point:Vector2,data:Variant) -> void:
	if not _can_drop_table(point,data):return
	var target:String=tables[floor_plan._table_at(point)].party
	if checks[target].seatCents.size()==1:
		_move(data,target,1)
		return
	round_state.move=data.merged({"target":target,"toTotal":checks[target].totalCents})
	floor_plan.select(floor_plan.selected)

func _seat_choice(data:Dictionary) -> void:
	_line(self,"Move "+str(data.label)+" to "+str(party_labels.get(data.target,"this table")),PAPER,19,330)
	var seats:=GridContainer.new()
	add_child(seats)
	seats.columns=3
	for n in checks[data.target].seatCents.size():
		var btn:=_action(seats,"Seat %d"%(n+1),_move.bind(data,data.target,n+1),true)
		btn.disabled=data.partyId==data.target and data.from==n+1
	_action(self,"Cancel",_cancel_move)

func _cancel_move() -> void:
	round_state.erase("move")
	_show_table(_selected)

func _move(data:Dictionary,target:String,seat:int) -> void:
	if not _valid_move(data,target):return
	if terminal.has("point") and not game.current_floor.floor_hud._in_reach(terminal):return
	var payload:={"partyId":data.partyId,"action":"move","lineId":data.lineId,"revision":data.revision,
		"seat":seat,"totalCents":data.totalCents,"toPartyId":target,"toTotalCents":checks[target].totalCents}
	if terminal.has("objectId"):payload.objectId=terminal.objectId
	round_state.erase("move")
	round_state.moving="%s   ·   %s   ·   Seat %d"%[data.label,party_labels.get(target,"Table"),seat]
	round_state.pending=game.realtime.send_command("table.receipt",game.current_shift_id,payload)
	_show_table(_selected)

func _enter_order(task_id:String,party:String) -> void:
	# A joined party can be opened from any of its map labels. Carry over
	# the actual table clicked, even if a different one leads the group.
	if game and is_instance_valid(game.current_task_panel) and tables.has(floor_plan.selected):
		var table:Dictionary=tables[floor_plan.selected]
		var number:=int(str(table.label).trim_prefix("T"))
		if table.party==party and number>0:
			var entries:Dictionary=game.current_task_panel.get_meta("table_entries",{})
			entries[party]={"tableNumber":number}
			game.current_task_panel.set_meta("table_entries",entries)
	start_task.emit(task_id)

func _show_table(ids:Array) -> void:
	discount_choices=null
	_selected=ids
	var party:String=str(tables[ids[0]].party) if ids and tables[ids[0]].party else ""
	if round_state.get("party")!=party:
		var rings:Dictionary=round_state.get("rings",{})
		round_state.clear()
		round_state.merge({"party":party,"seat":1,"open":false,"group":"","rings":rings})
	round_state.data=round_data(snapshot_data,party)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if not ids:
		_line(self,"Select a table to see its guest check.",MINT,18,330)
		var listed:={}
		for job in jobs:
			if listed.has(job.partyId):continue
			listed[job.partyId]=true
			_line(self,str(party_labels.get(job.partyId,""))+("   ·   Enter order" if job.context.get("deferredOrder") else "   ·   Print check"),PAPER,16,330)
		for id in checks:
			if not listed.has(id) and checks[id].get("ready") and not checks[id].locked:
				_line(self,str(party_labels.get(id,""))+"   ·   Present at table",MINT,16,330)
		return
	var first:Dictionary=tables[ids[0]]
	_line(self,party_labels.get(first.party,first.label),GOLD,22,330)
	if not loaded:
		_line(self,"Checking orders…",PAPER,17,330)
		return
	if round_state.has("move"):
		var target:Dictionary=round_state.move
		if _valid_move(target,target.target) and target.toTotal==checks[target.target].totalCents:
			_seat_choice(target)
			return
		round_state.erase("move")
		round_state.feedback="Check changed. Review the item before moving it."
	if round_state.has("moving"):_line(self,"Moving item…",MINT,15,330)
	elif round_state.get("feedback"):_line(self,round_state.feedback,MINT,15,330)
	var bill:Dictionary=checks.get(first.party,{})
	if game and round_state.data:_served_glasses()
	if game and bill.get("canOrderBar",false) and round_state.data and round_state.data[0]:
		var tabs:=HBoxContainer.new()
		add_child(tabs)
		_action(tabs,"Check",_select_round.bind(false),not round_state.open)
		_action(tabs,"Bar round",_select_round.bind(true),round_state.open)
		if round_state.open:
			_bar_round()
			return
	var pending:Dictionary={}
	for job in jobs:
		if job.get("partyId")!=first.party:continue
		if job.context.get("deferredOrder"):
			if pending.is_empty() or job.context.get("dinnerTray",0)<pending.context.get("dinnerTray",0):pending=job
	if pending:_action(self,"Enter order",_enter_order.bind(pending.id,party),true)
	if checks.has(first.party):_receipt(first.party,checks[first.party])
	else:_line(self,"No orders entered.",PAPER,17,330)

func _select_round(show_bar:bool) -> void:
	round_state.open=show_bar
	_show_table(_selected)

func _seat(n:int) -> void:
	round_state.seat=n
	_show_table(_selected)

func _category(group:String) -> void:
	round_state.group=group
	_show_table(_selected)

func _needs_charge(item:Dictionary) -> bool:
	return item.get("status")=="served" and int(item.get("pendingPriceCents",0))>0 and int(item.get("seat",0))>0 and not str(item.get("id","")).is_empty()

# These glasses have already passed the service checks. The POS can add
# their existing charge even when this check can't start another round.
func _served_glasses() -> void:
	var seen:={}
	for item in round_state.data[2]:
		if not _needs_charge(item) or seen.has(item.id):continue
		seen[item.id]=true
		var caption:="Ring in %s · Seat %d · $%.2f"%[item.label,int(item.seat),item.pendingPriceCents*.01]
		var button:=_action(self,caption,_ring_in.bind(item.partyId,int(item.seat),item.id),true)
		button.disabled=not str(round_state.get("pending","")).is_empty() or round_state.get("rings",{}).has(item.id)
		if button.get_theme_font("font").get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>302:
			button.text=caption.replace(" · Seat ","\nSeat ")
			button.custom_minimum_size.y=57

func _ring_in(party:String,seat:int,id:String) -> void:
	if round_state.get("party")!=party or round_state.get("pending") or round_state.get("rings",{}).has(id):return
	if terminal.has("point") and not game.current_floor.floor_hud._in_reach(terminal):return
	var rows:Array=round_data(snapshot_data,party)
	if not rows or not rows[2].any(func(item):return _needs_charge(item) and item.id==id and int(item.seat)==seat):return
	var payload:={"partyId":party,"seat":seat,"servedId":id}
	if terminal.has("objectId"):payload.objectId=terminal.objectId
	round_state.pending=game.realtime.send_command("bar.order",game.current_shift_id,payload)
	if not round_state.has("rings"):round_state.rings={}
	round_state.rings[id]=round_state.pending
	round_state.feedback="Adding drink to seat %d…"%seat
	_show_table(_selected)

func _bar_round() -> void:
	var size_of_party:=0
	for p in snapshot_data.get("parties",[]):
		if p.id==round_state.party:size_of_party=int(p.size)
	if size_of_party<=0:
		_line(self,"Waiting for seats…",MINT,16,330)
		return
	var busy:bool=not str(round_state.get("pending","")).is_empty()
	var seat:=clampi(int(round_state.seat),1,size_of_party)
	var seats:=HBoxContainer.new()
	add_child(seats)
	_action(seats,"‹",_seat.bind(seat-1)).disabled=seat==1 or busy
	var count:=_line(seats,"Seat %d / %d"%[seat,size_of_party],PAPER,18,165)
	count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_action(seats,"›",_seat.bind(seat+1)).disabled=seat==size_of_party or busy
	var drinks:Array=round_state.data[2].filter(func(item):return int(item.seat)==seat)
	# A check can have several drinks in progress, but only one per guest.
	# Keep the seat controls usable while the bartender or runner has it.
	var en_route:bool=drinks.any(func(item):return item.status!="served")
	if en_route:
		_in_progress(drinks)
		_line(self,"Deliver this glass before sending another.",GOLD,16,330)
		return
	var checked:Dictionary={}
	for row in round_state.data[1]:
		if int(row.seat)==seat:checked=row
	var allowed:=false
	if not checked and round_state.data[0].any(func(item):return item.alcoholic and item.get("available",true)):
		_line(self,"Check ID at the guest’s table.",GOLD,16,330)
	elif checked:
		allowed=checked.allowed and not checked.cutOff
		var status:="Limit reached" if checked.cutOff else "ID verified" if allowed else "No alcohol"
		_line(self,"%s   ·   Age %d"%[status,int(checked.age)],MINT if allowed else GOLD,17,330)
	var categories:={}
	for item in round_state.data[0]:
		var kind:="Frozen" if item.frozen else "Zero proof" if not item.alcoholic else "Beer & wine" if item.id in ["lager","amber-ale","white-wine","red-wine"] else "Cocktails"
		if not categories.has(kind):categories[kind]=[]
		categories[kind].append(item)
	if not categories.has(round_state.group):round_state.group=categories.keys()[0]
	if categories.size()>1:
		var groups:=GridContainer.new()
		groups.columns=2 if categories.size()>3 else categories.size()
		add_child(groups)
		for key in categories:_action(groups,key,_category.bind(key),key==round_state.group)
	for item in categories[round_state.group]:
		var locked:bool=item.alcoholic and not allowed
		var sold_out:bool=not item.get("available",true)
		var title:=str(item.label)
		if item.frozen:title+="  ·  Alcohol" if item.alcoholic else "  ·  Zero proof"
		var charge:="  $%.2f"%(item.priceCents*.01)
		if sold_out:
			title=str(item.label)
			charge="   ·   Sold out"
		var button:=_action(self,title+charge,_send_bar.bind(seat,item.id,item.alcoholic))
		button.disabled=sold_out or locked or busy
		button.add_theme_color_override("font_disabled_color",Color("91aab7"))
		button.tooltip_text="Sold out" if sold_out else "Check ID first" if locked and not checked else "No alcohol for this seat" if locked else "Send to bar"
		if button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>310:
			button.add_theme_font_size_override("font_size",14)
func _in_progress(drinks:Array) -> void:
	_line(self,"Sent to bar",MINT,16,330)
	var statuses:={"waiting":"Queued","mixing":"Mixing","ready":"At pickup","carried":"On tray","served":"Served"}
	for item in drinks:
		if item.status=="served":continue
		_line(self,"%s    ·    %s"%[item.label,statuses.get(item.status,str(item.status).capitalize())],PAPER,16,330)

func _send_bar(seat:int,id:String,verified:bool) -> void:
	if round_state.get("pending"):return
	if terminal.has("point") and not game.current_floor.floor_hud._in_reach(terminal):return
	var payload:={"seat":seat,"partyId":round_state.party}
	if terminal.has("objectId"):payload.objectId=terminal.objectId
	if not id:return
	payload.merge({"drinkId":id,"verified":verified})
	round_state.pending=game.realtime.send_command("bar.order",game.current_shift_id,payload)
	_show_table(_selected)

func _response(command_id:String,_result:Variant) -> void:
	var rings:Dictionary=round_state.get("rings",{})
	var served=rings.find_key(command_id)
	if served!=null:
		# Keep the row disabled until the paid entry replaces it in a
		# snapshot, even if the operator briefly selected another table.
		if not _result is Dictionary:rings.erase(served)
		if round_state.get("pending")==command_id:
			round_state.feedback="Drink added to check." if _result is Dictionary else str(_result)
		elif is_inside_tree() and is_visible_in_tree():_show_table(_selected)
	if round_state.get("pending")!=command_id:return
	round_state.pending=""
	if round_state.has("moving"):
		round_state.feedback=("Moved "+round_state.moving) if _result is Dictionary else str(_result)
		round_state.erase("moving")
	if is_inside_tree() and is_visible_in_tree():_show_table(_selected)
