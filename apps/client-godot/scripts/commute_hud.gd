extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## North-up street guide and destination picker. Only real addresses with
## access are selectable. Passing a restaurant does not start its simulation.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/ui_layout.gd")
const Route=preload("res://scripts/commute_route.gd")
const CITIES=preload("res://scripts/neighborhood.gd").CITIES
const INK:=Color("0b293cf2")
const BLUE:=Color("123f59")
const PAPER:=Color("fff9ea")
const LIME:=Color("beef69")
const MINT:=Color("87e9d0")
const GOLD:=Color("ffcb6c")
const ROAD:=Color("577583")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var view
var region:String
var speed_unit:String
var header:Label
var caption:Label
var speed:Label
var speed_panel:Panel
var bike_icon:Control
var car_icon:Control
var action:Label
var last_prompt:=""
var cursor:Control
var crosshair:Control
var compass:Control
var hint:Label
var look_command:Label
var map_open:=false
var sheet
var device
var map_trip
var card:Control
var radar:Control
var toast:=""
var timer:=0.
var interval:=0.
var font:=UI.font(800)
var origin:=Vector2(444.,332.)
var map_center:=Vector2.ZERO
var factor:=1.
var map_command:Button
var phone_command:Button
const Header=preload("res://scripts/play_header.gd")
var bar:Header
var menu_open:=false
var chart:Control
var stop_list:VBoxContainer
var stop_signature:=""
var last_map_tick:=0
var last_waypoint:=Vector2.INF
var next_direction:=""
var direction_stop:=""
var direction_tick:=0
var base_factor:=1.
var zoom_value:Button
var active_pin:Dictionary={}
var labeled:Dictionary={}
var panning:=false
var dragged:=false
var pan_start:Vector2
var pan_from:Vector2
var font_label:=UI.font(700)
var cached_route:=PackedVector2Array()
var cached_stop:Dictionary={}
var cached_start:=Vector2.INF
var cached_revision:=-1
var cached_driving:=false
var label_panel:=UI.box(INK,Color("81a8b6"),8,1)
var highlight_panel:=UI.box(MINT,INK,8,2)

func panel(parent:Control,rect:Rect2,color:Color,radius:=22) -> Panel:
	var p:=Panel.new()
	p.mouse_filter=MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel",UI.box(color,Color.TRANSPARENT,radius))
	UI.place(parent,p,rect)
	return p

func setup(host,data:Dictionary) -> void:
	view=host
	region=data.regionName
	speed_unit="mph" if view.region.begins_with("us-") or view.region.begins_with("gb-") else "km/h"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	card=Control.new()
	card.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,card,Rect2(0,0,1600,900))
	bar=Header.new()
	add_child(bar)
	bar.build(region,"car" if view.car else "player")
	car_icon=bar.glyph
	bike_icon=Control.new()
	bike_icon.mouse_filter=MOUSE_FILTER_IGNORE
	bike_icon.custom_minimum_size=Vector2(30,26)
	bike_icon.size_flags_vertical=SIZE_SHRINK_CENTER
	bar.row.add_child(bike_icon)
	bar.row.move_child(bike_icon,0)
	bike_icon.draw.connect(bicycle_icon.bind(bike_icon))
	header=bar.title
	caption=bar.readout("Location","")
	caption.size_flags_horizontal=SIZE_EXPAND_FILL
	caption.clip_text=true
	caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	look_command=bar.readout("Controls","",bar.GOLD)
	bar.personal(open_character,open_inventory)
	map_command=bar.command("Maps",show_map,"M")
	phone_command=bar.command("Phone",open_phone,"P")
	bar.menu("Street",toggle_menu)
	var beacon:=panel(card,Rect2(30,635,236,235),INK,24)
	radar=Control.new()
	radar.mouse_filter=MOUSE_FILTER_IGNORE
	radar.clip_contents=true
	UI.place(beacon,radar,Rect2(10,10,216,215))
	radar.draw.connect(sketch.bind(radar,false))
	speed_panel=panel(card,Rect2(1416,801,154,68),INK,30)
	speed=UI.text(speed_panel,Rect2(0,0,154,66),"",23,PAPER,830,CENTER)
	action=UI.text(card,Rect2(392,783,816,58),"",19,bar.GOLD,760,CENTER)
	action.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	action.add_theme_stylebox_override("normal",UI.box(bar.NAVY,Color.TRANSPARENT,14))
	compass=Control.new()
	UI.place(action,compass,Rect2(285,15,28,28))
	compass.mouse_filter=MOUSE_FILTER_IGNORE
	compass.draw.connect(vehicle_arrow)
	hint=UI.text(bar,Rect2(),"",16,bar.PAPER,700,CENTER)
	hint.custom_minimum_size.y=38
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_stylebox_override("normal",UI.box(Color("0d2e40fa"),Color.TRANSPARENT,0))
	crosshair=Control.new()
	crosshair.name="DrivingCrosshair"
	crosshair.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(card,crosshair,Rect2(790,440,20,20))
	crosshair.modulate.a=.44
	crosshair.draw.connect(draw_crosshair)
	cursor=panel(card,Rect2(795,445,10,10),PAPER,5)
	cursor.add_theme_stylebox_override("panel",UI.box(PAPER,INK,5,2))
	resized.connect(layout)
	add_to_group("ui_scale_views")
	layout()
	refresh(0.)

func draw_crosshair() -> void:
	var center:=crosshair.size*.5
	for d:Vector2 in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		crosshair.draw_line(center+d*2.,center+d*8.,INK,3.,true)
		crosshair.draw_line(center+d*2.5,center+d*7.5,PAPER,1.4,true)

