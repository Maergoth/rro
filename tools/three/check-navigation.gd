extends "check-commute-street.gd"
## Verify actual map controls, street pin navigation, and the heading-up display.

func mouse(h,p:Vector2,id:int=1,down:=true) -> void:
	var e:=InputEventMouseButton.new()
	e.pressed=down
	e.button_index=id
	e.position=h.chart.get_global_transform()*p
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
	var cursor=Vector2(385.,322.)
	var world=h.map_center+(cursor-h.origin)/h.factor
	mouse(h,cursor,4)
	mouse(h,cursor,4,false)
	check(h.factor>h.base_factor and world.distance_to(h.map_center+(cursor-h.origin)/h.factor)<.01,"wheel centered on cursor")
	h.locate()
	await shot("gps-zoom")
	var center=h.map_center
	mouse(h,cursor)
	var m=InputEventMouseMotion.new()
	m.position=h.chart.get_global_transform()*(cursor+Vector2(97.,-24.))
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
	b.free()
	for i in 8:await process_frame
	print("GPS checks ",errors)
	quit(1 if errors else 0)
