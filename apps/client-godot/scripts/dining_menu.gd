extends "res://scripts/dining_catalog.gd"
## One paper menu throughout the visit. Only the server advances service.
var game
var pending:=""
var party_id:=""
var side:Dictionary={}
var temp:=""
var extras:Array=[]
var sides:Array=[]
var fingerprint:=0
var warning:=""
var can_finish:=false
var submit:Button
var deadline:=0
var sent_default:=false
var accepted_revision:=-1
var printed_revision:=-1
var raise_in:=-1.
var time_hint:Label
var dressing_list:=""

func setup(host) -> void:
	game=host
	name="DiningMenu"
	venue=game.latest_snapshot.restaurant.name
	mount_book(game.current_floor)
	refresh()

func _can_order(course:String) -> bool:
	if not available or pending or not visit.get("takingOrder",false):return false
	if visit.has("seat"):return visit.stage==course or (course=="drink" and visit.stage=="refill")
	return visit.stage==course or (course=="drink" and visit.stage in ["starter","main","refill","dessert","check"])

func _title(course:String) -> String:
	return "Refills" if course=="drink" and visit.stage!="drink" else TITLES[course]

func _process(delta:float) -> void:
	super._process(delta)
	if not available or pending:return
	if raise_in>=0.:
		raise_in-=delta
		if raise_in<0.:raised=true
	if not deadline or not is_instance_valid(time_hint):return
	var remaining:=deadline-Time.get_ticks_msec()
	var text:="Automatic order in %ds"%maxi(0,ceili(remaining*.001)) if remaining<=15000 else ""
	if time_hint.text!=text:
		time_hint.text=text
		time_hint.visible=not text.is_empty()
		if is_instance_valid(tab) and text:tab.text=text+Bindings.hint("    [M]")
		reprint()
	# Allow for the input batch and network latency. Without a usable
	# selection the restaurant picks from the available menu at the deadline.
	if remaining<=1500 and not sent_default and chosen and _can_order(chosen.course):
		sent_default=true
		if _total()<=visit.balance and chosen.id not in visit.soldOut:_order()

func toggle_book() -> void:
	if not available:return
	raise_in=-1.
	super.toggle_book()
	if raised and visit.stage in ["check","eating"] and page!="bill":_open("bill")

func _turn(section:String,index:int) -> void:
	dressing_list=""
	warning=""
	super._turn(section,index)

func _can_pick(item:Dictionary) -> bool:
	return item.id not in visit.soldOut and _can_order(item.course)

func _pick(item:Dictionary) -> void:
	if not _can_pick(item):return
	page=item.course
	dressing_list=""
	chosen=item
	side=_find(item.defaultSide)
	temp=item.defaultTemperature
	extras=[]
	sides=[]
	warning=""
	_draw_page()

func _pick_side(item:Dictionary) -> void:
	dressing_list=""
	side=item
	sides=[]
	_draw_page(true)

func _total() -> int:
	var cents:=int(chosen.priceCents)
	for key in extras:cents+=_portion_cost(chosen,key)
	for key in sides:cents+=_portion_cost(side,key)
	return cents

func _base(item:Dictionary,key:String) -> String:
	return item.get("modifierBases",{}).get(key,key)

func _slot(item:Dictionary,selection:Array,base:String) -> int:
	for i in selection.size():
		if _base(item,selection[i])==base:return i
	return -1

func _toggle(item:Dictionary,selection:Array,base:String) -> void:
	var i:=_slot(item,selection,base)
	if i>=0:selection.remove_at(i)
	elif item.maxModifiers==1:selection.assign([base])
	elif selection.size()<item.maxModifiers:selection.append(base)
	_draw_page(true)

func _portion(selection:Array,index:int,key:String) -> void:
	# A default ingredient is already on the plate. Returning to its
	# standard portion frees that modifier slot again.
	if not key:
		if index>=0:selection.remove_at(index)
	elif index>=0:selection[index]=key
	else:selection.append(key)
	_draw_page(true)

