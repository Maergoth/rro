extends Control
## The owner, manager or chef edits a draft. New parties get the saved menu.
const UI = preload("res://scripts/atlas_ui.gd")
const Target = preload("res://scripts/recipe_target.gd")
const Picture=preload("res://scripts/menu_picture.gd")
const Art=preload("res://scripts/menu_art.gd")
const PriceBook=preload("res://scripts/menu_prices.gd")
const DressingBook=preload("res://scripts/menu_dressings.gd")
const SoftBook=preload("res://scripts/menu_soft_drinks.gd")
const TargetBook=preload("res://scripts/menu_targets.gd")
const INK := Color("103e5d")
const SEA := Color("007c84")
const MID := Color("45657b")
const PALE := Color("e4f4f7")
const MINT := Color("dbf7eb")
const DRINKS:={"soda":"Plain soda","lime":"Lime soda","orange":"Orange fizz","berry":"Berry cooler","sunset":"Sunset cocktail"}
const MAINS:={"house":"House burger","special":"Butter-basted steak","tasting":"Onion steak duo"}
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const MAX_MAINS:=18
const PAGE_SIZE:=3

var game
var restaurant_id: String
var mains: Array = []
var drinks: Array = []
var sides: Array = []
var side_cards: Dictionary = {}
var starters: Array = []
var desserts: Array = []
var extras: Dictionary = {}
var bar: Dictionary = {}
var bulk := false
var sending := false
var options: Dictionary = {}
var main_page:=0
var main_count:Label
var main_range:Label
var previous_mains:Button
var next_mains:Button
var add_main:Button
var main_target:=0
var doubles: Button
var note: Label
var save: Button
var cancel: Button
var stock_button: Button
var stock_window
var card: Panel
var pricing: String
var plans: Dictionary={}
var forecast: Dictionary={}
var crowd: Label
var revision:=0
var pending:=false
var price_book
var edit_button:Button
var dressing_button:Button
var dressing_book
var soft_button:Button
var soft_book
var soft_ids:Array=[]
var soft_capacity:=0
var fountain_capacity:=0
var gun_capacity:=0
var starter_pours:=false
var idle_drinks:=0
var drink_order:Array=[]
var target_book
var target_button:Button
var daily_sales:Dictionary={}
var dressings:Array=[]
var dressing_choices:Array=[]
var dressing_cost:=0
var recipe_cost:=0
var included_recipes:=0
var included_dressings:=0
var effects:Dictionary={}
var catalog:Dictionary={}
var prices:Dictionary={}
var variations:Dictionary={}
var current_slot:="house"
var base_cents:=0
var covers:=24
var guest_count:Label
var volume:HSlider
var costs:Dictionary={}
var break_even:Label
const PRICE_EFFECT={
	"value":"−$2 per guest · +15% draw",
	"standard":"Regional price plus extras",
	"premium":"+$3 per guest · lower reach",
}
const STRATEGY={
	"value":"Save guests $2 each and boost your draw by 15%.",
	"standard":"Charge the regional base price plus any extras.",
	"premium":"Add $3 per guest. Some groups may choose a rival.",
}

