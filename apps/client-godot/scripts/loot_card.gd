extends Control
## The carousel keeps receipts while open. Only undecided offers remain on Home.
const Gear=preload("res://scripts/work_gear.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const MAX_COPIES:=999 # Independent of the regular shop stack limit.
const INK:=Color("102f4c")
const WHITE:=Color("fbfeff")
const MIST:=Color("c4deed")
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var screen
var offers: Array=[]
var results: Dictionary={}
var revealed: Dictionary={}
var recap:=false
var index:=0
var offer: Dictionary
var item: Dictionary
var cash: int
var buy: Button
var decline: Button
var later: Button
var previous: Button
var next: Button
var photo: TextureRect
var page: Control
var footer: Control
var note: Label
var source: Label
var effects: Panel
var extra:=0
var busy:=false
var result:=""

func setup(host,reveal:=false) -> void:
	screen=host
	offers=host.data.lootOffers.duplicate()
	cash=host.data.character.cashCents
	recap=reveal
	open(0)

func open(position_index: int) -> void:
	if busy:return
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	index=posmod(position_index,offers.size())
	offer=offers[index]
	item=offer.item
	extra=178 if item.get("edition") else 0
	page=Control.new()
	UI.place(self,page,Rect2(0,-extra*.5,666,664+extra))
	result=results.get(offer.id,"")
	var stock: Dictionary=screen.data.content.roleEquipment
	var accent:=Gear.tint(item,true)
	var role: String=offer.roleId
	var background: Panel=screen.panel(page,Rect2(0,0,666,664+extra),INK,42)
	var frame:=UI.box(INK,accent,42,3)
	frame.shadow_size=16
	frame.shadow_color=Color("06274660")
	background.add_theme_stylebox_override("panel",frame)
	UI.text(page,Rect2(38,17,270,51),"Shift loot",34,WHITE,820)
	if offers.size()>1:
		previous=screen.button(page,Rect2(334,21,45,45),"",open.bind(index-1),Color("245471"),WHITE,16,"left")
		previous.tooltip_text="Previous offer"
		UI.text(page,Rect2(381,21,106,45),"%d of %d"%[index+1,offers.size()],20,WHITE,750,CENTER)
		next=screen.button(page,Rect2(490,21,45,45),"",open.bind(index+1),Color("245471"),WHITE,16,"right")
		next.tooltip_text="Next offer"
	later=screen.button(page,Rect2(582,20,48,47),"",screen.dismiss,Color("204968"),WHITE,16,"close")
	later.tooltip_text="Back home"
	var why: String="Guaranteed discount" if offer.kind=="discount" else "Hour %d   ·   Performance offer"%offer.hour
	if offer.basis=="tips":why+="    ·    "+screen.money(offer.tipCents)+" tips"
	why+="    ·    Score %d/100"%offer.score
	if offer.kind=="discount" and offer.hours==0 and offer.basis!="tips":why+="    ·    Extra offer per full hour"
	source=UI.text(page,Rect2(40,70,590,36),why,17,MIST,650)
	source.mouse_filter=MOUSE_FILTER_PASS
	source.tooltip_text="Each full hour earns another offer.\nRare %d%%   ·   Epic %d%%   ·   Legendary %d%%"%[offer.blueChance,offer.purpleChance,offer.orangeChance]
	if offer.basis=="tips":source.tooltip_text+="\n%d tables. Earn 1 point per $9 in tips. After an hour, use tips per hour."%offer.tables
	screen.panel(page,Rect2(39,120,165,165),accent.lerp(INK,.75),32)
	photo=Gear.icon(page,item,Rect2(47,128,149,149))
	if not revealed.has(offer.id):
		revealed[offer.id]=true
		photo.pivot_offset=photo.size*.5
		photo.scale=Vector2.ONE*.72
		photo.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(photo,"scale",Vector2.ONE,.32)
		if recap and item.lootOnly:screen.game.sound.play_effect("rank")
	var badge: Panel=screen.panel(page,Rect2(228,121,127,31),accent,17)
	UI.text(badge,Rect2(0,0,127,31),Gear.grade(item).to_upper(),14,INK,850,CENTER)
	UI.text(page,Rect2(367,120,264,32),Gear.slot(item,stock,role)+"   ·   Lv %d"%item.requiredRoleLevel,16,MIST,620)
	var title:=UI.text(page,Rect2(228,153,405,68),item.name,24,accent,810)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.text(page,Rect2(229,219,405,31),Gear.bonus(item,role),19,WHITE,770)
	UI.text(page,Rect2(229,251,405,32),"Equippable by all roles" if extra else "Roles   "+Gear.roles(item,stock),17,MIST,620)
	if not extra:
		var description:=UI.text(page,Rect2(40,291,586,63),item.description,17,WHITE,520)
		description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var cost: String=screen.money(offer.monthlyCents)+" / month"
	if item.kind=="consumable":cost+="    ·    Single boost for your next "+Gear.role(role)+" action"
	UI.text(page,Rect2(40,357+extra,591,35),cost,17,MIST,620)
	UI.block(page,Rect2(39,400+extra,588,1),Color("426480"))
	display()

func next_open() -> void:
	for offset in offers.size():
		var candidate:=posmod(index+offset+1,offers.size())
		if not results.has(offers[candidate].id):
			open(candidate)
			return

func display() -> void:
	if extra:
		if is_instance_valid(effects):
			effects.hide()
			effects.queue_free()
		effects=Gear.effects(page,Rect2(39,293,588,241),item,offer.roleId,screen.data.inventory,true)
		effects.mouse_filter=MOUSE_FILTER_STOP
		effects.tooltip_text=Gear.members_tip(item,offer.roleId,screen.data.inventory)
	if is_instance_valid(footer):
		footer.hide()
		footer.queue_free()
	footer=Control.new()
	UI.place(page,footer,Rect2(36,413+extra,594,231))
	var price: String=screen.money(offer.priceCents)
	var sale: String="Limited edition" if item.lootOnly else "Offer price"
	if offer.discountPercent>0:sale="%d%% off   ·   Usually %s"%[offer.discountPercent,screen.money(offer.listPriceCents)]
	var hint: String="Close to decide later. A new shift’s offers replace these."
	var purchased:=result=="buy"
	var remaining: int=screen.data.lootOffers.size()
	if result:
		sale="Added to "+str(screen.data.character.name)+"’s gear" if purchased else "Offer declined"
		price="Paid "+price if purchased else "No charge"
		hint="Equip it in Work gear and save when ready." if purchased else "You passed on this item. Your cash is unchanged."
		if purchased and item.kind=="consumable":hint="Choose Use one in Work gear to activate it."
		if purchased and offer.ownedQuantity and item.kind=="equipment":hint="Spare added. Its monthly upkeep applies separately and bonuses don’t stack."
		if remaining:
			decline=screen.button(footer,Rect2(0,162,298,58),"Next offer   ·   %d left"%remaining,next_open,screen.LIME)
		else:decline=screen.button(footer,Rect2(0,162,298,58),"Back home",screen.dismiss,screen.PALE)
		if purchased:buy=screen.button(footer,Rect2(311,162,283,58),"Open work gear",screen.dismiss.bind(true),screen.PALE if remaining else screen.LIME,screen.BLUE,19)
		else:decline.size.x=594
	else:
		var copies: int=offer.ownedQuantity
		decline=screen.button(footer,Rect2(0,162,180,58),"Pass",respond.bind("pass"),screen.PALE)
		decline.tooltip_text="Decline only this offer without spending anything."
		var action: String="Buy spare for " if copies and item.kind=="equipment" else "Buy for "
		buy=screen.button(footer,Rect2(194,162,400,58),action+price,respond.bind("buy"),screen.LIME,screen.BLUE,20)
		if copies:
			hint="You own %d. A spare adds monthly upkeep. Bonuses don’t stack."%copies
			if item.kind=="consumable":hint="You own %d. Each extra copy adds upkeep until used."%copies
		buy.disabled=offer.priceCents>cash or copies>=MAX_COPIES
		if copies>=MAX_COPIES:
			hint="Your inventory already holds the maximum for this item."
			buy.text="At capacity"
		elif buy.disabled:
			hint="You need "+screen.money(offer.priceCents-cash)+" more. Close to return later."
			buy.text="Insufficient cash"
	UI.text(footer,Rect2(4,0,354,32),sale,17,Gear.tint(item,true),750)
	UI.text(footer,Rect2(4,33,339,48),price,29,WHITE,810)
	UI.text(footer,Rect2(351,0,239,32),"Shared cash",17,MIST,700,RIGHT)
	UI.text(footer,Rect2(351,33,239,48),screen.money(cash),27,WHITE,770,RIGHT)
	note=UI.text(footer,Rect2(0,90,594,60),hint,17,MIST,560,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func respond(action: String) -> void:
	if busy or result or (action=="buy" and buy.disabled):return
	busy=true
	for b in [buy,decline,later,previous,next]:
		if is_instance_valid(b):b.disabled=true
	note.text="Confirming…"
	screen.game.api.post_json("/v1/character/loot",{"id":offer.id,"action":action},receipt)

func receipt(ok: bool,body: Dictionary,_code: int) -> void:
	busy=false
	for b in [later,previous,next]:
		if is_instance_valid(b):b.disabled=false
	if not ok:
		display()
		note.text=body.get("error",{}).get("message","Couldn’t confirm. Check your connection and retry.")
		return
	result=body.action
	results[offer.id]=result
	cash=body.cashCents
	screen.data.lootOffers=body.lootOffers
	screen.data.loot=body.lootOffers.front() if body.lootOffers else null
	screen.data.character.cashCents=cash
	screen.controls.shared_cash.text=screen.money(cash)
	screen.data.inventory=body.inventory
	# Another offer for the same item is valid and must show its new quantity.
	for pending in body.lootOffers:
		for i in offers.size():
			if offers[i].id==pending.id:offers[i]=pending
	screen.refresh_loot()
	if result=="buy":screen.game.sound.play_effect("credit")
	display()
