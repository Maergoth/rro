extends "res://scripts/dining_book.gd"
## Shared printing and navigation. A copy at the host stand has no party,
## check, order deadline or connection to guest actions.
const UI=preload("res://scripts/atlas_ui.gd")
const Picture=preload("res://scripts/menu_picture.gd")
const PAPER=Color("fff9ec")
const INK=Color("203f38")
const MID=Color("586657")
const GOLD=Color("edd29d")
const GREEN=Color("12574a")
const RUST=Color("994222")
const PALE=Color("f4ecd8")
const LINE=Color("ddcfb0")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT=HORIZONTAL_ALIGNMENT_RIGHT
const TITLES={"drink":"Drinks","starter":"Starters","main":"Entrées","side":"Sides","dessert":"Desserts","bill":"Your check"}
var courses:=["drink","starter","main","dessert"]
var visit:Dictionary={}
var page:="drink"
var chosen:Dictionary={}
var scroll:ScrollContainer
var paper:VBoxContainer
const PER_LEAF:=4
var spreads:Array=[]
var spread:=0
var venue:=""

func _text(parent:Control,caption:String,pt:int,tint:Color=INK,align:=HORIZONTAL_ALIGNMENT_LEFT,weight:=620,display:=false) -> Label:
	var line:=Label.new()
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.text=caption
	line.add_theme_font_override("font",UI.font(weight,display))
	line.add_theme_font_size_override("font_size",pt)
	line.add_theme_color_override("font_color",tint)
	line.horizontal_alignment=align
	line.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(line)
	return line

func _row(parent:Control,gap:=6) -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",gap)
	parent.add_child(row)
	return row

func _margin(parent:Control,x:int,y:int) -> MarginContainer:
	var margin:=MarginContainer.new()
	for key in ["margin_left","margin_right"]:margin.add_theme_constant_override(key,x)
	for key in ["margin_top","margin_bottom"]:margin.add_theme_constant_override(key,y)
	parent.add_child(margin)
	return margin

func _stack(parent:Control,gap:=6) -> VBoxContainer:
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func _rule(parent:Control) -> void:
	var bar:=ColorRect.new()
	bar.color=LINE
	bar.custom_minimum_size.y=1
	parent.add_child(bar)

func _button(parent:Control,caption:String,action:Callable,active:=false,pt:=17) -> Button:
	var b:=Button.new()
	b.text=caption
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",UI.font(720))
	b.add_theme_font_size_override("font_size",pt)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,PAPER if active else GREEN)
	b.add_theme_color_override("font_disabled_color",MID)
	b.custom_minimum_size=Vector2(0,39)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	UI.skin(b,GREEN if active else PAPER,GREEN if active else LINE,Color("226b58") if active else PALE,9)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,RUST,9,2))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _price(cents:int) -> String:
	return "$%d"%int(cents/100.) if cents%100==0 else "$%.2f"%(cents/100.)

func _art(parent:Control,id:String,width:int,toppings:Array=[],temperature:="") -> void:
	var picture:=Picture.new(id,toppings,temperature)
	picture.name="DishArt"
	picture.custom_minimum_size=Vector2(width,width*.83)
	parent.add_child(picture)

func _find(id:String) -> Dictionary:
	for item in visit.menu:
		if item.id==id:return item
	return {}

func _has(course:String) -> bool:
	for item in visit.menu:
		if item.course==course:return true
	return false

func _title(course:String) -> String:
	return TITLES[course]

func _turn(section:String,index:int) -> void:
	flip(index-spread)
	spread=index
	page=section
	chosen={}
	_draw_page()

func _open(section:String) -> void:
	if not available:return
	if section!=page:
		for i in spreads.size():
			if spreads[i].course==section:
				_turn(section,i)
				return
	_turn(section,spread)

func step_page(step:int) -> void:
	if not available:return
	var next:=spread+step
	if next>=0 and next<spreads.size():_turn(spreads[next].course,next)

func _paginate() -> void:
	spreads.clear()
	for course in courses:
		for item in visit.menu:
			if item.course!=course:continue
			if not spreads or spreads.back().course!=course or spreads.back().items.size()>=PER_LEAF:
				spreads.append({"course":course,"items":[]})
			spreads.back().items.append(item)
	if not spreads:spreads.append({"course":"drink","items":[]})

func _can_pick(_item:Dictionary) -> bool:
	return true

func _pick(item:Dictionary) -> void:
	if not available or not _can_pick(item):return
	chosen=item
	_draw_page()

func _picture_row(parent:Control,item:Dictionary,desc:String,price:String,width:int,toppings:Array=[],temperature:="") -> void:
	var row:=_row(parent,12)
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_art(row,item.id,width,toppings,temperature if temperature else item.get("defaultTemperature",""))
	var text:=_stack(row,3)
	text.mouse_filter=Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text.alignment=BoxContainer.ALIGNMENT_CENTER
	_text(text,item.label,21,INK,HORIZONTAL_ALIGNMENT_LEFT,680,true)
	if desc:_text(text,desc,15,MID)
	var amount:=_text(row,price,18,RUST,RIGHT,770)
	amount.size_flags_horizontal=Control.SIZE_SHRINK_END
	amount.autowrap_mode=TextServer.AUTOWRAP_OFF

func _items() -> void:
	for item in spreads[spread].items:
		var out:bool=item.id in visit.soldOut
		var b:=_button(paper,"",_pick.bind(item))
		b.name="Dish_"+item.id
		b.custom_minimum_size.y=107
		b.disabled=not _can_pick(item)
		UI.skin(b,PALE if chosen.get("id")==item.id else PAPER,Color.TRANSPARENT,PALE,9)
		var pad:=_margin(b,7,3)
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_picture_row(pad,item,item.description,"Sold out" if out else _price(item.priceCents) if item.priceCents else "Included" if item.course=="side" else "Free",104)
		_rule(paper)

func _portion_cost(item:Dictionary,key:String) -> int:
	return int(item.get("modifierPrices",{}).get(key,0))

func _draw_page(_keep_scroll:=false) -> void:
	for sheet in sheets:
		for old in sheet.get_children():
			sheet.remove_child(old)
			old.queue_free()
	var left:VBoxContainer=sheets[0]
	var brand:=_text(left,venue.to_upper(),17,RUST,CENTER,780)
	brand.add_theme_font_override("font",UI.font(720,false,2))
	_rule(left)
	_text(left,_title(spreads[spread].course),40,INK,CENTER,690,true)
	var tabs:=_row(left,4)
	for key in courses:
		if not _has(key):continue
		var b:=_button(tabs,_title(key),_open.bind(key),key==spreads[spread].course,16 if courses.size()>4 else 17)
		b.name="Page_"+key
	paper=_stack(left,6)
	paper.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_items()
	var footer:=_row(left,8)
	var prev:=_button(footer,"‹   Previous",step_page.bind(-1))
	prev.name="PreviousPage"
	prev.disabled=spread==0
	_text(footer,"%d   /   %d"%[spread+1,spreads.size()],17,MID,CENTER)
	var next:=_button(footer,"Next   ›",step_page.bind(1))
	next.name="NextPage"
	next.disabled=spread==spreads.size()-1