func bicycle_icon(plate:Control) -> void:
	plate.draw_set_transform(Vector2(-12,-17),0.,Vector2(.71,.71))
	for x in [26,50]:
		plate.draw_circle(Vector2(x,48),8.,MINT,false,2.7,true)
	plate.draw_polyline([Vector2(26,48),Vector2(33,37),Vector2(44,37),Vector2(37,48),
		Vector2(26,48)],MINT,2.6,true)
	plate.draw_line(Vector2(37,48),Vector2(31,32),MINT,2.6,true)
	plate.draw_line(Vector2(27,32),Vector2(35,32),MINT,3.,true)
	plate.draw_polyline([Vector2(50,48),Vector2(42,30),Vector2(48,30)],MINT,2.6,true)

func layout() -> void:
	var k:=minf(size.x/1600.,size.y/900.)
	for element in [card]:
		if is_instance_valid(element):
			element.scale=Vector2.ONE*k
			element.position=(size-Vector2(1600,900)*k)*.5
	refresh_ui_scale()

func refresh_ui_scale() -> void:
	if not is_instance_valid(radar):return
	var k:=Layout.factor()
	var beacon:Panel=radar.get_parent()
	beacon.scale=Vector2.ONE*k
	beacon.position=Vector2(30,870.-beacon.size.y*k)
	Layout.place(beacon,"radar",card.size)
	speed_panel.scale=Vector2.ONE*k
	speed_panel.position=Vector2(1570,869)-speed_panel.size*k
	Layout.place(speed_panel,"speed",card.size)
	position_action()

func position_action() -> void:
	if not action.visible:return
	var prompt:=action.text+(" >" if compass.visible else "")
	if prompt!=last_prompt:
		last_prompt=prompt
		var width:=0.
		var face:=action.get_theme_font("font")
		for line in action.text.split("\n"):
			width=maxf(width,face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x)
		action.size.x=minf(816.,width+(105. if compass.visible else 44.))
		action.size.y=maxf(45.,12.+action.get_line_height()*action.get_line_count()+3.*(action.get_line_count()-1))
		compass.position=Vector2(14.,(action.size.y-compass.size.y)*.5)
	var k:=Layout.factor()
	if not view.driving:k=minf(k,(card.size.x-2.*(45.+236.*k))/action.size.x)
	action.scale=Vector2.ONE*k
	action.position=Vector2((card.size.x-action.size.x*k)*.5,102. if view.driving else 841.-action.size.y*k)
	Layout.place(action,"action",card.size)

func at_dealer() -> bool:
	return view.dealer and not view.dealer.seated and (view.dealer.first_visit or view.dealer.at_shop())

func can_inventory() -> bool:
	return is_instance_valid(view.angling) and not view.driving and not passenger() and not view.arrival

func open_inventory() -> void:
	if can_inventory() and not map_open:view.angling.open_box(false)

func open_character() -> void:
	if not can_inventory() or map_open or view.frozen:return
	release_menu()
	view.release()
	view.frozen=true
	var sheet_view:=bar.panel_for("duty_character")
	view.angling.trip.add_child(sheet_view)
	sheet_view.setup(view.angling.trip.game)
	sheet_view.tree_exited.connect(resume_character,CONNECT_ONE_SHOT)

func resume_character() -> void:
	if not is_inside_tree() or not is_visible_in_tree():return
	view.frozen=false
	view.capture()

func can_phone() -> bool:
	return view.has_phone and not view.arrival and (passenger() or ((view.automatic or absf(view.speed)<=.1) and not (view.dealer and view.dealer.seated)))

func open_phone() -> void:
	if not view.has_phone:
		tell("Buy a phone or tablet from the newspaper or computer at home.")
		return
	if not can_phone() or map_open:return
	release_menu()
	view.directory_requested.emit("phone")

func toggle_menu() -> void:
	if map_open or view.arrival:return
	if at_dealer():
		view.dealer.browse()
		return
	if menu_open:
		release_menu()
		view.capture()
	else:
		menu_open=true
		view.release()
		bar.expanded(true)
	refresh(1.)

func release_menu() -> void:
	if not menu_open:return
	menu_open=false
	bar.expanded(false)
	hint.hide()

func tell(message:String) -> void:
	toast=message
	timer=2.5
	interval=0.

func meters(n:float) -> String:
	if speed_unit=="mph":return "%d ft"%roundi(n*3.28084) if n<153. else "%.1f mi"%(n/1609.34)
	return "%d m"%roundi(n) if n<1000. else "%.1f km"%(n/1000.)

func vehicle_arrow() -> void:
	if not view.car:return
	var offset:Vector2=(view.boarding_point()-view.position_2d).normalized().rotated(view.yaw)
	var normal:=offset.orthogonal()
	var c:=Vector2.ONE*14.
	compass.draw_colored_polygon([c+offset*13.,c-offset*8.+normal*8.,c-offset*4.,c-offset*8.-normal*8.],GOLD)

