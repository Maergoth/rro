extends VBoxContainer
## Order choices affect execution. Only completed work determines the review.
const UI=preload("res://scripts/atlas_ui.gd")
const REQUESTS=[
	["allergy-declaration","Allergy protocol",5,""],
	["special-request","Butter-basted steak",8,"special"],
	["split-check","Split check",12,""],
	["impatient-pace","Faster service",18,""],
	["tasting-menu","Onion steak duo",25,"tasting"]
]
const LEVELS=[["light","Light",1.0],["focused","Focused",1.6],["expert","Expert",2.4]]
const DISHES:={"house":["House burger",8],"special":["Butter-basted steak",8],"tasting":["Onion steak duo",25]}
const STAGES:={"call":"Server call","prep":"Preparing ingredients","cook":"In the kitchen","inspect":"Chef inspection","deliver":"On the way"}
var game
var more_tab: Button
var challenge_tab: Button
var challenges: VBoxContainer
var more: VBoxContainer
var menu: VBoxContainer
var progress: VBoxContainer
var dishes: Dictionary={}
var units: HBoxContainer
var single: Button
var pair_order: Button
var send_order: Button
var feedback: Label
var receipt: Label
var timer: Label
var phases: Dictionary={}
var waiting_for_order:=false
var regular_pending:=false
var may_order:=false
var current: Dictionary={}
var server_ms:=0
var sample_tick:=0
var delivered:=false
var order_message:=""
var request: OptionButton
var target: OptionButton
var intensity: OptionButton
var portions: HBoxContainer
var one: Button
var two: Button
var bulk:=false
var purchase: Button
var preview: Label
var heading: Label
var notice: Label
var additions: Dictionary={}
var last_targets:=""
var pending:=""
var party_id:=""
var remaining:=2
var retry_at:=0
var visit_done:=false

func line(caption: String,pt:=17,tint:=UI.PAPER,parent: Control=null) -> Label:
	var l:=Label.new()
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",tint)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x=310
	l.text=caption
	if parent:parent.add_child(l)
	else:add_child(l)
	return l

func picker(caption: String) -> OptionButton:
	line(caption,15,UI.DIM,challenges)
	var button:=OptionButton.new()
	button.custom_minimum_size=Vector2(330,46)
	button.fit_to_longest_item=false
	button.item_selected.connect(quote)
	challenges.add_child(button)
	return button

func choice(parent: Control,caption: String,group: ButtonGroup,handler: Callable) -> Button:
	var button:=Button.new()
	button.text=caption
	button.toggle_mode=true
	button.button_group=group
	button.custom_minimum_size.y=42
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	UI.skin(button,Color("1d516c"),Color("51829a"),Color("296989"),17)
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,UI.box(UI.MINT,UI.MINT,17))
		button.add_theme_color_override("font_"+state+"_color",UI.INK)
	button.pressed.connect(handler)
	parent.add_child(button)
	return button

func block(parent: Control) -> VBoxContainer:
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",11)
	parent.add_child(box)
	return box

func tabs() -> void:
	more.visible=more_tab.button_pressed
	challenges.visible=challenge_tab.button_pressed

