extends Panel
## Draft changes stay local until the player saves the service menu.
const UI=preload("res://scripts/atlas_ui.gd")
const Target=preload("res://scripts/recipe_target.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const PALE:=Color("e4f4f7")
const MINT:=Color("dbf7eb")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const GROUPS:={"main":"Main","drink":"Drink","side":"Side","starter":"Starter","dessert":"Dessert"}
var editor
var slot: String
var recipe: Dictionary
var cents: int
var meal_base: int
var slots: Dictionary={}
var matches: Dictionary={}
var slot_list: ScrollContainer
var recipe_list: ScrollContainer
var search: LineEdit
var title: Label
var course: Label
var details: Label
var method: Label
var price: LineEdit
var price_box: Control
var total: Label
var tip: Label
var suggested: Button
var accept: Button
var status: Label
var art: TextureRect

func setup(host,initial: String) -> void:
	editor=host
	meal_base=editor.base_price()
	UI.place(host,self,Rect2(123,46,1354,808))
	add_theme_stylebox_override("panel",UI.box(Color("fcfeff"),Color.TRANSPARENT,42))
	UI.back_button(self,Rect2(44,24,183,49),editor._end_prices,"Back to menu")
	UI.text(self,Rect2(252,14,720,65),"Recipes & prices",38,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(self,Rect2(46,77,1080,34),"Choose an item to reprice or replace, or add another entrée.",18,MID,640)
	UI.text(self,Rect2(46,129,190,40),"On your menu",23,INK,840)
	var add:=UI.button(self,Rect2(232,128,167,41),"+ Add entrée",_choose_slot.bind(""),17)
	UI.skin(add,SEA,SEA,Color("078b95"),20)
	add.disabled=editor.mains.size()>=editor.MAX_MAINS
	UI.text(self,Rect2(451,129,350,40),"Choose a recipe",23,INK,840)
	slot_list=_scroll(Rect2(44,181,380,576))
	var n:=0
	for kind in GROUPS:
		var entries:Array=[]
		for data in editor.catalog.values():
			if data.kind!=kind or (not data.original and not editor.options.has(data.id)):continue
			entries.append(data.id)
		if kind=="drink":
			for entry in editor.drinks:
				if entry.begins_with("tap-"):entries.append(entry)
		for id in entries:
			var item: Dictionary=editor.item_for(id)
			var b:=UI.button(slot_list.get_child(0),Rect2(0,70*n,356,64),"",_choose_slot.bind(id))
			slots[id]=b
			var summary:String=str(GROUPS[kind])+"   ·   "+(editor.money(editor.charge(id)+(meal_base if kind=="main" else 0)) if kind!="side" else "Included")
			if not editor.is_enabled(id):summary+="   ·   Off"
			UI.text(b,Rect2(16,4,330,29),item.label,18,INK,780)
			UI.text(b,Rect2(16,32,330,25),summary,15,MID,650)
			n+=1
	slot_list.get_child(0).custom_minimum_size=Vector2(356,70*n)
	search=_field(Rect2(451,181,391,49),"Search recipes")
	search.text_changed.connect(func(_value:String):_filter())
	recipe_list=_scroll(Rect2(448,245,400,512))
	var right:=Panel.new()
	right.add_theme_stylebox_override("panel",UI.box(Color("edf8f7"),Color("d2edeb"),27))
	UI.place(self,right,Rect2(870,132,440,626))
	course=UI.text(right,Rect2(26,18,240,34),"",17,SEA,800)
	title=UI.text(right,Rect2(26,51,277,72),"",25,INK,870)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	art=TextureRect.new()
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UI.place(right,art,Rect2(304,24,116,98))
	details=UI.text(right,Rect2(26,131,390,35),"",18,INK,710)
	method=UI.text(right,Rect2(26,171,391,65),"",17,MID,620)
	method.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.block(right,Rect2(26,240,388,2),Color("c4e1e0"))
	tip=UI.text(right,Rect2(26,256,392,31),"",18,INK,780)
	price_box=Control.new()
	UI.place(right,price_box,Rect2(25,302,392,118))
	price=_field(Rect2(89,0,147,54),"0.00",price_box)
	price.alignment=CENTER
	price.max_length=7
	price.select_all_on_focus=true
	price.text_changed.connect(func(_value: String):_typed())
	price.text_submitted.connect(func(_value: String):_apply())
	for nudge in [-1,1]:
		var b:=UI.button(price_box,Rect2(0 if nudge<0 else 248,0,78,54),"−$1" if nudge<0 else "+$1",_step.bind(nudge*100),18)
		UI.skin(b,INK,INK,Color("276485"),23)
	suggested=UI.button(price_box,Rect2(0,64,326,40),"",_suggest,16)
	UI.skin(suggested,Color("d0ede8"),Color("d0ede8"),Color("c5e6dd"),19)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		suggested.add_theme_color_override(key,SEA)
	total=UI.text(right,Rect2(26,426,388,48),"",25,INK,840)
	status=UI.text(right,Rect2(26,471,388,64),"",17,MID,620)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	accept=UI.button(right,Rect2(25,550,390,52),"Use in draft",_apply,19)
	UI.skin(accept,SEA,SEA,Color("078b95"),26)
	_choose_slot(initial)
	if initial and slots[initial].position.y>510:slot_list.set_deferred("scroll_vertical",int(slots[initial].position.y)-275)

func _field(rect:Rect2,prompt:String,parent:Control=self) -> LineEdit:
	var field:=LineEdit.new()
	field.placeholder_text=prompt
	field.add_theme_font_override("font",UI.font(670))
	field.add_theme_font_size_override("font_size",18)
	field.add_theme_color_override("font_color",INK)
	field.add_theme_color_override("font_placeholder_color",MID)
	field.add_theme_color_override("caret_color",SEA)
	field.add_theme_color_override("selection_color",Color("a1dedb"))
	field.add_theme_color_override("font_selected_color",INK)
	for key in ["normal","focus"]:
		var border:=UI.box(Color.WHITE,SEA if key=="focus" else Color("b0d4db"),17,2)
		border.content_margin_left=15
		border.content_margin_right=15
		field.add_theme_stylebox_override(key,border)
	UI.place(parent,field,rect)
	return field

func _scroll(rect:Rect2) -> ScrollContainer:
	var pane:=ScrollContainer.new()
	UI.place(self,pane,rect)
	pane.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	pane.follow_focus=true
	pane.add_child(Control.new())
	return pane

func _choose_slot(id:String) -> void:
	slot=id
	search.clear()
	if not slot:
		for item in editor.catalog.values():
			if _eligible(item):
				recipe=item
				break
		cents=editor.charge(recipe.id)
	else:
		recipe=editor.item_for(id)
		cents=editor.charge(id)
	accept.text="Add entrée" if not slot else "Use in draft"
	for key in slots:_select(slots[key],key==slot)
	_filter()
	_display()
	if matches.has(recipe.id) and matches[recipe.id].position.y>435:
		recipe_list.set_deferred("scroll_vertical",int(matches[recipe.id].position.y)-210)

func _eligible(item:Dictionary) -> bool:
	if slot.begins_with("tap-"):return item.id==editor.recipe_id(slot)
	if slot and item.kind=="drink" and editor.catalog[slot].kind=="drink" and not item.original:
		return not editor.offered_elsewhere(item.id,slot)
	if item.kind=="main" and editor.offered_elsewhere(item.id,slot):return false
	if not slot or (editor.options.has(slot) and not editor.catalog[slot].original):
		return item.kind=="main" and not item.original
	return item.base==slot

func _filter() -> void:
	var container:Control=recipe_list.get_child(0)
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	matches.clear()
	var query:=search.text.strip_edges().to_lower()
	for item in editor.catalog.values():
		if not _eligible(item) or (not query.is_empty() and not (item.label+" "+item.family).to_lower().contains(query)):continue
		var b:=UI.button(container,Rect2(0,73*matches.size(),374,67),"",_choose_item.bind(item))
		matches[item.id]=b
		var icon:=TextureRect.new()
		icon.texture=editor.image_for(item.id)
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,icon,Rect2(8,5,65,56))
		UI.text(b,Rect2(78,4,288,31),item.label,17,INK,810)
		var label_text:String=item.family
		if item.kind!="side":label_text+="   ·   "+("+" if item.kind=="main" else "")+editor.money(item.priceCents)
		UI.text(b,Rect2(78,32,288,29),label_text,16,MID,640)
		_select(b,recipe.id==item.id)
	if matches.is_empty():UI.text(container,Rect2(4,4,370,47),"No matching recipe here.",18,MID,680,CENTER)
	container.custom_minimum_size=Vector2(374,maxi(73,73*matches.size()))
	recipe_list.scroll_vertical=0

func _select(button: Button,selected:bool) -> void:
	UI.skin(button,MINT if selected else PALE,SEA if selected else PALE,Color("caefea"),17)
	button.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,17,2))