func refresh(delta:float) -> void:
	timer-=delta
	interval-=delta
	if interval>0:return
	interval=.05
	var p:Vector2=view.position_2d
	if map_open and is_instance_valid(chart) and Time.get_ticks_msec()>=last_map_tick:
		last_map_tick=Time.get_ticks_msec()+200
		if sheet.audio_page and sheet.audio_page.visible:
			sheet.sync_audio()
			refresh_device()
		elif passenger():
			chart.queue_redraw()
			refresh_device()
	var target:Dictionary=view.destination
	header.text=str(target.name) if target else region
	caption.text=meters(p.distance_to(view.door(target)))+"    ·    "+region if target else "On foot" if not view.driving else "Free ride" if view.bicycle else "Free drive"
	look_command.text="Mouse   Look"
	bar.show_personal(can_inventory())
	phone_command.visible=can_phone()
	phone_command.text="Tablet" if view.phone_model=="harbor" else "Phone"
	map_command.visible=not view.arrival and not (view.dealer and (view.dealer.seated or view.dealer.first_visit))
	bar.toggle.visible=not view.arrival and not (view.dealer and (view.dealer.seated or view.dealer.first_visit and not view.dealer.offers))
	bar.toggle.text="Directory" if at_dealer() else "Ride" if view.driving else "Street"
	var in_car:bool=view.driving and not view.bicycle
	if in_car and target and not view.cockpit.cabin_view.has_gps():
		caption.text=directions(p,target)
	bike_icon.visible=view.bicycle
	car_icon.visible=not view.bicycle
	var reserve:bool=in_car and (view.energy.low() or menu_open)
	speed_panel.visible=(view.driving and view.bicycle) or reserve
	radar.get_parent().visible=not in_car
	var can_ask:bool=not view.driving and view.ride and not view.ride.rider and view.ride.driver_at_reticle()
	var aiming:bool=not menu_open and not map_open and not view.choosing and not view.frozen and not view.arrival
	cursor.visible=aiming and (view.refuel.aiming or can_ask or (in_car and not view.cockpit.cabin_view.focus.is_empty()))
	crosshair.visible=aiming and (in_car or not view.refuel.site.is_empty()) and not cursor.visible
	compass.hide()
	if reserve:
		speed.text=("Battery" if view.energy.electric else "Gas")+"   %d%%\n"%view.energy.percent+meters(view.energy.range_meters-view.energy.meters)
		speed.modulate=Color("ffab68") if view.energy.low() else Color.WHITE
	else:
		speed.modulate=Color.WHITE
		speed.text="%d  %s"%[roundi(absf(view.speed)*(2.23694 if speed_unit=="mph" else 3.6)),speed_unit]
	if timer>0:action.text=toast
	elif view.seated:action.text=Bindings.hint("E    Stand up")
	elif view.refuel.hint:action.text=Bindings.hint(view.refuel.hint)
	elif view.fuel_station:
		action.text=Bindings.hint("E    Relay   ·   Buy snacks") if not view.driving else ("Walk left to step out" if view.doors_open() else Bindings.hint("E   Open door   ·   Step out to "+("charge" if view.energy.electric else "refuel")))
	elif view.clinic_reception:action.text=Bindings.hint("E    Clinic   ·   Check in at reception")
	elif can_ask:action.text=Bindings.hint("E    Ask for a ride")
	elif cursor.visible:action.text="Click   ·   "+view.cockpit.cabin_view.hint
	elif view.doors_open():action.text="Walk left to step out" if view.cockpit.cabin_view.open[0] else "Close the passenger door"
	elif in_car and view.energy.empty():action.text=view.energy.recovery_hint()
	elif view.automatic:action.text=Bindings.hint("Automatic    ·    F    Take control")
	elif in_car and view.handling.handbrake:action.text="Handbrake   ·   Release to regain grip" if absf(view.handling.slip)>.14 else "Handbrake"
	elif view.driving and view.garage and absf(view.speed)<3.:
		if absf(view.speed)>.05:action.text="Come to a stop"
		else:action.text="Get out to park" if in_car else Bindings.hint("E    Dismount")
	elif view.driving:action.text=""
	elif view.shopping_homes and view.realty.target:action.text=Bindings.hint("E    Inspect    ·    ")+str(view.realty.target.title)
	elif view.bench_target:action.text=Bindings.hint("E    Sit on bench")
	elif view.angling and view.angling.prompt():action.text=Bindings.hint("E    ")+view.angling.prompt()
	elif view.reading_distance:action.text=Bindings.hint("E    Read paper   ·   Jobs and shopping")
	elif view.nearby.get("kind")=="restaurant" and is_instance_valid(view.dining):action.text=Bindings.hint(view.dining.prompt(view.nearby))
	elif view.nearby.get("seeking",false):action.text=Bindings.hint("E    Ask about jobs at ")+str(view.nearby.name)
	elif view.locked_unit:action.text=view.locked_unit
	elif view.nearby.get("mine",false) and view.nearby.kind=="home":
		action.text=Bindings.hint("E    Open door")
		if view.nearby.has("apartmentStories"):action.text+="   ·   Unit %d01"%(int(view.nearby.get("apartmentFloor",0))+1)
		if view.doorstep and p.distance_squared_to(Vector2(view.doorstep.position.x,view.doorstep.position.z))<4.8:
			action.text+="\nLook down to read the paper"
	elif view.nearby:action.text=("Walk in   ·   " if view.nearby_door.x>=0 else "")+Bindings.hint("E    Enter ")+str(view.nearby.name)
	elif view.can_board():action.text=Bindings.hint("E    Ride bicycle") if view.bicycle else Bindings.hint("E    Drive")
	elif view.build_site and not view.seated:action.text=Bindings.hint("B    Build")
	elif not view.driving and view.car:
		compass.show()
		compass.queue_redraw()
		action.text=("Bicycle" if view.bicycle else "Car")+"   ·   "+meters(p.distance_to(view.boarding_point()))
	else:action.text=""
	if view.build_site and not view.driving and not view.seated and not view.automatic and not view.arrival and action.text!=Bindings.hint("B    Build"):
		action.text+="   ·   "+Bindings.hint("B    Build")
	if not view.driving and view.parking.has("towAt"):
		var seconds:int=view.tow_seconds()
		var warning:="Blocking traffic   ·   Tow in %d:%02d"%[floori(seconds/60.),seconds%60] if seconds>0 else "Checking tow location…"
		action.text+=("\n" if action.text else "")+warning
	action.visible=not action.text.is_empty()
	# Keep the immediate action by the reticle. Longer directions get a
	# second line and the shortcut list lives under the shared header.
	hint.visible=menu_open or at_dealer() or (view.dealer and view.dealer.seated)
	hint.text=Bindings.hint("WASD   Ride     ·     Shift   Sprint     ·     E   Dismount") if view.driving else Bindings.hint("WASD   Walk     ·     Shift   Run     ·     E   Interact")
	if view.automatic:
		hint.text=Bindings.hint("Mouse   Look around       ·       F   Take control")
		if can_phone():hint.text+=Bindings.hint("     ·     P   ")+phone_command.text
	elif view.destination and view.can_auto():hint.text+=Bindings.hint("      ·      F   Auto" if view.car else "      ·      F   Walk")
	var shortcut:=Bindings.hint("     ·     V   Maps") if view.has_navigation() else Bindings.hint("     ·     V   Shop homes")
	if view.driving and not view.automatic and absf(view.speed)<.25:hint.text+=shortcut
	if in_car and not view.automatic:
		hint.text=Bindings.hint("WASD   Drive   ·   Shift   Boost   ·   Space   Handbrake   ·   E   Door")
		if view.destination and view.can_auto():hint.text+=Bindings.hint("     ·     F   Auto")
		if absf(view.speed)<.25:hint.text+=shortcut
	if view.dealer:view.dealer.update_hud(self)
	if view.ride and view.ride.peer:
		if not view.ride.rider and not view.arrival and not view.automatic and absf(view.speed)<=.05:
			look_command.text=Bindings.hint("N   End ride")
		if view.ride.rider:
			caption.text="Riding with "+view.ride.peer
			hint.text="Click   Radio, air or passenger door"+(Bindings.hint("   ·   P   ")+phone_command.text if view.has_phone else "")
			if view.cockpit.cabin_view.open[1]:hint.text="Walk toward the open door to exit"
			elif view.doors_open() and not cursor.visible and timer<=0:action.text="Driver’s door open"
	look_command.visible=bar.size.x>=1000 and not at_dealer()
	position_action()
	if not in_car:radar.queue_redraw()