func setup(host, id: String, menu: Dictionary) -> void:
	game = host
	restaurant_id = id
	mains = menu.mains.duplicate()
	drinks = menu.drinks.duplicate()
	soft_ids=menu.get("softDrinkIds",[])
	soft_capacity=int(menu.get("softDrinkCapacity",0))
	fountain_capacity=int(menu.get("fountainCapacity",0))
	gun_capacity=int(menu.get("gunCapacity",0))
	starter_pours=menu.get("starterSoftDrinks",false)
	idle_drinks=menu.get("inactiveDrinks",[]).size()
	sides = menu.get("sides",[]).duplicate()
	starters = menu.get("starters",[]).duplicate()
	desserts = menu.get("desserts",[]).duplicate()
	daily_sales = menu.get("dailySales",{}).duplicate()
	bulk = menu.bulk
	pricing=menu.pricing
	prices=menu.get("prices",{}).duplicate()
	dressings=menu.get("dressings",[]).duplicate()
	dressing_choices=menu.get("dressingChoices",[])
	dressing_cost=int(menu.get("dressingUpkeepCents",0))
	recipe_cost=int(menu.get("extraRecipeCents",0))
	included_recipes=int(menu.get("includedRecipes",0))
	included_dressings=int(menu.get("includedDressings",0))
	variations=menu.get("variations",{}).duplicate()
	for recipe in menu.get("catalog",[]):catalog[recipe.id]=recipe
	base_cents=menu.get("baseCents",0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UI.block(self, Rect2(0, 0, 1600, 900), Color("082a49af"))
	card = Panel.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("fcfeff"), Color.TRANSPARENT, 42))
	UI.place(self, card, Rect2(123, 46, 1354, 808))
	cancel=UI.back_button(card,Rect2(42,17,120,50),close)
	cancel.tooltip_text="Leave without publishing this menu draft."
	UI.mark(card, "chef", 185, 15, 55, SEA)
	UI.text(card, Rect2(255, 9, 282, 65), "Service menu", 39, INK, 860, HORIZONTAL_ALIGNMENT_LEFT, true)
	dressing_button=UI.button(card,Rect2(556,17,158,50),"Dressings",_open_dressings,17)
	dressing_button.name="Dressings"
	dressing_button.visible=not dressing_choices.is_empty()
	UI.skin(dressing_button,SEA,SEA,Color("078b95"),25)
	edit_button=UI.button(card,Rect2(726,17,181,50),"Recipes & prices",_open_prices,17)
	UI.primary(edit_button)
	edit_button.visible=not catalog.is_empty()
	target_button=UI.button(card,Rect2(919,17,178,50),"Daily sales",_open_targets,18)
	target_button.tooltip_text="Set expected daily sales for each dish to guide kitchen prep."
	UI.skin(target_button,SEA,SEA,Color("078b95"),25)
	stock_button = UI.button(card, Rect2(1109,17,201,50), "      Kitchen stock", _stock, 17)
	UI.skin(stock_button,SEA,SEA,Color("078b95"),25)
	UI.mark(stock_button,"cart",21,12,26,Color.WHITE)
	stock_button.tooltip_text = "Check portions, order stock and track deliveries. Your menu draft stays open."
	main_count=UI.text(card,Rect2(48,74,197,31),"",18,INK,810)
	UI.text(card,Rect2(242,74,314,31),"Select dishes to offer   ·   % of orders",16,MID,620)
	previous_mains=UI.button(card,Rect2(555,74,39,30),"‹",_page.bind(-1),21)
	main_range=UI.text(card,Rect2(596,74,113,30),"",16,MID,750,CENTER)
	next_mains=UI.button(card,Rect2(711,74,39,30),"›",_page.bind(1),21)
	add_main=UI.button(card,Rect2(766,74,178,30),"+ Add entrée",_add_main,16)
	for button in [previous_mains,next_mains,add_main]:UI.skin(button,SEA,SEA,Color("078b95"),15)
	previous_mains.tooltip_text="Previous entrées"
	next_mains.tooltip_text="Next entrées"
	add_main.visible=not catalog.is_empty()
	for item in menu.choices:
		if item.has("targetSeconds"):main_target=int(item.targetSeconds)
		_main_card(item,menu.get("starterTargetSeconds",0))
	if not sides.is_empty():
		UI.text(card,Rect2(49,423,535,26),"Sides   ·   One included with each main",18,INK,770)
	soft_button=UI.button(card,Rect2(640,422,304,28),"",_open_soft_drinks,16)
	soft_button.name="SoftDrinks"
	soft_button.visible=not soft_ids.is_empty()
	soft_button.tooltip_text="Choose cold drinks for the fountain and bar gun."
	UI.skin(soft_button,SEA,SEA,Color("078b95"),14)
	for item in menu.get("sideChoices",[]):
		var b:=UI.button(card,Rect2(48+side_cards.size()*228,451,212,60),"",_toggle_side.bind(item.id))
		side_cards[item.id]=b
		var title:=UI.text(b,Rect2(61,2,112,56),item.label,16,INK,790,CENTER)
		title.name="Status"
		title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		UI.mark(b,"check",177,19,23,SEA).name="Check"
		_editable(b,item.id,Rect2(5,5,53,48))
	if menu.has("starterChoices"):
		UI.text(card,Rect2(49,514,441,27),"Appetizers   ·   Optional",18,INK,770)
		UI.text(card,Rect2(505,514,441,27),"Desserts   ·   Optional",18,INK,770)
	for group in ["starter","dessert"]:
		for item in menu.get(group+"Choices",[]):
			var b:=UI.button(card,Rect2(48+extras.size()*228,543,212,65),"",_toggle_extra.bind(item.id,group))
			extras[item.id]=b
			UI.text(b,Rect2(57,6,129,27),item.label,15,INK,800,CENTER).name="Title"
			UI.text(b,Rect2(57,31,129,27),"+$%d"%int(item.cents/100.),16,SEA,760,CENTER).name="Status"
			UI.mark(b,"check",181,21,22,SEA).name="Check"
			b.tooltip_text=_terms(item)
			_editable(b,item.id,Rect2(5,6,53,51))
			if item.id=="tomato":b.tooltip_text+="\nIncluded with the onion steak duo. Turn off to serve the steak alone."
	# Sort by preparation effort, preserving the server's stable recipe IDs.
	var choices:Array=menu.drinkChoices.filter(func(item):return item.id in DRINKS)
	for choice in choices:drink_order.append(choice.id)
	choices.sort_custom(func(left,right):return left.weight>right.weight)
	for item in choices:
		var b:=UI.button(card,Rect2(48+bar.size()*182,289,168,132),"",_toggle_drink.bind(item.id))
		bar[item.id]=b
		UI.text(b,Rect2(2,63,164,24),item.label,18,INK,830,CENTER).name="Title"
		UI.text(b,Rect2(2,84,164,22),"%d pour%s"%[item.steps,"" if item.steps==1 else "s"],15,MID,670,CENTER).name="Pours"
		_designation(b,item,168,101)
		_editable(b,item.id,Rect2(54,24,60,44))
		b.tooltip_text="%d ml   ·   %s\n%s"%[item.ml,item.note,_terms(item)]
	doubles=UI.button(card,Rect2(48,618,896,50),"",_toggle_bulk)
	UI.mark(doubles,"cook",15,8,34,SEA)
	UI.text(doubles,Rect2(60,7,215,36),"Allow double orders",19,INK,820)
	UI.text(doubles,Rect2(276,7,533,36),"One in five groups who can afford a second plate order one.",16,MID,640)
	var toggle:=UI.text(doubles,Rect2(746,7,126,36),"",20,SEA,830,HORIZONTAL_ALIGNMENT_RIGHT)
	toggle.name="Status"
	note = UI.text(card, Rect2(49, 673, 892, 38), "", 18, MID, 650)
	save = UI.button(card, Rect2(48, 722, 896, 56), "Save menu", _save, 21)
	UI.skin(save, SEA, SEA, Color("078b95"), 28)
	UI.text(card,Rect2(980,83,325,37),"House pricing",24,INK,840)
	crowd=UI.text(card,Rect2(980,119,337,49),"Checking local budgets…",16,MID,660)
	crowd.mouse_filter=Control.MOUSE_FILTER_STOP
	crowd.tooltip_text="Most guests’ spending limits for a main and drink. Better ratings attract bigger spenders."
	for key in STRATEGY:
		var b:=UI.button(card,Rect2(972,178+plans.size()*77,338,70),"",_set_plan.bind(key))
		plans[key]=b
		UI.text(b,Rect2(17,5,142,30),key.capitalize(),20,INK,830)
		UI.text(b,Rect2(145,5,174,30),"",17,SEA,800,HORIZONTAL_ALIGNMENT_RIGHT).name="Reach"
		UI.text(b,Rect2(17,33,312,27),"",16,INK,710).name="Check"
		b.tooltip_text=STRATEGY[key]+"\nReach is the share of local guests who can afford a main and drink."
	var help:=UI.text(card,Rect2(978,405,333,47),"",15,MID,660)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.name="Help"
	guest_count=UI.text(card,Rect2(980,460,328,29),"",18,INK,830)
	volume=HSlider.new()
	volume.min_value=1
	volume.max_value=80
	volume.value=covers
	volume.step=1
	for key in ["slider","grabber_area","grabber_area_highlight"]:
		var track:=UI.box(Color("d5e8ec") if key=="slider" else SEA,Color.TRANSPARENT,5)
		track.content_margin_top=4
		track.content_margin_bottom=4
		volume.add_theme_stylebox_override(key,track)
	var handle:=Image.new()
	handle.load_svg_from_string('<svg width="25" height="25" xmlns="http://www.w3.org/2000/svg"><circle cx="12.5" cy="12.5" r="11" stroke="#103e5d" stroke-width="2.5" fill="#ffca72"/></svg>')
	var thumb:=ImageTexture.create_from_image(handle)
	volume.add_theme_icon_override("grabber",thumb)
	volume.add_theme_icon_override("grabber_highlight",thumb)
	volume.value_changed.connect(_volume_changed)
	volume.tooltip_text="Try a different guest count. This changes only your forecast."
	UI.place(card,volume,Rect2(984,492,314,28))
	var fields:={"revenueCents":"Sales","suppliesCents":"Ingredients","laborCents":"Labor","overheadCents":"Overhead","profitCents":"Est. profit"}
	for key in fields:
		var profit:bool=key=="profitCents"
		var y:=526+33*costs.size()+(11 if profit else 0)
		if profit:UI.block(card,Rect2(980,y-7,326,2),Color("c9e6e6"))
		UI.text(card,Rect2(980,y,164,33),fields[key],21 if profit else 17,INK if profit else MID,810 if profit else 650)
		costs[key]=UI.text(card,Rect2(1140,y,166,33),"",21 if profit else 17,INK,800,HORIZONTAL_ALIGNMENT_RIGHT)
	break_even=UI.text(card,Rect2(980,715,326,58),"",17,MID,670)
	break_even.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if is_instance_valid(game.current_floor):
		game.send_movement(Vector2.ZERO)
		game.current_floor.set_process(false)
	_refresh()

