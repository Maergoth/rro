extends VBoxContainer
## One paper menu throughout the visit. Only the server advances service.
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/menu_art.gd")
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
const TITLES={"drink":"Drinks","starter":"Starters","main":"Entrées","dessert":"Desserts","bill":"Your check"}
var game
var pending:=""
var party_id:=""
var visit:Dictionary={}
var page:="drink"
var chosen:Dictionary={}
var side:Dictionary={}
var temp:=""
var extras:Array=[]
var sides:Array=[]
var textures:Dictionary={}
var fingerprint:=0
var scroll:ScrollContainer
var paper:VBoxContainer
var warning:=""
var can_finish:=false
var submit:Button
var banner:Label
var previous_revision:=-1

func setup(host) -> void:
	game=host
	name="DiningMenu"
	get_parent().add_theme_stylebox_override("panel",UI.box(PAPER,LINE,14))
	add_theme_constant_override("separation",0)
	refresh()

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

func _art(parent:Control,id:String,width:int) -> void:
	if not Art.LOOKUP.has(id):return
	var index:int=Art.LOOKUP[id]
	if not textures.has(index):
		var image:=Image.new()
		if image.load_svg_from_string(Art.ICONS[index],2.)!=OK:return
		textures[index]=ImageTexture.create_from_image(image)
	var picture:=TextureRect.new()
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture=textures[index]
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

func _can_order(course:String) -> bool:
	return visit.stage==course or (course=="drink" and visit.stage in ["starter","main","eating","dessert","check"])

func _status() -> String:
	if warning:return warning
	if pending:return "One moment…"
	match visit.stage:
		"seating":return "The host is getting your table ready."
		"drink":return "Welcome. What can I get you to drink?"
		"starter":return "Would you like something to start?"
		"main":return "What would you like for your main course?"
		"eating":return "Enjoy your meal."
		"dessert":return "Do you have room for dessert?"
		"check":return "Anything else before the check?"
		"paid":return "Thank you for dining with us."
		"closed":return "Service has ended."
	if visit.lines:
		var last:Dictionary=visit.lines.back()
		if last.delivered:
			if last.course=="main" and visit.size>1 and not visit.get("checkRequested",false):return "Your server is looking after the table."
			return "Your server is on the way."
		return "Your drink is on order." if last.course=="drink" else "Your order is with the kitchen."
	return "Your server is on the way."

func _open(section:String) -> void:
	page=section
	chosen={}
	warning=""
	_draw_page()

func _pick(item:Dictionary) -> void:
	chosen=item
	side=_find(item.defaultSide)
	temp=item.defaultTemperature
	extras=[]
	sides=[]
	warning=""
	_draw_page()

func _picture_row(parent:Control,item:Dictionary,desc:String,price:String,width:int) -> void:
	var row:=_row(parent,12)
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_art(row,item.id,width)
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
	for item in visit.menu:
		if item.course!=page:continue
		var out:bool=item.id in visit.soldOut
		var b:=_button(paper,"",_pick.bind(item))
		b.name="Dish_"+item.id
		b.custom_minimum_size.y=92
		b.disabled=out
		UI.skin(b,PAPER,Color.TRANSPARENT,PALE,9)
		var pad:=_margin(b,7,3)
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_picture_row(pad,item,item.description,"Sold out" if out else _price(item.priceCents) if item.priceCents else "Free",80)
		_rule(paper)

func _pick_side(item:Dictionary) -> void:
	side=item
	sides=[]
	_draw_page(true)

func _toggle(item:Dictionary,selection:Array,key:String) -> void:
	if key in selection:selection.erase(key)
	elif item.maxModifiers==1:selection.assign([key])
	elif selection.size()<item.maxModifiers:selection.append(key)
	_draw_page(true)

func _mods(item:Dictionary,selection:Array) -> void:
	if not item or not item.modifiers or not item.maxModifiers:return
	_text(paper,"Extras   ·   Choose up to %d"%item.maxModifiers,16,MID)
	var flow:=HFlowContainer.new()
	paper.add_child(flow)
	for key in item.modifiers:
		var b:=_button(flow,"  "+str(item.modifierLabels[key])+"  ",_toggle.bind(item,selection,key),key in selection,15)
		b.name=("SideExtra_" if item.course=="side" else "Extra_")+key
		b.disabled=key not in selection and item.maxModifiers>1 and selection.size()>=item.maxModifiers

func _options() -> void:
	_picture_row(paper,chosen,chosen.description,_price(chosen.priceCents),104)
	_rule(paper)
	if chosen.temperatures.size()>1:
		_text(paper,"How would you like it?",18)
		var flow:=HFlowContainer.new()
		paper.add_child(flow)
		for key in chosen.temperatures:
			var pick:=func(value:String):
				temp=value
				_draw_page(true)
			var b:=_button(flow,"  "+str(chosen.temperatureLabels[key])+"  ",pick.bind(key),key==temp,15)
			b.name="Temp_"+key
	_mods(chosen,extras)
	if chosen.course=="main":
		_text(paper,"Choose a side",18)
		var grid:=GridContainer.new()
		grid.columns=2
		paper.add_child(grid)
		for item in visit.menu:
			if item.course!="side":continue
			var b:=_button(grid,item.label,_pick_side.bind(item),side.get("id")==item.id,16)
			b.name="Side_"+item.id
			b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			b.custom_minimum_size.y=48
		_mods(side,sides)

