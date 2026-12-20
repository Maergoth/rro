extends VBoxContainer
signal start_task(id:String)
signal check_action(party:String,action:String,percent:int,total:int)
## An order lookup beside the floor plan. Use the snapshot clock, so local
## clock skew can't make a freshly placed order look hours old.
const UI=preload("res://scripts/atlas_ui.gd")
const MINT:=Color("8de2d2")
const PAPER:=Color("edf6ee")
const GOLD:=Color("ffd38a")
var tables:Dictionary
var party_labels:Dictionary={}
var orders:Array=[]
var loaded:bool
var offset:int
var ages:Array[Label]=[]
var next_tick:=0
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
	if is_instance_valid(discount_choices) and discount_choices.visible:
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
	loaded=snapshot.has("posHistory")
	orders=snapshot.get("posHistory",[])
	jobs=tickets
	for bill in snapshot.get("posChecks",[]):checks[bill.partyId]=bill
	offset=int(snapshot.serverTime)-Time.get_ticks_msec()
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

func _receipt(party:String,bill:Dictionary,settle:String) -> void:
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
	var by_seat:bool=seats.size()>1 and round_state.get("by_seat",false)
	var title:="PRINTED CHECK" if printed else "OPEN CHECK"
	if seats.size()>1:
		var heading:=HBoxContainer.new()
		strip.add_child(heading)
		var caption:=_line(heading,title,Color("197365"),15,172)
		caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		_action(heading,"Items" if by_seat else "By seat",_toggle_shares)
	else:_line(strip,title,Color("197365"),15,302)
	if bill.has("requestedChecks"):
		_line(strip,"Requested checks",Color("197365"),15,302)
		for group in bill.requestedChecks:
			var places:="Seat %d"%group.from if group.from==group.to else "Seats %d–%d"%[group.from,group.to]
			_line(strip,"%s     $%.2f"%[places,int(group.cents)/100.],ink,15,302)
	if by_seat:
		for index in seats.size():
			_line(strip,"Seat %d     $%.2f"%[index+1,int(seats[index])/100.],ink,16,302)
	elif bill.get("lines"):
		_line(strip,"Meal cover     $%.2f"%(bill.coverCents/100.),ink,16,302)
		for entry in bill.lines:
			var amount:="Included" if not entry.totalCents else "+$%.2f"%(entry.totalCents/100.)
			var prefix:="Seat %d · "%int(entry.seat) if entry.has("seat") else "%d × "%int(entry.quantity)
			if entry.get("shared",false):prefix="Table · "
			_line(strip,"%s%s    %s"%[prefix,entry.label,amount],ink,15,302)
			if entry.get("refunded",false):_line(strip,"    Refunded",Color("9b4826"),14,302)
			if entry.get("modifier") and entry.modifier!="As served" and entry.modifier!="Seat %d"%int(entry.get("seat",0)):
				_line(strip,"    "+entry.modifier,Color("516674"),14,302)
	elif bill.creditCents or bill.discountCents:
		_line(strip,"Subtotal     $%.2f"%((total+bill.creditCents+bill.discountCents)/100.),ink,16,302)
	if not by_seat:
		if bill.creditCents:_line(strip,"Credits     −$%.2f"%(bill.creditCents/100.),ink,16,302)
		if bill.percent:_line(strip,"Discount %d%%     −$%.2f"%[int(bill.percent),bill.discountCents/100.],Color("197365"),16,302)
	_line(strip,"Total     $%.2f"%(total/100.),ink,22,302)
	var actions:=HBoxContainer.new()
	add_child(actions)
	_action(actions,"Reprint" if printed else "Print check",check_action.emit.bind(party,"print",0,total),not printed)
	if settle and printed:_action(actions,"Split & settle",start_task.emit.bind(settle),true)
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

