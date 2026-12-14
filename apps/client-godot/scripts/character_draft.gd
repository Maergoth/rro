extends RefCounted
## Live only between opening a creator and confirming or leaving it. All previews
## share this scratch copy. The server prices and validates the final choices.
var game
var profile: Dictionary
var wallet: Dictionary
var order: Dictionary
var leaving: ConfirmationDialog
var submitting := false
var initial_name := ""
var account_cash := 0
var fee := 0

func start_new() -> void:
	# The selected career supplies the wallet and public catalogs only.
	# Keep the new character off the account list until checkout succeeds.
	order.newCharacter=true
	initial_name=""
	var training: Dictionary=profile.training
	training.starter=true
	training.classLabel="Rookie"
	for role in training.roles:
		role.spent=0
		role.branch=""
	var levels: Array=[]
	for role in profile.roleProgress:levels.append({"roleId":role.roleId,"level":1})
	fee=int(profile.newCharacterFeeCents)
	wallet={"cashCents":account_cash-fee,"activeRoleId":"host-busser","ownedItems":[],"loadouts":[],"queuedBoosts":[]}
	var styles: Dictionary=profile.styleShop
	styles.merge({"roleId":"host-busser","pending":false,"owned":[],"equipped":[],"carried":[]},true)
	profile={"name":"","activeRoleId":"host-busser","unlockedSkills":[],"skillPoints":1,"training":training,
		"appearance":{"creator":null,"accessories":[],"hairStyle":"short","primaryColor":"#2f684f","secondaryColor":"#d6a84b"},
		"cashCents":wallet.cashCents,"firstCars":profile.newCharacterCars,"startingCar":{"pending":false},
		"styleShop":styles,"roleProgress":levels,"personalUpkeep":{"items":[],"totalCents":0}}
	game.bootstrap.character=profile
	game.bootstrap.inventory=wallet

func _init(host) -> void:
	game=host
	profile=game.bootstrap.character
	initial_name=profile.name
	wallet=game.bootstrap.inventory
	# Project the fee only in this draft. The shared wallet stays intact until
	# the server commits the whole checkout, including commute and equipment.
	account_cash=int(profile.cashCents)
	fee=int(profile.get("creationFeeCents",0))
	if fee:charge(fee)
	order={"revision":profile.draftRevision,"changes":[]}

func changed() -> bool:
	return profile.name!=initial_name or order.has("creator") or order.has("training") or order.has("car") or not order.changes.is_empty()

func leave_setup() -> void:
	if submitting or is_instance_valid(leaving):return
	leaving=ConfirmationDialog.new()
	leaving.title="Leave character creation?"
	leaving.dialog_text="Your unfinished character and shopping choices will be discarded. Nothing will be charged."
	leaving.ok_button_text="Discard and leave"
	leaving.confirmed.connect(game.show_title)
	leaving.canceled.connect(leaving.queue_free)
	game.add_child(leaving)
	leaving.popup_centered()

func appearance(look: Dictionary) -> Dictionary:
	var data:=look.duplicate()
	for key in ["tray","nose_ring","single_earring","belt_towel","belt","opal_cuff","pocket_watch","casual","wearables","work_shoes","work_shirt"]:data.erase(key)
	data.earrings=false
	data.towel=false
	return data

func next_role(look: Dictionary) -> void:
	order.name=profile.name.strip_edges()
	order.creator=appearance(look)
	profile.appearance.creator=order.creator.duplicate()
	game.show_start_steps()

func select_skills(view) -> void:
	order.training={"starter":true,"points":profile.skillPoints,"skills":view.choices.duplicate(),"strengths":view.strengths.duplicate()}
	var lead: String=view.skills[view.choices[0]].effect.roleId
	profile.activeRoleId=lead
	profile.styleShop.roleId=lead
	profile.styleShop.pending=true
	profile.training.starter=false
	wallet.activeRoleId=lead
	if profile.firstCars.is_empty():
		game.open_studio(game.CREATOR_PATH,false,true)
	else:
		profile.startingCar={"pending":true,"choices":profile.firstCars}
		game.choose_starting_car()

func choose_car(car: Dictionary) -> void:
	if submitting or order.has("car"):return
	if car.get("bike",false):
		order.car={"bike":true}
	else:
		if car.priceCents>wallet.cashCents:return
		order.car={"sku":car.sku}
		charge(car.priceCents)
		add_upkeep(car.sku,car.label,car.monthlyCents)
	profile.startingCar.pending=false
	game.open_studio(game.CREATOR_PATH,false,true)

func charge(amount: int) -> void:
	wallet.cashCents-=amount
	profile.cashCents=wallet.cashCents

func add_upkeep(id: String,label: String,cents: int) -> void:
	var bill: Dictionary=profile.personalUpkeep
	bill.totalCents+=cents
	for line in bill.items:
		if line.id==id:
			line.monthlyCents+=cents
			line.quantity+=signi(cents)
			if line.quantity==0:bill.items.erase(line)
			return
	if cents>0:bill.items.append({"id":id,"label":label,"quantity":1,"monthlyCents":cents})