func _choose_item(item:Dictionary) -> void:
	if recipe.id==item.id:return
	recipe=item
	cents=editor.charge(recipe.id) if not slot else (editor.charge(slot) if editor.item_for(slot).id==recipe.id else int(item.priceCents))
	for key in matches:_select(matches[key],key==recipe.id)
	_display()

func _display() -> void:
	title.text=recipe.label
	course.text=GROUPS[recipe.kind]+"   ·   "+recipe.family
	art.texture=editor.image_for(recipe.id)
	details.text="Ingredient estimate   "+editor.money(recipe.ingredientCents)
	tip.text="Price in dollars"
	method.text=""
	match recipe.kind:
		"main":
			tip.text="Extra above the "+editor.money(meal_base)+" base"
			var stages:=PackedStringArray()
			for seconds in recipe.stageSeconds:stages.append(Target.cook_time(seconds))
			method.text="Heat stages   "+"   →   ".join(stages)+"\nOne side is included."
		"drink":
			var parts:=PackedStringArray()
			for part in recipe.mix:parts.append("%d ml %s"%[part.ml,part.label])
			method.text="   ·   ".join(parts)
		"side":
			tip.text="Included with the main"
			method.text="Guests choose one of the available sides."
		_:
			method.text="Optional course charged when ordered."
	price_box.visible=recipe.kind!="side"
	suggested.text="Use suggested "+editor.money(recipe.priceCents)
	_show_price()

