extends Control
## Account-wide daily stock belongs to this world. This panel never edits the
## creator draft. After a receipt, the dashboard reloads the complete inventory.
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
var screen
var offer: Dictionary={}
var panel: Panel
var page: Control
var timer: Label
var info: Label
var status: Label
var effects: Panel
var buy: Button
var close: Button
var busy:=false
var changed:=false
var fetching:=false
var expires_at:=0
var refresh_at:=0
var last_second:=-1
var cash:=0
var stale:=false
var issue:=""

func setup(host) -> void:
	screen=host
	cash=screen.data.character.cashCents
	panel=screen.panel(self,Rect2(0,0,916,654),WHITE,45,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	screen.mark(panel,38,30,66,"earth",INK,WHITE)
	UI.text(panel,Rect2(120,22,370,58),"World shop",36,INK,860)
	UI.text(panel,Rect2(122,76,436,32),"One daily offer shared by this world",18,MUTED,650)
	timer=UI.text(panel,Rect2(514,40,286,50),"Checking stock…",21,SEA,800,RIGHT)
	close=screen.button(panel,Rect2(824,36,52,52),"",screen.dismiss,LIGHT,INK,18,"close")
	close.tooltip_text="Back home"
	if screen.data.get("worldShop"):show_offer(screen.data.worldShop)
	refresh()

func focus() -> Dictionary:
	return {"character":screen.data.character.id,"role":offer.roleId,"item":offer.item.id}

func _process(_delta: float) -> void:
	if offer.is_empty() or busy or stale:return
	var now:=Time.get_ticks_msec()
	var seconds:=maxi(0,ceili((expires_at-now)/1000.0))
	if last_second!=seconds:
		last_second=seconds
		timer.text="Resets in %02d:%02d:%02d"%[floori(seconds/3600.0),floori(seconds/60.0)%60,seconds%60]
	if now>=refresh_at or seconds==0:refresh()

func refresh() -> void:
	if busy or fetching:return
	fetching=true
	if is_instance_valid(buy):buy.disabled=true
	screen.game.api.get_json(PATH,loaded)

func loaded(ok: bool,result: Dictionary,_code: int) -> void:
	if not is_inside_tree():return
	fetching=false
	if not ok or not result.get("item"):
		stale=true
		timer.text="Stock unavailable"
		if not is_instance_valid(buy):
			buy=screen.button(panel,Rect2(299,299,318,63),"Try again",refresh,screen.LIME)
			info=UI.text(panel,Rect2(53,210,810,68),"",18,CORAL,650,CENTER)
			info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		else:buy.text="Try again"
		buy.disabled=false
		info.text=result.get("error",{}).get("message","Couldn’t check stock. Please retry.")
		return
	if not is_instance_valid(page) and is_instance_valid(buy):
		info.queue_free()
		buy.queue_free()
	var unchanged: bool=not stale and offer and offer.id==result.id and offer.remaining==result.remaining \
		and offer.purchased==result.purchased and offer.ownedQuantity==result.ownedQuantity
	stale=false
	if unchanged:
		# Keep focus and the previous receipt when a periodic stock check has
		# nothing new. Always resync the timer with the server clock.
		refresh_at=Time.get_ticks_msec()+12000
		expires_at=Time.get_ticks_msec()+maxi(0,int(result.endsAt)-int(result.serverTime))
		buy.disabled=(offer.ownedQuantity==0 if offer.purchased else offer.remaining<=0 or offer.ownedQuantity>=999 or offer.priceCents>cash)
		if issue:
			info.text=issue
			info.add_theme_color_override("font_color",CORAL)
			buy.text="Retry purchase"
		return
	issue=""
	show_offer(result)

func show_offer(data: Dictionary) -> void:
	var now:=Time.get_ticks_msec()
	refresh_at=now+12000
	expires_at=now+maxi(0,int(data.endsAt)-int(data.serverTime))
	last_second=-1
	screen.data.worldShop=data
	if offer and offer.id==data.id and (offer.ownedQuantity!=data.ownedQuantity or offer.purchased!=data.purchased):
		changed=true
	offer=data
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=Control.new()
	UI.place(panel,page,Rect2(0,126,916,528))
	var item: Dictionary=offer.item
	var exclusive: bool=item.get("edition")!=null
	panel.position.y=-34 if exclusive else 0
	panel.size.y=722 if exclusive else 654
	page.size.y=596 if exclusive else 528
	var stock: Dictionary=screen.data.content.roleEquipment
	var accent:=Gear.tint(item,true)
	var card: Panel=screen.panel(page,Rect2(37,0,284,316),INK,34)
	screen.panel(card,Rect2(39,24,206,206),accent.lerp(INK,.74),103)
	Gear.icon(card,item,Rect2(44,29,196,196))
	var badge: Panel=screen.panel(card,Rect2(47,246,190,43),accent,22)
	UI.text(badge,Rect2(0,0,190,43),Gear.grade(item).to_upper(),18,INK,840,CENTER)
	UI.text(page,Rect2(350,0,520,55),item.name,31,Gear.tint(item),840)
	UI.text(page,Rect2(352,57,520,35),Gear.bonus(item,offer.roleId),22,SEA,800)
	var meta:=Gear.slot(item,stock,offer.roleId)+"    ·    Level %d"%item.requiredRoleLevel
	var cost: String=screen.money(offer.monthlyCents)+" / month"
	if exclusive:
		meta+="    ·    "+Gear.roles(item,stock)+"    ·    "+cost
		effects=Gear.effects(page,Rect2(350,137,526,249),item,offer.roleId,screen.data.inventory)
		effects.mouse_filter=MOUSE_FILTER_STOP
		effects.tooltip_text=Gear.members_tip(item,offer.roleId,screen.data.inventory)
	else:
		var description:=UI.text(page,Rect2(352,130,514,80),item.description,18,INK,570)
		description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		UI.text(page,Rect2(352,210,523,34),cost,17,MUTED,640)
	UI.text(page,Rect2(352,96,520,31),meta,17,MUTED,660)
	var stock_x:=37 if exclusive else 352
	var stock_y:=326 if exclusive else 250
	var stock_w:=284 if exclusive else 515
	status=UI.text(page,Rect2(stock_x,stock_y,stock_w,40),"",19,SEA,800,CENTER if exclusive else HORIZONTAL_ALIGNMENT_LEFT)
	screen.panel(page,Rect2(stock_x,stock_y+45,stock_w,13),Color("daeaf0"),7)
	var width:=roundi(float(stock_w)*offer.remaining/maxi(1,offer.limit))
	if width>0:screen.panel(page,Rect2(stock_x,stock_y+45,maxi(13,width),13),SEA,7)
	status.text="%d of %d left worldwide"%[offer.remaining,offer.limit] if offer.remaining>0 else "Sold out worldwide"
	if offer.remaining==0:status.add_theme_color_override("font_color",CORAL)
	var footer:=Control.new()
	UI.place(page,footer,Rect2(0,68 if exclusive else 0,916,528))
	footer.mouse_filter=MOUSE_FILTER_IGNORE
	UI.block(footer,Rect2(38,340,838,2),LIGHT)
	UI.text(footer,Rect2(43,353,205,34),"Offer price",16,MUTED,660)
	UI.text(footer,Rect2(43,384,210,50),screen.money(offer.priceCents),27,INK,820)
	UI.text(footer,Rect2(273,353,231,34),"Shared cash",16,MUTED,660)
	UI.text(footer,Rect2(273,384,245,50),screen.money(cash),27,INK,820)
	buy=screen.button(footer,Rect2(529,362,347,68),"Buy for "+screen.money(offer.priceCents),act,screen.LIME,INK,20)
	buy.add_theme_stylebox_override("disabled",UI.box(LIGHT,Color.TRANSPARENT,32))
	buy.add_theme_color_override("font_disabled_color",MUTED)
	info=UI.text(footer,Rect2(31,441,854,67),"One per account each day. Purchases use shared cash immediately.",18,MUTED,610,CENTER)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if offer.purchased:
		info.text="Purchased today. This account can buy again after the reset."
		buy.text="Open work gear" if offer.ownedQuantity else "Purchased"
		buy.disabled=offer.ownedQuantity==0
	elif offer.remaining<=0:
		info.text="All copies have been claimed. A new offer arrives at midnight in New York."
		buy.text="Sold out"
		buy.disabled=true
	elif offer.ownedQuantity>=999 or offer.priceCents>cash:
		buy.disabled=true
		buy.text="At capacity" if offer.ownedQuantity>=999 else "Need "+screen.money(offer.priceCents-cash)+" more"
	elif offer.ownedQuantity:
		info.text="You own %d. Spares add upkeep without stacking bonuses. One purchase per account daily."%offer.ownedQuantity
		buy.text="Buy spare for "+screen.money(offer.priceCents)

func act() -> void:
	if busy or fetching or buy.disabled:return
	if stale or Time.get_ticks_msec()>=expires_at:
		refresh()
		return
	if offer.purchased:
		screen.dismiss(true)
		return
	if not screen.game.can_open_work_shop():return
	busy=true
	close.disabled=true
	buy.disabled=true
	buy.text="Confirming…"
	screen.game.api.post_json(PATH,{"id":offer.id},receipt)

func receipt(ok: bool,result: Dictionary,_code: int) -> void:
	if not is_inside_tree():return
	busy=false
	close.disabled=false
	if not ok:
		issue=result.get("error",{}).get("message","Could not confirm the purchase. Check your connection.")
		info.text=issue
		refresh()
		return
	changed=true
	issue=""
	cash=result.cashCents
	screen.data.character.cashCents=cash
	screen.data.inventory=result.inventory
	screen.controls.shared_cash.text=screen.money(cash)
	screen.game.sound.play_effect("credit")
	show_offer(result.worldShop)
	info.text="Purchased for "+screen.data.character.name+". Open work gear to equip it."
