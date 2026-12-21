extends Control
## North-up street guide and destination picker. Only real addresses with
## access are selectable. Passing a restaurant does not start its simulation.
const UI=preload("res://scripts/atlas_ui.gd")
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
var cursor:Control
var compass:Control
var hint:Label
var look_command:Label
var map_open:=false
var sheet:Control
var card:Control
var radar:Control
var toast:=""
var timer:=0.
var interval:=0.
var font:=UI.font(800)
var origin:=Vector2(444.,332.)
var map_center:=Vector2.ZERO
var factor:=1.
var map_command:Label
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
	var nameplate:=panel(card,Rect2(30,28,418,84),INK)
	bike_icon=Control.new()
	bike_icon.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(nameplate,bike_icon,Rect2(0,0,75,84))
	bike_icon.draw.connect(bicycle_icon.bind(bike_icon))
	car_icon=UI.mark(nameplate,"car" if view.car else "player",19,22,38,MINT)
	header=UI.text(nameplate,Rect2(75,7,324,40),"",24,PAPER,790,HORIZONTAL_ALIGNMENT_LEFT,true)
	caption=UI.text(nameplate,Rect2(76,43,327,30),"",17,MINT,690)
	var commands:=panel(card,Rect2(1240,30,330,54),INK,27)
	map_command=UI.text(commands,Rect2(13,1,118,51),"M   Map",18,MINT,750,CENTER)
	UI.block(commands,Rect2(131,14,1,25),ROAD)
	look_command=UI.text(commands,Rect2(133,1,181,51),"",18,PAPER,710,CENTER)
	var beacon:=panel(card,Rect2(30,635,236,235),INK,24)
	radar=Control.new()
	radar.mouse_filter=MOUSE_FILTER_IGNORE
	radar.clip_contents=true
	UI.place(beacon,radar,Rect2(10,10,216,215))
	radar.draw.connect(sketch.bind(radar,false))
	speed_panel=panel(card,Rect2(1416,801,154,68),INK,30)
	speed=UI.text(speed_panel,Rect2(0,0,154,66),"",23,PAPER,830,CENTER)
	action=UI.text(card,Rect2(543,742,514,54),"",21,LIME,785,CENTER)
	action.add_theme_stylebox_override("normal",UI.box(INK,Color.TRANSPARENT,27))
	compass=Control.new()
	UI.place(action,compass,Rect2(55,13,28,28))
	compass.mouse_filter=MOUSE_FILTER_IGNORE
	compass.draw.connect(vehicle_arrow)
	hint=UI.text(panel(card,Rect2(477,813,646,53),INK,26),Rect2(0,0,646,52),"",17,PAPER,700,CENTER)
	cursor=panel(card,Rect2(795,445,10,10),PAPER,5)
	cursor.add_theme_stylebox_override("panel",UI.box(PAPER,INK,5,2))
	resized.connect(layout)
	layout()
	refresh(0.)

func bicycle_icon(plate:Control) -> void:
	for x in [26,50]:
		plate.draw_circle(Vector2(x,48),8.,MINT,false,2.7,true)
	plate.draw_polyline([Vector2(26,48),Vector2(33,37),Vector2(44,37),Vector2(37,48),
		Vector2(26,48)],MINT,2.6,true)
	plate.draw_line(Vector2(37,48),Vector2(31,32),MINT,2.6,true)
	plate.draw_line(Vector2(27,32),Vector2(35,32),MINT,3.,true)
	plate.draw_polyline([Vector2(50,48),Vector2(42,30),Vector2(48,30)],MINT,2.6,true)