func _toggle_shares() -> void:
	round_state.by_seat=not round_state.get("by_seat",false)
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
		round_state.clear()
		round_state.merge({"party":party,"seat":1,"open":false,"group":""})
	round_state.data=round_data(snapshot_data,party)
	ages.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if not ids:
		_line(self,"Select a table to see its orders.",MINT,18,330)
		var listed:={}
		for job in jobs:
			if listed.has(job.partyId):continue
			listed[job.partyId]=true
			_line(self,str(party_labels.get(job.partyId,""))+("   ·   Enter order" if job.context.get("deferredOrder") else "   ·   Check ready"),PAPER,16,330)
		return
	var first:Dictionary=tables[ids[0]]
	_line(self,party_labels.get(first.party,first.label),GOLD,22,330)
	if not loaded:
		_line(self,"Checking orders…",PAPER,17,330)
		return
	var bill:Dictionary=checks.get(first.party,{})
	if game and bill.get("canOrderBar",false) and round_state.data and round_state.data[0]:
		var tabs:=HBoxContainer.new()
		add_child(tabs)
		_action(tabs,"Check",_select_round.bind(false),not round_state.open)
		_action(tabs,"Bar round",_select_round.bind(true),round_state.open)
		if round_state.open:
			_bar_round()
			return
	var settle:=""
	var pending:Dictionary={}
	for job in jobs:
		if job.get("partyId")!=first.party:continue
		if job.context.get("deferredOrder"):
			if pending.is_empty() or job.context.get("dinnerTray",0)<pending.context.get("dinnerTray",0):pending=job
		elif job.context.has("checkCents"):settle=job.id
	if pending:_action(self,"Enter order",_enter_order.bind(pending.id,party),true)
	if checks.has(first.party):_receipt(first.party,checks[first.party],settle)
	elif settle:_action(self,"Split & settle",start_task.emit.bind(settle),true)
	if checks.has(first.party):_line(self,"Order history",MINT,16,330)
	for order in orders:
		if order.tableObjectId not in ids:continue
		var row:=PanelContainer.new()
		var skin:=UI.box(Color("1b4050"),Color("325969"),10)
		skin.set_content_margin_all(10)
		row.add_theme_stylebox_override("panel",skin)
		add_child(row)
		var columns:=HBoxContainer.new()
		row.add_child(columns)
		var details:=VBoxContainer.new()
		columns.add_child(details)
		if order.get("seat"):_line(details,"Seat %d"%int(order.seat),MINT,14,206)
		_line(details,"%d × %s"%[int(order.quantity),order.label],PAPER,17,206)
		if order.get("modifier") and order.modifier!="As served":_line(details,order.modifier,GOLD,15,206)
		var age:=_line(columns,"",MINT,15,98)
		age.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		age.set_meta("at",int(order.orderedAt))
		ages.append(age)
	if not ages and not checks.has(first.party):_line(self,"No orders entered.",PAPER,17,330)
	next_tick=0
	_process(0.)

func _process(_delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if not ages or now<next_tick:return
	next_tick=now+1000
	for age in ages:
		var seconds:=maxi(0,floori((now+offset-int(age.get_meta("at")))*.001))
		age.text="%ds ago"%seconds if seconds<60 else "%dm %02ds ago"%[floori(seconds/60.),seconds%60]

func _select_round(show_bar:bool) -> void:
	round_state.open=show_bar
	_show_table(_selected)

func _seat(n:int) -> void:
	round_state.seat=n
	_show_table(_selected)

func _category(group:String) -> void:
	round_state.group=group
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
		_history(drinks)
		_line(self,"Deliver this glass before sending another.",GOLD,16,330)
		return
	var checked:Dictionary={}
	for row in round_state.data[1]:
		if int(row.seat)==seat:checked=row
	var allowed:=false
	if not checked and round_state.data[0].any(func(item):return item.alcoholic and item.get("available",true)):
		_action(self,"Check ID",_send_bar.bind(seat,"",false),true).disabled=busy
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
	_history(drinks)

func _history(drinks:Array) -> void:
	if drinks.is_empty():return
	_line(self,"Sent to bar",MINT,16,330)
	var statuses:={"waiting":"Queued","mixing":"Mixing","ready":"At pickup","carried":"On tray","served":"Served"}
	for item in drinks:
		_line(self,"%s    ·    %s"%[item.label,statuses.get(item.status,str(item.status).capitalize())],PAPER,16,330)

func _send_bar(seat:int,id:String,verified:bool) -> void:
	if round_state.get("pending"):return
	if terminal.has("point") and not game.current_floor.floor_hud._in_reach(terminal):return
	var payload:={"seat":seat,"partyId":round_state.party}
	if terminal.has("objectId"):payload.objectId=terminal.objectId
	if id:payload.merge({"drinkId":id,"verified":verified})
	round_state.pending=game.realtime.send_command("bar.order" if id else "bar.id",game.current_shift_id,payload)
	_show_table(_selected)

func _response(command_id:String,_result:Variant) -> void:
	if round_state.get("pending")!=command_id:return
	round_state.pending=""
	if is_inside_tree() and is_visible_in_tree():_show_table(_selected)
