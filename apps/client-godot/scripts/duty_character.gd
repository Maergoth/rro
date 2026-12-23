extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Shared character sheet. On duty, live presence owns equipment and loans.
## The private inventory endpoint supplies reserves only when requested.
const UI=preload("res://scripts/atlas_ui.gd")
const Gear=preload("res://scripts/work_gear.gd")
const Art=preload("res://scripts/style_art.gd")
const Grid=preload("res://scripts/carry_grid.gd")
const Room=preload("res://scripts/iso_room.gd")
const Progress=preload("res://scripts/duty_progress.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const PALE:=Color("e4f4f7")
const MINT:=Color("dbf7eb")
const PAPER:=Color("fcfeff")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
var game
var profile:Dictionary
var title:Label
var card:Control
var role_label:Label
var job:String
var role_id:String
var back:Button
var viewer
var inventory:Dictionary={}
var catalog:Dictionary={}
var meters:Dictionary={}
var speed:Label
var equipped:Array=[]
var stat_totals:Dictionary={}
var bag:Array=[]
var personal:Dictionary={}
var grid
var selected:=""
var tabs:Dictionary={}
var reserve:=false
var fetched:=false
var fetching:=false
var rows:Dictionary={}
var scroll:ScrollContainer
var caption:Label
var description:Label
var signature:=0
var tick:=0.
var sections:Dictionary={}
var progress
var wallet:Label
var condition_note:Label
var identity:Control
var account_level:int
var account_xp:int
var section:="Character"
var on_duty:=true

func _panel(parent:Control,area:Rect2,tint:Color,radius:int) -> Panel:
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,radius))
	UI.place(parent,panel,area)
	return panel

func setup(host) -> void:
	game=host
	profile=game.bootstrap.character
	on_duty=game.latest_snapshot.has("vitals") and game.get("presence_kind")!="guest"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	z_index=60
	UI.block(self,Rect2(0,0,1600,900),Color("082a49ad"))
	card=_panel(self,Rect2(120,50,1360,800),PAPER,41)
	add_to_group("ui_scale_views")
	resized.connect(refresh_ui_scale)
	back=UI.back_button(card,Rect2(36,30,178,55),close,"Back to shift" if on_duty else "Back")
	back.tooltip_text="Close with C or Escape."
	UI.text(card,Rect2(231,16,371,57),profile.name,34,INK,840,HORIZONTAL_ALIGNMENT_LEFT,true)
	role_label=UI.text(card,Rect2(232,72,370,29),"",18,SEA,780)
	for key in (["Character","Profession","Performance"] if on_duty else ["Character","Profession"]):
		var b:=UI.button(card,Rect2(610+sections.size()*164,30,154,55),key,_section.bind(key),17)
		sections[key]=b
		for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(mode,INK)
	UI.text(card,Rect2(1110,24,210,29),"Shared cash",15,MID,680,RIGHT)
	wallet=UI.text(card,Rect2(1110,53,210,34),"",20,SEA,790,RIGHT)
	account_level=profile.level
	account_xp=profile.xp
	_cash(profile.cashCents)
	game.api.get_json("/v1/characters",_account)
	for item in game.bootstrap.content.roleEquipment.items:catalog[item.id]=item
	for item in profile.get("styleShop",{}).get("catalog",[]):
		catalog[item.id]=item
		personal[item.id]=item
	identity=Control.new()
	UI.place(card,identity,Rect2(0,0,1360,800))
	identity.mouse_filter=MOUSE_FILTER_IGNORE
	card=identity
	_panel(card,Rect2(36,121,375,641),Color("d6f0f1"),29)
	title=UI.text(card,Rect2(47,130,353,34),str(profile.training.classLabel),19,INK,820,CENTER)
	title.mouse_filter=MOUSE_FILTER_STOP
	title.tooltip_text="Your title follows your skill investments. Your current job appears under your name."
	if Room.available():
		viewer=load("res://scripts/gear_view.gd").new()
		UI.place(card,viewer,Rect2(40,165,367,533))
		# The character shader is unlit. Rigid pocket tools use world materials.
		var ambient:=Environment.new()
		ambient.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		ambient.ambient_light_color=Color("fff9ea")
		ambient.ambient_light_energy=.65
		viewer.camera.environment=ambient
		var light:=DirectionalLight3D.new()
		light.rotation_degrees=Vector3(-40,-30,0)
		viewer.root_3d.add_child(light)
		UI.text(card,Rect2(48,704,352,39),"Drag to turn    ·    Scroll to zoom",16,MID,640,CENTER)
	else:
		UI.text(card,Rect2(42,373,360,64),"3D preview unavailable",20,MID,680,CENTER)
	_stats()
	_items()
	progress=Progress.new()
	UI.place(identity.get_parent(),progress,Rect2(36,121,1286,641))
	progress.setup(self)
	_refresh()
	_section("Character")
	refresh_ui_scale()