func _receipt() -> void:
	if not visit.lines:
		_text(paper,"Nothing ordered yet.",19,MID,CENTER)
	for line in visit.lines:
		var options:Array=[]
		if line.temperatureLabel:options.append(line.temperatureLabel)
		if line.sideLabel:options.append(line.sideLabel)
		options.append_array(line.modifierLabels)
		options.append_array(line.sideModifierLabels)
		if not line.delivered:options.append("Refunded" if line.get("refunded",false) else "Ordered")
		_picture_row(paper,line," · ".join(options),"—" if line.get("refunded",false) else _price(line.priceCents),66)
		_rule(paper)
	if visit.lines:
		var row:=_row(paper)
		_text(row,"Your total" if visit.size==1 else "Your share",22,INK,HORIZONTAL_ALIGNMENT_LEFT,680,true)
		_text(row,_price(visit.total),22,INK,RIGHT,780)
		if visit.size>1:_text(paper,"Your companions order and pay for themselves.",15,MID)

func _send(payload:Dictionary) -> void:
	if pending:return
	payload.partyId=party_id
	payload.revision=visit.revision
	pending=game.realtime.send_command("guest.course",game.current_shift_id,payload)
	if not pending:warning="Still connecting. Please try again."
	else:warning=""
	_draw_page(true)

func _order() -> void:
	if not chosen:return
	_send({"course":chosen.course,"id":chosen.id,"temperature":temp,"side":side.get("id",""),"modifiers":extras,"sideModifiers":sides})

func _actions(foot:Control) -> void:
	var stage:String=visit.stage
	if stage in ["paid","closed"]:return
	if pending:return
	if chosen:
		var row:=_row(foot)
		_button(row,"Back",_open.bind(page))
		if _can_order(page):
			var afford:bool=visit.balance>=chosen.priceCents
			submit=_button(row,("Order   "+_price(chosen.priceCents) if chosen.priceCents else "Order") if afford else "Over budget",_order,true)
			submit.name="PlaceOrder"
			submit.disabled=not afford or chosen.id in visit.soldOut
		return
	if stage in ["drink","starter","main","dessert"] and page!=stage:
		_button(foot,"Choose from "+str(TITLES[stage]),_open.bind(stage),true)
	elif stage=="starter":
		_button(foot,"Skip to entrées",_send.bind({"skip":true})).name="SkipStarter"
	elif stage=="main" or stage=="dessert" or stage=="check":
		_button(foot,"Ask for the check",_send.bind({"course":"check"}),stage=="check").name="AskCheck"
	elif stage=="eating" and can_finish:
		_button(foot,"Finished eating",_send.bind({"course":"finished"}),true).name="FinishMeal"

func _draw_page(keep_scroll:=false) -> void:
	var before:=scroll.scroll_vertical if keep_scroll and is_instance_valid(scroll) else 0
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var head:=_stack(_margin(self,24,12),3)
	var meta:="PARTY OF %d"%visit.size
	if visit.stage!="seating":meta=str(visit.tableLabel).to_upper()+"     /     "+meta
	_text(head,meta,14,RUST,CENTER,780)
	_text(head,TITLES[page],36,INK,CENTER,680,true)
	var tabs:=_row(head,4)
	for key in TITLES:
		if key=="bill" or not _has(key):continue
		var b:=_button(tabs,TITLES[key],_open.bind(key),key==page,16)
		b.name="Page_"+key
	_rule(self)
	var service:=PanelContainer.new()
	service.add_theme_stylebox_override("panel",UI.box(PALE,Color.TRANSPARENT,0))
	add_child(service)
	banner=_text(_margin(service,18,10),_status(),17,RUST if warning else INK,CENTER,680)
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var pad:=_margin(scroll,22,8)
	pad.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	paper=_stack(pad,8)
	if page=="bill":_receipt()
	elif chosen:_options()
	else:_items()
	if before:scroll.set_deferred("scroll_vertical",before)
	_rule(self)
	var foot:=_stack(_margin(self,22,13),9)
	_actions(foot)
	var row:=_row(foot)
	var bill:=_button(row,"My check    "+_price(visit.total),_open.bind("bill"),page=="bill",16)
	bill.name="ViewCheck"
	_text(row,"Wallet   "+_price(visit.balance),16,MID,RIGHT)

func refresh() -> void:
	var v:Dictionary=game.latest_snapshot.get("visit",{})
	if not v:return
	var can_clear:bool=v.get("canFinish",false)
	var key:=hash([v.revision,v.balance,v.soldOut,can_clear,v.tableLabel])
	if key==fingerprint:return
	fingerprint=key
	can_finish=can_clear
	visit=v
	party_id=visit.partyId
	if previous_revision!=int(v.revision):
		previous_revision=int(v.revision)
		page=v.stage if v.stage in ["drink","starter","main","dessert"] else "drink" if v.stage=="seating" else "bill"
		chosen={}
		warning=""
	_draw_page()

func failed(reason:="") -> void:
	pending=""
	warning=reason if reason else "Couldn’t place your order. Please try again."
	if visit:_draw_page(true)

func acknowledge(id:String,_data:Dictionary) -> void:
	if pending!=id:return
	pending=""
	warning=""
	if visit:_draw_page(true)
