extends Control
## Shared between the character sheet and the in-world inventory. The board
## previews rectangle fits locally. Only a server receipt moves an item.
signal changed(state:Dictionary)
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/style_art.gd")
const Gear=preload("res://scripts/work_gear.gd")
const Grid=preload("res://scripts/carry_grid.gd")
const ENDPOINT="/v1/character/inventory"
const INK=Color("103e5d")
const SEA=Color("007c84")
const MUTED=Color("47677b")

var game
var profile:Dictionary
var stock:Dictionary
var catalog:Dictionary={}
var personal:Dictionary={}
var state:Dictionary={}
var owned:Dictionary={}
var equipped:Array=[]
var compact:bool
var reserve:=true
var busy:=false
var role:=""
var selected:=""
var target_role:=""
var rows:Dictionary={}
var grid:=Grid.new()
var scroll:=ScrollContainer.new()
var tiles:=Control.new()
var heading:Label
var cancel:Button
var hint:Label
var action:Button
var role_picker:=OptionButton.new()
var caption:Label
var description:Label
var notice:Label

static func apply_state(character:Dictionary,data:Dictionary,inventory:Variant=null) -> bool:
	if not data.has("characterId") or data.characterId!=character.get("id"):return false
	# Receipts from a dismissed sheet can race a more recent wardrobe or shop save.
	var before:=str(character.get("draftRevision","")).split(".")
	var after:=str(data.draftRevision).split(".")
	if before.size()==3 and after.size()==3 and before[0]==after[0]:
		if int(after[1])<int(before[1]) or (after[1]==before[1] and int(after[2])<int(before[2])):return false
	if inventory is Dictionary:
		for key in ["ownedItems","loadouts","queuedBoosts","activeRoleId","clockedIn","borrowedTool"]:
			if data.has(key):inventory[key]=data[key]
			else:inventory.erase(key)
	if not character.has("styleShop"):character.styleShop={}
	character.styleShop.merge(data.styleShop,true)
	character.appearance=data.appearance
	character.draftRevision=data.draftRevision
	return true

func setup(host,small:bool,job:String,initial:Dictionary) -> void:
	game=host
	profile=game.bootstrap.get("character",{})
	stock=game.bootstrap.get("content",{}).get("roleEquipment",{})
	for item in stock.get("items",[]):catalog[item.id]=item
	for item in profile.get("styleShop",{}).get("catalog",[]):
		catalog[item.id]=item
		personal[item.id]=item
	role=job
	compact=small
	state=initial
	reserve=not small
	if initial:apply_state(profile,initial,game.bootstrap.get("inventory"))
	var ink:Color=INK if small else UI.PAPER
	var body:Color=MUTED if small else UI.DIM
	UI.place(self,scroll,Rect2(0,0,510,211) if small else Rect2(0,0,435,418))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	scroll.add_child(tiles)
	var x:=0 if small else 454
	var y:=218 if small else 0
	heading=UI.text(self,Rect2(x,y,214,32),"",18,ink,810)
	cancel=UI.button(self,Rect2(391 if small else 680,y,98,30),"Show all",clear_target,14)
	cancel.visible=false
	UI.place(self,grid,Rect2(0,256,236,177) if small else Rect2(454,42,324,243))
	grid.selected.connect(_inspect_board)
	grid.place.connect(place)
	grid.remove.connect(remove)
	grid.empty_cell.connect(pick_cell)
	grid.rejected.connect(warn)
	hint=UI.text(self,Rect2(254,254,256,79) if small else Rect2(454,294,324,65),"",15,body,620)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.place(self,role_picker,Rect2(254,340,255,39) if small else Rect2(454,370,159,44))
	UI.skin(role_picker,UI.TILE,UI.RULE,Color("265068"),11)
	role_picker.fit_to_longest_item=false
	role_picker.add_theme_font_override("font",UI.font(720))
	role_picker.add_theme_font_size_override("font_size",15)
	role_picker.add_theme_color_override("font_color",UI.PAPER)
	role_picker.item_selected.connect(_job)
	role_picker.tooltip_text="Choose the job that will use this item"
	action=UI.button(self,Rect2(254,388,255,45) if small else Rect2(621,370,157,44),"",activate,16)
	UI.primary(action)
	var area:=Panel.new()
	area.add_theme_stylebox_override("panel",UI.box(Color("10364d"),Color("33647a"),16))
	UI.place(self,area,Rect2(0,size.y-134,size.x,134))
	caption=UI.text(area,Rect2(16,6,size.x-32,31),"",19,UI.MINT,800)
	description=UI.text(area,Rect2(16,37,size.x-32,49),"",15,UI.PAPER,600)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice=UI.text(area,Rect2(16,86,size.x-32,42),"",14,UI.GOLD,680)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for label in [caption,description,notice,hint]:
		label.mouse_filter=MOUSE_FILTER_STOP
	if initial:refresh()

