extends Control
## Opened directly from Career or on top of an unsaved service menu.
signal dismissed
const UI = preload("res://scripts/atlas_ui.gd")
const Goal = preload("res://scripts/prep_target.gd")
const Recipe = preload("res://scripts/recipe_target.gd")
const INK := Color("103e5d")
const SEA := Color("007b81")
const MID := Color("496a80")
const PALE := Color("e5f3f7")
const MINT := Color("c9f5de")
const CORAL := Color("a73c2a")
const WHITE := Color("fcfeff")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const LIMIT := 500
const BINS := [-12,-6,0,6,12]
const PANTRY := ["tomato","basil","onion","cheese"]

var game
var restaurant_id: String
var card: Panel
var back: Button
var refresh: Button
var balance: Label
var hint: Label
var cuts_scroller := ScrollContainer.new()
var cuts_list := Control.new()
var rows: Dictionary = {}
var whole_rows: Dictionary = {}
var packs: Dictionary = {}
var trays: Dictionary = {}
var ready_tab: Button
var whole_tab: Button
var ingredients_tab: Button
var stock_heading: Label
var middle: Label
var heading: Label
var active_tab := "ready"
var savings: Label
var deliveries: Panel
var starter: Button
var orders_title: Label
var orders_body: Label
var orders_detail: Label
var previous: Button
var following: Button
var index_label: Label
var page := 0
var shipping: Dictionary = {}
var selected := "standard"
var immediate: Panel
var summary: Label
var units: Label
var food: Label
var fee: Label
var due: Label
var remainder: Label
var pay: Button
var reset: Button
var note: Label
var data: Dictionary = {}
var request: Dictionary = {}
var busy := false
var stale := false
var loading := false
var epoch := 0
var next_tick := 0
var next_refresh := 0
var last_notice := ""

func panel(parent: Control, rect: Rect2, fill: Color, radius := 24) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(fill, Color.TRANSPARENT, radius))
	UI.place(parent,p,rect)
	return p

func button(parent: Control, rect: Rect2, label: String, action: Callable, pt := 17, fill := PALE, ink := INK) -> Button:
	var b := UI.button(parent,rect,label,action,pt)
	UI.skin(b,fill,fill,fill.lerp(Color("76d9ce"),.33),int(rect.size.y*.46))
	for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		b.add_theme_color_override(key,ink)
	b.add_theme_color_override("font_disabled_color",ink.lerp(fill,.34))
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("17afaa"),20,3))
	return b

