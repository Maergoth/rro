extends Control
const Clearance=preload("res://scripts/shift_clearance.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
## Measure and move bottles locally. Only a validated handoff or break
## changes the stock in a live shift.
signal drill_ready(inputs:Dictionary)
signal retry_drill()
const UI=preload("res://scripts/atlas_ui.gd")
const Camera=preload("res://scripts/bar_camera.gd")
const BarTickets=preload("res://scripts/bar_tickets.gd")
const INK:=Color("112e3c")
const SEA:=Color("106769")
const MINT:=Color("93e5ce")
const GOLD:=Color("ffd48d")
const PAPER:=Color("fff6e3")
const MUTED:=Color("b0c9cd")
const MIDDLE:=HORIZONTAL_ALIGNMENT_CENTER
const END:=HORIZONTAL_ALIGNMENT_RIGHT
const GARNISH:=["Lime","Cherry","Orange","Mint"]
const ROWS:=6
const LIMIT:=12000
var game
var well_id:=""
var camera:=Camera.new()
var gestures:=preload("res://scripts/bar_handoff.gd").new()
var prep:=preload("res://scripts/bar_prep.gd").new()
var stage:=Control.new()
var left:=Panel.new()
var slip:=Panel.new()
var tools:=Control.new()
var gauge:=Control.new()
var tabs:Array[Button]=[]
var prev:Button
var next:Button
var page_number:Label
var page:=0
var stock:=false
var mixing:=false
var lifted:={}
var requested_recipe:=""
var rack:Array[Dictionary]=[]
var rows:Array[Button]=[]
var row_labels:Array[Label]=[]
var row_details:Array[Label]=[]
var row_servers:Array[Label]=[]
var row_status:Array[Label]=[]
var stock_levels:Array[ColorRect]=[]
var idle:Label
var hint:Label
var notice:Label
var recipe_name:Label
var recipe_note:Label
var parts:Array[Label]=[]
var amounts:Array[Label]=[]
var redo:Button
var keep:Button
var taps:Array[Button]=[]
var bar:Dictionary
var supply:Dictionary={}
var active:Dictionary
var recipe:Dictionary
var account:=""
var bar_skills:={}
var operation:=""
var pending:=""
var refill:Dictionary={}
var refill_cancel:Button
var refill_progress:ColorRect
var selection:=""
var order:Array=[]
var pours:Array=[]
var pressed:=-1
var started:=0
var blending:=false
var blended:=0
var garnish:=""
var finished:=false
var elapsed:=0
var rotor:=AudioStreamPlayer.new()
var failed_measure:=false
var _last_render:=[]
var _clear_after:=0
var _start_next:=false
var _cleanup:=""
var _clock:=0
var _measure:=0.
var _last_sample:=-16
var _goal:=0.
var _chosen:=-1
var _keyboard:Button
var _stamp:=0
var _old_process:=true
var training:=false
var assessment:Label
var leave:Button

func setup(host,id:String) -> void:
	game=host
	well_id=id
	account=str(game.bootstrap.character.id)
	bar_skills=BarTickets.skills(game.bootstrap.character)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not camera.begin(game.current_floor,well_id,Rect2(0,0,1600,900)):
		close()
		return
	game.current_floor.set_meta("overhead_grill",true)
	_old_process=game.current_floor.is_processing()
	game.send_movement(Vector2.ZERO)
	game.current_floor.set_process(false)
	game.realtime.command_acknowledged.connect(_ack)
	game.realtime.command_rejected.connect(_rejected)
	_setup_controls()
	refresh(game.latest_snapshot)

func setup_training(host,drink:Dictionary) -> void:
	game=host
	training=true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var studio:=preload("res://scripts/bar_training.gd").new()
	add_child(studio)
	studio.setup()
	camera.begin_training(studio)
	_setup_controls()
	left.hide()
	leave.text="All stations"
	assessment=UI.text(stage,Rect2(22,65,298,224),"Practice   ·   85 to pass\n\nLeft-drag a bottle. Pull forward to clear its neighbors. Hold right inside the rim to pour. Release right, then steady the bottle in its outline before releasing left. A hard impact breaks the bottle.",17,PAPER,730,MIDDLE)
	assessment.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	assessment.add_theme_stylebox_override("normal",UI.box(INK,SEA,16))
	active={"id":drink.id,"label":drink.label}
	recipe=drink
	_recipe()
	_fresh()

func drill_feedback(success:bool,message:String,recheck:bool=false) -> void:
	leave.disabled=false
	if recheck:
		# Keep this glass intact until the original score is recovered.
		pending="recheck"
		keep.text="Retry check"
		keep.disabled=false
		hint.text="Retry to recover your score"
		_message(message)
		return
	keep.text="Check mix"
	notice.hide()
	if not success:
		_rejected(pending,message)
		return
	pending="graded"
	assessment.text=message
	assessment.size.y=145.
	keep.hide()
	redo.hide()
	hint.text="Practice complete"
	UI.primary(_button(slip,Rect2(17,410,269,55),"Try again",retry_drill.emit))

func _setup_controls() -> void:
	add_child(stage)
	stage.size=Vector2(1600,900)
	resized.connect(_fit)
	_fit()
	add_child(rotor)
	_build()
	_fit_controls()
	gestures.setup(self)
	prep.setup(self)
	get_tree().call_group("rro_audio","play_effect","paper")

func _fit() -> void:
	var k:=minf(size.x/1600.,size.y/900.)
	stage.scale=Vector2.ONE*k
	stage.position=(size-stage.size*k)*.5

func _button(parent:Control,rect:Rect2,title:String,action:Callable) -> Button:
	var button:=UI.button(parent,rect,title,action,18)
	UI.skin(button,INK,Color("477783"),SEA,12)
	button.clip_text=true
	return button

func _build() -> void:
	UI.place(stage,left,Rect2(22,65,298,700))
	left.add_theme_stylebox_override("panel",UI.box(Color("0d2938f8"),Color("39616a"),18))
	for i in 3:
		var tab:=_button(left,Rect2(12+93*i,16,87,44),["Tickets","Stock","Mix"][i],_tab.bind(i))
		tab.add_theme_font_size_override("font_size",16)
		tabs.append(tab)
	idle=UI.text(left,Rect2(14,96,270,45),"No drinks due",18,MUTED,650,MIDDLE)
	for i in ROWS:
		var row:=_button(left,Rect2(12,74+i*91,274,83),"",_pick.bind(i))
		rows.append(row)
		row_labels.append(UI.text(row,Rect2(13,8,248,28),"",19,PAPER,810))
		row_details.append(UI.text(row,Rect2(13,39,180,29),"",16,MUTED,650))
		row_servers.append(UI.text(row,Rect2(13,56,184,23),"",14,MUTED,650))
		row_status.append(UI.text(row,Rect2(189,39,72,29),"",16,GOLD,780,END))
		stock_levels.append(UI.block(row,Rect2(13,70,246,3),MINT))
	prev=_button(left,Rect2(16,636,61,44),"‹",_turn.bind(-1))
	next=_button(left,Rect2(221,636,61,44),"›",_turn.bind(1))
	page_number=UI.text(left,Rect2(78,636,142,44),"",17,PAPER,750,MIDDLE)
	leave=_button(stage,Rect2(22,782,298,55),"Step away",close)
	UI.place(stage,slip,Rect2(1274,65,304,488))
	slip.add_theme_stylebox_override("panel",UI.box(PAPER,Color("e1c89f"),16))
	recipe_name=UI.text(slip,Rect2(19,12,266,46),"",24,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	recipe_name.mouse_filter=MOUSE_FILTER_PASS
	recipe_note=UI.text(slip,Rect2(19,55,266,27),"",16,SEA,770)
	UI.block(slip,Rect2(18,94,268,2),Color("dfd1b7"))
	for i in 5:
		parts.append(UI.text(slip,Rect2(19,107+i*47,184,40),"",18,INK,720))
		amounts.append(UI.text(slip,Rect2(203,107+i*47,82,40),"",16,INK,680,END))
	hint=UI.text(slip,Rect2(18,348,268,55),"",16,SEA,780,MIDDLE)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	redo=_button(slip,Rect2(17,410,103,55),"Redo",_redo)
	keep=_button(slip,Rect2(130,410,156,55),"Check mix",_keep)
	keep.visible=training
	if not training:redo.size.x=269
	UI.primary(keep)
	UI.place(stage,tools,Rect2(332,748,932,98))
	tools.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for i in 4:
		var b:=_button(tools,Rect2(),"",func():pass)
		b.button_down.connect(_down.bind(i))
		b.button_up.connect(func():
			if blending:_up(i))
		taps.append(b)
	notice=UI.text(stage,Rect2(462,73,676,46),"",18,PAPER,750,MIDDLE)
	notice.add_theme_stylebox_override("normal",UI.box(INK,SEA,20))
	notice.hide()
	refill_cancel=_button(stage,Rect2(554,126,492,58),"",_cancel_refill)
	refill_progress=UI.block(refill_cancel,Rect2(15,50,0,4),MINT)
	refill_cancel.hide()
	UI.place(stage,gauge,Rect2(0,0,108,166))
	gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	gauge.draw.connect(_draw_measure)
	gauge.hide()
	_tab(0)

func _tab(which:int) -> void:
	stock=which==1
	mixing=which==2
	page=0
	for i in tabs.size():
		if i==which:UI.skin(tabs[i],SEA,MINT,SEA,12)
		else:UI.skin(tabs[i],INK,Color("477783"),SEA,12)
	_list()

func _turn(change:int) -> void:
	page+=change
	_list()

func _shortage(drink:Dictionary) -> Dictionary:
	for part in drink.get("ingredients",[]):
		var item:Dictionary=supply.get(part.id,{})
		if item and item.available<part.ml:return item
	return {}

func _needs_ice(job:Dictionary) -> bool:
	var ice:Dictionary=bar.get("ice",{}).get(well_id,{})
	return ice.has("remaining") and int(job.get("iceUnits",0))>int(ice.remaining)

func _stock_hint(item:Dictionary) -> String:
	if item.reserve:return "Load "+item.label
	if item.get("incoming"):return item.label+" en route"
	return "Order "+item.label+" at office"

func _staged(ticket:Dictionary) -> Dictionary:
	if ticket.get("preparedId"):
		for drink in bar.get("ready",[]):
			if drink.get("openPour") and drink.id==ticket.preparedId:return drink
	return {}

func _list() -> void:
	var entries:Array=bar.get("inventory" if stock else "tickets",[]).duplicate()
	if mixing:
		entries=bar.get("ready",[]).filter(func(d):return d.get("openPour") and d.wellId==well_id)
		entries.append_array(bar.get("menu",[]))
		entries.append_array(bar.get("offMenu",[]))
	elif not stock:entries.sort_custom(func(a,b):return a.dueAt<b.dueAt)
	var pages:=maxi(1,ceili(float(entries.size())/ROWS))
	page=clampi(page,0,pages-1)
	var occupied_rows:=mini(ROWS,maxi(1,entries.size()))
	var y:=74.+occupied_rows*91.
	left.size.y=y+(64. if pages>1 else 10.)
	prev.visible=pages>1
	next.visible=pages>1
	page_number.visible=pages>1
	prev.position.y=y
	next.position.y=y
	page_number.position.y=y
	for tab in tabs:tab.disabled=not refill.is_empty()
	prev.disabled=page<=0 or not refill.is_empty()
	next.disabled=page>=pages-1 or not refill.is_empty()
	idle.visible=entries.is_empty()
	idle.text="No stock here" if stock else "No recipes" if mixing else "No drinks due · Try Mix"
	page_number.text="%d / %d"%[page+1,pages] if pages>1 else "%d %s"%[entries.size(),"bottles" if stock else "due"]
	rack.clear()
	var occupied:=false
	var full_rail:=_slots()<=0
	for job in bar.get("tickets",[])+bar.get("preparing",[]):
		if job.get("wellId")==well_id and job.get("claimedByCharacterId") and job.claimedByCharacterId!=account:occupied=true
	for i in ROWS:
		var index:=page*ROWS+i
		var row:=rows[i]
		row.visible=index<entries.size()
		if not row.visible:continue
		var item:Dictionary=entries[index]
		rack.append(item)
		row_labels[i].text=item.label
		stock_levels[i].visible=stock
		row_details[i].position.y=39 if stock else 32
		row_servers[i].visible=not stock
		row_servers[i].position.y=56
		var mine:=false
		if stock:
			var available:=int(item.available)
			var reserve:=int(item.reserve)
			var capacity:=maxi(1,int(item.capacity))
			row_details[i].text="%d / %d ml"%[available,capacity]
			var full:=available>=capacity
			var swap:=not full and available>0 and reserve>=int(item.unitMl)
			row_status[i].text="Full" if full else "Swap" if swap else "Load" if reserve>0 else "En route" if item.get("incoming") else "Office"
			row_status[i].add_theme_color_override("font_color",MINT if reserve>0 else GOLD)
			row.disabled=pending!="" or not refill.is_empty() or reserve<int(item.unitMl) or full or occupied
			stock_levels[i].size.x=248.*clampf(float(available)/capacity,0.,1.)
			stock_levels[i].color=MINT if available>capacity*.25 else GOLD
			row.tooltip_text="%d ml in reserve   ·   %d ml per pack   ·   20 seconds to replace"%[reserve,int(item.unitMl)]
			if swap:
				row_details[i].position.y=29
				row_servers[i].visible=true
				row_servers[i].position.y=49
				row_servers[i].text="Discards %d ml"%available
				row_servers[i].add_theme_color_override("font_color",GOLD)
				row.tooltip_text+="\nReplacing now discards the remaining %d ml."%available
			if full:row.tooltip_text="This pack is full."
			elif reserve<int(item.unitMl):
				row.tooltip_text="On the way" if item.get("incoming") else "Reserve empty. Order from the office."
			if occupied:row.tooltip_text="Another employee is working here."
		elif mixing:
			var staged:bool=item.get("openPour",false)
			var assigned:bool=staged and bar.tickets.any(func(job):return job.get("preparedId")==item.id)
			mine=active.get("openPour",false) and active.recipe.id==item.id
			row.disabled=pending!="" or selection!="" or not active.is_empty() or occupied or _start_next or not refill.is_empty() or assigned
			row_details[i].text="Pad %d"%int(item.slot) if staged else "Alcohol" if item.alcoholic else "Zero proof"
			row_servers[i].text="Pair under Tickets" if assigned else "Drag pad glass to sink to empty" if staged else "Hand carry only" if full_rail else "Blend over ice" if item.frozen else "Pour without a ticket"
			row_servers[i].add_theme_color_override("font_color",GOLD if staged else MUTED)
			row_status[i].text="Held" if assigned else "Carry" if staged else "Mix"
			row_status[i].add_theme_color_override("font_color",GOLD if staged else MINT)
			row.tooltip_text="Another employee is working here." if occupied else row_servers[i].text
		else:
			mine=active.get("id")==item.id
			var claimed:bool=item.get("claimedByCharacterId")!=null and item.get("claimedByCharacterId")!=""
			var blocked:=full_rail and not at_counter(item)
			var staged:=_staged(item)
			var elsewhere:bool=not staged.is_empty() and staged.wellId!=well_id
			var low_ice:=staged.is_empty() and _needs_ice(item)
			row.disabled=pending!="" or not refill.is_empty() or selection!="" or not active.is_empty() or occupied or claimed or _start_next or low_ice or elsewhere
			row_details[i].text="%s   ·   Seat %d"%[item.tableLabel,int(item.seat)]
			var missing:=_shortage(item.recipe)
			var reason:="Refill ice at kitchen" if low_ice else _stock_hint(missing) if missing and not claimed else "Hand carry only" if blocked else ""
			if staged:reason="At another well" if elsewhere else "Pair with pad %d"%int(staged.slot)
			row_servers[i].text=reason if reason else str(item.get("server",""))
			row_servers[i].add_theme_color_override("font_color",GOLD if reason else MUTED)
			row.tooltip_text="Another employee is working here." if occupied else reason
		UI.skin(row,Color("12505b") if mine else Color("1d4050"),MINT if mine else Color("285260"),SEA,10)
	_update_time()

func _update_time() -> void:
	if stock or mixing:return
	var now:=_clock+Time.get_ticks_msec()-_stamp
	for i in rack.size():
		var status:=BarTickets.timing(bar_skills,rack[i],now)
		row_status[i].text=status[0]
		row_status[i].add_theme_color_override("font_color",status[1])

func _pick(i:int) -> void:
	if i>=rack.size() or rows[i].disabled or not _available():return
	if stock:
		refill={"item":rack[i].id,"label":rack[i].label,"discardMl":int(rack[i].available)}
		_send("restock",{"item":rack[i].id})
	elif mixing:
		var item:Dictionary=rack[i]
		if item.get("openPour"):
			_send("claim",{"preparedId":item.id,"slot":item.slot,"destination":"carry"})
		else:
			requested_recipe=item.id
			selection=item.id
			_send("claim",{"recipeId":item.id})
	else:
		var staged:=_staged(rack[i])
		if staged:
			_send("claim",{"ticketId":rack[i].id,"preparedId":staged.id,"slot":staged.slot})
			return
		var missing:=_shortage(rack[i].recipe)
		if missing:
			var index:int=bar.inventory.find(missing)
			_tab(1)
			_turn(floori(index/float(ROWS)))
			if not rows[index%ROWS].disabled:rows[index%ROWS].grab_focus()
			_message(_stock_hint(missing))
			return
		_claim(rack[i].id)

func _available() -> bool:
	return not finished and not _cleanup and pending.is_empty() and refill.is_empty() and not is_instance_valid(game.get("notebook"))

func _cancel_refill() -> void:
	if refill.has("loadId") and pending.is_empty() and is_instance_valid(game.realtime) and game.current_shift_id:
		game.realtime.send_command("bar.restock",game.current_shift_id,{"item":refill.item,"wellId":well_id,"loadId":refill.loadId,"cancel":true})
	refill.clear()
	refill_cancel.hide()
	if not finished and is_inside_tree():
		_message("Restock canceled")
		_list()
		_controls()

func _update_refill() -> void:
	if not refill.has("deadline") or pending:return
	var remaining:=maxi(0,int(refill.deadline)-Time.get_ticks_msec())
	if remaining==0:
		refill_cancel.hide()
		_send("restock",{"item":refill.item,"loadId":refill.loadId})
		return
	refill_progress.size.x=462.*(1.-float(remaining)/refill.duration)
	var waste:="   ·   Discard %d ml"%refill.discardMl if refill.discardMl else ""
	refill_cancel.text="%s%s   ·   %ds   ·   Cancel"%[refill.label,waste,ceili(remaining*.001)]
	refill_cancel.show()

func _claim(id:String) -> void:
	if not _available():return
	selection=id
	_send("claim",{"ticketId":id})

func bottle_broken(index:int,other:int) -> void:
	_stop()
	_start_next=false
	_message("Bottle broken · Glass in the ice" if not training else "Bottle broken · Pull forward first to clear the rack.")
	if training:
		operation="break"
		pending="practice"
		_controls()
		return
	_send("break",{"ticketId":active.id,"item":order[index].id,"index":index,"other":other})

func _glass_in_ice(hot:bool) -> void:
	_cleanup="Glass in Ice · "+("Use the hot tap on the ice machine" if hot else "Bring ice from the kitchen machine")
	_start_next=false
	# The authority has already released the claim. A broadcast can
	# arrive before our command reply, including during the burst.
	active={}
	selection=""
	if not gestures.breaking(0.):_leave_spill()

func _leave_spill() -> void:
	if game.has_method("show_status"):game.show_status(_cleanup)
	close()

func _send(action:String,payload:Dictionary) -> void:
	payload.wellId=well_id
	operation=action
	pending=game.realtime.send_command("bar."+action,game.current_shift_id,payload)
	_list()
	_controls()

func _ack(id:String,result:Dictionary) -> void:
	if finished or _cleanup or id!=pending:return
	if operation=="break":
		_glass_in_ice(true)
		return
	pending=""
	if result.get("discarded"):
		if lifted:
			camera.drain_glass()
			lifted={}
		get_tree().call_group("rro_audio","play_effect","splash")
		_message("Cleared pad %d"%int(result.slot))
	elif result.get("paired"):
		_message("Ticket paired with pad %d"%int(result.slot))
		get_tree().call_group("rro_audio","play_effect","paper")
	elif operation=="keep" or result.get("carrying"):
		get_tree().call_group("rro_audio","play_effect","glass_load")
		if result.get("carrying"):
			operation=""
			_reset()
			close()
			return
		_message("Open pour on pad %d"%int(result.slot) if result.get("openPour") else "Served at the bar" if result.get("handoff") else "Drink and ticket on pad %d"%gestures.slot)
		_start_next=not result.get("openPour",false)
		_reset()
	elif operation=="claim" and result.get("openPour") and not active:
		selection=result.ticketId
	elif operation=="restock":
		if result.has("loadId"):
			refill.loadId=result.loadId
			refill.discardMl=int(result.get("discardMl",refill.discardMl))
			refill.duration=int(result.durationMs)
			refill.deadline=Time.get_ticks_msec()+refill.duration
			_update_refill()
		else:
			var waste:=int(result.get("discardedMl",0))
			_message("%s restocked"%refill.label+("   ·   %d ml discarded"%waste if waste else ""))
			refill.clear()
			get_tree().call_group("rro_audio","play_effect","rack_slide")
	operation=""
	_list()
	_controls()

func _rejected(id:String,message:String) -> void:
	if finished or _cleanup or id!=pending:return
	_lower_pad_glass()
	if operation=="break":
		gestures.breaking(gestures.BREAK_TIME)
		camera.replace_bottle()
		if active:_fresh()
	if operation=="restock":
		refill.clear()
		refill_cancel.hide()
	if operation=="keep":gestures.reset()
	if operation=="keep" and message in ["Measure again before serving.","Follow the recipe in order."]:
		failed_measure=true
		# Leave the ordered ingredients in place and annotate a rejected mix.
		for i in pours.size():
			for part in recipe.ingredients:
				if part.id!=pours[i].id:continue
				var amount:=maxi(1,roundi(_volume(part,pours[i].ms)))
				var expected:Dictionary=recipe.ingredients[i]
				if part.id!=expected.id:
					amounts[i].text=str(part.label)
				else:
					amounts[i].text="%d / %d"%[amount,int(part.ml)]
				amounts[i].add_theme_font_size_override("font_size",13)
				break
	pending=""
	operation=""
	selection=""
	requested_recipe=""
	_message(message)
	_list()
	_controls()

func _message(message:String) -> void:
	notice.text=message
	notice.show()
	_clear_after=Time.get_ticks_msec()+4500

func refresh(data:Dictionary) -> void:
	if finished:return
	if not data.get("bar") or data.get("shift",{}).get("state","open")!="open":
		close()
		return
	bar=data.bar
	var ice:Dictionary=bar.get("ice",{}).get(well_id,{})
	if int(ice.get("crackedAt",0))>0:
		_glass_in_ice(int(ice.get("hotLeft",3))>0)
		return
	if _cleanup:return
	supply.clear()
	for item in bar.get("inventory",[]):supply[item.id]=item
	_clock=int(data.serverTime)
	_stamp=Time.get_ticks_msec()
	var mine:Dictionary={}
	var jobs:Array=bar.tickets+bar.get("preparing",[])
	for job in jobs:
		if job.get("claimedByCharacterId")==account and job.get("wellId")==well_id:
			mine=job
			break
	if active and active.id!=mine.get("id") and operation!="keep":_reset()
	if selection and not mine and operation!="claim" and not jobs.any(func(job):return job.id==selection):
		selection=""
		requested_recipe=""
	if mine and not active and not _start_next:
		active=mine
		recipe=mine.recipe
		selection=""
		requested_recipe=""
		_recipe()
		_fresh()
	elif mine and active:active=mine
	if _start_next and not mine and _available():
		_start_next=false
		var first:Dictionary={}
		for job in bar.tickets:
			if job.get("claimedByCharacterId") or job.get("preparedId") or _needs_ice(job) or _shortage(job.recipe) or (_slots()<=0 and not at_counter(job)):continue
			if not first or job.dueAt<first.dueAt:first=job
		if first:_claim(first.id)
	_list()
	_controls()

func at_counter(job:Dictionary) -> bool:
	return job.get("counterWells")!=null and well_id in job.counterWells

func _slots() -> int:
	var n:=8
	for glass in bar.get("ready",[]):
		if glass.wellId==well_id:n-=1
	return n

func _recipe() -> void:
	camera.prepare(recipe)
	recipe_name.text=active.label
	recipe_name.tooltip_text=active.label
	var notes:=BarTickets.note(recipe,false)
	recipe_note.text="%s   ·   %s"%[str(recipe.glass).capitalize(),"Alcohol" if recipe.alcoholic else "Zero proof"]
	if notes:recipe_note.text+="\n"+notes
	recipe_note.position.y=47 if notes else 55
	recipe_note.size.y=43 if notes else 27
	for i in 5:
		parts[i].text=""
		amounts[i].text=""
		amounts[i].add_theme_font_size_override("font_size",16)
	var k:=0
	for part in recipe.ingredients:
		parts[k].text=part.label
		amounts[k].text="%d ml"%int(part.ml)
		k+=1
	if recipe.blendMs:
		parts[k].text="Blend"
		amounts[k].text="%.1f s"%(recipe.blendMs*.001)
		k+=1
	if recipe.garnish:
		parts[k].text="Garnish"
		amounts[k].text=recipe.garnish

func _reset() -> void:
	_stop()
	prep.clear()
	active={}
	recipe={}
	selection=""
	pours.clear()
	camera.clear()

func _redo() -> void:
	if not _available() or not active or gestures.held>=0:return
	_fresh()
	get_tree().call_group("rro_audio","play_effect","splash")

func _drain() -> void:
	if not _available() or not active:return
	camera.drain_glass()
	_redo()
	_message("Glass emptied. Start the same recipe again.")

func _fresh() -> void:
	_stop()
	prep.clear()
	if failed_measure:_recipe()
	failed_measure=false
	notice.hide()
	pours.clear()
	order=recipe.ingredients.duplicate()
	order.sort_custom(func(a,b):return a.label.naturalnocasecmp_to(b.label)<0)
	for i in recipe.ingredients.size():
		var part:Dictionary=recipe.ingredients[i]
		parts[i].text="%d   %s"%[order.find(part)+1,part.label]
	blended=0
	garnish=""
	_controls()
	_paint()

func _phase() -> String:
	if not active:return ""
	if gestures.held>=0 or pours.size()<recipe.ingredients.size():return "pour"
	if prep.scoops<prep.ice():return "ice"
	if prep.strokes<prep.shakes() or prep.held=="shaker":return "shake"
	if recipe.blendMs and not blended:return "blend"
	if recipe.garnish and garnish.is_empty():return "garnish"
	return "done"

func _controls() -> void:
	if training and pending in ["graded","recheck"]:return
	var phase:=_phase()
	slip.visible=not phase.is_empty()
	var pouring:=phase=="pour"
	var enabled:=pending.is_empty() and refill.is_empty()
	var missing:=_shortage(recipe)
	var reserved:=""
	if not training and phase=="done":
		for i in pours.size():
			var part:Dictionary=recipe.ingredients[i]
			if part.id!=pours[i].id:continue
			var ml:=roundi(_volume(part,pours[i].ms))
			if ml>part.ml+bar.get("spare",{}).get(part.id,ml):
				reserved="Redo   ·   "+part.label+" reserved"
				break
			if supply.has(part.id) and supply[part.id].available<ml:missing=supply[part.id]
	# Only blending and garnish use the lower controls. Ingredients are
	# selected by dragging the physical bottle, including in practice.
	var n:int=1 if phase=="blend" else 4 if phase=="garnish" else 0
	tools.visible=n>0
	for i in 4:
		taps[i].visible=i<n
		if i>=n:continue
		taps[i].size=Vector2(204,61)
		taps[i].position=Vector2((932.-n*216.)*.5+216*i,12)
		taps[i].text="Hold to blend" if phase=="blend" else GARNISH[i]
		taps[i].disabled=not enabled or not missing.is_empty()
		var tint:=MINT if phase=="blend" else _garnish_ink(GARNISH[i])
		UI.skin(taps[i],INK,tint,SEA,14)
	if not active:return
	var taken:int=pours.size()+int(blended>0)+int(not garnish.is_empty())
	for i in parts.size():
		parts[i].add_theme_color_override("font_color",SEA if i<taken else INK)
		amounts[i].add_theme_color_override("font_color",SEA if i<taken else INK)
	hint.text="Poured / target (ml)" if failed_measure else "Left-drag a bottle to the rim" if pouring else "Blend over ice" if phase=="blend" else "Add garnish" if phase=="garnish" else "Check your mix" if training else "Guest, pad or screen edge" if at_counter(active) else "Drag glass to screen edge" if _slots()<=0 else "Glass + ticket on one pad"
	if active.get("openPour") and phase=="done" and not failed_measure:hint.text="Drag glass to hand or pad" if _slots()>0 else "Drag glass to hand"
	if prep.instruction():hint.text=prep.instruction()
	if gestures.held>=0:hint.text=gestures.bottle_hint()
	if failed_measure:
		for i in pours.size():
			if pours[i].id!=recipe.ingredients[i].id:hint.text="Recipe / actual pour order"
	elif reserved:hint.text=reserved
	elif missing:hint.text="Stock   ·   "+_stock_hint(missing)
	keep.disabled=not enabled or phase!="done" or failed_measure or not missing.is_empty() or not reserved.is_empty()
	if keep.disabled and gestures.dragging:gestures.reset()
	gestures.layout()
	redo.disabled=not enabled or gestures.held>=0 or prep.held!="" or (pours.is_empty() and prep.scoops==0 and pressed<0)
	if _keyboard and not _keyboard.is_visible_in_tree():_keyboard=null

func _garnish_ink(name_in:String) -> Color:
	return {"Cherry":Color("ee6e76"),"Lime":Color("b5db72"),"Orange":Color("ffb754"),"Mint":MINT}.get(name_in,PAPER)

func _ink(part:Dictionary) -> Color:
	if part.has("color"):return Color(str(part.color))
	var label:=str(part.label).to_lower()
	if "cola" in label:return Color("915339")
	if "lime" in label:return Color("b1d662")
	if "rum" in label or "beer" in label:return Color("e5a249")
	if "ice" in label or "vodka" in label or "water" in label:return Color("c4f4ff")
	return Color(str(recipe.color)).lightened(.17)

func can_pick(i:int) -> bool:
	if prep.held:return false
	if not _available() or not camera.settled or camera.framing() or pressed>=0:return false
	if _phase()!="pour" or i<0 or i>=order.size() or _shortage(recipe):return false
	return not pours.any(func(p):return p.id==order[i].id)

func _down(i:int) -> void:
	if not _available() or pressed>=0 or not camera.settled:return
	if _phase()!="pour" and (not taps[i].visible or taps[i].disabled):return
	match _phase():
		"garnish":
			garnish=GARNISH[i]
			get_tree().call_group("rro_audio","play_effect","chop")
			_controls()
			_paint()
			return
		"blend":
			blending=true
			_goal=float(recipe.blendMs)*.001
			_motor()
		"pour":
			if not can_pick(i) or gestures.held!=i or not gestures.aimed:return
			_goal=float(recipe.ingredients[pours.size()].ml)
			get_tree().call_group("rro_audio","play_effect","bottle_pour")
		_:return
	pressed=i
	started=Time.get_ticks_msec()
	_last_sample=0
	gauge.show()
	_paint()

func _up(i:int) -> void:
	if pressed<0 or i!=pressed:return
	var ms:=clampi(Time.get_ticks_msec()-started,1,LIMIT)
	if not blending:
		pours.append({"id":order[i].id,"ms":ms})
		_end_measure()
		gestures.start_return()
		_controls()
		_paint()
		return
	blended=ms
	finish_step()

func finish_step() -> void:
	_stop()
	_controls()
	_paint()
	if _phase()=="done":get_tree().call_group("rro_audio","play_effect","glass")

func _stop() -> void:
	prep.cancel()
	gestures.reset()
	_end_measure()

func _end_measure() -> void:
	if pressed>=0:get_tree().call_group("rro_audio","end_pour")
	if rotor.playing:rotor.stop()
	pressed=-1
	blending=false
	elapsed=0
	gauge.hide()

func _interrupt() -> void:
	if not pending:_lower_pad_glass()
	if gestures.held>=0:
		_end_measure()
		gestures.start_return(true)
	else:_stop()
	_controls()
	_paint()

func _keep() -> void:
	if training and pending=="recheck":
		pending="practice"
		leave.disabled=true
		keep.disabled=true
		retry_drill.emit()
		return
	if keep.disabled or failed_measure or not _available() or _phase()!="done" or _shortage(recipe):return
	var mix:={"pours":pours.duplicate(true),"blendMs":blended,"garnish":garnish,"iceScoops":prep.scoops,"shakeStrokes":prep.strokes}
	if training:
		operation="keep"
		pending="practice"
		leave.disabled=true
		_controls()
		drill_ready.emit(mix)
		return
	if active.get("openPour") and gestures.destination not in ["pass","carry"]:return
	if gestures.destination=="guest":
		if not at_counter(active):return
		mix.seat=int(active.seat)
	elif gestures.destination=="pass":
		var required:int=gestures.CUP if active.get("openPour") else (gestures.CUP|gestures.TICKET)
		if not gestures.slot or gestures.blocked.has(gestures.slot) or gestures.staged!=required:return
		mix.slot=gestures.slot
		if not active.get("openPour"):mix.ticketSlot=gestures.slot
	elif gestures.destination!="carry":return
	mix.destination=gestures.destination
	mix.ticketId=active.id
	_send("keep",mix)

func _volume(item:Dictionary,ms:int) -> float:
	return float(item.get("mlPerSec",45))*ms*.001

func _paint() -> void:
	if not active or not camera.active:return
	var target:=0.
	var sum:=0.
	for part in recipe.ingredients:
		target+=float(part.ml)
		for pour in pours:
			if part.id==pour.id:sum+=_volume(part,pour.ms)
	var source:=-1
	var tint:=Color(str(recipe.color))
	if pressed>=0:
		if blending:
			_measure=elapsed*.001
		else:
			source=pressed
			tint=_ink(order[source])
			_measure=_volume(order[source],elapsed)
			sum+=_measure
		var spot:=camera.anchor(Camera.JAR if recipe.blendMs else Camera.MAT)
		gauge.position=stage.get_global_transform_with_canvas().affine_inverse()*spot+Vector2(-212 if recipe.blendMs else 60,-110)
		gauge.queue_redraw()
	var drink:Dictionary={"drinkId":recipe.get("id",active.get("drinkId",active.id)),"color":recipe.color,"glass":recipe.glass,"garnish":garnish,"blendMs":recipe.blendMs}
	var mixed:=clampf(float(elapsed if blending else blended)/maxf(1.,recipe.blendMs),0.,1.)
	camera.paint(drink,sum/maxf(1.,target),source,tint,mixed,blending,blended>0)

func _draw_measure() -> void:
	# The measuring line gives a quantity, never a verdict or an error band.
	var fill:=minf(1.,_measure/maxf(.001,_goal)*.8)
	gauge.draw_style_box(UI.box(Color("0c2f40f0"),Color("548188"),10),Rect2(0,0,102,166))
	gauge.draw_rect(Rect2(14,16,13,135),Color("365367"))
	gauge.draw_rect(Rect2(14,151.-fill*135.,13,fill*135.),MINT)
	for n in 10:
		var y:=151.-n*13.5
		gauge.draw_line(Vector2(27,y),Vector2(32 if n%2 else 38,y),MUTED)
	var font:=recipe_note.get_theme_font("font")
	var target:="%.1fs"%_goal if blending else "%dml"%roundi(_goal)
	var value:="%.1fs"%_measure if blending else "%dml"%roundi(_measure)
	gauge.draw_line(Vector2(10,43),Vector2(42,43),GOLD,3.)
	gauge.draw_string(font,Vector2(42,49),target,MIDDLE,56,14,GOLD)
	gauge.draw_string(font,Vector2(32,133),value,MIDDLE,69,17,PAPER)

func _motor() -> void:
	# A short phase-continuous motor loop with crushed ice noise. It follows
	# the same mute, ducking and effects controls as the other stations.
	if not rotor.stream:
		var sample:=AudioStreamWAV.new()
		var bytes:=PackedByteArray()
		var rng:=RandomNumberGenerator.new()
		rng.seed=181
		bytes.resize(24000)
		for i in 12000:
			var theta:=TAU*i/12000.
			var blade:=theta*117.+.36*sin(theta*4.)
			var rumble:=sin(blade)+.44*sin(blade*2.)+.23*sin(blade*6.)
			var crunch:=rng.randf_range(-1.,1.)*(.65+.25*sin(theta*34.))
			bytes.encode_s16(i*2,roundi(5800.*(rumble+crunch)))
		sample.format=AudioStreamWAV.FORMAT_16_BITS
		sample.mix_rate=12000
		sample.data=bytes
		sample.loop_mode=AudioStreamWAV.LOOP_FORWARD
		sample.loop_end=12000
		rotor.stream=sample
	rotor.volume_db=-80.
	rotor.play()

func _fit_controls() -> void:
	# Leave projected bottle, mat and glass positions in camera space.
	var limits:=Clearance.band(stage,game)
	Clearance.fit(left,limits,65.,772.)
	Clearance.fit(leave,limits,65.,772.,717.)
	Clearance.fit(assessment,limits,65.)
	Clearance.fit(slip,limits,65.)
	Clearance.fit(notice,limits,73.,111.)
	Clearance.fit(refill_cancel,limits,73.,111.,53.)
	Clearance.fit(tools,limits,748.)

func _process(delta:float) -> void:
	if finished:return
	if is_instance_valid(leave):_fit_controls()
	if operation=="break":
		if gestures.breaking(delta):return
		if _cleanup:
			_leave_spill()
			return
		if training:
			pending=""
			operation=""
			camera.replace_bottle()
			_fresh()
			_message("Try again · Move slowly near other bottles.")
		return
	var moving:=camera.framing()
	camera.update(delta)
	if moving and camera.active:
		gestures.rack.clear()
		gestures.layout()
	if not camera.active:
		close()
		return
	if refill:_update_refill()
	if notice.visible and Time.get_ticks_msec()>=_clear_after:notice.hide()
	if bar_skills and _stamp>0 and floori(Time.get_ticks_msec()*.001)!=_chosen:
		_chosen=floori(Time.get_ticks_msec()*.001)
		_update_time()
	if not active or not camera.settled:return
	var signature:=[camera._rig.get_instance_id(),size]
	if signature!=_last_render:
		if _last_render and (gestures.carrying or gestures.dragging or prep.held):_interrupt()
		_last_render=signature
		gestures.rack.clear()
		_controls()
		_paint()
	if not _available() and (pressed>=0 or gestures.carrying or gestures.dragging or prep.held):
		_interrupt()
		return
	if gestures.carrying:gestures.lower()
	if pressed<0:return
	elapsed=clampi(Time.get_ticks_msec()-started,0,LIMIT)
	if blending:
		var mixer=get_tree().get_first_node_in_group("rro_audio")
		rotor.volume_db=mixer.level("effects",.62*mixer.duck) if mixer else -35.
		rotor.pitch_scale=.58+.44*smoothstep(0.,210.,elapsed)+.066*sin(elapsed*.008)
	# The release time remains exact. Only rebuilding the liquid and gauge
	# is rate-limited, independently of pointer movement and frame rate.
	if elapsed>=LIMIT:_up(pressed)
	elif elapsed-_last_sample>=16:
		_last_sample=elapsed
		_paint()

func _lower_pad_glass() -> void:
	if not lifted:return
	lifted={}
	camera.carry_glass(Vector2.INF)

func _pad_glass(event:InputEvent) -> bool:
	if training or active or selection or not camera.settled or not event is InputEventMouse:return false
	if not lifted:
		if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return false
		var nearest:=46.
		for cup in bar.get("ready",[]):
			if not cup.get("openPour") or cup.wellId!=well_id or bar.tickets.any(func(t):return t.get("preparedId")==cup.id):continue
			var anchor:Vector3=camera._view.bar_art._slot(int(cup.slot)-1)
			var distance:float=gestures._local(camera.anchor(anchor+Vector3.UP*.066)).distance_to(gestures._local(event.position))
			if distance<nearest:
				lifted=cup
				nearest=distance
		if not lifted:return false
		_message("Drag to the sink to discard. Stock won't be refunded.")
	camera.carry_glass(event.position,int(lifted.slot))
	if event is InputEventMouseButton and not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if camera.on_tool("sink",event.position):
			_send("keep",{"preparedId":lifted.id,"slot":lifted.slot,"destination":"discard"})
		else:
			_lower_pad_glass()
			notice.hide()
	return true

func _input(event:InputEvent) -> void:
	if finished or not is_visible_in_tree() or not _available():return
	if _pad_glass(event) or prep.handle(event) or gestures.handle(event):get_viewport().set_input_as_handled()

func _unhandled_key_input(event:InputEvent) -> void:
	if not event is InputEventKey or event.echo or not _available():return
	if Bindings.code(event)!=KEY_E:return
	if gestures.held>=0:return
	if event.pressed:
		_keyboard=get_viewport().gui_get_focus_owner() as Button
		if not _keyboard or not is_ancestor_of(_keyboard) or not _keyboard.visible or _keyboard.disabled:
			_keyboard=null
			var candidates:Array=rows if not active else [keep] if _phase()=="done" else taps
			for btn in candidates:
				if btn.is_visible_in_tree() and not btn.disabled:
					_keyboard=btn
					break
		if not _keyboard:return
		_keyboard.grab_focus()
		if _keyboard in taps:_down(taps.find(_keyboard))
		else:_keyboard.pressed.emit()
	elif blending:_up(pressed)
	get_viewport().set_input_as_handled()

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT] and (pressed>=0 or gestures.carrying or gestures.dragging or prep.held or lifted):
		_interrupt()

func close() -> void:
	if finished:return
	finished=true
	var id:String=active.get("id",selection)
	if not training and id and is_instance_valid(game.realtime) and game.current_shift_id:
		var release:={"ticketId":id,"wellId":well_id}
		if requested_recipe:release.recipeId=requested_recipe
		game.realtime.send_command("bar.release",game.current_shift_id,release)
	_restore()
	hide()
	queue_free()

func _restore() -> void:
	if refill:
		finished=true
		_cancel_refill()
	_stop()
	camera.finish()
	if training:return
	if is_instance_valid(game) and is_instance_valid(game.current_floor) and game.current_floor.has_meta("overhead_grill"):
		game.current_floor.remove_meta("overhead_grill")
		game.current_floor.set_process(_old_process)

func _exit_tree() -> void:
	if not finished:_restore()
