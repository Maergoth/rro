extends Control
## The world auction opens from the dashboard and shop. Bids are saved independently of
## wardrobe changes and never spend the draft's balance at submission.
const Gear=preload("res://scripts/work_gear.gd")
const Turntable=preload("res://scripts/home_turntable.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const PATH:="/v1/character/world-shop"
const INK:=Color("103957")
const WHITE:=Color("fbfeff")
const SEA:=Color("007c79")
const MUTED:=Color("476a80")
const LIGHT:=Color("e8f4fa")
const CORAL:=Color("a63926")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
signal refreshed(result: Dictionary)
var api
var wallet: Dictionary
var role_id: String
var money: Callable
var leave: Callable
var offer: Dictionary={}
var board:Dictionary={}
var selected:=""
var lot_buttons:={}
var furniture_art
var turntable
var panel: Panel
var page: Control
var timer: Label
var info: Label
var effects: Panel
var entry: LineEdit
var buy: Button
var close: Button
var busy:=false
var fetching:=false
var expires_at:=0
var refresh_at:=0
var stale:=false

func setup(client,inventory: Dictionary,duty: String,format_money: Callable,on_close: Callable) -> void:
	api=client
	wallet=inventory
	role_id=duty
	money=format_money
	leave=on_close
	UI.block(self,Rect2(0,0,1600,900),Color("082f4eaa"))
	panel=box(self,Rect2(302,73,996,754),WHITE,42)
	panel.mouse_filter=MOUSE_FILTER_STOP
	close=UI.back_button(panel,Rect2(40,28,120,54),close_auction)
	UI.text(panel,Rect2(182,23,402,64),"World auction",37,INK,860)
	timer=UI.text(panel,Rect2(606,32,350,47),"Loading…",20,SEA,780,RIGHT)
	info=UI.text(panel,Rect2(44,663,906,65),"",17,MUTED,650,CENTER)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	refresh()

func box(parent: Control,rect: Rect2,fill: Color,radius: int) -> Panel:
	var p:=Panel.new()
	p.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	UI.place(parent,p,rect)
	return p

func button(parent: Control,rect: Rect2,caption: String,action: Callable,fill: Color,pt: int) -> Button:
	var b:=UI.button(parent,rect,caption,action,pt)
	UI.skin(b,fill,Color.TRANSPARENT,fill.lerp(Color("b2ebed"),.38),27)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,INK)
	b.add_theme_color_override("font_disabled_color",MUTED)
	return b

func close_auction() -> void:
	if not busy:leave.call()

static func countdown(seconds: int) -> String:
	return "Ends in %02d:%02d:%02d"%[floori(seconds/3600.0),floori(seconds/60.0)%60,seconds%60]

func _process(_delta: float) -> void:
	if offer.is_empty() or busy or stale:return
	var now:=Time.get_ticks_msec()
	var seconds:=maxi(0,ceili((expires_at-now)/1000.0))
	timer.text=countdown(seconds)
	if now>=refresh_at or seconds==0:refresh()

func refresh() -> void:
	if busy or fetching:return
	fetching=true
	api.get_json(PATH,loaded)

func loaded(ok: bool,result: Dictionary,_code: int) -> void:
	if not is_inside_tree():return
	busy=false
	fetching=false
	close.disabled=false
	stale=not ok or not result.get("item")
	if stale:
		timer.text="Auction unavailable"
		info.text=result.get("error",{}).get("message","No auction is open right now.")
		info.add_theme_color_override("font_color",CORAL)
		if is_instance_valid(buy):
			buy.disabled=false
			buy.text="Refresh"
			entry.editable=true
		return
	expires_at=Time.get_ticks_msec()+maxi(0,int(result.endsAt)-int(result.serverTime))
	refresh_at=Time.get_ticks_msec()+30000
	board=result
	refreshed.emit(result)
	choose_lot(selected)

