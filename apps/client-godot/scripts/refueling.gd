extends RefCounted
## The physical handle is owned by the streamed station. A pickup, a trigger
## press and a release are the only requests needed for a complete refill.
const Handle=preload("res://scripts/dispenser_handle.gd")
const Meter=preload("res://scripts/vehicle_energy.gd")
const Walking=preload("res://scripts/local_walk.gd")
var trip
var site:Dictionary={}
var available:Handle
var target:Handle
var active:Handle
var connected:=false
var port_hit:=false
var hook_hit:=false
var trigger:=false
var busy:=""
var lease:=0
var info:Dictionary={}
var started:=-1
var delivered:=0
var paid:=0
var increment:=0
var next_display:=0
var hint:=""
var aiming:=false

func busy_hands() -> bool:
	return is_instance_valid(active) or busy!=""

static func hit(eye:Transform3D,p:Vector3,radius:float,reach:=2.1) -> bool:
	var offset:=p-eye.origin
	var ahead:=-eye.basis.z.dot(offset)
	return ahead>0. and offset.length_squared()<=reach*reach and (offset+eye.basis.z*ahead).length_squared()<radius*radius

func allowed(v,h:Handle) -> bool:
	if not v.car or not v.energy.owned or v.bicycle or v.driving or not v.parking:return false
	var parked:Dictionary=v.parking
	if v.energy.electric!=h.electric or absf(parked.x-site.x-3.7*h.lane)>2.15:return false
	return inlet(v,h).origin.distance_to(h.outlet)<=5.45

func inlet(v,h:Handle) -> Transform3D:
	# The hose, holster and receipt are children of the raised forecourt.
	var parked:Transform3D=v.car.transform
	parked.origin.y-=site.get("level",0.)
	return port_transform(parked,v.car_width,v.car_length,h)

static func port_transform(car:Transform3D,width:float,length:float,h:Handle) -> Transform3D:
	# Place the rear quarter service port on the lane side facing the
	# dispenser, including a vehicle reversed into the same lane.
	var side:=1. if (h.holster.origin-car.origin).dot(car.basis.x)>=0. else -1.
	var p:=Vector3(side*(width*.5+.012),clampf(length*.208,.78,1.01),length*.235)
	return car*Transform3D(Basis(Vector3.UP,side*PI*.5),p)

func refresh(v,place:Dictionary) -> void:
	hint=""
	aiming=false
	hook_hit=false
	port_hit=false
	target=null
	if is_instance_valid(available) and available.held_by:available=null
	if is_instance_valid(available) and (place!=site or v.driving or not allowed(v,available)):
		available.port(false)
		available=null
	if active!=null and (not is_instance_valid(active) or place!=site or not allowed(v,active)):reset()
	site=place
	if not site or v.driving or v.seated or v.automatic:return
	var block=v.batches.get(v.Preparation.cell(site))
	if not block or not block.station:return
	var eye:=Transform3D(Basis.from_euler(Vector3(v.pitch,v.yaw,0.)),Vector3(v.position_2d.x,Walking.EYE,v.position_2d.y))
	for handle:Handle in block.station.handles:
		if not handle.held_by and allowed(v,handle):
			available=handle
			handle.port(true,inlet(v,handle),handle==active)
		var grip:=handle.holster*Vector3(0,-.09,.224)
		if not handle.returning and (eye.origin.x-grip.x)*handle.side>0. and hit(eye,grip,.265):
			target=handle
	if not is_instance_valid(active):
		if target:
			aiming=true
			hint="Pick up charger" if target.electric else "Pick up nozzle"
			if target.held_by:hint="Another driver is using this handle"
			elif target!=available:
				hint="Hose out of reach   ·   Park alongside this dispenser"
				if v.energy.owned and target.electric!=v.energy.electric:hint="Use the green charger" if v.energy.electric else "Use the red gas pump"
			elif v.energy.meters<1.:hint="Battery full" if target.electric else "Tank full"
			else:hint="Click   ·   "+hint
		elif available and not v.can_board() and not v.fuel_station:hint="Green charger" if available.electric else "Red gas pump"
		return
	hook_hit=target==active
	var grip:=active.socket*Vector3(0,-.07,.207)
	port_hit=hit(eye,grip if connected else active.socket.origin,.29) and (eye.origin-active.socket.origin).dot(active.socket.basis.z)>0.
	if trigger and not port_hit:release_trigger()
	if eye.origin.distance_to(active.outlet)>6.25:
		reset()
		v.hud.tell("End of hose   ·   Handle retracted")
		return
	if not connected:
		active.move(eye*Transform3D(Basis(Vector3.UP,.22),Vector3(.159,-.163,-.692)))
	aiming=port_hit or (not connected and hook_hit)
	if started>=0:advance(Time.get_ticks_msec())
	if busy:
		hint="Confirming payment…" if busy=="fill" else "Checking pump…"
	elif not connected:
		if hook_hit:hint="Click   ·   Return handle"
		elif info.get("meters",0)<=0 or paid:hint="Click   ·   Reconnect" if port_hit and info.meters>0 else "Return the handle to the dispenser"
		elif port_hit:hint="Click   ·   Insert plug" if active.electric else "Click   ·   Insert nozzle"
		else:hint="Connect to the round port by the rear wheel"
	elif trigger:hint="Release to stop   ·   "+total()
	elif not port_hit:hint="Aim at the handle"
	elif not limit():hint="Click   ·   Disconnect   ·   "+total()
	else:hint=("Hold click to charge" if active.electric else "Hold click to pump")+"   ·   E  Disconnect"

