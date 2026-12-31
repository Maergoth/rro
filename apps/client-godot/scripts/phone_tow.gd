extends Control
## One quote per visit or refresh. The active vehicle and its odometer
## stay bound to the confirmation, even if a late response arrives.
const Energy=preload("res://scripts/vehicle_energy.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Catalogue=preload("res://scripts/street_preparation.gd")
const INK:=Color("112f3a")
const TEAL:=Color("006657")
const PAPER:=Color("fffaf0")
const MINT:=Color("8eefd1")
const MUTED:=Color("52656a")
const TITLE:={"tow":"Tow car","charge":"Home charging","rescue":"Emergency top-up"}
var host
var state:Dictionary={}
var buttons:Dictionary={}
var sheet:Control
var pending:=false
var selected:=""
var home_lot:=0
var car_name:=""
var notice:=""
var status:=""
var next_check:=0

func setup(directory) -> void:
	host=directory
	resized.connect(_render)
	refresh()

func _trip():
	var trip=host.game.get("travel")
	return trip if is_instance_valid(trip) and is_instance_valid(trip.street) else null

func _city():
	var city=host.game.get("city")
	return city if is_instance_valid(city) and city.connected else null

func _street():
	var city=_city()
	if city:return city.stops
	var trip=_trip()
	if trip:return trip.street
	# The home frontage may already contain the street to be resumed.
	var career=host.game.get("career_view")
	if not is_instance_valid(career):return null
	var housing=career.get("housing_window")
	if not is_instance_valid(housing):return null
	var front=housing.get("frontage")
	return front.street if is_instance_valid(front) and is_instance_valid(front.street) else null

func _meter():
	var street=_street()
	if not street or not street.energy.owned:return null
	return street.energy

func _current() -> bool:
	return is_instance_valid(host) and host.tab=="tow" and host.launcher.body==self and is_inside_tree()

func _send(body:Dictionary,action:String) -> void:
	pending=true
	if action:host.busy=true
	_render()
	# Confirm the walker before committing a tow. The Maps screen can be
	# opened on the first street frame, before the first regular report.
	if action=="tow" and body.get("city",false):
		var city=_city()
		await city.stops.confirm_walk()
		if not _current():return
		if not is_instance_valid(city) or city!=_city() or city.driving() or city.ride.driver_id:
			_reply(false,{"error":{"message":"Park and step out of the car before calling a tow."}},0,action,body)
			return
	host.game.api.request_json(Energy.PATH,HTTPClient.METHOD_POST,body,_reply.bind(action,body),true)

func refresh() -> void:
	if pending:return
	selected=""
	home_lot=0
	notice=""
	var meter=_meter()
	var body:Dictionary=meter.request_body("consume",host.launcher.region()) if meter else {"action":"view"}
	_send(body,"")

func _reply(ok:bool,response:Dictionary,code:int,action:String,body:Dictionary) -> void:
	if not _current():return
	pending=false
	host.busy=false
	selected=""
	home_lot=0
	if not ok:
		notice=response.get("error",{}).get("message","Couldn't reach roadside service. Try again.")
		state={}
		if code==409 and body.action!="view":
			_send({"action":"view"},"")
			return
		_render()
		return
	state=response.energy
	var meter=_meter()
	if meter:meter.apply(state)
	Energy.sync_cash(host.game,state)
	car_name=""
	if state.kind!="none":
		var model:=Catalogue.select_model(Catalogue.catalogue().items,state.sku)
		car_name=model.item.get("name",state.sku.replace("-"," ").capitalize())
	if action:
		var trip=_trip()
		if action=="tow":
			if trip:trip.roadside_tow(response)
			if response.get("cityParking") and _city():_city().stops.tow(response)
			notice="Car delivered to "+response.get("stationName",_target())
		elif action=="charge":notice="Charged at home"
		else:notice="Emergency service complete"
		notice+="   ·   Paid "+UI.money(response.paidCents)
		if trip:trip.street.hud.tell(notice)
	_render()

func _target() -> String:
	if home_lot:return "home"
	if _city():return "the nearest Relay station"
	return state.get("towDestination","home")

func _destination(home:bool) -> void:
	if pending or not _city():return
	home_lot=int(_city().owned.get("lot",0)) if home else 0
	notice=""
	_render()

func _reason(action:String) -> String:
	if host.at_work:return "Finish your shift or visit to use roadside service."
	var trip=_trip()
	if trip:
		var street=trip.street
		if trip.waiting or street.arrival or street.recovering:return "Wait for the car to finish parking."
		if street.dealer and street.dealer.seated:return "Finish the test drive first."
		if street.ride and street.ride.token:return "End your shared ride first."
		if street.automatic or absf(street.speed)>.05:return "Stop and take control first."
		if not street.car or street.vehicle_id!=state.sku:return "This car is outside the district."
		if action=="tow":
			if street.driving:return "Park and step out of the car first."
			for place in street.places:
				if place.kind=="home" and place.get("mine",false):
					var slot:Dictionary=street.garage_slot(place)
					if street.point(slot).distance_to(street.point(street.parking))<.5:return "Already parked at home."
					break
	elif _city():
		var city=_city()
		if city.pending or city.stops.refuel.busy_hands():return "Finish at the pump or parking space first."
		if not city.car or city.vehicle.vehicle!=state.sku:return "This car is outside the district."
		if action=="tow":
			if city.driving() or city.ride.driver_id:return "Park and step out of the car first."
			if home_lot and home_lot!=city.owned.get("lot",0):return "Your address changed. Choose your destination again."
	elif action=="tow":return "Step outside on foot to request a tow."
	if action=="charge":
		if not state.canCharge:return "Park at home and stand beside your car." if _city() else "Bring your car home to charge it."
		if state.meters<=0:return "Your battery is full."
	if action=="rescue" and state.meters<state.rangeMeters:return "Available when your "+("battery" if state.kind=="electric" else "tank")+" is empty."
	if state.cashCents<_cost(action):return "You need "+UI.money(_cost(action)-state.cashCents)+" more."
	return ""

func _cost(action:String) -> int:
	return int(state[{"tow":"towCents","charge":"homeCents","rescue":"rescueCents"}[action]])

func _detail(action:String) -> String:
	match action:
		"tow":
			if home_lot and _city():return _city().owned.get("address","Home")+"   ·   Garage or nearby parking. You stay here."
			if _city() and not selected:return "Choose a Relay station or home delivery. You stay here." if _city().owned else "Send this car to the nearest Relay station. You stay here."
			return "Send this car "+("home" if _target()=="home" else "to "+_target())+". You stay here."
		"charge":return "Charge the battery to 100% using your home outlet."
		_:return "Restore %d%% of your %s here."%[state.rescuePercent,"battery" if state.kind=="electric" else "tank"]

func _review(action:String) -> void:
	if pending:return
	home_lot=0
	notice=_reason(action)
	if not notice:selected=action
	_render()

func back() -> bool:
	if not selected or pending:return false
	selected=""
	home_lot=0
	_render()
	return true

func _confirm() -> void:
	if not selected or pending:return
	var reason:=_reason(selected)
	var meter=_meter()
	if reason or (meter and (meter.sku!=state.sku or meter.revision!=state.revision or floori(meter.meters)!=state.meters)):
		selected=""
		home_lot=0
		notice=reason if reason else "Your gauge changed. Refresh to get a new quote."
		_render()
		return
	var body:={"action":selected,"regionId":host.launcher.region(),"sku":state.sku,
		"revision":state.revision,"meters":state.meters,"priceCents":_cost(selected)}
	if selected=="rescue":body.rescuePercent=state.rescuePercent
	if selected=="tow":body.driving=false
	if _city():
		body.city=true
		body.regionId=_city().region
		if selected=="tow":
			body.destination="home" if home_lot else "relay"
			if home_lot:body.homeLot=home_lot
	_send(body,selected)

func _process(_dt:float) -> void:
	# While on auto drive show the live gauge. No polling the server.
	if pending or not state or not _current() or Time.get_ticks_msec()<next_check:return
	next_check=Time.get_ticks_msec()+400
	if _status()!=status:_render()

func _status() -> String:
	if not state or state.kind=="none":return ""
	var meter=_meter()
	return str(_percent())+" "+_reason("tow")+" "+str(meter.revision if meter else -1)

func _percent() -> int:
	var meter=_meter()
	return meter.percent if meter and meter.sku==state.sku else (maxi(1,roundi(state.percent)) if state.meters<state.rangeMeters else 0)

func _panel(parent:Control,rect:Rect2,tint:Color) -> Panel:
	var card:=Panel.new()
	UI.place(parent,card,rect)
	card.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,26))
	return card

