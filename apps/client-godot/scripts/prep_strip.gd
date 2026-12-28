extends PanelContainer
## Service opens on the server. The countdown only controls the local offer.
const UI:=preload("res://scripts/atlas_ui.gd")
const GOLD:=Color("ffd293")
const MINT:=Color("a0f1d4")
var game
var clock: Label
var notice: Label
var declare: Button
var confirm: Button
var cancel: Button
var shift_id:=""
var offset:=0
var until:=0
var seconds:=-1
var eligible:=false
var closed:=false
var asking:=false
var seating: HBoxContainer
var limits:={}
var limit:=8
var can_seat:=false
var can_edit_menu:=false
var circulation:=0
var seated:=0
var lobby_size:=0
var npc_house:=false
var seating_request:=""
var plan_button: Button
var plan
var manual:=false
var balance: Dictionary={}
var last_minutes:=0
var seating_lead:=0
var locked:=false
var reached:=false
var expanded:=false
var stock_button: Button
var alert: Dictionary={}
var no_stock:=false
var in_cooler:=false
var has_whole:=false
var pending:=false
var error:=""

func _ready() -> void:
	name="PrepStrip"
	hide()
	set_process(false)
	var style:=UI.box(Color("143f58"),Color("337084"),18)
	style.set_content_margin_all(4)
	style.content_margin_left=16
	add_theme_stylebox_override("panel",style)
	var column:=VBoxContainer.new()
	add_child(column)
	var row:=HFlowContainer.new()
	row.add_theme_constant_override("h_separation",6)
	row.add_theme_constant_override("v_separation",6)
	column.add_child(row)
	clock=UI.text(row,Rect2(),"",18,GOLD,810)
	clock.name="PrepClock"
	clock.custom_minimum_size=Vector2(132,31)
	notice=UI.text(row,Rect2(),"",16,Color("e5f5fc"),620)
	notice.name="PrepNotice"
	notice.custom_minimum_size.x=180
	notice.size_flags_horizontal=SIZE_EXPAND_FILL
	notice.mouse_filter=MOUSE_FILTER_PASS
	notice.clip_text=true
	notice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	plan_button=_button(row,"ShiftPlan","Shift plan",139,_toggle_plan)
	plan_button.tooltip_text="See current sales and costs. Set a time to stop seating so the crew can finish current tables."
	plan=preload("res://scripts/service_plan.gd").new()
	column.add_child(plan)
	plan.schedule.connect(_schedule)
	seating=HBoxContainer.new()
	row.add_child(seating)
	for cap in [8,3,0]:
		var text: String={8:"Open",3:"Limit to 3",0:"Pause seating"}[cap]
		var b:=_button(seating,"Seat%d"%cap,text,{8:86,3:112,0:153}[cap],_seat.bind(cap))
		b.tooltip_text={
			8:"Accept new parties at free tables, up to eight groups at once.",
			3:"Accept new parties only while fewer than three tables are in service.",
			0:"Finish seated parties. New guests can go to competitors. Operating costs continue."
		}[cap]
		limits[cap]=b
	stock_button=_button(row,"OrderStock","Kitchen stock",168,_stock)
	UI.primary(stock_button)
	declare=_button(row,"DeclareTraining","Training only…",172,_ask)
	confirm=_button(row,"ConfirmTraining","Confirm training",175,_confirm)
	cancel=_button(row,"CancelTraining","Cancel",113,_cancel)
	UI.primary(confirm)

func _button(row: Container,key: String,caption: String,width: int,callback: Callable) -> Button:
	var button:=UI.button(row,Rect2(),caption,callback,16)
	button.name=key
	button.custom_minimum_size=Vector2(width,32)
	return button

func setup(host,snapshot: Dictionary) -> void:
	game=host
	shift_id=game.current_shift_id
	game.realtime.command_acknowledged.connect(_seat_reply)
	game.realtime.command_rejected.connect(_seat_reply)
	game.realtime.realtime_error.connect(func(_reason):seating_request="")
	refresh(snapshot)

func _seat(value: int) -> void:
	if not can_seat or locked or seating_request or limit==value or game.current_shift_id!=shift_id:return
	seating_request=game.realtime.send_command("shift.seating",shift_id,{"limit":value})
	_render()

func _toggle_plan() -> void:
	expanded=not expanded
	_render()

func _schedule(minutes: int) -> void:
	if not can_seat or locked or seating_request or game.current_shift_id!=shift_id or last_minutes==minutes:return
	seating_request=game.realtime.send_command("shift.seating",shift_id,{"lastSeatingMinutes":minutes})
	_render()

func _seat_reply(id: String,_result) -> void:
	if id!=seating_request:return
	seating_request=""
	if visible:_render()