func choose_lot(slug:String) -> void:
	if stale or busy or board.is_empty():return
	var result:Dictionary=board
	for lot in board.get("furniture",[]):
		if lot.lotId==slug:result=lot
	selected=result.get("lotId","")
	var changed: bool=offer.get("id","")!=result.id or offer.get("bidCents",-1)!=result.bidCents or offer.get("level")!=result.get("level")
	var prior: String=entry.text if is_instance_valid(entry) and not changed else ""
	offer=result
	if not changed and is_instance_valid(entry) and entry.has_focus():
		validate(prior)
		return
	show_offer(prior)

func show_offer(prior: String) -> void:
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=Control.new()
	UI.place(panel,page,Rect2(0,152,996,511))
	lot_buttons.clear()
	var slugs:=[""]
	for lot in board.get("furniture",[]):slugs.append(lot.lotId)
	var space:=920./slugs.size()
	for index in slugs.size():
		var slug:String=slugs[index]
		var caption:="Work gear" if not slug else (slug.capitalize()+"  ·  Home" if slug!="fixtures" else "Home fixtures")
		var btn:=button(page,Rect2(43+index*space,-57,space-10,45),caption,choose_lot.bind(slug),Color("c4eced") if slug==selected else LIGHT,16)
		lot_buttons[slug]=btn
	entry=null
	buy=null
	var item: Dictionary=offer.item
	var purple:=Gear.tint(item)
	var icon_bg:=box(page,Rect2(43,15,307,305),Color("f0eafb"),28)
	Gear._line(page,Rect2(380,9,570,49),item.name,31,purple,850)
	if selected:
		show_furniture(item,icon_bg)
	else:
		Gear.icon(icon_bg,item,Rect2(33,17,241,237))
		UI.text(icon_bg,Rect2(6,249,295,41),"Epic    ·    "+item.edition.slotLabel,19,purple,790,CENTER)
		Gear._line(page,Rect2(381,59,562,39),Gear.bonus(item,offer.roleId)+"     ·     Upkeep "+money.call(offer.monthlyCents)+" / month",19,SEA,760)
		effects=Gear.effects(page,Rect2(377,108,574,212),item,role_id,wallet)
	UI.text(page,Rect2(44,331,910,40),"Top %d bids win    ·    Bidders worldwide  %d    ·    Minimum %s"%[offer.limit,offer.bidders,money.call(offer.priceCents)],20,INK,780,CENTER)
	UI.text(page,Rect2(45,372,902,33),"A new item every 8 hours. Winners pay their bid at close. Earlier bids win ties.",17,MUTED,570,CENTER)
	if offer.level<offer.levelRequired:
		UI.text(page,Rect2(44,426,910,56),"Bidding unlocks at level %d"%offer.levelRequired,25,INK,820,CENTER)
		info.text="Earn 100 class XP in any job and learn a skill on the web. Each rank adds one level."
		info.add_theme_color_override("font_color",SEA)
		return
	var amount:=maxi(int(offer.bidCents)+100,int(offer.priceCents))
	var label: String="Your bid" if not offer.bidCents else "Raise your bid"
	UI.text(page,Rect2(49,429,194,57),label,21,INK,760)
	UI.text(page,Rect2(247,427,33,62),"$",26,SEA,790)
	entry=LineEdit.new()
	UI.place(page,entry,Rect2(276,425,237,67))
	entry.max_length=10
	entry.add_theme_stylebox_override("normal",UI.box(LIGHT,Color("c5dce6"),18,2))
	entry.add_theme_stylebox_override("focus",UI.box(LIGHT,SEA,18,3))
	entry.add_theme_color_override("font_color",INK)
	entry.add_theme_color_override("caret_color",SEA)
	entry.add_theme_font_override("font",UI.font(760))
	entry.add_theme_font_size_override("font_size",24)
	entry.alignment=HORIZONTAL_ALIGNMENT_CENTER
	entry.text=prior if prior else str(floori(amount/100.0))
	entry.text_changed.connect(validate)
	buy=button(page,Rect2(540,425,411,67),"Place bid",submit,Color("beef69"),22)
	validate(entry.text)