func layout() -> void:
	var k:=minf(size.x/1600.,size.y/900.)
	for element in [card,sheet]:
		if is_instance_valid(element):
			element.scale=Vector2.ONE*k
			element.position=(size-Vector2(1600,900)*k)*.5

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
		chart.queue_redraw()
	var target:Dictionary=view.destination
	header.text=str(target.name) if target else region
	caption.text=meters(p.distance_to(view.door(target)))+"    ·    "+region if target else "Free ride" if view.bicycle else "Free drive" if view.car else "On foot"
	look_command.text="R   Find a ride" if not view.driving and view.in_crew else "Mouse   Look"
	map_command.text="M   Map"
	var in_car:bool=view.driving and not view.bicycle
	if in_car and target and not view.cockpit.cabin_view.has_gps():
		caption.text=directions(p,target)
	bike_icon.visible=view.bicycle
	car_icon.visible=not view.bicycle
	speed_panel.visible=view.driving and view.bicycle
	radar.get_parent().visible=not in_car
	cursor.visible=in_car and not view.cockpit.cabin_view.focus.is_empty()
	compass.hide()
	speed.text="%d  %s"%[roundi(absf(view.speed)*(2.23694 if speed_unit=="mph" else 3.6)),speed_unit]
	if timer>0:action.text=toast
	elif cursor.visible:action.text="Click   ·   "+view.cockpit.cabin_view.hint
	elif view.doors_open():action.text="Walk left to step out" if view.cockpit.cabin_view.open[0] else "Close the passenger door"
	elif view.automatic:action.text="Automatic    ·    F    Take control"
	elif view.driving and view.garage:action.text="G    Park in garage"
	elif view.driving:action.text=""
	elif view.angling and view.angling.prompt():action.text="E    "+view.angling.prompt()
	elif view.reading_distance:action.text="E    Read paper   ·   Jobs and shopping"
	elif view.nearby.get("seeking",false):action.text="E    Ask about jobs at "+str(view.nearby.name)
	elif view.nearby.get("mine",false) and view.nearby.kind=="home":
		action.text="Walk in   ·   E    Enter home" if view.nearby_door.x>=0 else "E    Enter home"
		if view.doorstep and p.distance_squared_to(Vector2(view.doorstep.position.x,view.doorstep.position.z))<4.8:
			action.text+="    ·    Look down for the paper"
	elif view.nearby:action.text=("Walk in   ·   " if view.nearby_door.x>=0 else "")+"E    Enter "+str(view.nearby.name)
	elif view.can_board():action.text="E    Ride bicycle" if view.bicycle else "E    Drive"
	elif not view.driving and view.car:
		compass.show()
		compass.queue_redraw()
		action.text=("Bicycle" if view.bicycle else "Car")+"   ·   "+meters(p.distance_to(view.boarding_point()))
	else:action.text=""
	action.visible=not action.text.is_empty()
	# Leave the rider's hands, handlebars and instruments clear.
	hint.get_parent().position.y=30 if view.driving else 813
	action.position=Vector2(30,124) if in_car else Vector2(543,96 if view.driving else 742)
	hint.text="WASD   Ride     ·     Shift   Sprint     ·     E   Dismount" if view.driving else "WASD   Walk     ·     Shift   Run     ·     E   Interact     ·     T   Tackle"
	if view.automatic:hint.text="Mouse   Look around       ·       F   Take control"
	elif view.destination:hint.text+="      ·      F   Auto"
	if view.driving and not view.automatic and absf(view.speed)<.25:hint.text+="      ·      V   Destinations"
	if in_car and not view.automatic:
		hint.text="WASD   Drive     ·     Shift   Accelerate     ·     E   Door"
		if view.destination:hint.text+="     ·     F   Auto"
		if absf(view.speed)<.25:hint.text+="     ·     V   Destinations"
	if view.dealer:view.dealer.update_hud(self)
	if view.ride and view.ride.peer:
		look_command.text="Mouse   Look"
		if view.ride.rider:
			caption.text="Riding with "+view.ride.peer
			map_command.text="M   Map"
			hint.text="Click   Radio, air or passenger door"+("   ·   P   Phone" if view.has_phone else "")
			if view.cockpit.cabin_view.open[1]:hint.text="Walk toward the open door to exit"
			elif view.doors_open() and not cursor.visible and timer<=0:action.text="Driver’s door open"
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

func route_allowed() -> bool:
	return not view.arrival and not (view.ride and view.ride.rider) and not (view.dealer and (view.dealer.testing or view.dealer.seated))