func setup(host,id: String,from_menu := false) -> void:
	game = host
	restaurant_id = id
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not from_menu:UI.block(self,Rect2(0,0,1600,900),Color("082a49af"))
	card = panel(self,Rect2(123,46,1354,808),WHITE,42)
	back=UI.back_button(card,Rect2(42,27,178,49),close,"Back to menu" if from_menu else "Back")
	UI.mark(card,"cart",245,29,46,SEA)
	UI.text(card,Rect2(303,19,340,63),"Kitchen stock",39,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	ready_tab = button(card,Rect2(42,83,194,44),"Ready portions",_tab.bind("ready"),17)
	whole_tab = button(card,Rect2(243,83,182,44),"Whole cuts",_tab.bind("whole"),17)
	ingredients_tab = button(card,Rect2(432,83,170,44),"Ingredients",_tab.bind("ingredients"),17)
	hint = UI.text(card,Rect2(618,78,241,54),"Checking the walk-in…",15,MID,650)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	balance = UI.text(card,Rect2(680,27,475,49),"",21,INK,780,RIGHT)
	refresh = button(card,Rect2(1177,27,133,49),"Refresh",_load_stock,18)
	stock_heading = UI.text(card,Rect2(48,131,260,29),"",15,MID,840)
	middle = UI.text(card,Rect2(321,131,282,29),"",15,MID,840,CENTER)
	heading = UI.text(card,Rect2(611,131,230,29),"",15,MID,840,CENTER)
	cuts_scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	cuts_scroller.follow_focus=true
	UI.place(card,cuts_scroller,Rect2(42,164,830,395))
	cuts_scroller.add_child(cuts_list)
	for ingredient in PANTRY:_build_ingredient(ingredient)
	_build_deliveries()
	_build_checkout()
	_tab("ready")
	_load_stock()

func _tab(choice: String) -> void:
	active_tab = choice
	cuts_scroller.visible=choice!="ingredients"
	var tabs := {"ready":ready_tab,"whole":whole_tab,"ingredients":ingredients_tab}
	for key_name in tabs:
		var tab: Button = tabs[key_name]
		var active: bool = key_name==choice
		UI.skin(tab,SEA if active else PALE,SEA if active else PALE,Color("008f97") if active else MINT,22)
		for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
			tab.add_theme_color_override(key,WHITE if active else INK)
	for protein in rows:
		rows[protein].panel.visible = choice=="ready"
		whole_rows[protein].panel.visible = choice=="whole"
	for row in trays.values():row.panel.visible = choice=="ingredients"
	stock_heading.text = "PANTRY  /  ON HAND" if choice=="ingredients" else "CUT  /  MENU ITEM"
	match choice:
		"ready":
			middle.text = "PORTIONS BY THICKNESS"
			heading.text = "ORDER PORTIONS"
			hint.text = "Best in 7 days. Order 5 for all five thicknesses."
		"whole":
			middle.text = "STOCK  /  SAVINGS"
			heading.text = "ORDER WHOLE CUTS"
			hint.text = "Best in 14 days whole.\nPortions age twice as fast."
		"ingredients":
			middle.text = "BULK PACK  ·  3–5 PORTIONS"
			heading.text = "PREPPED  ·  PER PORTION"
			hint.text = "Packs age half as fast as trays. Quality drops quickly after the best days."
	if data.is_empty():hint.text = "Checking the walk-in…"
	if stale:hint.text = "Stock unavailable. Refresh to reconnect."

func _build_row(protein: String, title: String, whole: bool) -> void:
	var group := whole_rows if whole else rows
	var i := group.size()
	var row := panel(cuts_list,Rect2(0,i*132,808,122),Color("eff7fa"))
	var cut := Cut.new()
	cut.protein = protein
	cut.whole = whole
	cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(row,cut,Rect2(10,18,88,88))
	var name_label := UI.text(row,Rect2(105,10,185,37),title,18 if title.length()>14 else 20 if whole else 23,INK,850)
	var meal := UI.text(row,Rect2(105,45,179,28),"",16,MID,620)
	var rate := UI.text(row,Rect2(105,77,180,32),"",18,SEA,760)
	var available := UI.text(row,Rect2(280,9,279,33),"—",18,INK,780,CENTER)
	var line := {"panel":row,"meal":meal,"rate":rate,"available":available,"name_label":name_label,
		"price":0,"qty":0,"yield_count":1,"saving":0,"shortcuts":[]}
	group[protein] = line
	line.impact=UI.text(row,Rect2(18,116,772,0),"",15,CORAL,680)
	line.impact.clip_text=false
	line.impact.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.impact.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	line.freshness = UI.text(row,Rect2(282,23,277,23),"",15,SEA,760,CENTER)
	if whole:
		var comparison := panel(row,Rect2(292,44,258,67),MINT,17)
		line.portion_cost = UI.text(comparison,Rect2(2,4,254,30),"",18,INK,820,CENTER)
		line.discount = UI.text(comparison,Rect2(2,32,254,28),"",16,SEA,780,CENTER)
	else:
		line.bins = {}
		for level in BINS:
			var cell := panel(row,Rect2(286+line.bins.size()*54,47,49,62),WHITE,13)
			var label := "%+d%%"%level if level else "Std."
			UI.text(cell,Rect2(0,2,49,26),label,14,MID,730,CENTER)
			line.bins[level] = UI.text(cell,Rect2(0,24,49,34),"–",18,INK,840,CENTER)
	_quantity(row,line,581,16)
	var increments := [2,5,10] if whole else [10,25,50]
	for increment in increments:
		line.shortcuts.append(button(row,Rect2(581+line.shortcuts.size()*70,71,65,35),"+%d"%increment,_add.bind(line,increment),16,Color("d3e9ef")))

func _build_ingredient(id: String) -> void:
	var row := panel(card,Rect2(42,164+trays.size()*99,808,92),Color("eff7fa"))
	var icon := Produce.new()
	icon.ingredient_id = id
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.process_mode = Node.PROCESS_MODE_DISABLED
	UI.place(row,icon,Rect2(11,14,64,64))
	var tray := {"panel":row,"price":0,"qty":0,"yield_count":1,"saving":0,"shortcuts":[]}
	var bulk := {"price":0,"qty":0,"yield_count":5,"saving":0,"shortcuts":[]}
	trays[id] = tray
	packs[id] = bulk
	tray.name_label = UI.text(row,Rect2(83,4,201,30),id.capitalize(),21,INK,830)
	tray.available = UI.text(row,Rect2(83,33,207,26),"—",16,MID,660)
	tray.freshness = UI.text(row,Rect2(83,59,210,25),"",15,SEA,760)
	UI.block(row,Rect2(293,12,1,68),Color("c9e1e7"))
	bulk.rate = UI.text(row,Rect2(303,4,234,33),"",17,SEA,760,CENTER)
	tray.rate = UI.text(row,Rect2(562,4,245,33),"",17,INK,760,CENTER)
	_quantity(row,bulk,318,37)
	_quantity(row,tray,581,37)

func _quantity(row: Panel,line: Dictionary,x: int,y: int) -> void:
	line.minus = button(row,Rect2(x,y,44,44),"−",_add.bind(line,-1),24,WHITE)
	line.plus = button(row,Rect2(x+161,y,44,44),"+",_add.bind(line,1),24,WHITE)
	var count := LineEdit.new()
	count.alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.text = "0"
	count.select_all_on_focus = true
	count.max_length = 3
	count.add_theme_font_override("font",UI.font(820))
	count.add_theme_font_size_override("font_size",23)
	count.add_theme_color_override("font_color",INK)
	count.add_theme_color_override("caret_color",SEA)
	count.add_theme_stylebox_override("normal",UI.box(WHITE,Color("bcdce4"),16))
	count.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,16,2))
	UI.place(row,count,Rect2(x+51,y,103,44))
	line.count = count
	count.text_changed.connect(_typed.bind(line))
	count.focus_exited.connect(_commit.bind(line))
	count.text_submitted.connect(func(_s):count.release_focus())