func _main_card(item:Dictionary,starter_time:int) -> void:
	var b:=UI.button(card,Rect2(48,108,288,171),"",_toggle_main.bind(item.id))
	options[item.id]=b
	UI.text(b,Rect2(6,75,276,32),item.label,22,INK,830,CENTER).name="Title"
	var steps:int=item.get("steps",1)
	var method:String={1:"Grill",2:"Grill + baste",3:"3 steps"}.get(steps,"%d steps"%steps)
	var target:=Target.card(item)
	if target:method=target if item.has("secondCourse") else method+"   ·   "+target
	UI.text(b,Rect2(6,106,276,27),method,17,MID,660,CENTER).name="Timing"
	if item.id=="tasting" and starter_time:
		b.set_meta("solo","3 steps   ·   Serve in "+Target.duration(item.targetSeconds))
		b.set_meta("duo","Starter %s · Main %s"%[Target.duration(starter_time),Target.duration(item.targetSeconds)])
	_designation(b,item,288,132)
	b.tooltip_text=item.method+"\n"+_terms(item)
	_editable(b,item.id,Rect2(94,0,100,79))

func _page(delta:int) -> void:
	var pages:=ceili(options.size()/float(PAGE_SIZE))
	main_page=clampi(main_page+delta,0,maxi(0,pages-1))
	var start:=main_page*PAGE_SIZE
	main_count.text="Entrées   ·   %d active"%mains.size()
	main_range.text="%d–%d of %d"%[start+1,mini(start+PAGE_SIZE,options.size()),options.size()]
	for node in [main_range,previous_mains,next_mains]:node.visible=pages>1
	previous_mains.disabled=sending or main_page==0
	next_mains.disabled=sending or main_page>=pages-1
	add_main.disabled=sending or mains.size()>=MAX_MAINS
	add_main.tooltip_text="Up to %d entrées. Turn one off first."%MAX_MAINS if mains.size()>=MAX_MAINS else "Choose another entrée from the recipe book."
	var i:=0
	for button in options.values():
		button.visible=i>=start and i<start+PAGE_SIZE
		button.position.x=48+(i%PAGE_SIZE)*304
		i+=1

