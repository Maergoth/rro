extends Control
## Opened directly from Career or on top of an unsaved service menu.
signal dismissed
const UI = preload("res://scripts/atlas_ui.gd")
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
const CUTS := {"patty":"Burger patty", "steak":"Steak", "medallion":"Medallion"}
const BINS := [-12,-6,0,6,12]

var game
var restaurant_id: String
var card: Panel
var back: Button
var refresh: Button
var balance: Label
var hint: Label
var rows: Dictionary = {}
var whole_rows: Dictionary = {}
var ready_tab: Button
var whole_tab: Button
var middle: Label
var heading: Label
var buying_whole := false
var savings: Label
var deliveries: Panel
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
	UI.mark(card,"cart",44,37,46,SEA)
	UI.text(card,Rect2(109,23,408,63),"Kitchen stock",39,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	ready_tab = button(card,Rect2(42,83,195,44),"Ready portions",_tab.bind(false),17)
	whole_tab = button(card,Rect2(245,83,189,44),"Whole cuts",_tab.bind(true),17)
	hint = UI.text(card,Rect2(451,79,405,53),"Checking the walk-in…",16,MID,650)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	balance = UI.text(card,Rect2(540,31,422,49),"",21,INK,780,RIGHT)
	refresh = button(card,Rect2(984,31,133,49),"Refresh",_load_stock,18)
	back = button(card,Rect2(1132,31,178,49),"Back to menu" if from_menu else "Done",close,18,INK,WHITE)
	UI.text(card,Rect2(48,131,239,29),"CUT  /  MENU ITEM",15,MID,840)
	middle = UI.text(card,Rect2(321,131,282,29),"",15,MID,840,CENTER)
	heading = UI.text(card,Rect2(611,131,230,29),"",15,MID,840,CENTER)
	for protein in CUTS:
		_build_row(protein,false)
		_build_row(protein,true)
	_build_deliveries()
	_build_checkout()
	_tab(false)
	_load_stock()

func _tab(whole: bool) -> void:
	buying_whole = whole
	for tab in [ready_tab,whole_tab]:
		var active: bool = (tab==whole_tab)==whole
		UI.skin(tab,SEA if active else PALE,SEA if active else PALE,Color("008f97") if active else MINT,22)
		for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
			tab.add_theme_color_override(key,WHITE if active else INK)
	for protein in rows:
		rows[protein].panel.visible = not whole
		whole_rows[protein].panel.visible = whole
	middle.text = "STOCK  /  SAVINGS" if whole else "PORTIONS BY THICKNESS"
	heading.text = "ORDER WHOLE CUTS" if whole else "ORDER PORTIONS"
	hint.text = "Slice each whole cut into 5 portions before grilling. Save 20% per portion." if whole else "Ready to grill. Buy at least 5 of one cut to get all five thicknesses."
	if data.is_empty():hint.text = "Checking the walk-in…"
	if stale:hint.text = "Stock unavailable. Refresh to reconnect."

func _build_row(protein: String, whole: bool) -> void:
	var group := whole_rows if whole else rows
	var i := group.size()
	var row := panel(card,Rect2(42,164+i*132,808,122),Color("eff7fa"))
	var cut := Cut.new()
	cut.protein = protein
	cut.whole = whole
	cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(row,cut,Rect2(10,18,88,88))
	var name_label := UI.text(row,Rect2(105,10,185,37),"—" if whole else CUTS[protein],20 if whole else 23,INK,850)
	var meal := UI.text(row,Rect2(105,45,179,28),"",16,MID,620)
	var rate := UI.text(row,Rect2(105,77,180,32),"",18,SEA,760)
	var available := UI.text(row,Rect2(280,9,279,33),"—",18,INK,780,CENTER)
	var line := {"panel":row,"meal":meal,"rate":rate,"available":available,"name_label":name_label,
		"price":0,"qty":0,"yield_count":1,"saving":0,"shortcuts":[]}
	group[protein] = line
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
	line.minus = button(row,Rect2(581,16,44,44),"−",_add.bind(line,-1),24,WHITE)
	line.plus = button(row,Rect2(742,16,44,44),"+",_add.bind(line,1),24,WHITE)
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
	UI.place(row,count,Rect2(632,16,103,44))
	line.count = count
	count.text_changed.connect(_typed.bind(line))
	count.focus_exited.connect(_commit.bind(line))
	count.text_submitted.connect(func(_s):count.release_focus())
	var increments := [2,5,10] if whole else [10,25,50]
	for increment in increments:
		line.shortcuts.append(button(row,Rect2(581+line.shortcuts.size()*70,71,65,35),"+%d"%increment,_add.bind(line,increment),16,Color("d3e9ef")))

func _build_deliveries() -> void:
	deliveries = panel(card,Rect2(42,572,808,200),Color("e3f6f1"),27)
	UI.mark(deliveries,"clock",25,22,29,SEA)
	orders_title = UI.text(deliveries,Rect2(66,14,533,44),"Deliveries",24,INK,830)
	previous = button(deliveries,Rect2(621,16,40,40),"",_move.bind(-1),17,WHITE)
	UI.mark(previous,"left",9,9,22,INK)
	index_label = UI.text(deliveries,Rect2(664,16,77,40),"",16,MID,760,CENTER)
	following = button(deliveries,Rect2(743,16,40,40),"",_move.bind(1),17,WHITE)
	UI.mark(following,"right",9,9,22,INK)
	orders_body = UI.text(deliveries,Rect2(26,60,758,39),"",21,SEA,800)
	orders_detail = UI.text(deliveries,Rect2(26,99,752,84),"",18,MID,610)
	orders_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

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
	UI.text(immediate,Rect2(22,57,350,59),"Your first order arrives right away.\nThe restaurant pays only for the cuts.",17,INK,620)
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

func _show_stock(result: Dictionary) -> void:
	data = result
	epoch = int(data.serverTime)-Time.get_ticks_msec()
	next_refresh = Time.get_ticks_msec()+15000
	_tab(buying_whole)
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
		row.meal.text = item.label
		row.rate.text = _money(row.price)+" each"
		var whole: Dictionary = whole_rows[item.protein]
		whole.name_label.text = item.wholeLabel
		whole.meal.text = item.label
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
			quantities[int(lot.thickness)] = int(lot.portions)
		for delivery in data.pending:
			for lot in delivery.items:
				if lot.protein!=item.protein:continue
				incoming += int(lot.get("portions",0))
				whole_due += int(lot.get("whole",0))
		whole.available.text = ("%d uncut"%uncut)+("   ·   %d due"%whole_due if whole_due else "")
		whole.available.add_theme_color_override("font_color",SEA if uncut else MID)
		row.available.text = ("%d in stock"%stock if stock else "Sold out")+("   ·   %d due"%incoming if incoming else "")
		row.available.add_theme_color_override("font_color",SEA if stock else CORAL)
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
				cell.tooltip_text += "\nStandard medium cut    %.1f s"%item.standardSeconds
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
	if not total:
		orders_title.text = "No deliveries in transit"
		orders_body.text = "Stock your first service" if data.firstOrder else "Plan the next service"
		orders_detail.text = "Mix ready portions and whole cuts in one order. Your quantities stay in the basket when you switch. Each whole cut counts as 5 of the 500 portions per order."
		return
	var order: Dictionary = data.pending[page]
	var mins := maxi(0,ceili((int(order.dueAt)-epoch-Time.get_ticks_msec())/60000.))
	var eta := "%d h %02d min"%[floori(mins/60.),mins%60] if mins>=60 else "%d min"%mins
	orders_title.text = "%s delivery"%str(order.shipping).capitalize()
	orders_body.text = ("Arrives in "+eta if mins else "Arriving now")+"    ·    "+_money(order.totalCents)+" paid"
	var cuts := PackedStringArray()
	var whole := PackedStringArray()
	for item in order.items:
		if item.has("whole"):whole.append("%s × %d"%[whole_rows[item.protein].name_label.text,item.whole])
		else:cuts.append("%s × %d"%[CUTS[item.protein],item.portions])
	var lines := PackedStringArray()
	if cuts:lines.append("Ready     "+"    ·    ".join(cuts))
	if whole:lines.append("Whole    "+"    ·    ".join(whole))
	orders_detail.text = "\n".join(lines)

func _process(_delta: float) -> void:
	if data.is_empty() or busy or stale:return
	var now := Time.get_ticks_msec()
	if now<next_tick:return
	next_tick = now+1000
	_show_deliveries()
	if request.is_empty() and not loading and (now>=next_refresh or data.pending.any(func(order):return int(order.dueAt)<=epoch+now)):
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
	for line in rows.values()+whole_rows.values():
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
	var ready_total := _total(rows)
	var whole := _total(whole_rows)
	ready_tab.text = "Ready portions"+("  ·  %d"%ready_total if ready_total else "")
	whole_tab.text = "Whole cuts"+("  ·  %d"%whole if whole else "  ·  −20%")
	var count := ready_total
	var saved := 0
	for line in whole_rows.values():
		count += line.qty*line.yield_count
		saved += line.qty*line.saving
	var sum := 0
	var editing: bool = not busy and request.is_empty() and data.get("eligible",false)==true
	for row in rows.values()+whole_rows.values():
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
	var shipping_cost := 0 if data.get("firstOrder",false) or not count else int(shipping[selected].fee)
	var total := sum+shipping_cost
	var left := int(data.treasuryCents)-total if data.get("treasuryCents")!=null else 0
	units.text = "%d ready + %d whole"%[ready_total,whole] if whole else "%d ready portion%s"%[ready_total,"" if ready_total==1 else "s"]
	savings.text = "%d portions after prep   ·   Save %s"%[count,_money(saved)] if whole else "Up to %d portions per order"%LIMIT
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
	elif not count:_message("Select quantities for your order.")
	else:_message("Paid from restaurant funds.\n"+("Delivery is immediate." if data.firstOrder else "Delivery in "+shipping[selected].eta.text+"."))

func _buy() -> void:
	if busy or pay.disabled:return
	if request.is_empty():
		var items := []
		for key in rows:
			if rows[key].qty>0:items.append({"protein":key,"portions":rows[key].qty})
			if whole_rows[key].qty>0:items.append({"protein":key,"whole":whole_rows[key].qty})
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

# Draw the three cuts as raw stock, distinct from the finished menu plates.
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
		var meat := Color("c44c45")
		var fat := Color("ffcfad")
		var edge := Color("783a3c")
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
				draw_circle(Vector2.ZERO,width,Color("eb7660"),true,-1,true)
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
			var long_cut := protein=="steak"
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
			draw_arc(Vector2(-7,-2),13,2.95,5.9,20,Color("f68c74"),3,true)
			draw_polyline(PackedVector2Array([Vector2(-10,20),Vector2(-5,9),Vector2(4,5),Vector2(8,-3),Vector2(18,-7)]),fat,2,true)
			draw_line(Vector2(8,-3),Vector2(5,-11),fat,1.8,true)
			if long_cut:draw_line(Vector2(10,12),Vector2(17,6),Color("f68c74"),3,true)