func _button(parent:Control,rect:Rect2,key:String,title:String,fn:Callable,primary:=true) -> void:
	var b:Button=host.action(parent,rect,title,fn,primary,22)
	b.name=key.capitalize()
	buttons[key]=b

func _note(parent:Control,rect:Rect2,message:String,tint:=MUTED,point:=21) -> void:
	var label:=UI.text(parent,rect,message,point,tint,610)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _gauge(card:Control,at:Vector2,radius:float,percent:int) -> void:
	card.draw_arc(at,radius,-PI*.5,PI*1.5,80,Color("325663"),13,true)
	if percent>0:card.draw_arc(at,radius,-PI*.5,TAU*percent*.01-PI*.5,80,MINT if percent>15 else Color("ffab68"),13,true)

func _summary(rect:Rect2) -> void:
	var card:=_panel(sheet,rect,INK)
	var w:=rect.size.x
	var h:=rect.size.y
	var active:bool=state.kind!="none"
	UI.text(card,Rect2(26,18,w-52,38),"YOUR CAR" if active else "ROADSIDE SERVICE",20,MINT,810)
	UI.text(card,Rect2(26,57,w-52,48),car_name if active else "No car selected",30,PAPER,820)
	if active:
		var percent:=_percent()
		var at:=Vector2(105,(h+27.)*.5)
		card.draw.connect(_gauge.bind(card,at,68.,percent))
		UI.text(card,Rect2(at.x-65,at.y-25,130,50),"%d%%"%percent,31,PAPER,810,HORIZONTAL_ALIGNMENT_CENTER)
		var meter=_meter()
		var left:=float(state.rangeMeters-state.meters)
		if meter and meter.sku==state.sku:left=meter.range_meters-meter.meters
		var amount:=left*float(state.capacity)/float(state.rangeMeters)
		var electric:bool=state.kind=="electric"
		var unit:="kWh" if electric else "L"
		UI.text(card,Rect2(206,at.y-68,w-224,36),"Battery" if electric else "Gas tank",22,MINT,680)
		UI.text(card,Rect2(206,at.y-32,w-224,54),"%.1f / %d %s"%[amount,state.capacity,unit],28,PAPER,820)
		var view=_street()
		var distance:String=view.hud.meters(left) if view else "%.1f km"%(left*.001)
		UI.text(card,Rect2(206,at.y+24,w-224,40),distance+" left",22,PAPER,610)
	else:
		_note(card,Rect2(26,110,w-52,h-200),"Choose a car at a dealership. Bicycles use no fuel.",PAPER)
	UI.text(card,Rect2(26,h-78,w-208,56),"Cash   "+UI.money(state.cashCents),24,PAPER,760)
	if not pending:_button(card,Rect2(w-173,h-78,148,56),"refresh","Refresh",refresh,false)