func _add_main() -> void:
	if mains.size()>=MAX_MAINS:return
	_open_prices(true)

func offered_elsewhere(id:String,except_slot:String) -> bool:
	var group:=drinks if except_slot in DRINKS or except_slot.begins_with("tap-") else mains
	for key in group:
		if key!=except_slot and recipe_id(key)==id:return true
	return false

func recipe_id(slot:String) -> String:
	return slot.trim_prefix("tap-") if slot.begins_with("tap-") else variations.get(slot,slot)

# Original slots come first in their stable server order, followed by
# individually stocked recipes in the order chosen by the manager.
func soft_lines(selection:Array) -> Dictionary:
	var lines:Dictionary={}
	for slot in drink_order+selection:
		var id:=recipe_id(slot)
		if slot in selection and id in soft_ids:lines[id]=slot
	return lines

func can_stock(slot:String,id:String) -> bool:
	if id not in soft_ids:return true
	var lines:=soft_lines(drinks)
	return slot in lines.values() or lines.size()<soft_capacity

func _terms(item: Dictionary) -> String:
	if not item.cents:return "Included in the base check."
	return "+$%.2f on the check"%(item.cents/100.)

func money(cents:int) -> String:
	return ("−" if cents<0 else "")+"$%.2f"%(absi(cents)/100.)

