extends Control
## The owner, manager or chef edits a draft. New parties get the saved menu.
const UI = preload("res://scripts/atlas_ui.gd")
const Target = preload("res://scripts/recipe_target.gd")
const SidePlate=preload("res://scripts/side_plate.gd")
const Art=preload("res://scripts/menu_art.gd")
const PriceBook=preload("res://scripts/menu_prices.gd")
const INK := Color("103e5d")
const SEA := Color("007c84")
const MID := Color("45657b")
const PALE := Color("e4f4f7")
const MINT := Color("dbf7eb")
const DRINKS:={"soda":"Plain soda","lime":"Lime soda","orange":"Orange fizz","berry":"Berry cooler","sunset":"Sunset cocktail"}
const MAINS:={"house":"House burger","special":"Butter-basted steak","tasting":"Onion steak duo"}
const CENTER := HORIZONTAL_ALIGNMENT_CENTER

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
var catalog:Dictionary={}
var prices:Dictionary={}
var variations:Dictionary={}
var icons:Dictionary={}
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
	sides = menu.get("sides",[]).duplicate()
	starters = menu.get("starters",[]).duplicate()
	desserts = menu.get("desserts",[]).duplicate()
	bulk = menu.bulk
	pricing=menu.pricing
	prices=menu.get("prices",{}).duplicate()
	variations=menu.get("variations",{}).duplicate()
	for recipe in menu.get("catalog",[]):catalog[recipe.id]=recipe
	base_cents=menu.get("baseCents",0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UI.block(self, Rect2(0, 0, 1600, 900), Color("082a49af"))
	card = Panel.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("fcfeff"), Color.TRANSPARENT, 42))
	UI.place(self, card, Rect2(123, 46, 1354, 808))
	UI.mark(card, "chef", 44, 21, 55, SEA)
	UI.text(card, Rect2(114, 13, 540, 65), "Service menu", 39, INK, 860, HORIZONTAL_ALIGNMENT_LEFT, true)
	edit_button=UI.button(card,Rect2(636,24,264,50),"Recipes & prices",_open_prices,19)
	UI.primary(edit_button)
	edit_button.visible=not catalog.is_empty()
	stock_button = UI.button(card, Rect2(915,24,231,50), "      Kitchen stock", _stock, 19)
	UI.skin(stock_button,SEA,SEA,Color("078b95"),25)
	UI.mark(stock_button,"cart",21,12,26,Color.WHITE)
	stock_button.tooltip_text = "Check portions, order meat and track deliveries. Your menu draft stays open."
	cancel = UI.button(card, Rect2(1162, 24, 148, 50), "Cancel", close, 18)
	UI.skin(cancel, INK, INK, Color("276485"), 25)
	UI.text(card, Rect2(48,74,900,27), "Select dishes to offer. Percentages show how often guests may choose them.", 17, MID, 620)
	for item in menu.choices:
		var x:=48 + options.size()*304
		var b:=UI.button(card,Rect2(x,108,288,171),"",_toggle_main.bind(item.id))
		options[item.id]=b
		var plate:=Plate.new()
		plate.dish=item.id
		plate.paired=item.has("firstCourse")
		plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
		plate.name="Art"
		UI.place(b,plate,Rect2(109,6,100,100))
		plate.scale=Vector2(.70,.70)
		UI.text(b,Rect2(6,75,276,32),item.label,22,INK,830,CENTER).name="Title"
		var method: String={"house":"Grill","special":"Grill + baste","tasting":"3 steps"}[item.id]
		var target:=Target.card(item)
		if target:method=target if item.has("secondCourse") else method+"   ·   "+target
		UI.text(b,Rect2(6,106,276,27),method,17,MID,660,CENTER).name="Timing"
		if item.id=="tasting" and menu.has("starterTargetSeconds"):
			var main_time:=Target.duration(item.targetSeconds)
			b.set_meta("solo","3 steps   ·   Serve in "+main_time)
			b.set_meta("duo","Starter %s · Main %s"%[Target.duration(menu.starterTargetSeconds),main_time])
		_designation(b,item,288,132)
		b.tooltip_text=item.method+"\n"+_terms(item)
		_editable(b,item.id,plate,Rect2(94,0,100,79))
	if not sides.is_empty():
		UI.text(card,Rect2(49,423,890,26),"Sides   ·   One included with each main",18,INK,770)
	for item in menu.get("sideChoices",[]):
		var b:=UI.button(card,Rect2(48+side_cards.size()*228,451,212,60),"",_toggle_side.bind(item.id))
		side_cards[item.id]=b
		var art:=SidePlate.new()
		art.dish=item.id
		UI.place(b,art,Rect2(9,6,48,48))
		var title:=UI.text(b,Rect2(61,2,112,56),item.label,16,INK,790,CENTER)
		title.name="Status"
		title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		UI.mark(b,"check",177,19,23,SEA).name="Check"
		_editable(b,item.id,art,Rect2(5,5,53,48))
	if menu.has("starterChoices"):
		UI.text(card,Rect2(49,514,441,27),"Appetizers   ·   Optional",18,INK,770)
		UI.text(card,Rect2(505,514,441,27),"Desserts   ·   Optional",18,INK,770)
	for group in ["starter","dessert"]:
		for item in menu.get(group+"Choices",[]):
			var b:=UI.button(card,Rect2(48+extras.size()*228,543,212,65),"",_toggle_extra.bind(item.id,group))
			extras[item.id]=b
			var art:=Plate.new()
			art.mouse_filter=Control.MOUSE_FILTER_IGNORE
			art.dish=item.id
			UI.place(b,art,Rect2(8,8,100,100))
			art.scale=Vector2(.49,.49)
			UI.text(b,Rect2(57,6,129,27),item.label,15,INK,800,CENTER).name="Title"
			UI.text(b,Rect2(57,31,129,27),"+$%d"%int(item.cents/100.),16,SEA,760,CENTER).name="Status"
			UI.mark(b,"check",181,21,22,SEA).name="Check"
			b.tooltip_text=_terms(item)
			_editable(b,item.id,art,Rect2(5,6,53,51))
			if item.id=="tomato":b.tooltip_text+="\nIncluded with the onion steak duo. Turn off to serve the steak alone."
	# Sort by preparation effort, preserving the server's stable recipe IDs.
	var choices: Array=menu.drinkChoices.duplicate()
	choices.sort_custom(func(left,right):return left.weight>right.weight)
	for item in choices:
		var b:=UI.button(card,Rect2(48+bar.size()*182,289,168,132),"",_toggle_drink.bind(item.id))
		bar[item.id]=b
		var cup:=Glass.new()
		cup.drink=item.id
		cup.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,cup,Rect2(65,29,80,80))
		cup.scale=Vector2(.46,.46)
		UI.text(b,Rect2(2,63,164,24),item.label,18,INK,830,CENTER).name="Title"
		UI.text(b,Rect2(2,84,164,22),"%d pour%s"%[item.steps,"" if item.steps==1 else "s"],15,MID,670,CENTER)
		_designation(b,item,168,101)
		_editable(b,item.id,cup,Rect2(54,24,60,44))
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