func gear(shop,action: String) -> String:
	var item: Dictionary=shop.goods[shop.active]
	var change:={"kind":action,"itemId":item.id,"roleId":shop.role,"slotId":shop.slot}
	if order.changes.size()>510:return "Finish this set of purchases first."
	if action=="purchase":
		if wallet.get("clockedIn",false):return "Clock out before shopping."
		if item.get("lootOnly",false):return "Find this item in shift rewards or the Daily auction."
		if shop.buy.disabled:return "Check your balance and item limit."
		charge(item.priceCents)
		add_upkeep(item.id,item.name,item.monthlyCents)
		if not shop.owned(item.id):wallet.ownedItems.append({"itemId":item.id,"quantity":0})
		for row in wallet.ownedItems:
			if row.itemId==item.id:row.quantity+=1
	elif item.kind=="consumable":
		if shop.owned(item.id)<1:return "Add this item first."
		change.kind="use"
		for row in wallet.ownedItems:
			if row.itemId==item.id:row.quantity-=1
		wallet.ownedItems=wallet.ownedItems.filter(func(row):return row.quantity>0)
		wallet.queuedBoosts.append({"roleId":shop.role,"itemId":item.id,"quantity":1})
		add_upkeep(item.id,item.name,-int(item.monthlyCents))
	else:
		if shop.wear.disabled:return "Choose an item you own."
		for link in wallet.loadouts:
			if link.slotId==shop.slot and link.roleId==shop.role:
				if action=="equip":
					order.changes.append({"kind":"unequip","roleId":shop.role,"slotId":shop.slot})
				wallet.loadouts.erase(link)
				break
		if action=="equip":wallet.loadouts.append(change)
	order.changes.append(change)
	return ""

func style(store,request: Dictionary) -> String:
	if order.changes.size()>=512:return "Finish this set of purchases first."
	var state: Dictionary=profile.styleShop
	var id: String=request.itemId
	var item: Dictionary=store.catalog[id]
	if request.action=="buy":
		if wallet.get("clockedIn",false):return "Clock out before shopping."
		if id in state.owned or item.priceCents>wallet.cashCents:return "Check your balance and wardrobe."
		charge(item.priceCents)
		add_upkeep(id,item.label,item.monthlyCents)
		state.owned.append(id)
	elif id not in state.owned:
		return "Add this item first."
	elif item.kind=="accessory":
		var cell:=Vector2i(-1,-1)
		if request.action=="equip" and item.get("worn",false):
			if id in state.equipped:return "Already wearing this item."
			if request.has("x") or request.has("y"):return "Wear this in its own slot."
		elif request.action=="equip":
			if request.has("x"):cell=Vector2i(request.x,request.y)
			else:
				for index in int(state.columns*state.rows):
					var pos:=Vector2i(index%int(state.columns),floori(index/float(state.columns)))
					if store.grid.fits(id,pos):
						cell=pos
						break
			if not store.grid.fits(id,cell):return "No room here. Move another item first."
			request.x=cell.x
			request.y=cell.y
			for row in state.carried:
				if row.itemId==id and row.x==cell.x and row.y==cell.y:return "Already in that spot."
		else:
			if id not in state.equipped:return "This item is already unequipped."
		state.equipped=state.equipped.filter(func(key):return store.catalog[key].slot!=item.slot)
		state.carried=state.carried.filter(func(row):return store.catalog[row.itemId].slot!=item.slot)
		if request.action=="equip":
			state.equipped.append(id)
			if not item.get("worn",false):state.carried.append({"itemId":id,"x":cell.x,"y":cell.y})
		profile.appearance.accessories=state.equipped
	else:
		store.base[item.field]=int(item.value) if request.action=="equip" else 0
	request.kind="style"
	order.changes.append(request)
	return ""

func finish(guide,look: Dictionary) -> void:
	if submitting:return
	var editor=guide.edit
	var store=guide.loadout
	var payload:=order.duplicate(true)
	payload.finishSetup=profile.styleShop.pending
	if not guide.inventory_entry or payload.has("creator") or profile.appearance.creator:
		payload.creator=appearance(look)
	submitting=true
	editor.saving=true
	if is_instance_valid(store):
		store.busy=true
		store.inform("Saving your choices…")
	else:editor.status.text="Saving your choices…"
	game.api.post_json("/v1/character/checkout",payload,func(ok: bool,result: Dictionary,_code: int):
		if not is_instance_valid(editor):return
		if ok:
			game.sound.play_effect("credit" if payload.has("car") or payload.changes else "complete")
			game.load_bootstrap()
			return
		submitting=false
		editor.saving=false
		var message: String=result.get("error",{}).get("message","Please try again.")
		if is_instance_valid(store):
			store.busy=false
			store.inform(message,true)
		else:editor.status.text=message)