func item_for(slot:String) -> Dictionary:
	return catalog.get(recipe_id(slot),{})

func image_for(id:String) -> Texture2D:
	var temp=catalog.get(id,{}).get("defaultTemperatureId")
	return Art.texture(id,[],temp if temp else "")

func charge(slot:String) -> int:
	return int(prices.get(slot,item_for(slot).get("priceCents",0)))

func base_price() -> int:
	return base_cents+int({"standard":0,"value":-200,"premium":300}.get(pricing,0))

func is_enabled(slot:String) -> bool:
	return slot in mains or slot in drinks or slot in starters or slot in desserts or slot in sides

func _editable(b:Button,slot:String,rect:Rect2) -> void:
	var image:=Picture.new(variations.get(slot,slot))
	image.name="Art"
	UI.place(b,image,rect)
	if catalog.has(slot):b.gui_input.connect(_context.bind(slot))

func _context(event:InputEvent,slot:String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		current_slot=slot
		_open_prices()

func offers_dressings() -> bool:
	for slot in mains+sides+starters+desserts:
		if item_for(slot).get("offersDressings",false):return true
	return false

func _open_soft_drinks() -> void:
	if sending or is_instance_valid(soft_book) or soft_ids.is_empty():return
	card.hide()
	soft_book=SoftBook.new()
	soft_book.setup(self)

func _end_soft_drinks(apply_changes:=false) -> void:
	if apply_changes:drinks=soft_book.selection.duplicate()
	soft_book.hide()
	soft_book.queue_free()
	soft_book=null
	card.show()
	soft_button.grab_focus()
	if apply_changes:_refresh()

func _open_dressings() -> void:
	if sending or is_instance_valid(dressing_book) or dressing_choices.is_empty():return
	card.hide()
	dressing_book=DressingBook.new()
	dressing_book.setup(self)

func _end_dressings(discard:=true) -> void:
	if discard:dressings=dressing_book.original
	dressing_book.hide()
	dressing_book.queue_free()
	dressing_book=null
	card.show()
	dressing_button.grab_focus()
	if discard:_refresh()

func _open_prices(adding:=false) -> void:
	if sending or is_instance_valid(stock_window) or is_instance_valid(price_book) or catalog.is_empty():return
	card.hide()
	price_book=PriceBook.new()
	price_book.setup(self,"" if adding else current_slot)

func _open_targets() -> void:
	if sending or is_instance_valid(target_book):return
	card.hide()
	target_book=TargetBook.new()
	target_book.setup(self)

func _end_targets(apply_changes:=false) -> void:
	if apply_changes:
		for slot in target_book.fields:
			daily_sales[slot]=int(target_book.fields[slot].text)
	target_book.hide()
	target_book.queue_free()
	target_book=null
	card.show()
	target_button.grab_focus()
	if apply_changes:_refresh()

func _end_prices() -> void:
	if not is_instance_valid(price_book):return
	price_book.hide()
	price_book.queue_free()
	price_book=null
	card.show()
	edit_button.grab_focus()

func _use_recipe(slot:String,recipe:Dictionary,cents:int) -> void:
	# Extra dishes keep their own catalog IDs, prices and prep targets.
	if recipe.kind=="main" and not slot in MAINS:
		if slot!=recipe.id:
			var active:=slot.is_empty() or slot in mains
			if slot:
				mains.erase(slot)
				options[slot].queue_free()
				options.erase(slot)
			slot=recipe.id
			if not options.has(slot):
				var steps:int=recipe.stageSeconds.size()
				_main_card({"id":slot,"label":recipe.label,"method":recipe.label,"steps":steps,
					"cents":cents,"difficulty":["Easy","Standard","Expert"][clampi(steps-1,0,2)],
					"targetSeconds":main_target},0)
			if active and not slot in mains:mains.append(slot)
	elif recipe.original or slot.begins_with("tap-"):variations.erase(slot)
	else:variations[slot]=recipe.id
	current_slot=slot
	if slot in options:main_page=floori(options.keys().find(slot)/float(PAGE_SIZE))
	if recipe.kind=="side" or cents==int(recipe.priceCents):prices.erase(slot)
	else:prices[slot]=cents
	_end_prices()
	_refresh()

func _recipes() -> void:
	for section in [options,bar,side_cards,extras]:
		for slot in section:
			var b:Button=section[slot]
			var recipe:=item_for(slot)
			if recipe.is_empty():continue
			var cents:=charge(slot)
			var image=b.get_node("Art")
			if image.dish!=recipe.id:
				image.set_serving(recipe.id,[],recipe.defaultTemperatureId if recipe.defaultTemperatureId else "")
			var title:Label=b.get_node("Status" if recipe.kind=="side" else "Title")
			title.text=recipe.label
			if recipe.kind=="main":
				var font:=title.get_theme_font("font")
				var pt:=22
				while pt>15 and font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>title.size.x:pt-=1
				title.add_theme_font_size_override("font_size",pt)
			if recipe.kind=="main" or recipe.kind=="drink":
				b.set_meta("price",money(cents+base_price()) if recipe.kind=="main" else money(cents))
				if recipe.kind=="drink":
					var count:int=recipe.mix.size()
					b.get_node("Pours").text="Soft drink" if recipe.id in soft_ids else "%d pour%s"%[count,"" if count==1 else "s"]
			elif recipe.kind!="side":
				b.get_node("Status").text=money(cents)
			b.tooltip_text=recipe.label+"   ·   Ingredient estimate "+money(recipe.ingredientCents)+"\nRight-click to change recipe or price."

func _volume_changed(value:float) -> void:
	covers=roundi(value)
	_refresh()

func _designation(b: Button,item: Dictionary,w: int,y: int) -> void:
	var tint:=Color("954327") if item.difficulty=="Expert" else SEA
	UI.text(b,Rect2(14,9,84,30),item.difficulty,15,tint,820)
	UI.mark(b,"check",w-40,12,24,SEA).name="Check"
	var price: String="Base" if not item.cents else "+$%d"%int(item.cents/100.)
	b.set_meta("price",price)
	UI.text(b,Rect2(3,y,w-6,30),"",17,SEA,820,CENTER).name="Status"

func _toggle_main(id: String) -> void:
	if id in mains:
		if mains.size() == 1:
			_notice("Keep at least one main. Add another dish before removing this one.")
			return
		mains.erase(id)
	else:
		if mains.size()>=MAX_MAINS:
			_notice("Turn off an entrée first. You can offer up to %d."%MAX_MAINS)
			return
		if offered_elsewhere(variations.get(id,id),id):
			_notice("That recipe is already on the menu.")
			return
		mains.append(id)
	_refresh()

func _toggle_bulk() -> void:
	bulk = not bulk
	_refresh()

func _toggle_side(id: String) -> void:
	if id in sides:
		if sides.size()==1:
			_notice("Keep one side on the menu. Add another before removing this one.")
			return
		sides.erase(id)
	else:sides.append(id)
	_refresh()

func _toggle_extra(id: String,group: String) -> void:
	var active:=starters if group=="starter" else desserts
	if id in active:active.erase(id)
	else:active.append(id)
	_refresh()

func _toggle_drink(id: String) -> void:
	if id in drinks:
		if drinks.size()==1:
			_notice("Keep at least one drink. Add another before removing this one.")
			return
		drinks.erase(id)
	elif offered_elsewhere(recipe_id(id),id):
		_notice("That drink is already listed. Choose a different recipe first.")
		return
	elif not can_stock(id,recipe_id(id)):
		_notice("All %d lines are in use. Free one in Soft drinks or upgrade your equipment."%soft_capacity)
		return
	else:drinks.append(id)
	_refresh()

func _apply_section(items: Dictionary,selected: Array) -> void:
	var shares: Dictionary=forecast.get(pricing,{}).get("shares",{})
	for id in items:
		var b: Button=items[id]
		var enabled: bool=id in selected
		_highlight(b,enabled)
		b.get_node("Check").visible=enabled
		var pct:=float(shares.get(id,0))
		var estimate: String="…" if shares.is_empty() else "<1%" if pct>0 and pct<1 else "%d%%"%roundi(pct)
		b.get_node("Status").text="%s   ·   %s"%[b.get_meta("price"),estimate if enabled else "Off"]

func _set_plan(key: String) -> void:
	if sending:return
	pricing=key
	_refresh()

func _body() -> Dictionary:
	var draft:={"mains":mains.duplicate(),"drinks":drinks.duplicate(),"bulk":bulk,"pricing":pricing}
	draft.dailySales={}
	for slot in mains+starters+sides+desserts+drinks:
		draft.dailySales[slot]=int(daily_sales.get(slot,10))
	if not catalog.is_empty():
		draft.variations=variations.duplicate()
		draft.prices=prices.duplicate()
	if not dressing_choices.is_empty():draft.dressings=dressings.duplicate()
	if not sides.is_empty():draft.sides=sides.duplicate()
	if not extras.is_empty():
		draft.starters=starters.duplicate()
		draft.desserts=desserts.duplicate()
	return draft

func _preview(version: int) -> void:
	if version!=revision or sending or not is_inside_tree():return
	var draft:=_body()
	draft.covers=covers
	game.api.post_json("/v1/restaurants/%s/menu/preview"%restaurant_id,draft,func(ok: bool,data: Dictionary,_code: int):
		if not is_inside_tree() or version!=revision or sending:return
		pending=false
		if not ok:
			crowd.text="Forecast unavailable"
			_render()
			_notice(data.get("error",{}).get("message","Menu forecast unavailable."))
			return
		effects=data
		for plan in data.plans:forecast[plan.id]=plan
		crowd.text="%.2f stars   ·   Typical budgets\n$%.2f – $%.2f per guest"%[data.rating,data.low/100.,data.high/100.]
		_render())

func _highlight(b: Button, enabled: bool) -> void:
	UI.skin(b, MINT if enabled else PALE, SEA if enabled else PALE, Color("caefea"), 26)
	b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, INK, 26, 3))
	var state: Label = b.get_node("Status")
	state.add_theme_color_override("font_color", SEA if enabled else MID)
	if b==doubles:state.text="On" if enabled else "Off"
	b.disabled = sending

