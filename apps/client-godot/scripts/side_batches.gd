extends Panel
## One rail for the hot line, prep bench and serving wells. Quantity is
## chosen before starting the batch. Cold batches stay at prep until stored.
signal requested(payload:Dictionary)
signal dismissed
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/menu_art.gd")
const ColdPrep=preload("res://scripts/cold_prep.gd")
const INK=Color("0e354c")
const MINT=Color("a0f1d4")
const GOLD=Color("ffd484")
var mode:=""
var appliance:=""
var summary:Label
var rows:=VBoxContainer.new()
var scroll:=ScrollContainer.new()
var choices:Array=[]
var close:Button
var signature:=-1
var width:=0.
var pending_until:=0
var pending_version:=-1
var timers:={}
var countdowns:={}
var icons:={}
var bowl:ColdPrep
var rail_bounds:Rect2
var latest:Dictionary={}
var worker:=""
var mixing_id:=""
var retiring:=""

func setup(kind:String,id:String) -> void:
	mode=kind
	appliance=id
	width=size.x-42.
	add_theme_stylebox_override("panel",UI.box(Color("0d344bfa"),Color("40778c"),24,2))
	UI.text(self,Rect2(16,12,size.x-112,42),{"start":"Hot sides","prep":"Cold sides","store":"Bain-marie","bake":"Convection oven"}[mode],21,UI.PAPER,800)
	close=UI.button(self,Rect2(size.x-94,15,80,38),"Orders" if mode=="start" else "Close",dismissed.emit,16)
	UI.skin(close,INK,MINT,Color("217780"),16)
	summary=UI.text(self,Rect2(16,54,size.x-30,34),"",15,MINT,670)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(13,93,size.x-24,size.y-110))
	scroll.add_child(rows)
	rows.add_theme_constant_override("separation",7)

static func shortfall(side:Dictionary) -> int:
	return maxi(0,int(side.needed)-int(side.ready)-int(side.cooking))

static func missing(needs:Array,orders:Array) -> Array[String]:
	var result:Array[String]=[]
	for item in needs:
		var left:=int(item.needed)
		var working:=0
		var grill:=0
		var oven:=0
		var station:="Grill" if item.hot else "Prep"
		for stock in orders:
			if stock.sideId!=item.sideId:continue
			left-=int(stock.ready)
			working+=int(stock.get("cooking",0))
			grill+=int(stock.get("finishGrill",0))
			oven+=int(stock.get("finishOven",0))
			if stock.get("bakeable"):station="Grill or oven"
		if left<=0:continue
		# A batch in progress still blocks plating. Avoid sending the cook to
		# start a duplicate while the first batch waits to come off heat.
		var take:=mini(grill,left)
		if take:
			result.append("%d × %s · Finish at grill"%[take,item.label])
			left-=take
		take=mini(oven,left)
		if take:
			result.append("%d × %s · Take out of oven"%[take,item.label])
			left-=take
		if not left:continue
		working=maxi(0,working-grill-oven)
		if working:
			var status:="Cooking" if item.hot else "Preparing"
			result.append("%d × %s · %s"%[mini(working,left),item.label,status])
		if left>working:result.append("%d × %s · %s"%[left-working,item.label,station])
	return result

func _row(height:float,caption:String,tint:Color=UI.PAPER) -> Panel:
	var row:=Panel.new()
	row.custom_minimum_size=Vector2(width,height)
	rows.add_child(row)
	row.add_theme_stylebox_override("panel",UI.box(INK if height>38 else Color.TRANSPARENT,Color.TRANSPARENT,14))
	UI.text(row,Rect2(9,4,width-18,27),caption,16,tint,720)
	row.tooltip_text=caption
	return row

func _send(payload:Dictionary,version:int) -> void:
	if version==pending_version and Time.get_ticks_msec()<pending_until:return
	pending_version=version
	pending_until=Time.get_ticks_msec()+1400
	requested.emit(payload)

func _mix(payload:Dictionary,side:Dictionary) -> void:
	if is_instance_valid(bowl) or not side.get("prep"):return
	rail_bounds=get_rect()
	for child in get_children():child.hide()
	var center:=rail_bounds.get_center()
	size=ColdPrep.SIZE
	position=center-size*.5
	bowl=ColdPrep.new()
	UI.place(self,bowl,Rect2(Vector2.ZERO,size))
	bowl.setup(side,payload.count)
	choices=bowl.choices
	bowl.cancelled.connect(leave_bowl)
	bowl.finished.connect(func(grams:Array,turns:float):
		var measured:=payload.merged({"grams":grams,"turns":turns})
		var version:=int(latest.get("version",0))
		retiring=mixing_id
		mixing_id=""
		_restore()
		_send(measured,version))

func leave_bowl() -> void:
	if mixing_id:
		retiring=mixing_id
		mixing_id=""
		requested.emit({"action":"relief","id":retiring})
	if is_instance_valid(bowl):_restore()