func _portions(item:Dictionary,selection:Array,base:String,prefix:String) -> void:
	var included:=base=="sliced-tomato"
	var i:=_slot(item,selection,base)
	var selected: String=selection[i] if i>=0 else ""
	var row:=_row(paper,4)
	var title:=_text(row,"Tomato" if included else item.modifierLabels[base],15,GREEN,HORIZONTAL_ALIGNMENT_LEFT,760)
	title.custom_minimum_size.x=64
	var options:=["","no-tomato"] if included else [base]
	options.append_array(["extra-"+base,"side-"+base])
	for key in options:
		if key and key not in item.modifiers:continue
		var caption: String="Regular"
		match item.get("modifierPortions",{}).get(key):
			"none":caption="None"
			"extra":caption="Extra"
			"side":caption="On the side"
		var cost:=_portion_cost(item,key)
		if cost and (included or key.begins_with("extra-")):caption+=" "+_price(cost)
		var b:=_button(row,caption,_portion.bind(selection,i,key),key==selected,14)
		b.name=prefix+("normal-"+base if not key or key==base else key)
		b.custom_minimum_size.y=34
		b.disabled=i<0 and key!="" and selection.size()>=item.maxModifiers
		if key:b.tooltip_text=item.modifierLabels[key]+"   ·   "+_price(cost)

func _show_dressings(id:String) -> void:
	dressing_list="" if dressing_list==id else id
	_draw_page(true)

func _pick_dressing(selection:Array,index:int,id:String) -> void:
	dressing_list=""
	_portion(selection,index,id)

func _dressings(item:Dictionary,selection:Array,prefix:String) -> void:
	var index:=-1
	for i in selection.size():
		if _base(item,selection[i]) in item.dressings:index=i
	var active:=index>=0
	var current:=_base(item,selection[index]) if active else ""
	var label: String=item.modifierLabels[current] if active else "None"
	var opened: bool=dressing_list==item.id
	var row:=_row(paper)
	var button:=_button(row,"Dressing   ·   "+label+("   −" if opened else "   +"),_show_dressings.bind(item.id),active,15)
	button.name=prefix+"Dressings"
	button.disabled=not active and selection.size()>=item.maxModifiers
	if active:_button(row,"Remove",_pick_dressing.bind(selection,index,""),false,14).size_flags_horizontal=Control.SIZE_SHRINK_END
	if opened and not button.disabled:
		var grid:=GridContainer.new()
		grid.columns=2
		paper.add_child(grid)
		for id in item.dressings:
			var caption: String=item.modifierLabels[id]
			var cents:=_portion_cost(item,id)
			if cents:caption+="  +"+_price(cents)
			var key: String=selection[index] if current==id else id
			var b:=_button(grid,caption,_pick_dressing.bind(selection,index,key),current==id,14)
			b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			b.name=prefix+id

func _mods(item:Dictionary,selection:Array) -> void:
	if not item or not item.modifiers or not item.maxModifiers:return
	var what: String="Side toppings" if item.course=="side" else "Customize" if "no-tomato" in item.modifiers else "Toppings"
	var prefix: String="SideExtra_" if item.course=="side" else "Extra_"
	_text(paper,what+"   ·   Choose up to %d"%item.maxModifiers,16,MID)
	var included: bool="no-tomato" in item.modifiers and _base(item,"no-tomato")=="sliced-tomato"
	if included:_portions(item,selection,"sliced-tomato",prefix)
	var dressings: Array=item.get("dressings",[])
	if dressings:_dressings(item,selection,prefix)
	var flow:=HFlowContainer.new()
	paper.add_child(flow)
	for base in item.modifiers:
		if _base(item,base)!=base or base in dressings:continue
		var i:=_slot(item,selection,base)
		var cents:=_portion_cost(item,selection[i] if i>=0 else base)
		var caption: String=item.modifierLabels[base]
		if cents:caption+="  +"+_price(cents)
		var b:=_button(flow,"  "+caption+"  ",_toggle.bind(item,selection,base),i>=0,15)
		b.name=prefix+base
		b.disabled=i<0 and item.maxModifiers>1 and selection.size()>=item.maxModifiers
	for key in selection:
		var base:=_base(item,key)
		if base!="sliced-tomato" and "extra-"+base in item.modifiers:
			_portions(item,selection,base,prefix)

