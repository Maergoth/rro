extends "check-commute-street.gd"
const Parking=preload("res://scripts/public_parking.gd")
const Maps=preload("res://scripts/phone_maps.gd")
const Choices=preload("res://scripts/ride_choices.gd")
const Directory=preload("res://scripts/local_directory.gd")
const Services=preload("res://scripts/phone_services.gd")
var clinic:={"kind":"clinic","id":"clinic-0","name":"Clinic · Central","branchName":"Central","x":180.,"z":210.,
	"facing":-1,"lit":true,"mine":false,"accessible":true,"stories":1,"style":2,"area":"city"}
var relay:={"kind":"fuel","id":"fuel-1","name":"Fuel & charge · Northwest","branchName":"Northwest","x":140.,"z":130.,
	"facing":-1,"lit":true,"mine":false,"accessible":true,"stories":1,"style":2,"area":"city"}
var visits:Array=[]

class Trip extends Control:
	var street
	var chosen:Dictionary={}
	func choose(place:Dictionary,_mode:String) -> void:chosen=place
	func get_out(place:Dictionary) -> void:chosen=place

class Phone:
	var page:=""
	func open_app(slug:String) -> void:page=slug
	func region() -> String:return "us-mid-atlantic"
	func refresh() -> void:pass

func gps(b:Street) -> void:
	var trip:=Trip.new()
	trip.size=Vector2(1600,900)
	root.add_child(trip)
	trip.street=b
	var choice:=Choices.new()
	trip.add_child(choice)
	choice.setup(trip)
	var phone:=Phone.new()
	var services:=Services.new()
	b.has_phone=true
	for stop:Dictionary in [clinic,relay]:
		choice.destinations()
		check(choice.buttons.has(stop.kind),"Ride directory category "+stop.kind)
		choice.buttons[stop.kind].pressed.emit()
		choice.buttons[stop.id].pressed.emit()
		choice.buttons.manual.pressed.emit()
		check(trip.chosen==stop,"Ride choice "+stop.id)
		var host:=Directory.new()
		trip.add_child(host)
		host.add_child(host.bounds)
		host.notice=Label.new()
		host.add_child(host.notice)
		host.phone=phone
		host.launcher=phone
		host.game={"bootstrap":{},"current_restaurant_id":"","travel":trip,"phone_services":services,"directory_view":host}
		var maps:=Maps.new()
		host.add_child(maps)
		maps.size=Vector2(621.,1091.)
		maps.setup(host)
		for dims:Vector2 in [Vector2(621.,1091.),Vector2(1091.,621.)]:
			maps.size=dims
			maps._layout()
			for control in [maps.minus,maps.reset,maps.plus]:
				check(maps.chart.get_rect().encloses(control.get_rect()),"zoom controls fit the map")
			maps.plus.pressed.emit()
			check(maps.zoom>1. and not maps.minus.disabled,"zoom in enables zoom out")
			maps.minus.pressed.emit()
			check(is_equal_approx(maps.zoom,1.) and maps.center.is_equal_approx(maps.extent*.5),"whole district restored")
			check(not maps.filter.get_rect().intersects(maps.tow.get_rect()),"Tow button overlaps Maps search")
			check(maps.tow.get_rect().end.x<=dims.x and maps.scroll.size.y>0.,"Maps panel bounds")
		maps.tow.pressed.emit()
		check(phone.page=="tow","Maps to roadside assistance")
		for term in (["doctor","health"] if stop==clinic else ["relay","gas","EV"]):
			maps._results(term)
			check(maps.rows.get_child_count()==1 and maps.rows.get_child(0).text==stop.name,"Find "+term)
		maps.rows.get_child(0).pressed.emit()
		check(maps.chosen==stop and not maps.route.disabled,"Choose a search result")
		maps.route.pressed.emit()
		check(not services.pending and b.destination==stop,"Phone route "+stop.id)
		b.set_destination({})
	services.audio.free()
	services.free()
	trip.free()

