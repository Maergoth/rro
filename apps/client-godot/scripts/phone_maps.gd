extends Control
## Draw the active street's links. An indoor atlas only requests destination
## points, never the visiting player's 3D district or active peers.
const UI=preload("res://scripts/atlas_ui.gd")
const Roads=preload("res://scripts/district_roads.gd")
const NAVY:=Color("14384b")
var host
var places:Array=[]
var roads
var points:=PackedVector2Array()
var extent:=Vector2.ZERO
var center:=Vector2.ZERO
var zoom:=1.
var chart:=Control.new()
var filter:=LineEdit.new()
var scroll:=ScrollContainer.new()
var rows:=VBoxContainer.new()
var credit:Label
var chosen:Dictionary={}
var route:Button
var tow:Button
var source:=Vector2(-1,-1)
var start:=Vector2.ZERO
var old_center:=Vector2.ZERO
var dragging:=false
var pressed:=false
var plus:Button
var minus:Button
var reset:Button

func setup(directory) -> void:
	host=directory
	chart.clip_contents=true
	add_child(chart)
	chart.draw.connect(_draw_map)
	chart.gui_input.connect(_input_map)
	credit=UI.text(self,Rect2(),"OpenFreeMap   ·   © OpenMapTiles   ·   © OpenStreetMap contributors",15,NAVY,600)
	minus=host.action(self,Rect2(),"−",_step.bind(1./1.4),false,25)
	plus=host.action(self,Rect2(),"+",_step.bind(1.4),false,25)
	reset=host.action(self,Rect2(),"Full map",_step.bind(0.),false,16)
	for b in [minus,plus,reset]:b.disabled=true
	add_child(filter)
	filter.placeholder_text="Search stops and addresses"
	filter.add_theme_font_size_override("font_size",19)
	filter.clear_button_enabled=true
	filter.text_changed.connect(_results)
	tow=host.action(self,Rect2(),"Tow",func():host.launcher.open_app("tow"),false,19)
	tow.tooltip_text="Roadside assistance"
	scroll.add_child(rows)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	route=host.action(self,Rect2(),"Choose a stop",_go,true,20)
	route.clip_text=true
	route.disabled=true
	resized.connect(_layout)
	_layout()
	var trip=host.game.get("travel")
	if is_instance_valid(trip) and is_instance_valid(trip.street):
		source=trip.street.position_2d
		roads=trip.street.roads
		_start(trip.street.places,trip.street.extent)
		return
	host.notice.text="Finding district stops…"
	var region:String=host.launcher.region()
	host.game.api.post_json("/v1/commute",{"action":"atlas","regionId":region},func(ok:bool,data:Dictionary,_code:int):
		if not is_instance_valid(self) or not is_visible_in_tree():return
		if ok:
			var dims:=Vector2(data.width,data.depth)
			roads=Roads.new()
			roads.setup(region,dims,data.places)
			_start(data.places,dims)
		else:host.notice.text=data.get("error",{}).get("message","Map unavailable. Try again.")
		host.phone.refresh())

func _start(all:Array,dims:Vector2) -> void:
	extent=dims
	center=extent*.5
	var housing=host.game.bootstrap.get("housing")
	var start_id=host.game.get("current_restaurant_id")
	if not start_id and housing:start_id=housing.get("siteId")
	for p in all:
		if p.kind=="home" and not p.get("accessible",true):continue
		places.append(p)
		if source.x<0 and p.id==start_id:source=Vector2(p.x,p.z)
	places.sort_custom(func(a,b):return a.name.naturalnocasecmp_to(b.name)<0)
	for y in roads.cells.y:
		for x in roads.cells.x:
			var pos:Vector2=Vector2(x,y)*Roads.BLOCK
			var links:int=roads.sides_at(Vector2i(x,y))
			for side in [Roads.N,Roads.W,Roads.SE,Roads.SW]:
				if not links&side:continue
				points.append(pos+(Vector2.RIGHT*Roads.BLOCK if side==Roads.SW else Vector2.ZERO))
				points.append(pos+(Vector2.RIGHT if side==Roads.N else Vector2.ONE if side==Roads.SE else Vector2.DOWN)*Roads.BLOCK)
	host.notice.text="Select a stop, drag to pan or scroll to zoom. Right-click to drop a pin."
	_step(0.)
	_results("")
	chart.queue_redraw()