func _restore(blocked:=false) -> void:
	bowl.hide()
	bowl.queue_free()
	bowl=null
	position=rail_bounds.position
	size=rail_bounds.size
	for child in get_children():
		if not child.is_queued_for_deletion():child.show()
	choices=[]
	signature=-1
	refresh(latest,blocked)

func _action(parent:Panel,bounds:Rect2,label:String,payload:Dictionary,version:int,blocked:bool,side:Dictionary={}) -> Button:
	var mix:bool=mode=="prep" and payload.action=="prep"
	var action:=_mix.bind(payload,side) if mix else _send.bind(payload,version)
	var b:=UI.button(parent,bounds,label,action,16)
	UI.skin(b,Color("0b777b") if not blocked else INK,Color("53979a"),Color("21948e"),14)
	b.disabled=blocked or (mix and not side.get("prep"))
	choices.append(b)
	return b

func _holding(pan:Dictionary,in_well:bool,can_store:bool,version:int,can_lift:=false) -> void:
	var item:=_row(72,"%s × %d"%[pan.label,pan.remaining])
	var picture:=Art.texture(pan.sideId,[],"","side")
	var offset:=9.
	if picture:
		var icon:=TextureRect.new()
		icon.texture=picture
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icons[pan.id]=icon
		UI.place(item,icon,Rect2(4,29,54,40))
		offset=59.
	var mine:bool=not worker.is_empty() and pan.get("carrier")==worker
	var transfer:=mode=="store" and not in_well and (mine or worker.is_empty())
	var lift:bool=mode!="store" and not in_well and pan.applianceId==appliance and (mine or can_lift and not pan.get("carrier"))
	var place:String=pan.get("sourceLabel","In well" if in_well else "On pass" if pan.hot else "At prep")
	item.tooltip_text=place+"   ·   "+str(pan.get("supplies","House supplies"))
	if pan.get("carrier"):place="Carrying" if mine else "In transit"
	UI.text(item,Rect2(offset,30,width-offset-(102 if transfer or lift else 6),35),place,13,MINT,660)
	if transfer:
		_action(item,Rect2(width-95,29,86,36),"Store",{"action":"store","id":pan.id,"applianceId":appliance},version,not can_store)
	elif lift:
		_action(item,Rect2(width-95,29,86,36),"Return" if mine else "Carry",{"action":"return" if mine else "pickup","id":pan.id},version,false)

func _tick(now:int,pans:Array) -> void:
	for pan in pans:
		if icons.has(pan.id):
			icons[pan.id].modulate=Color("653819").lerp(Color.WHITE,clampf(float(pan.quality)*.01,0.,1.))
	for label in countdowns:
		label.text="Preparing   ·   %ds"%maxi(0,ceili((countdowns[label]-now)*.001))
	for button in timers:
		var wait:=ceili((timers[button]-now)*.001)
		button.text="%ds"%wait if wait>0 else ("Take out" if mode=="bake" else "Finish")
		button.disabled=wait>0