func setup(host) -> void:
	game=host
	add_theme_constant_override("separation",11)
	heading=line("Your table",23,UI.MINT)
	var switcher:=HBoxContainer.new()
	switcher.add_theme_constant_override("separation",8)
	add_child(switcher)
	var sections:=ButtonGroup.new()
	more_tab=choice(switcher,"Order more",sections,tabs)
	challenge_tab=choice(switcher,"Challenge",sections,tabs)
	more_tab.button_pressed=true
	more=block(self)
	challenges=block(self)
	tabs()
	build_menu()
	for p in game.latest_snapshot.parties:
		if p.guestCharacterId==game.bootstrap.character.id:party_id=p.id
	if game.guest_restriction:
		line(game.guest_restriction,16,UI.GOLD,challenges)
		refresh()
		return
	line("The crew’s performance decides your review. Paid challenges give them less time per step.",16,UI.PAPER,challenges)
	request=picker("Request")
	for r in REQUESTS:request.add_item(r[1]+"    ·    $"+str(r[2]))
	target=picker("Ticket")
	intensity=picker("Difficulty")
	for lv in LEVELS:intensity.add_item("%s    ·    %s× price"%[lv[1],str(lv[2])])
	portions=HBoxContainer.new()
	portions.add_theme_constant_override("separation",8)
	challenges.add_child(portions)
	var group:=ButtonGroup.new()
	one=choice(portions,"One dish",group,quote)
	two=choice(portions,"Two dishes",group,quote)
	one.button_pressed=true
	portions.hide()
	preview=line("",16,UI.MINT,challenges)
	purchase=Button.new()
	purchase.custom_minimum_size=Vector2(330,54)
	purchase.pressed.connect(order)
	UI.primary(purchase)
	challenges.add_child(purchase)
	notice=line("",15,UI.DIM,challenges)
	refresh()

func build_menu() -> void:
	menu=block(more)
	line("Extra dishes",20,UI.PAPER,menu)
	var mains:=ButtonGroup.new()
	for key in DISHES:
		var dish:=choice(menu,"%s      ·      $%d"%DISHES[key],mains,price_order)
		dish.custom_minimum_size.y=54
		dishes[key]=dish
	units=HBoxContainer.new()
	units.add_theme_constant_override("separation",8)
	menu.add_child(units)
	var quantity:=ButtonGroup.new()
	single=choice(units,"One dish",quantity,price_order)
	pair_order=choice(units,"Two dishes",quantity,price_order)
	single.button_pressed=true
	send_order=Button.new()
	send_order.custom_minimum_size=Vector2(330,54)
	send_order.pressed.connect(call_server)
	UI.primary(send_order)
	menu.add_child(send_order)
	feedback=line("",16,UI.MINT,menu)
	line("Order again after delivery, up until the check arrives. Regular orders don’t use challenges.",16,UI.DIM,menu)
	progress=block(more)
	receipt=line("",20,UI.PAPER,progress)
	timer=line("",19,UI.GOLD,progress)
	for key in STAGES:
		phases[key]=line("",18,UI.DIM,progress)
	line("You can call again after these dishes arrive.",16,UI.DIM,progress)

func selected_main() -> String:
	for key in dishes:
		if dishes[key].visible and dishes[key].button_pressed:return key
	return ""

func price_order() -> void:
	var key:=selected_main()
	var quantity:=2 if pair_order.button_pressed else 1
	var locked:=pending!="" or waiting_for_order or visit_done or not current.is_empty()
	for button in dishes.values():button.disabled=locked
	single.disabled=locked
	pair_order.disabled=locked or not bulk
	units.visible=bulk or quantity==2
	var invalid:=key.is_empty() or (quantity==2 and not bulk)
	send_order.disabled=locked or invalid or not may_order
	send_order.text="Choose a dish" if invalid else "Call server    ·    $%.2f"%(DISHES[key][1]*quantity)
	if waiting_for_order:feedback.text="Calling your server…"
	elif not order_message.is_empty():feedback.text=order_message
	elif not may_order:feedback.text="Your server will take extra orders after the greeting."
	elif invalid:feedback.text="Pick an available dish and quantity."
	elif delivered:feedback.text="Delivered. Ready for another order?"
	else:feedback.text="Your server has two minutes to answer."

func call_server() -> void:
	if send_order.disabled or pending!="" or waiting_for_order:return
	var key:=selected_main()
	if key.is_empty() or not may_order or (pair_order.button_pressed and not bulk):return
	regular_pending=true
	waiting_for_order=true
	order_message=""
	pending=game.realtime.send_command("guest.reorder",game.current_shift_id,{
		"main":key,"quantity":2 if pair_order.button_pressed else 1})
	price_order()
	if is_instance_valid(purchase):quote()