# A short written road card is usable in an older car, even without a
# mounted phone. Recompute only as the driver moves through the junctions.
func directions(at:Vector2,dest:Dictionary) -> String:
	var now:=Time.get_ticks_msec()
	if direction_stop==dest.id and (now<direction_tick or at.distance_squared_to(last_waypoint)<1.):return next_direction
	direction_tick=now+425
	last_waypoint=at
	direction_stop=dest.id
	next_direction=dest.get("address",dest.name)
	var points:=route(at,dest)
	var initial:=Vector2.ZERO
	var distance:=0.
	for i in range(1,points.size()-1):
		var delta:=points[i]-points[i-1]
		if delta.length()<3.:continue
		var toward:=delta.normalized()
		if initial==Vector2.ZERO:initial=toward
		elif initial.dot(toward)<.9:
			var turn:="Right" if initial.cross(toward)>0. else "Left"
			next_direction=turn+" in "+meters(distance)+"  ·  "+next_direction
			return next_direction
		distance+=delta.length()
	if initial!=Vector2.ZERO and distance>7.:
		var cardinal:String=["E","SE","S","SW","W","NW","N","NE"][posmod(roundi(initial.angle()*4./PI),8)]
		next_direction=cardinal+" "+meters(distance)+"  ·  "+next_direction
	return next_direction

func passenger() -> bool:
	return view.ride!=null and view.ride.rider

func can_browse() -> bool:
	return not view.arrival and not (view.dealer and (view.dealer.testing or view.dealer.seated))

func route_allowed() -> bool:
	return can_browse() and not passenger() and view.has_navigation()

func show_map(trip=null) -> void:
	if map_open:return
	if not can_browse():
		tell("Finish the test drive first" if view.dealer and view.dealer.seated else "The driver sets the route")
		return
	release_menu()
	bar.hide()
	map_open=true
	view.release()
	# Show keys and invitations granted since this drive began.
	view.request_places()
	card.hide()
	sheet=preload("res://scripts/street_maps.gd").new()
	var host=trip if trip else view.get_parent()
	if route_allowed() and host and host.has_method("mount_choices") and host.street==view:
		map_trip=host
	var dash=null
	if view.driving and not view.bicycle:
		var cab=view.cockpit.cabin_view
		if cab and cab.has_gps():dash=cab.navigation if cab.touch_display() else cab.phone
	if dash:
		device=preload("res://scripts/dashboard_apps.gd").new()
		add_child(device)
		device.present(view,dash,sheet)
	elif view.navigation_model():
		device=preload("res://scripts/personal_phone.gd").new()
		add_child(device)
		device.present(sheet,view.character_style,view.navigation_model())
		device.rotated.connect(sheet.layout)
	else:
		# A printed street guide allows inspection without granting GPS.
		device=preload("res://scripts/held_order_device.gd").new()
		add_child(device)
		sheet.size=Vector2(1440,810)
		device.mount({"iso":null},sheet,true)
	sheet.build(self,dash!=null,device.has_method("grip_rect"))

func refresh_device() -> void:
	if map_open and is_instance_valid(device):device.refresh()

func _input(event:InputEvent) -> void:
	if not map_open or not is_visible_in_tree() or not is_instance_valid(device):return
	if event is InputEventMouse:
		device.device_input(make_input_local(event))
	elif event is InputEventKey and event.pressed and not event.echo:
		match Bindings.code(event):
			KEY_ESCAPE:
				if sheet.audio_page and sheet.audio_page.visible:sheet.switch_app()
				elif map_trip and map_trip.choice.previous.is_valid():map_trip.choice.go_back()
				else:close_map()
			KEY_M,KEY_V:close_map()
			KEY_PLUS,KEY_KP_ADD,KEY_EQUAL:magnify(1./.72,origin)
			KEY_MINUS,KEY_KP_SUBTRACT:magnify(.72,origin)
			_:
				if event.keycode!=KEY_SPACE:
					device.surface.push_input(event.duplicate(),true)
					refresh_device()
	get_viewport().set_input_as_handled()

