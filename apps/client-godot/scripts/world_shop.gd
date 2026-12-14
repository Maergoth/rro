extends Control
## The daily auction shares the shop. Bids are saved independently of
## wardrobe changes and never spend the draft's balance at submission.
const Gear=preload("res://scripts/work_gear.gd")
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
var store
var offer: Dictionary={}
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

func setup(host) -> void:
	store=host
	UI.block(self,Rect2(0,0,1600,900),Color("082f4eaa"))
	panel=store.guide.box(self,Rect2(302,103,996,694),WHITE,42,true)
	panel.mouse_filter=MOUSE_FILTER_STOP
	UI.text(panel,Rect2(43,23,402,64),"Daily auction",37,INK,860)
	timer=UI.text(panel,Rect2(488,32,304,47),"Loading…",20,SEA,780,RIGHT)
	close=store.btn(panel,Rect2(819,26,137,57),"Back",close_auction,LIGHT,19)
	info=UI.text(panel,Rect2(44,603,906,65),"",17,MUTED,650,CENTER)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	refresh()

func close_auction() -> void:
	if not busy:store.toggle_ledger()

func _process(_delta: float) -> void:
	if offer.is_empty() or busy or stale:return
	var now:=Time.get_ticks_msec()
	var seconds:=maxi(0,ceili((expires_at-now)/1000.0))
	timer.text="Ends in %02d:%02d:%02d"%[floori(seconds/3600.0),floori(seconds/60.0)%60,seconds%60]
	if now>=refresh_at or seconds==0:refresh()

func refresh() -> void:
	if busy or fetching:return
	fetching=true
	store.edit.api.get_json(PATH,loaded)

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
	var changed: bool=offer.get("id","")!=result.id or offer.get("bidCents",-1)!=result.bidCents
	var prior: String=entry.text if is_instance_valid(entry) and not changed else ""
	offer=result
	expires_at=Time.get_ticks_msec()+maxi(0,int(offer.endsAt)-int(offer.serverTime))
	refresh_at=Time.get_ticks_msec()+30000
	if not changed and is_instance_valid(entry) and entry.has_focus():
		validate(prior)
		return
	show_offer(prior)

func show_offer(prior: String) -> void:
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=Control.new()
	UI.place(panel,page,Rect2(0,92,996,511))
	var item: Dictionary=offer.item
	var purple:=Gear.tint(item)
	var icon_bg: Panel=store.guide.box(page,Rect2(43,15,307,305),Color("f0eafb"),28)
	Gear.icon(icon_bg,item,Rect2(33,17,241,237))
	UI.text(icon_bg,Rect2(6,249,295,41),"Epic    ·    "+item.edition.slotLabel,19,purple,790,CENTER)
	Gear._line(page,Rect2(380,9,570,49),item.name,31,purple,850)
	Gear._line(page,Rect2(381,59,562,39),Gear.bonus(item,offer.roleId)+"     ·     Upkeep "+store.dollars(offer.monthlyCents)+" / month",19,SEA,760)
	effects=Gear.effects(page,Rect2(377,108,574,212),item,store.shop.role,store.shop.wallet)
	UI.text(page,Rect2(44,331,910,40),"Top %d bids win    ·    Bidders worldwide  %d    ·    Minimum %s"%[offer.limit,offer.bidders,store.dollars(offer.priceCents)],20,INK,780,CENTER)
	UI.text(page,Rect2(45,372,902,33),"Only winners pay their bid. Keep enough cash until close. Earlier bids win ties.",17,MUTED,570,CENTER)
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
	buy=store.btn(page,Rect2(540,425,411,67),"Place bid",submit,Color("beef69"),22)
	validate(entry.text)

func validate(value: String) -> void:
	if busy or stale:return
	var cents:=int(value)*100 if value.is_valid_int() and value.length()<=10 else 0
	var available:=mini(int(store.shop.wallet.cashCents),int(offer.cashCents))
	var problem:=""
	if offer.purchased or offer.otherCharacter:problem="Another character on this account has already entered."
	elif offer.limit<1 or offer.ownedQuantity>=999:problem="No more copies available."
	elif cents<int(offer.priceCents) or cents<=int(offer.bidCents):problem="Enter a higher whole-dollar bid."
	elif cents>available:problem="Available cash   "+store.dollars(available)
	buy.disabled=not problem.is_empty()
	buy.text="Place bid   ·   "+store.dollars(cents) if not problem else "Place bid"
	info.text=problem
	if offer.bidCents:
		info.text="Current bid   "+store.dollars(offer.bidCents)+("    ·    "+problem if problem else "")
	elif not problem:
		info.text="Available cash   "+store.dollars(available)
	if offer.get("last"):
		var previous: Dictionary=offer.last
		var outcome: String={"won":"Won for "+store.dollars(previous.paidCents),"outbid":"Outbid","unfunded":"Insufficient funds","unavailable":"Unavailable"}.get(previous.result,"Closed")
		info.text+="\nLast auction    ·    "+str(previous.item)+"    ·    "+outcome
	info.add_theme_color_override("font_color",CORAL if problem else SEA)

func submit() -> void:
	if stale:
		refresh()
		return
	if busy or fetching or buy.disabled:return
	if Time.get_ticks_msec()>=expires_at:
		refresh()
		return
	busy=true
	close.disabled=true
	buy.disabled=true
	entry.editable=false
	buy.text="Submitting…"
	store.edit.api.post_json(PATH,{"id":offer.id,"bidCents":int(entry.text)*100},loaded)