func refresh_ui_scale() -> void:
	if not is_instance_valid(identity):return
	var frame:=identity.get_parent_control()
	var ratio:=minf(preload("res://scripts/video_settings.gd").ui_scale(),minf(size.x/1360.,size.y/800.))
	frame.scale=Vector2.ONE*ratio
	frame.position=(size-frame.size*ratio)*.5

func _cash(amount:int) -> void:
	var whole:=str(floori(absi(amount)/100.))
	for pos in range(whole.length()-3,0,-3):whole=whole.insert(pos,",")
	wallet.text=("−" if amount<0 else "")+"$"+whole+".%02d"%(absi(amount)%100)

func _account(ok:bool,data:Dictionary,_code:int) -> void:
	if not ok or is_queued_for_deletion():return
	for person in data.characters:
		if person.id!=profile.id:continue
		if person.level<profile.level:return
		account_level=person.level
		account_xp=person.xp
		if person.has("skillPoints") and not progress.pending:profile.skillPoints=person.skillPoints
		_cash(data.cashCents)
		_role_text()
		if progress.visible:progress.refresh(game.latest_snapshot)
		break

func _section(key:String) -> void:
	section=key
	for id in sections:
		UI.skin(sections[id],MINT if id==key else PALE,SEA if id==key else PALE,Color("c9eee8"),27)
		sections[id].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,27,2))
	identity.visible=key=="Character"
	progress.visible=not identity.visible
	if progress.visible:progress.open(key)

func _stats() -> void:
	var area:=_panel(card,Rect2(431,121,360,641),INK,29)
	if on_duty:_condition(area)
	else:
		UI.text(area,Rect2(24,12,309,45),"Career",24,PAPER,840)
		var jobs:Array=profile.get("roleProgress",[])
		var completed:=0
		for job_record in jobs:completed+=int(job_record.tasksCompleted)
		var lines:=[["Active role",Gear.role(profile.activeRoleId)],["Tasks completed",str(completed)],
			["Reputation",str(profile.reputation)],["Walking speed","%d%%"%roundi(100.+float(profile.get("webEffects",{}).get("speed",0.)))]]
		for i in lines.size():
			UI.text(area,Rect2(24,63+i*48,162,43),lines[i][0],16,PAPER,680)
			UI.text(area,Rect2(182,63+i*48,151,43),lines[i][1],16,Color("8df4d5"),790,RIGHT)
		var hint:=UI.text(area,Rect2(24,264,310,58),"Open Profession to spend skill points in any job.",16,Color("d6f0f1"),600)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.block(area,Rect2(23,333,312,1),Color("52728c"))
	UI.text(area,Rect2(24,346,300,39),"Stats",23,PAPER,810)
	var i:=0
	for attr in game.bootstrap.content.attributes:
		var y:=394+i*44
		var row:=_panel(area,Rect2(18,y,324,40),Color("1c4969") if i%2==0 else INK,14)
		row.tooltip_text=attr.description
		row.set_meta("base_tip",attr.description)
		UI.text(row,Rect2(11,0,239,40),attr.label,18,PAPER,650)
		stat_totals[attr.id]=UI.text(row,Rect2(202,0,107,40),"—",21,Color("adf7dc"),820,RIGHT)
		i+=1