func _layout() -> void:
	var wide:=size.x>size.y
	chart.size=Vector2(size.x*.59,size.y-28) if wide else Vector2(size.x,size.y*.49)
	minus.position=Vector2(chart.size.x-198,10)
	minus.size=Vector2(42,42)
	plus.position=minus.position+Vector2(146,0)
	plus.size=minus.size
	reset.position=minus.position+Vector2(48,0)
	reset.size=Vector2(92,42)
	if extent:center=_clamp(center)
	credit.position=Vector2(0,chart.size.y)
	credit.size=Vector2(chart.size.x,28)
	filter.position=Vector2(chart.size.x+24,0) if wide else Vector2(0,chart.size.y+44.)
	var width:=size.x-filter.position.x
	filter.size=Vector2(width-94.,55.)
	tow.position=Vector2(size.x-84.,filter.position.y)
	tow.size=Vector2(84.,55.)
	scroll.position=filter.position+Vector2(0,72)
	scroll.size=Vector2(width,size.y-scroll.position.y-83)
	rows.custom_minimum_size.x=width-20
	route.position=Vector2(filter.position.x,size.y-70)
	route.size=Vector2(width,70)
	chart.queue_redraw()

func _results(query:String) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	scroll.scroll_vertical=0
	var term:=query.strip_edges().to_lower()
	for p in places:
		var label:String=p.name+" "+p.get("address","")
		if p.kind=="fuel":label+=" relay gas station fuel petrol ev electric charging battery snacks"
		elif p.kind=="clinic":label+=" doctor health medical care treatment"
		if not label.to_lower().contains(term):continue
		var b:Button=host.action(rows,Rect2(),p.name+("\n"+p.address if p.get("address","") else ""),_select.bind(p),false,18)
		b.custom_minimum_size.y=68
		b.clip_text=true
	host.phone.refresh()

func _scale() -> float:
	return minf(chart.size.x/extent.x,chart.size.y/extent.y)*zoom

func _project(world:Vector2) -> Vector2:
	return (world-center)*_scale()+chart.size*.5

func _clamp(pos:Vector2) -> Vector2:
	if zoom<=1.:return extent*.5
	var half:=(chart.size*.5/_scale()).min(extent*.5)
	return pos.clamp(half,extent-half)

func _step(ratio:float) -> void:
	_zoom(ratio,chart.size*.5)

func _zoom(ratio:float,pointer:Vector2) -> void:
	if not extent or not chart.size.x or not chart.size.y:return
	var offset:=pointer-chart.size*.5
	var anchor:=center+offset/_scale()
	zoom=clampf(zoom*ratio,1.,20.)
	center=_clamp(anchor-offset/_scale())
	minus.disabled=zoom<=1.
	reset.disabled=zoom<=1.
	plus.disabled=zoom>=20.
	chart.queue_redraw()
	host.phone.refresh()

func _input_map(event:InputEvent) -> void:
	if not extent:return
	if event is InputEventMouseMotion and pressed:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:pressed=false
		elif (event.position-start).length()>6. or dragging:
			dragging=true
			center=_clamp(old_center-(event.position-start)/_scale())
	elif event is InputEventMouseButton:
		var raw:Vector2=center+(event.position-chart.size*.5)/_scale()
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				pressed=true
				dragging=false
				start=event.position
				old_center=center
			elif pressed:
				pressed=false
				if not dragging:
					var nearest:=26.
					var winner:Dictionary={}
					for p in places:
						var distance:=_project(Vector2(p.x,p.z)).distance_to(event.position)
						if distance<nearest:
							nearest=distance
							winner=p
					if winner:_select(winner)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom(1.4 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.4,event.position)
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			raw=raw.clamp(Vector2.ONE*8.,extent-Vector2.ONE*8.)
			_select({"id":"pin","kind":"pin","name":"Dropped pin","x":raw.x,"z":raw.y})
	chart.queue_redraw()
	host.phone.refresh()

func _select(place:Dictionary) -> void:
	chosen=place
	center=Vector2(place.x,place.z)
	_step(maxf(1.,3./zoom))
	route.disabled=false
	route.text="Route to "+place.name
	host.notice.text=place.name+"   "+place.get("address","")
	host.phone.refresh()

func _go() -> void:
	if chosen:host.navigate_restaurant(chosen)

func _draw_map() -> void:
	chart.draw_rect(Rect2(Vector2.ZERO,chart.size),NAVY)
	if not extent:return
	var factor:=_scale()
	chart.draw_set_transform(_project(Vector2.ZERO),0,Vector2.ONE*factor)
	if roads.chart:chart.draw_texture_rect(roads.chart,Rect2(Vector2.ZERO,extent),false)
	if points:chart.draw_multiline(points,Color("7295a6"),maxf(1.2/factor,2.4))
	chart.draw_set_transform(Vector2.ZERO)
	for p in places:
		var at:=_project(Vector2(p.x,p.z))
		if p.kind in ["fuel","clinic"]:
			UI.service_pin(chart,at,p.kind,11.)
			continue
		chart.draw_circle(at,7,NAVY)
		chart.draw_circle(at,5,Color("ffc779") if p.kind=="restaurant" else Color("8de3c8"))
	if chosen:
		var at:=_project(Vector2(chosen.x,chosen.z))
		chart.draw_circle(at,13,Color.WHITE,false,4,true)
	if source.x>=0:
		chart.draw_circle(_project(source),10,Color.WHITE)
		chart.draw_circle(_project(source),7,Color("3394fa"))