func _show_temperature(item:Dictionary,key:String) -> bool:
	return not key.is_empty() and (item.get("course")!="drink" or item.get("askTemperature",false) or key!=item.get("defaultTemperature"))

func _preview(parent:Control) -> void:
	# Keep the selected dish in view while browsing longer lists of extras.
	var labels:=PackedStringArray()
	if _show_temperature(chosen,temp):labels.append(chosen.temperatureLabels[temp])
	for key in extras:labels.append(chosen.modifierLabels[key])
	var details: String=" · ".join(labels) if labels else chosen.description
	_picture_row(_margin(parent,4,2),chosen,details,_price(_total()),139,extras,temp)
	_rule(parent)

func _options() -> void:
	if chosen.temperatures.size()>1:
		_text(paper,"Drink temperature" if chosen.course=="drink" else "How would you like it?",18)
		var flow:=HFlowContainer.new()
		paper.add_child(flow)
		for key in chosen.temperatures:
			var pick:=func(value:String):
				temp=value
				_draw_page(true)
			var b:=_button(flow,"  "+str(chosen.temperatureLabels[key])+"  ",pick.bind(key),key==temp,15)
			b.name="Temp_"+key
	_mods(chosen,extras)
	if chosen.course=="main":
		_text(paper,"Choose a side",18)
		var grid:=GridContainer.new()
		grid.columns=2
		paper.add_child(grid)
		for item in visit.menu:
			if item.course!="side":continue
			var active: bool=side.get("id")==item.id
			var b:=_button(grid,"",_pick_side.bind(item),active,16)
			b.name="Side_"+item.id
			b.custom_minimum_size.y=53
			var pad:=_margin(b,5,1)
			pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
			var row:=_row(pad,3)
			row.mouse_filter=Control.MOUSE_FILTER_IGNORE
			_art(row,item.id,56,sides if active else [])
			_text(row,item.label,15,PAPER if active else GREEN,CENTER,720)
		_mods(side,sides)

func _receipt() -> void:
	if not visit.lines:
		_text(paper,"Nothing ordered yet.",19,MID,CENTER)
	for line in visit.lines:
		var options:Array=[]
		if line.temperatureLabel and _show_temperature(_find(line.id),line.temperature):options.append(line.temperatureLabel)
		options.append_array(line.modifierLabels)
		if line.get("refunded",false):options.append("Refunded")
		_picture_row(paper,line," · ".join(options),"—" if line.get("refunded",false) else _price(line.priceCents),88,line.modifiers,line.temperature)
		if line.side:
			var side_row:=_row(paper)
			var spacer:=Control.new()
			spacer.custom_minimum_size.x=29
			side_row.add_child(spacer)
			_art(side_row,line.side,58,line.sideModifiers)
			var detail: String=line.sideLabel
			if line.sideModifierLabels:detail+="   ·   "+", ".join(line.sideModifierLabels)
			_text(side_row,detail,16,MID)
		_rule(paper)
	if visit.lines:
		if visit.get("creditCents",0):
			var credit:=_row(paper)
			_text(credit,"House credit",19,MID,HORIZONTAL_ALIGNMENT_LEFT,680,true)
			_text(credit,"−"+_price(visit.creditCents),19,MID,RIGHT,780)
		var row:=_row(paper)
		_text(row,"Your total" if visit.size==1 else "Your share",22,INK,HORIZONTAL_ALIGNMENT_LEFT,680,true)
		_text(row,_price(visit.total),22,INK,RIGHT,780)
		if visit.size>1:_text(paper,"Your companions order and pay for themselves.",15,MID)

