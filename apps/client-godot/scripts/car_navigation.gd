extends Node3D
## Heading-up navigation on the center console. Only the map texture updates,
## at most eight times per second and only when the driver moves or reroutes.
const UI=preload("res://scripts/atlas_ui.gd")
const Mirrors=preload("res://scripts/car_mirrors.gd")
const SIZE:=Vector2i(448,252)
const PANEL:=Vector2(.258,.146)
const HERE:=Vector2(224,122)
const ZOOM_STEPS:=[.3,.5,.8,1.25,2.,3.,4.5,6.]
const PLUS:=Vector2(408,99)
const MINUS:=Vector2(408,157)
var zoom_index:=5
var zoom:=3.
const INK:=Color("081e30")
const PAPER:=Color("fff8e6")
const MINT:=Color("6bf8c0")
const GOLD:=Color("ffbf59")
var screen:SubViewport
var canvas:Node2D
var display:=MeshInstance3D.new()
var rear_feed:StandardMaterial3D
var reverse_label:Label3D
var font:=UI.font(760)
var road:=Color("4e7284")
var arrow:=Color.WHITE
var next_ms:=0
var location:=Vector2.INF
var heading:=0.
var stop:Dictionary={}
var endpoint:=Vector2.INF
var guidance:=PackedVector2Array()
var automatic:=false
var editing:=false
var street
var regional

func mount_region(city) -> void:
	regional=preload("res://scripts/city_satnav.gd").new()
	screen.add_child(regional)
	regional.setup(city,self)
	canvas.hide()

# Older radios have a fixed display. No render target or map update.
func radio_only() -> void:
	add_child(display)

func setup(day:float,accent:Color) -> void:
	road=road.lerp(Color("608497"),day)
	arrow=PAPER.lerp(accent,.18)
	screen=SubViewport.new()
	canvas=Node2D.new()
	screen.size=SIZE
	screen.disable_3d=true
	screen.gui_disable_input=true
	screen.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(screen)
	screen.add_child(canvas)
	canvas.draw.connect(draw_map)
	var lit:=StandardMaterial3D.new()
	lit.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_texture=screen.get_texture()
	lit.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var panel:=QuadMesh.new()
	panel.size=PANEL
	panel.material=lit
	display.mesh=panel
	display.layers=Mirrors.MAIN_ONLY
	display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(display)

# Mirror the center of the existing rear view, cropping the wide capture
# to fit the console. No extra camera, display render pass or CPU readback.
func show_rear(capture:SubViewport) -> void:
	if not rear_feed:
		rear_feed=StandardMaterial3D.new()
		rear_feed.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		rear_feed.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
		rear_feed.texture_repeat=false
		rear_feed.albedo_texture=capture.get_texture()
		var span:=PANEL.aspect()/Vector2(capture.size).aspect()
		rear_feed.uv1_scale=Vector3(-span,1.,1.)
		rear_feed.uv1_offset=Vector3(.5+.5*span,0.,0.)
		reverse_label=Label3D.new()
		reverse_label.font=font
		reverse_label.font_size=52
		reverse_label.pixel_size=.00051
		reverse_label.outline_size=12
		reverse_label.outline_modulate=INK
		reverse_label.modulate=GOLD
		reverse_label.text="R"
		reverse_label.position=Vector3(-.108,.052,.001)
		reverse_label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		reverse_label.layers=Mirrors.MAIN_ONLY
		add_child(reverse_label)
	display.material_override=rear_feed
	reverse_label.show()

func update(view) -> void:
	if editing or not is_instance_valid(screen) or not view.driving or not is_visible_in_tree():return
	if view.speed<-.05 and view.cockpit.cabin_view.touch_display():
		var rear:SubViewport=view.cockpit.cabin_view.mirrors.capture
		if rear and rear.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
			if not display.material_override:show_rear(rear)
			return
	if display.material_override:
		display.material_override=null
		reverse_label.hide()
		next_ms=0
	if regional:
		regional.refresh()
		return
	var now:=Time.get_ticks_msec()
	if now<next_ms:return
	next_ms=now+125
	# Automatic driving can switch bays at a standstill. Manual guidance
	# shares the HUD's route cache, invalidated when a pump is occupied.
	var slot:Dictionary=view.route.slot if view.automatic and view.route else {}
	if location.distance_squared_to(view.position_2d)<.01 and is_equal_approx(heading,view.yaw) and stop==view.destination and automatic==view.automatic:
		if not stop or (slot and endpoint==view.point(slot)) or (not slot and view.hud.cached_stop==stop):return
	location=view.position_2d
	heading=view.yaw
	stop=view.destination
	automatic=view.automatic
	street=view
	guidance=PackedVector2Array()
	endpoint=Vector2.INF
	if stop:
		if slot:endpoint=view.point(slot)
		else:
			guidance=view.hud.route(location,stop)
			endpoint=guidance[-1] if guidance else view.door(stop)
	canvas.queue_redraw()
	screen.render_target_update_mode=SubViewport.UPDATE_ONCE