func update_order(party: Dictionary) -> void:
	var now:=int(game.latest_snapshot.serverTime)
	if server_ms!=now:
		server_ms=now
		sample_tick=Time.get_ticks_msec()
	may_order=party.order.get("canReorder",false)
	var prior:=not current.is_empty()
	current=party.order.reorder if party.order.get("reorder") else {}
	menu.visible=current.is_empty()
	progress.visible=not current.is_empty()
	if current.is_empty():
		if prior:delivered=true
		var initial: Button
		for key in dishes:
			dishes[key].visible=key in party.order.mains
			if not initial and dishes[key].visible:initial=dishes[key]
		if selected_main()=="" and initial:initial.button_pressed=true
		if party.servicePhase in ["server-split-payment","host-busser-reset-sequence","last-request"]:
			order_message="The check is here. Ordering has closed."
		price_order()
		return
	waiting_for_order=false
	delivered=false
	var dish: Array=DISHES[current.main]
	receipt.text="%d × %s    ·    $%.2f"%[current.quantity,dish[0],dish[1]*current.quantity]
	var active:=STAGES.keys().find(current.stage)
	for i in STAGES.size():
		var key: String=STAGES.keys()[i]
		var label: Label=phases[key]
		label.text="%d     %s%s"%[i+1,STAGES[key],"    ·    Done" if i<active else "    ·    Now" if i==active else ""]
		label.add_theme_color_override("font_color",UI.MINT if i==active else UI.DIM)
	update_timer()
	price_order()

func update_timer() -> void:
	var answered:=int(current.answeredAt)
	if answered:
		var seconds:=maxi(0,roundi((answered-int(current.calledAt))/1000.))
		timer.text="Answered in %d:%02d"%[floori(seconds/60.),seconds%60]
	else:
		var remaining_ms:=int(current.respondBy)-server_ms-(Time.get_ticks_msec()-sample_tick)
		var seconds:=ceili(absf(remaining_ms/1000.))
		timer.text=("Answer due in " if remaining_ms>0 else "Server overdue by ")+"%d:%02d"%[floori(seconds/60.),seconds%60]

func refresh() -> void:
	for review in game.latest_snapshot.get("visitorReviews",[]):
		if review.partyId==party_id:
			if not visit_done:
				visit_done=true
				for node in get_children():node.hide()
				line("Review posted",23,UI.MINT)
				line("%.1f / 5"%review.rating,32,UI.GOLD)
				line(review.summary,19)
				line("Calculated from the crew’s work at your table. Your visit is complete.",16,UI.DIM)
			return
	var party: Dictionary={}
	for p in game.latest_snapshot.parties:
		if p.guestCharacterId==game.bootstrap.character.id:party=p;break
	if not party:
		visit_done=true
		heading.text="Service ended"
		send_order.disabled=true
		if is_instance_valid(purchase):
			purchase.disabled=true
			notice.text="Only the crew’s work counts toward your review."
		return
	heading.text="Your table    /    "+party.tableLabel
	bulk=party.order.get("bulk",false)
	update_order(party)
	if not is_instance_valid(target):return
	for i in REQUESTS.size():
		var main: String=REQUESTS[i][3]
		request.set_item_disabled(i,main!="" and not main in party.order.mains)
	var available: Array=game.latest_snapshot.tasks.filter(func(t):return t.partyId==party.id and t.state=="open" and int(t.actionCount)==0 and not t.rivalry and not t.context.get("visual") and not t.context.get("reorderStage"))
	var key:=str([bulk,party.order.mains,available.map(func(t):return [t.id,t.context.get("orderCents",0)])])
	if key==last_targets:return
	var must_reselect:=last_targets!="" and target.selected<0
	last_targets=key
	var prior:=str(target.get_selected_metadata()) if target.selected>=0 else ""
	target.clear()
	additions.clear()
	target.add_item("New request for my party")
	target.set_item_metadata(0,"")
	for t in available:
		var extra:=int(t.context.get("orderCents",0))
		additions[t.id]=extra
		target.add_item(str(t.label)+("    +$%d plate"%int(extra/100.) if extra else ""))
		target.set_item_metadata(target.item_count-1,t.id)
		if t.id==prior:target.select(target.item_count-1)
	# A changed target must never silently become a different purchase.
	if must_reselect or (prior!="" and target.selected==0):
		target.select(-1)
		notice.text="That job changed hands. Choose a ticket again."
	quote()

