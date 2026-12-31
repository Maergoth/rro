extends Control
## Both the restaurant and the street read one regional survey. The indoor
## phone can plan the walk from the host's door without creating a player.
const UI=preload("res://scripts/atlas_ui.gd")
const REGIONS=preload("res://scripts/neighborhood.gd").CITIES
const Terrain=preload("res://scripts/city_terrain.gd")

class IndoorMap extends Node:
	var district:Dictionary
	var player:Vector2
	var directions:=preload("res://scripts/city_directions.gd").new()
	var homes:Array
	var commercial:Array
	var parcels:Dictionary
	var owned:Dictionary={}
	var destination:Dictionary={}
	var car=null

	func setup(data:Dictionary,restaurant:String) -> void:
		var terrain:=preload("res://scripts/city_terrain.gd").new()
		add_child(terrain)
		var lots:=preload("res://scripts/city_properties.gd").new()
		district={"project":data.project,"ground":terrain,"trip":data.project.trip,
			"houses":data.houses,"parcels":lots,"origins":{}}
		terrain.configure(data.project,district.trip,ShaderMaterial.new())
		directions.setup(terrain,data.project)
		lots.setup(district)
		parcels=lots.parcels
		commercial=data.commercial
		homes=data.homes
		for home:Dictionary in homes:
			if home.mine:owned=parcels.get(int(home.lot),{})
		var point:Array=owned.sign if owned else district.trip.unit.sign
		for walk:Dictionary in data.project.walks:
			if walk.get("restaurantId")==restaurant:
				point=walk.access.path[-1]
				break
		player=Vector2(point[0],point[1])

const NAVY:=Color("14384b")
var host
var places:Array=[]
var layers:=preload("res://scripts/city_map_layers.gd").new()
var landmarks:Array=[]
var plot_cells:={}
var extent:=Vector2.ZERO
var center:=Vector2.ZERO
var zoom:=1.
var chart:=Control.new()
var filter:=LineEdit.new()
var scroll:=ScrollContainer.new()
var rows:=VBoxContainer.new()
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
var city
var origin:=Vector2.ZERO
var city_parcels:Array=[]
var preview:=PackedVector2Array()
var cancel_route:=false
var limit:=20.

func setup(directory) -> void:
	host=directory
	chart.clip_contents=true
	add_child(chart)
	chart.draw.connect(_draw_map)
	chart.gui_input.connect(_input_map)
	minus=host.action(self,Rect2(),"−",_step.bind(1./1.4),false,25)
	plus=host.action(self,Rect2(),"+",_step.bind(1.4),false,25)
	reset=host.action(self,Rect2(),"Full map",_step.bind(0.),false,16)
	for b in [minus,plus,reset]:b.disabled=true
	add_child(filter)
	filter.placeholder_text="Search streets, stops and addresses"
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
	city=host.game.get("city")
	tow.visible=is_instance_valid(city) and city.connected
	resized.connect(_layout)
	_layout()
	if is_instance_valid(city) and city.connected:
		city.car_relocated.connect(_car_relocated)
		_city_map()
		return
	host.notice.text="Finding stops…"
	var region:String=host.launcher.region()
	host.game.api.get_json("/v1/city/map?regionId="+region.uri_encode(),func(ok:bool,data:Dictionary,_code:int):
		if not is_instance_valid(self) or not is_visible_in_tree():return
		if ok:
			city=IndoorMap.new()
			add_child(city)
			city.setup(data,host.game.current_restaurant_id)
			var pending:Dictionary=host.game.phone_services.pending
			if pending.get("region")==region and pending.place.has("x"):city.destination=pending.place
			_city_map()
		else:host.notice.text=data.get("error",{}).get("message","Map unavailable. Try again.")
		host.phone.refresh())