func show_map() -> void:
	if map_open:return
	if not route_allowed() and not passenger():
		tell("Finish the test drive first" if view.dealer and view.dealer.seated else "The driver sets the route")
		return
	map_open=true
	view.release()
	# Show keys and invitations granted since this drive began.
	view.request_places()
	card.hide()
	sheet=Control.new()
	UI.place(self,sheet,Rect2(0,0,1600,900))
	layout()
	UI.block(sheet,Rect2(0,0,1600,900),Color("061b2ccf"))
	panel(sheet,Rect2(64,42,1472,816),INK,36)
	UI.back_button(sheet,Rect2(94,71,137,50),close_map)
	UI.text(sheet,Rect2(264,64,355,61),CITIES.get(view.region,region),33,PAPER,810,HORIZONTAL_ALIGNMENT_LEFT,true)
	control(577,133,"Locate me",locate)
	control(720,61,"−",magnify.bind(.7,origin))
	zoom_value=control(788,147,"Full map",reset_map)
	control(943,61,"+",magnify.bind(1./.7,origin))
	panel(sheet,Rect2(108,136,906,682),BLUE,15)
	chart=Control.new()
	chart.name="District"
	chart.clip_contents=true
	chart.mouse_default_cursor_shape=Control.CURSOR_DRAG
	UI.place(sheet,chart,Rect2(117,145,888,664))
	var dims:Vector2=chart.size/view.extent
	base_factor=minf(dims.x,dims.y)
	chart.draw.connect(sketch.bind(chart,true))
	chart.gui_input.connect(map_click)
	chart.mouse_exited.connect(func():
		if not panning:focus_pin({}))
	reset_map()
	UI.text(sheet,Rect2(117,820,888,30),"District roads   ·   © OpenMapTiles   ·   © OpenStreetMap contributors",15,Color("bad0db"),530)
	UI.text(sheet,Rect2(1047,65,460,52),"Explore stops" if passenger() else "Choose a stop",28,MINT,780)
	UI.text(sheet,Rect2(1049,111,450,32),"Select a place to view it. Your driver sets the route." if passenger() else "Right-click a street to drop a pin.",18,PAPER,650)
	UI.text(sheet,Rect2(1049,146,450,30),"Drag to pan   ·   Scroll to zoom",16,Color("bad0db"),590)
	var list:=ScrollContainer.new()
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus=true
	UI.place(sheet,list,Rect2(1049,196,454,611))
	stop_list=VBoxContainer.new()
	stop_list.add_theme_constant_override("separation",9)
	list.add_child(stop_list)
	stop_signature=""
	refresh_stops()

func refresh_stops() -> void:
	if not map_open:return
	chart.queue_redraw()
	var signature:String=",".join(view.places.filter(func(p):return p.get("accessible",false)).map(func(p):return p.id))+"|"+view.destination.get("id","")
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
		if not passenger():add_stop(stop_list,{},"Clear route","Explore freely")
		stops.push_front(view.destination)
	for place in stops:
		var kind:String={"pin":"Street","home":"Home","dealer":"Dealership","fishing":"Fishing"}.get(place.kind,"Restaurant")
		add_stop(stop_list,place,place.name,place.get("address",kind)+"   ·   "+meters(at.distance_to(view.door(place))))
	if not stops:UI.text(stop_list,Rect2(0,0,421,52),"No accessible stops nearby",19,PAPER,640)

func control(x:int,width:int,label:String,callback:Callable) -> Button:
	var b:=UI.button(sheet,Rect2(x,72,width,48),label,callback,23 if width<70 else 17)
	UI.skin(b,BLUE,ROAD,Color("245975"),16)
	for mode in ["font_color","font_hover_color","font_pressed_color"]:b.add_theme_color_override(mode,PAPER)
	return b

func add_stop(list:VBoxContainer,place:Dictionary,title:String,detail:String) -> void:
	var btn:=UI.button(list,Rect2(0,0,420,78),"",select.bind(place))
	btn.custom_minimum_size=Vector2(420,78)
	var active:bool=view.destination==place
	UI.skin(btn,Color("13635e") if active else BLUE,MINT if active else ROAD,Color("246580"),16)
	var symbol:String={"home":"home","dealer":"car","pin":"earth","fishing":"earth"}.get(place.get("kind",""),"server" if place else "left")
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
	panning=false
	dragged=false
	active_pin={}
	labeled.clear()
	stop_list=null
	chart=null
	if is_instance_valid(sheet):sheet.queue_free()
	sheet=null
	card.show()
	view.capture()
	interval=0.
	refresh(0.)

