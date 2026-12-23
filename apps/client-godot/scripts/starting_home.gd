extends Control
## Browse the server's current housing offers without opening or buying a home.
## Only the final character checkout commits the address and charge.
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/housing_art.gd")
const Globe=preload("res://scripts/world_globe.gd")
const Finance=preload("res://scripts/home_finance.gd")
const Parcels=preload("res://scripts/parcel_picker.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c80")
const MID:=Color("466d81")
const PAPER:=Color("fbfeff")
const ICE:=Color("e6f3f7")
const MINT:=Color("d7f7ee")
const LIME:=Color("beef69")
const CORAL:=Color("a23e25")
const GOLD:=Color("ffe3a1")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const MODES:={
	"family":["Live with parents","cottage","Share a furnished home. Your parents handle the decorating."],
	"rent":["Rent","loft","Furnish a rental and pay by the week."],
	"buy":["Buy","estate","Own your home and change the floor plan."],
	"build":["Build","plot","Buy a lot and pay for construction as you build."]
}
const AREAS:={"country":"Country","suburb":"Suburbs","city":"City"}
const COUNTRIES:={"us":"USA","ca":"Canada","mx":"Mexico","gb":"UK","fr":"France","jp":"Japan"}

var game
var cash:int
var offers:Array
var sizes:Array
var parcel:Dictionary={}
var quoted:Array=[]
var picker:Parcels
var stack:VBoxContainer
var scroll:ScrollContainer
var family_rate:String
var mode:=""
var country:Dictionary
var region:Dictionary
var area:="suburb"
var selected:Dictionary
var globe:Globe
var areas_by_region:Dictionary
var page:Control
var details:Panel
var flags:Dictionary
var controls:Dictionary
var rows:Dictionary
var busy:=false
var quote:Panel

func setup(host) -> void:
	game=host
	cash=game.character_draft.wallet.cashCents
	var options:Dictionary=game.bootstrap.housingOptions
	offers=options.listings
	sizes=options.get("parcelSizes",[])
	family_rate="%d%% of shift income"%options.incomePercent
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Keep the view through the windshield live behind the road atlas.
	UI.block(self,Rect2(0,0,1600,900),Color("071c2a94"))
	var funds:=panel(self,Rect2(1224,34,315,65),INK,33)
	UI.text(funds,Rect2(0,0,315,65),UI.money(cash)+"   available",22,PAPER,760,CENTER)
	show_options()

func panel(parent:Control,bounds:Rect2,fill:Color,radius:=30) -> Panel:
	var box:=Panel.new()
	box.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	UI.place(parent,box,bounds)
	return box

func button(parent:Control,bounds:Rect2,caption:String,action:Callable,fill:=ICE,pt:=18) -> Button:
	var b:=UI.button(parent,bounds,caption,action,pt)
	UI.skin(b,fill,Color.TRANSPARENT,fill.lerp(Color("8be1d8"),.38),23)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,23,3))
	b.add_theme_stylebox_override("disabled",UI.box(ICE,Color.TRANSPARENT,23))
	b.add_theme_color_override("font_disabled_color",MID)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,INK)
	return b

func new_page(title:String) -> void:
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=Control.new()
	page.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,page,Rect2(0,0,1600,900))
	controls.clear()
	flags.clear()
	rows.clear()
	var caption:="Back" if mode else "Step out"
	controls.back=UI.back_button(page,Rect2(61,39,182,54),back,caption)
	UI.text(page,Rect2(270,21,929,86),title,48,PAPER,810,HORIZONTAL_ALIGNMENT_LEFT,true)

func back() -> void:
	if busy:return
	if is_instance_valid(picker):
		picker.back()
		return
	if is_instance_valid(quote):
		quote.queue_free()
		quote=null
		page.show()
		controls.loan.grab_focus()
		return
	if mode:show_options()
	else:game.car_picker.step_out()

func matches(item:Dictionary,action:String) -> bool:
	match action:
		"rent":return item.id!="plot" and item.rentCents>0
		"buy":return item.id!="plot" and item.priceCents>0
		"build":return item.id=="plot" and item.priceCents>0
	return false

func starting_price(action:String) -> String:
	if action=="family":return family_rate
	var lowest:=0
	for item in offers:
		if matches(item,action):
			var amount:int=item.monthlyCents if action=="rent" else item.priceCents
			if not lowest or amount<lowest:lowest=amount
	if not lowest:return ""
	return "From "+UI.money(lowest)+(" / month" if action=="rent" else " to "+action)