func _terms(item: Dictionary) -> String:
	if not item.cents:return "Included in the base check."
	return "+$%.2f on the check"%(item.cents/100.)

func money(cents:int) -> String:
	return ("−" if cents<0 else "")+"$%.2f"%(absi(cents)/100.)

func item_for(slot:String) -> Dictionary:
	return catalog.get(variations.get(slot,slot),{})

func image_for(id:String) -> Texture2D:
	if not Art.LOOKUP.has(id):return null
	var key:int=Art.LOOKUP[id]
	if not icons.has(key):
		var image:=Image.new()
		if image.load_svg_from_string(Art.ICONS[key],2.0)!=OK:return null
		icons[key]=ImageTexture.create_from_image(image)
	return icons[key]

func charge(slot:String) -> int:
	return int(prices.get(slot,item_for(slot).get("priceCents",0)))

func base_price() -> int:
	return base_cents+int({"standard":0,"value":-200,"premium":300}.get(pricing,0))

func is_enabled(slot:String) -> bool:
	return slot in mains or slot in drinks or slot in starters or slot in desserts or slot in sides

func _editable(b:Button,slot:String,art:Control,rect:Rect2) -> void:
	if not catalog.has(slot):return
	b.set_meta("original",art)
	var icon:=TextureRect.new()
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.name="Custom"
	UI.place(b,icon,rect)
	b.gui_input.connect(_context.bind(slot))

