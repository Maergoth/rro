extends "check-commute-street.gd"
## Exercise real street, route, cockpit and travel code in an offline world.
const Travel=preload("res://scripts/travel.gd")
const Choices=preload("res://scripts/ride_choices.gd")

class Host:
	var bootstrap:={"character":{"phone":true,"phoneModel":"basic"},"employment":{"restaurantId":"cafe","roleId":"cook"}}
	var api:=FakeApi.new()
	var resume:Callable
	var channel:=""
	func read_local(kind:String,callback:Callable,_employer:Dictionary,_lens,_camera:Callable) -> void:
		channel=kind
		resume=callback

func state(key:String,electric:bool,meters:int,revision:int) -> Dictionary:
	return {"sku":key,"kind":"electric" if electric else "gas","revision":revision,"meters":meters,
		"capacity":60 if electric else 48,"rangeMeters":18000 if electric else 24000}

func trip_for(b:Street) -> Travel:
	var trip:=Travel.new()
	root.add_child(trip)
	trip.street=b
	trip.game=Host.new()
	trip.region=b.region
	trip.vehicle=b.vehicle_id
	trip.set_profile(b)
	b.mileage.connect(trip.report_mileage)
	b.directory_requested.connect(trip.read_directory)
	return trip

func fuel(electric:bool) -> void:
	var data:=fixture(13.)
	var key:="comet-electric-fastback-00" if electric else "boardwalk-surf-wagon-00"
	data.vehicle=key
	data.boarded=true
	data.energy=state(key,electric,500,2)
	var b:=make(data)
	var trip:=trip_for(b)
	var gauge=b.cockpit.cabin_view.cluster
	var meter:=b.energy
	var api:FakeApi=trip.game.api
	check(meter.electric==electric and meter.owned and meter.meters==500. and gauge.electric==electric,"Load selected vehicle meter")
	check(gauge.energy_label.text=="%d%%"%meter.percent and gauge.energy_bar.visible,"Physical gas or battery gauge")
	check(meter.capacity==data.energy.capacity and is_equal_approx(meter.remaining,meter.level*meter.capacity),"Correct tank or pack capacity")
	b.focused=true
	var previous:=b.position_2d
	b.drive(Vector2.UP,.08)
	check(b.speed>0. and absf(meter.meters-500.-b.position_2d.distance_to(previous))<.0001,"Actual movement only")
	var driven:=meter.meters
	b.speed=0.
	for i in 12:b.drive(Vector2.ZERO,.08)
	check(meter.meters==driven,"No idle charge")
	b.record_distance(251.)
	check(api.sent.is_empty(),"No per-frame reports")
	meter.last_report-=meter.REPORT_INTERVAL
	b.record_distance(.1)
	check(api.sent.size()==1 and api.sent[0].meters==751 and api.sent[0].revision==2 and api.sent[0].sku==key,"One cumulative reading")
	b.record_distance(250.)
	check(api.sent.size()==1,"Throttle mileage writes")
	meter.apply(data.energy)
	check(meter.meters>1000.,"A delayed read cannot rewind local motion")
	b.record_distance(meter.range_meters*.85-meter.meters)
	b.update_camera(.1)
	b.hud.refresh(.1)
	check(meter.low() and gauge.energy_label.text=="15%" and b.hud.speed_panel.visible and b.hud.toast.begins_with("Low"),"Reserve warning at 15 percent")
	b.record_distance(meter.range_meters*.1)
	b.update_camera(.1)
	check(gauge.energy_label.text=="5%" and gauge.energy_label.modulate==Color("ff6453"),"Critical warning at 5 percent")
	b.record_distance(meter.range_meters)
	b.update_camera(.1)
	check(meter.empty() and gauge.energy_label.text=="0%" and not gauge.energy_bar.visible,"Empty tank")
	check(api.sent.size()==2 and api.sent[-1].meters==meter.range_meters and b.hud.toast.contains("Tow"),"Final mileage and recovery")
	previous=b.position_2d
	b.drive(Vector2.UP,.1)
	b.drive(Vector2.DOWN,.1)
	b.set_destination(cafe)
	b.start_auto()
	check(previous==b.position_2d and not b.automatic and b.speed==0.,"No forward, reverse or automatic power")
	meter.apply(state("other",electric,0,3))
	check(meter.empty(),"Wrong vehicle ignored")
	meter.apply(state(key,electric,0,3))
	meter.apply(state(key,electric,meter.range_meters,2))
	b.update_camera(.1)
	check(not meter.empty() and meter.percent==100 and gauge.energy_label.text=="100%","Refill wins over old report")
	b.drive(Vector2.UP,.1)
	check(b.speed>0. and meter.meters>0.,"Throttle restored")
	b.speed=0.
	b.choosing=true
	trip.choice=Choices.new()
	trip.add_child(trip.choice)
	trip.choice.setup(trip)
	trip.choice.modes(cafe,Callable())
	check(not trip.choice.buttons.has("skip") and trip.choice.buttons.has("automatic")==electric,"Only factory tablets can auto-drive")
	if not electric:
		trip.choose(cafe,"automatic")
		check(not b.automatic and b.choosing,"A stale choice cannot drive")
	trip.close_choices()
	trip.free()
	b.free()

