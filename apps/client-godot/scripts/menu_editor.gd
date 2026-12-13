extends Control
## The owner or working Chef edits a draft. The server snapshots each new table's order.
const UI = preload("res://scripts/atlas_ui.gd")
const Target = preload("res://scripts/recipe_target.gd")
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
	bulk = menu.bulk
	pricing=menu.pricing
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UI.block(self, Rect2(0, 0, 1600, 900), Color("082a49af"))
	card = Panel.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("fcfeff"), Color.TRANSPARENT, 42))
	UI.place(self, card, Rect2(123, 46, 1354, 808))
	UI.mark(card, "chef", 44, 32, 55, SEA)
	UI.text(card, Rect2(114, 24, 540, 65), "Service menu", 39, INK, 860, HORIZONTAL_ALIGNMENT_LEFT, true)
	stock_button = UI.button(card, Rect2(915,36,231,50), "      Kitchen stock", _stock, 19)
	UI.skin(stock_button,SEA,SEA,Color("078b95"),25)
	UI.mark(stock_button,"cart",21,12,26,Color.WHITE)
	stock_button.tooltip_text = "Check portions, order meat and track deliveries. Your menu draft stays open."
	cancel = UI.button(card, Rect2(1162, 36, 148, 50), "Cancel", close, 18)
	UI.skin(cancel, INK, INK, Color("276485"), 25)
	UI.text(card, Rect2(48,86,900,29), "Choose what to offer. Percentages show how often guests may order each item.", 19, MID, 620)
	UI.text(card, Rect2(48,113,900,27), Target.WAIT_GUIDE, 17, SEA, 710)
	for item in menu.choices:
		var x:=48 + options.size()*304
		var b:=UI.button(card,Rect2(x,147,288,210),"",_toggle_main.bind(item.id))
		options[item.id]=b
		var plate:=Plate.new()
		plate.dish=item.id
		plate.paired=item.has("firstCourse")
		plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,plate,Rect2(94,6,100,100))
		UI.text(b,Rect2(6,105,276,35),item.label,23,INK,830,CENTER)
		var method: String={"house":"Grill","special":"Grill + baste","tasting":"3 steps + second course"}[item.id]
		var target:=Target.card(item)
		if target:method=target if item.has("secondCourse") else method+"   ·   "+target
		UI.text(b,Rect2(6,139,276,28),method,17,MID,660,CENTER)
		_designation(b,item,288,170)
		b.tooltip_text=item.method+"\n"+_terms(item)
		if target:b.tooltip_text+="\n"+Target.hint(item)
	# Sort by preparation effort, preserving the server's stable recipe IDs.
	var choices: Array=menu.drinkChoices.duplicate()
	choices.sort_custom(func(left,right):return left.weight>right.weight)
	for item in choices:
		var b:=UI.button(card,Rect2(48+bar.size()*182,373,168,185),"",_toggle_drink.bind(item.id))
		bar[item.id]=b
		var cup:=Glass.new()
		cup.drink=item.id
		cup.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,cup,Rect2(44,24,80,80))
		UI.text(b,Rect2(2,104,164,26),item.label,18,INK,830,CENTER)
		UI.text(b,Rect2(2,128,164,22),"%d pour%s"%[item.steps,"" if item.steps==1 else "s"],15,MID,670,CENTER)
		_designation(b,item,168,150)
		b.tooltip_text="%d ml   ·   %s\n%s"%[item.ml,item.note,_terms(item)]
	doubles=UI.button(card,Rect2(48,573,896,88),"",_toggle_bulk)
	UI.mark(doubles,"cook",23,19,50,SEA)
	UI.text(doubles,Rect2(93,7,590,36),"Allow double orders",22,INK,820)
	UI.text(doubles,Rect2(93,42,790,34),"One in five groups who can afford a second plate order one. Visitors may order two.",17,MID,640)
	var toggle:=UI.text(doubles,Rect2(746,7,126,36),"",20,SEA,830,HORIZONTAL_ALIGNMENT_RIGHT)
	toggle.name="Status"
	note = UI.text(card, Rect2(49, 673, 892, 38), "", 18, MID, 650)
	save = UI.button(card, Rect2(48, 722, 896, 56), "Save menu", _save, 21)
	UI.skin(save, SEA, SEA, Color("078b95"), 28)
	UI.text(card,Rect2(980,99,325,42),"House pricing",26,INK,840)
	crowd=UI.text(card,Rect2(980,145,337,62),"Checking local budgets…",18,MID,660)
	crowd.mouse_filter=Control.MOUSE_FILTER_STOP
	crowd.tooltip_text="Most guests’ spending limits for a main and drink. Better ratings attract bigger spenders."
	for key in STRATEGY:
		var b:=UI.button(card,Rect2(972,225+plans.size()*149,338,136),"",_set_plan.bind(key))
		plans[key]=b
		UI.text(b,Rect2(17,10,142,32),key.capitalize(),21,INK,830)
		UI.text(b,Rect2(145,10,174,32),"",17,SEA,800,HORIZONTAL_ALIGNMENT_RIGHT).name="Reach"
		UI.text(b,Rect2(17,44,308,28),"",17,INK,710).name="Check"
		UI.text(b,Rect2(17,70,308,24),"",16,MID,630).name="Food"
		UI.text(b,Rect2(17,94,308,29),"",17,SEA,800).name="Margin"
		b.tooltip_text=STRATEGY[key]+"\nAverage for one guest before quality, dinner bonuses, wages and other expenses."
	var help:=UI.text(card,Rect2(982,674,325,100),"",17,MID,610)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.name="Help"
	if is_instance_valid(game.current_floor):
		game.send_movement(Vector2.ZERO)
		game.current_floor.set_process(false)
	_refresh()