func _options(rect:Rect2) -> void:
	var box:=Control.new()
	UI.place(sheet,box,rect)
	var w:=rect.size.x
	if selected:
		if selected=="tow" and _city() and _city().owned:
			var half:=(w-36.)*.5
			_button(box,Rect2(12,0,half,58),"relay","Nearest Relay",_destination.bind(false),home_lot==0)
			_button(box,Rect2(24+half,0,half,58),"home","My home",_destination.bind(true),home_lot!=0)
			buttons.relay.disabled=pending
			buttons.home.disabled=pending
		else:UI.text(box,Rect2(14,0,w-28,60),TITLE[selected],30,INK,830)
		_note(box,Rect2(14,66,w-28,92),_detail(selected),INK,21)
		UI.text(box,Rect2(14,164,w-28,50),"Total   "+UI.money(_cost(selected)),27,TEAL,830)
		UI.text(box,Rect2(14,218,w-28,46),"Cash after service   "+UI.money(state.cashCents-_cost(selected)),22,MUTED,630)
		if pending: _note(box,Rect2(14,290,w-28,70),"Requesting service…")
		else:
			_button(box,Rect2(12,288,w-24,72),"confirm","Confirm   ·   "+UI.money(_cost(selected)),_confirm)
			_button(box,Rect2(12,374,w-24,64),"cancel","Cancel",back,false)
		return
	var rows:=["charge","tow","rescue"] if state.kind=="electric" else ["tow","rescue"]
	if state.kind=="none":rows=[]
	var step:=minf(164.,(rect.size.y-80.)/maxi(1,rows.size()))
	for i in rows.size():
		var key:String=rows[i]
		var card:=_panel(box,Rect2(0,i*step,w,step-10.),PAPER)
		var reason:=_reason(key)
		UI.text(card,Rect2(22,10,w-226,52),TITLE[key],24,INK,810)
		if not reason:
			_button(card,Rect2(w-186,12,166,54),key,UI.money(_cost(key))+"   ›",_review.bind(key))
		elif key!="rescue":UI.text(card,Rect2(w-185,10,160,52),UI.money(_cost(key)),22,MUTED,650,HORIZONTAL_ALIGNMENT_RIGHT)
		_note(card,Rect2(22,62,w-44,step-78),reason if reason else _detail(key),MUTED,19)
	_button(box,Rect2(0,step*rows.size()+8,w,62),"maps","Open Maps",host.launcher.open_app.bind("maps"),false)

func _render() -> void:
	if not _current():return
	if is_instance_valid(sheet):
		sheet.hide()
		sheet.queue_free()
	buttons.clear()
	sheet=Control.new()
	UI.place(self,sheet,Rect2(Vector2.ZERO,size))
	status=_status()
	host.notice.text=notice
	if pending and not selected:
		_note(sheet,Rect2(22,20,size.x-44,84),"Checking your vehicle…")
	elif not state:
		_button(sheet,Rect2(22,46,size.x-44,72),"retry","Try again",refresh)
	elif size.x>size.y:
		var split:=floorf(size.x*.43)
		_summary(Rect2(0,0,split,size.y))
		_options(Rect2(split+24,0,size.x-split-24,size.y))
	else:
		_summary(Rect2(0,0,size.x,356))
		_options(Rect2(0,382,size.x,size.y-382))
	host.phone.refresh()
