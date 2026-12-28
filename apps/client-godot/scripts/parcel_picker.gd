extends Control
## A street cell is the address of the front door. Each larger parcel
## expands towards the centre of its block, never across a public road.
signal closed(parcel:Dictionary,listings:Array)
const UI=preload("res://scripts/atlas_ui.gd")
const Grid=preload("res://scripts/district_grid.gd")
const INK:=Color("103957")
const SEA:=Color("007c80")
const PAPER:=Color("fbfeff")
const ICE:=Color("e6f3f7")
const LIME:=Color("beef69")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const PATH:="/v1/housing/parcels"
# These plans extend beyond the 9 × 8 m standard house footprint.
const LARGE_PLANS:=["estate","ranch","gallery","manor","plot"]
var api
var request:=""
var shape:=""
var listing_id:=""
var mode:=""
var current:=-1
var data:Dictionary={}
var controls:Dictionary={}
var choices:Dictionary={}
var atlas:Control
var texture:TextureRect
var address:Label
var dimensions:Label
var summary:Label
var price:Label
var status:Label
var generation:=0
var zoom:=1.
var land_map:ImageTexture
var thoroughfares:=PackedVector2Array()
var side_streets:=PackedVector2Array()

func load_district(region:String) -> void:
	if not Grid.EDGES.has(region):return
	var extent:=Vector2i(75,56)
	var dims:Vector2i=extent*Grid.SAMPLES
	var raw:=Marshalls.base64_to_raw(Grid.LAND_USE[region]).decompress(dims.x*dims.y*3,FileAccess.COMPRESSION_DEFLATE)
	land_map=ImageTexture.create_from_image(Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_RGB8,raw))
	var stride:=extent.x+1
	var links:=Marshalls.base64_to_raw(Grid.EDGES[region]).decompress(stride*(extent.y+1),FileAccess.COMPRESSION_DEFLATE)
	for n in links.size():
		if not links[n]:continue
		var start:=Vector2(n%stride,floori(float(n)/stride))*2.
		for j in 4:
			if not (links[n]&(1<<j)):continue
			var line:=thoroughfares if links[n]&(16<<j) else side_streets
			line.append(start)
			line.append(start+[Vector2.RIGHT,Vector2.DOWN,Vector2.ONE,Vector2(-1,1)][j]*2.)

static func usable(parcel:Dictionary) -> String:
	# The API quotes regional acreage. Each adjoining square has 14 m of
	# usable frontage after allowing for the road and public sidewalk.
	if parcel.shape=="corner":return "Three 14 × 14 m squares"
	return "%d × %d m"%[14*parcel.across,14*parcel.back]

static func caption(parcel:Dictionary) -> String:
	return "%s    ·    %s usable"%[parcel.address,usable(parcel)]

func button(parent:Control,bounds:Rect2,title:String,action:Callable,fill:=ICE) -> Button:
	var b:=UI.button(parent,bounds,title,action,18)
	UI.skin(b,fill,Color.TRANSPARENT,fill.lerp(SEA,.18),18)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,INK)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,18,3))
	return b