func _condition(area:Panel) -> void:
	UI.text(area,Rect2(24,12,309,45),"Condition",24,PAPER,840)
	for id in ["physical","mental"]:
		var y:=65+meters.size()*78
		UI.text(area,Rect2(24,y,187,27),"Physical Health" if id=="physical" else "Mental Health",18,PAPER,760)
		var total:=UI.text(area,Rect2(185,y,148,27),"",17,PAPER,750,RIGHT)
		var track:=_panel(area,Rect2(25,y+37,308,14),Color("325976"),7)
		var fill:=_panel(track,Rect2(0,0,308,14),Color("ff7980") if id=="physical" else Color("32bfea"),7)
		meters[id]={"fill":fill,"value":total}
	UI.text(area,Rect2(24,222,204,35),"Walking speed",18,PAPER,720)
	speed=UI.text(area,Rect2(224,222,109,35),"",20,Color("8df4d5"),790,RIGHT)
	condition_note=UI.text(area,Rect2(24,263,310,65),"",16,Color("d6f0f1"),600)

func _items() -> void:
	for key in ["Equipped","Inventory"]:
		var b:=UI.button(card,Rect2(814+tabs.size()*195,121,184,45),key,_tab.bind(key=="Inventory"),18)
		tabs[key]=b
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(state,INK)
	scroll=ScrollContainer.new()
	UI.place(card,scroll,Rect2(812,180,516,224))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	scroll.add_child(Control.new())
	var used:=0
	var styles:Dictionary=profile.get("styleShop",{})
	for carried in styles.get("carried",[]):
		if personal.has(carried.itemId):
			var item:Dictionary=personal[carried.itemId]
			bag.append(item.id)
			used+=int(item.w)*int(item.h)
	UI.text(card,Rect2(814,418,482,35),"Bag   ·   %d / 12 spaces"%used,20,INK,820)
	grid=Grid.new()
	UI.place(card,grid,Rect2(814,463,244,183))
	grid.setup(personal.values(),styles.get("carried",[]),"",[])
	grid.mouse_filter=MOUSE_FILTER_IGNORE
	for id in grid.spots:
		var region:Rect2=grid.bounds(grid.spots[id])
		var inspect:=UI.button(card,Rect2(region.position+grid.position,region.size),"",_choose.bind(id))
		UI.skin(inspect,Color.TRANSPARENT,Color.TRANSPARENT,Color("ddffed24"),13)
		inspect.tooltip_text=personal[id].label
	var intro:=UI.text(card,Rect2(1079,462,240,179),"Select an item to see its effect.\n\nChange personal gear off the clock.",17,MID,655)
	intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_panel(card,Rect2(812,662,510,101),PALE,19)
	caption=UI.text(card,Rect2(827,665,483,31),"",18,SEA,820)
	description=UI.text(card,Rect2(827,696,482,61),"",15,INK,620)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _tab(show_inventory:bool) -> void:
	reserve=show_inventory
	if reserve and not fetched and not fetching:
		fetching=true
		game.api.get_json("/v1/character/inventory",_received)
	_list()

func _received(ok:bool,data:Dictionary,_code:int) -> void:
	if is_queued_for_deletion():return
	fetching=false
	fetched=ok
	if ok:
		for entry in data.ownedItems:
			if entry.quantity>0:inventory[entry.itemId]=int(entry.quantity)
		for id in profile.get("styleShop",{}).get("owned",[]):inventory[id]=1
	if reserve:_list()