func _send(payload:Dictionary) -> void:
	if pending or not available:return
	payload.partyId=party_id
	payload.revision=visit.revision
	pending=game.realtime.send_command("guest.course",game.current_shift_id,payload)
	if not pending:warning="Still connecting. Please try again."
	else:
		warning=""
		accepted_revision=int(visit.revision)
		_lock()
		return
	_draw_page(true)

func _lock() -> void:
	available=false
	raised=false
	lift=0.
	raise_in=-1.
	held_page=-1
	hover_page=-1
	if not fallback:binding.hide()

func _order() -> void:
	if not chosen or not _can_order(chosen.course):return
	_send({"course":chosen.course,"id":chosen.id,"temperature":temp,"side":side.get("id",""),"modifiers":extras,"sideModifiers":sides})

func _actions(foot:Control) -> void:
	var stage:String=visit.stage
	if stage in ["paid","closed"]:return
	if pending:return
	if chosen:
		var row:=_row(foot)
		_button(row,"Back",_open.bind(page))
		if _can_order(page):
			var total:=_total()
			var afford:bool=visit.balance>=total
			var action:="Order another" if page=="drink" and visit.stage!="drink" else "Order"
			submit=_button(row,(action+"   "+_price(total) if total else action) if afford else "Over budget",_order,true)
			submit.name="PlaceOrder"
			submit.disabled=not afford or chosen.id in visit.soldOut
		return
	if page=="bill":
		_button(foot,"Ask for the check",_send.bind({"course":"check"}),true).name="AskCheck"
		if stage!="eating":return
	if stage in ["drink","starter","main","dessert"] and page!=stage:
		_button(foot,"Choose from "+str(TITLES[stage]),_open.bind(stage),true)
	elif stage=="starter":
		_button(foot,"Skip to entrées",_send.bind({"skip":true})).name="SkipStarter"
	elif stage=="main" or stage=="dessert" or stage=="check":
		if stage=="dessert" and visit.has("seat"):_button(foot,"No dessert",_send.bind({"skip":true}))
		_button(foot,"Ask for the check",_send.bind({"course":"check"}),stage=="check").name="AskCheck"
	elif stage=="eating":
		_button(foot,"Call for a refill",_send.bind({"course":"refill"})).name="CallRefill"
		if can_finish:_button(foot,"Finished eating",_send.bind({"course":"finished"}),true).name="FinishMeal"
	elif stage=="refill":
		_button(foot,"No thanks",_send.bind({"skip":true})).name="SkipRefill"

func _draw_page(keep_scroll:=false) -> void:
	var before:=scroll.scroll_vertical if keep_scroll and is_instance_valid(scroll) else 0
	super._draw_page(keep_scroll)
	var right:VBoxContainer=sheets[1]
	var meta:="SEAT %d   /   PARTY OF %d"%[visit.seat,visit.size] if visit.has("seat") else "PARTY OF %d"%visit.size
	if visit.stage!="seating":meta=str(visit.tableLabel).to_upper()+"     /     "+meta
	_text(right,meta+"     /     Wallet "+_price(visit.balance),17,RUST,CENTER,780)
	_rule(right)
	_text(right,"Your selection" if chosen else "Your check" if visit.lines or page=="bill" else "Welcome",37,INK,CENTER,680,true)
	if warning:_text(right,warning,18,RUST,CENTER,680)
	time_hint=_text(right,"",18,RUST,CENTER,680)
	time_hint.hide()
	if chosen:_preview(right)
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var pad:=_margin(scroll,4,6)
	pad.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	paper=_stack(pad,8)
	if chosen:_options()
	elif visit.lines or page=="bill":_receipt()
	elif spreads[spread].items:
		var spot:Dictionary=spreads[spread].items[0]
		for item in spreads[spread].items:
			if item.id not in visit.soldOut:
				spot=item
				break
		var sample:=_button(paper,"",_pick.bind(spot))
		sample.name="Illustration"
		sample.disabled=spot.id in visit.soldOut or not _can_order(spot.course)
		UI.skin(sample,PAPER,Color.TRANSPARENT,PALE,12)
		sample.custom_minimum_size.y=273
		_art(sample,spot.id,240,[],spot.get("defaultTemperature",""))
		sample.get_child(0).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_text(paper,spot.label,26,INK,CENTER,670,true)
		_text(paper,spot.description,18,MID,CENTER)
	if before:scroll.set_deferred("scroll_vertical",before)
	scroll.get_v_scroll_bar().value_changed.connect(func(_y):reprint())
	_rule(right)
	var foot:=_stack(right,8)
	_actions(foot)
	var row:=_row(foot)
	var bill:=_button(row,"Check   "+_price(visit.total),_open.bind("bill"),page=="bill",16)
	bill.name="ViewCheck"
	if game.get("guest_controls"):_button(row,"Pay & leave",game.guest_controls.review_check,true,16).name="ReviewCheckout"
	_button(row,Bindings.hint("Lower   [M]"),toggle_book,false,16).name="LowerMenu"
	reprint()