func _build_deliveries() -> void:
	deliveries = panel(card,Rect2(42,572,808,200),Color("e3f6f1"),27)
	UI.mark(deliveries,"clock",25,22,29,SEA)
	orders_title = UI.text(deliveries,Rect2(66,14,533,44),"Deliveries",24,INK,830)
	previous = button(deliveries,Rect2(621,16,40,40),"",_move.bind(-1),17,WHITE)
	UI.mark(previous,"left",9,9,22,INK)
	index_label = UI.text(deliveries,Rect2(664,16,77,40),"",16,MID,760,CENTER)
	following = button(deliveries,Rect2(743,16,40,40),"",_move.bind(1),17,WHITE)
	UI.mark(following,"right",9,9,22,INK)
	orders_body = UI.text(deliveries,Rect2(26,52,758,36),"",21,SEA,800)
	orders_detail = UI.text(deliveries,Rect2(26,85,756,104),"",18,MID,610)
	orders_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	starter=button(deliveries,Rect2(508,22,275,59),"Fill cart",_fill_starter,18,INK,WHITE)
	starter.tooltip_text="Fills an empty cart with sealed portions for the saved menu. Adjust quantities before placing the order."
	starter.hide()

func _fill_starter() -> void:
	if starter.disabled or not data.get("starterBasket"):return
	for item in data.starterBasket.items:
		var row: Dictionary=rows[item.protein]
		row.qty=int(item.portions)
		_commit(row)
	_tab("ready")
	last_notice="Review your quantities. Choose Place order to buy from restaurant funds."
	_update_totals()

