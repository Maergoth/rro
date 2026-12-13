extends Control
## The shift recap and the home shortcut share a single, optional server offer.
const Gear=preload("res://scripts/work_gear.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("102f4c")
const WHITE:=Color("fbfeff")
const MIST:=Color("c4deed")
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var screen
var offer: Dictionary
var item: Dictionary
var cash: int
var buy: Button
var decline: Button
var later: Button
var photo: TextureRect
var footer: Control
var note: Label
var busy:=false
var result:=""

func setup(host,reveal:=false) -> void:
	screen=host
	offer=host.data.loot
	item=offer.item
	cash=host.data.character.cashCents
	var stock: Dictionary=host.data.content.roleEquipment
	var accent:=Gear.tint(item,true)
	var role: String=offer.roleId
	var background: Panel=screen.panel(self,Rect2(0,0,666,664),INK,42)
	var frame:=UI.box(INK,accent,42,3)
	frame.shadow_size=16
	frame.shadow_color=Color("06274660")
	background.add_theme_stylebox_override("panel",frame)
	UI.text(self,Rect2(38,24,380,52),"Shift loot",34,WHITE,820)
	var badge: Panel=screen.panel(self,Rect2(435,31,137,39),accent,22)
	UI.text(badge,Rect2(0,0,137,39),Gear.grade(item).to_upper(),15,INK,850,CENTER)
	later=screen.button(self,Rect2(582,28,48,47),"",screen.dismiss,Color("204968"),WHITE,16,"close")
	later.tooltip_text="Come back later"
	screen.panel(self,Rect2(39,99,172,172),accent.lerp(INK,.75),32)
	photo=Gear.icon(self,item,Rect2(47,107,156,156))
	if reveal:
		photo.pivot_offset=photo.size*.5
		photo.scale=Vector2.ONE*.72
		photo.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(photo,"scale",Vector2.ONE,.32)
		if item.lootOnly:screen.game.sound.play_effect("rank")
	var title:=UI.text(self,Rect2(236,92,393,79),item.name,25,accent,810)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.text(self,Rect2(237,170,394,32),Gear.slot(item,stock,role)+"   ·   Lv %d"%item.requiredRoleLevel,17,MIST,620)
	UI.text(self,Rect2(237,205,394,33),Gear.bonus(item,role),20,WHITE,770)
	UI.text(self,Rect2(237,241,394,33),"Roles   "+Gear.roles(item,stock),17,MIST,620)
	var description:=UI.text(self,Rect2(40,285,586,66),item.description,17,WHITE,520)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var cost: String=screen.money(offer.monthlyCents)+" / month"
	if item.kind=="consumable":cost+="    ·    Single boost for your next "+Gear.role(role)+" action"
	elif item.upkeepCents:cost+="    ·    "+screen.money(item.upkeepCents)+" / task while equipped"
	UI.text(self,Rect2(40,353,591,35),cost,17,MIST,620)
	UI.block(self,Rect2(39,400,588,1),Color("426480"))
	display()

func display() -> void:
	if is_instance_valid(footer):
		footer.hide()
		footer.queue_free()
	footer=Control.new()
	UI.place(self,footer,Rect2(36,413,594,231))
	var price: String=screen.money(offer.priceCents)
	var sale: String="Shift exclusive" if item.lootOnly else "Offer price"
	if offer.discountPercent>0:sale="%d%% off   ·   Usually %s"%[offer.discountPercent,screen.money(offer.listPriceCents)]
	var wallet: String="Shared cash"
	var hint: String="Close to decide later. Your next shift offer replaces this one."
	var purchased:=result=="buy"
	if result:
		sale="Added to "+str(screen.data.character.name)+"’s gear" if purchased else "Offer declined"
		price="Paid "+price if purchased else "No charge"
		wallet="Shared cash left"
		hint="Equip it in Work gear and save when ready." if purchased else "You can earn another offer on a future shift."
		if purchased and item.kind=="consumable":hint="Choose Use one in Work gear to activate it."
		decline=screen.button(footer,Rect2(0,162,238,58),"Back home",screen.dismiss,screen.PALE)
		if purchased:buy=screen.button(footer,Rect2(252,162,342,58),"Open work gear",screen.dismiss.bind(true),screen.LIME,screen.BLUE,20)
		else:decline.size.x=594
	else:
		decline=screen.button(footer,Rect2(0,162,180,58),"Pass",respond.bind("pass"),screen.PALE)
		decline.tooltip_text="Decline this item without spending anything."
		buy=screen.button(footer,Rect2(194,162,400,58),"Buy for "+price,respond.bind("buy"),screen.LIME,screen.BLUE,20)
		buy.disabled=offer.priceCents>cash
		if buy.disabled:
			hint="You need "+screen.money(offer.priceCents-cash)+" more. Close to return later."
			buy.text="Insufficient cash"
	UI.text(footer,Rect2(4,0,354,32),sale,17,Gear.tint(item,true),750)
	UI.text(footer,Rect2(4,33,339,48),price,29,WHITE,810)
	UI.text(footer,Rect2(351,0,239,32),wallet,17,MIST,700,RIGHT)
	UI.text(footer,Rect2(351,33,239,48),screen.money(cash),27,WHITE,770,RIGHT)
	note=UI.text(footer,Rect2(0,90,594,60),hint,17,MIST,560,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func respond(action: String) -> void:
	if busy or result or (action=="buy" and buy.disabled):return
	busy=true
	for b in [buy,decline,later]:b.disabled=true
	note.text="Confirming…"
	screen.game.api.post_json("/v1/character/loot",{"id":offer.id,"action":action},receipt)

func receipt(ok: bool,body: Dictionary,_code: int) -> void:
	busy=false
	later.disabled=false
	if not ok:
		display()
		note.text=body.get("error",{}).get("message","Couldn’t confirm. Check your connection and retry.")
		return
	result=body.action
	cash=body.cashCents
	screen.data.loot=null
	screen.data.character.cashCents=cash
	screen.controls.shared_cash.text=screen.money(cash)
	screen.data.inventory=body.inventory
	screen.controls.loot.hide()
	later.tooltip_text="Back home"
	if result=="buy":screen.game.sound.play_effect("credit")
	display()
