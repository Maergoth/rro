extends Control
## Food keeps shortcuts by restaurant ID. Only a tap to open/refresh or
## a change to a favorite calls the server. Filtering and rotation are local.
const UI=preload("res://scripts/atlas_ui.gd")
const Logo=preload("res://scripts/restaurant_logo.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const TAN:=Color("eee6d1")
const PAPER:=Color("fffcf4")
const MINT:=Color("d5f0e5")
var host
var region:String
var pending:=false
var loaded:=false
var venues:Array=[]
var search:=LineEdit.new()
var refresh:Button
var shelf:=ScrollContainer.new()
var scroll:=ScrollContainer.new()
var shortcuts:=Control.new()
var rows:=Control.new()
var caption:Label
var heading:Label

func setup(directory) -> void:
	host=directory
	var launcher=host.get("launcher")
	region=launcher.region() if is_instance_valid(launcher) else host.game.bootstrap.character.homeRegionId
	heading=UI.text(self,Rect2(0,0,145,38),"Favorites",24,INK,850)
	caption=UI.text(self,Rect2(),"",20,SEA,750)
	shelf.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(shelf)
	shelf.add_child(shortcuts)
	add_child(scroll)
	scroll.add_child(rows)
	search.placeholder_text="Find a restaurant or address"
	search.max_length=80
	search.clear_button_enabled=true
	search.add_theme_font_size_override("font_size",21)
	search.add_theme_color_override("font_color",INK)
	search.add_theme_color_override("font_placeholder_color",Color("51716c"))
	search.add_theme_color_override("caret_color",SEA)
	for mode in ["normal","focus"]:
		var style:=UI.box(PAPER,SEA if mode=="focus" else TAN,13,2)
		style.content_margin_left=14
		style.content_margin_right=12
		search.add_theme_stylebox_override(mode,style)
	add_child(search)
	search.text_changed.connect(func(_text:String):
		scroll.scroll_vertical=0
		_list())
	refresh=_button(self,Rect2(),"Refresh",_request,true)
	resized.connect(_layout)
	_layout()
	_request()

func _button(parent:Control,rect:Rect2,title:String,handler:Callable,accent:=false) -> Button:
	var b:=UI.button(parent,rect,title,handler,20)
	UI.skin(b,SEA if accent else PAPER,Color.TRANSPARENT if accent else TAN,Color("167869") if accent else MINT,15)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("df953b"),15,3))
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,PAPER if accent else INK)
	b.add_theme_color_override("font_disabled_color",PAPER)
	return b

func _request(venue:Dictionary={}) -> void:
	if pending or host.busy:return
	pending=true
	refresh.disabled=true
	var body:={"action":"food","character":host.game.bootstrap.character.id,"regionId":region}
	if venue:
		body.merge({"restaurantId":venue.id,"favorite":not venue.favorite})
		body.action="food-favorite"
	host.notice.text="Saving favorites…" if venue else "Finding restaurants…"
	host.phone.refresh()
	host.game.api.request_json("/v1/character/phone",HTTPClient.METHOD_POST,body,_received.bind(venue),true)

func _received(ok:bool,data:Dictionary,_code:int,venue:Dictionary) -> void:
	if not is_inside_tree() or not is_instance_valid(host) or host.page!=get_parent():return
	pending=false
	refresh.disabled=false
	if not ok:
		host.notice.text=data.get("error",{}).get("message","Couldn’t reach Food. Try refreshing.")
	elif venue:
		venue.favorite=data.favorite
		host.notice.text="Added to favorites." if venue.favorite else "Removed from favorites."
	else:
		venues=data.restaurants
		loaded=true
		host.notice.text="Tap a restaurant to get directions."
	_layout()

func _go(venue:Dictionary) -> void:
	if not host.busy:host.navigate_restaurant(venue)

