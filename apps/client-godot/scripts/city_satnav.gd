extends Control
## A heading-up view of the live phone route in the driver's seat.
## The destination and the next instruction stay with the driver on exit.
const Layers=preload("res://scripts/city_map_layers.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("102e40")
const MINT:=Color("8de3c8")
const GOLD:=Color("ffc779")
const ZOOM:=[.16,.25,.4,.65,1.,1.5,2.25,3.4]
var layers:=Layers.new()
var city
var zoom:=4
var heading:=0.
var here:=Vector2.INF
var stop:=Vector2.INF
var nav_screen
var next_ms:=0

func setup(host,panel) -> void:
	city=host
	nav_screen=panel
	mouse_filter=MOUSE_FILTER_IGNORE
	clip_contents=true
	size=Vector2(panel.SIZE)
	hide()

func step(direction:int) -> void:
	zoom=clampi(zoom+direction,0,ZOOM.size()-1)
	queue_redraw()
	nav_screen.screen.render_target_update_mode=SubViewport.UPDATE_ONCE

func project(point:Vector2) -> Vector2:
	return size*.5+(point-here).rotated(heading)*ZOOM[zoom]

func refresh() -> void:
	var now:=Time.get_ticks_msec()
	if now<next_ms:return
	next_ms=now+125
	var goal:=Vector2(city.destination.x,city.destination.z) if city.destination else Vector2.INF
	if visible and here.distance_squared_to(city.player)<.01 and absf(heading-(city.car.yaw if city.driving() else city.aim))<.004 and stop==goal:return
	here=city.player
	stop=goal
	heading=city.car.yaw if city.driving() else city.aim
	city.directions.prepare_map(city.district.project)
	show()
	queue_redraw()
	nav_screen.screen.render_target_update_mode=SubViewport.UPDATE_ONCE

func _draw() -> void:
	var nav=city.directions
	var factor:float=ZOOM[zoom]
	var middle:=size*.5
	layers.draw_base(self,nav,here,factor,heading)
	var bounds:=Rect2(Vector2.ZERO,size)
	for site:Dictionary in city.district.project.get("services",[]):
		var pin:=project(Vector2(site.x,site.z))
		if bounds.has_point(pin):UI.service_pin(self,pin,site.kind,9.)
	for walk:Dictionary in city.district.project.walks:
		if not walk.get("restaurantId") or not walk.access.path:continue
		var door:Array=walk.access.path[-1]
		var pin:=project(Vector2(door[0],door[1]))
		if not bounds.has_point(pin):continue
		draw_circle(pin,5.,INK)
		draw_circle(pin,3.5,GOLD)
	if stop.is_finite() and nav.line.size()>1 and nav.target==stop:
		var route:=PackedVector2Array([middle])
		for i in range(nav.offset,nav.line.size()):
			route.append(project(nav.line[i]))
		draw_polyline(route,INK,7.,true)
		draw_polyline(route,Color("55dcff"),4.,true)
		draw_circle(route[-1],8.,INK)
		draw_circle(route[-1],6.,GOLD)
	draw_circle(middle,14.,INK,true,-1.,true)
	draw_colored_polygon([middle+Vector2(0,-12),middle+Vector2(9,8),middle+Vector2(0,5),middle+Vector2(-9,8)],Color.WHITE)
	for button:Vector2 in [nav_screen.PLUS,nav_screen.MINUS]:
		draw_circle(button,23.,INK,true,-1.,true)
		draw_line(button-Vector2.RIGHT*10.,button+Vector2.RIGHT*10.,Color.WHITE,3.,true)
		if button==nav_screen.PLUS:draw_line(button-Vector2.DOWN*10.,button+Vector2.DOWN*10.,Color.WHITE,3.,true)
	var font:=get_theme_default_font()
	var compass:=Vector2(size.x-22.,22.)
	draw_circle(compass,15.,INK,true,-1.,true)
	draw_string(font,compass+Vector2(-9.,5.),"N",HORIZONTAL_ALIGNMENT_CENTER,18,14,Color.WHITE)
	draw_circle(compass+Vector2.UP.rotated(heading)*13.,3.,GOLD)
	draw_rect(Rect2(0.,size.y-30.,size.x,30.),INK)
	var street:Dictionary=nav.ground.nearest_road(here)
	var label:String=nav.streets.name_at(street.edge) if street.distance<15. else ""
	if not label:label="Maps"
	var span:float=size.x-100.
	if font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>span:
		while label and font.get_string_size(label+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>span:label=label.left(-1)
		label+="…"
	draw_string(font,Vector2(10.,size.y-10.),label,HORIZONTAL_ALIGNMENT_LEFT,span,14,Color.WHITE)
	draw_string(font,Vector2(size.x-88.,size.y-10.),nav.distance(size.x/factor),HORIZONTAL_ALIGNMENT_RIGHT,78,14,MINT)
	draw_rect(Rect2(8.,8.,105.,22.),INK)
	draw_string(font,Vector2(14.,24.),"Scroll to zoom",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
	draw_rect(Rect2(size.x-195.,size.y-47.,195.,17.),Color("102e40da"))
	draw_string(font,Vector2(size.x-191.,size.y-34.),"© OpenStreetMap contributors",HORIZONTAL_ALIGNMENT_CENTER,187,11,Color.WHITE)
	draw_rect(Rect2(Vector2.ONE,size-Vector2.ONE*2.),INK,false,2.)