func refresh(snapshot:Dictionary,blocked:=false,preview:=0) -> void:
	var kitchen:Dictionary=snapshot.get("kitchen",{})
	if mode=="prep":
		latest=snapshot
		var reserved:Dictionary={}
		for pan in kitchen.get("sidePans",[]):
			if pan.get("mixing") and pan.applianceId==appliance and pan.workerId==worker and pan.id!=retiring:reserved=pan
		if reserved:
			if not is_instance_valid(bowl):
				for side in kitchen.sideOrders:
					if side.sideId!=reserved.sideId:continue
					mixing_id=reserved.id
					_mix({"action":"prep","id":reserved.id,"applianceId":appliance,"sideId":side.sideId,"count":reserved.amount},side)
			return
		if is_instance_valid(bowl):
			if not mixing_id and not blocked and kitchen.get("sideOrders",[]).any(func(side):return side.sideId==bowl.side_id and side.get("prep")==bowl.recipe):
				return
			mixing_id=""
			_restore(blocked)
			return
	var now:=int(snapshot.get("serverTime",0))
	var version:=int(snapshot.get("version",0))
	var pans:Array=kitchen.get("sidePans",[])
	var orders:Array=kitchen.get("sideOrders",[])
	var mains:Array=kitchen.get("heldMains",[]) if mode=="start" else []
	var store:={}
	var available:=[]
	var racks:=0
	for unit in kitchen.get("sideStores",[]):
		if unit.id==appliance:store=unit
	for unit in kitchen.get("appliances",[]):
		if unit.id==appliance:available=range(1,int(unit.count)+1)
	for pan in kitchen.get("burners",[]):
		if pan.applianceId==appliance:available.erase(int(pan.position))
	if mode=="bake":
		for unit in kitchen.get("ovens",[]):
			if unit.id==appliance:racks=int(unit.count)
		available=range(1,racks+1)
		for pan in pans:
			if pan.applianceId==appliance and pan.state=="cooking":available.erase(int(pan.position))
	if preview:available.erase(preview)
	# Keep focus and scroll intact on ordinary clock ticks, including when
	# the player is about to release a mouse button over a quantity.
	var contents:=[]
	for pan in pans:
		contents.append([pan.id,pan.state,pan.storageId,pan.remaining,pan.get("carrier")])
	var carrying:bool=not worker.is_empty() and pans.any(func(p):return p.get("carrier")==worker)
	var can_lift:bool=not blocked and not carrying and not worker.is_empty() and not kitchen.get("sideStores",[]).is_empty()
	if carrying:blocked=true
	var key:=hash([contents,orders,mains,store,available,racks,blocked])
	if key==signature or (signature!=-1 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		_tick(now,pans)
		return
	signature=key
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	choices.clear()
	timers.clear()
	countdowns.clear()
	icons.clear()
	var wells:={}
	for pan in pans:
		if pan.storageId and pan.storageId==appliance:wells[pan.sideId]=true
	if mode=="store":
		if not store:
			summary.text="Station unavailable"
			return
		summary.text="%d / %d wells    ·    %d / %d portions"%[wells.size(),store.wells,store.used,store.capacity]
	elif mode=="prep":summary.text="Preparing a batch" if blocked else "Portions per batch"
	elif mode=="bake":
		if not racks:
			summary.text="Oven unavailable"
			return
		summary.text="%d of %d racks free"%[available.size(),racks]
	else:summary.text="Grill in use" if blocked else "%d free burner%s"%[available.size(),"" if available.size()==1 else "s"]
	for pan in pans:
		if pan.state!="cooking" or pan.applianceId!=appliance or mode=="store":continue
		var row:=_row(76,"%s × %d"%[pan.label,pan.amount],GOLD)
		var note:=UI.text(row,Rect2(9,31,width-110,39),"Pan %d"%int(pan.position) if pan.hot else "Preparing",15,MINT,660)
		if mode=="bake":note.text="Rack %d"%int(pan.position)
		if pan.hot and not blocked:
			var finish:=_action(row,Rect2(width-98,31,88,37),"Finish",{"action":"finish","id":pan.id,"applianceId":appliance},version,false)
			timers[finish]=int(pan.readyAt)
		elif not pan.hot:
			note.size.x=width-18
			countdowns[note]=int(pan.readyAt)
	if mode=="store":
		for pan in pans:
			if pan.storageId==appliance:_holding(pan,true,false,version)
	for pan in pans:
		if pan.state!="holding" or (mode!="store" and pan.hot!=(mode!="prep")):continue
		if mode=="bake" and (pan.applianceId!=appliance or pan.storageId):continue
		if mode=="store" and pan.storageId:continue
		var can_store:bool=store and store.capacity-store.used>=pan.remaining and (wells.has(pan.sideId) or wells.size()<store.wells)
		_holding(pan,not pan.storageId.is_empty(),can_store,version,can_lift)
	if mains:_row(34,"Mains on pass",GOLD)
	for held in mains:_row(36,"%s · %s"%[held.table,held.name])
	if mode!="store":
		# A side may already be in a pan or the bain-marie. Put shortages
		# above covered orders, retaining all four sizes for intentional prep.
		var options:=0
		for section in 3:
			var header:=false
			for side in orders:
				if side.hot!=(mode!="prep"):continue
				if mode=="bake" and not side.get("bakeable"):continue
				var short:=shortfall(side)
				if section!=(0 if short else 1 if side.needed else 2):continue
				options+=1
				if not header:
					_row(34,["Still needed","In prep or ready","Make ahead"][section],GOLD)
					header=true
				var row:=_row(108,side.label)
				var text:="Make %d · "%short if short else ""
				text+="%d ready"%int(side.ready)
				if side.cooking:text+=" · %d in prep"%int(side.cooking)
				if mode=="bake":text+=" · %ds"%int(side.seconds)
				UI.text(row,Rect2(9,28,width-16,29),text,13,GOLD if short else MINT,660)
				row.tooltip_text="%s · %d ordered · %d ready · %d in prep"%[side.label,side.needed,side.ready,side.cooking]
				var step:=(width-10.)/4.
				for i in 4:
					var payload:={"action":mode,"sideId":side.sideId,"count":i+1}
					if mode=="prep" and worker:
						payload.action="begin"
						payload.applianceId=appliance
					if mode!="prep" and available:
						payload.applianceId=appliance
						payload.position=available[0]
					_action(row,Rect2(8.+step*i,61,step-6.,39),str(i+1),payload,version,blocked or (mode!="prep" and not available),side)
		if mode=="bake" and not options:_row(36,"No oven sides on this menu",MINT)
	if not rows.get_child_count():_row(36,"No sides waiting",MINT)
	_tick(now,pans)