func _layout() -> void:
	if not is_instance_valid(refresh) or size.x<1.:return
	caption.size=Vector2(size.x,38)
	shelf.position=Vector2(0,42)
	shelf.size=Vector2(size.x,102)
	search.position=Vector2(0,154)
	search.size=Vector2(size.x-154,54)
	refresh.position=Vector2(size.x-144,154)
	refresh.size=Vector2(144,54)
	scroll.position=Vector2(0,224)
	scroll.size=Vector2(size.x,maxf(1,size.y-224))
	_favorites()
	_list()

func _clear(parent:Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _icon(parent:Control,area:Rect2,venue:Dictionary) -> void:
	var logo:=Logo.new()
	UI.place(parent,logo,area)
	logo.display(venue.id,venue.logo)

func _hover(title:String) -> void:
	heading.visible=title.is_empty()
	caption.text=title
	var width:=caption.get_theme_font("font").get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
	caption.add_theme_font_size_override("font_size",clampi(floori(23.*size.x/maxf(width,1.)),10,23))
	host.phone.refresh()

func _favorites() -> void:
	_clear(shortcuts)
	heading.show()
	caption.text=""
	var count:=0
	for venue in venues:
		if not venue.favorite:continue
		var b:=_button(shortcuts,Rect2(count*94,0,84,84),"",_go.bind(venue))
		b.tooltip_text=venue.name
		b.mouse_entered.connect(_hover.bind(venue.name))
		b.mouse_exited.connect(_hover.bind(""))
		b.focus_entered.connect(_hover.bind(venue.name))
		b.focus_exited.connect(_hover.bind(""))
		_icon(b,Rect2(8,8,68,68),venue)
		count+=1
	shortcuts.custom_minimum_size=Vector2(maxf(size.x,count*94-10),84)
	if not count and loaded:
		var hint:=Panel.new()
		UI.place(shortcuts,hint,Rect2(0,0,size.x,84))
		hint.add_theme_stylebox_override("panel",UI.box(MINT,Color.TRANSPARENT,16))
		UI.mark(hint,"logo",17,20,44,SEA)
		UI.text(hint,Rect2(76,0,size.x-94,84),"Tap a heart to pin a restaurant here.",20,INK,670)

func _list() -> void:
	_clear(rows)
	var filter:=search.text.strip_edges()
	var columns:=2 if size.x>=940 else 1
	var width:=floorf((size.x-18.-(columns-1)*16.)/columns)
	var count:=0
	for venue in venues:
		if filter and (venue.name+" "+venue.address).findn(filter)<0:continue
		var x:float=(count%columns)*(width+16.)
		var y:float=floorf(float(count)/columns)*100.
		var row:=_button(rows,Rect2(x,y,width-79,90),"",_go.bind(venue))
		row.tooltip_text=venue.name+"  ·  "+venue.address
		_icon(row,Rect2(13,13,64,64),venue)
		UI.text(row,Rect2(90,8,width-218,38),venue.name,23,INK,830)
		UI.text(row,Rect2(90,45,width-218,33),venue.address,18,SEA,620)
		UI.mark(row,"locate",width-120,31,28,SEA).mouse_filter=MOUSE_FILTER_IGNORE
		var pin:=_button(rows,Rect2(x+width-71,y,71,90),"",_request.bind(venue),venue.favorite)
		pin.tooltip_text=("Remove from favorites" if venue.favorite else "Add to favorites")+"  ·  "+venue.name
		var heart:=Logo.new()
		UI.place(pin,heart,Rect2(19,28,33,33))
		heart.display("",[Logo.layer("heart","ffdb9a" if venue.favorite else "597570",50,50,96,96)])
		count+=1
	rows.custom_minimum_size=Vector2(size.x-18,maxf(72.,ceilf(float(count)/columns)*100.-10.))
	if not count and loaded:
		UI.text(rows,Rect2(0,0,size.x-18,72),"No matching restaurants." if filter else "No restaurants in this district.",20,INK,710,HORIZONTAL_ALIGNMENT_CENTER)
	host.phone.refresh()