func _terms(item: Dictionary) -> String:
	if not item.cents:return "Included in the base check."
	return "+$%.2f on the check   ·   $%.2f supplies"%[item.cents/100.,item.cents*.008]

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
	_render()

func _body() -> Dictionary:
	return {"mains":mains.duplicate(),"drinks":drinks.duplicate(),"bulk":bulk,"pricing":pricing}

func _preview(version: int) -> void:
	if version!=revision or sending or not is_inside_tree():return
	game.api.post_json("/v1/restaurants/%s/menu/preview"%restaurant_id,_body(),func(ok: bool,data: Dictionary,_code: int):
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
	for key in plans:
		var b: Button=plans[key]
		b.disabled=sending
		UI.skin(b,MINT if key==pricing else PALE,SEA if key==pricing else PALE,Color("caefea"),23)
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,3))
		var info: Dictionary=forecast.get(key,{})
		b.get_node("Reach").text="%d%% reach"%info.reach if info else ""
		b.get_node("Check").text="Base $%.2f   ·   Avg. check $%.2f"%[info.base/100.,info.check/100.] if info else ("Calculating…" if pending else "")
		b.get_node("Food").text="Ingredients    $%.2f"%(info.food/100.) if info else ""
		b.get_node("Margin").text="After ingredients    $%.2f"%(info.margin/100.) if info else ""
	crowd.get_parent().get_node("Help").text="Reach shows who can pay.\n"+PRICE_EFFECT[pricing]
	_apply_section(options,mains)
	_apply_section(bar,drinks)
	_highlight(doubles, bulk)
	save.disabled = sending or mains.is_empty()
	save.text = "Saving…" if sending else "Save menu   ·   "+pricing.capitalize()
	cancel.disabled = sending
	stock_button.disabled = sending
	note.add_theme_color_override("font_color", MID)
	note.text = "New tables only. Forecasts assume successful service for one guest, before wages and bills."

func _notice(message: String) -> void:
	note.add_theme_color_override("font_color", Color("a73925"))
	note.text = message

func _save() -> void:
	if sending or mains.is_empty() or is_instance_valid(stock_window):return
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
				else:_tomato(Vector2(64,63),13)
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