func run() -> void:
	Street.Bindings.apply(Street.Bindings.defaults())
	var data:=fixture(14.)
	cafe.merge({"roleId":"","serving":true})
	data.places.append(clinic)
	data.places.append(relay)
	var b:=make(data)
	b.activity.set_process(false)
	b.clinic_requested.connect(func(place):visits.append(place.id))
	b.board()
	gps(b)
	var key:=Street.Preparation.cell(clinic)
	var block:=b.batches[key] as Street.Block
	check(block.station!=null and b.map_blocks[key].size()==1,"Dedicated clinic site")
	var center:=Street.point(clinic)
	var lamp:=block.station.get_node_or_null("ReceptionLight") as OmniLight3D
	check(lamp and lamp.distance_fade_enabled and lamp.omni_range>3.,"Reception light reaches visitors")
	check(block._paint.get_shader_parameter("clinic")==Vector3(center.x,center.y,1.) and block._paint!=b.paint,"Clinic strip lighting stays local")
	var start:=b.position_2d
	b.position_2d=center
	b.nearest()
	check(not b.clinic_reception,"Driver cannot check in")
	b.position_2d=start
	b.car_length=5.19
	b.car_width=2.38
	check(Parking.count(clinic)==6,"Six spaces")
	for n in Parking.count(clinic):
		var bay:=Parking.slot(clinic,n)
		var road:=Parking.entrance(bay)
		check(b.roads.contains(road,.1),"No road by clinic parking")
		for i in 11:check(not b.contacts.contact(b,road.lerp(Street.point(bay),i*.1),bay.yaw,true),"Clinic bay blocked "+str(n))
		var side:=signf(bay.x-center.x)
		var way:=PackedVector2Array([Street.point(bay),center+Vector2(side*12.9,bay.z-center.y),
			center+Vector2(side*12.9,-4.84),center+Vector2(0.,-4.84),center])
		for j in range(1,way.size()):
			for i in 100:
				var pt:=way[j-1].lerp(way[j],i*.01)
				check(b.walkable(pt),"Blocked from bay "+str([n,pt]))
	check(b.walkable(center) and not b.walkable(center+Vector2.DOWN*1.42),"Desk blocks movement behind the clerk")
	check(not b.walkable(center+Vector2(5.,-2.7)),"Front windows solid")
	clinic.takenBays=1
	b.set_destination(clinic)
	b.start_auto()
	check(b.route.slot.bay==1 and b.hud.route(b.position_2d,clinic)[-1]==Street.point(b.route.slot),"Map directs driver to first free bay")
	play_route(b)
	check(not b.driving and b.parking.placeId==clinic.id and b.can_board(),"Park and exit in reach of the car")
	check(b.walkable(b.position_2d) and not b.destination and not visits and not events.has(clinic.id),"No automatic appointment")
	check(block.seats.size()==10,"Waiting chairs available")
	var seat:Vector3=block.seats[0]
	var landing:=Vector2(seat.x+seat.z*1.1,seat.y)
	b.position_2d=landing
	b.yaw=-Vector2.UP.angle_to(Vector2(-seat.z,0.))
	b.nearest()
	press(b,KEY_E)
	check(b.seated==seat,"Sit in waiting area")
	press(b,KEY_E)
	check(not b.seated and b.position_2d==landing,"Stand at chair")
	for offset:Vector2 in [Vector2(0.,-5.01),Vector2(-2.6,-3.1),Vector2(0.,3.84),Vector2(0.,1.58)]:
		b.position_2d=center+offset
		b.nearest()
		check(not b.clinic_reception,"No check-in through glass, desk or at long range")
	b.position_2d=center
	b.nearest()
	b.position_2d=center+Vector2(0.,-5.12)
	press(b,KEY_E)
	check(not visits,"Stale prompt revalidates position")
	b.position_2d=center
	b.nearest()
	b.hud.timer=0.
	b.hud.refresh(1.)
	check(b.hud.action.text.contains("reception"),"On-foot check-in prompt")
	press(b,KEY_E)
	check(visits==["clinic-0"],"E opens the right clinic")
	for i in 600:
		if block.station.actor and block.station.actor.visible:break
		await process_frame
	check(block.station.actor and block.station.actor.visible and block.station.actor.rig,"Receptionist rig ready")
	var clerk:WeakRef=weakref(block.station.actor)
	b.position_2d=Vector2(415.,415.)
	b.stream()
	check(not clerk.get_ref(),"Clinic actor unloaded")
	b.free()
	data.vehicle=""
	b=make(data)
	b.position_2d=center+Vector2(-13.,-10.)
	b.set_destination(clinic)
	b.start_auto()
	for i in range(ceili(b.route.length/.1)):
		var p:=b.route.line.sample_baked(i*.1)
		check(b.walkable(p),"Blocked pedestrian route at "+str(p))
	play_route(b)
	check(not b.driving and b.position_2d.distance_to(center)<.1 and b.clinic_reception==clinic,"On-foot route to reception")
	b.free()
	await process_frame
	print("Clinic and Maps checks ",errors)
	quit(int(not errors.is_empty()))