func select(place:Dictionary) -> void:
	if not map_open:return
	if passenger():
		if place:
			factor=maxf(factor,1.9)
			recenter(view.point(place))
			focus_pin(place)
		return
	if not route_allowed():return
	if place and not (place.get("accessible",false) or place.kind=="pin" or place==view.destination):return
	if view.destination!=place:
		view.free_roam=true
		view.set_destination(place)
	close_map()

func focus_pin(place:Dictionary) -> void:
	if not map_open or active_pin==place:return
	active_pin=place
	chart.queue_redraw()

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
	if not map_open or not route_allowed() and not passenger():return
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
		select({"kind":"pin","id":"pin","name":"Dropped pin","slot":slot,"x":slot.x,"z":slot.z,"facing":facing})

func route(from:Vector2,to:Dictionary) -> PackedVector2Array:
	# Reuse the same street path for the dash, miniradar and atlas. Keep
	# the current marker exact while a driver is sitting at a light.
	if cached_start!=from or cached_stop!=to:
		cached_stop=to
		cached_start=from
		var target:=Route.target(to)
		var path:PackedVector2Array=view.roads.path(from,target) if view.roads and view.roads.cells.x>0 else Route.streets(from,target)
		cached_route=PackedVector2Array([from])
		for point in path:
			if point.distance_squared_to(cached_route[-1])>.001:cached_route.append(point)
		cached_route.append(view.door(to))
	return cached_route.duplicate()