func can_pair() -> bool:
	return bulk and remaining>=2 and target.selected==0 and request.selected in [1,4] and not request.is_item_disabled(request.selected)

func quote(_choice:=0) -> void:
	var amount: float=REQUESTS[request.selected][2]
	var unit:=roundf(amount*LEVELS[intensity.selected][2]*2.)/2.
	if target.selected>0:amount+=float(additions.get(target.get_selected_metadata(),0))/100.
	var limit:=9.-2.*intensity.selected-(1.5 if amount>=18 else .75 if amount>=8 else 0.)
	var pair:=two.button_pressed
	var eligible:=can_pair()
	var locked:=pending!="" or remaining<=0 or visit_done
	if target.selected>=0 and remaining==2 and not locked:
		notice.text="Each dish gets its own timer and score." if pair and eligible else "Two requests per visit. Wait 45 seconds between separate purchases."
	for control in [request,target,intensity,one]:control.disabled=locked
	# Keep a pair selected if the guest changes the ticket. Only an explicit
	# choice of One dish can reduce the quantity.
	portions.visible=remaining>0 and (eligible or pair)
	two.disabled=locked or not eligible
	preview.text="%.2f seconds per step before skills."%limit
	if request.selected in [2,3]:preview.text+=" Ticket due up to %d seconds sooner."%((intensity.selected+1)*8)
	purchase.text="Spend $%.2f"%unit
	if remaining<=0:
		preview.text=""
		purchase.text="Both requests used"
	elif pair:
		if eligible:
			preview.text+="\nTwo tickets at $%.2f each use both requests."%unit
			purchase.text="Confirm two for $%.2f"%(2.*unit)
		else:
			preview.text="Choose either steak for two, or switch to one dish."
			purchase.text="Two dishes unavailable"
	purchase.disabled=locked or target.selected<0 or request.is_item_disabled(request.selected) or retry_at>Time.get_ticks_msec() or (pair and not eligible)

func _process(_delta: float) -> void:
	if not visit_done and not current.is_empty() and not current.answeredAt:update_timer()
	if not retry_at or not is_instance_valid(purchase) or visit_done:return
	var left:=ceili((retry_at-Time.get_ticks_msec())/1000.)
	if left>0:
		purchase.text="Next request in %ds"%left
	else:
		retry_at=0
		quote()

func order() -> void:
	if purchase.disabled or pending!="":return
	var payload:={"challenge":REQUESTS[request.selected][0],"intensity":LEVELS[intensity.selected][0]}
	if two.button_pressed:
		if not can_pair():return
		payload.quantity=2
	if target.selected>0:payload.targetTaskId=target.get_selected_metadata()
	pending=game.realtime.send_command("guest.challenge",game.current_shift_id,payload)
	quote()
	price_order()

func failed() -> void:
	if not pending:return
	pending=""
	var was_regular:=regular_pending
	if regular_pending:
		regular_pending=false
		waiting_for_order=false
		order_message="Order declined. Check the shift message."
	price_order()
	if is_instance_valid(purchase):
		quote()
		if not was_regular:notice.text="Request declined. Check the shift message."

func acknowledge(command_id: String,data: Dictionary) -> void:
	if command_id!=pending:return
	pending=""
	price_order()
	if regular_pending:
		regular_pending=false
		if is_instance_valid(purchase):quote()
		return
	remaining=int(data.limits.visitRemaining)
	if remaining>0:retry_at=Time.get_ticks_msec()+int(data.limits.cooldownMs)
	quote()
	if data.get("taskIds",[]).size()==2:
		notice.text="$%.2f spent. Two tickets sent to the crew."%[data.costCents/100.]
	else:
		notice.text="$%.2f spent. %d request%s left this visit."%[data.costCents/100.,remaining,"" if remaining==1 else "s"]
