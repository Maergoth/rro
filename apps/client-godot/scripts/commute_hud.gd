extends Control
## North-up street guide and destination picker. Only real addresses with
## access are selectable. Passing a restaurant does not start its simulation.
const UI=preload("res://scripts/atlas_ui.gd")
const Route=preload("res://scripts/commute_route.gd")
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
var skip:Label
var map_open:=false
var sheet:Control
var card:Control
var radar:Control
var toast:=""
var timer:=0.
var interval:=0.
var font:=UI.font(800)
var origin:=Vector2(465.,332.)
var map_center:=Vector2.ZERO
var factor:=1.
var map_command:Label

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
	skip=UI.text(commands,Rect2(133,1,181,51),"",18,PAPER,710,CENTER)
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
	var target:Dictionary=view.destination
	header.text=str(target.name) if target else region
	caption.text=meters(p.distance_to(view.door(target)))+"    ·    "+region if target else "Free ride" if view.bicycle else "Free drive" if view.car else "On foot"
	skip.text="Space   Skip trip" if target else "Mouse   Look"
	map_command.text="M   Map"
	var in_car:bool=view.driving and not view.bicycle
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
	elif view.reading_distance:action.text="E    Read paper   ·   Jobs and shopping"
	elif view.nearby.get("seeking",false):action.text="E    Ask about jobs at "+str(view.nearby.name)
	elif view.nearby.get("mine",false) and view.nearby.kind=="home":action.text="E    Enter home    ·    Look down for the paper"
	elif view.nearby:action.text="E    Enter "+str(view.nearby.name)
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
	hint.text="WASD   Ride     ·     Shift   Sprint     ·     E   Dismount" if view.driving else "WASD   Walk      ·      Shift   Run      ·      E   Interact"
	if view.automatic:hint.text="Mouse   Look around       ·       Esc   Take control"
	elif view.destination:hint.text+="      ·      F   Auto"
	elif view.driving and absf(view.speed)<.25:hint.text+="      ·      Esc   Destinations"
	if in_car and not view.automatic:
		hint.text="WASD   Drive     ·     Shift   Accelerate     ·     E   Door"
		if view.destination:hint.text+="     ·     F   Auto"
		elif absf(view.speed)<.25:hint.text+="     ·     Esc   Destinations"
	if view.dealer:view.dealer.update_hud(self)
	if view.ride and view.ride.peer:
		skip.text="Mouse   Look"
		if view.ride.rider:
			caption.text="Riding with "+view.ride.peer
			map_command.text="Passenger"
			hint.text="Click   Radio, air or passenger door"
			if view.cockpit.cabin_view.open[1]:hint.text="Walk toward the open door to exit"
			elif view.doors_open() and not cursor.visible and timer<=0:action.text="Driver’s door open"
	if not in_car:radar.queue_redraw()

func show_map() -> void:
	if map_open:return
	map_open=true
	view.release()
	card.hide()
	sheet=Control.new()
	UI.place(self,sheet,Rect2(0,0,1600,900))
	layout()
	UI.block(sheet,Rect2(0,0,1600,900),Color("061b2ccf"))
	panel(sheet,Rect2(64,42,1472,816),INK,36)
	UI.back_button(sheet,Rect2(94,71,137,50),close_map)
	UI.text(sheet,Rect2(261,63,748,61),region,35,PAPER,810,HORIZONTAL_ALIGNMENT_LEFT,true)
	var canvas:=Control.new()
	canvas.clip_contents=true
	UI.place(sheet,canvas,Rect2(98,145,930,664))
	var bounds:=Rect2(view.position_2d,Vector2.ZERO)
	for place in view.places:bounds=bounds.expand(view.point(place))
	map_center=bounds.get_center()
	var dims:Vector2=canvas.size/bounds.grow(116.).size
	factor=minf(dims.x,dims.y)*.96
	canvas.draw.connect(sketch.bind(canvas,true))
	canvas.gui_input.connect(map_click)
	canvas.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if view.free_roam else Control.CURSOR_ARROW
	UI.text(sheet,Rect2(101,810,910,33),"© OpenStreetMap contributors",15,Color("bad0db"),530)
	UI.text(sheet,Rect2(1047,71,436,54),"Choose a stop" if view.free_roam else "Route",28,MINT,780)
	var list:=ScrollContainer.new()
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(sheet,list,Rect2(1052,147,447,661))
	var options:=VBoxContainer.new()
	options.add_theme_constant_override("separation",11)
	list.add_child(options)
	var stops:Array=view.places.filter(func(place):return place.get("accessible",false)) if view.free_roam else [view.destination]
	var at:Vector2=view.position_2d
	stops.sort_custom(func(a,b):return at.distance_squared_to(view.point(a))<at.distance_squared_to(view.point(b)))
	if view.free_roam and view.destination:
		add_stop(options,{},"Clear route","Explore freely")
	for place in stops:
		var info:=("Home" if place.kind=="home" else "Dealership" if place.kind=="dealer" else "Restaurant")+"    ·    "+meters(at.distance_to(view.door(place)))
		add_stop(options,place,place.name,info)
	if not stops:UI.text(sheet,Rect2(1055,155,421,52),"No accessible stops nearby",19,PAPER,640)

