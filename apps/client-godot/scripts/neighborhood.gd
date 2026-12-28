extends Control
## One camera for the street texture, market fields and address hit targets.
## Geography stays fixed. Only the server can mark a vacant site for sale.
signal picked(cell: int)

const UI = preload("res://scripts/atlas_ui.gd")
const INK := Color("103e5d")
const TEAL := Color("007976")
const SALE := Color("ffca63")
const PALE := Color("e9f3f5")
const LARGE_SEATS := 100
const FLAGSHIP_SEATS := 250
const FLAGSHIP := Color("beef69")
const CITIES := {
	"us-mid-atlantic":"Baltimore","us-pacific-northwest":"Portland","us-gulf-coast":"New Orleans",
	"ca-great-lakes":"Toronto","ca-british-columbia":"Vancouver","mx-central":"Mexico City",
	"mx-yucatan":"Cancún","gb-london":"London","gb-northwest":"Manchester","fr-idf":"Paris",
	"fr-provence":"Marseille","jp-kanto":"Tokyo","jp-kansai":"Osaka"
}
const LAYERS := {"streets":"Streets","demand":"Traffic","competition":"Competition","costIndex":"Expenses"}
const LOT_HINT := "Lot score rates the location for foot traffic, local supplies, expenses and street appeal."
const VALUE_HINT := "Estimated buyout value includes land, buildings, equipment, furnishings and stock.\nReputation and recent sales add business value."
const PRICE_HINT := "Average menu price for one main and a drink, before tips."
const TIPS := {
	"streets":"View streets without market colors.",
	"demand":"Busy streets attract more guests.",
	"competition":"Nearby restaurants compete for the same guests. Stronger rivals draw from farther away.",
	"costIndex":"Lower local costs leave more of each sale in the treasury.",
	"produce":"Higher produce availability lowers supply costs.",
	"fuel":"Higher fuel availability lowers supply costs.",
	"labor":"Higher labor availability lowers supply costs.",
	"seafood":"Seafood availability is a preview. It has no cost effect yet.",
	"sanitation":"Sanitation supply is a preview. It has no cost effect yet."
}
const PALETTE := [Color("347bd0"),Color("26bcb4"),Color("f1d464"),Color("eb6243")]
const MAP_SIZE := Vector2(12,9)
const HEAT_SIZE := Vector2i(96,72)

var tiles: Dictionary = {}
var cells: Dictionary = {}
var shops: Dictionary = {}
var quotes: Array = []
var layer := "demand"
var zoom := 1.0
var pan := Vector2.ZERO
var selected := -1
var _over := -1
var _region := ""
var _map := TextureRect.new()
var _marks := Control.new()
var _legend := Control.new()
var _buttons := {}
var _supply := OptionButton.new()
var _heat := {}
var _font := UI.font(800)
var _held := false
var _origin := Vector2.ZERO
var _drag := Vector2.ZERO
var _moved := false
var _start_cell := -1
var _tween: Tween

static func address(n:int,point:Dictionary={},shop:Dictionary={}) -> String:
	# The map index is only an internal identifier. New and vacant sites
	# both get the same street address as the street sign and Maps.
	var street:String=point.get("address","")
	if not street:street=shop.get("address","")
	return street if street else "Site "+str(n+1) if n>=0 else "No listings"

static func money(cents: int) -> String:
	var whole:=str(floori(cents/100.0))
	for pos in range(whole.length()-3,0,-3):whole=whole.insert(pos,",")
	return "$"+whole+(".%02d"%(cents%100) if cents%100 else "")

static func level(value: int,medium: int,high: int) -> String:
	return "High" if value>=high else "Medium" if value>=medium else "Low"

static func feature(point: Dictionary,plots: Array) -> Dictionary:
	var i:=int(point.get("featuredPlot",-1))
	return plots[i] if i>=0 and i<plots.size() else {}

static func lot_summary(point: Dictionary,plots: Array) -> String:
	var parcel:=feature(point,plots)
	var score:="Lot score  %d / 100"%int(point.get("lotScore",0))
	return score if parcel.is_empty() else "Price  "+money(parcel.priceCents)+"     ·     "+score

static func buyout(point: Dictionary) -> String:
	return money(int(point.propertyValueCents)) if point.has("propertyValueCents") else "—"

static func shop_summary(point: Dictionary) -> Array[String]:
	return [
		"Reputation  %s       Competition  %s"%[point.get("reputationGrade","—"),point.get("competitionBand","—")],
		"Est. buyout  %s       Menu  %s"%[buyout(point),money(int(point.get("priceCents",0)))]
	]

