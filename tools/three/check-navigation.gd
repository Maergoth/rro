extends "check-commute-street.gd"
## Verify actual map controls, street pin navigation, and the heading-up display.

func on_glass(h,p:Vector2) -> Vector2:
	if h.device.has_method("release_screen"):h.device.elapsed=.3
	h.device._frame()
	return h.device.to_screen(h.chart.get_global_transform()*p)

func mouse(h,p:Vector2,id:int=1,down:=true) -> void:
	var e:=InputEventMouseButton.new()
	e.pressed=down
	e.button_index=id
	e.position=on_glass(h,p)
	e.global_position=e.position
	root.push_input(e,true)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var data=fixture(15.)
	for i in 11:
		var shop:=cafe.duplicate()
		shop.id="New"+str(i)
		shop.name=["Red Pepper","Blue Plate","Cherry Bar","Tacos Deluxe","Crisp","Harbor Light","Boardwalk","Lighthouse","Dave's Deli","Altitude Bistro","Sombrero"][i]
		shop.x=210+20*((i*31+64)%125)
		shop.z=250+20*((i*59+3)%90)
		data.places.append(shop)
	var b=make(data.merged({"vehicle":"puddlejumper-city-car-00"},true))
	b.board(true)
	b.hud.show_map()
	b.hud.select(cafe)
	mouse(b.hud,Vector2(557,320),2)
	check(b.hud.map_open and b.hud.active_pin==cafe and not b.destination,"without a device the map only previews places")
	b.hud.close_map()
	b.has_tablet=true
	check(b.hud.route_allowed() and b.navigation_model()=="harbor","a tablet enables routes on its own")
	b.set_destination(cafe)
	b.start_auto()
	check(not b.automatic,"a personal tablet is GPS only")
	b.free()
	b=make(data)
	b.board(true)
	check(b.hud.route_allowed() and b.can_auto(),"a built-in tablet supplies GPS and auto drive")
	b.set_destination(cafe)
	b.free_roam=false
	var h=b.hud
	b.position_2d=Vector2(1573.,1122.)
	b.yaw=.37
	b.update_camera()
	h.show_map()
	check(b.roads.zones.size()==4*b.roads.cells.x*b.roads.cells.y and b.roads.mask.get_size()==Vector2(b.roads.cells),"shared RGBA street and water mask")
	await shot("gps-world")
	var names:=[cafe.duplicate(),data.places[-1].duplicate()]
	names[0].address="16 Harbor Row"
	names[0].x=h.map_center.x
	names[0].z=h.map_center.y
	names[1].x=h.map_center.x-45.
	names[1].z=h.map_center.y+37.
	var base:Vector2=h.origin-h.map_center*h.factor
	h.draw_names(h.chart,names,base,Vector2.ZERO,false)
	var boxes:Dictionary=h.labeled.duplicate()
	for box:Rect2 in boxes:
		h.focus_pin(h.nearest_stop(box.get_center()))
		h.draw_names(h.chart,names,base,Vector2.ZERO,false)
		check(h.labeled==boxes and h.nearest_stop(box.get_center())==boxes[box],"hover cannot move labels")
	check(boxes.size()==2,"crowded map with two stable labels")
	h.sheet.plus.pressed.emit()
	check(h.factor>h.base_factor and not h.sheet.minus.disabled,"zoom in button")
	h.sheet.minus.pressed.emit()
	check(is_equal_approx(h.factor,h.base_factor),"zoom out button")
	h.reset_map()
	var cursor=Vector2(385.,322.)
	var world=h.map_center+(cursor-h.origin)/h.factor
	mouse(h,cursor,4)
	mouse(h,cursor,4,false)
	check(h.factor>h.base_factor and world.distance_to(h.map_center+(cursor-h.origin)/h.factor)*h.factor<.1,"wheel centered on cursor")
	h.locate()
	await shot("gps-zoom")
	var center=h.map_center
	mouse(h,cursor)
	var m=InputEventMouseMotion.new()
	m.position=on_glass(h,cursor+Vector2(97.,-24.))
	m.relative=Vector2(97.,-24.)
	m.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(m,true)
	mouse(h,cursor+Vector2(97.,-24.),1,false)
	check(h.map_open and center.distance_to(h.map_center)>15.,"pan")
	var pin=Vector2(611.,321.)
	var expected=b.street_slot(h.map_center+(pin-h.origin)/h.factor,b.yaw)
	mouse(h,pin,2)
	check(not h.map_open and b.destination.kind=="pin" and b.destination.slot==expected,"pin overrides preset")
	b.start_auto()
	b.update_camera()
	h.show_map()
	h.locate()
	await shot("gps-pin")
	mouse(h,Vector2(311.,185.),2)
	check(b.automatic and b.destination.slot!=expected,"automatic retarget")
	b.manual()
	b.ride={"rider":true}
	h.show_map()
	var prior=b.destination
	h.select(cafe)
	check(h.map_open and b.destination==prior and not h.route_allowed(),"passenger map cannot redirect the car")
	b.ride=null
	h.close_map()
	b.dealer=Street.Dealer.new(b,{"x":20.,"z":190.},Callable())
	b.dealer.seated=true
	b.dealer.testing=true
	h.show_map()
	check(not h.map_open,"test drive lock")
	b.dealer=null
	h.show_map()
	mouse(h,h.origin+(b.point(cafe)-h.map_center)*h.factor)
	mouse(h,h.origin+(b.point(cafe)-h.map_center)*h.factor,1,false)
	check(not h.map_open and b.destination==cafe,"address tap")
	var cabin=b.cockpit.cabin_view
	if not cabin.touch_display():
		b.has_phone=true
		cabin.install_mount()
		cabin.connect_phone()
	var nav=cabin.navigation if cabin.touch_display() else cabin.phone
	nav.next_ms=0
	nav.update(b)
	await shot("gps-cabin")
	if output and DisplayServer.get_name()!="headless":nav.screen.get_texture().get_image().save_png(output.path_join("gps-display.png"))
	check_endpoints(b,nav)
	b.free()
	for i in 8:await process_frame
	print("GPS checks ",errors)
	quit(1 if errors else 0)