func refresh_stops() -> void:
	if not map_open:return
	chart.queue_redraw()
	refresh_device()
	if sheet.clear:sheet.clear.visible=route_allowed() and not view.destination.is_empty() and not (sheet.audio_page and sheet.audio_page.visible)
	if map_trip:return
	var signature:String=",".join(view.places.filter(func(p):return p.get("accessible",false)).map(func(p):return p.id+str(p.get("takenBays",0))))+"|"+view.destination.get("id","")
	if stop_signature==signature:return
	stop_signature=signature
	active_pin={}
	for old in stop_list.get_children():
		stop_list.remove_child(old)
		old.queue_free()
	var stops:Array=view.places.filter(func(p):return p.get("accessible",false) and p!=view.destination)
	var at:Vector2=view.position_2d
	stops.sort_custom(func(a,b):return at.distance_squared_to(view.point(a))<at.distance_squared_to(view.point(b)))
	if view.destination:
		if route_allowed():add_stop(stop_list,{},"Clear route","Explore freely")
		stops.push_front(view.destination)
	for place in stops:
		var kind:String={"pin":"Street","home":"Home","dealer":"Dealership","fishing":"Fishing","fuel":"Relay","clinic":"Clinic"}.get(place.kind,"Restaurant")
		var spaces:=""
		if Route.Parking.count(place):spaces="   ·   P" if Route.Parking.first(place) else "   ·   Lot full"
		add_stop(stop_list,place,place.name,place.get("address",kind)+"   ·   "+meters(at.distance_to(view.door(place)))+spaces)
	if not stops:UI.text(stop_list,Rect2(0,0,421,52),"No accessible stops nearby",19,PAPER,640)

func add_stop(list:VBoxContainer,place:Dictionary,title:String,detail:String) -> void:
	var btn:=UI.button(list,Rect2(0,0,420,78),"",select.bind(place))
	btn.custom_minimum_size=Vector2(420,78)
	var active:bool=view.destination==place
	UI.skin(btn,Color("13635e") if active else BLUE,MINT if active else ROAD,Color("246580"),16)
	var symbol:String={"home":"home","dealer":"car","pin":"earth","fishing":"earth","clinic":"clinic","fuel":"fuel"}.get(place.get("kind",""),"server" if place else "left")
	UI.mark(btn,symbol,18,23,31,LIME if active else PAPER)
	var name_label:=UI.text(btn,Rect2(67,6,334,36),title,20,PAPER,740)
	name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.text(btn,Rect2(67,39,334,30),detail,17,MINT,620)
	if place:
		btn.mouse_entered.connect(focus_pin.bind(place))
		btn.focus_entered.connect(focus_pin.bind(place))
		btn.mouse_exited.connect(focus_pin.bind({}))
		btn.focus_exited.connect(focus_pin.bind({}))

func close_map() -> void:
	if not map_open:return
	map_open=false
	if is_instance_valid(map_trip) and map_trip.street.choosing:map_trip.close_choices()
	map_trip=null
	if is_instance_valid(device):
		if device.has_method("release_screen"):device.release_screen()
		device.hide()
		device.queue_free()
	device=null
	bar.show()
	panning=false
	dragged=false
	active_pin={}
	labeled.clear()
	stop_list=null
	chart=null
	sheet=null
	card.show()
	view.capture()
	interval=0.
	refresh(0.)

func select(place:Dictionary) -> void:
	if not map_open:return
	if not route_allowed():
		if place:
			factor=maxf(factor,1.9)
			recenter(view.point(place))
			focus_pin(place)
		return
	if place and not (place.get("accessible",false) or place.kind=="pin" or place==view.destination):return
	if place and map_trip:
		map_trip.choice.modes(place,map_trip.choice.destinations)
		if map_open:focus_pin(place)
		return
	if view.destination!=place:
		view.free_roam=true
		view.set_destination(place)
	close_map()

func focus_pin(place:Dictionary) -> void:
	if not map_open or active_pin==place:return
	active_pin=place
	sheet.detail(place)
	chart.queue_redraw()
	refresh_device()

func reset_map() -> void:
	factor=base_factor
	zoom_value.text="Full map"
	recenter(view.extent*.5)

func locate() -> void:
	factor=maxf(factor,base_factor*4.)
	recenter(view.position_2d)

func recenter(at:Vector2) -> void:
	var half:=Vector2(view.extent*.5).min(origin/factor)
	map_center=at.clamp(half,view.extent-half)
	zoom_value.text="Full map" if factor<=base_factor else "Reset   %.1f×"%(factor/base_factor)
	focus_pin({})
	labeled.clear()
	chart.queue_redraw()
	sheet.update_zoom()
	refresh_device()

func magnify(amount:float,pointer:Vector2) -> void:
	var fixed:=map_center+(pointer-origin)/factor
	factor=clampf(factor*amount,base_factor,base_factor*14.)
	recenter(fixed-(pointer-origin)/factor)

func nearest_stop(pixel:Vector2) -> Dictionary:
	for box:Rect2 in labeled:
		if box.has_point(pixel):return labeled[box]
	var best:=15.
	var hit:Dictionary={}
	for place in view.places:
		if not place.get("accessible",false):continue
		var distance:float=(origin+(view.point(place)-map_center)*factor).distance_to(pixel)
		if distance<best:
			hit=place
			best=distance
	return hit