func _car_relocated() -> void:
	if not is_visible_in_tree() or not city.car:return
	for place:Dictionary in places:
		if place.kind!="car":continue
		place.x=city.car.center.x
		place.z=city.car.center.y
		if chosen.get("kind")=="car":_select(place)
		_results(filter.text)
		chart.queue_redraw()
		host.notice.text="Your car moved. Choose My car to find it."
		break

func _city_map() -> void:
	var survey=city.district
	var belt:=float(survey.project.belt.waterBeyondM)
	origin=Vector2.ONE*-belt
	extent=survey.ground.SIZE-origin*2.
	source=city.player
	center=source
	limit=128.
	city.directions.prepare_map(survey.project)
	places.append({"id":"shore","name":"Public shore access","kind":"shore","x":survey.ground.beach.x,"z":survey.ground.beach.y})
	places.append_array(survey.project.get("services",[]))
	places.append_array(survey.project.get("piers",[]))
	places.append_array(survey.project.get("dealers",[]))
	for walk:Dictionary in survey.project.walks:
		if not walk.get("restaurantId") or not walk.access.path:continue
		var p:Array=walk.access.path[-1]
		var title:String=walk.get("name","Restaurant")
		if survey.trip.get("room") and walk.restaurantId==survey.trip.restaurantId:title=survey.trip.room.restaurant.name
		places.append({"id":walk.restaurantId,"name":title,"address":walk.get("address",""),"kind":"restaurant","x":p[0],"z":p[1]})
	if city.car and not city.driving():
		places.push_front({"id":"car","kind":"car","name":"My car","x":city.car.center.x,"z":city.car.center.y})
	for lot:Dictionary in city.commercial:
		places.append({"id":lot.id,"kind":"commercial","name":lot.title,"address":lot.address,"x":lot.sign[0],"z":lot.sign[1]})
	var claimed:={}
	for home:Dictionary in city.homes:
		claimed[int(home.lot)]=int(claimed.get(int(home.lot),0))+1
		var site:Dictionary=city.parcels.get(int(home.lot),{})
		if site and (home.get("mine") or (site.width>100. and (home.get("accessible") or site.model=="manor"))):
			places.push_front(city.directions.property_stop(survey,site,home))
	for parcel:Dictionary in city.parcels.values():
		var kind:String=parcel.model
		var title:String={"studio":"Apartments","house":"House","manor":"Manor","plot":"Vacant land"}[kind]
		var count:=int(claimed.get(int(parcel.lot),0))
		var available:=count<(int(parcel.stories)-1 if kind=="studio" else 1)
		if available:title+=" for sale"
		var item:={"id":parcel.id,"name":title,"kind":kind,"address":parcel.address,"x":parcel.sign[0],"z":parcel.sign[1]}
		if available and kind=="manor":places.append(city.directions.property_stop(survey,parcel))
		if available:city_parcels.append(item)
		elif city.owned.get("id")!=parcel.id:
			# Search private addresses without advertising them as sale sites,
			# naming the homeowner, or routing a stranger through the door.
			item.private_address=true
			if kind=="plot":item.name="Private property"
			city_parcels.append(item)
	city_parcels.sort_custom(func(a,b):return Vector2(a.x,a.z).distance_squared_to(source)<Vector2(b.x,b.z).distance_squared_to(source))
	places.append_array(city_parcels)
	_index_stops()
	host.notice.text="Select a stop to get directions. Inspect the sign on foot to buy or tour."
	_step(24.)
	if city.destination:_select(city.destination)
	_results("")