func check_endpoints(b:Street,nav) -> void:
	var pump:={"kind":"fuel","id":"relay-test","name":"Relay","x":180.,"z":170.,"facing":-1}
	var custom:=home.merged({"residential":true,"buildSite":true,"garage":{"x":1,"y":14},
		"planWidth":56,"planHeight":44,"parcelShape":"block","exterior":{}},true)
	b.manual()
	b.position_2d=Vector2(176.3,160.)
	for destination:Dictionary in [pump,cafe,custom]:
		b.set_destination(destination)
		nav.next_ms=0
		nav.update(b)
		var bay:=Street.garage_slot(custom) if destination==custom else Street.Parking.destination(destination,false,[])
		var target:=Street.point(bay)
		check(nav.endpoint.is_equal_approx(target) and nav.guidance[-1].is_equal_approx(target),"Manual dot ends at the selected bay")
		check(nav.distance_label()==b.hud.meters(b.position_2d.distance_to(target)),"Distance to the bay, including rear garages")
	b.set_destination(pump)
	nav.next_ms=0
	nav.update(b)
	b.update_pumps([Vector2(176.3,170.)])
	nav.next_ms=0
	nav.update(b)
	check(nav.endpoint.is_equal_approx(Vector2(183.7,170.)),"Refresh the pump marker even while stationary")
	b.automatic=true
	b.plan_route()
	nav.next_ms=0
	nav.update(b)
	check(nav.endpoint.is_equal_approx(Street.point(b.route.slot)),"Automatic route uses the actual dispenser")
	b.update_pumps([])
	nav.next_ms=0
	nav.update(b)
	check(nav.endpoint.is_equal_approx(Vector2(176.3,170.)),"Automatic target follows a changed pump")
	b.manual()
	b.set_destination({})
	nav.next_ms=0
	nav.update(b)
	check(nav.endpoint==Vector2.INF and nav.guidance.is_empty(),"Clear the old marker and mileage when driving freely")
