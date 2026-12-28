extends Control
## A plan of the actual lot, facing in from the entrance. At a car the
## directory folds away, leaving the real display and a draggable camera.
const Coach=preload("res://runtime3d/coach_finish.gd")
const Lot=preload("res://scripts/dealer_lot.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("0d2938")
const TEAL=Color("12465c")
const DARK=Color("071c2a")
const PALE=Color("bfdae2")
const WHITE=Color("fff9e9")
const SEA=Color("78edd1")
const GOLD=Color("ffca79")
const LIME=Color("c1f275")
const RARITIES={"Standard":SEA,"Rare":Color("81d3ff"),"Epic":Color("d6acff"),"Legendary":GOLD}
const PAGE_SIZE:=6
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT=HORIZONTAL_ALIGNMENT_RIGHT
var dealer
var inspecting:=false
var confirming:=false
var bike_choice:=false
var garage:=false
var drive_in:=false
var selected:=""
var loan:=false
var trade:=false
var note:=""
var clock:Label
var countdown:=-1
var table:Control
var buttons:Dictionary={}
var orbit:=.47
var distance:=5.2
var height:=1.42

func setup(owner_dealer,close_up:bool,repair_bay:=false) -> void:
	dealer=owner_dealer
	inspecting=close_up
	drive_in=repair_bay
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(layout)
	redraw()

func layout() -> void:
	if not table:return
	var k:=minf(size.x/1600.,size.y/900.)
	table.scale=Vector2.ONE*k
	table.position=(size-Vector2(1600,900)*k)*.5
	if bike_choice:
		var pos:Vector2=dealer.street.boarding_point()
		var lens:Camera3D=dealer.street.lens
		var at:=Vector3(pos.x,.62,pos.y)
		lens.look_at_from_position(at+Vector3(1.1,.68,2.12),at)
		lens.rotate_y(-atan(.337*minf(size.x/maxf(size.y,1.),16./9.)*tan(deg_to_rad(lens.fov*.5))))
	elif inspecting:camera()

func camera() -> void:
	var i:int=dealer.chosen
	var at:Vector2=dealer.entrance+Lot.location(i)
	var lens:Camera3D=dealer.street.lens
	var base:=float(dealer.shop.get("level",0.))
	var car:=Vector3(at.x,base+.75,at.y)
	var dir:=Vector3(-Lot.side(i)*cos(orbit),0.,sin(orbit))
	lens.position=Vector3(at.x,base+height,at.y)+dir*distance
	lens.position.z=minf(lens.position.z,dealer.entrance.y+32.52)
	lens.look_at(car,Vector3.UP)
	var aspect:=size.x/maxf(size.y,1.)
	lens.rotate_y(-atan(.337*minf(aspect,16./9.)*tan(deg_to_rad(lens.fov*.5))))

func drag(event:InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		# Stay on the aisle side of the two adjacent cars.
		orbit=clampf(orbit-Lot.side(dealer.chosen)*event.relative.x*.006,-.77,.77)
		height=clampf(height+event.relative.y*.007,.52,2.24)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(3.33,distance-.37)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(6.55,distance+.37)
	else:return
	camera()

func panel(parent:Control,bounds:Rect2,fill:Color,radius:=20) -> Panel:
	var box:=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,box,bounds)
	return box

func button(parent:Control,key:String,bounds:Rect2,caption:String,action:Callable,primary:=false) -> Button:
	var b:=UI.button(parent,bounds,caption,action,19)
	if primary:
		UI.skin(b,LIME,LIME,LIME.lightened(.22),14)
		for state in ["font_color","font_focus_color","font_hover_color","font_pressed_color","font_disabled_color"]:b.add_theme_color_override(state,INK)
	else:UI.skin(b,TEAL,Color("407082"),Color("245e73"),14)
	buttons[key]=b
	return b

func reset() -> void:
	garage=false
	confirming=false
	bike_choice=false
	loan=false
	trade=false
	selected=""
	note=""

func back() -> void:
	if dealer.committing():return
	if bike_choice:
		reset()
		dealer.street.update_camera()
		redraw()
	elif confirming:
		confirming=false
		loan=false
		trade=false
		redraw()
	elif garage:
		reset()
		redraw()
	else:dealer.close()

func choose(i:int) -> void:
	if dealer.committing() or confirming:return
	dealer.chosen=i
	if dealer.ledger:dealer.error=""
	redraw()

func inspect() -> void:
	inspecting=true
	dealer.guide(-1)
	dealer.show_car(dealer.chosen)
	redraw()

func confirm() -> void:
	confirming=true
	redraw()

func return_to_directory() -> void:
	inspecting=false
	dealer.street.city.update_camera()
	reset()
	redraw()

func manage(key:="") -> void:
	if dealer.committing() or not dealer.ledger:return
	reset()
	garage=true
	selected=key if key else dealer.current_car().get("sku",dealer.ledger.items[0].sku)
	redraw()

func _process(_delta:float) -> void:
	if not is_instance_valid(clock) or not dealer.ledger:return
	var seconds:=maxi(0,ceili((dealer.stock_due-Time.get_ticks_msec())/1000.))
	if seconds==countdown:return
	countdown=seconds
	if seconds<=0 and not dealer.pending:
		reset()
		dealer.request("view")
		return
	clock.text="New stock in %dh %02dm"%[floori(seconds/3600.),floori(seconds/60.)%60] if seconds>=60 else "New stock in %ds"%seconds

func bike() -> void:
	bike_choice=true
	redraw()

func bike_terms(board:Panel,busy:bool) -> void:
	UI.text(board,Rect2(32,35,470,34),"PICKUP CURB",18,SEA,840)
	UI.text(board,Rect2(32,89,470,57),"Used city bike",36,WHITE,820)
	UI.text(board,Rect2(32,152,470,48),"Free",28,SEA,800)
	for n in 3:
		var row:=panel(board,Rect2(30,237+n*75,474,66),DARK,12)
		UI.text(row,Rect2(19,0,268,66),["Physical Health at clock-in","Commute XP bonus","Monthly upkeep"][n],18,PALE,680)
		UI.text(row,Rect2(300,0,155,66),["−15","None","$0"][n],20,GOLD if n==0 else WHITE,800,RIGHT)
	UI.text(board,Rect2(30,488,475,93),"Taking the bike keeps your cash and ends your\nfirst-car offers. You can buy a car here later.",19,PALE,650)
	button(board,"take",Rect2(30,656,474,65),"Collecting…" if busy else "Take the free bike",dealer.request.bind("bike"),true).disabled=busy
	button(board,"cancel",Rect2(30,735,474,57),"Cancel",back).disabled=busy

func swatch(parent:Control,x:int,y:int,roll:int) -> void:
	if roll<=0:return
	var rim:=panel(parent,Rect2(x,y,22,16),PALE,6)
	panel(rim,Rect2(1,1,20,14),Coach.color(roll),5)
	if parent is Button:parent.tooltip_text=Coach.color_name(roll)

func directory() -> void:
	panel(table,Rect2(60,37,923,826),Color("0c2939fc"),28)
	UI.text(table,Rect2(267,64,503,58),dealer.branch_name(),40,WHITE,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	if dealer.first_visit:UI.text(table,Rect2(610,71,334,42),"6 offers   /   Free bicycle",18,PALE,720,RIGHT)
	UI.block(table,Rect2(99,139,844,2),Color("23495c"))
	UI.text(table,Rect2(102,153,370,34),"A    /    First-car offers" if dealer.first_visit else "A    /    Everyday",21,SEA,810)
	UI.text(table,Rect2(572,153,370,34),"B    /    Preview only" if dealer.first_visit else "B    /    Sport & touring",21,GOLD,810)
	var plan:=panel(table,Rect2(477,202,90,573),DARK,18)
	for n in range(2,13):UI.block(plan,Rect2(43,16+43*n,4,23),Color("32515e"))
	panel(plan,Rect2(6,9,78,71),TEAL,13)
	UI.text(plan,Rect2(6,10,78,32),"REPAIR",16,GOLD,840,CENTER)
	UI.text(plan,Rect2(6,39,78,33),"Drive in",15,WHITE,710,CENTER)
	for i:int in dealer.stock.size():
		var row:=5-i%6
		var tint:=SEA if i<6 else GOLD
		var model:Dictionary=dealer.stock[i]
		var pick:bool=dealer.chosen==i
		var v:Dictionary=dealer.offer(i)
		var bay:=button(table,"bay"+str(i),Rect2(99 if i<6 else 581,202+row*97,363,86),"",choose.bind(i))
		UI.skin(bay,Color("20505a") if pick else Color("153b4c"),tint if pick else Color("234c5e"),Color("285361"),13)
		panel(bay,Rect2(14,16,52,54),tint if pick else DARK,13)
		UI.text(bay,Rect2(14,15,52,54),Lot.number(i),21,INK if pick else tint,900,CENTER)
		swatch(bay,29,60,dealer.display_seed(i))
		UI.text(bay,Rect2(80,7,272,38),model.name,19,WHITE,780)
		var quote:Dictionary=dealer.offers.get(v.key,{})
		var terms:String=UI.money(quote.priceCents) if quote else "Preview"
		if dealer.owned(v.key):terms="Owned"
		var rarity:String=quote.get("rarity","Standard")
		var coat:String=dealer.catalog[v.key].finish
		var special:=coat in ["Matte","Rainbow Sheen"]
		if special:terms+="  ·  "+coat
		elif rarity!="Standard":terms+="    ·    "+rarity
		UI.text(bay,Rect2(80,43,244,31),terms,16 if special else 17,tint if rarity=="Standard" else RARITIES[rarity],710)
		bay.disabled=confirming or dealer.committing()
		if pick:UI.mark(bay,"right",324,32,23,tint)
	var pin:Vector2=dealer.street.position_2d-dealer.entrance
	var here:=Vector2(522.-clampf(pin.x/7.42,-1.,1.)*31.,clampf(733.-(pin.y-9.32)*97./Lot.STEP,214.,778.))
	panel(table,Rect2(here-Vector2(12,12),Vector2(24,24)),WHITE,12)
	panel(table,Rect2(here-Vector2(8,8),Vector2(16,16)),Color("1487ad"),8)
	UI.text(table,Rect2(320,789,405,36),"Entrance   /   Pickup curb",18,PALE,710,CENTER)
	UI.text(table,Rect2(100,789,186,36),"●   You are here",16,WHITE,700)

func redraw() -> void:
	if table:
		table.hide()
		table.queue_free()
	clock=null
	countdown=-1
	buttons.clear()
	table=Control.new()
	table.size=Vector2(1600,900)
	add_child(table)
	layout()
	if drive_in:
		repair_quote()
		return
	var board:=panel(table,Rect2(1006,37,534,826),Color("0a2433fc"),28)
	if bike_choice:
		bike_terms(board,dealer.committing())
		return
	if not dealer.ledger:
		UI.text(board,Rect2(31,56,470,71),dealer.branch_name(),34,WHITE,820)
		message(board,150,dealer.error if dealer.error else "Checking the lot…",GOLD if dealer.error else SEA)
		if dealer.error:button(board,"retry",Rect2(30,646,474,62),"Refresh quote",dealer.request.bind("view"),true)
		button(board,"back",Rect2(30,728,474,65),"Back",back)
		return
	if garage:garage_list()
	elif inspecting:
		var area:=Control.new()
		UI.place(table,area,Rect2(0,0,1002,900))
		area.mouse_default_cursor_shape=CURSOR_DRAG
		area.gui_input.connect(drag)
		var info:=panel(table,Rect2(300,797,426,54),Color("0c283af4"),27)
		UI.text(info,Rect2(0,0,426,54),"Drag to look around     ·     Scroll to zoom",17,WHITE,690,CENTER)
	else:directory()
	buttons.back=UI.back_button(table,Rect2(99,70,137,49),back)
	if not dealer.first_visit and not garage:
		if inspecting:panel(table,Rect2(660,70,280,49),Color("0c283af4"),22)
		clock=UI.text(table,Rect2(665,70,270,49),"",18,PALE,720,CENTER if inspecting else RIGHT)
	var i:int=dealer.chosen
	var v:Dictionary=dealer.catalog[selected].variant if garage else dealer.offer(i)
	var have:Dictionary=dealer.owned(v.key)
	var quote:Dictionary=dealer.offers.get(v.key,{})
	var entry:Dictionary=have if have else quote
	var tint:Color=RARITIES[entry.get("rarity","Standard")]
	var source:="MY GARAGE" if garage else "BAY  "+Lot.number(i)
	UI.text(board,Rect2(31,26,150,34),source,18,tint,840)
	UI.text(board,Rect2(190,26,313,34),"Balance    "+UI.money(dealer.ledger.cash),17,PALE,720,RIGHT)
	UI.text(board,Rect2(31,63,472,47),dealer.catalog[v.key].name,31,WHITE,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	var rarity:String=entry.get("rarity","Standard")
	var trim:String=v.tier+"  /  "+v.style
	if not dealer.first_visit:trim=rarity+"  ·  "+trim
	UI.text(board,Rect2(31,108,474,28),trim,18,tint,760)
	var roll:int=int(have.get("paintSeed",0)) if garage else dealer.display_seed(i)
	var finish:String=dealer.catalog[v.key].finish
	if roll>0:
		swatch(board,31,145,roll)
		finish=Coach.color_name(roll)+"  ·  "+finish
	UI.text(board,Rect2(62 if roll else 31,138,440,30),finish,18,WHITE,720)
	if garage:service(board,have)
	elif confirming:checkout(board,quote)
	else:showcase(board,v,have,quote,tint)
	if dealer.pending:
		for key in buttons:
			if key!="back" or dealer.committing():buttons[key].disabled=true

func message(board:Panel,y:int,caption:String,tint:=PALE) -> void:
	var label:=UI.text(board,Rect2(31,y,472,69),caption,18,tint,660)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func line(board:Panel,y:int,caption:String,value:String,tint:=WHITE) -> void:
	UI.text(board,Rect2(31,y,281,42),caption,18,PALE,680)
	UI.text(board,Rect2(307,y,196,42),value,19,tint,810,RIGHT)

# Keep the driver in the cabin. The work order only offers service for
# the vehicle on the lift, with no controls for a sale, trade or pickup.
func repair_quote() -> void:
	var board:=panel(table,Rect2(1000,174,534,552),Color("0a2433fc"),26)
	UI.text(board,Rect2(31,22,472,35),dealer.branch_name().to_upper()+"   /   SERVICE",17,SEA,820)
	UI.text(board,Rect2(31,58,472,47),"Like-new repair",32,WHITE,820)
	var car:Dictionary=dealer.current_car()
	if dealer.pending=="view":
		message(board,158,"Checking vehicle condition…",PALE)
	elif not car or (car.damage and not car.has("repairAt")):
		message(board,144,dealer.error if dealer.error else "Couldn’t verify this vehicle. Refresh the quote or try the lot directory.",GOLD)
		button(board,"retry",Rect2(30,388,474,65),"Refresh quote",dealer.request.bind("view"),true)
	else:
		UI.text(board,Rect2(31,112,472,35),dealer.catalog[car.sku].name,21,PALE,750,HORIZONTAL_ALIGNMENT_LEFT,true)
		UI.block(board,Rect2(31,162,472,2),Color("23495c"))
		line(board,177,"Damage","%d%%"%car.damage,GOLD if car.damage else SEA)
		line(board,221,"Current monthly cost",UI.money(car.monthlyCents))
		if car.damage:
			var left:int=dealer.ledger.cash-car.repairCents
			var busy:bool=dealer.committing()
			line(board,265,"After repair / month",UI.money(car.monthlyCents-car.wearCents),SEA)
			line(board,309,"Balance after repair" if left>=0 else "Short by",UI.money(absi(left)),WHITE if left>=0 else GOLD)
			button(board,"confirm",Rect2(30,388,474,65),"Repairing…" if busy else "Repair for "+UI.money(car.repairCents),
				dealer.request.bind("service"),true).disabled=left<0 or busy
		else:
			message(board,290,"Your car is already in like-new condition. No payment needed.",SEA)
	button(board,"back",Rect2(30,468,474,57),"Back to driving",back).disabled=dealer.committing()

func showcase(board:Panel,v:Dictionary,have:Dictionary,quote:Dictionary,tint:Color) -> void:
	var entry:Dictionary=have if have else quote
	var age:=int(v.stats.age)
	var monthly:int=entry.get("monthlyCents",v.stats.monthlyCents)
	var xp:int=entry.get("xpPercent",v.stats.xpPercent)
	var price:String=UI.money(quote.priceCents) if quote else "Preview only"
	if have:price="Current ride" if have.bay else "Owned"
	UI.text(board,Rect2(31,175,472,47),price,29,WHITE,840)
	UI.block(board,Rect2(31,242,472,2),Color("23495c"))
	line(board,256,"Age","New" if age==0 else str(age)+" yr")
	line(board,302,"Top speed","%d mph"%int(entry.get("maxMph",v.stats.maxMph)))
	line(board,348,"Commute XP · first hour","+%d%%"%xp)
	line(board,394,"Monthly total" if have else "Monthly upkeep",UI.money(monthly))
	if entry.get("perk",""):
		message(board,445,"Included    ·    "+entry.perk,tint)
	elif quote and not have:
		var plan:=payments(quote.priceCents,0,true)
		line(board,444,"Loan down payment",UI.money(plan.due),SEA)
		line(board,487,"Upkeep + loan / month",UI.money(monthly+plan.payment),SEA)
	if dealer.error:message(board,551,dealer.error,GOLD)
	elif not quote:message(board,546,"Preview only. Choose a first car from row A or take the free bike.",GOLD)
	elif not inspecting and not dealer.ledger.items:message(board,590,"Walk to the car to try it or buy it.")
	elif not inspecting and dealer.current_car() and dealer.parked_here():message(board,565,"Trade in at checkout or drive down the center aisle for repairs.",SEA)
	var i:int=dealer.chosen
	var nearby:bool=dealer.within_reach(i)
	if not inspecting:
		if dealer.first_visit:button(board,"bike",Rect2(30,651,474,58),"Used city bike    ·    Free",bike)
		elif dealer.ledger.items:button(board,"garage",Rect2(30,651,474,58),"My garage    ·    Repairs & trade-in",manage)
		button(board,"locate",Rect2(30,728,474,65),"Inspect car" if nearby else "Find bay "+Lot.number(i),inspect if nearby else dealer.locate,true)
		return
	if dealer.shop.has("level"):
		button(board,"directory",Rect2(749,699,191,52),"Lot directory",return_to_directory).disabled=dealer.committing()
	button(board,"seat",Rect2(30,643,231,62),"Sit inside",dealer.sit).disabled=not nearby or dealer.committing()
	button(board,"test",Rect2(273,643,231,62),"Test drive",dealer.sit.bind(true)).disabled=not nearby or dealer.committing()
	if have:button(board,"garage",Rect2(30,726,474,65),"View in my garage",manage.bind(v.key),true)
	elif quote:
		button(board,"buy",Rect2(30,726,474,65),"Cash or loan",confirm,true).disabled=not nearby
	else:button(board,"return",Rect2(30,726,474,65),"Back to lot",back)

# Mirrors the server quote in cents. The server rechecks stock and appraisal
# on submission, so a changed price or outstanding loan needs a fresh choice.
static func payments(price:int,allowance:int,finance:bool) -> Dictionary:
	var net:=price-allowance
	var due:=ceili(net/10.) if finance and net>0 else net
	return {"net":net,"due":due,"payment":ceili((net-due)*108./2400.)}

func toggle(option:String,active:bool) -> void:
	set(option,active)
	redraw()

func checkout(board:Panel,quote:Dictionary) -> void:
	var old:Dictionary=dealer.current_car()
	var can_trade:bool=not old.is_empty() and dealer.parked_here()
	trade=trade and can_trade
	var allowance:int=old.tradeCents if trade else 0
	if quote.priceCents<=allowance:loan=false
	var plan:=payments(quote.priceCents,allowance,loan)
	line(board,168,"Price",UI.money(quote.priceCents))
	button(board,"cash",Rect2(30,222,231,57),"Cash",toggle.bind("loan",false),not loan)
	button(board,"loan",Rect2(273,222,231,57),"Loan",toggle.bind("loan",true),loan).disabled=plan.net<=0
	if can_trade:
		var amount:String=UI.money(absi(old.tradeCents))
		var offer:String="Trade in for "+amount if old.tradeCents>=0 else "Trade in and cover "+amount
		var model:String=dealer.catalog[old.sku].name
		if trade:offer="Remove trade    ·    "+UI.money(allowance)
		button(board,"trade",Rect2(30,292,474,54),offer,toggle.bind("trade",not trade))
		var detail:String="Payoff "+UI.money(old.payoffCents) if old.payoffCents else "No loan"
		UI.text(board,Rect2(31,347,472,36),model+"    ·    "+detail,17,GOLD if trade else PALE,710,CENTER)
	elif old:message(board,294,"Bring your current car here to trade it in.")
	elif dealer.first_visit:message(board,294,"Pick it up at the curb, then choose your home from inside the car.")
	else:message(board,294,"Pick up the car at the front curb after purchase.")
	if loan:
		line(board,386,"24 payments · 8% total fee",UI.money(plan.payment)+"/mo")
		line(board,430,"Upkeep + loan / month",UI.money(quote.monthlyCents+plan.payment),SEA)
	else:
		line(board,386,"Monthly upkeep",UI.money(quote.monthlyCents))
		if trade:line(board,430,"Net after trade",UI.money(plan.net))
	UI.block(board,Rect2(31,490,472,2),Color("23495c"))
	line(board,506,"Down payment" if loan else ("Cash back" if plan.due<0 else "Due today"),UI.money(absi(plan.due)),SEA)
	var left:int=dealer.ledger.cash-plan.due
	line(board,557,"New balance" if left>=0 else "Short by",UI.money(absi(left)),WHITE if left>=0 else GOLD)
	var action:="Finance" if loan else "Buy"
	if trade:action="Trade & "+action.to_lower()
	approve(board,action+"   ·   "+UI.money(maxi(0,plan.due))+" today","buy",left>=0)

func approve(board:Panel,title:String,action:String,affordable:=true) -> void:
	button(board,"confirm",Rect2(30,656,474,65),"Confirming…" if dealer.committing() else title,dealer.request.bind(action),true).disabled=not affordable
	button(board,"cancel",Rect2(30,735,474,57),"Cancel",back)

func garage_list() -> void:
	panel(table,Rect2(60,37,923,826),Color("0c2939fc"),28)
	UI.text(table,Rect2(267,64,503,58),"My garage",40,WHITE,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	var items:Array=dealer.ledger.items
	var index:=items.find_custom(func(v):return v.sku==selected)
	var first:=index-index%PAGE_SIZE
	for j in range(first,mini(items.size(),first+PAGE_SIZE)):
		var entry:Dictionary=items[j]
		var row:Dictionary=dealer.catalog[entry.sku]
		var active:bool=selected==entry.sku
		var tint:Color=RARITIES[entry.rarity]
		var car:=button(table,"car"+str(j),Rect2(99,159+(j-first)*98,845,85),"",manage.bind(entry.sku))
		car.disabled=confirming
		UI.skin(car,Color("20505a") if active else Color("153b4c"),tint if active else Color("234c5e"),Color("285361"),13)
		var roll:=int(entry.get("paintSeed",0))
		swatch(car,22,17,roll)
		var title:String=row.name+("   ·   "+Coach.color_name(roll) if roll else "")
		UI.text(car,Rect2(54 if roll else 22,7,540,36),title,22,WHITE,780)
		UI.text(car,Rect2(22,41,588,31),entry.rarity+"    ·    "+row.variant.tier+"  /  "+row.variant.style+"    ·    "+row.finish,17,tint,710)
		UI.text(car,Rect2(580,0,236,85),"Current ride" if entry.bay else "In storage",18,SEA if entry.bay else PALE,720,RIGHT)
	if first>0:button(table,"prev",Rect2(99,774,162,54),"Previous",manage.bind(items[first-1].sku)).disabled=confirming
	if first+PAGE_SIZE<items.size():button(table,"next",Rect2(782,774,162,54),"Next",manage.bind(items[first+PAGE_SIZE].sku)).disabled=confirming
	UI.text(table,Rect2(320,782,408,38),"%d – %d   /   %d"%[first+1,mini(items.size(),first+PAGE_SIZE),items.size()],18,PALE,720,CENTER)

func service(board:Panel,car:Dictionary) -> void:
	line(board,178,"Base upkeep",UI.money(car.baseCents))
	line(board,221,"Wear · %d%% damage"%car.damage,UI.money(car.wearCents),GOLD if car.damage else WHITE)
	line(board,264,"Loan payment",UI.money(car.paymentCents))
	line(board,307,"Monthly total",UI.money(car.monthlyCents),SEA)
	UI.block(board,Rect2(31,367,472,2),Color("23495c"))
	line(board,378,"Loan payoff",UI.money(car.payoffCents))
	line(board,420,"Trade-in after payoff",UI.money(car.tradeCents),GOLD if car.tradeCents<0 else WHITE)
	if not car.bay:
		message(board,505,"Collect at the front curb. Your previous ride stays in your garage.")
		if confirming:approve(board,"Collect keys","select")
		else:button(board,"collect",Rect2(30,656,474,65),"Collect at curb",confirm,true)
	elif not dealer.parked_here():message(board,504,"Park near the pickup curb to repair this car or trade it in.")
	elif confirming:
		var cost:int=car.repairCents
		line(board,498,"After repair / month",UI.money(car.monthlyCents-car.wearCents),SEA)
		var left:int=dealer.ledger.cash-cost
		line(board,545,"New balance" if left>=0 else "Short by",UI.money(absi(left)),WHITE if left>=0 else GOLD)
		approve(board,"Repair for "+UI.money(cost),"repair",left>=0)
	else:
		message(board,500,note if note else "Trade this car at checkout when buying a different car.",SEA)
		if car.damage:
			button(board,"repair",Rect2(30,656,474,65),"Like new repair    ·    "+UI.money(car.repairCents),confirm,true)
		else:line(board,616,"Condition","Like new",SEA)
	if not confirming:button(board,"done",Rect2(30,735,474,57),"Back to lot",back)
