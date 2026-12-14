extends HBoxContainer
## Optional controls for the current shift. The server decides when the door
## closes and computes the projection from the same bills as final settlement.
const UI:=preload("res://scripts/atlas_ui.gd")
const MINT:=Color("a0f1d4")
const GOLD:=Color("ffd293")
signal schedule(minutes: int)
var figures:={}
var options:={}
var staff_button
var stop:=VBoxContainer.new()

func _ready() -> void:
	name="ServicePlan"
	add_theme_constant_override("separation",10)
	for key in ["Paid guests","Sales","Crew pay","NPC pay","Service costs","Shift result","Est. closing cash"]:
		var stack:=VBoxContainer.new()
		stack.add_theme_constant_override("separation",0)
		stack.mouse_filter=MOUSE_FILTER_STOP
		stack.size_flags_horizontal=SIZE_EXPAND_FILL
		add_child(stack)
		UI.text(stack,Rect2(),key,14,Color("bbd8e4"),610)
		figures[key]=UI.text(stack,Rect2(),"",18,Color.WHITE,780)
	stop.add_theme_constant_override("separation",0)
	add_child(stop)
	UI.text(stop,Rect2(),"Stop seating before close",14,GOLD,680,HORIZONTAL_ALIGNMENT_CENTER)
	var row:=HBoxContainer.new()
	stop.add_child(row)
	for minutes in [0,2,5]:
		var b:=UI.button(row,Rect2(),"Off" if not minutes else "%d min"%minutes,schedule.emit.bind(minutes),15)
		b.name="Stop%d"%minutes
		b.custom_minimum_size=Vector2(83,29)
		options[minutes]=b
	staff_button=preload("res://scripts/npc_staff_switch.gd").new()
	staff_button.custom_minimum_size=Vector2(157,34)
	add_child(staff_button)

func staffing(host,restaurant: Dictionary,proprietor: bool,in_prep: bool) -> void:
	staff_button.visible=not restaurant.get("isNpc",false) and restaurant.has("npcStaffEnabled")
	if staff_button.visible:
		staff_button.configure(host,restaurant.id,{"enabled":restaurant.npcStaffEnabled,"locked":not in_prep},proprietor)

func _money(cents: int) -> String:
	return ("−" if cents<0 else "")+"$%.2f"%(absi(cents)/100.)

func _amount(key: String,value: String,tip: String,color:=Color.WHITE) -> void:
	figures[key].text=value
	figures[key].get_parent().tooltip_text=tip
	figures[key].add_theme_color_override("font_color",color)

func refresh(balance: Dictionary,minutes: int,paused: bool,busy: bool,lead:=0,locked:=false,manual:=false) -> void:
	stop.visible=not manual
	for key in ["Crew pay","NPC pay"]:figures[key].get_parent().visible=manual
	if manual:
		_amount("Crew pay",_money(balance.get("wagesCents",0)),"Pay earned by players. Tips come from guests.")
		_amount("NPC pay",_money(balance.get("npcWagesCents",0)),"NPCs cover unfilled positions while staffing is on.")
	var result:=int(balance.serviceCents)
	_amount("Paid guests",str(int(balance.covers)),"Only finished tables count. Tables still waiting at closing time leave without paying.")
	_amount("Sales",_money(balance.salesCents),"Estimated receipts for finished tables at the crew’s current quality.")
	var cleaning: String=""
	if balance.get("baseCleaningCents",0)>0:
		cleaning="\nCleaning charge for placed furniture   "+_money(balance.baseCleaningCents)
		if balance.cleaningCents!=balance.baseCleaningCents:
			cleaning+="   →   "+_money(balance.cleaningCents)+" after inspection"
		cleaning+="\nPaid cleaning removes 80% of remaining dirt at close. Overtime and relief are separate."
	var care:=int(balance.get("recoveryCents",0))
	if care>0:cleaning+="\nGuest care   "+_money(care)+" already paid at the table."
	_amount("Service costs",_money(balance.costCents+balance.prepaidCents+care),
		"Includes payroll and %s in ingredients already paid for."%_money(balance.prepaidCents)+cleaning)
	_amount("Shift result",_money(result),
		"Sales less service costs, before loan payments. Profit goes to the restaurant. Your shift tasks earn XP for the work you do.",
		MINT if result>0 else GOLD)
	_amount("Est. closing cash",_money(balance.cashAfterCents),
		"With current sales, %s on hand and %s due on the loan. Future sales and overtime can change this."%[_money(balance.cashCents),_money(balance.loanCents)],
		MINT if balance.cashAfterCents>=0 else GOLD)
	for choice in options:
		var b: Button=options[choice]
		var total:=lead+int(choice)
		b.text="%d min"%total if total else "Off"
		b.disabled=locked or busy or choice==minutes
		b.add_theme_stylebox_override("disabled",UI.box(MINT if choice==minutes else Color("28546d"),Color.TRANSPARENT,13))
		b.add_theme_color_override("font_disabled_color",Color("123652") if choice==minutes else GOLD)
		if locked:
			b.tooltip_text="Last seating has passed. Current guests can finish their meals."
		elif total:
			b.tooltip_text="Give the crew %d minutes to finish seated guests. New parties can go to rivals."%total
			if paused:b.tooltip_text+=" Choose Open to resume seating."
		else:
			b.tooltip_text="Turn off the automatic stop." + (" Choose Open to resume seating." if paused else " You can still pause seating anytime.")