func show_options() -> void:
	var previous:=mode
	mode=""
	new_page("Choose your first home")
	var index:=0
	for action in MODES:
		var spec:Array=MODES[action]
		var rate:=starting_price(action)
		var card:=button(page,Rect2(60+751*(index%2),152+360*floori(index/2.),729,331),"",open_map.bind(action),PAPER)
		controls[action]=card
		card.disabled=rate.is_empty()
		var tint:Color=[MINT,Color("dbeeff"),Color("ffebce"),Color("e9e3fb")][index]
		panel(card,Rect2(22,24,249,283),tint,23)
		Art.place(card,Rect2(23,80,246,167),{"id":spec[1]})
		UI.text(card,Rect2(300,38,400,52),spec[0],31,INK,870)
		UI.text(card,Rect2(301,93,401,44),rate if rate else "Unavailable",22,SEA,810)
		var info:=UI.text(card,Rect2(301,149,384,83),spec[2],20,MID,580)
		info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		info.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		if rate:
			UI.text(card,Rect2(301,241,313,51),"Choose a region" if action=="family" else "View on map",20,INK,790)
			UI.mark(card,"right",653,253,28,SEA)
		index+=1
	controls[previous if previous else "family"].grab_focus()

func open_map(action:String) -> void:
	if busy:return
	mode=action
	area="suburb" if mode=="family" else "country"
	selected={}
	parcel={}
	quoted=[]
	new_page({"family":"Your parents’ home","rent":"Homes for rent","buy":"Homes for sale","build":"Build your home"}[mode])
	# A neighborhood can fill up between characters on the same account.
	# Keep each map limited to the current set of available addresses.
	areas_by_region.clear()
	for item in offers:
		if mode!="family" and not matches(item,mode):continue
		if not areas_by_region.has(item.regionId):areas_by_region[item.regionId]=[]
		if item.area not in areas_by_region[item.regionId]:areas_by_region[item.regionId].append(item.area)
	var countries:=[]
	for source in game.bootstrap.world.countries:
		var regions:Array=source.regions.filter(func(r):return areas_by_region.has(r.id))
		if not regions.is_empty():countries.append({"id":source.id,"name":source.name,"regions":regions})
	if countries.is_empty():
		UI.text(page,Rect2(100,350,1400,84),"No homes available",30,PAPER,800,CENTER)
		return
	globe=Globe.new()
	globe.set_countries(countries)
	globe.country_selected.connect(show_country)
	globe.region_selected.connect(show_region)
	UI.place(page,globe,Rect2(0,103,824,664))
	var strip:=panel(page,Rect2(44,776,742,76),PAPER,38)
	var x:=10
	var first:Dictionary
	for id in Globe.ORDER:
		for entry in countries:
			if entry.id!=id or entry.regions.is_empty():continue
			if first.is_empty() or entry.regions.any(func(r):return r.id==region.get("id")):first=entry
			var w:=102 if id in ["us","gb"] else 124
			var flag:=button(strip,Rect2(x,10,w,56),"",show_country.bind(entry),PAPER)
			UI.flag(flag,id,13,18)
			UI.text(flag,Rect2(50,0,w-53,56),COUNTRIES[id],16,INK,740)
			flags[id]=flag
			x+=w+3
	show_country(first)

func show_country(entry:Dictionary) -> void:
	if busy:return
	country=entry
	for id in flags:
		UI.skin(flags[id],MINT if id==country.id else PAPER,Color.TRANSPARENT,ICE,23)
	var initial:Dictionary=country.regions[0]
	for candidate in country.regions:
		if candidate.id==region.get("id"):initial=candidate
	globe.show_country(country.id,initial.id)
	show_region(initial)

func show_region(entry:Dictionary) -> void:
	if busy:return
	if entry.get("id")!=region.get("id"):
		parcel={}
		quoted=[]
	region=entry
	var available:Array=areas_by_region[region.id]
	if area not in available:area=available[0]
	globe.region_id=entry.id
	globe.queue_redraw()
	rebuild()

func choose_area(key:String) -> void:
	if busy or key==area:return
	parcel={}
	quoted=[]
	area=key
	rebuild()

func open_lots() -> void:
	if busy or is_instance_valid(picker):return
	page.hide()
	picker=Parcels.new()
	UI.place(self,picker,Rect2(0,0,1600,900))
	picker.closed.connect(lot_chosen)
	picker.setup(game.api,region.id,region.name,area,sizes,selected.get("id",""),mode,parcel)