func map_click(event:InputEvent) -> void:
	if not map_open or not can_browse():return
	if event is InputEventMouseMotion:
		if panning and not (event.button_mask&MOUSE_BUTTON_MASK_LEFT):panning=false
		if panning:
			var offset:Vector2=event.position-pan_start
			if offset.length_squared()>16.:dragged=true
			if dragged:recenter(pan_from-offset/factor)
		else:focus_pin(nearest_stop(event.position))
		chart.mouse_default_cursor_shape=CURSOR_POINTING_HAND if active_pin else CURSOR_DRAG
		return
	if not event is InputEventMouseButton:return
	if event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			panning=true
			dragged=false
			pan_start=event.position
			pan_from=map_center
		elif panning:
			panning=false
			if not dragged and Rect2(Vector2.ZERO,chart.size).has_point(event.position):
				var hit:=nearest_stop(event.position)
				if hit:select(hit)
		return
	if not event.pressed or panning:return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		magnify(1./.75 if event.button_index==MOUSE_BUTTON_WHEEL_UP else .75,event.position)
	elif event.button_index==MOUSE_BUTTON_RIGHT and route_allowed():
		var raw:Vector2=map_center+(event.position-origin)/factor
		var slot:Dictionary=view.street_slot(raw.clamp(Vector2.ONE*8.,view.extent-Vector2.ONE*8.),view.yaw)
		var facing:=-1 if float(slot.z)>roundf(slot.z/40.)*40. else 1
		var stop:={"kind":"pin","id":"pin","name":"Dropped pin","slot":slot,"x":slot.x,"z":slot.z,"facing":facing}
		if view.roads:
			var road:String=view.roads.street_name(Vector2(slot.x,slot.z))
			if road:stop.address=road
		select(stop)

func route(from:Vector2,to:Dictionary) -> PackedVector2Array:
	# Reuse the same street path for the dash, miniradar and atlas. Keep
	# the current marker exact while a driver is sitting at a light.
	var revision:int=view.roads.revision if view.roads else 0
	if cached_start!=from or cached_stop!=to or cached_revision!=revision or cached_driving!=view.driving:
		cached_revision=revision
		cached_driving=view.driving
		cached_stop=to
		cached_start=from
		var bay:=Route.Parking.destination(to,view.bicycle,view.occupied_pumps) if view.driving else {}
		var target:=Route.target(to,view.driving,bay)
		if view.driving and to.get("kind")=="fuel" and not bay:target=Vector2(to.x,to.z-10.)
		var finish:Vector2=view.door(to)
		if bay:finish=view.point(bay)
		elif view.driving and Route.Parking.count(to):
			finish=view.point(view.street_slot(target-Vector2(0.,2.8*to.facing),view.yaw))
		if view.driving and to.kind=="home" and to.get("mine",false):
			finish=view.point(view.garage_slot(to))
			target.x=finish.x
		var path:PackedVector2Array=view.roads.path(from,target) if view.roads and view.roads.cells.x>0 else Route.streets(from,target)
		cached_route=PackedVector2Array([from])
		for point in path:
			if point.distance_squared_to(cached_route[-1])>.001:cached_route.append(point)
		if to.get("kind")=="fuel" and not view.driving:
			cached_route.append(Vector2(target.x,to.z+7.1))
			cached_route.append(Vector2(to.x,to.z+7.1))
		cached_route.append(finish)
	return cached_route.duplicate()

# Shared north-up and heading-up map projection. Restrict detail to the
# visible neighbourhood. The road mask is shared with rendering and A*.
static func segment(way:PackedVector2Array,from:Vector2,to:Vector2,turns:PackedByteArray,a:int,b:int,r:float) -> void:
	var dir:=(to-from).normalized()
	way.append(from+dir*(r if turns and turns[a] else -.42))
	way.append(to-dir*(r if turns and turns[b] else -.42))