func control_at(local:Vector2) -> String:
	if editing or display.material_override:return ""
	var pixel:=(local*Vector2(1.,-1.)/PANEL+Vector2(.5,.5))*Vector2(SIZE)
	if not Rect2(Vector2.ZERO,Vector2(SIZE)).has_point(pixel):return ""
	if pixel.distance_to(PLUS)<=28.:return "map_in"
	if pixel.distance_to(MINUS)<=28.:return "map_out"
	return "map"

func magnify(direction:int) -> void:
	if editing or display.material_override or not is_instance_valid(screen):return
	if regional:
		regional.step(direction)
		return
	zoom_index=clampi(zoom_index+direction,0,ZOOM_STEPS.size()-1)
	zoom=ZOOM_STEPS[zoom_index]
	canvas.queue_redraw()
	screen.render_target_update_mode=SubViewport.UPDATE_ONCE

func project(p:Vector2) -> Vector2:
	return HERE+(p-location).rotated(heading)*zoom

func draw_route() -> void:
	var path:=PackedVector2Array()
	var route=street.route
	var ends_here:=true
	if automatic and route and route.length>.1:
		# A few blocks of the actual lane curve cover the whole display.
		var end:=minf(route.length,route.distance+315./zoom)
		ends_here=end>=route.length
		var d:float=route.distance
		while d<end:
			path.append(project(route.line.sample_baked(d)))
			d+=maxf(2.,3./zoom)
		path.append(project(route.line.sample_baked(end)))
	else:
		for p in guidance:path.append(project(p))
	var marker:=project(endpoint)
	if ends_here and (path.is_empty() or not path[-1].is_equal_approx(marker)):path.append(marker)
	if path.size()>1:
		var width:=clampf(zoom*4.,4.,12.)
		canvas.draw_polyline(path,INK,width+5.,true)
		canvas.draw_polyline(path,MINT,width,true)
	if ends_here and Rect2(Vector2.ZERO,Vector2(SIZE)).has_point(marker):
		canvas.draw_circle(marker,14.,INK)
		canvas.draw_circle(marker,10.,GOLD)

func distance_label() -> String:
	return street.hud.meters(location.distance_to(endpoint))

func draw_map() -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO,Vector2(SIZE)),Color("153848"))
	if not is_instance_valid(street):return
	street.hud.paint_streets(canvas,HERE,location,zoom,heading,Vector2(SIZE),road)
	for place in street.places:
		if not place.accessible or place==stop:continue
		var pt:=project(street.point(place))
		if Rect2(0,0,SIZE.x,194).has_point(pt):
			canvas.draw_circle(pt,clampf(zoom*3.,2.,8.),GOLD if place.kind=="restaurant" else Color("c0ef6c") if place.kind=="dealer" else MINT)
	if stop:draw_route()
	canvas.draw_circle(HERE,28.,INK)
	canvas.draw_colored_polygon([HERE+Vector2(0,-24),HERE+Vector2(18,16),HERE+Vector2(0,9),HERE+Vector2(-18,16)],arrow)
	var compass:=Vector2(409,39)
	var north:=Vector2.UP.rotated(heading)
	canvas.draw_circle(compass,28.,INK)
	canvas.draw_rect(Rect2(9,9,85,34),INK)
	canvas.draw_string(font,Vector2(15,34),"Maps",HORIZONTAL_ALIGNMENT_CENTER,73,22,PAPER)
	canvas.draw_string(font,compass+Vector2(-16,9),"N",HORIZONTAL_ALIGNMENT_CENTER,32,25,PAPER)
	canvas.draw_circle(compass+north*24.,5.,GOLD)
	for at:Vector2 in [PLUS,MINUS]:
		var enabled:=zoom_index<ZOOM_STEPS.size()-1 if at==PLUS else zoom_index>0
		var ink:=PAPER if enabled else road
		canvas.draw_circle(at,25.,INK,true,-1.,true)
		canvas.draw_line(at-Vector2(12,0),at+Vector2(12,0),ink,5.,true)
		if at==PLUS:canvas.draw_line(at-Vector2(0,12),at+Vector2(0,12),ink,5.,true)
	canvas.draw_rect(Rect2(0,194,SIZE.x,58),INK)
	var label:String=stop.name if stop else street.hud.region
	var suffix:String=distance_label() if stop else ["N","NW","W","SW","S","SE","E","NE"][posmod(roundi(heading*4./PI),8)]
	var room:=SIZE.x-48.-font.get_string_size(suffix,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x
	if font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,29).x>room:
		while label and font.get_string_size(label+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,29).x>room:label=label.left(-1)
		label+="…"
	canvas.draw_string(font,Vector2(16,234),label,HORIZONTAL_ALIGNMENT_LEFT,room,29,PAPER)
	canvas.draw_string(font,Vector2(12,234),suffix,HORIZONTAL_ALIGNMENT_RIGHT,SIZE.x-28,30,MINT)