func show_furniture(item:Dictionary,background:Panel) -> void:
	if not furniture_art:furniture_art=preload("res://scripts/home_furniture.gd").new()
	turntable=Turntable.new()
	UI.place(background,turntable,Rect2(11,9,285,235))
	turntable.setup(furniture_art,item)
	button(background,Rect2(20,248,50,40),"‹",turntable.turn.bind(-PI*.25),WHITE,23)
	UI.text(background,Rect2(75,247,157,41),"Drag to turn",17,INK,720,CENTER)
	button(background,Rect2(237,248,50,40),"›",turntable.turn.bind(PI*.25),WHITE,23)
	Gear._line(page,Rect2(381,59,562,39),"Epic   ·   %s   ·   %d × %d tiles"%[item.department,item.width,item.height],19,Gear.tint(item),760)
	effects=box(page,Rect2(377,108,574,212),LIGHT,22)
	var group:="Epic fixtures" if selected=="fixtures" else selected.capitalize()+" collection"
	UI.text(effects,Rect2(21,10,534,41),"%s     ·     %d of %d owned"%[group,offer.collected,offer.setSize],21,INK,820)
	UI.text(effects,Rect2(21,54,534,36),"+%.1f %s when placed within the bonus limit"%[item.bonus,str(item.stat).capitalize()],17,SEA,740)
	UI.text(effects,Rect2(21,91,534,33),"Copies owned   %d      ·      Free spaces   %d"%[offer.ownedQuantity,offer.storageFree],17,INK,710)
	var delivery:=UI.text(effects,Rect2(21,127,532,74),"Auction exclusive. Winners receive one in home storage. Keep a space free and enough cash for each bid.",17,MUTED,610)
	delivery.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func validate(value: String) -> void:
	if busy or stale:return
	var cents:=int(value)*100 if value.is_valid_int() and value.length()<=10 else 0
	var available:=mini(int(wallet.cashCents),int(offer.cashCents))
	var problem:=""
	if offer.purchased or offer.otherCharacter:problem="Another character on this account has already entered."
	elif offer.get("storageFree",1)<1:problem="Free a space in home storage first."
	elif offer.limit<1 or offer.ownedQuantity>=999:problem="No more copies available."
	elif cents<int(offer.priceCents) or cents<=int(offer.bidCents):problem="Enter a higher whole-dollar bid."
	elif cents>available:problem="Available cash   "+money.call(available)
	buy.disabled=not problem.is_empty()
	buy.text="Place bid   ·   "+money.call(cents) if not problem else "Place bid"
	info.text=problem
	if offer.bidCents:
		info.text="Current bid   "+money.call(offer.bidCents)+("    ·    "+problem if problem else "")
	elif not problem:
		info.text="Available cash   "+money.call(available)
	if offer.get("last"):
		var previous: Dictionary=offer.last
		var outcome: String={"won":"Won for "+money.call(previous.paidCents),"outbid":"Outbid","unfunded":"Insufficient funds","unavailable":"Unavailable"}.get(previous.result,"Closed")
		info.text+="\nLast auction    ·    "+str(previous.item)+"    ·    "+outcome
	info.add_theme_color_override("font_color",CORAL if problem else SEA)

func submit() -> void:
	if stale:
		refresh()
		return
	if busy or fetching or not is_instance_valid(buy) or buy.disabled:return
	if Time.get_ticks_msec()>=expires_at:
		refresh()
		return
	busy=true
	close.disabled=true
	buy.disabled=true
	entry.editable=false
	buy.text="Submitting…"
	api.post_json(PATH,{"id":offer.id,"bidCents":int(entry.text)*100},loaded)