func _layout() -> void:
	var wide:=size.x>size.y
	chart.size=Vector2(size.x*.59,size.y) if wide else Vector2(size.x,size.y*.49)
	minus.position=Vector2(chart.size.x-198,10)
	minus.size=Vector2(42,42)
	plus.position=minus.position+Vector2(146,0)
	plus.size=minus.size
	reset.position=minus.position+Vector2(48,0)
	reset.size=Vector2(92,42)
	if extent:center=_clamp(center)
	filter.position=Vector2(chart.size.x+24,0) if wide else Vector2(0,chart.size.y+16.)
	var width:=size.x-filter.position.x
	filter.size=Vector2(width-94. if tow.visible else width,55.)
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
	if city:
		for road:Dictionary in city.directions.street_results(term,source):_result(road)
	var number:=not term.is_empty() and term.left(1).is_valid_int()
	for p in places:
		if city and rows.get_child_count()>=48:break
		if not term and p.get("private_address",false):continue
		if number and not p.get("address","").to_lower().begins_with(term):continue
		var label:String=p.name+" "+p.get("address","")
		if p.kind=="fuel":label+=" relay gas station fuel petrol ev electric charging battery snacks"
		elif p.kind=="clinic":label+=" doctor health medical care treatment"
		elif p.kind=="fishing":label+=" fishing pier shore railing tackle bait"
		elif p.kind=="dealer":label+=" car dealership repair garage service auto motors trade"
		if term and label.findn(term)<0:continue
		_result(p)
	host.phone.refresh()

func _result(p:Dictionary) -> void:
	var address:String="Street" if p.kind=="street" else p.get("address","")
	var b:Button=host.action(rows,Rect2(),p.name+("\n"+address if address else ""),_select.bind(p),false,18)
	b.custom_minimum_size.y=68
	b.clip_text=true
	b.tooltip_text=b.text

func _scale() -> float:
	return minf(chart.size.x/extent.x,chart.size.y/extent.y)*zoom

func _project(world:Vector2) -> Vector2:
	return (world-center)*_scale()+chart.size*.5

func _index_stops() -> void:
	landmarks.clear()
	plot_cells.clear()
	for place:Dictionary in places:
		if place.get("private_address",false):continue
		if place.kind not in ["studio","house","plot"]:
			landmarks.append(place)
			continue
		var key:=Terrain.tile_at(Vector2(place.x,place.z))
		if not plot_cells.has(key):plot_cells[key]=[]
		plot_cells[key].append(place)

# The hit test and the phone chart must agree on which pins exist at
# this scale. Searching still includes every address in the survey.
func _visible_stops() -> Array:
	if not city:return places
	if zoom<10.:return landmarks
	var result:=landmarks.duplicate()
	var half:=(chart.size*.5+Vector2.ONE*26.)/_scale()
	var lo:=Terrain.tile_at(center-half)
	var hi:=Terrain.tile_at(center+half)
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var key:=Vector2i(x,z)
			if plot_cells.has(key):result.append_array(plot_cells[key])
	return result

func _clamp(pos:Vector2) -> Vector2:
	if zoom<=1.:return origin+extent*.5
	var half:=(chart.size*.5/_scale()).min(extent*.5)
	return pos.clamp(origin+half,origin+extent-half)

func _step(ratio:float) -> void:
	_zoom(ratio,chart.size*.5)

func _zoom(ratio:float,pointer:Vector2) -> void:
	if not extent or not chart.size.x or not chart.size.y:return
	var offset:=pointer-chart.size*.5
	var anchor:=center+offset/_scale()
	zoom=clampf(zoom*ratio,1.,limit)
	center=_clamp(anchor-offset/_scale())
	minus.disabled=zoom<=1.
	reset.disabled=zoom<=1.
	plus.disabled=zoom>=limit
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
					for p in _visible_stops():
						var distance:=_project(Vector2(p.x,p.z)).distance_to(event.position)
						if distance<nearest:
							nearest=distance
							winner=p
					if winner:_select(winner)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom(1.4 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.4,event.position)
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			raw=raw.clamp(origin+Vector2.ONE*8.,origin+extent-Vector2.ONE*8.)
			_select({"id":"pin","kind":"pin","name":"Dropped pin","x":raw.x,"z":raw.y})
	chart.queue_redraw()
	host.phone.refresh()