func phone_route() -> void:
	var data:=fixture(13.)
	data.boarded=true
	data.destination=cafe
	var b:=make(data)
	var trip:=trip_for(b)
	var host:Host=trip.game
	b.focused=true
	b.speed=4.
	press(b,KEY_P)
	check(not b.frozen and not host.channel,"Manual driver must stop before using the phone")
	b.start_auto()
	press(b,KEY_P)
	check(b.auto_phone and b.frozen and host.channel=="phone","Phone opens with automatic driving")
	var start:=b.position_2d
	var distance:=b.energy.meters
	press(b,KEY_F)
	var signals:=b.activity.signal_clock
	b.activity._process(.3)
	check(b.activity.signal_clock>signals,"Signals and traffic continue while browsing")
	b._process(.3)
	check(b.automatic and b.position_2d!=start and b.energy.meters>distance,"Automatic journey continues behind phone, input stays on phone")
	host.resume.call()
	check(b.automatic and b.destination.id==cafe.id and not b.frozen,"Closing phone preserves employed player's route")
	press(b,KEY_P)
	play_route(b)
	check(not b.driving and b.frozen and b.phone_stop==cafe and not events.has(cafe.id),"Complete parking without opening the destination over a phone")
	host.resume.call()
	check(events.count(cafe.id)==1 and not b.auto_phone,"Arrive once after putting away the phone")
	trip.free()
	b.free()

func phone_interruption() -> void:
	var data:=fixture(14.)
	data.boarded=true
	data.destination=cafe
	data.energy=state(data.vehicle,false,23999,1)
	var b:=make(data)
	var trip:=trip_for(b)
	b.start_auto()
	press(b,KEY_P)
	for i in 45:b._process(.1)
	check(b.frozen and b.energy.empty() and b.speed==0. and not b.automatic,"Coast safely to a stop if fuel runs out while on the phone")
	var at:=b.position_2d
	b.energy.apply(state(data.vehicle,false,20400,2))
	b.drive(Vector2.UP,.1)
	check(b.position_2d==at and not b.automatic,"Refill does not take control from the phone")
	trip.game.resume.call()
	b.drive(Vector2.UP,.1)
	check(b.speed>0.,"Player can drive after refilling and hanging up")
	trip.free()
	b.free()

func run() -> void:
	fuel(false)
	fuel(true)
	events.clear()
	phone_route()
	phone_interruption()
	await process_frame
	print("Vehicle energy and phone checks ",errors)
	quit(1 if errors else 0)