func refresh(snapshot: Dictionary) -> void:
	var shift: Dictionary=snapshot.get("shift",{})
	npc_house=snapshot.get("restaurant",{}).get("isNpc",false)
	lobby_size=0
	for group in shift.get("openingQueue",[]):
		if int(group.get("arrivedAt",0))<=int(snapshot.get("serverTime",0)):lobby_size+=int(group.size)
	reached=shift.get("lastSeatingReached",false)
	if shift.get("id")!=shift_id or shift.get("state")!="open" or (npc_house and not shift.get("prepUntil") and not lobby_size and not reached):
		_reset()
		return
	closed=closed or shift.get("closedTraining",false)
	until=int(shift.prepUntil) if shift.get("prepUntil") else 0
	offset=int(snapshot.serverTime)-Time.get_ticks_msec()
	manual=shift.get("manualClose",false)
	eligible=not npc_house and snapshot.get("canDeclareTraining",false)
	limit=int(shift.get("seatingLimit",8))
	last_minutes=int(shift.get("lastSeatingMinutes",0))
	seating_lead=int(shift.get("seatingLeadMinutes",0))
	locked=shift.get("seatingLocked",false)
	balance=snapshot.get("balance",{})
	var proprietor: bool=snapshot.restaurant.get("ownerCharacterId")==game.bootstrap.character.id
	can_seat=not npc_house and (game.current_role_id=="manager" or proprietor)
	can_edit_menu=game.current_role_id in ["chef","manager"] or (not npc_house and proprietor)
	plan.staffing(game,snapshot.restaurant,proprietor,until>0 and not closed)
	var parties:Array=snapshot.get("parties",[])
	circulation=parties.size()
	seated=_seated_parties(parties,snapshot.get("hostStand",{}))
	alert={} if npc_house else snapshot.get("stockAlert",{})
	no_stock=snapshot.has("proteinDrawer") and not snapshot.proteinDrawer.any(func(p):return p.portions>0)
	in_cooler=snapshot.get("drawers",[]).any(func(d):return d.kind=="protein" and d.items.any(func(p):return p.reserve>0))
	has_whole=snapshot.get("wholeStock",[]).any(func(p):return p.units>0)
	if not eligible:asking=false
	_render()

# A party can hold several tables before anyone sits down. The floor plan
# marks actual seats. Older snapshots only list parties in the host rotation.
static func _seated_parties(parties:Array,stand:Dictionary) -> int:
	var floor_plan:=stand.has("floorTables")
	var sitting:={}
	for row in stand.get("floorTables",stand.get("tables",[])):
		if not row is Dictionary or not row.get("partyId"):continue
		if row.get("sat",not floor_plan and not row.get("held",false)):sitting[row.partyId]=true
	var count:=0
	var has_plan:=floor_plan or stand.has("tables")
	for party in parties:
		if not party is Dictionary:continue
		var sat:bool=sitting.has(party.get("id")) if has_plan else party.get("state")!="waiting"
		if sat:count+=1
	return count

func _reset() -> void:
	hide()
	asking=false
	eligible=false
	set_process(false)

func _left() -> int:
	var now:=Time.get_ticks_msec()+offset
	return maxi(0,ceili((until-now)/1000.))

func _process(_delta: float) -> void:
	if seconds!=_left():_render()