func _context(event:InputEvent,slot:String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		current_slot=slot
		_open_prices()

func _open_prices() -> void:
	if sending or is_instance_valid(stock_window) or is_instance_valid(price_book) or catalog.is_empty():return
	card.hide()
	price_book=PriceBook.new()
	price_book.setup(self,current_slot)

func _end_prices() -> void:
	if not is_instance_valid(price_book):return
	price_book.hide()
	price_book.queue_free()
	price_book=null
	card.show()
	edit_button.grab_focus()

func _use_recipe(slot:String,recipe:Dictionary,cents:int) -> void:
	current_slot=slot
	if recipe.original:variations.erase(slot)
	else:variations[slot]=recipe.id
	if recipe.kind=="side" or cents==int(recipe.priceCents):prices.erase(slot)
	else:prices[slot]=cents
	_end_prices()
	_refresh()

func _recipes() -> void:
	for section in [options,bar,side_cards,extras]:
		for slot in section:
			var b:Button=section[slot]
			if not b.has_meta("original"):continue
			var recipe:=item_for(slot)
			var custom:=not bool(recipe.original)
			var cents:=charge(slot)
			var original:Control=b.get_meta("original")
			original.visible=not custom
			var icon:TextureRect=b.get_node("Custom")
			icon.visible=custom
			if custom:icon.texture=image_for(recipe.id)
			var title:Label=b.get_node("Status" if recipe.kind=="side" else "Title")
			title.text=recipe.label
			if recipe.kind=="main" or recipe.kind=="drink":
				b.set_meta("price",money(cents+base_price()) if recipe.kind=="main" else money(cents))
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
	if not catalog.is_empty():
		draft.variations=variations.duplicate()
		draft.prices=prices.duplicate()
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
	for key in plans:
		var b: Button=plans[key]
		b.disabled=sending
		UI.skin(b,MINT if key==pricing else PALE,SEA if key==pricing else PALE,Color("caefea"),23)
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,3))
		var info: Dictionary=forecast.get(key,{})
		b.get_node("Reach").text="%d%% reach"%info.reach if info else ""
		b.get_node("Check").text="Base $%.2f   ·   Avg. check $%.2f"%[info.base/100.,info.check/100.] if info else ("Calculating…" if pending else "")
	crowd.get_parent().get_node("Help").text="Reach shows who can pay.\n"+PRICE_EFFECT[pricing]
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
		steak.get_node("Art").paired=paired
		steak.get_node("Art").queue_redraw()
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
	note.add_theme_color_override("font_color", MID)
	note.text = "New tables only. Hourly estimates cover mains and drinks before tips or refunds."

func _notice(message: String) -> void:
	note.add_theme_color_override("font_color", Color("a73925"))
	note.text = message

func _save() -> void:
	if sending or mains.is_empty() or is_instance_valid(stock_window) or is_instance_valid(price_book):return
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

class Glass:
	extends Control
	var drink: String
	func _draw() -> void:
		var fill: Color={"orange":Color("ff9e29"),"berry":Color("ed4873"),"lime":Color("92c938"),"soda":Color("64d2ec"),"sunset":Color("e74254")}[drink]
		if drink=="sunset":
			draw_line(Vector2(40,40),Vector2(40,73),INK,4,true)
			draw_line(Vector2(23,74),Vector2(57,74),INK,4,true)
			var bowl:=PackedVector2Array([Vector2(6,16),Vector2(74,16),Vector2(40,54)])
			draw_colored_polygon(bowl,Color.WHITE)
			draw_colored_polygon(PackedVector2Array([Vector2(14,23),Vector2(66,23),Vector2(40,52)]),Color("ffb844"))
			draw_colored_polygon(PackedVector2Array([Vector2(24,34),Vector2(56,34),Vector2(40,52)]),fill)
			bowl.append(bowl[0])
			draw_polyline(bowl,INK,3,true)
			draw_arc(Vector2(52,4),11,-.8,1.45,16,Color("31673e"),3,true)
			draw_circle(Vector2(59,15),9,Color("9b2444"),true,-1,true)
			draw_circle(Vector2(56,12),3,Color("ff9296"),true,-1,true)
			return
		draw_style_box(UI.box(Color.WHITE,INK,11,3),Rect2(16,15,49,60))
		draw_style_box(UI.box(fill,Color.TRANSPARENT,7),Rect2(21,27,39,43))
		draw_polyline(PackedVector2Array([Vector2(43,56),Vector2(53,7),Vector2(68,5)]),INK,4,true)
		if drink!="soda":
			draw_circle(Vector2(17,23),14,fill,true,-1,true)
			draw_arc(Vector2(17,23),11,0,TAU,24,Color.WHITE,2,true)
			for i in 6:draw_line(Vector2(17,23),Vector2(17,23)+Vector2.from_angle(i*TAU/6)*11,Color.WHITE,1.5,true)
		else:
			for i in 2:draw_style_box(UI.box(Color("ddfcffcc"),Color.WHITE,3,1),Rect2(24+i*13,28+i*3,11,10))
		for i in 3:draw_circle(Vector2(31+4*(i%2),42+i*10),3,Color("ffffffab"))