func _show_price() -> void:
	price.text="%.2f"%(cents/100.)
	_typed()

func _typed() -> void:
	var entry:=price.text.strip_edges()
	var decimal:=entry.find(".")
	var valid:=entry.is_valid_float() and entry.findn("e")==-1 and entry.to_float()>=0 and entry.to_float()<=60 and (decimal<0 or decimal>=entry.length()-3)
	accept.disabled=not valid
	status.add_theme_color_override("font_color",MID if valid else Color("ad3d24"))
	if not valid:
		status.text="Enter $0.00 to $60.00 with up to two decimal places."
		total.text=""
		return
	if recipe.kind=="drink" and slot in editor.drinks:
		if editor.offered_elsewhere(recipe.id,slot) or not editor.can_stock(slot,recipe.id):
			accept.disabled=true
			status.add_theme_color_override("font_color",Color("ad3d24"))
			status.text="This drink is already stocked." if editor.offered_elsewhere(recipe.id,slot) else "All lines are full. Free a line in Soft drinks or upgrade the equipment."
			total.text=""
			return
	cents=roundi(entry.to_float()*100)
	total.text="Guest pays   "+editor.money(cents+(meal_base if recipe.kind=="main" else 0)) if recipe.kind!="side" else "No extra charge"
	status.text="Save the menu to apply this to new tables." if not slot or editor.is_enabled(slot) else "This item is off. Turn it on in the menu before saving to offer it."
	if slot.begins_with("tap-"):status.text="Change the flavor selection in Soft drinks."

func _step(amount: int) -> void:
	cents=clampi(cents+amount,0,6000)
	_show_price()

func _suggest() -> void:
	cents=recipe.priceCents
	_show_price()

func _apply() -> void:
	if accept.disabled:return
	editor._use_recipe(slot,recipe,cents)