func _refresh() -> void:
	revision+=1
	if not sending:
		forecast.clear()
		pending=true
		get_tree().create_timer(.12).timeout.connect(_preview.bind(revision))
	_render()

func _render() -> void:
	_recipes()
	_page(0)
	for key in plans:
		var b: Button=plans[key]
		b.disabled=sending
		UI.skin(b,MINT if key==pricing else PALE,SEA if key==pricing else PALE,Color("caefea"),23)
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,3))
		var info: Dictionary=forecast.get(key,{})
		b.get_node("Reach").text="%d%% reach"%info.reach if info else ""
		b.get_node("Check").text="Base $%.2f   ·   Avg. check $%.2f"%[info.base/100.,info.check/100.] if info else ("Calculating…" if pending else "")
	# Each pricing button already explains reach on hover.
	crowd.get_parent().get_node("Help").text=PRICE_EFFECT[pricing]
	var estimate:Dictionary=forecast.get(pricing,{})
	guest_count.text="1 guest per hour" if covers==1 else "%d guests per hour"%covers
	volume.editable=not sending
	for key in costs:
		var value:Label=costs[key]
		value.text=money(estimate[key]) if estimate.has(key) else "—"
		if key=="profitCents":value.add_theme_color_override("font_color",Color("ab442a") if estimate.get(key,0)<0 else SEA)
	break_even.text=""
	if estimate.has("breakEven"):
		break_even.text="Break even at %d guests per hour."%estimate.breakEven if estimate.breakEven else "No break-even point within 80 guests."
	_apply_section(options,mains)
	_apply_section(bar,drinks)
	if options.has("tasting") and options.tasting.has_meta("duo"):
		var steak:Button=options.tasting
		var paired:bool="tomato" in starters
		if not variations.has("tasting"):steak.get_node("Title").text="Onion steak duo" if paired else "Onion steak"
		steak.get_node("Timing").text=steak.get_meta("duo" if paired else "solo")
		steak.get_node("Art").first_course=variations.get("tomato","tomato")
		steak.get_node("Art").paired=paired
	for id in extras:
		var available:bool=id in starters or id in desserts
		_highlight(extras[id],available)
		extras[id].get_node("Check").visible=available
	for id in side_cards:
		_highlight(side_cards[id],id in sides)
		side_cards[id].get_node("Check").visible=id in sides
	_highlight(doubles, bulk)
	save.disabled = sending or mains.is_empty()
	save.text = "Saving…" if sending else "Save menu   ·   "+pricing.capitalize()
	cancel.disabled = sending
	stock_button.disabled = sending
	edit_button.disabled=sending
	dressing_button.disabled=sending
	soft_button.disabled=sending
	soft_button.text="Soft drinks   ·   %d / %d lines"%[soft_lines(drinks).size(),soft_capacity]
	target_button.disabled=sending
	dressing_button.text="Dressings   ·   %d"%dressings.size()
	if is_instance_valid(dressing_book):dressing_book.update_costs(estimate)
	note.add_theme_color_override("font_color", MID)
	note.text = "New tables only. Hourly estimates cover mains and drinks before tips or refunds."
	if estimate.has("menuUpkeepCents"):
		note.text="Menu upkeep %s/month"%money(estimate.menuUpkeepCents)
		if effects.has("customOrderChance"):
			note.text+="   ·   %d%% special requests   ·   +%d happiness for good service"%[effects.customOrderChance,effects.varietyHappiness]
		note.mouse_filter=Control.MOUSE_FILTER_STOP
		note.tooltip_text="New tables only. Eligible small groups may request a custom order. Deliver it correctly and on time for extra happiness.\nThe first %d recipes and %d dressings are included. Each extra recipe adds %s/month.\nHourly overhead includes %s for menu upkeep."%[included_recipes,included_dressings,money(recipe_cost),money(estimate.get("menuShareCents",0))]
	if idle_drinks:_notice("Saving drops %d offline drink(s). Repair or upgrade first to keep the full selection."%idle_drinks)