static func listings(region: Dictionary) -> Array:
	return region.get("market",{}).get("cells",[]).filter(func(c):return c.forSale)

static func city(region: Dictionary) -> String:
	return CITIES.get(region.id,region.name)

static func next_sale(region: Dictionary) -> String:
	var stamp:=int(region.get("market",{}).get("refreshAt",0))
	if stamp<=0:return "Listings change Mondays"
	var date:=Time.get_datetime_dict_from_unix_time(floori(stamp/1000.0))
	return "New listings Mon, %s %d"%[["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"][date.month-1],date.day]

func _ready() -> void:
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	_map.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_map.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	_map.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_marks.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_map)
	add_child(_marks)
	_marks.draw.connect(_paint)
	# Suppress the market tint offshore. Texture and overlay share exact UVs.
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
	uniform sampler2D field : filter_linear, repeat_disable;
	uniform bool enabled = false;
	void fragment(){
		vec4 paper=texture(TEXTURE, UV);
		vec4 heat=texture(field, UV);
		float land=1.0-smoothstep(0.11,0.26,paper.b-paper.r);
		float amount=enabled ? land*heat.a : 0.0;
		COLOR=vec4(mix(paper.rgb,heat.rgb,amount),paper.a);
	}"""
	var material_map:=ShaderMaterial.new()
	material_map.shader=shader
	_map.material=material_map
	resized.connect(_position)
	mouse_exited.connect(_hover.bind(-1))
	var credit:=LinkButton.new()
	credit.text="OpenFreeMap  ·  © OpenMapTiles  ·  © OpenStreetMap contributors"
	credit.uri="https://www.openstreetmap.org/copyright"
	credit.tooltip_text="Map data under ODbL 1.0. View the source and license."
	credit.add_theme_font_override("font",UI.font(660))
	credit.add_theme_font_size_override("font_size",12)
	for key in ["font_color","font_hover_color","font_pressed_color"]:
		credit.add_theme_color_override(key,INK)
	var plate:=Panel.new()
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel",UI.box(Color("ffffffeb"),Color.TRANSPARENT,5))
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	plate.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	plate.grow_vertical=Control.GROW_DIRECTION_BEGIN
	plate.custom_minimum_size=credit.get_combined_minimum_size()+Vector2(14,5)
	plate.add_child(credit)
	credit.position=Vector2(7,2)

func toolbar(parent: Control, at: Vector2, width: float) -> void:
	var strip:=Control.new()
	UI.place(parent,strip,Rect2(at,Vector2(width,42)))
	var x:=0
	for key in LAYERS:
		var w:=117 if key=="competition" else 89 if key=="costIndex" else 76
		var b:=UI.button(strip,Rect2(x,0,w,40),LAYERS[key],set_layer.bind(key),15)
		b.tooltip_text=TIPS[key]
		_buttons[key]=b
		x+=w+5
	for key in ["produce","labor","fuel","seafood","sanitation"]:
		_supply.add_item(key.capitalize())
		_supply.set_item_metadata(_supply.item_count-1,key)
		_supply.get_popup().set_item_tooltip(_supply.item_count-1,TIPS[key])
	_supply.fit_to_longest_item=false
	_supply.add_theme_font_override("font",UI.font(720))
	_supply.add_theme_font_size_override("font_size",15)
	_supply.item_selected.connect(func(i:int):set_layer(str(_supply.get_item_metadata(i))))
	UI.place(strip,_supply,Rect2(x,0,123,40))
	x+=137
	UI.place(strip,_legend,Rect2(x,0,width-x-153,40))
	_legend.draw.connect(_paint_legend)
	var offset:=width-144
	for action in [["−","Zoom out",magnify.bind(.75)],["1×","Reset view",reset_view],["+","Zoom in",magnify.bind(1.35)]]:
		var b:=UI.button(strip,Rect2(offset,0,44,40),action[0],action[2],18)
		b.tooltip_text=action[1]
		_tint(b,false)
		offset+=50
	_buttons.zoom=strip.get_child(-2)
	_sync_toolbar()

func _tint(button: Button,on: bool) -> void:
	UI.skin(button,TEAL if on else PALE,Color.TRANSPARENT,Color("056c79") if on else Color("d0f3ee"),20)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,Color.WHITE if on else INK)

func _sync_toolbar() -> void:
	if not _legend.is_inside_tree():return
	for key in LAYERS:_tint(_buttons[key],key==layer)
	var resource:=not LAYERS.has(layer)
	_tint(_supply,resource)
	if not resource:
		_supply.select(-1)
		_supply.text="Resources"
	_supply.tooltip_text=TIPS[layer] if resource else "Compare the availability of individual supplies."
	_buttons.zoom.text="1×" if zoom<1.01 else "%.1f×"%zoom
	_legend.queue_redraw()

func _paint_legend() -> void:
	var w:=_legend.size.x
	if layer=="streets":
		_legend.draw_string(_font,Vector2(0,25),"Drag to pan",HORIZONTAL_ALIGNMENT_CENTER,w,14,INK)
		return
	_legend.draw_string(_font,Vector2(0,25),"Low",HORIZONTAL_ALIGNMENT_LEFT,37,14,INK)
	_legend.draw_string(_font,Vector2(w-38,25),"High",HORIZONTAL_ALIGNMENT_RIGHT,38,14,INK)
	var span:=w-79
	for i in int(span):
		_legend.draw_rect(Rect2(39+i,15,1,10),_ramp(i/span))

func setup(entry: Dictionary, selected_cell: int = -1) -> void:
	var region_id:=str(entry.id)
	if _region!=region_id:
		_region=region_id
		var file:="res://assets/ui/districts/"+region_id+".png"
		_map.texture=load(file) if CITIES.has(region_id) and ResourceLoader.exists(file) else null
		zoom=1.0
		pan=Vector2.ZERO
	for old in tiles.values():old.queue_free()
	tiles.clear()
	cells.clear()
	shops.clear()
	_heat.clear()
	_over=-1
	for site in entry.sites:shops[int(site.cell)]=site
	var market: Dictionary=entry.get("market",{})
	for item in market.get("cells",[]):
		var i:=int(item.cell)
		cells[i]=item
		if not item.forSale and not shops.has(i):continue
		var tile:=Button.new()
		tile.name="Site"+str(i)
		# Hit testing stays on the map so drags may start on top of a pin.
		tile.mouse_filter=Control.MOUSE_FILTER_IGNORE
		tile.focus_mode=Control.FOCUS_ALL
		tile.tooltip_text=address(i,item,shops.get(i,{}))+" · "+str(shops.get(i,{}).get("name","For sale"))
		if shops.get(i,{}).get("seats",0)>0:
			tile.tooltip_text+=" · %d seats"%shops[i].seats
		for state in ["normal","hover","pressed","focus","disabled"]:
			tile.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		tile.pressed.connect(_pick.bind(i))
		tile.focus_entered.connect(_focus.bind(i))
		add_child(tile)
		tiles[i]=tile
	_position()
	set_layer(layer)
	select(selected_cell)

func set_layer(key: String) -> void:
	if not TIPS.has(key):return
	layer=key
	var mat: ShaderMaterial=_map.material
	if layer!="streets" and not cells.is_empty():
		if not _heat.has(key):_heat[key]=_field(key)
		mat.set_shader_parameter("field",_heat[key].texture)
	mat.set_shader_parameter("enabled",layer!="streets" and not cells.is_empty())
	_sync_toolbar()
	_marks.queue_redraw()

func _ramp(fraction: float) -> Color:
	var t:=clampf(fraction,0,1)*3.0
	var index:=mini(2,floori(t))
	return PALETTE[index].lerp(PALETTE[index+1],t-index)

func _field(key: String) -> Dictionary:
	# The server already excludes each restaurant's own influence at its address.
	# Interpolate those values so each pin agrees with its surroundings.
	var pressure:=key=="competition"
	var positions:=PackedVector2Array()
	var values:=PackedFloat32Array()
	var lo:=100.0
	var hi:=0.0
	for c in cells.values():
		var v:=float(c.get(key,c.resources.get(key,0)))
		values.append(v)
		positions.append(Vector2(c.x,c.y)*MAP_SIZE)
		lo=minf(v,lo)
		hi=maxf(v,hi)
	var image:=Image.create(HEAT_SIZE.x,HEAT_SIZE.y,false,Image.FORMAT_RGBA8)
	var samples:=PackedFloat32Array()
	for y in HEAT_SIZE.y:
		for x in HEAT_SIZE.x:
			var p:=(Vector2(x,y)+Vector2(.5,.5))/Vector2(HEAT_SIZE)*MAP_SIZE
			var total:=0.0
			var weight:=0.0
			for j in values.size():
				var d:=positions[j].distance_squared_to(p)
				var w:=1.0/((d+.12)*(d+.12))
				total+=w*values[j]
				weight+=w
			var sample:=total/maxf(.0001,weight)
			samples.append(sample)
	for i in samples.size():
		var t:=samples[i]/58.0 if pressure else (samples[i]-lo)/maxf(1,hi-lo)
		t=clampf(t,0.,1.)
		var tint:=_ramp(t)
		tint.a=.22+.32*t
		image.set_pixel(i%HEAT_SIZE.x,floori(float(i)/HEAT_SIZE.x),tint)
	return {"texture":ImageTexture.create_from_image(image),"low":lo,"high":hi}

func _span() -> Vector2:
	return Vector2(size.x,clampf(size.x*.75,size.y,size.y*1.05))*zoom

func _position() -> void:
	var span:=_span()
	var limit:=(span-size)*.5
	pan=pan.clamp(-limit,limit)
	_map.position=(size-span)*.5+pan
	_map.size=span
	_marks.size=size
	for cell in tiles:
		var extent:=maxf(19.,_radius(cell)+2.)
		tiles[cell].size=Vector2.ONE*extent*2
		tiles[cell].position=_point(cell)-Vector2.ONE*extent
	_marks.queue_redraw()

func _radius(cell: int) -> float:
	if not shops.has(cell):return 14.
	var seats:=int(shops[cell].get("seats",0))
	if seats<LARGE_SEATS:return 16.
	return clampf(24.+(seats-LARGE_SEATS)*.04,24.,31.)

func _point(cell: int) -> Vector2:
	var c: Dictionary=cells[cell]
	return _map.position+_span()*Vector2(c.x,c.y)

func _at(where: Vector2) -> int:
	var closest:=-1
	var best:=INF
	for cell in tiles:
		var d:=where.distance_squared_to(_point(cell))
		var reach:=maxf(22.,_radius(cell)+4.)
		if d<best and d<=reach*reach:
			closest=cell
			best=d
	return closest

func _focus(cell: int) -> void:
	if not tiles.has(cell):return
	var point:=_point(cell)
	var margin:=Vector2.ONE*maxf(32.,_radius(cell)+12.)
	pan+=point.clamp(margin,size-margin)-point
	_position()
	_hover(cell)

func reveal(cell: int) -> void:
	if not tiles.has(cell):return
	if _tween:_tween.kill()
	pan+=size*.5-_point(cell)
	_position()
	_hover(-1)
	_sync_toolbar()

func select(cell: int) -> void:
	selected=cell if tiles.has(cell) else -1
	_marks.queue_redraw()

func _pick(cell: int) -> void:
	if not tiles.has(cell):return
	select(cell)
	picked.emit(cell)

func _hover(cell: int) -> void:
	if cell==_over:return
	_over=cell
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if cell>=0 else Control.CURSOR_DRAG
	_marks.queue_redraw()

func reset_view() -> void:
	if _tween:_tween.kill()
	zoom=1.0
	pan=Vector2.ZERO
	_position()
	_sync_toolbar()

func magnify(ratio: float,anchor:=Vector2(-1,-1)) -> void:
	if _tween:_tween.kill()
	if anchor.x<0:anchor=size*.5
	var next:=clampf(zoom*ratio,1,3.4)
	var begin:=zoom
	var offset:=anchor-size*.5
	var initial:=pan
	_tween=create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v:float):
		zoom=v
		pan=offset+(initial-offset)*(v/begin)
		_position(),begin,next,.16)
	_tween.tween_callback(_sync_toolbar)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			magnify(1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.3,event.position)
		elif event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:reset_view()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _tween:_tween.kill()
				_held=true
				_moved=false
				_drag=event.position
				_origin=pan
				_start_cell=_at(event.position)
			else:
				if _held and not _moved and _start_cell>=0 and _at(event.position)==_start_cell:_pick(_start_cell)
				_held=false
		accept_event()
	elif event is InputEventMouseMotion:
		if _held and (_moved or event.position.distance_to(_drag)>4):
			_moved=true
			pan=_origin+event.position-_drag
			_position()
			_hover(-1)
		else:_hover(_at(event.position))
	elif event is InputEventMagnifyGesture:
		magnify(event.factor,event.position)
		accept_event()

func _paint() -> void:
	for cell in tiles:
		if cell!=selected and cell!=_over:_pin(cell)
	if selected>=0:_pin(selected)
	if _over>=0 and tiles.has(_over):
		if _over!=selected:_pin(_over)
		_bubble(_over)
	var length:=_span().x/MAP_SIZE.x
	var label:="1 km"
	if length>150:
		length*=.5
		label="500 m"
	_marks.draw_style_box(UI.box(Color("ffffffde"),Color.TRANSPARENT,6),Rect2(7,size.y-28,length+64,23))
	_marks.draw_line(Vector2(17,size.y-16),Vector2(17+length,size.y-16),INK,3)
	_marks.draw_string(_font,Vector2(length+23,size.y-12),label,HORIZONTAL_ALIGNMENT_LEFT,49,12,INK)

func _pin(cell: int) -> void:
	var pos:=_point(cell)
	if not Rect2(Vector2.ZERO,size).grow(32).has_point(pos):return
	var site: Dictionary=shops.get(cell,{})
	var available:=site.is_empty()
	var main: Color=SALE if available else (INK if site.npc else TEAL)
	var chosen:=cell==selected
	var active:=chosen or cell==_over
	var seats:=int(site.get("seats",0))
	var r:=_radius(cell)+(2. if active else 0.)
	if active:
		_marks.draw_circle(pos,r+8,Color("ffffffaa"),true,-1,true)
		_marks.draw_circle(pos,r+5,TEAL if chosen else INK,false,3,true)
	_marks.draw_circle(pos+Vector2(1,3),r+2,Color("10395044"),true,-1,true)
	_marks.draw_circle(pos,r+2,Color.WHITE,true,-1,true)
	_marks.draw_circle(pos,r,main,true,-1,true)
	if available:
		_marks.draw_string(_font,pos+Vector2(-19,5),"$",HORIZONTAL_ALIGNMENT_CENTER,38,16,INK)
	elif seats>=LARGE_SEATS:
		var accent:=FLAGSHIP if seats>=FLAGSHIP_SEATS else Color("b6f4e7")
		var pt:=roundi(r*.78)
		_marks.draw_string(_font,pos+Vector2(-r,3),str(seats),HORIZONTAL_ALIGNMENT_CENTER,2*r,pt,Color.WHITE)
		_marks.draw_string(_font,pos+Vector2(-r,15),"SEATS",HORIZONTAL_ALIGNMENT_CENTER,2*r,10,accent)
	else:
		# Striped awning and a lit door mark an operating storefront.
		_marks.draw_rect(Rect2(pos+Vector2(-8,-2),Vector2(16,10)),Color.WHITE)
		_marks.draw_rect(Rect2(pos+Vector2(-2,1),Vector2(5,7)),main)
		for side in 5:
			var x:=float(side*4)-8.0
			var stripe:=Color.WHITE if side%2==0 else Color("73c5c4")
			_marks.draw_rect(Rect2(pos+Vector2(x-2,-8),Vector2(4,5)),stripe)
			_marks.draw_circle(pos+Vector2(x,-3),2.0,stripe,true,-1,true)
	if site.get("serving",false):
		var light:=pos+Vector2(.72,-.72)*r
		_marks.draw_circle(light,6,Color.WHITE,true,-1,true)
		_marks.draw_circle(light,4.3,Color("38ce7a"),true,-1,true)

func _bubble(cell: int) -> void:
	var item: Dictionary=cells[cell]
	var pos:=_point(cell)
	var parcel:=feature(item,quotes)
	var label:=address(cell,item,shops.get(cell,{}))
	var lines: Array=shop_summary(item) if shops.has(cell) else [lot_summary(item,quotes)]
	var shop:Dictionary=shops.get(cell,{})
	if shop.get("seats",0)>0:
		var capacity:="%d seats"%shop.seats
		if shop.has("burners"):capacity+="       %d burners"%shop.burners
		lines.push_front(capacity)
	lines.push_front(str(shop.get("name",parcel.get("name","For sale"))))
	var width:=minf(size.x-8.,maxf(334.,_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+30.))
	var height:=42.+23.*lines.size()
	var gap:=_radius(cell)+13.
	var y:=pos.y-height-gap if pos.y>height+gap+4 else pos.y+gap
	var anchor:=Vector2(clampf(pos.x-width*.5,4,size.x-width-4),y)
	_marks.draw_style_box(UI.box(INK,Color.WHITE,15,2),Rect2(anchor,Vector2(width,height)))
	_marks.draw_string(_font,anchor+Vector2(15,25),label,HORIZONTAL_ALIGNMENT_LEFT,width-30,16,Color.WHITE)
	for i in lines.size():
		_marks.draw_string(_font,anchor+Vector2(15,49+i*23),lines[i],HORIZONTAL_ALIGNMENT_LEFT,width-30,14,Color("b5efda"))