func _render() -> void:
	seconds=_left()
	if not closed and not seconds and not alert and not can_seat and not lobby_size and limit==8:
		_reset()
		return
	show()
	set_process(not closed and seconds>0)
	var controls:=can_seat and not closed and not asking and not pending
	seating.visible=controls and not locked
	plan_button.visible=controls and not balance.is_empty()
	plan.visible=plan_button.visible and expanded
	plan_button.text="Hide plan" if plan.visible else "Shift plan" if not last_minutes or locked else "Plan  ·  %d min"%(seating_lead+last_minutes)
	if plan.visible:plan.refresh(balance,last_minutes,limit==0,seating_request!="",seating_lead,locked,manual)
	if seating.visible:
		for value in limits:
			var b: Button=limits[value]
			var active: bool=value==limit
			b.disabled=active or seating_request!=""
			var color:=Color("fbd294") if value==0 else MINT
			b.add_theme_stylebox_override("disabled",UI.box(color if active else Color("28546d"),Color.TRANSPARENT,16))
			b.add_theme_color_override("font_disabled_color",Color("123652") if active else GOLD)
	stock_button.visible=not closed and alert.get("canOrder",false) and not asking and not pending
	stock_button.text="Stock the kitchen" if alert.get("instant") else "Kitchen stock"
	clock.text="Training only" if closed else "Doors in %d:%02d"%[floori(seconds/60.),seconds%60]
	if not closed and not seconds:
		clock.text="Stock forecast" if alert.get("minutesLeft") else "Low stock" if alert.get("free",0)>0 else "Seating paused" if alert or limit==0 else "Seating"
		if locked:clock.text="Last seating"
	clock.add_theme_color_override("font_color",MINT if closed else GOLD)
	declare.visible=eligible and not closed and not asking and not pending
	confirm.visible=eligible and not closed and asking and not pending
	cancel.visible=confirm.visible
	if closed:
		notice.text="No guests this hour."
	elif pending:
		notice.text="Confirming the training hour…"
	elif asking:
		notice.text="Use this month’s training hour? No sales. The restaurant still pays operating costs."
	elif error:
		notice.text=error
	elif locked:
		notice.text="No new arrivals. Finish current tables and cleanup." if circulation else "No new arrivals. Finish cleanup before clocking out."
	elif reached:
		notice.text="Seating stopped early." + (" Choose Open to resume until %d min before close."%seating_lead if can_seat and seating_lead else " Finish current tables.")
	elif seconds and no_stock and in_cooler and not alert:
		notice.text="Refill the protein drawer from the walk-in."
	elif npc_house:
		notice.text="Prep time" if seconds else "Doors open"
	elif alert.has("alternative"):
		var dish: Dictionary=alert.alternative
		var remaining: String="%d main%s left"%[alert.free,"s" if alert.free!=1 else ""] if alert.free else "Sold out"
		if alert.get("minutesLeft"):remaining+=" (~%d min)"%alert.minutesLeft
		notice.text="%s  ·  %s × %d in stock  ·  %s"%[remaining,dish.label,dish.portions,"Edit menu" if can_edit_menu else "Ask the chef"]
	elif alert.get("minutesLeft"):
		notice.text="%d mains left. About %d min at this pace. "%[alert.free,alert.minutesLeft]
		if alert.canPrep:notice.text+="Portion whole cuts at prep."
		elif can_seat and limit==8:notice.text+="Limit seating to stretch supplies."
		elif can_seat:notice.text+="Pause seating to slow demand."
		else:notice.text+="Ask the manager to slow seating."
	elif alert:
		if alert.free:
			notice.text="%d main%s left. "%[alert.free,"s" if alert.free!=1 else ""]
		else:
			notice.text="No mains for new orders. "
		if alert.canPrep:notice.text+="Portion whole cuts at prep."
		elif not alert.canOrder:notice.text+="Ask the owner or a chef to stock the kitchen."
		elif alert.instant:notice.text+="The first delivery is instant."
		else:notice.text+="Check deliveries or change the menu."
	elif limit==0:
		notice.text="New arrivals paused. Operating costs continue."
	elif not seconds:
		var waiting_count:=circulation-seated
		var summary:="1 party seated" if seated==1 else "%d parties seated"%seated
		if waiting_count:
			summary=("1 party waiting" if waiting_count==1 else "%d parties waiting"%waiting_count)+("   ·   "+summary if seated else "")
		notice.text=summary+"   ·   "+("Last seating %d min before close."%(seating_lead+last_minutes) if seating_lead else "Slow arrivals to give the kitchen time to catch up.")
	elif limit==3:
		notice.text="Up to three parties at once."
	elif no_stock and has_whole:
		notice.text="Empty protein drawer. Portion whole cuts at prep."
	elif no_stock:
		notice.text="Order cuts from the office computer." if can_edit_menu else "Out of protein. Ask the chef to restock."
	else:
		notice.text="Prep time"
	if lobby_size and not closed and not asking and not pending and not error:
		var waiting:="%d guest%s outside"%[lobby_size,"" if lobby_size==1 else "s"]
		notice.text=waiting if notice.text in ["Prep time","Doors open"] else waiting+"   ·   "+notice.text
	notice.tooltip_text=notice.text
	notice.add_theme_color_override("font_color",Color("ffb8a5") if error and not closed else Color("e5f5fc"))

func _stock() -> void:
	if game.current_shift_id==shift_id and alert.get("canOrder"):game.open_kitchen_stock()

func _ask() -> void:
	if not eligible or pending or closed or not _left():return
	asking=true
	error=""
	_render()
	cancel.grab_focus()

func _cancel() -> void:
	asking=false
	_render()
	if declare.visible:declare.grab_focus()

func _confirm() -> void:
	if not asking or not eligible or pending or closed or not _left() or game.current_shift_id!=shift_id:return
	asking=false
	pending=true
	_render()
	game.api.post_json("/v1/shift/training",{"shiftId":shift_id},_response)

func _response(ok: bool,data: Dictionary,status: int) -> void:
	if not is_inside_tree() or game.current_shift_id!=shift_id:return
	pending=false
	if ok and data.get("closedTraining",false):
		closed=true
	elif not closed:
		error=data.get("error",{}).get("message","Could not reserve the training hour.")
		if not status:error="Connection interrupted. Check the shift status and try again."
		game.show_status(error)
	if visible or closed:_render()