func setup(client,region:String,region_name:String,area:String,sizes:Array,model:String,action:String,selected:Dictionary) -> void:
	api=client
	mode=action
	listing_id=model
	request=PATH+"?regionId="+region.uri_encode()+"&area="+area.uri_encode()+"&shape="
	current=selected.get("lot",-1)
	UI.block(self,Rect2(0,0,1600,900),INK)
	controls.cancel=UI.back_button(self,Rect2(40,32,150,56),back)
	var category:String={"city":"Apartments","suburb":"Houses","country":"Rural"}[area]
	UI.text(self,Rect2(225,18,800,84),region_name+"   /   "+category,38,PAPER,800,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(self,Rect2(980,23,280,74),"Scroll to zoom  ·  Right-drag to pan",16,PAPER,650)
	controls.less=button(self,Rect2(1272,33,62,54),"−",zoom_selected.bind(.5))
	controls.fit=button(self,Rect2(1344,33,122,54),"Fit map",zoom_selected.bind(0.))
	controls.more=button(self,Rect2(1476,33,62,54),"+",zoom_selected.bind(2.))
	var card:=Panel.new()
	card.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,32))
	UI.place(self,card,Rect2(36,118,1528,740))
	atlas=Control.new()
	atlas.clip_contents=true
	UI.place(card,atlas,Rect2(32,34,900,672))
	atlas.mouse_default_cursor_shape=CURSOR_CROSS
	atlas.gui_input.connect(map_input)
	texture=TextureRect.new()
	texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	load_district(region)
	texture.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(atlas,texture,Rect2(Vector2.ZERO,atlas.size))
	texture.draw.connect(draw_overlay)
	UI.text(card,Rect2(32,706,900,31),"OpenFreeMap   ·   © OpenMapTiles   ·   © OpenStreetMap contributors",14,INK,560)
	UI.text(card,Rect2(970,19,521,52),"Choose a street address",29,INK,840)
	UI.text(card,Rect2(970,68,521,35),"Select a green square for your front door.",18,SEA,650)
	var i:=0
	for entry in sizes:
		if mode=="family" and entry.shape!="single":continue
		var title:="%s   ·   %s"%[entry.name,"3 squares" if entry.shape=="corner" else usable(entry)]
		var b:=button(card,Rect2(970+(i%2)*266,105+floori(i/2.)*50,254,44),title,load_shape.bind(entry.shape))
		choices[entry.shape]=b
		b.tooltip_text="Three adjoining 14 × 14 m squares. The opposite corner stays separate." if entry.shape=="corner" else "%s usable   ·   %.2f acres on the regional map"%[usable(entry),entry.acres]
		i+=1
	status=UI.text(card,Rect2(970,253,527,48),"",17,SEA,690)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	address=UI.text(card,Rect2(970,304,520,50),"",29,INK,850)
	dimensions=UI.text(card,Rect2(970,356,520,38),"",19,SEA,730)
	controls.previous=button(card,Rect2(970,412,254,50),"Previous lot",step.bind(-1))
	controls.next=button(card,Rect2(1236,412,254,50),"Next lot",step.bind(1))
	summary=UI.text(card,Rect2(970,479,520,45),"",20,INK,770)
	price=UI.text(card,Rect2(970,521,520,45),"",20,SEA,770)
	UI.text(card,Rect2(970,573,520,56),"Usable land includes the house, garden and any garage.\nA floor tile measures half a meter.",16,INK,580)
	controls.confirm=button(card,Rect2(970,643,520,63),"Route to the For Sale sign" if mode=="market" else "Use this lot",choose,LIME)
	controls.cancel.grab_focus()
	# A confirmed size and address always take priority on reopening.
	var initial:String=selected.get("shape","")
	if not choices.has(initial):
		initial="block" if current<0 and model in LARGE_PLANS and choices.has("block") else "single"
	load_shape(initial)

func back() -> void:
	generation+=1
	closed.emit({},[])
	queue_free()

func load_shape(key:String) -> void:
	shape=key
	generation+=1
	data={}
	texture.texture=null
	texture.queue_redraw()
	for label in [address,dimensions,summary,price]:label.text=""
	for b in [controls.previous,controls.next,controls.confirm]:b.disabled=true
	for b in [controls.less,controls.fit,controls.more]:b.disabled=true
	for id in choices:
		UI.skin(choices[id],LIME if id==shape else ICE,Color.TRANSPARENT,Color("b1e9de"),18)
		choices[id].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,18,3))
	status.text="Checking available streets…"
	api.get_json(request+key,loaded.bind(generation))

func loaded(ok:bool,result:Dictionary,_code:int,ticket:int) -> void:
	if ticket!=generation or not is_inside_tree() or is_queued_for_deletion():return
	if not ok or not result.has("vacant"):
		status.text=result.get("error",{}).get("message","Couldn’t load lots.")+" Select a size to retry."
		return
	# JSON parses numbers as floats. Match integer pointer picks exactly.
	data=result.merged({"vacant":PackedInt32Array(result.vacant)},true)
	if mode=="market" and result.get("apartments",[]) and listing_id in ["studio","loft"]:
		for flat in result.apartments:
			if flat.model==listing_id:data.vacant.append(int(flat.lot))
		data.vacant.sort()
	var next:=current
	if current not in data.vacant:
		next=-1
		var closest:=INF
		var target:=point(current) if current>=0 else Vector2(data.cols*.5,data.rows*.5)
		for cell in data.vacant:
			var distance:=point(int(cell)).distance_squared_to(target)
			if distance<closest:
				next=int(cell)
				closest=distance
	texture.texture=land_map
	if next<0:
		status.text="No lots of that size remain here. Try another size or neighbourhood."
		texture.queue_redraw()
		return
	select(next)
	zoom_selected(1.)
	for b in [controls.previous,controls.next]:b.disabled=data.vacant.size()<2
	controls.confirm.disabled=false

func point(lot:int) -> Vector2:
	return Vector2(lot%int(data.cols),floori(float(lot)/data.cols))