func _list() -> void:
	var list:Control=scroll.get_child(0)
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	for key in tabs:
		var active:bool=(key=="Inventory")==reserve
		UI.skin(tabs[key],MINT if active else PALE,SEA if active else PALE,Color("c9eee8"),23)
		tabs[key].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,2))
	var ids:Array=inventory.keys() if reserve else equipped
	for id in ids:
		if not catalog.has(id) or rows.has(id):continue
		var item:Dictionary=catalog[id]
		var b:=UI.button(list,Rect2(0,74*rows.size(),490,68),"",_choose.bind(id))
		rows[id]=b
		var tint:=Gear.tint(item) if item.has("rarity") else SEA
		var count:int=inventory.get(id,1) if reserve else 1
		var item_name:String=item.get("label",item.get("name",""))
		if count>1:item_name+="   ×%d"%count
		var hint:=_benefit(item)
		if item.get("restaurantOnly",false):hint="On loan   ·   "+hint
		elif _bonus_paused(id):hint="Bonus paused   ·   Financial hardship"
		elif reserve and id in equipped:hint="Equipped   ·   "+hint
		elif id in bag:hint="In bag   ·   "+hint
		if personal.has(id):Art.icon(b,id,Rect2(9,2,64,63))
		else:Gear.icon(b,item,Rect2(9,2,64,63))
		Gear._line(b,Rect2(85,4,392,30),item_name,18,tint,810,HORIZONTAL_ALIGNMENT_LEFT)
		Gear._line(b,Rect2(85,34,392,28),hint,16,MID,650,HORIZONTAL_ALIGNMENT_LEFT)
		b.tooltip_text=str(item.get("description",hint))
	if rows.is_empty():
		var message:="Nothing equipped for this job."
		if reserve:message="Loading inventory…" if fetching else ("No personal items yet." if fetched else "Select Inventory to try again.")
		UI.text(list,Rect2(2,27,490,80),message,19,MID,660,CENTER)
	list.custom_minimum_size=Vector2(490,maxi(140,74*rows.size()))
	scroll.scroll_vertical=0
	_choose(rows.keys()[0] if rows else (bag[0] if bag else ""))

func _bonus_paused(id:String) -> bool:
	if catalog.get(id,{}).get("restaurantOnly"):return false
	var limits:Dictionary=game.bootstrap.get("career",{}).get("hardship",{})
	return limits.get("styleDisabled" if personal.has(id) else "gearDisabled",false)

func _benefit(item:Dictionary) -> String:
	if item.has("effect"):return item.effect
	if item.get("roleStats"):return Gear.bonus(item,role_id,false)
	return str(item.get("description",""))

func _choose(id:String) -> void:
	selected=id
	grid.chosen=id if id in bag else ""
	grid.queue_redraw()
	for key in rows:
		UI.skin(rows[key],MINT if key==id else PALE,SEA if key==id else PALE,Color("caefea"),17)
	if not catalog.has(id):
		caption.text="No item selected"
		description.text="Equipped items and bag bonuses appear here."
		return
	var item:Dictionary=catalog[id]
	caption.text=item.get("label",item.get("name",""))
	description.text=_benefit(item)
	if item.get("edition"):
		var edition:Dictionary=item.edition
		var count:=0
		for piece in edition.members:
			if piece.id in equipped:count+=1
		var enabled:bool=count>=edition.required
		caption.text=(edition.setName if edition.required>1 else item.name)+("   ·   Active" if enabled else "   ·   Inactive")
		description.text=edition.special+"\n"+edition.specialty
	if _bonus_paused(id):
		caption.text=item.get("label",item.get("name",""))
		description.text="Bonus paused during financial hardship. See Finances for details."
	description.mouse_filter=MOUSE_FILTER_STOP
	description.tooltip_text=description.text

func _process(delta:float) -> void:
	tick+=delta
	if tick<.2:return
	tick=0
	if is_instance_valid(game):_refresh()