# Shared north-up and heading-up map projection. Restrict detail to the
# visible neighbourhood. The road mask is shared with rendering and A*.
func paint_streets(canvas:CanvasItem,center:Vector2,ref:Vector2,scale_px:float,heading:float,viewport:Vector2,color:Color,full:=false) -> void:
	var block:float=view.BLOCK
	var reach:Vector2=viewport*.5/scale_px
	if heading!=0.:reach=Vector2.ONE*reach.length()
	var lo:=Vector2i(((ref-reach)/block).floor().max(Vector2.ZERO))
	var hi:=Vector2i(((ref+reach)/block).ceil().min(view.extent/block))
	var offset:=center-ref.rotated(heading)*scale_px
	var arteries:=PackedVector2Array()
	canvas.draw_set_transform(offset,heading,Vector2.ONE*scale_px)
	if view.roads:
		for x in range(lo.x,hi.x):
			for y in range(lo.y,hi.y):
				var base:=Vector2(x,y)*block
				var kind:String=view.roads.at(Vector2i(x,y))
				match kind:
					"X","Y":
						var start:Vector2=base if kind=="X" else base+Vector2.RIGHT*block
						var end:Vector2=base+Vector2.ONE*block if kind=="X" else base+Vector2.DOWN*block
						canvas.draw_line(start,end,color,6.8,true)
					"W","P":
						var patch:=Rect2(base,Vector2.ONE*block).grow(-4.)
						canvas.draw_rect(patch,Color("1a709a") if kind=="W" else Color("347865"))
						if scale_px>=1.6:
							var mid:=patch.get_center()
							if kind=="W":
								for j in [-1,1]:
									var p:=mid+Vector2(-10.,j*3.)
									canvas.draw_polyline([p,p+Vector2(5.,-2.),p+Vector2(10.,1.),p+Vector2(15.,-2.),p+Vector2(20.,0.)],Color("61abc6"),1.,true)
							else:
								canvas.draw_circle(mid,8.,Color("205d52"))
								canvas.draw_circle(mid-Vector2(1.,2.),6.,Color("56a37c"))
					"A":
						arteries.append(base)
	# Only main roads and bridges carry weight at district scale. No
	# independent real-world image or second, conflicting set of streets.
	var minor:=Color(color,clampf((scale_px-.36)*.92,.06,.76)) if full else color
	var width:=6.8 if not full else minf(6.8,clampf(scale_px*3.7,1.1,10.)/scale_px)
	for x in range(lo.x,hi.x+1):
		canvas.draw_line(Vector2(x,lo.y)*block,Vector2(x,hi.y)*block,minor,width)
	for y in range(lo.y,hi.y+1):
		canvas.draw_line(Vector2(lo.x,y)*block,Vector2(hi.x,y)*block,minor,width)
	for base in arteries:
		if full and scale_px<1.:
			canvas.draw_rect(Rect2(base,Vector2.ONE*block),color,false,4.)
			continue
		# A short centre stripe on each approach, clear of intersections.
		var tint:=Color("b7c49f")
		for i in [0.,block]:
			canvas.draw_line(base+Vector2(6.,i),base+Vector2(block-6.,i),tint,maxf(.65,1./scale_px))
			canvas.draw_line(base+Vector2(i,6.),base+Vector2(i,block-6.),tint,maxf(.65,1./scale_px))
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
		var group:=MINT if place.kind=="home" else LIME if place.kind=="dealer" else Color("61daff") if place.kind=="fishing" else GOLD
		canvas.draw_circle(pt,8. if full else 7.,INK,true,-1.,true)
		canvas.draw_circle(pt,6. if full else 5.,group,true,-1.,true)
		if full:
			if active_pin==place:canvas.draw_circle(pt,12.,INK,false,2.,true)
			if place.get("mine") or place.kind in ["dealer","fishing"]:named.push_front(place)
			else:named.append(place)
	if view.angling:view.angling.mark_map(canvas,base,scale_px)
	if view.car and not view.driving:
		var spot:Vector2=base+view.point(view.parking)*scale_px
		canvas.draw_rect(Rect2(spot-Vector2(6,6),Vector2(12,12)),INK)
		canvas.draw_rect(Rect2(spot-Vector2(4,4),Vector2(8,8)),Color("fc9b77"))
	var player:=base+at*scale_px
	if full:
		if view.destination:named.push_front(view.destination)
		draw_names(canvas,named,base,player)
		draw_scale(canvas)
	var direction:Vector2=view.forward(view.yaw)
	var normal:=direction.orthogonal()
	canvas.draw_circle(player,13.,INK,true,-1.,true)
	canvas.draw_colored_polygon([player+direction*11.,player-direction*7.+normal*7.,player-direction*3.,player-direction*7.-normal*7.],PAPER)
	canvas.draw_circle(Vector2(canvas.size.x-20.,19.),14.,INK,true,-1.,true)
	canvas.draw_string(font,Vector2(canvas.size.x-30.,25.),"N",CENTER,20,15,PAPER)

func draw_names(canvas:Control,named:Array,base:Vector2,player:Vector2) -> void:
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
		var w:=minf(204.,font_label.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+20.)
		var box:=Rect2(Vector2.ZERO,Vector2(w,27))
		for shift in [Vector2(12,-13),Vector2(-12-w,-13),Vector2(-w*.5,-40),Vector2(-w*.5,13)]:
			box.position=(anchor+shift).round()
			if not free.encloses(box) or taken.any(func(r):return box.intersects(r)):continue
			taken.append(box.grow(3.))
			labeled[box]=place
			canvas.draw_style_box(highlight_panel if selected else label_panel,box)
			canvas.draw_string(font_label,box.position+Vector2(10,19),label,HORIZONTAL_ALIGNMENT_LEFT,w-16.,15,INK if selected else PAPER)
			break
		if labeled.size()>=20:break

func draw_scale(canvas:Control) -> void:
	var units:=1.
	for candidate in [10.,20.,50.,100.,200.,300.]:
		if candidate*factor<=114.:units=candidate
	var start:=Vector2(19.,canvas.size.y-20.)
	var end:=start+Vector2.RIGHT*units*factor
	canvas.draw_rect(Rect2(10.,canvas.size.y-54.,maxf(73.,units*factor+18.),45.),INK)
	canvas.draw_string(font_label,start-Vector2(0,11),meters(units),HORIZONTAL_ALIGNMENT_LEFT,-1,14,PAPER)
	canvas.draw_polyline([start-Vector2(0,6),start,end,end-Vector2(0,6)],PAPER,2.)