func refresh() -> void:
	var v:Dictionary=game.latest_snapshot.get("visit",{})
	if not v or v.get("awayFromTable",false):
		_lock()
		fingerprint=0
		return
	var can_clear:bool=v.get("canFinish",false)
	var until:=int(v.get("orderUntil",0))
	var ready:bool=v.get("takingOrder",false) and v.stage in ["drink","starter","main","dessert","refill","check"]
	var key:=hash([v.partyId,v.revision,v.stage,v.balance,v.get("creditCents",0),v.soldOut,can_clear,v.tableLabel,ready,until,pending,accepted_revision])
	if key==fingerprint:return
	fingerprint=key
	can_finish=can_clear
	var stage_changed:bool=visit.get("stage")!=v.stage or party_id!=v.partyId
	var new_turn:bool=ready and (stage_changed or not visit.get("takingOrder",false))
	if party_id!=v.partyId:accepted_revision=-1
	visit=v
	party_id=visit.partyId
	if stage_changed:
		chosen={}
		warning=""
	deadline=Time.get_ticks_msec()+until-int(game.latest_snapshot.serverTime) if until else 0
	if pending or accepted_revision==int(v.revision) or (not ready and v.stage!="eating"):
		_lock()
		return
	available=true
	if new_turn or stage_changed or spreads.is_empty() or printed_revision!=int(v.revision):
		printed_revision=int(v.revision)
		_paginate()
		sent_default=false
		raised=fallback
		# Let the server finish their greeting before lifting the menu.
		if not fallback and ready and v.stage in ["drink","refill"]:raise_in=.8
		dressing_list=""
		page="drink" if v.stage=="refill" else v.stage if v.stage in ["drink","starter","main","dessert"] else "bill"
		spread=clampi(spread,0,spreads.size()-1)
		for i in spreads.size():
			if spreads[i].course==page:
				spread=i
				break
		chosen={}
	if tab:tab.text=Bindings.hint("Check    [M]") if v.stage in ["eating","check"] else Bindings.hint("Menu    [M]")
	_draw_page(not stage_changed)

func failed(reason:="") -> void:
	if not pending:return
	pending=""
	accepted_revision=-1
	warning=reason if reason else "Couldn’t place your order. Please try again."
	fingerprint=0
	refresh()
	raised=available

func acknowledge(id:String,data:Dictionary) -> void:
	if not pending or pending!=id:return
	pending=""
	warning=""
	if data.has("waiter") and is_instance_valid(game.current_floor.guest_view):
		var floor_view=game.current_floor
		floor_view.guest_view.reply._say(floor_view.iso,data.waiter,"Of course. I’ll bring the check.",id)
	refresh()