func _select(place:Dictionary) -> void:
	chosen=place
	center=Vector2(place.x,place.z)
	route.disabled=false
	route.text="Route to "+place.name
	host.notice.text=place.name+"   "+place.get("address","")
	if city:
		preview=city.directions.path(source,center,not city is IndoorMap and city.driving())
		cancel_route=not city.destination.is_empty() and center==Vector2(city.destination.x,city.destination.z) and city.destination.get("apartmentFloor",0)==place.get("apartmentFloor",0)
		if preview:
			var bounds:=Rect2(source,Vector2.ZERO)
			for p in preview:bounds=bounds.expand(p)
			center=bounds.get_center()
			var fit:Vector2=chart.size/(bounds.size+Vector2.ONE*100.)
			zoom=clampf(minf(fit.x,fit.y)*.8*zoom/_scale(),1.,limit)
			host.notice.text+="    ·    "+city.directions.distance(city.directions.length(preview))
		elif not cancel_route:
			route.disabled=true
			route.text="No connected route"
			host.notice.text="Choose a stop on dry land connected to a street."
		if cancel_route:route.text="End route"
		_step(1.)
	else:_step(maxf(1.,3./zoom))
	host.phone.refresh()

func _go() -> void:
	if not chosen or route.disabled:return
	if city is IndoorMap:
		if cancel_route:host.game.phone_services.pending={}
		else:host.game.phone_services.plan(chosen,host.launcher.region())
		host.notice.text="Route ended." if cancel_route else "Directions saved for when you step outside."
		city.destination={} if cancel_route else chosen
		cancel_route=not cancel_route
		route.text="End route" if cancel_route else "Route to "+chosen.name
		host.phone.refresh()
		return
	city.service.visit={}
	if cancel_route:city.destination={}
	elif chosen.get("siteId"):city.route_to(chosen)
	else:city.destination=chosen
	host.close()

static func scale_length(factor:float) -> float:
	# Conventional 1, 2, 5 sequence. Keep the bar between 40 and 100 px.
	var meters:=100./factor
	var unit:=pow(10.,floorf(log(meters)/log(10.)))
	return unit*(5. if meters>=5.*unit else 2. if meters>=2.*unit else 1.)

func _street_labels(factor:float) -> Array:
	var result:=[]
	if factor<.4:return result
	var bounds:=Rect2(Vector2(8.,58.),chart.size-Vector2(16.,98.))
	var streets=city.directions.streets
	var half:=chart.size*.5
	var used:={}
	var font:=get_theme_default_font()
	var candidates:=[]
	for id:int in city.directions.ground.survey.edges_near(center,half.length()/factor):
		var edge:Array=streets.edges[id]
		if not edge[4]:continue
		var a:=_project(streets.nodes[int(edge[0])])
		var b:=_project(streets.nodes[int(edge[1])])
		var span:=a.distance_to(b)
		if span<28. or not bounds.intersects(Rect2(a,b-a).abs(),true):continue
		candidates.append({"a":a,"b":b,"length":span,"id":id,"score":minf(span,240.)+edge[2]*24.})
	candidates.sort_custom(func(lhs,rhs):return lhs.score>rhs.score)
	for candidate:Dictionary in candidates:
		var label:String=streets.name_at(candidate.id)
		if used.has(label):continue
		var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		if candidate.length<width*.65:continue
		var a:Vector2=candidate.a
		var b:Vector2=candidate.b
		var tangent:=a.direction_to(b)
		var bearing:=wrapf(tangent.angle(),-PI*.5,PI*.5)
		var span:=tangent.abs()*(width+10.)+tangent.orthogonal().abs()*22.
		var inset:=minf(width*.5,candidate.length*.5)
		var middle:=a.lerp(b,.5)
		if inset*2.<candidate.length:middle=Geometry2D.get_closest_point_to_segment(half,a+tangent*inset,b-tangent*inset)
		var box:=Rect2(middle-span*.5,span)
		if not bounds.encloses(box) or box.grow(12.).has_point(_project(source)):continue
		var blocked:=false
		for prior:Dictionary in result:
			if box.grow(14.).intersects(prior.box):
				blocked=true
				break
		if blocked:continue
		used[label]=true
		result.append({"text":label,"box":box,"width":width,"rotation":bearing})
	return result