func lot_chosen(next:Dictionary,listings:Array) -> void:
	picker=null
	page.show()
	if next:
		parcel=next
		quoted=listings
		rebuild()
	controls.parcel.grab_focus()

func rebuild() -> void:
	if is_instance_valid(details):
		details.hide()
		details.queue_free()
	details=panel(page,Rect2(826,127,711,727),PAPER,37)
	UI.flag(details,country.id,34,33,41)
	UI.text(details,Rect2(91,16,580,58),country.name,29,INK,820)
	for group in ["regions","areas"]:
		var options:Array=country.regions if group=="regions" else AREAS.keys().filter(func(id):return id in areas_by_region[region.id])
		var width:=655./options.size()
		controls[group]={}
		for i in options.size():
			var choice=options[i]
			var district:bool=group=="regions"
			var key:String=choice.id if district else choice
			var caption:String=choice.name if district else AREAS[key]
			var current:bool=key==(region.id if district else area)
			var callback:=show_region.bind(choice) if district else choose_area.bind(key)
			var tab:=button(details,Rect2(32+i*width,80 if district else 137,width-8,48),caption,callback,LIME if current else ICE,17)
			controls[group][key]=tab
	rows.clear()
	var previous:String=selected.get("id","")
	selected={}
	if sizes:
		var caption:="Change lot    ·    "+Parcels.caption(parcel) if parcel else "Choose an address" if mode=="family" else "Choose a vacant lot & size"
		controls.parcel=button(details,Rect2(29,194,653,48),caption,open_lots,MINT if parcel else GOLD,18)
	if mode=="family":
		Art.place(details,Rect2(235,248,241,161),{"id":"cottage"})
		UI.text(details,Rect2(20,400,671,48),"Live with parents",29,INK,840,CENTER)
		UI.text(details,Rect2(20,444,671,41),family_rate+"   ·   No upfront cost",21,SEA,730,CENTER)
		UI.text(details,Rect2(20,496,671,71),"You can move out later.\nYou can’t edit your parents’ house.",19,MID,580,CENTER)
	else:
		scroll=ScrollContainer.new()
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus=true
		UI.place(details,scroll,Rect2(29,250,653,321))
		stack=VBoxContainer.new()
		stack.add_theme_constant_override("separation",6)
		scroll.add_child(stack)
		for item in (quoted if quoted else offers):
			if item.regionId!=region.id or item.area!=area or not matches(item,mode):continue
			if selected.is_empty() or item.id==previous:selected=item
			add_listing(item)
		if rows.has(previous):scroll.ensure_control_visible.call_deferred(rows[previous])
		if selected.is_empty():
			UI.text(details,Rect2(24,350,663,58),"No listings here",23,MID,740,CENTER)
	controls.erase("loan")
	var financed:=mode in ["buy","build"] and selected.has("terms")
	controls.confirm=button(details,Rect2(29,634,316 if financed else 653,66),"",confirm,LIME,21)
	if financed:controls.loan=button(details,Rect2(357,634,325,66),"",review_loan,MINT,18)
	controls.status=UI.text(details,Rect2(31,576,649,50),"",18,MID,660,CENTER)
	select(selected)

func add_listing(item:Dictionary) -> void:
	var price:=UI.money(item.monthlyCents)+" / month" if mode=="rent" else UI.money(item.priceCents)
	var info:="%d × %d tiles   ·   %d items   ·   %d %s per type"%[item.width,item.height,item.objectLimit,item.bonusSlots,"bonus" if item.bonusSlots==1 else "bonuses"]
	if item.id!="plot" and item.get("floorCount",1)>1:info="%d floors   ·   "%item.floorCount+info
	if mode=="build":
		Art.place(details,Rect2(238,247,235,155),item)
		UI.text(details,Rect2(24,392,663,51),item.name+"    ·    "+price,27,INK,820,CENTER)
		UI.text(details,Rect2(24,448,663,38),info,19,SEA,700,CENTER)
		var description:=UI.text(details,Rect2(24,489,663,78),item.description,18,MID,580,CENTER)
		description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		return
	var row:=button(stack,Rect2(),"",select.bind(item),ICE)
	row.custom_minimum_size=Vector2(631,69)
	Art.place(row,Rect2(4,3,93,62),item)
	UI.text(row,Rect2(107,3,319,34),item.name,20,INK,780)
	UI.text(row,Rect2(107,34,492,28),info,15,MID,630)
	UI.text(row,Rect2(418,3,207,34),price,19,SEA,790,RIGHT)
	rows[item.id]=row

