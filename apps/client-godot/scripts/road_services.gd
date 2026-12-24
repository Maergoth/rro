extends Control
## One counter per stop. All prices are quoted by the server and confirmed
## against the same vehicle tank revision or the same treatment price.
const UI=preload("res://scripts/atlas_ui.gd")
const Meter=preload("res://scripts/vehicle_energy.gd")
const Health=preload("res://scripts/health_strip.gd")
const MINT:=Color("94ecd1")
const CREAM:=Color("fff4da")
const GOLD:=Color("ffcd78")
var trip
var street
var place:Dictionary
var clinic:=false
var pump:=false
var busy:=false
var submitted:=false
var panel:Panel
var message:Label
var details:Control
var leave:Button
var cash:Label
var info:Dictionary={}

func setup(host,site:Dictionary) -> void:
	trip=host
	street=host.street
	place=site
	clinic=site.kind=="clinic"
	pump=not clinic and street.driving
	name="RoadServices"
	street.frozen=true
	street.release()
	street.hud.hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.block(self,Rect2(Vector2.ZERO,size),Color("03182680")).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel=Panel.new()
	add_child(panel)
	panel.size=Vector2(586,444)
	panel.add_theme_stylebox_override("panel",UI.box(Color("0c2a38fc"),Color("55838e"),24,2))
	resized.connect(_layout)
	_layout()
	UI.text(panel,Rect2(30,22,330,25),"CLINIC   /   RECEPTION" if clinic else "RELAY   /   "+("PUMPS" if pump else "MARKET"),15,MINT,840)
	cash=UI.text(panel,Rect2(356,20,200,29),"",18,CREAM,670,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(panel,Rect2(30,54,526,44),"Doctor visit" if clinic else ("Fuel & charge" if pump else "Next shift snacks"),32,CREAM,800)
	details=Control.new()
	UI.place(panel,details,Rect2(30,112,526,190))
	message=UI.text(panel,Rect2(30,304,526,59),"",17,GOLD,660)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	leave=UI.back_button(panel,Rect2(30,371,175,49),close,"Leave")
	UI.text(panel,Rect2(222,371,334,49),site.name,16,MINT,600,HORIZONTAL_ALIGNMENT_RIGHT)
	quote()

func _layout() -> void:
	panel.scale=Vector2.ONE*minf(1.,minf(size.x/610.,size.y/475.))
	panel.position=(size-panel.size*panel.scale)*.5

func _input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func close() -> void:
	if submitted:return
	hide()
	queue_free()
	if is_instance_valid(street):
		street.frozen=false
		street.hud.show()
		street.nearest()
		street.hud.refresh(0.)
		street.capture()

func _clear() -> void:
	for node in details.get_children():
		details.remove_child(node)
		node.queue_free()

func quote(read_meter:=false) -> void:
	if busy:return
	busy=true
	_clear()
	message.text="Checking your balance…"
	if clinic:
		trip.game.api.request_json(Health.PATH,HTTPClient.METHOD_GET,{},_result.bind("view"),true)
	else:
		var body:Dictionary=street.energy.request_body("consume",trip.region) if pump and street.energy.owned and not read_meter else {"action":"view"}
		trip.game.api.request_json(Meter.PATH,HTTPClient.METHOD_POST,body,_result.bind("view"),true)

func _buy(action:String,price:int,snack:="") -> void:
	if busy or submitted:return
	busy=true
	submitted=true
	leave.disabled=true
	for node in details.get_children():
		if node is Button:node.disabled=true
	message.text="Confirming your visit…"
	if pump:await trip.players.confirm_driver(true)
	else:await trip.players.confirm_walk()
	if not is_inside_tree() or trip.leaving:return
	var point:Vector2=street.position_2d
	var body:Dictionary={"action":action,"regionId":trip.region,"x":point.x,"z":point.y,"priceCents":price}
	if clinic:body.clinicId=place.id
	else:
		body.stationId=place.id
		body.sku=info.sku
		if pump:
			body.revision=info.revision
			body.meters=info.meters
		else:body.snackId=snack
	trip.game.api.request_json(Health.PATH if clinic else Meter.PATH,HTTPClient.METHOD_POST,body,_result.bind(action),true)

func _result(ok:bool,data:Dictionary,status:int,action:String) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or trip.leaving:return
	busy=false
	submitted=false
	leave.disabled=false
	_clear()
	if not ok:
		message.text=data.get("error",{}).get("message","Lost the connection. Check again before paying.")
		# A refill in another session invalidates the old odometer. Read
		# the new tank before offering service instead of resending it.
		UI.button(details,Rect2(0,60,526,54),"Refresh",quote.bind(pump and status==409))
		return
	info=data.vitals if clinic else data.energy
	var state:=data if clinic else info
	Meter.sync_cash(trip.game,state)
	if clinic:Health.sync(trip.game,data)
	else:street.energy.apply(info)
	cash.text="Wallet   "+UI.money(state.cashCents)
	if pump and info.sku!=street.energy.sku:
		message.text="Your selected vehicle changed. Return to the street in that vehicle to fill up."
		return
	if clinic:
		_row(0,"Physical",info.physical,info.physicalMax)
		_row(1,"Mental",info.mental,info.mentalMax)
		var full:bool=info.physical>=info.physicalMax and info.mental>=info.mentalMax
		if not full:_offer(125,"Restore both to full","doctor",info.doctorCents,state.cashCents)
		message.text="You’re in good health." if full else "Off duty only. Treatment restores both health pools immediately."
	elif pump:
		var ev:bool=info.kind=="electric"
		_row(0,"Battery" if ev else "Gas",info.percent,100.)
		UI.text(details,Rect2(0,55,522,38),"Range   %.1f km    ·    Capacity   %d %s"%[maxf(0.,info.rangeMeters-info.meters)*.001,info.capacity,"kWh" if ev else "L"],18,MINT,620)
		if info.fillCents>0:_offer(125,"Charge to 100%" if ev else "Fill tank","fill",info.fillCents,info.cashCents)
		message.text="Your vehicle is full." if not info.fillCents else "Stay parked beside the pump to finish."
	elif info.snack:
		UI.text(details,Rect2(0,30,522,64),"%s    +%d XP"%[info.snack.name,info.snack.xp],24,MINT,780)
		message.text="Already packed for the first task of your next shift."
	else:
		for i in info.snacks.size():
			var item:Dictionary=info.snacks[i]
			_offer(63*i,"%s    +%d XP"%[item.name,item.xp],"snack",item.priceCents,info.cashCents,item.id)
		message.text="Choose one. Earn bonus XP on the first task you complete next shift. Practice doesn’t count."
	if action!="view":
		var done:String={"snack":"Packed for your next shift","fill":"Vehicle full","doctor":"Both health pools restored"}[action]
		message.text=done+"   ·   Paid "+UI.money(data.paidCents)

func _offer(y:int,caption:String,action:String,price:int,wallet:int,sku:="") -> void:
	var button:=UI.button(details,Rect2(0,y,526,53),caption+"     ·     "+UI.money(price),_buy.bind(action,price,sku),19)
	button.name=sku if sku else action
	UI.skin(button,Color("106b69"),Color("45b7a4"),Color("148580"),16)
	button.disabled=price>wallet
	if button.disabled:button.text+="   ·   Low funds"

func _row(i:int,title:String,value:float,cap:float) -> void:
	UI.text(details,Rect2(0,i*53,213,38),"%s    %d / %d"%[title,ceili(value),cap],18,CREAM,690)
	var bar:=UI.block(details,Rect2(222,i*53+13,300,12),Color("305060"))
	UI.block(bar,Rect2(0,0,300.*clampf(value/maxf(cap,1.),0.,1.),12),MINT if pump else (Color("ff7981") if i==0 else Color("6dd7ff")))