func _draw_key(factor:float) -> void:
	var font:=get_theme_default_font()
	var title:String=REGIONS.get(city.directions.region,"")
	if title and chart.size.x>340.:
		var width:=minf(chart.size.x-220.,font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+20.)
		chart.draw_rect(Rect2(10.,12.,width,32.),Color("102e40eb"))
		chart.draw_string(font,Vector2(20.,34.),title,HORIZONTAL_ALIGNMENT_LEFT,width-12.,17,Color("ecf8f6"))
	var m:=scale_length(factor)
	var pixels:=m*factor
	var y:=chart.size.y-16.
	var white:=Color("e7f6f8")
	chart.draw_rect(Rect2(9.,y-21.,pixels+82.,30.),Color("102e40eb"))
	chart.draw_polyline(PackedVector2Array([Vector2(19.,y-7.),Vector2(19.,y),Vector2(19.+pixels,y),Vector2(19.+pixels,y-7.)]),white,2.)
	chart.draw_string(font,Vector2(28.+pixels,y),city.directions.distance(m),HORIZONTAL_ALIGNMENT_LEFT,-1,14,white)
	var north:=Vector2(chart.size.x-25.,y-6.)
	chart.draw_circle(north,16.,NAVY)
	chart.draw_string(font,north+Vector2(-5.,5.),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,14,white)
	chart.draw_colored_polygon(PackedVector2Array([north+Vector2(-4.,-10.),north+Vector2(0.,-19.),north+Vector2(4.,-10.)]),Color("ffbe73"))

func _draw_map() -> void:
	if not extent:
		chart.draw_rect(Rect2(Vector2.ZERO,chart.size),NAVY)
		return
	var factor:=_scale()
	if city:
		layers.draw_base(chart,city.directions,center,factor)
		var font:=get_theme_default_font()
		for label:Dictionary in _street_labels(factor):
			chart.draw_set_transform(label.box.get_center(),label.rotation)
			var left:=Vector2(-label.width*.5,5.)
			chart.draw_string_outline(font,left,label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,13,4,NAVY)
			chart.draw_string(font,left,label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("eef5f6"))
		chart.draw_set_transform(_project(Vector2.ZERO),0,Vector2.ONE*factor)
	if preview.size()>1:
		chart.draw_polyline(preview,NAVY,8./factor,true)
		chart.draw_polyline(preview,Color("55dcff"),5./factor,true)
	chart.draw_set_transform(Vector2.ZERO)
	for p in _visible_stops():
		var at:=_project(Vector2(p.x,p.z))
		if city:
			if not Rect2(Vector2.ZERO,chart.size).grow(10.).has_point(at):continue
			if p.kind in ["studio","house","plot"]:
				chart.draw_circle(at,2.5 if zoom<28. else 4.,Color("a9c1cd") if p.kind=="plot" else Color("89e7c7"))
				continue
		if p.kind in ["fuel","clinic"]:
			UI.service_pin(chart,at,p.kind,11.)
			continue
		chart.draw_circle(at,7,NAVY)
		chart.draw_circle(at,5,Color("ffc779") if p.kind=="restaurant" else Color("8de3c8"))
	if city and city.car and not city.driving():
		var car:=_project(city.car.center)
		chart.draw_circle(car,13,NAVY)
		chart.draw_string(get_theme_default_font(),car+Vector2(-6,6),"P",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("ffdf94"))
	if chosen:
		var at:=_project(Vector2(chosen.x,chosen.z))
		chart.draw_circle(at,13,Color.WHITE,false,4,true)
	if city or source.x>=0:
		chart.draw_circle(_project(source),10,Color.WHITE)
		chart.draw_circle(_project(source),7,Color("3394fa"))
	if city:_draw_key(factor)