func due() -> int:
	if selected.is_empty():return 0
	return int(selected.rentCents if mode=="rent" else selected.priceCents)

func select(item:Dictionary) -> void:
	if busy:return
	selected=item
	for id in rows:
		var active:bool=id==selected.id
		UI.skin(rows[id],MINT if active else ICE,SEA if active else Color.TRANSPARENT,Color("caedea"),18)
		rows[id].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,18,3))
	var amount:=due()
	var missing:=selected.is_empty() and mode!="family"
	var accept:Button=controls.confirm
	var status:Label=controls.status
	accept.disabled=missing or amount>cash
	accept.mouse_default_cursor_shape=CURSOR_ARROW if accept.disabled else CURSOR_POINTING_HAND
	accept.text="Choose "+region.name if mode=="family" else "Choose a home" if missing else "Choose "+selected.name
	if amount>cash:
		accept.text="Over budget"
		status.text=UI.money(amount-cash)+" more needed"
		status.add_theme_color_override("font_color",CORAL)
	else:
		status.add_theme_color_override("font_color",MID)
		status.text="" if not amount else ("First week   " if mode=="rent" else "Due now   ")+UI.money(amount)+"     ·     "+UI.money(cash-amount)+" left"
	if controls.has("loan"):
		var down:=int(selected.terms.downCents)
		accept.text="Cash   ·   "+UI.money(amount)
		controls.loan.text="Loan   ·   "+UI.money(down)+" down"
		controls.loan.disabled=down>cash
		if amount>cash:
			status.text=UI.money(down-cash)+" more needed for a loan" if down>cash else "Review a fixed loan for "+UI.money(selected.terms.paymentCents)+" / month"
			if down<=cash:status.add_theme_color_override("font_color",SEA)
	if sizes and not parcel and not missing:
		accept.text="Choose a lot"
		accept.disabled=false
		accept.mouse_default_cursor_shape=CURSOR_POINTING_HAND
		status.text="Pick a street address to continue." if mode=="family" else "Standard lot prices shown. Choose your lot to confirm the total."
		status.add_theme_color_override("font_color",MID)
		if controls.has("loan"):controls.loan.disabled=true

func review_loan() -> void:
	if busy or controls.loan.disabled or is_instance_valid(quote):return
	page.hide()
	quote=panel(self,Rect2(390,146,820,604),PAPER,36)
	UI.text(quote,Rect2(38,27,744,58),"Finance "+selected.name+"?",34,INK,830,CENTER)
	UI.text(quote,Rect2(38,87,744,42),(Parcels.caption(parcel) if parcel else region.name+"   ·   "+AREAS[area])+"   ·   Cash price "+UI.money(selected.priceCents),19,SEA,700,CENTER)
	var terms:=UI.text(quote,Rect2(50,130,720,255),Finance.schedule(selected.terms),20,INK,610)
	terms.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var remaining:=cash-int(selected.terms.downCents)
	UI.text(quote,Rect2(48,396,724,62),UI.money(remaining)+" left after the down payment",22,SEA,740,CENTER)
	controls.cancel=button(quote,Rect2(42,491,292,68),"Cancel",back)
	controls.finance=button(quote,Rect2(348,491,430,68),"Accept fixed loan",confirm.bind(true),LIME,21)
	controls.cancel.grab_focus()

func confirm(financed:=false) -> void:
	if busy or (controls.loan.disabled if financed else controls.confirm.disabled):return
	if sizes and not parcel:
		open_lots()
		return
	busy=true
	var intent:={"action":mode,"regionId":region.id,"area":area}
	if parcel:intent.parcel={"lot":parcel.lot,"shape":parcel.shape}
	if mode!="family":
		intent.listingId=selected.id
		intent.expectedCents=due()
	if financed:
		intent.expectedCents=int(selected.terms.downCents)
		Finance.apply(intent,selected)
		controls.finance.disabled=true
		controls.cancel.disabled=true
		controls.finance.text="Moving in…"
	if controls.has("loan"):controls.loan.disabled=true
	controls.confirm.disabled=true
	controls.status.text="Moving in…"
	game.car_picker.move_in(intent)

func failed(message:String) -> void:
	busy=false
	if is_instance_valid(quote):back()
	select(selected)
	controls.status.add_theme_color_override("font_color",CORAL)
	controls.status.text=message