func refresh() -> void:
	owned.clear()
	for entry in state.get("ownedItems",[]):
		if entry.quantity>0:owned[entry.itemId]=int(entry.quantity)
	var styles:Dictionary=profile.get("styleShop",{})
	for id in styles.get("owned",[]):owned[id]=1
	if state.get("borrowedTool"):owned[state.borrowedTool.itemId]=1
	grid.setup(personal.values(),styles.get("carried",[]),selected,owned.keys())
	var used:=0
	for rect in grid.spots.values():used+=rect.get_area()
	heading.text="Misc    ·    %d / 12"%used
	grid.enabled=not busy and state.has("draftRevision")
	var ids:Array=owned.keys() if reserve else equipped
	if grid.target!=Grid.OUT:ids=grid.choices(grid.target)
	for child in tiles.get_children():
		tiles.remove_child(child)
		child.queue_free()
	rows.clear()
	var columns:=7 if compact else 6
	for id in ids:
		if not catalog.has(id) or rows.has(id):continue
		var index:=rows.size()
		var tile:=UI.button(tiles,Rect2((index%columns)*70,floori(float(index)/columns)*70,65,65),"",pick.bind(id))
		rows[id]=tile
		var item:Dictionary=catalog[id]
		var icon_area:=Rect2(5,5,55,55)
		if personal.has(id):Art.icon(tile,id,icon_area)
		else:Gear.icon(tile,item,icon_area)
		if grid.stock.has(id):tile.set_drag_forwarding(_lift.bind(id,tile),Callable(),Callable())
		if active(id):
			var tag:=UI.block(tile,Rect2(43,1,21,20),SEA)
			UI.mark(tag,"check",2,2,16,UI.PAPER)
		if grid.stock.has(id) or owned.get(id,1)>1:
			var badge:=UI.block(tile,Rect2(3,43,36,19),INK)
			var value:="%d×%d"%[item.w,item.h] if grid.stock.has(id) else "×%d"%owned[id]
			UI.text(badge,Rect2(0,0,36,19),value,13,UI.PAPER,780,HORIZONTAL_ALIGNMENT_CENTER)
		_paint(id)
		tile.tooltip_text=details(item,preferred(item))
	if rows.is_empty():
		var text:="You don't own any items yet." if reserve else "Nothing equipped for this job."
		if grid.target!=Grid.OUT:text="No items fit here. Try freeing space or buying a Misc item."
		var label:=UI.text(tiles,Rect2(18,25,scroll.size.x-48,105),text,17,MUTED if compact else UI.DIM,640,HORIZONTAL_ALIGNMENT_CENTER)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tiles.custom_minimum_size=Vector2(columns*70,maxi(140,ceili(float(rows.size())/columns)*70))
	if selected!="" and not rows.has(selected) and not grid.spots.has(selected):selected=""
	choose(selected)
	if grid.target!=Grid.OUT:_target_hint()

func active(id:String) -> bool:
	if id in equipped or id in profile.get("styleShop",{}).get("equipped",[]):return true
	for row in state.get("loadouts",[]):
		if row.itemId==id:return true
	var item:Dictionary=catalog.get(id,{})
	var creator=profile.get("appearance",{}).get("creator")
	return item.get("kind")=="clothes" and creator is Dictionary and creator.get(item.field)==item.value