class Plate:
	extends Control
	var dish: String
	var side_only:=false
	var paired:=false
	func _draw() -> void:
		draw_circle(Vector2(51,54),49,Color("103e5d22"),true,-1,true)
		draw_circle(Vector2(50,50),49,Color.WHITE,true,-1,true)
		draw_arc(Vector2(50,50),44,0,TAU,72,Color("67b7bb"),2,true)
		draw_circle(Vector2(50,50),36,Color("e2eff0"),true,-1,true)
		if side_only:
			match dish:
				"house":_tomato(Vector2(50,50),24)
				"special":_butter(Vector2(50,50),2.0)
				"tasting":_onions(Vector2(50,50),1.55)
			return
		match dish:
			"tomato","garden","cake","sundae":
				SidePlate.serving(self,dish,Vector2(50,50),1.)
			"house":
				draw_style_box(UI.box(Color("ec9a32"),Color("733d1c"),9,2),Rect2(23,54,54,20))
				draw_style_box(UI.box(Color("82412a"),Color("492920"),7,2),Rect2(20,49,60,15))
				draw_style_box(UI.box(Color("eb4834"),Color("8b2b21"),6,2),Rect2(23,43,54,10))
				draw_style_box(UI.box(Color("ffbd53"),Color("8e4825"),16,2),Rect2(21,25,58,23))
				for i in 8:
					var p:=Vector2(31+i*5,35+sin(i*7.7)*4)
					draw_line(p,p+Vector2(3,-1),Color("fff6d1"),2,true)
			"special":
				_steak(Vector2(47,51),1.25)
				_butter(Vector2(49,47),1.05)
				_garnish(Vector2(70,66))
			"tasting":
				_steak(Vector2(54,45) if paired else Vector2(44,45),1.15)
				_onions(Vector2(52,44) if paired else Vector2(42,44),1.)
				if paired:
					var p:=Vector2(22,73)
					draw_circle(p+Vector2(1,3),25,Color("103e5d33"),true,-1,true)
					draw_circle(p,25,Color.WHITE,true,-1,true)
					draw_arc(p,22,0,TAU,44,Color("67b7bb"),2,true)
					_tomato(p,17)
					for i in [-1,0,1]:
						draw_line(p+Vector2(i*7-3,-11),p+Vector2(i*7+3,11),Color("812C1F"),2,true)
	func _tomato(p: Vector2,r: float) -> void:
		draw_circle(p,r,Color("a63222"),true,-1,true)
		draw_circle(p,r*.9,Color("f35839"),true,-1,true)
		for i in 5:
			var direction:=Vector2.from_angle(i*TAU/5)
			draw_line(p,p+direction*r*.78,Color("ffa662"),r*.13,true)
			draw_circle(p+direction.rotated(.62)*r*.55,r*.14,Color("ca3b25"),true,-1,true)
	func _butter(p: Vector2,s: float) -> void:
		draw_set_transform(p,.32,Vector2.ONE*s)
		draw_style_box(UI.box(Color("ffda61"),Color("986323"),4,2),Rect2(-13,-10,26,20))
		draw_style_box(UI.box(Color("fff19a"),Color.TRANSPARENT,3),Rect2(-11,-9,22,13))
		for i in 5:draw_circle(Vector2(-8+i*4,sin(i*7.9)*4-3),1.2,Color("38764a"),true,-1,true)
		draw_set_transform(Vector2.ZERO)
	func _onions(p: Vector2,s: float) -> void:
		for i in 5:
			var q:=p+Vector2.from_angle(i*2.4)*s*8
			draw_arc(q,s*9,i*.9,i*.9+5.4,22,Color("632a14"),5*s,true)
			draw_arc(q,s*9,i*.9,i*.9+5.4,22,Color("ec9c44"),2.7*s,true)
	func _steak(pos: Vector2, zoom: float) -> void:
		draw_set_transform(pos, -.45, Vector2(zoom, zoom))
		draw_style_box(UI.box(Color("d57242"), Color("853d24"), 15, 3), Rect2(-23, -16, 46, 34))
		for i in [-11, 0, 11]:
			draw_line(Vector2(i - 3, -10), Vector2(i + 3, 10), Color("99472c"), 4, true)
		draw_set_transform(Vector2.ZERO)
	func _garnish(pos: Vector2) -> void:
		draw_circle(pos - Vector2(7, 4), 7, Color("278558"), true, -1, true)
		draw_circle(pos + Vector2(4, -5), 7, Color("72ba4c"), true, -1, true)
		draw_circle(pos, 6, Color("e64435"), true, -1, true)
		draw_circle(pos - Vector2(2, 2), 2, Color("ffad71"), true, -1, true)