func _notice(message: String) -> void:
	note.add_theme_color_override("font_color", Color("a73925"))
	note.text = message

func _save() -> void:
	if sending or mains.is_empty() or is_instance_valid(stock_window) or is_instance_valid(price_book) or is_instance_valid(dressing_book) or is_instance_valid(target_book) or is_instance_valid(soft_book):return
	sending = true
	_refresh()
	game.api.post_json("/v1/restaurants/%s/menu" % restaurant_id, _body(), _saved)

func _saved(ok: bool, data: Dictionary, _code: int) -> void:
	if game.menu_window != self:return
	sending = false
	if ok:
		game.show_status("Menu saved for new tables.")
		close()
	else:
		_refresh()
		_notice(data.get("error", {}).get("message", "Could not save the menu. Try again."))

func _stock() -> void:
	if sending or is_instance_valid(stock_window):return
	stock_window = preload("res://scripts/protein_orders.gd").new()
	add_child(stock_window)
	card.hide()
	stock_window.dismissed.connect(_resume_menu)
	stock_window.setup(game, restaurant_id, true)

func _resume_menu() -> void:
	stock_window = null
	card.show()
	stock_button.grab_focus()

func close() -> void:
	if sending:return
	if is_instance_valid(soft_book):
		_end_soft_drinks()
		return
	if is_instance_valid(target_book):
		_end_targets()
		return
	if is_instance_valid(dressing_book):
		_end_dressings()
		return
	if is_instance_valid(price_book):
		_end_prices()
		return
	if is_instance_valid(stock_window):
		stock_window.close()
		return
	if is_instance_valid(game.current_floor):game.current_floor.set_process(true)
	game.menu_window = null
	hide()
	queue_free()