func _lift(_point:Vector2,id:String,source:Control) -> Variant:
	if not grid.enabled:return null
	return Grid.drag_item(id,source)

func _paint(id:String) -> void:
	if not rows.has(id):return
	var item:Dictionary=catalog[id]
	var tint:=Gear.tint(item,true) if item.has("rarity") else Color("76b8c9")
	var fill:=Color("13344a") if not active(id) else Color("095963")
	if id==selected:
		fill=Color("30596b")
		tint=UI.GOLD
	UI.skin(rows[id],fill,tint,Color("24627c"),11)
	rows[id].add_theme_stylebox_override("normal",UI.box(fill,tint,11,3 if id==selected else 1))

func _slot(item:Dictionary,job:String) -> String:
	for key in stock.get("roleSlots",{}).get(job,[]):
		if key in item.get("equipSlots",[]):return key
	return ""

func _current(job:String,slot:String) -> String:
	for entry in state.get("loadouts",[]):
		if entry.roleId==job and entry.slotId==slot:return entry.itemId
	return ""

func _jobs(item:Dictionary) -> Array:
	var result:=[]
	for job in item.get("allowedRoleIds",[]):
		if item.kind=="consumable" or _slot(item,job)!="":result.append(job)
	return result

func preferred(item:Dictionary) -> String:
	var jobs:=_jobs(item)
	if role in jobs or not jobs:return role
	return jobs[0]

func _job(index:int) -> void:
	target_role=role_picker.get_item_metadata(index)
	show_item(catalog[selected])

func _label(item:Dictionary) -> String:
	return str(item.get("label",item.get("name","")))

func _benefit(item:Dictionary,job:String) -> String:
	if item.has("effect"):return item.effect
	if item.get("roleStats"):return Gear.bonus(item,job,false)
	return str(item.get("description",""))

func _where(item:Dictionary,job:String) -> String:
	if item.kind=="clothes":return "Worn  ·  Wardrobe" if active(item.id) else "Wardrobe"
	if item.get("restaurantOnly"):return "On loan"
	if grid.stock.has(item.id):
		return ("Carried" if grid.spots.has(item.id) else "Misc")+"  ·  %d × %d"%[item.w,item.h]
	if item.get("worn"):return str(item.slot).capitalize()+("  ·  Equipped" if active(item.id) else "")
	var slot:=Gear.slot(item,stock,job) if stock.has("slots") and job in stock.get("roleSlots",{}) else str(item.kind).capitalize()
	return Gear.grade(item)+"  ·  "+slot

func details(item:Dictionary,job:String) -> String:
	var lines:=PackedStringArray([_label(item),_where(item,job),_benefit(item,job)])
	if item.get("description") and item.description not in lines:lines.append(item.description)
	if item.has("allowedRoleIds"):
		lines.append(Gear.roles(item,stock)+"  ·  Level %d"%int(item.get("requiredRoleLevel",1)))
		var jobs:=PackedStringArray()
		for row in state.get("loadouts",[]):
			if row.itemId==item.id:jobs.append(Gear.role(row.roleId))
		if jobs:lines.append("Equipped for "+", ".join(jobs))
	if item.get("edition"):
		var edition:Dictionary=item.edition
		var count:int=Gear.progress(item,job,state).count
		lines.append("%s  ·  %d / %d equipped"%[edition.setName,count,edition.required])
		lines.append(edition.special+"  ·  "+edition.specialty)
	if item.get("monthlyCents",0)>0:lines.append(UI.money(item.monthlyCents)+" per month")
	if item.kind=="clothes":
		lines.append("Change clothes or sell at a wardrobe.")
		var price=profile.styleShop.get("resaleCents",{}).get(item.id)
		if price!=null:lines.append("Resale   "+UI.money(price))
	if grid.stock.has(item.id):lines.append("Drag to Misc or select a free square.")
	return "\n".join(lines)