func paint_streets(canvas:CanvasItem,center:Vector2,ref:Vector2,scale_px:float,heading:float,viewport:Vector2,color:Color,full:=false) -> void:
	var block:float=view.BLOCK
	var reach:Vector2=viewport*.5/scale_px
	if heading!=0.:reach=Vector2.ONE*reach.length()
	var lo:=Vector2i(((ref-reach)/block).floor().max(Vector2.ZERO))
	var hi:=Vector2i(((ref+reach)/block).ceil().min(view.extent/block))
	var offset:=center-ref.rotated(heading)*scale_px
	canvas.draw_set_transform(offset,heading,Vector2.ONE*scale_px)
	var roads=view.roads
	if roads and roads.chart:
		canvas.draw_rect(Rect2(Vector2.ZERO,view.extent).grow(160.),Color("19546a"))
		canvas.draw_texture_rect(roads.chart,Rect2(Vector2.ZERO,view.extent),false)
	var arterial:=PackedVector2Array()
	var streets:=PackedVector2Array()
	var turns:PackedByteArray=roads.turns if roads else PackedByteArray()
	var stride:int=roads.stride if roads else 0
	var links:PackedByteArray=roads.links if roads else PackedByteArray()
	# Keep road bends legible at both the district and street scales.
	var radius:=clampf(4.5/scale_px,4.8,13.)
	for x in range(lo.x,hi.x):
		for y in range(lo.y,hi.y):
			var base:=Vector2(x,y)*block
			var k:=Vector2i(x,y)
			var active:bool=roads and x<roads.cells.x and y<roads.cells.y
			var edge:int=roads.sides_at(k) if active else 15
			var main:int=roads.zones[(x+y*roads.cells.x)*4+2] if active else 0
			if active and roads.protected.has(k):
				canvas.draw_rect(Rect2(base+Vector2.ONE*5.,Vector2.ONE*30.),Color("267692") if roads.protected[k]&4 else Color("415e6e"))
			if scale_px>=1.25 and active and roads.at(k)==".":
				for place:Dictionary in view.map_blocks.get(k,[]):
					if place.kind=="parking":continue
					if place.kind=="scenery" and not edge&(1 if place.facing<0 else 4):continue
					var p:Vector2=view.point(place)
					var dims:=Vector2(12.,7.) if place.kind!="dealer" else Vector2(25.,12.)
					if place.kind=="clinic":
						dims=Vector2(22.8,11.63)
						p.y+=3.05
					elif place.kind=="fuel":
						canvas.draw_rect(Rect2(p-Vector2(9.8,4.17),Vector2(19.6,9.08)),Color("849ba1"))
						dims=Vector2(12.8,10.24)
						p.y+=15.1
					else:p.x+=2.7 if fposmod(p.x,block)<20. else -2.7
					canvas.draw_rect(Rect2(p-dims*.5,dims),Color("536878") if place.kind=="scenery" else Color("849ba1"))
			if scale_px>=1.25 and active and roads.protected.has(k):
				for place:Dictionary in view.map_blocks.get(k,[]):
					for i in Route.Parking.on_site(place):
						var bay:=Route.Parking.slot(place,i)
						var p:Vector2=view.point(bay)
						var half:=Vector2(2.8,1.35) if absf(sin(bay.yaw))>.5 else Vector2(1.35,2.8)
						var color_bay:=Color("db7959") if Route.Parking.occupied(place)&(1<<i) else MINT
						canvas.draw_rect(Rect2(p-half,half*2.),color_bay)
			var right:=Vector2(block,0.)
			var down:=Vector2(0.,block)
			var idx:int=x+y*stride
			if active and turns[idx]:
				var a:=Vector2.RIGHT if turns[idx]&2 else Vector2.LEFT
				var b:=Vector2.DOWN if turns[idx]&4 else Vector2.UP
				var corner:=base+(a+b)*radius
				var major:bool=roads.links[idx]&48 or (x>0 and roads.links[idx-1]&16) or (y>0 and roads.links[idx-stride]&32)
				var way:=arterial if major else streets
				var previous:=base+a*radius
				for n in range(1,6):
					var point:=corner-(a*sin(n*PI*.1)+b*cos(n*PI*.1))*radius
					way.append(previous)
					way.append(point)
					previous=point
			# Draw a street as one stroke through all its intersections.
			# This also avoids alpha seams every 40 m on the zoomed-out map.
			if edge&1 and (not active or x==lo.x or (links[idx-1]&17)!=(links[idx]&17)):
				var blocks:=1
				while active and x+blocks<hi.x and (links[idx+blocks]&17)==(links[idx]&17):blocks+=1
				segment(arterial if main&1 else streets,base,base+right*blocks,turns,idx,idx+blocks,radius)
			if edge&8 and (not active or y==lo.y or (links[idx-stride]&34)!=(links[idx]&34)):
				var blocks:=1
				while active and y+blocks<hi.y and (links[idx+blocks*stride]&34)==(links[idx]&34):blocks+=1
				segment(arterial if main&8 else streets,base,base+down*blocks,turns,idx,idx+blocks*stride,radius)
			if edge&48:
				var way:=arterial if main&48 else streets
				way.append(base+(right if edge&32 else Vector2.ZERO))
				way.append(base+down+(right if edge&16 else Vector2.ZERO))
			if edge&2 and x==hi.x-1:
				segment(arterial if main&2 else streets,base+right,base+down+right,turns,idx+1,idx+stride+1,radius)
			if edge&4 and y==hi.y-1:
				segment(arterial if main&4 else streets,base+down,base+down+right,turns,idx+stride,idx+stride+1,radius)
	var line_width:=clampf(3.5*scale_px,.9,9.)/scale_px if full else 6.6
	var major_width:=clampf(5.2*scale_px,1.6,13.)/scale_px if full else 7.4
	if streets:
		var minor:=Color(color,clampf(.62*scale_px+.34,.53,1.)) if full else color
		canvas.draw_multiline(streets,minor,line_width,true)
	if arterial:
		var tint:=Color("a6bac3") if full else color.lightened(.2)
		canvas.draw_multiline(arterial,tint,major_width,true)
	canvas.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)

func sketch(canvas:Control,full:bool) -> void:
	if not full and view.dealer and view.dealer.at_shop():
		view.dealer.sketch(canvas)
		return
	var center:=canvas.size*.5
	var at:Vector2=view.position_2d
	var ref:Vector2=map_center if full else at
	var scale_px:=factor if full else 2.
	var base:=center-ref*scale_px
	var bounds:=Rect2(Vector2.ZERO,canvas.size)
	canvas.draw_rect(bounds,Color("153b50"))
	paint_streets(canvas,center,ref,scale_px,0.,canvas.size,ROAD if not full else Color("73929fce"),full)
	var named:=[]
	if view.destination:
		var path:=route(at,view.destination)
		for i in path.size():path[i]=base+path[i]*scale_px
		canvas.draw_polyline(path,INK,8.,true)
		canvas.draw_polyline(path,LIME,4.,true)
		var last:=path[-1]
		if not full:last=last.clamp(Vector2.ONE*9.,canvas.size-Vector2.ONE*9.)
		canvas.draw_circle(last,9.,INK,true,-1.,true)
		canvas.draw_circle(last,7.,LIME,true,-1.,true)
		canvas.draw_circle(last,3.,INK,true,-1.,true)
	for place in view.places:
		if place==view.destination:continue
		var pt:Vector2=base+view.point(place)*scale_px
		if not bounds.grow(10.).has_point(pt):continue
		if not place.get("accessible",false):
			if not full or scale_px>1.:canvas.draw_circle(pt,3.,Color("8b9ca1"),true,-1.,true)
			continue
		if place.kind in ["fuel","clinic"]:
			UI.service_pin(canvas,pt,place.kind,11. if full else 9.)
		else:
			var group:=MINT if place.kind=="home" else LIME if place.kind=="dealer" else Color("61daff") if place.kind=="fishing" else GOLD
			canvas.draw_circle(pt,8. if full else 7.,INK,true,-1.,true)
			canvas.draw_circle(pt,6. if full else 5.,group,true,-1.,true)
		if full:
			if active_pin==place:canvas.draw_circle(pt,12.,INK,false,2.,true)
			if place.get("mine") or place.kind in ["dealer","fishing","clinic","fuel"]:named.push_front(place)
			else:named.append(place)
	if view.angling:view.angling.mark_map(canvas,base,scale_px)
	if view.car and not view.driving:
		var spot:Vector2=base+view.point(view.parking)*scale_px
		canvas.draw_rect(Rect2(spot-Vector2(6,6),Vector2(12,12)),INK)
		canvas.draw_rect(Rect2(spot-Vector2(4,4),Vector2(8,8)),Color("fc9b77"))
	var player:=base+at*scale_px
	if full:
		if view.destination:named.push_front(view.destination)
		# Hover never changes label priority or footprints. Its address lives
		# below the chart, so a stationary pointer cannot unselect itself.
		draw_names(canvas,named,base,player)
		draw_scale(canvas)
	var direction:Vector2=view.forward(view.yaw)
	var normal:=direction.orthogonal()
	canvas.draw_circle(player,13.,INK,true,-1.,true)
	canvas.draw_colored_polygon([player+direction*11.,player-direction*7.+normal*7.,player-direction*3.,player-direction*7.-normal*7.],PAPER)
	canvas.draw_circle(Vector2(canvas.size.x-20.,19.),14.,INK,true,-1.,true)
	canvas.draw_string(font,Vector2(canvas.size.x-30.,25.),"N",CENTER,20,15,PAPER)