func _build_checkout() -> void:
	var box := panel(card,Rect2(875,117,435,655),INK,30)
	UI.text(box,Rect2(26,15,225,47),"Delivery speed",25,WHITE,820)
	reset = button(box,Rect2(298,20,111,38),"Clear all",_reset,16,Color("2c5a74"),WHITE)
	for key in ["standard","express","rush"]:
		var choice := UI.button(box,Rect2(24,73+shipping.size()*73,387,64),"",_choose.bind(key))
		var title := UI.text(choice,Rect2(19,0,143,64),key.capitalize(),19,WHITE,820)
		var eta := UI.text(choice,Rect2(152,0,96,64),"",18,WHITE,640)
		var cost := UI.text(choice,Rect2(248,0,122,64),"",18,WHITE,780,RIGHT)
		shipping[key] = {"button":choice,"title":title,"eta":eta,"cost":cost,"fee":0,"hours":0}
	immediate = panel(box,Rect2(24,73,387,210),Color("d0f7e8"),22)
	UI.mark(immediate,"check",18,18,34,SEA)
	UI.text(immediate,Rect2(60,10,302,47),"Instant delivery",23,INK,850)
	UI.text(immediate,Rect2(22,57,350,59),"Your first order arrives right away.\nThe restaurant pays no delivery fee.",17,INK,620)
	UI.block(immediate,Rect2(23,130,341,1),Color("9edace"))
	UI.text(immediate,Rect2(22,137,351,27),"Future deliveries",16,SEA,780)
	summary = UI.text(immediate,Rect2(22,165,352,32),"",15,INK,680)
	units = UI.text(box,Rect2(29,292,227,33),"Portions",19,WHITE,640)
	food = UI.text(box,Rect2(249,292,156,33),"",20,WHITE,740,RIGHT)
	savings = UI.text(box,Rect2(29,321,378,26),"",16,MINT,710)
	UI.text(box,Rect2(29,346,177,36),"Delivery",19,WHITE,640)
	fee = UI.text(box,Rect2(214,346,191,36),"",20,WHITE,740,RIGHT)
	UI.block(box,Rect2(27,396,382,1),Color("42728b"))
	UI.text(box,Rect2(27,408,137,48),"Total",26,WHITE,840)
	due = UI.text(box,Rect2(142,408,263,48),"",27,MINT,850,RIGHT)
	remainder = UI.text(box,Rect2(28,461,378,37),"",17,WHITE,650,RIGHT)
	note = UI.text(box,Rect2(25,503,385,69),"Select quantities for your order.",17,Color("c4e4ef"),650,CENTER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pay = button(box,Rect2(24,577,387,56),"Place order",_buy,21,Color("a6efc4"),INK)
	pay.disabled = true
	immediate.hide()

func _money(cents: int) -> String:
	var whole := str(floori(absi(cents)/100.))
	for pos in range(whole.length()-3,0,-3):whole = whole.insert(pos,",")
	return ("−" if cents<0 else "")+"$"+whole+".%02d"%(absi(cents)%100)

func _route() -> String:
	return "/v1/restaurants/%s/proteins"%restaurant_id

func _load_stock() -> void:
	if busy or loading:return
	loading = true
	refresh.disabled = true
	_update_totals()
	game.api.get_json(_route(),_received)

func _received(ok: bool, result: Dictionary, _code: int) -> void:
	if not is_inside_tree():return
	loading = false
	refresh.disabled = false
	stale = not ok
	if ok:
		_show_stock(result)
	else:
		hint.text = "Stock unavailable. Refresh to reconnect."
		_update_totals()
		_message(result.get("error",{}).get("message","Could not check stock. Please refresh."),true)

func _impact(item:Dictionary,needed:int,stock:int,uncut:int) -> String:
	if not item.get("dishes") or (not needed and stock):return ""
	var issue:="%d short of target"%needed if needed else "No ready portions"
	if uncut:issue+="   ·   %d whole to prep"%uncut
	return issue+"   —   "+", ".join(item.dishes)

func _show_stock(result: Dictionary) -> void:
	data = result
	epoch = int(data.serverTime)-Time.get_ticks_msec()
	next_refresh = Time.get_ticks_msec()+15000
	# Put the saved menu first, then offer the full catalog for menu changes.
	for on_menu in [true,false]:
		for item in data.catalog:
			if rows.has(item.protein) or (item.get("menuId","")!="")!=on_menu:continue
			_build_row(item.protein,item.label,false)
			_build_row(item.protein,item.wholeLabel,true)
	_tab(active_tab)
	var cash = data.treasuryCents
	balance.text = "Restaurant funds    "+_money(int(cash)) if cash!=null else ""
	if cash!=null:
		for house in game.bootstrap.get("ownedRestaurants",[]):
			if house.id==restaurant_id:
				house.treasuryCents = cash
				if is_instance_valid(game.career_view) and game.career_view.has_method("refresh_treasury"):
					game.career_view.refresh_treasury()
	for item in data.catalog:
		var row: Dictionary = rows[item.protein]
		row.price = int(item.unitCents)
		var plan:Dictionary=data.get("prepTargets",{}).get("proteins",{}).get(item.protein,{})
		row.panel.tooltip_text=Goal.details(plan)
		row.meal.text = "Daily target %d"%plan.target if plan else "On menu" if item.get("menuId") else "Pre-sliced"
		row.rate.text = _money(row.price)+" each"
		var whole: Dictionary = whole_rows[item.protein]
		whole.name_label.text = item.wholeLabel
		whole.meal.text = Goal.status(plan) if plan else item.label
		whole.panel.tooltip_text=Goal.details(plan)
		whole.price = int(item.wholeCents)
		whole.yield_count = int(item.yieldCount)
		whole.rate.text = "%s for %d portions"%[_money(whole.price).trim_suffix(".00"),whole.yield_count]
		whole.saving = row.price*whole.yield_count-whole.price
		whole.portion_cost.text = _money(roundi(float(whole.price)/whole.yield_count))+" per portion"
		whole.discount.text = "Save %s per portion"%_money(roundi(float(whole.saving)/whole.yield_count))
		var quantities := {}
		var stock := 0
		var incoming := 0
		var uncut := 0
		var whole_due := 0
		for lot in data.wholeStock:
			if lot.protein==item.protein:uncut += int(lot.units)
		for lot in data.stock:
			if lot.protein!=item.protein:continue
			stock += int(lot.portions)
			var level := int(lot.thickness)
			quantities[level] = int(quantities.get(level,0))+int(lot.portions)
		for delivery in data.pending:
			for lot in delivery.items:
				if lot.get("protein")!=item.protein:continue
				incoming += int(lot.get("portions",0))
				whole_due += int(lot.get("whole",0))
		whole.available.text = ("%d uncut"%uncut)+("   ·   %d due"%whole_due if whole_due else "")
		whole.available.add_theme_color_override("font_color",SEA if uncut else MID)
		row.available.text = ("%d in stock"%stock if stock else "Sold out")+("   ·   %d due"%incoming if incoming else "")
		row.available.add_theme_color_override("font_color",SEA if stock else CORAL)
		var impact:=_impact(item,int(plan.get("needed",0)),stock,uncut)
		for line in [row,whole]:
			line.impact.text=impact
			line.impact.visible=not impact.is_empty()
			line.impact.size.y=0
			if impact:line.impact.size.y=line.impact.get_minimum_size().y
			line.panel.size.y=128+line.impact.size.y if impact else 122
		for level in BINS:
			var label: Label = row.bins[level]
			var value := int(quantities.get(level,0))
			label.text = str(value)
			label.add_theme_font_size_override("font_size",14 if value>=1000 else 18)
			label.add_theme_color_override("font_color",INK if value else Color("7d96a6"))
			var cell := label.get_parent() as Panel
			cell.add_theme_stylebox_override("panel",UI.box(MINT if level==0 and value else WHITE,Color.TRANSPARENT,13))
			cell.tooltip_text = "Standard thickness" if not level else "%d%% %s than standard"%[absi(level),"thinner" if level<0 else "thicker"]
			if item.get("standardSeconds"):
				cell.tooltip_text += "\nStandard medium cut    "+Recipe.cook_time(item.standardSeconds)
	# Both tabs keep the same row order and scroll position on a stock refresh.
	var y:=0.
	for protein in rows:
		for line in [rows[protein],whole_rows[protein]]:line.panel.position.y=y
		y+=rows[protein].panel.size.y+10.
	cuts_list.custom_minimum_size=Vector2(808,maxf(0.,y-10.))
	for item in data.get("ingredients",[]):
		var bulk: Dictionary = packs[item.ingredient]
		var tray: Dictionary = trays[item.ingredient]
		tray.name_label.text = item.label
		tray.label = item.label
		tray.price = int(item.unitCents)
		bulk.price = int(item.wholeCents)
		bulk.yield_count = int(item.yieldCount)
		bulk.saving = tray.price*bulk.yield_count-bulk.price
		var bulk_due := 0
		var tray_due := 0
		for delivery in data.pending:
			for lot in delivery.items:
				if lot.get("ingredient")!=item.ingredient:continue
				bulk_due += int(lot.get("whole",0))
				tray_due += int(lot.get("portions",0))
		bulk.rate.text = _money(bulk.price)+"   ·   "+("%d due"%bulk_due if bulk_due else "Save up to 20%")
		tray.rate.text = _money(tray.price)+"   ·   %dd"%item.qualityDays+("   ·   %d due"%tray_due if tray_due else "")
		bulk.rate.tooltip_text = "Slice one pack into 3–%d portions. Accurate cuts save %s per pack."%[bulk.yield_count,_money(bulk.saving)]
		tray.rate.tooltip_text = "Prepped trays skip slicing. Best in the first %d days."%item.qualityDays
		for rate in [bulk.rate,tray.rate]:rate.mouse_filter = Control.MOUSE_FILTER_PASS
	for bin in data.get("pantry",[]):
		var tray: Dictionary = trays[bin.ingredient]
		var plan:Dictionary=data.get("prepTargets",{}).get("ingredients",{}).get(bin.ingredient,{})
		if plan:
			tray.name_label.text="%s  ·  Target %d"%[bin.ingredient.capitalize(),plan.target]
			tray.name_label.add_theme_font_size_override("font_size",17)
			tray.panel.tooltip_text=Goal.details(plan)
		tray.available.text = "%d pack%s  ·  %d ready"%[bin.whole,"" if int(bin.whole)==1 else "s",bin.portions]
		tray.available.add_theme_color_override("font_color",MID if int(bin.portions)+int(bin.whole)>0 else CORAL)
		tray.available.tooltip_text=preload("res://scripts/produce_drawer.gd").stock_label(bin)
		tray.available.mouse_filter=Control.MOUSE_FILTER_PASS
	_refresh_freshness()
	var terms := PackedStringArray()
	for option in data.shipping:
		var method: Dictionary = shipping[option.id]
		method.hours = int(option.hours)
		method.fee = int(option.feeCents)
		method.eta.text = "%d hours"%option.hours if int(option.hours)!=1 else "1 hour"
		method.cost.text = _money(method.fee) if method.fee else "Free"
		method.button.visible = not data.firstOrder
		terms.append("%dh %s"%[option.hours,"$%d"%(method.fee/100.) if method.fee else "free"])
	summary.text = "    ·    ".join(terms)
	immediate.visible = data.firstOrder
	if data.firstOrder:selected = "standard"
	_show_deliveries()
	_update_totals()

func _refresh_freshness() -> bool:
	var expired := false
	for bin in data.get("pantry",[])+data.get("meatDates",[]):
		var is_meat: bool = bin.has("protein")
		var wasted := int(bin.wasted)
		var waste := "%d wasted"%wasted if wasted else ""
		var lines := [rows[bin.protein],whole_rows[bin.protein]] if is_meat else [trays[bin.ingredient]]
		for line in lines:
			var whole:bool=line==lines[1] if is_meat else bin.get("wholeExpiresAt")!=null and (bin.get("expiresAt")==null or bin.wholeExpiresAt<bin.expiresAt)
			var end=bin.get("wholeExpiresAt" if whole else "expiresAt")
			var color := MID
			var caption := ""
			if end!=null:
				var minutes:=ceili((int(end)-epoch-Time.get_ticks_msec())/60000.)
				expired=expired or minutes<=0
				var count:=int(bin.wholeExpiring if whole else bin.expiring)
				caption=preload("res://scripts/freshness_clock.gd").expiry(count,minutes)
				if whole and not is_meat:caption="Packs · "+caption
				if minutes>0 and wasted:caption+="  ·  "+waste
				color=CORAL if preload("res://scripts/freshness_clock.gd").fading(bin,minutes,whole) else SEA
			elif wasted:
				caption=waste
				color=CORAL
			elif not is_meat:
				caption="Out of stock"
			if is_meat:line.available.position.y = 9 if caption.is_empty() else -2
			var label: Label = line.freshness
			label.text = caption
			label.add_theme_color_override("font_color",color)
			label.add_theme_font_size_override("font_size",13 if caption.length()>23 else 15)
			label.tooltip_text = caption if is_meat or not line.available.tooltip_text else caption+"\n"+line.available.tooltip_text
			label.mouse_filter = Control.MOUSE_FILTER_PASS
	return expired

func _move(amount: int) -> void:
	page += amount
	_show_deliveries()

func _show_deliveries() -> void:
	if data.is_empty():return
	var total: int = data.pending.size()
	page = clampi(page,0,maxi(total-1,0))
	for control in [previous,following,index_label]:control.visible = total>1
	previous.disabled = page==0
	following.disabled = page>=total-1
	index_label.text = "%d / %d"%[page+1,total]
	orders_detail.add_theme_font_size_override("font_size",18)
	starter.visible=data.has("starterBasket") and data.get("firstOrder",false) and not total
	if starter.visible:
		var plan: Dictionary=data.starterBasket
		orders_title.text="Opening order"
		orders_body.text="%d sealed portions   ·   %s"%[plan.portions,_money(plan.totalCents)]
		starter.text="Fill cart for opening"
		orders_detail.text="Based on your saved menu and local demand. A busy dinner can use more. Add whole cuts for your crew to slice, or extra ready portions that keep between shifts."
		return
	if not total:
		orders_title.text = "No deliveries in transit"
		orders_body.text = "Stock your first service" if data.firstOrder else "Plan the next service"
		orders_detail.text = "Mix cuts and ingredients in one basket. Each whole cut or bulk pack counts as 5 of the 500 portions per order. Prepped ingredients skip slicing and start their freshness timer on delivery."
		return
	var order: Dictionary = data.pending[page]
	var mins := maxi(0,ceili((int(order.dueAt)-epoch-Time.get_ticks_msec())/60000.))
	var eta := "%d h %02d min"%[floori(mins/60.),mins%60] if mins>=60 else "%d min"%mins
	orders_title.text = "%s delivery"%str(order.shipping).capitalize()
	orders_body.text = ("Arrives in "+eta if mins else "Arriving now")+"    ·    "+_money(order.totalCents)+" paid"
	var cuts := PackedStringArray()
	var whole := PackedStringArray()
	var raw := PackedStringArray()
	var prepped := PackedStringArray()
	for item in order.items:
		if item.has("ingredient"):
			var label: String = trays[item.ingredient].label
			if item.has("whole"):raw.append("%s × %d"%[label,item.whole])
			else:prepped.append("%s × %d"%[label,item.portions])
		elif item.has("whole"):whole.append("%s × %d"%[whole_rows[item.protein].name_label.text,item.whole])
		else:cuts.append("%s × %d"%[rows[item.protein].name_label.text,item.portions])
	var lines := PackedStringArray()
	if cuts:lines.append("Ready     "+"    ·    ".join(cuts))
	if whole:lines.append("Whole    "+"    ·    ".join(whole))
	if raw:lines.append("Packs      "+"    ·    ".join(raw))
	if prepped:lines.append("Prepped    "+"    ·    ".join(prepped))
	if lines.size()>3:orders_detail.add_theme_font_size_override("font_size",16)
	orders_detail.text = "\n".join(lines)

func _process(_delta: float) -> void:
	if data.is_empty() or busy or stale:return
	var now := Time.get_ticks_msec()
	if now<next_tick:return
	next_tick = now+1000
	_show_deliveries()
	var expired := _refresh_freshness()
	if request.is_empty() and not loading and (expired or now>=next_refresh or data.pending.any(func(order):return int(order.dueAt)<=epoch+now)):
		_load_stock()

func _typed(text: String, entry: Dictionary) -> void:
	var field: LineEdit = entry.count
	if text!="" and (not text.is_valid_int() or text.to_int()<0):
		field.text = str(entry.qty)
		field.caret_column = field.text.length()
		return
	entry.qty = text.to_int()
	last_notice = ""
	_update_totals()

func _commit(entry: Dictionary) -> void:
	entry.count.text = str(entry.qty)

func _total(group: Dictionary) -> int:
	var number := 0
	for row in group.values():number += int(row.qty)
	return number

func _add(entry: Dictionary, increment: int) -> void:
	entry.qty = maxi(0,entry.qty+increment)
	_commit(entry)
	last_notice = ""
	_update_totals()

func _reset() -> void:
	for line in rows.values()+whole_rows.values()+packs.values()+trays.values():
		line.qty = 0
		_commit(line)
	last_notice = ""
	_update_totals()

func _choose(method: String) -> void:
	selected = method
	last_notice = ""
	_update_totals()

func _message(text: String,warning := false) -> void:
	note.text = text
	note.add_theme_color_override("font_color",Color("ffd6a0") if warning else Color("cef6e9"))

func _update_totals() -> void:
	var meats := _total(rows)
	var uncut := _total(whole_rows)
	var ingredients := _total(trays)+_total(packs)
	var ready_total := meats+_total(trays)
	var whole := uncut+_total(packs)
	ready_tab.text = "Ready portions"+("  ·  %d"%meats if meats else "")
	whole_tab.text = "Whole cuts"+("  ·  %d"%uncut if uncut else "  ·  −20%")
	ingredients_tab.text = "Ingredients"+("  ·  %d"%ingredients if ingredients else "")
	var count := ready_total
	var saved := 0
	for line in whole_rows.values()+packs.values():
		count += line.qty*line.yield_count
		saved += line.qty*line.saving
	var sum := 0
	var editing: bool = not busy and request.is_empty() and data.get("eligible",false)==true
	for row in rows.values()+whole_rows.values()+packs.values()+trays.values():
		sum += int(row.qty)*int(row.price)
		row.count.editable = editing
		row.minus.disabled = not editing or row.qty<=0
		row.plus.disabled = not editing or count+row.yield_count>LIMIT
		for b in row.shortcuts:
			b.disabled = not editing or count+int(b.text)*row.yield_count>LIMIT
	for id in shipping:
		var option: Dictionary = shipping[id]
		var active: bool = id==selected
		option.button.disabled = not editing
		UI.skin(option.button,MINT if active else Color("22526e"),MINT if active else Color("47728a"),Color("afe2d6") if active else Color("31637c"),20)
		for l in [option.title,option.eta,option.cost]:l.add_theme_color_override("font_color",INK if active else WHITE)
	back.disabled = busy
	refresh.disabled = loading or busy or not request.is_empty()
	reset.disabled = not editing or count==0
	starter.disabled = not editing or loading or stale or count>0
	starter.text = "Reset to fill cart" if count>0 else "Fill cart for opening"
	var shipping_cost := 0 if data.get("firstOrder",false) or not count else int(shipping[selected].fee)
	var total := sum+shipping_cost
	var left := int(data.treasuryCents)-total if data.get("treasuryCents")!=null else 0
	units.text = "%d ready + %d whole"%[ready_total,whole] if whole else "%d ready portion%s"%[ready_total,"" if ready_total==1 else "s"]
	savings.text = "%d portions after prep   ·   Save %s"%[count,_money(saved)] if whole else "Up to %d portions per order"%LIMIT
	if _total(packs):savings.text = "Up to %d portions   ·   Save up to %s"%[count,_money(saved)]
	food.text = _money(sum)
	fee.text = "—" if not count else _money(shipping_cost) if shipping_cost else "Free"
	due.text = _money(total)
	remainder.text = "Funds after order   "+_money(left) if data.get("eligible") else ""
	remainder.add_theme_color_override("font_color",Color("ffd6a0") if left<0 else WHITE)
	pay.text = "Ordering…" if busy else "Check order" if request else "Place order"
	pay.disabled = loading or busy or (request.is_empty() and (not editing or count==0 or count>LIMIT or left<0 or stale))
	if busy:_message("Confirming your order with the supplier…")
	elif request:_message("Delivery status unknown. Check this order again before leaving.",true)
	elif data.is_empty():_message("Checking restaurant funds…")
	elif not data.eligible:_message("Only the restaurant owner or Chef can order stock.",true)
	elif stale:_message("Refresh to check the latest stock.",true)
	elif count>LIMIT:_message("Reduce the order to 500 portions or fewer.",true)
	elif left<0:_message("The restaurant needs %s more."%_money(-left),true)
	elif last_notice:_message(last_notice)
	elif not count:_message("Use Fill cart for opening or choose your own quantities." if starter.visible else "Select quantities for your order.")
	elif data.firstOrder and meats+uncut==0:_message("Include protein for opening day. Your next delivery takes at least an hour.",true)
	else:_message("Paid from restaurant funds.\n"+("Delivery is immediate." if data.firstOrder else "Delivery in "+shipping[selected].eta.text+"."))

func _buy() -> void:
	if busy or pay.disabled:return
	if request.is_empty():
		var items := []
		for key in rows:
			if rows[key].qty>0:items.append({"protein":key,"portions":rows[key].qty})
			if whole_rows[key].qty>0:items.append({"protein":key,"whole":whole_rows[key].qty})
		for key in PANTRY:
			if packs[key].qty>0:items.append({"ingredient":key,"whole":packs[key].qty})
			if trays[key].qty>0:items.append({"ingredient":key,"portions":trays[key].qty})
		request = {"requestId":Crypto.new().generate_random_bytes(16).hex_encode(),"shipping":selected,"items":items,"firstOrder":data.firstOrder}
	busy = true
	_update_totals()
	game.api.post_json(_route(),request,_ordered)

func _ordered(ok: bool,result: Dictionary,code: int) -> void:
	if not is_inside_tree():return
	busy = false
	if not ok:
		if code>0 and code<500:
			request = {}
			last_notice = result.get("error",{}).get("message","Could not order. Check stock and funds.")
			_load_stock()
		_update_totals()
		return
	request = {}
	var receipt: Dictionary = result.receipt
	_reset()
	page = 0
	for i in result.pending.size():
		if result.pending[i].id==receipt.id:page = i
	last_notice = "Delivered to the kitchen." if receipt.instant else "Order placed. Track it under deliveries."
	last_notice += "\n"+_money(receipt.totalCents)+" paid by the restaurant."
	_show_stock(result)

func close() -> void:
	if busy:return
	if game.menu_window==self:game.menu_window = null
	hide()
	dismissed.emit()
	queue_free()

# Use the same art as the slicing board.
class Produce:
	extends "res://scripts/kitchen_games.gd"
	var ingredient_id: String
	func _draw() -> void:
		var center := size*.5
		draw_circle(center+Vector2(0,3),31,Color("d0e1e7"),true,-1,true)
		draw_circle(center,31,Color.WHITE,true,-1,true)
		draw_circle(center,27,Color("9acbd1"),false,1.5,true)
		_ingredient(INGREDIENTS.find(ingredient_id.capitalize()),center,.39,-.14)

# Draw the cuts as raw stock, distinct from the finished menu plates.
class Cut:
	extends Control
	var protein: String
	var whole := false
	func _draw() -> void:
		var center := Vector2(44,43)
		draw_circle(center+Vector2(0,4),41,Color("d0e1e7"),true,-1,true)
		draw_circle(center,41,Color.WHITE,true,-1,true)
		draw_circle(center,36,Color("9acbd1"),false,1.7,true)
		draw_circle(center,29,Color("e5f2ef"),true,-1,true)
		var meat := preload("res://scripts/protein_drawer.gd").raw_color(protein)
		var fat := meat.lerp(Color("fff6d9"),.82)
		var edge := meat.darkened(.45)
		if whole:
			draw_set_transform(center,-.53,Vector2.ONE)
			if protein=="patty":
				for sign_x in [-1,1]:
					draw_colored_polygon(PackedVector2Array([Vector2(sign_x*23,0),Vector2(sign_x*33,-7),Vector2(sign_x*33,7)]),edge)
				draw_style_box(UI.box(meat,edge,11,2),Rect2(-27,-15,54,30))
				draw_style_box(UI.box(Color("ffd892"),fat,4),Rect2(-11,-15,22,30))
				draw_line(Vector2(-7,1),Vector2(7,1),edge,3,true)
				draw_line(Vector2(-6,6),Vector2(6,6),edge,1,true)
				draw_line(Vector2(-21,-8),Vector2(21,-8),Color("ffedd4aa"),3,true)
			else:
				var width := 18 if protein=="steak" else 12
				draw_style_box(UI.box(meat,edge,12,2),Rect2(-29,-width,58,width*2))
				draw_line(Vector2(-23,-width+4),Vector2(20,-width+4),fat,4,true)
				draw_set_transform(center+Vector2(-18,11),-.53,Vector2(.51,1))
				draw_circle(Vector2.ZERO,width,meat.lightened(.18),true,-1,true)
				draw_circle(Vector2.ZERO,width,fat,false,2,true)
				draw_polyline(PackedVector2Array([Vector2(0,-width),Vector2(3,-2),Vector2(-4,width)]),fat,2,true)
				draw_set_transform(center,-.53,Vector2.ONE)
				for x in [-7,6,19]:
					draw_line(Vector2(x,-width),Vector2(x,width),Color("fff0ce"),2,true)
			return
		if protein=="patty":
			draw_circle(center+Vector2(0,3),27,edge,true,-1,true)
			draw_circle(center,27,Color("a7483e"),true,-1,true)
			draw_circle(center,24,meat,true,-1,true)
			for i in 27:
				var p := center+Vector2.from_angle(i*2.4)*sqrt(i+1)*4.1
				draw_line(p,p+Vector2(2,-1.4),fat if i%4==0 else Color("ed7e64"),2.4,true)
		else:
			draw_set_transform(center,-.46,Vector2.ONE)
			var long_cut := protein in ["steak","tuna","salmon","trout","fish","swordfish"]
			var shape := PackedVector2Array()
			for i in 52:
				var a := i*TAU/52.
				var p := Vector2.from_angle(a)
				p.x *= 31 if long_cut else 24
				p.y *= (18-6*cos(a)) if long_cut else 22
				shape.append(p)
			for offset in [5,0]:
				draw_set_transform(center+Vector2(0,offset),-.46,Vector2.ONE)
				draw_colored_polygon(shape,edge if offset else meat)
				draw_polyline(shape,fat if offset==0 else edge,3,true)
			draw_arc(Vector2(-7,-2),13,2.95,5.9,20,meat.lightened(.27),3,true)
			draw_polyline(PackedVector2Array([Vector2(-10,20),Vector2(-5,9),Vector2(4,5),Vector2(8,-3),Vector2(18,-7)]),fat,2,true)
			draw_line(Vector2(8,-3),Vector2(5,-11),fat,1.8,true)
			if long_cut:draw_line(Vector2(10,12),Vector2(17,6),meat.lightened(.27),3,true)