func choose(id:String) -> void:
	var old:=selected
	selected=id
	grid.chosen=id if grid.stock.has(id) else ""
	grid.queue_redraw()
	_paint(old)
	_paint(id)
	cancel.visible=grid.target!=Grid.OUT
	notice.text=""
	action.visible=false
	role_picker.visible=false
	if not catalog.has(id):
		caption.text="Your items"
		description.text="Select an item to manage it. Hover for bonuses, job requirements and upkeep."
		hint.text="Click + to see what fits. Drag items to move them. Right-click to remove."
		notice.text="Clothes are kept in your wardrobe."
		return
	var item:Dictionary=catalog[id]
	var jobs:=_jobs(item)
	if old!=id or target_role not in jobs:target_role=preferred(item)
	role_picker.clear()
	for job in jobs:
		var index:=role_picker.item_count
		role_picker.add_item(Gear.role(job))
		role_picker.set_item_metadata(index,job)
		if job==target_role:role_picker.select(index)
	role_picker.visible=not item.get("restaurantOnly",false) and not jobs.is_empty()
	role_picker.disabled=jobs.size()==1 or busy
	show_item(item)

func show_item(item:Dictionary) -> void:
	caption.text=_label(item)
	description.text=_where(item,target_role)+"   ·   "+_benefit(item,target_role)
	var tip:=details(item,target_role)
	description.tooltip_text=tip
	caption.tooltip_text=tip
	notice.text=""
	action.visible=false
	if item.kind=="clothes":
		hint.text="Change clothes at your wardrobe. You can also sell them there to free a hanger."
		var room:Dictionary=profile.styleShop.get("wardrobe",{})
		if room:
			var status:="Wardrobe full" if room.free==0 else "Wardrobe"
			notice.text="%s   ·   %d / %d hangers used"%[status,room.used,room.capacity]
	elif item.get("restaurantOnly"):
		hint.text="On loan from work. Return this tool at the supply closet."
	elif not state.has("draftRevision"):
		hint.text="Open inventory to refresh your gear."
	elif grid.stock.has(item.id):
		action.visible=true
		action.text="Remove" if grid.spots.has(item.id) else "Auto-fit"
		hint.text="Drag to move, or right-click to remove." if grid.spots.has(item.id) else "Drag onto Misc or click a free square. Auto-fit uses the first opening."
	elif item.get("worn"):
		action.visible=true
		action.text="Unequip" if active(item.id) else "Equip"
		hint.text="Uses your %s slot."%item.slot
		for key in profile.styleShop.equipped:
			if key!=item.id and catalog.get(key,{}).get("slot")==item.slot:
				action.text="Replace"
				hint.text="Replaces "+_label(catalog[key])+"."
	elif role_picker.visible:
		action.visible=true
		if item.kind=="consumable":
			var count:=0
			for row in state.get("queuedBoosts",[]):
				if row.itemId==item.id and row.roleId==target_role:count+=int(row.quantity)
			action.text="Use one"
			hint.text="%d owned  ·  %d queued\nUse on your next eligible action."%[owned.get(item.id,0),count]
		else:
			var current:=_current(target_role,_slot(item,target_role))
			action.text="Equip" if not current else ("Unequip" if current==item.id else "Replace")
			hint.text="Replaces "+_label(catalog.get(current,{}))+"." if current and current!=item.id else "Applies to your "+Gear.role(target_role)+" loadout."
	else:
		hint.text="No compatible job slot."
	if item.get("edition"):
		var edition:Dictionary=item.edition
		var progress:=Gear.progress(item,target_role,state)
		notice.text="%s   ·   %s   ·   %d / %d pieces"%[edition.setName,"Active" if progress.active else "Inactive",progress.count,edition.required]
	var limits:Dictionary=game.bootstrap.get("career",{}).get("hardship",{})
	if not item.get("restaurantOnly",false) and limits.get("styleDisabled" if personal.has(item.id) else "gearDisabled",false):
		notice.text="Bonus paused during financial hardship. See Finances for details."
	hint.tooltip_text=hint.text
	action.disabled=busy

func _inspect_board(id:String) -> void:
	if grid.target!=Grid.OUT:clear_target()
	choose(id)

func pick(id:String) -> void:
	if busy:return
	if grid.target!=Grid.OUT:
		var cell:=grid.fit_at(id,grid.target)
		if cell==Grid.OUT:
			warn("This item no longer fits. Choose another square.")
			return
		place(id,cell.x,cell.y)
	else:choose(id)