func draw_names(canvas:Control,named:Array,base:Vector2,player:Vector2,paint:=true) -> void:
	labeled.clear()
	var free:=Rect2(Vector2.ONE*3.,canvas.size-Vector2.ONE*6.)
	var taken:=[Rect2(player-Vector2(12,12),Vector2(24,24)),Rect2(canvas.size.x-37,0,37,37),Rect2(0,canvas.size.y-50,155,50)]
	for place in named:
		var mark:Vector2=base+view.point(place)*factor
		if free.has_point(mark):taken.append(Rect2(mark-Vector2.ONE*8.,Vector2.ONE*16.))
	for place in named:
		var anchor:Vector2=base+view.point(place)*factor
		if not free.has_point(anchor):continue
		var selected:bool=place==active_pin or place==view.destination
		var label:String=place.name
		var address:String=place.get("address","") if place==view.destination or factor>=1.15 else ""
		var w:=minf(248.,maxf(font_label.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x,font_label.get_string_size(address,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+20.)
		var h:=46. if address else 27.
		var box:=Rect2(Vector2.ZERO,Vector2(w,h))
		for shift in [Vector2(12,-h*.5),Vector2(-12-w,-h*.5),Vector2(-w*.5,-h-13),Vector2(-w*.5,13)]:
			box.position=(anchor+shift).round()
			if not free.encloses(box) or taken.any(func(r):return box.intersects(r)):continue
			taken.append(box.grow(3.))
			labeled[box]=place
			if not paint:break
			canvas.draw_style_box(highlight_panel if selected else label_panel,box)
			canvas.draw_string(font_label,box.position+Vector2(10,19),label,HORIZONTAL_ALIGNMENT_LEFT,w-16.,15,INK if selected else PAPER)
			if address:canvas.draw_string(font_label,box.position+Vector2(10,36),address,HORIZONTAL_ALIGNMENT_LEFT,w-16.,13,BLUE if selected else MINT)
			break
		if labeled.size()>=20:break
	# Venue and player labels win first. Bring in surveyed road names with
	# zoom without making them block a click on the street behind them.
	if not paint or not view.roads or factor<.4:return
	var used:={}
	for tag:Array in view.roads.captions:
		var rank:=int(tag[3])
		if (rank<3 and factor<.87) or (rank<2 and factor<1.4):continue
		var at:=Vector2(tag[0],tag[1])
		if not free.has_point(base+at*factor):continue
		var text:String=tag[4]
		if text.is_valid_int():text="Route "+text
		if used.has(text):continue
		var font_size:=14 if factor>=1. else 13
		var width:=font_label.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		if width>210.:continue
		var angle:=wrapf(float(tag[2]),-PI*.5,PI*.5)
		var extent:=Vector2(absf(cos(angle)),absf(sin(angle)))*(width+7.)+Vector2(absf(sin(angle)),absf(cos(angle)))*18.
		var point:=base+at*factor
		var rect:=Rect2(point-extent*.5,extent)
		if not free.encloses(rect) or taken.any(func(r):return rect.intersects(r)):continue
		taken.append(rect.grow(15.))
		canvas.draw_set_transform(point,angle)
		var where:=Vector2(-width*.5,4.)
		canvas.draw_string_outline(font_label,where,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,5,INK)
		canvas.draw_string(font_label,where,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("e8ede9"))
		used[text]=true
		if used.size()>=14:break
	canvas.draw_set_transform(Vector2.ZERO,0.)

func draw_scale(canvas:Control) -> void:
	var units:=1.
	for candidate in [10.,20.,50.,100.,200.,300.]:
		if candidate*factor<=114.:units=candidate
	var start:=Vector2(19.,canvas.size.y-20.)
	var end:=start+Vector2.RIGHT*units*factor
	canvas.draw_rect(Rect2(10.,canvas.size.y-54.,maxf(73.,units*factor+18.),45.),INK)
	canvas.draw_string(font_label,start-Vector2(0,11),meters(units),HORIZONTAL_ALIGNMENT_LEFT,-1,14,PAPER)
	canvas.draw_polyline([start-Vector2(0,6),start,end,end-Vector2(0,6)],PAPER,2.)