func interact(v,pointer:bool) -> bool:
	if busy:return true
	if not is_instance_valid(active):
		if not target:return false
		if target.held_by or target!=available or v.energy.meters<1.:
			v.hud.tell(hint)
			return true
		if not is_instance_valid(trip) or trip.waiting or trip.leaving:
			v.hud.tell("Confirming parking   ·   Try again")
			return true
		active=target
		paid=0
		delivered=0
		increment=0
		info={}
		request("nozzle")
	elif connected:
		if trigger:release_trigger()
		elif not port_hit:v.hud.tell("Aim at the handle to disconnect")
		elif not pointer or not limit():connected=false
		else:
			trigger=true
			request("pump")
	elif hook_hit:reset()
	elif port_hit and info.get("meters",0)>0:
		connected=true
		active.move(active.socket)
	else:v.hud.tell(hint)
	return true

func limit() -> int:
	if not info:return 0
	var affordable:=floori(float(info.cashCents)*info.rangeMeters/(info.capacity*info.unitCents))
	return mini(info.meters,affordable)

func price() -> int:
	return ceili(float(increment)*info.capacity*info.unitCents/info.rangeMeters)

func amount() -> float:
	return float(increment+delivered)*info.capacity/info.rangeMeters

func total() -> String:
	return "%.2f %s   $%.2f"%[amount(),active.units,(paid+price())*.01]

func advance(now:int) -> void:
	if started<0:return
	increment=mini(limit(),floori(maxi(0,now-started)*.001*info.flowMeters))
	if now>=next_display or increment>=limit():
		active.readout(amount(),paid+price(),info.unitCents)
		next_display=now+70
	if increment>=limit():release_trigger(false)

func release_trigger(sample:=true) -> void:
	trigger=false
	if started<0:return
	if sample:advance(Time.get_ticks_msec())
	if started<0:return
	started=-1
	if is_instance_valid(active):active.move(active.socket)
	if increment>0:request("fill")

func reset() -> void:
	if lease and is_instance_valid(trip) and is_instance_valid(trip.game):
		trip.game.api.request_json(Meter.PATH,HTTPClient.METHOD_POST,{"action":"return-handle","lease":lease},Callable(),true)
	lease=0
	trigger=false
	started=-1
	if is_instance_valid(active):
		active.port(false)
		active.return_to_hook()
	active=null
	connected=false

func request(action:String) -> void:
	busy=action
	var v=trip.street
	var h:=active
	var body:Dictionary=v.energy.request_body(action,trip.region,{"stationId":site.id,"lane":h.lane,"connector":v.energy.kind})
	if lease:body.lease=lease
	if action=="fill":
		body.addMeters=increment
		body.priceCents=price()
	await trip.players.confirm_walk()
	if not is_instance_valid(trip) or trip.leaving or not is_instance_valid(v) or not is_instance_valid(h) or h!=active or (action=="pump" and not trigger):
		busy=""
		return
	body.x=v.position_2d.x
	body.z=v.position_2d.y
	trip.game.api.request_json(Meter.PATH,HTTPClient.METHOD_POST,body,result.bind(action,h),true)

func result(ok:bool,data:Dictionary,_status:int,action:String,h:Handle) -> void:
	busy=""
	if not is_instance_valid(trip) or trip.leaving or not is_instance_valid(trip.street):return
	var v=trip.street
	if not ok:
		reset()
		if action=="view":return
		v.hud.tell(data.get("error",{}).get("message","Connection lost   ·   Checking gauge"))
		# A lost receipt may have committed. Reconcile, never repeat a sale.
		busy="view"
		trip.game.api.request_json(Meter.PATH,HTTPClient.METHOD_POST,{"action":"view"},result.bind("view",null),true)
		return
	info=data.energy
	if action=="nozzle":lease=int(data.get("lease",0))
	Meter.sync_cash(trip.game,info)
	v.energy.apply(info)
	if not is_instance_valid(h) or h!=active:
		if lease:reset()
		return
	if action=="pump" and trigger:
		started=Time.get_ticks_msec()
		h.move(h.socket,true)
	if action=="fill":
		paid+=int(data.paidCents)
		delivered+=increment
		increment=0
		v.hud.tell("Paid   ·   "+total())
	if not limit() and info.meters:v.hud.tell("No funds left for this fill")
	h.readout(amount(),paid,info.unitCents)