func _role_text() -> void:
	title.text=profile.training.classLabel
	account_level=maxi(account_level,profile.level)
	role_label.text=job+"   ·   Level %d   ·   %d XP"%[account_level,account_xp]

func _health(vitals:Dictionary) -> void:
	var limited:=false
	for key in meters:
		var row:Dictionary=meters[key]
		var cap:=float(vitals.get(key+"Max",100.))
		var value:float=clampf(vitals.get(key,0.),0.,cap)
		var cost:float=vitals.get(key+"Cost",0.)
		row.fill.size.x=308.*value/maxf(1.,cap)
		row.fill.visible=value>0.
		row.value.text=("%d%%"%roundi(value) if vitals else "—")
		if cap>100.:row.value.text="%d/%d"%[roundi(value),cap]
		if cap<100.:
			limited=true
			row.value.text="%d/%d"%[roundi(value),cap]
		if cost>0.:row.value.text="−%.2f   ·   "%cost+row.value.text
		row.value.mouse_filter=MOUSE_FILTER_STOP
		row.value.tooltip_text="Last action   −%.2f"%cost if cost>0. else ""
	condition_note.text="Health caps reduced by hardship.\nSee Finances for restrictions." if limited else "Health recovers between tasks.\nLoss shows your last action."
	speed.text="%d%%"%roundi(vitals.speed*100.) if vitals.has("speed") else "—"

func _refresh() -> void:
	var state:Dictionary=game.latest_snapshot
	if progress.visible:progress.refresh(state)
	if on_duty:_health(state.get("vitals",{}))
	var person:Dictionary={}
	if not on_duty:person=profile.get("appearance",{})
	for p in state.get("presences",[]) if on_duty else []:
		if p.characterId==profile.id:
			person=p
			break
	var token:=hash([person.get("roleId"),person.get("equippedItemIds"),person.get("accessories"),person.get("creator"),profile.name,profile.level])
	if signature==token:return
	signature=token
	role_id=str(person.get("roleId",game.current_role_id))
	if not on_duty:role_id=profile.activeRoleId
	job=Gear.role(role_id) if on_duty else "Off duty"
	_role_text()
	equipped=person.get("equippedItemIds",[]).duplicate()
	for id in person.get("accessories",profile.get("styleShop",{}).get("equipped",[])):
		if id not in bag and id not in equipped:equipped.append(id)
	var creator:Dictionary=person.creator if person.get("creator") is Dictionary else {}
	for item in personal.values():
		if item.kind=="clothes" and creator.get(item.field)==item.value and item.id not in equipped:equipped.append(item.id)
	# On-loan tools are conditional. Only include always-on personal stats.
	var extra:Dictionary={}
	for id in equipped+bag:
		var item:Dictionary=catalog.get(id,{})
		if item.get("restaurantOnly",false) or _bonus_paused(id):continue
		if item.get("rating"):
			var rating:Dictionary=item.rating
			extra[rating.stat]=extra.get(rating.stat,0)+rating.value
		var boosts:Dictionary=item.get("roleStats",{}).get(role_id,{})
		for key in boosts:extra[key]=extra.get(key,0)+boosts[key]
	for stat in profile.get("attributes",[]):
		var key:String=stat.attributeId
		if not stat_totals.has(key):continue
		stat_totals[key].text=Gear.stat_points(extra.get(key,0),stat.value)
		var line:Control=stat_totals[key].get_parent()
		line.tooltip_text=line.get_meta("base_tip")
		if stat.get("homeBonus",0)>0:line.tooltip_text+="\nHome furniture   +%s"%stat.homeBonus
		if stat.get("webBonus",0)>0:line.tooltip_text+="\nSkill web   +%.1f"%stat.webBonus
	if viewer and person:viewer.show_person(person)
	_list()

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or get_viewport().gui_get_focus_owner() is TextEdit:return
	if event is InputEventKey and event.pressed and not event.echo and Bindings.code(event) in [KEY_C,KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		close()

func close() -> void:
	hide()
	queue_free()