func add_stop(list:VBoxContainer,place:Dictionary,title:String,detail:String) -> void:
	var btn:=UI.button(list,Rect2(0,0,418,82),"",select.bind(place))
	btn.custom_minimum_size=Vector2(418,82)
	var active:bool=view.destination==place
	UI.skin(btn,Color("13635e") if active else BLUE,MINT if active else ROAD,Color("246580"),16)
	UI.mark(btn,"home" if place.get("kind")=="home" else "car" if place.get("kind")=="dealer" else "server" if place else "left",18,25,31,LIME if active else PAPER)
	UI.text(btn,Rect2(67,7,334,37),title,21,PAPER,740)
	UI.text(btn,Rect2(67,42,334,30),detail,17,MINT,620)

func close_map() -> void:
	map_open=false
	if is_instance_valid(sheet):sheet.queue_free()
	sheet=null
	card.show()
	view.capture()
	interval=0.
	refresh(0.)

func select(place:Dictionary) -> void:
	if view.free_roam:
		var running:bool=view.automatic
		view.manual()
		view.destination=place
		if place and running:view.start_auto()
	close_map()

func map_click(event:InputEvent) -> void:
	if not view.free_roam or not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:return
	var best:=15.
	var hit:Dictionary={}
	for place in view.places:
		if not place.get("accessible",false):continue
		var distance:float=(origin+(view.point(place)-map_center)*factor).distance_to(event.position)
		if distance<best:
			hit=place
			best=distance
	if hit:select(hit)

# The roads are a regular lattice. Follow the nearest through street and
# pick the crossing closest to the chosen entrance, avoiding diagonal cuts.
func route(from:Vector2,to:Dictionary) -> PackedVector2Array:
	var points:=PackedVector2Array([from])
	var street:Vector2=view.point(to)+Vector2(0.,10.*to.facing)
	points.append_array(Route.streets(from,street))
	points.append(view.door(to))
	return points

func sketch(canvas:Control,full:bool) -> void:
	if not full and view.dealer and view.dealer.at_shop():
		view.dealer.sketch(canvas)
		return
	var center:=canvas.size*.5
	var at:Vector2=view.position_2d
	var ref:Vector2=map_center if full else at
	var scale_px:=factor if full else 2.
	var base:=center-ref*scale_px
	var hop:=40.*scale_px
	var width:=clampf(hop*.12,1.,11.) if full else 13.
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Color("153b50"))
	for i in range(ceili(canvas.size.x/hop)+1):
		var x:float=fposmod(base.x,hop)+hop*i
		canvas.draw_line(Vector2(x,0),Vector2(x,canvas.size.y),ROAD,width)
	for i in range(ceili(canvas.size.y/hop)+1):
		var y:float=fposmod(base.y,hop)+hop*i
		canvas.draw_line(Vector2(0,y),Vector2(canvas.size.x,y),ROAD,width)
	for place in view.places:
		if place==view.destination:continue
		var group:=MINT if place.kind=="home" else GOLD
		if place.kind=="dealer":
			var location:Vector2=base+view.point(place)*scale_px
			canvas.draw_circle(location,10.,INK)
			canvas.draw_string(font,location+Vector2(-9,5),"C",CENTER,18,15,LIME)
			continue
		if not place.get("accessible",false):group=Color("8b9ca1")
		canvas.draw_circle(base+view.point(place)*scale_px,5.,group,true,-1.,true)
	if view.destination:
		var path:=route(at,view.destination)
		for i in path.size():path[i]=base+path[i]*scale_px
		canvas.draw_polyline(path,LIME,4.,true)
		var last:=path[-1]
		if not full:last=last.clamp(Vector2.ONE*9.,canvas.size-Vector2.ONE*9.)
		canvas.draw_circle(last,8.,LIME,true,-1.,true)
		canvas.draw_circle(last,3.,INK,true,-1.,true)
	if view.car and not view.driving:
		var spot:Vector2=base+view.point(view.parking)*scale_px
		canvas.draw_rect(Rect2(spot-Vector2(5,5),Vector2(10,10)),Color("fc9b77"))
	var player:=base+at*scale_px
	var direction:Vector2=view.forward(view.yaw)
	var normal:=direction.orthogonal()
	canvas.draw_circle(player,12.,INK,true,-1.,true)
	canvas.draw_colored_polygon([player+direction*10.,player-direction*6.+normal*6.,player-direction*3.,player-direction*6.-normal*6.],PAPER)
	canvas.draw_string(font,Vector2(canvas.size.x-23.,20.),"N",HORIZONTAL_ALIGNMENT_LEFT,24,15,PAPER)