func draw_overlay() -> void:
	if not data:return
	var unit:=texture.size/Vector2(data.cols,data.rows)
	texture.draw_set_transform(Vector2.ZERO,0.,unit)
	if side_streets:texture.draw_multiline(side_streets,Color("658495"),.17,true)
	if thoroughfares:texture.draw_multiline(thoroughfares,Color("a6bac3"),.278,true)
	texture.draw_set_transform(Vector2.ZERO,0.)
	if not data.vacant:return
	for n in data.vacant:
		var spot:=Rect2(point(n)*unit,unit)
		texture.draw_rect(spot.grow(-.14*unit.x),Color("65d7a3"))
	var corner:=point(current)
	var inside:=Vector2(int(corner.x)%2,int(corner.y)%2)
	var span:=Vector2(data.size.across,data.size.back)
	for x in int(span.x):
		for y in int(span.y):
			if data.size.shape=="corner" and x and y:continue
			var rect:=Rect2((corner+(Vector2.ONE-inside*2.)*Vector2(x,y))*unit,unit)
			texture.draw_rect(rect,Color("ffb04a"))
			texture.draw_rect(rect,INK,false,1.)
	var pin:=(corner+Vector2.ONE*.5)*unit
	texture.draw_circle(pin,2.,INK)
	texture.draw_circle(pin,16.,INK,false,3.,true)
	texture.draw_circle(pin,19.,PAPER,false,2.,true)

func zoom_selected(factor:float) -> void:
	if not data or not data.vacant:return
	update_view((point(current)+Vector2.ONE*.5)/Vector2(data.cols,data.rows),atlas.size*.5,factor)

func update_view(uv:Vector2,anchor:Vector2,factor:float) -> void:
	zoom=clampf(zoom*factor,1.,8.)
	texture.size=atlas.size*zoom
	texture.position=(anchor-uv*texture.size).clamp(atlas.size-texture.size,Vector2.ZERO)
	controls.less.disabled=zoom<=1.
	controls.fit.disabled=zoom<=1.
	controls.more.disabled=zoom>=8.
	texture.queue_redraw()

func map_input(event:InputEvent) -> void:
	if not data or not data.vacant:return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
		texture.position=(texture.position+event.relative).clamp(atlas.size-texture.size,Vector2.ZERO)
	if not event is InputEventMouseButton or not event.pressed:return
	var uv:Vector2=(event.position-texture.position)/texture.size
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		update_view(uv,event.position,2. if event.button_index==MOUSE_BUTTON_WHEEL_UP else .5)
	elif event.button_index==MOUSE_BUTTON_LEFT:
		var p:Vector2=uv*Vector2(data.cols,data.rows)
		var lot:=floori(p.x)+floori(p.y)*int(data.cols)
		if lot in data.vacant:select(lot)
		else:status.text="Unavailable for this size. Select a green square."

func step(direction:int) -> void:
	if not data or not data.vacant:return
	var i:int=data.vacant.bsearch(current)
	select(int(data.vacant[posmod(i+direction,data.vacant.size())]))
	zoom_selected(1.)

func select(lot:int) -> void:
	current=lot
	var p:=point(current)
	var first:PackedStringArray=data.rowAddresses[int(p.y)].split(" ",true,1)
	var edge:=floori((p.y+1.)*.5)*int(data.cols*.5+1.)+floori(p.x*.5)
	var name_data:Array=data.get("frontLabels",{}).get(str(edge),[0,first[1]])
	address.text=str(int(first[0])+int(p.x)*2+int(name_data[0]))+" "+str(name_data[1])
	if mode=="market":
		for flat in data.get("apartments",[]):
			if int(flat.lot)==current and flat.model==listing_id:
				address.text=flat.address
				break
	address.add_theme_font_size_override("font_size",clampi(int(870./maxi(1,address.text.length())),16,29))
	address.tooltip_text=address.text
	dimensions.text="%s usable   ·   %.2f acres on map"%[usable(data.size),data.size.acres]
	status.text="%d available addresses    ·    North is up"%data.vacant.size()
	if mode=="family":
		summary.text="Family home"
		price.text="No upfront cost"
	for item in data.listings:
		if item.id!=listing_id:continue
		summary.text="%s   ·   %d × %d tiles"%[item.name,item.width,item.height]
		if item.id!="plot":summary.text+="   ·   %d %s"%[item.floorCount,"floor" if item.floorCount==1 else "floors"]
		if mode=="rent":price.text=UI.money(item.rentCents)+" / week"
		else:
			price.text=UI.money(item.priceCents)+" to buy"
			if item.rentCents:price.text+="    ·    "+UI.money(item.rentCents)+" / week"
		break
	texture.queue_redraw()

func choose() -> void:
	if controls.confirm.disabled or is_queued_for_deletion():return
	closed.emit(data.size.merged({"lot":current,"address":address.text}),data.listings)
	queue_free()