func pick_cell(cell:Vector2i) -> void:
	if busy:return
	if grid.target==cell:
		clear_target()
		return
	grid.target=cell
	selected=""
	scroll.scroll_vertical=0
	refresh()

func _target_hint() -> void:
	cancel.visible=true
	hint.text="Pick an item above for this square." if compact else "Pick an item on the left for this square."
	caption.text="Fits here   ·   %d"%rows.size()
	description.text="Select a tile to place it. Carried items can move here too."
	notice.text="Choose another square or select Show all."
	if rows.is_empty():hint.text="Nothing you own fits. Move another item or buy a Misc item."

func clear_target() -> void:
	grid.target=Grid.OUT
	refresh()

func activate() -> void:
	if busy or not action.visible or not catalog.has(selected):return
	var item:Dictionary=catalog[selected]
	if item.kind=="clothes" or item.get("restaurantOnly"):return
	var order:={"itemId":selected}
	if personal.has(selected):
		order.action="unequip" if active(selected) else "equip"
	else:
		order.roleId=target_role
		if item.kind=="consumable":
			order.action="use"
			order.expectedQuantity=owned.get(selected,0)
		else:
			order.slotId=_slot(item,target_role)
			var current:=_current(target_role,order.slotId)
			order.action="unequip" if current==selected else "equip"
			if current and current!=selected:order.replaceId=current
	send(order)

func remove(id:String) -> void:
	send({"action":"unequip","itemId":id})

func place(id:String,x:int,y:int) -> void:
	if not grid.fits(id,Vector2i(x,y)):
		warn("That item won't fit there.")
		return
	if grid.spots.has(id) and grid.spots[id].position==Vector2i(x,y):return
	send({"action":"equip","itemId":id,"x":x,"y":y})

func warn(message:String) -> void:
	notice.text=message
	notice.tooltip_text=message

func send(order:Dictionary) -> void:
	if busy or not state.has("draftRevision"):return
	busy=true
	action.disabled=true
	grid.enabled=false
	role_picker.disabled=true
	order.revision=state.draftRevision
	warn("Saving…")
	game.api.request_json(ENDPOINT+"/manage",HTTPClient.METHOD_POST,order,_receipt.bind(profile,game.bootstrap.get("inventory"),order,_done),true)

# Finish applying a successful receipt even if the overlay has been dismissed.
static func _receipt(ok:bool,data:Dictionary,code:int,character:Dictionary,inventory:Variant,order:Dictionary,callback:Callable) -> void:
	if ok:ok=apply_state(character,data,inventory)
	if callback.is_valid():callback.call(ok,data,code,order)

func _done(ok:bool,data:Dictionary,_code:int,order:Dictionary) -> void:
	if is_queued_for_deletion():return
	if not ok:
		var error:String=data.get("error",{}).get("message","Could not confirm that change.")
		game.api.request_json(ENDPOINT+"?gear=1",HTTPClient.METHOD_GET,{},_sync.bind(error),true)
		return
	grid.target=Grid.OUT
	selected=order.itemId
	var label:=_label(catalog[selected])
	var message:=label+" equipped."
	if order.action=="use":message=label+" queued for "+Gear.role(order.roleId)+"."
	elif order.action=="unequip":message=label+" returned to inventory."
	elif grid.stock.has(selected):message=label+" placed in Misc."
	_accept(data,message)
	grid.chosen=""
	grid.queue_redraw()

func _sync(ok:bool,data:Dictionary,_code:int,message:String) -> void:
	if ok and apply_state(profile,data,game.bootstrap.get("inventory")):
		_accept(data,message)
	else:
		busy=false
		refresh()
		warn(message+" Reopen inventory to refresh.")

func _accept(data:Dictionary,message:String) -> void:
	busy=false
	state=data
	changed.emit(data)
	# The character sheet's receipt listener also recomputes equipped
	# stats and rebuilds its tiles. The standalone sheet owns its refresh.
	if not compact:refresh()
	warn(message)
