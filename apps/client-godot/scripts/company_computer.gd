extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## The office stays mounted above the live shift. Main's menu slot handles
## mouse capture, the N shortcut and Escape the same way as the order book.
const UI = preload("res://scripts/atlas_ui.gd")
const ENDPOINT = "/v1/restaurant/computer"
const SUPPLIER = "/v1/restaurant/supplier"
const Records=preload("res://scripts/soundtrack.gd")
const Logo=preload("res://scripts/restaurant_logo.gd")
const NAV := {"Overview":"logo","Logo":"owner","Ledger":"bag","Advertising":"chat","Crew":"crew","Hiring":"guest","Sections":"manager","Calendar":"clock","Orders":"cart","Bar":"server","Equipment":"sliders","Deliveries":"car","Music":"music","Access":"owner"}
const INK:=Color("113954")
const MID:=Color("4d6f81")
const SEA:=Color("047777")
const NAVY:=Color("0b2b41")
const PALE:=Color("e4f2f6")
const MINT:=Color("bdf3dc")
const HONEY:=Color("ffda91")
const RED:=Color("ac4531")
const WHITE:=Color("fbfeff")
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const DAYS:=["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
var game
var house:String
var page:="Overview"
var state:Dictionary={}
var ledger:Dictionary={}
var body:Control
var frame:Panel
var status:Label
var busy:=false
var suspended:=false
var reviewing_feedback:=false
var reviewing_shifts:=false
var selected:=""
var pending:Dictionary={}
var catalog:Dictionary={}
var shipment_tick:=0
var return_clock:Label
var collect:Button
var check_at:=0
var week:int
var exceptions:Dictionary
var month_offset:=0
var permissions:Array=[]
var section_edits:Dictionary={}
var hiring_slot:=""
var logo_editor

static func open(host,object_id: String="") -> void:
	if is_instance_valid(host.menu_window) or is_instance_valid(host.activity_window):return
	var office=load("res://scripts/company_computer.gd").new()
	host.menu_window=office
	host.add_child(office)
	office.setup(host,object_id)

func setup(host,_object_id: String) -> void:
	game=host
	house=game.current_restaurant_id
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	if is_instance_valid(game.current_floor):
		game.send_movement(Vector2.ZERO)
		game.current_floor.visits_blocked=true
		if is_instance_valid(game.current_floor.floor_hud):game.current_floor.floor_hud._unlock()
	if is_instance_valid(game.current_site) and game.current_site.is_processing_input():
		game.current_site.set_process_input(false)
		tree_exiting.connect(game.current_site.set_process_input.bind(true),CONNECT_ONE_SHOT)
	UI.block(self,Rect2(0,0,1600,900),Color("041b2cc7"))
	_draw_screen()
	_request()

func close() -> void:
	if suspended:return
	if is_instance_valid(logo_editor) and (busy or not logo_editor.can_leave("Back")):return
	if pending:
		if pending.has("button") and is_instance_valid(pending.button):pending.button.text=pending.text
		if pending.has("revoke") or pending.has("contract"):_notice("")
		pending.clear()
		return
	if reviewing_feedback:
		_draw_screen()
		return
	if reviewing_shifts:
		_toggle_reports()
		return
	if game.menu_window==self:game.menu_window=null
	if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=game._blocking_panel_open()
	if is_instance_valid(game.current_site):game.refresh_builder_shop()
	queue_free()

func _panel(parent:Control,rect:Rect2,fill:Color=WHITE,radius:=18) -> Panel:
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	UI.place(parent,panel,rect)
	return panel

func _button(parent:Control,rect:Rect2,label:String,callback:Callable,fill:=PALE,ink:=INK,pt:=18) -> Button:
	var b:=UI.button(parent,rect,label,callback,pt)
	UI.skin(b,fill,Color.TRANSPARENT,fill.lerp(Color("35c9b3"),.26),12)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,ink)
	b.add_theme_color_override("font_disabled_color",ink.lerp(fill,.35))
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("36c5b9"),12,2))
	b.clip_text=true
	return b

func _label(parent:Control,rect:Rect2,value:String,pt:=19,ink:=INK,weight:=700,align:=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return UI.text(parent,rect,value,pt,ink,weight,align)

func _money(cents:float) -> String:
	return ("−" if cents<0 else "")+preload("res://scripts/neighborhood.gd").money(roundi(absf(cents)))

func _allowed(key:String) -> bool:
	return state.get("owner",false) or key in state.get("permissions",[])

func _available(section:String) -> bool:
	if section=="Hiring":return state.get("hiring") is Dictionary and not state.hiring.is_empty()
	if section=="Advertising":return state.get("advertising") is Dictionary and not state.advertising.is_empty()
	if section=="Bar":return state.get("bar") is Dictionary and not state.bar.is_empty()
	if section in ["Access","Ledger","Logo"]:return state.get("owner",false)
	if section=="Orders":return _allowed("purchasing")
	if section=="Deliveries":return _allowed("deliveries") and state.get("supplierAvailable",false)
	return true

func _notice(message:String,error:=false) -> void:
	status.text=message
	status.tooltip_text=message
	status.add_theme_color_override("font_color",RED if error else MID)

func _valid() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() and game.menu_window==self and game.current_restaurant_id==house

func _request(action:="view",args:={},success:="") -> void:
	if busy or suspended:return
	if action=="view" and is_instance_valid(logo_editor) and not logo_editor.can_leave("Refresh"):return
	busy=true
	if is_instance_valid(logo_editor):logo_editor.set_locked(true)
	_notice("Checking the restaurant…" if action=="view" else "Saving…")
	var payload:={"restaurantId":house,"action":action}
	payload.merge(args)
	game.api.post_json(ENDPOINT,payload,_received.bind(success,action))

func _error(data:Dictionary,code:int) -> void:
	busy=false
	if is_instance_valid(logo_editor):logo_editor.set_locked(false)
	if code==403 and not state.get("owner",false) and state.get("unlocked",false):
		state={"name":state.name,"configured":true}
		section_edits.clear()
		ledger.clear()
		_draw_screen()
	_notice(data.get("error",{}).get("message","Cannot reach the restaurant. Try again."),true)

func _received(ok:bool,data:Dictionary,code:int,message:String,action:String) -> void:
	if not _valid():return
	if not ok:
		if action=="setAdvertising":
			var bar:=body.get_node("Budget/Monthly") as HSlider
			bar.editable=state.advertising.canEdit
			bar.value_changed.emit(bar.value)
		_error(data,code)
		if action=="setAdvertising" and code==409:
			# A different manager or a renewal changed the quoted terms.
			# Fetch the authoritative plan and require a fresh confirmation.
			_request("view",{},status.text+" Review the latest budget.")
		elif action in ["hireEmployee","dismissEmployee"] and code==409:
			_request("view",{},status.text)
		return
	busy=false
	# A staff session refreshes every minute. Keep edits only for the same floor and crew.
	if action in ["assignSections","resetSections"] or not data.get("sections") or not data.sections.canEdit:
		section_edits.clear()
	elif section_edits and (data.sections.shiftId!=state.sections.shiftId or data.sections.version!=state.sections.version):
		section_edits.clear()
		if page=="Sections":message="Sections changed while you were editing. Review the latest assignments."
	state=data
	if state.get("owner",false):
		for venue in game.bootstrap.get("ownedRestaurants",[]):
			if venue.id==house:venue.treasuryCents=state.summary.treasuryCents
		if state.has("opening"):game.bootstrap.opening=state.opening
	if not state.get("unlocked",false):
		page="Overview"
		ledger.clear()
	if not _available(page):page="Overview"
	check_at=Time.get_ticks_msec()+60000
	logo_editor=null
	_go(page)
	if message:_notice(message)

func _go(section:String) -> void:
	if busy or suspended:return
	if is_instance_valid(logo_editor) and (section==page or not logo_editor.can_leave(section)):return
	if section!="Ledger":reviewing_shifts=false
	page=section
	pending.clear()
	if page=="Calendar":
		week=int(state.opening.week)
		month_offset=0
		exceptions=state.opening.exceptions.duplicate()
	if page=="Access":permissions=state.get("grants",[]).duplicate()
	_draw_screen()
	if (page=="Deliveries" or (page=="Orders" and state.owner)) and state.get("supplierAvailable",false):
		_supplier()

func _draw_screen() -> void:
	reviewing_feedback=false
	logo_editor=null
	pending.clear()
	if is_instance_valid(frame):
		remove_child(frame)
		frame.queue_free()
	frame=_panel(self,Rect2(100,57,1400,786),NAVY,30)
	_panel(frame,Rect2(274,12,1114,762),WHITE,23)
	UI.back_button(frame,Rect2(24,29,120,50),close)
	_label(frame,Rect2(161,28,105,47),"OFFICE",22,WHITE,850)
	_label(frame,Rect2(30,80,223,45),state.get("name","Connecting…"),19,MINT,710)
	var unlocked:bool=state.get("unlocked",false)
	var y:=153
	if unlocked:
		var pages:=NAV.keys().filter(_available)
		var step:=mini(63,floori(540./pages.size()))
		for key in pages:
			var color:=NAVY if key==page else WHITE
			var height:=mini(55,step-4)
			var b:=_button(frame,Rect2(18,y,238,height),key,_go.bind(key),MINT if key==page else NAVY,color,20)
			b.name="Page"+key
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			for style in ["normal","hover","pressed","disabled"]:
				b.get_theme_stylebox(style).content_margin_left=57
			var icon:=UI.mark(b,NAV[key],16,(height-26)*.5,26,color)
			icon.mouse_filter=MOUSE_FILTER_IGNORE
			y+=step
	if unlocked and not state.owner and not state.get("npc",false):
		_button(frame,Rect2(23,693,228,54),"Lock computer",_request.bind("lock"),Color("19516a"),WHITE)
	else:
		_button(frame,Rect2(23,693,228,54),Bindings.hint("N    Notes"),game.open_notes,Color("19516a"),WHITE)
	UI.text(frame,Rect2(314,32,560,65),page if unlocked else "Company computer",38,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	_button(frame,Rect2(1216,40,131,47),"Refresh",_request)
	body=preload("res://scripts/office_sections.gd").new() if page=="Sections" else Control.new()
	UI.place(frame,body,Rect2(315,116,1030,581))
	UI.block(frame,Rect2(315,704,1030,2),PALE)
	status=_label(frame,Rect2(315,713,1030,46),"",17,MID,620)
	if not unlocked:
		_login()
		return
	_label(frame,Rect2(770,38,288,49),_money(state.summary.treasuryCents)+"   ·   Treasury",19,SEA,750,RIGHT)
	var badge:=Logo.new()
	UI.place(frame,badge,Rect2(1105,26,76,76))
	badge.display(house,state.get("logo",{}).get("layers",[]))
	_notice("Owner access" if state.owner else "View only" if not state.get("permissions",[]) else "Staff access   ·   Lock the computer when you finish.")
	match page:
		"Overview":_overview()
		"Logo":
			logo_editor=preload("res://scripts/logo_designer.gd").new()
			UI.place(body,logo_editor,Rect2(Vector2.ZERO,body.size))
			logo_editor.setup(self)
		"Ledger":_ledger()
		"Advertising":_advertising()
		"Calendar":_calendar()
		"Crew":_crew()
		"Hiring":
			var hiring:=preload("res://scripts/office_hiring.gd").new()
			UI.place(body,hiring,Rect2(Vector2.ZERO,body.size))
			hiring.setup(self)
		"Sections":body.setup(self,section_edits)
		"Equipment":_equipment()
		"Orders":_orders()
		"Bar":_bar()
		"Deliveries":_deliveries()
		"Access":_access()
		"Music":_music()

func _advertising_charge(cents:int) -> int:
	var ad:Dictionary=state.advertising
	if cents<=ad.activeCents:return 0
	# Round each partial month before taking the difference, as on the bill.
	return maxi(1,roundi(cents*ad.remainingFraction)-roundi(ad.activeCents*ad.remainingFraction))

func _save_advertising() -> void:
	if busy or suspended or page!="Advertising" or not state.advertising.canEdit:return
	var slider:=body.get_node("Budget/Monthly") as HSlider
	var save:=body.get_node("SaveAdvertising") as Button
	if save.disabled:return
	var cents:=roundi(slider.value)
	var charge:=_advertising_charge(cents)
	if (charge>0 or cents>state.advertising.monthlyCents) and pending.get("button")!=save:
		pending={"button":save,"text":save.text}
		save.text="Confirm   ·   "+(_money(charge)+" now" if charge else _money(cents)+" / month")
		return
	pending.clear()
	save.text="Saving…"
	save.disabled=true
	slider.editable=false
	var message:="Advertising budget saved." if cents else "Advertising renewal turned off."
	_request("setAdvertising",{"monthlyCents":cents,"revision":state.advertising.revision},message)

func _advertising() -> void:
	var ad:Dictionary=state.advertising
	var edit:bool=ad.canEdit
	_label(body,Rect2(0,0,1030,44),"Attract more guests",25,INK,820)
	_label(body,Rect2(0,44,1030,36),"Advertising increases customer draw. Actual visits and sales can vary.",19,MID,610)
	var card:=_panel(body,Rect2(0,105,1030,201),PALE)
	card.name="Budget"
	_label(card,Rect2(28,16,440,34),"Monthly budget",18,MID)
	var amount:=_label(card,Rect2(28,46,440,54),"",34,INK,840)
	var badge:=_panel(card,Rect2(674,28,326,55),MINT,15)
	UI.mark(badge,"guest",16,12,31,SEA)
	var boost:=_label(badge,Rect2(54,0,257,55),"",20,SEA,800,CENTER)
	boost.name="CustomerDraw"
	var slider:=HSlider.new()
	slider.name="Monthly"
	slider.max_value=ad.maximumCents
	slider.step=ad.stepCents
	slider.value=ad.monthlyCents
	slider.scrollable=false
	_style_slider(slider,edit,_slider_thumb())
	UI.place(card,slider,Rect2(24,100,982,48))
	_label(card,Rect2(29,149,140,34),"$0",18,MID)
	_label(card,Rect2(215,149,600,34),_money(ad.stepCents)+" increments",17,MID,640,CENTER)
	_label(card,Rect2(830,149,170,34),_money(ad.maximumCents),18,MID,700,RIGHT)
	var active:="Off" if not ad.activeCents else "%s / month   ·   +%.1f%% customer draw"%[_money(ad.activeCents),ad.boostPercent]
	if ad.paused:active="Paused   ·   The treasury couldn’t cover renewal"
	var renewal:=Time.get_date_string_from_unix_time(int(ad.renewAt/1000.))
	var rows:=["Current campaign","Estimated treasury charge on save","Next renewal   ·   "+renewal+" UTC"]
	for i in rows.size():
		var y:=320+i*54
		_label(body,Rect2(0,y,460,54),rows[i],19,MID,640)
		UI.block(body,Rect2(0,y+53,1030,1),PALE)
	_label(body,Rect2(460,320,570,54),active,19,RED if ad.paused else INK,750,RIGHT)
	var due:=_label(body,Rect2(465,374,565,54),"",21,INK,790,RIGHT)
	due.name="DueNow"
	var next:=_label(body,Rect2(465,428,565,54),"",20,INK,750,RIGHT)
	next.name="NextRenewal"
	_label(body,Rect2(0,502,701,66),"Increases are prorated for the rest of this month.\nReductions start at renewal. There are no refunds.",18,MID,620)
	var save:=_button(body,Rect2(725,508,305,55),"Save budget",_save_advertising,SEA,WHITE,19)
	save.name="SaveAdvertising"
	save.visible=edit
	if not edit:_notice("View only   ·   You need purchasing permission to change the advertising budget.")
	slider.value_changed.connect(func(value:float):
		var cents:=roundi(value)
		var charge:=_advertising_charge(cents)
		var shortfall:bool=charge>0 and charge>state.summary.treasuryCents
		var resume:bool=ad.paused and cents==ad.monthlyCents and cents>0
		amount.text=_money(cents)
		boost.text="+%.1f%% customer draw"%(roundi(400.*cents/(50000.+cents))*.1)
		due.text=_money(charge)
		due.add_theme_color_override("font_color",RED if shortfall else SEA)
		next.text=_money(cents)+" / month" if cents else "Off"
		pending.clear()
		save.text="Resume advertising" if resume else "Save budget"
		save.disabled=not edit or shortfall or (cents==ad.monthlyCents and not resume)
		if edit:
			if shortfall:_notice("The treasury needs "+_money(charge-state.summary.treasuryCents)+" more to cover this increase.",true)
			elif resume:_notice("Resume to restart the campaign at the saved monthly budget.")
			else:_notice("The restaurant pays the monthly budget automatically from its treasury."))
	slider.value_changed.emit(slider.value)

func _music() -> void:
	var playlist:String=state.get("playlist","mix")
	var edit:bool=state.get("canSetPlaylist",false)
	var colors:=[MID,Color("3359a0"),Color("ba563c"),Color("983863"),Color("694bad"),Color("145d70"),Color("40715c"),SEA,
		Color("67577a"),Color("426c42"),Color("9b3731"),Color("95522c")]
	_label(body,Rect2(0,0,1000,52),"Choose a playlist for the restaurant" if edit else "Restaurant playlist",24,INK,800)
	for i in 12:
		var station:int=[7,1,2,3,4,5,6,8,9,10,11,0][i]
		var title:=Records.genre(station)
		var key:=title.to_lower()
		var active:=playlist==key
		var x:=347*(i%3)
		var y:=66+122*floori(i/3.)
		var card:=_button(body,Rect2(x,y,333,108),"",_request.bind("playlist",{"playlist":key},"Music updated."),MINT if active else PALE)
		card.name="Music"+title
		card.disabled=active or not edit
		card.add_theme_stylebox_override("disabled",card.get_theme_stylebox("normal"))
		var tint:Color=colors[station]
		card.draw.connect(func():
			var c:=Vector2(57,54)
			card.draw_circle(c,37,tint,true,-1,true)
			for r in [23,27,31]:card.draw_arc(c,r,0.,TAU,48,Color(1,1,1,.21),1.25,true)
			card.draw_circle(c,15,HONEY,true,-1,true)
			card.draw_circle(c,4,tint,true,-1,true)
			if station==0:card.draw_line(c-Vector2(25,25),c+Vector2(25,25),WHITE,4.,true)
		)
		_label(card,Rect2(112,16,215,39),title,23,INK,840).mouse_filter=MOUSE_FILTER_IGNORE
		var detail:="Silence" if station==0 else "%d songs"%Records.count(station)
		_label(card,Rect2(112,54,210,35),detail+("   ·   Selected" if active else ""),17,SEA if active else MID,660).mouse_filter=MOUSE_FILTER_IGNORE
		if station:card.tooltip_text="\n".join(range(mini(10,Records.count(station))).map(func(n):return Records.entry(station,n)[1]))
	_notice("Changes apply to staff and guests." if edit else "An owner or manager can change the music.")

func _overview() -> void:
	var s:Dictionary=state.summary
	var cards:=[["Sales",_money(s.revenueCents)],["Expenses",_money(s.expensesCents)],["Net",_money(s.revenueCents-s.expensesCents)]]
	_label(body,Rect2(0,0,950,32),"LAST 7 SETTLED DAYS",16,MID,850)
	for i in 3:
		var tile:=_panel(body,Rect2(i*347,43,336,116),(MINT if s.revenueCents>=s.expensesCents else HONEY) if i==2 else PALE)
		_label(tile,Rect2(23,10,290,34),cards[i][0],18,MID)
		_label(tile,Rect2(23,42,295,59),cards[i][1],33,INK,840)
	var rating:float=state.get("performance",{}).get("rating",s.rating)
	var columns:=[["Dining room",["Guests",s.guests],["Tables",s.tables],["Seats",s.seats],["Employees on duty",s.staff],["House rating","%.2f / 5"%rating]],
		["Operations",["Sanitation","%d / 100"%s.sanitation],["Repairs due",s.repairCount],["Incoming orders",s.pendingOrders],["Monthly upkeep",_money(s.upkeepCents)],["Loan balance",_money(s.debtCents)]]]
	for col in 2:
		var x:=col*528
		_label(body,Rect2(x,187,500,45),columns[col][0],24,INK,840)
		for i in 5:
			var row:Array=columns[col][1+i]
			var y:=240+49*i
			UI.block(body,Rect2(x,y,500,1),PALE)
			_label(body,Rect2(x,y,285,46),row[0],19,MID,600)
			var value:String=row[1] if row[1] is String else str(int(row[1]))
			_label(body,Rect2(x+246,y,250,46),value,20,INK,780,RIGHT)
	_label(body,Rect2(0,510,470,55),"Estimated buyout   "+_money(s.buyoutCents),20,SEA,750)
	if state.has("performance"):_button(body,Rect2(478,510,267,55),"Guest feedback",_feedback)
	if state.owner:_button(body,Rect2(766,510,263,55),"Menu & prices",_menu,SEA,WHITE)

func _feedback() -> void:
	reviewing_feedback=true
	body.hide()
	body.queue_free()
	body=Control.new()
	UI.place(frame,body,Rect2(315,116,1030,581))
	var info:Dictionary=state.performance
	_label(body,Rect2(0,0,770,52),"Guest feedback",25,INK,810)
	var factors:=[["House rating","%.2f / 5"%info.rating],["Reviews   ·   72%","%.2f / 5"%info.reviewRating],
		["Furnishings   ·   28%","%.2f / 5"%info.furnitureRating],["Guest traffic","%d%%"%roundi(info.attraction*100)]]
	for i in factors.size():
		var tile:=_panel(body,Rect2(i*260,73,245,94),PALE)
		_label(tile,Rect2(14,6,218,40),factors[i][0],18,MID,670)
		_label(tile,Rect2(14,42,216,42),factors[i][1],24,INK,810)
	var reviews:Array=info.reviews
	if reviews.is_empty():_label(body,Rect2(0,202,980,53),"No guest reviews yet.",19,MID)
	var list:=_scroll(Rect2(0,197,1030,378),996,reviews.size()*94)
	for i in reviews.size():
		var row:Dictionary=reviews[i]
		var y:=i*94
		UI.block(list,Rect2(0,y,993,1),PALE)
		_label(list,Rect2(0,y+7,136,42),"%.1f / 5"%row.rating,21,SEA if row.rating>=3 else RED,820)
		_label(list,Rect2(0,y+46,136,32),Time.get_date_string_from_unix_time(int(row.createdAt/1000.)),16,MID)
		var message:=_label(list,Rect2(161,y+7,822,78),row.summary,18,INK,600)
		message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		message.mouse_filter=MOUSE_FILTER_PASS
		message.tooltip_text=row.summary
	if info.get("inspectionWarningUntil")!=null and info.inspectionWarningUntil>Time.get_unix_time_from_system()*1000:
		_notice("Inspection warning until "+Time.get_datetime_string_from_unix_time(int(info.inspectionWarningUntil/1000.),true).left(16)+" UTC.",true)

func _ledger() -> void:
	var s:Dictionary=state.summary
	var apr:float=game.bootstrap.get("career",{}).get("aprBps",0)/100.
	_label(body,Rect2(0,0,1030,42),"Debt   %s    ·    %.1f%% APR      /      Monthly upkeep   %s"%[_money(s.debtCents),apr,_money(s.upkeepCents)],19,SEA)
	var reports:Array=state.get("reports",[])
	if not reports.is_empty():
		_button(body,Rect2(785,50,245,46),"Transactions" if reviewing_shifts else "Shift reports",_toggle_reports,SEA,WHITE).name="LedgerView"
		if reviewing_shifts:
			_shift_reports(reports)
			return
	var lines:Array=state.get("ledger",[])
	_label(body,Rect2(0,61,750,36),"RECENT TRANSACTIONS" if lines else "No transactions yet.",17,MID,800)
	var list:=_scroll(Rect2(0,110,1030,455),1000,lines.size()*50)
	for i in lines.size():
		var line:Dictionary=lines[i]
		var date:=Time.get_datetime_string_from_unix_time(int(line.createdAt/1000.),true)
		UI.block(list,Rect2(0,i*50,1000,1),PALE)
		_label(list,Rect2(0,i*50,253,49),date.left(16)+" UTC",17,MID,610)
		_label(list,Rect2(258,i*50,460,49),str(line.category).replace("-"," ").capitalize())
		_label(list,Rect2(710,i*50,284,49),_money(line.amountCents),20,SEA if line.amountCents>=0 else INK,780,RIGHT)

func _toggle_reports() -> void:
	reviewing_shifts=not reviewing_shifts
	_draw_screen()

func _shift_reports(reports:Array) -> void:
	_label(body,Rect2(0,55,750,36),"RECENT SHIFTS   ·   Newest first",17,MID,800)
	var list:=_scroll(Rect2(0,110,1030,455),1000,reports.size()*330)
	for i in reports.size():
		var report:Dictionary=reports[i]
		var card:=_panel(list,Rect2(0,i*330,1000,316),PALE,16)
		var date:=Time.get_datetime_string_from_unix_time(int(report.closedAt/1000.),true).left(16)
		var crew:="Training" if report.training else "NPCs on" if report.npcStaff else "NPCs off"
		var covers:="1 cover" if report.covers==1 else "%d covers"%report.covers
		_label(card,Rect2(22,9,613,38),"%s UTC   ·   %s   ·   %s"%[date,crew,covers],19,INK,830)
		var net:=int(report.serviceCents)
		_label(card,Rect2(640,9,338,38),"Shift result   "+_money(net),19,RED if net<0 else SEA,830,RIGHT)
		var costs:int=report.staffCents+report.npcCents+report.reliefCents+report.otherCents
		var columns:=[
			[["Crew pay",report.staffCents],["NPC pay",report.npcCents],["Closing relief",report.reliefCents],
				["Other costs",report.otherCents],["Due at close",costs]],
			[["Opening cash",report.openingCents],["During shift",report.duringCents],["Sales",report.salesCents],
				["Costs and loan",-costs-report.loanCents],["Closing cash",report.closingCents]]]
		for col in 2:
			var x:=22+col*493
			for j in 5:
				var line:Array=columns[col][j]
				var y:=51+35*j
				_label(card,Rect2(x,y,218,35),line[0],17,MID if j<4 else INK)
				_label(card,Rect2(x+218,y,243,35),_money(line[1]),18,INK,800,RIGHT)
		UI.block(card,Rect2(22,234,956,1),WHITE)
		var trim:="1 portion" if report.wastePortions==1 else "%d portions"%report.wastePortions
		_label(card,Rect2(22,239,956,31),"Prep waste   %s (%s paid earlier)     ·     Loan payment   %s"%[
			trim,_money(report.wasteCents),_money(report.loanCents)],16,INK,720)
		_label(card,Rect2(22,270,956,32),"Shift result counts %s in prepaid food and %s in guest care. It excludes debt payments."%[
			_money(report.prepaidCents),_money(report.recoveryCents)],16,MID,590)

func _scroll(rect:Rect2,w:int,h:int) -> Control:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(body,scroll,rect)
	var list:=Control.new()
	list.custom_minimum_size=Vector2(w,h)
	scroll.add_child(list)
	return list

func _password(parent:Control,rect:Rect2) -> LineEdit:
	var edit:=LineEdit.new()
	edit.name="ComputerPassword"
	edit.placeholder_text="Staff password"
	edit.max_length=64
	edit.secret=true
	edit.add_theme_font_override("font",UI.font(660))
	edit.add_theme_font_size_override("font_size",20)
	edit.add_theme_color_override("font_color",INK)
	edit.add_theme_color_override("font_placeholder_color",MID)
	edit.add_theme_color_override("caret_color",SEA)
	edit.add_theme_color_override("selection_color",MINT)
	for key in ["normal","focus"]:
		var box:=UI.box(WHITE,SEA if key=="focus" else Color("b6d4dc"),12,2)
		box.content_margin_left=15
		edit.add_theme_stylebox_override(key,box)
	UI.place(parent,edit,rect)
	return edit

func _login() -> void:
	if not state:return
	var card:=_panel(body,Rect2(175,89,680,350),PALE,24)
	UI.mark(card,"owner",309,30,62,SEA)
	_label(card,Rect2(20,96,640,60),"Staff access",30,INK,820,CENTER)
	if not state.get("configured",false):
		_label(card,Rect2(24,171,632,70),"The owner hasn’t set a staff password yet.",20,MID,640,CENTER)
		return
	var edit:=_password(card,Rect2(77,178,526,54))
	var submit:=func():
		if not busy and edit.text:
			_request("unlock",{"password":edit.text})
			edit.clear()
	edit.text_submitted.connect(func(_text:String):submit.call())
	_button(card,Rect2(77,253,526,56),"Unlock",submit,SEA,WHITE).name="UnlockPC"
	edit.grab_focus()

func _access() -> void:
	var protected_pc:bool=state.configured
	var card:=_panel(body,Rect2(0,0,1030,209),PALE)
	_label(card,Rect2(25,14,955,43),"Replace staff password" if protected_pc else "Set a staff password",24,INK,810)
	_label(card,Rect2(25,54,985,36),"6–64 characters. Share it with your crew privately. Changing it signs everyone else out.",18,MID,610)
	var edit:=_password(card,Rect2(25,118,485,56))
	var copy:=_button(card,Rect2(523,118,169,56),"Copy",func():
		if edit.text.length()>=6:
			DisplayServer.clipboard_set(edit.text)
			_notice("Password copied. Save it here before sharing it."))
	copy.disabled=true
	var save:=_button(card,Rect2(706,118,298,56),"Save password & access",func():
		_request("setPassword",{"password":edit.text,"grants":permissions.duplicate()},"Password and staff access saved.")
		edit.clear(),SEA,WHITE)
	save.name="SavePassword"
	save.disabled=true
	edit.text_changed.connect(func(value:String):
		copy.disabled=value.length()<6
		save.disabled=copy.disabled)
	_label(body,Rect2(0,227,1030,45),"Crew permissions",24,INK,820)
	_label(body,Rect2(0,273,1030,35),"Signed-in employees can view the restaurant. Choose what else they can do.",18,MID,630)
	var choices:=[["purchasing","Purchasing","Buy supplies. Managers can change ads and contracts."],["equipment","Equipment","Pay for repairs and equipment upgrades."],["deliveries","Deliveries","Send the vehicle and collect earnings."]]
	for i in 3:
		var grant:String=choices[i][0]
		var y:=319+i*61
		UI.block(body,Rect2(0,y,1030,1),PALE)
		_label(body,Rect2(0,y,210,59),choices[i][1])
		_label(body,Rect2(208,y,617,59),choices[i][2],18,MID,600)
		var b:=_button(body,Rect2(860,y+7,168,45),"",func():pass)
		b.name="Grant"+grant
		_toggle(b,grant in permissions,"Allowed","Off")
		b.pressed.connect(func():
			if grant in permissions:permissions.erase(grant)
			else:permissions.append(grant)
			_toggle(b,grant in permissions,"Allowed","Off"))
	if protected_pc:
		_button(body,Rect2(0,521,264,51),"Revoke staff access",func():
			if pending.has("revoke"):_request("clearPassword",{},"Staff access revoked.")
			else:
				pending.revoke=true
				_notice("Click again to remove the password and sign out all staff.",true),Color("fce6e0"),RED)
		_button(body,Rect2(725,521,304,51),"Save permissions",func():_request("setGrants",{"grants":permissions.duplicate()},"Permissions saved."),INK,WHITE)
	else:_notice("Only owners can change pay, hours, service menus and passwords.")

func _toggle(b:Button,on:bool,yes:String,no:String) -> void:
	b.text=yes if on else no
	UI.skin(b,MINT if on else PALE,Color.TRANSPARENT,Color("c9e8e4"),12)

func _save_policy(path:String,args:Dictionary,message:String) -> void:
	if busy:return
	busy=true
	_notice("Saving…")
	game.api.put_json("/v1/restaurants/%s/%s"%[house,path],args,func(ok:bool,data:Dictionary,code:int):
		if not _valid():return
		if not ok:
			_error(data,code)
			return
		busy=false
		_request("view",{},message))

func _slider_thumb() -> Texture2D:
	var handle:=Image.new()
	handle.load_svg_from_string('<svg width="26" height="26" xmlns="http://www.w3.org/2000/svg"><circle cx="13" cy="13" r="11" stroke="#103e5d" stroke-width="2.5" fill="#ffca72"/></svg>')
	return ImageTexture.create_from_image(handle)

func _style_slider(bar:HSlider,editable:bool,thumb:Texture2D) -> void:
	bar.editable=editable
	for part in ["slider","grabber_area","grabber_area_highlight"]:
		var track:=UI.box(Color("d5e8ec") if part=="slider" else SEA if editable else MID,Color.TRANSPARENT,5)
		track.content_margin_top=5
		track.content_margin_bottom=5
		bar.add_theme_stylebox_override(part,track)
	for icon in ["grabber","grabber_highlight"]:bar.add_theme_icon_override(icon,thumb)

func _crew() -> void:
	var staff:Dictionary=state.get("npcStaff",{})
	if staff:
		var npc:=preload("res://scripts/npc_staff_switch.gd").new()
		UI.place(body,npc,Rect2(754,0,276,53))
		npc.configure(game,house,staff,state.owner)
		npc.saved.connect(func(data:Dictionary):state.npcStaff=data)
	_label(body,Rect2(0,0,725,55),"%d on duty   ·   Payroll"%state.summary.staff,25,INK,820)
	var policy:Dictionary=state.get("wages",{})
	if policy.is_empty():return
	var editable:bool=state.owner and policy.canEdit and not policy.locked
	var rates:Dictionary=policy.rates.duplicate()
	var changes:={"rates":rates}
	var roles:=["host-busser","server","cook","dishwasher","manager","chef"]
	if policy.get("barWells",0)>0:
		roles.append("bartender")
		if policy.has("barShareBp"):roles.append("bar-share")
	var thumb:=_slider_thumb()
	for i in roles.size():
		var key:String=roles[i]
		var share:=key=="bar-share"
		var y:=55+i*56
		UI.block(body,Rect2(0,y,1030,1),PALE)
		UI.mark(body,"bartender" if share else key,9,y+11,34,SEA)
		_label(body,Rect2(62,y,260,56),"Host / Busser" if i==0 else "Server   + tips" if i==1 else "Bar sales share" if share else key.capitalize(),20)
		var posted:String=String.num(policy.barShareBp*.01,2)+"%" if share else _money(rates[key])+" / hr"
		var amount:=_label(body,Rect2(787,y,242,56),posted,20,INK,760,RIGHT)
		var bar:=HSlider.new()
		bar.name="Rate"+key
		bar.min_value=0 if share else policy.minCents
		bar.max_value=10000 if share else policy.maxCents
		bar.step=1
		bar.value=policy.barShareBp if share else rates[key]
		_style_slider(bar,editable,thumb)
		if editable:bar.tooltip_text="Use the arrow keys for increments of 0.01%." if share else "Use the arrow keys for one-cent increments."
		bar.value_changed.connect(func(value:float):
			if share:
				changes.barShareBp=int(value)
				amount.text=String.num(value*.01,2)+"%"
			else:
				rates[key]=int(value)
				amount.text=_money(value)+" / hr")
		UI.place(body,bar,Rect2(326,y+7,455,43))
	var note:="Wages stay fixed until the shift ends." if policy.locked else "Wages are paid at clock-out."
	if "bar-share" in roles:note+="\nBartenders earn a share of net sales for drinks they mix."
	_label(body,Rect2(0,510,736,60),note,18,MID,650)
	if editable:_button(body,Rect2(765,516,264,54),"Save wages",_save_policy.bind("wages",changes,"Payroll saved."),SEA,WHITE)
	elif not state.npc and is_instance_valid(game.current_floor) and (state.owner or game.current_role_id=="manager"):
		_button(body,Rect2(765,516,264,54),"Order crew gear",_closet,SEA,WHITE)

func _closet() -> void:
	if busy:return
	game.open_staff(false)
	if not is_instance_valid(game.staff_hub):return
	suspended=true
	frame.hide()
	game.staff_hub.tree_exiting.connect(func():
		if not _valid():return
		suspended=false
		frame.show()
		if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=true
		_request(),CONNECT_ONE_SHOT)

func _calendar() -> void:
	var today:=int(state.opening.today)
	_label(body,Rect2(0,0,820,50),"Weekly opening days",23,INK,820)
	for i in 7:
		var on:=bool(week & (1<<i))
		var day_button:=_button(body,Rect2(i*148,58,139,49),DAYS[i],func():
			week=week^(1<<i)
			_draw_screen(),MINT if on else PALE)
		day_button.disabled=not state.owner
	var date:=Time.get_date_dict_from_unix_time(today*86400)
	var m:=int(date.month)-1+month_offset
	var start:=floori(Time.get_unix_time_from_datetime_dict({"year":int(date.year)+floori(m/12.),"month":m%12+1,"day":1})/86400.)
	var header:=Time.get_date_dict_from_unix_time(start*86400)
	var month:String=["January","February","March","April","May","June","July","August","September","October","November","December"][m%12]
	_label(body,Rect2(84,132,862,50),month+" "+str(header.year),22,INK,780,CENTER)
	_button(body,Rect2(0,132,71,47),"‹",func():month_offset-=1;_draw_screen(),PALE,INK,26).disabled=month_offset<=0
	_button(body,Rect2(958,132,71,47),"›",func():month_offset+=1;_draw_screen(),PALE,INK,26).disabled=month_offset>=12
	for i in 31:
		var day:=start+i
		if Time.get_date_dict_from_unix_time(day*86400).month!=header.month:break
		var slot:=(start+3)%7+i
		var rect:=Rect2((slot%7)*148,202+floori(slot/7.)*49,139,43)
		if day<today or day>today+365:
			_label(body,rect,str(i+1),17,MID,600,CENTER)
			continue
		var on:bool=exceptions.get(str(day),bool(week&(1<<(slot%7))))
		var b:=_button(body,rect,str(i+1)+("  *" if exceptions.has(str(day)) else ""),func():
			if exceptions.has(str(day)):exceptions.erase(str(day))
			else:exceptions[str(day)]=not on
			_draw_screen(),MINT if on else PALE)
		b.tooltip_text="Open" if on else "Closed"
		b.disabled=not state.owner
		if day==today:b.add_theme_stylebox_override("normal",UI.box(MINT if on else PALE,SEA,10,2))
	_label(body,Rect2(0,514,721,56),"Green   Open      /      Gray   Closed      /      *   Date override",18,MID,640)
	if state.owner:_button(body,Rect2(766,514,263,54),"Save schedule",func():_save_policy("schedule",{"week":week,"exceptions":exceptions,"today":today},"Opening days saved."),SEA,WHITE)
	else:_label(body,Rect2(781,514,248,54),"Open today" if state.opening.open else "Closed today",19,SEA,780,RIGHT)

func _equipment() -> void:
	var items:Array=state.get("equipment",[]).duplicate()
	items.sort_custom(func(a:Dictionary,b:Dictionary):return a.repairCents>b.repairCents)
	if not items:
		_label(body,Rect2(0,0,950,53),"No equipment placed.")
		return
	var selected_unit:Dictionary=items[0]
	_label(body,Rect2(0,0,400,39),"INSTALLED   ·   %d"%items.size(),16,MID,810)
	var list:=_scroll(Rect2(0,53,389,522),359,items.size()*64)
	var scroll:=list.get_parent() as ScrollContainer
	for i in items.size():
		var item:Dictionary=items[i]
		if item.objectId==selected:
			selected_unit=item
			scroll.set_deferred("scroll_vertical",maxi(0,i*64-193))
		var row:=_button(list,Rect2(0,i*64,357,58),"",func():selected=item.objectId;_draw_screen(),MINT if item.objectId==selected or (i==0 and not selected) else PALE)
		row.name="Installed"+str(i)
		_label(row,Rect2(16,3,244,30),item.name,17,INK,800)
		var spot:="Rank %d  ·  Grid %d, %d"%[item.rank,item.x,item.y]
		if item.has("level"):spot="Floor %d  ·  "%(int(item.level)+1)+spot
		_label(row,Rect2(16,28,239,25),spot,15,MID,620)
		_label(row,Rect2(250,4,91,49),"%d%% wear"%item.wear,15,RED if item.repairCents else MID,720,RIGHT)
	var unit:=selected_unit
	var info:=_panel(body,Rect2(409,0,620,153),PALE)
	_label(info,Rect2(21,10,573,38),unit.name,24,INK,830)
	_label(info,Rect2(21,49,578,37),"Rank %d    ·    Form %d    ·    Function %d    ·    %d%% wear"%[unit.rank,unit.form,unit.function,unit.wear],18,MID,650)
	_label(info,Rect2(21,89,261,49),"Repair due" if unit.repairCents else "In service",18,RED if unit.repairCents else SEA)
	if not _allowed("equipment"):
		_label(body,Rect2(418,192,590,52),"View only. The owner can grant equipment access.",19,MID,620)
		return
	if unit.repairCents:
		_action(info,Rect2(286,90,310,46),"Repair",unit.repairCents,"repair",{"objectId":unit.objectId})
	_label(body,Rect2(413,164,611,39),"AVAILABLE UPGRADES",16,MID,810)
	if state.wages.locked:_notice("During service, upgrades must fit the current footprint. Equipment must be idle.")
	if not unit.upgrades:
		_label(body,Rect2(417,213,600,50),"No upgrades available for this item.",19,MID,640)
		return
	var offers:=_scroll(Rect2(409,213,620,366),586,unit.upgrades.size()*156)
	for i in unit.upgrades.size():
		var offer:Dictionary=unit.upgrades[i]
		var tile:=_panel(offers,Rect2(0,i*156,591,147),Color("eef6f8"))
		var title:="Rank %d   ·   %s   ·   %d × %d"%[offer.rank,str(offer.rarity).capitalize(),offer.width,offer.height]
		_label(tile,Rect2(16,9,561,34),title,20,INK,830)
		var lines:Array=offer.bonuses.duplicate()
		if offer.capacity:lines.push_front(offer.capacity)
		var desc:=_label(tile,Rect2(16,40,553,48),"    ·    ".join(lines),16,MID,650)
		desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		desc.tooltip_text=desc.text
		_label(tile,Rect2(16,93,243,42),_money(offer.upkeepCents)+" / month",17)
		_action(tile,Rect2(264,92,311,44),"Upgrade",offer.costCents,"upgrade",{"objectId":unit.objectId,"rank":offer.rank,"offerId":offer.offerId})

func _action(parent:Control,rect:Rect2,label:String,cost:int,action:String,args:Dictionary) -> void:
	var text:=label+"   ·   "+(_money(cost) if cost else "Use reward")
	var b:=_button(parent,rect,text,func():pass,SEA,WHITE,17)
	b.disabled=cost>state.summary.treasuryCents
	if b.disabled:b.tooltip_text="Insufficient treasury funds."
	b.pressed.connect(func():
		if pending.get("button")==b:
			pending.clear()
			b.text=text
			_request(action,args,"Equipment updated.")
			return
		if pending.has("button"):pending.button.text=pending.text
		pending={"button":b,"text":text}
		b.text="Confirm   ·   "+(_money(cost) if cost else "Use reward"))

func _menu() -> void:
	if busy:return
	busy=true
	game.api.get_json("/v1/restaurants/"+house+"/menu",func(ok:bool,data:Dictionary,code:int):
		if not _valid():return
		if not ok:
			_error(data,code)
			return
		busy=false
		var book:=preload("res://scripts/menu_editor.gd").new()
		_embed(book)
		book.setup(game,house,data))

func _kitchen() -> void:
	if busy:return
	var stock:=preload("res://scripts/protein_orders.gd").new()
	_embed(stock)
	stock.setup(game,house)

func _catalogue() -> void:
	if busy:return
	var shop:=preload("res://scripts/office_terminal.gd").new()
	_embed(shop)
	shop.setup(game,house,not is_instance_valid(game.current_floor))

func _embed(editor:Control) -> void:
	# Existing full-screen editors expect to own the menu slot while open.
	# Restore this page on exit, including after kitchen stock inside a menu.
	suspended=true
	frame.hide()
	game.menu_window=editor
	add_child(editor)
	editor.tree_exiting.connect(func():
		if not is_inside_tree() or is_queued_for_deletion() or game.current_restaurant_id!=house:return
		if game.menu_window!=null and game.menu_window!=editor:return
		suspended=false
		game.menu_window=self
		if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=true
		frame.show()
		_request(),CONNECT_ONE_SHOT)

var bar_menu:=false
var bar_offset:=0
func _bar_section(show_menu:bool,offset:int) -> void:
	bar_menu=show_menu
	bar_offset=maxi(0,offset)
	_draw_screen()

func _stock_priority(item:Dictionary) -> int:
	var demand:Dictionary=item.get("demand",{})
	if demand.is_empty():return 3
	if demand.units and not item.incoming:return 0
	if demand.shortMl:return 1
	return 2

func _bar_stock(row:Control,item:Dictionary,edit:bool) -> void:
	var demand:Dictionary=item.get("demand",{})
	var affected:=not demand.is_empty()
	var shortfall:=int(demand.get("shortMl",0))
	var info:="%d / %d ml   ·   %d spare packs"%[item.available,item.unitMl,int(item.reserve/item.unitMl)]
	var units:=int(demand.get("units",0))
	if affected:
		var action:="Load at well" if not shortfall else "%d ml short"%shortfall
		var text_color:=RED if units else SEA
		_label(row,Rect2(16,3,263,31),item.label,19,INK,780)
		_label(row,Rect2(16,32,268,26),action,16,text_color,740)
		_label(row,Rect2(288,3,352,30),info,16,MID)
		var drinks:=", ".join(demand.labels)
		var count:="%d drink"%demand.count if demand.count==1 else "%d drinks"%demand.count
		var note:=_label(row,Rect2(288,32,352,27),count+"   ·   "+drinks,16,text_color)
		note.mouse_filter=Control.MOUSE_FILTER_STOP
		note.tooltip_text="%d ml needed for %s"%[demand.ml,drinks]
	else:
		_label(row,Rect2(16,2,270,60),item.label,19,INK,780)
		_label(row,Rect2(288,2,357,60),info,17,MID)
	if item.incoming:
		var shipment:="%d ml on the way"%int(item.incoming)
		if units:shipment+="   ·   Need %d more"%units
		_label(row,Rect2(649,2,352,60),shipment,17,RED if units else SEA,720,RIGHT)
		return
	var fill:=mini(units,12-int(item.reserve/item.unitMl))
	for n in [1,fill if fill>1 else 3]:
		var cost:int=int(item.cents)*n-int(item.get("creditCents",0))
		var suggested:bool=units>0 and n==fill
		var b:=_button(row,Rect2(657 if n==1 else 836,9,171,47),"+%d   ·   %s"%[n,_money(cost)],
			_request.bind("barStock",{"item":item.id,"count":n},"Ordered   ·   Arrives in one minute"),
			HONEY if suggested else SEA,INK if suggested else WHITE,17)
		b.disabled=not edit or state.summary.treasuryCents<cost or item.reserve+n*item.unitMl>12*item.unitMl
		b.tooltip_text="%d ml each"%item.unitMl
		if item.get("creditMl"):b.tooltip_text+="\nIncludes credit for %d ml already paid for."%item.creditMl
		if suggested:b.tooltip_text+="   ·   Covers waiting drinks" if n==units else "   ·   Fills reserve rack"

func _bar() -> void:
	if not state.get("bar"):return
	var source:Array=state.bar.menu if bar_menu else state.bar.stock.duplicate()
	if not bar_menu:
		source.sort_custom(func(a,b):
			var order:=_stock_priority(a)-_stock_priority(b)
			return a.id<b.id if order==0 else order<0)
	var edit:=_allowed("purchasing")
	var offset:=mini(bar_offset,maxi(0,source.size()-1))
	for n in 2:
		var on:=bar_menu==(n==1)
		_button(body,Rect2(n*201,0,190,50),["Stock","Drinks"][n],_bar_section.bind(n==1,0),SEA if on else PALE,WHITE if on else INK)
	_button(body,Rect2(813,0,100,50),"Previous",_bar_section.bind(bar_menu,offset-7),PALE,INK,16).disabled=offset==0
	_button(body,Rect2(922,0,100,50),"Next",_bar_section.bind(bar_menu,offset+7)).disabled=offset+7>=source.size()
	_label(body,Rect2(418,0,369,50),"%d–%d of %d"%[offset+1,mini(offset+7,source.size()),source.size()],18,MID,640,RIGHT)
	for i in mini(7,source.size()-offset):
		var item:Dictionary=source[i+offset]
		var row:=_panel(body,Rect2(0,70+i*72,1024,65),PALE if i%2==0 else WHITE,10)
		if not bar_menu:
			_bar_stock(row,item,edit)
			continue
		_label(row,Rect2(16,2,276,60),item.label,19,INK,780)
		var kind:String="Frozen" if item.frozen else "Bar"
		_label(row,Rect2(307,2,257,60),kind+("  ·  21+" if item.alcoholic else "  ·  Alcohol free"),17,MID)
		_label(row,Rect2(631,2,117,60),_money(item.priceCents),20,INK,780,CENTER)
		if item.primary or not edit:
			_label(row,Rect2(788,2,208,60),"Main menu" if item.primary else "On menu" if item.enabled else "Off menu",17,MID,680,RIGHT)
			continue
		for step in [-1,1]:
			var cost:int=int(item.priceCents)+step*50
			_button(row,Rect2(569 if step<0 else 754,10,50,45),"−" if step<0 else "+",
				_request.bind("barPrice",{"item":item.id,"priceCents":cost,"enabled":item.enabled},"Price saved"),WHITE).disabled=cost<0 or cost>6000
		_button(row,Rect2(824,9,183,47),"On menu" if item.enabled else "Off menu",
			_request.bind("barPrice",{"item":item.id,"priceCents":item.priceCents,"enabled":not item.enabled},"Menu saved"),MINT if item.enabled else HONEY)

func _orders() -> void:
	var choices:=[["chef","Kitchen stock","Proteins, produce, prep targets and incoming orders.","Order ingredients",_kitchen,true],
		["cart","Restaurant supplies","Cleaning tools, fleet vehicles, signs and displays.","Open catalogue",_catalogue,state.supplierAvailable]]
	if state.owner:choices.append(["server","Service menu","Menu items, prices, dressings and daily sales targets.","Edit menu",_menu,true])
	for i in choices.size():
		var row:Array=choices[i]
		var tile:=_panel(body,Rect2(0,142*i,1030,125),PALE)
		UI.mark(tile,row[0],25,38,46,SEA)
		_label(tile,Rect2(94,17,606,44),row[1],23,INK,840)
		_label(tile,Rect2(94,60,630,42),row[2] if row[5] else "Open this catalogue during a shift.",18,MID,620)
		_button(tile,Rect2(739,33,267,58),row[3],row[4],SEA,WHITE).disabled=not row[5]
	if not state.owner or not ledger.has("pos") or not state.supplierAvailable:return
	var pos:Dictionary=ledger.pos
	var action:String="buyTablets" if not pos.owned else "renewTablets" if not pos.tablets else "disableTablets" if pos.autoRenew else "enableTablets"
	var label:String="Buy   ·   "+_money(pos.priceCents) if not pos.owned else "Renew   ·   "+_money(pos.monthlyCents) if not pos.tablets else "Stop auto-renewal" if pos.autoRenew else "Enable auto-renewal"
	var terms:String=_money(pos.monthlyCents)+" monthly   ·   First month included with purchase."
	if pos.tablets:terms=_money(pos.monthlyCents)+" monthly   ·   "+("Renews " if pos.autoRenew else "Ends ")+str(pos.renewalDate)
	elif pos.owned:terms="Subscription inactive. Renew to restore tableside ordering."
	var tile:=_panel(body,Rect2(0,426,1030,125),PALE)
	UI.mark(tile,"sliders",25,38,46,SEA)
	_label(tile,Rect2(94,17,603,44),"Handheld POS",23,INK,840)
	_label(tile,Rect2(94,60,633,42),terms,18,MID,620)
	_button(tile,Rect2(739,33,267,58),label,_supplier.bind(action),INK,WHITE)

func _supplier(action:="view",extra:={}) -> void:
	if busy:return
	busy=true
	var payload:={"restaurantId":house,"action":action,"initialSetup":not is_instance_valid(game.current_floor)}
	payload.merge(extra)
	game.api.post_json(SUPPLIER,payload,func(ok:bool,data:Dictionary,code:int):
		if not _valid():return
		if not ok:
			_error(data,code)
			return
		busy=false
		ledger=data
		state.summary.treasuryCents=ledger.cash
		shipment_tick=Time.get_ticks_msec()
		_draw_screen()
		if action!="view":_notice("Delivery sent." if action=="send" else "Delivery paid." if action=="collect" else "Handheld POS settings saved."))

func _deliveries() -> void:
	if not ledger:
		_notice("Checking vehicle and dispatch…")
		return
	var fleet:Dictionary={}
	for item in ledger.items:
		if item.bay=="fleet":fleet=item
	if fleet.is_empty():
		_label(body,Rect2(0,36,1030,57),"No delivery vehicle in service.",24)
		_label(body,Rect2(0,94,1030,52),"Select a fleet vehicle in the restaurant supply catalogue.",19,MID)
		if _allowed("purchasing"):_button(body,Rect2(0,178,350,56),"Open supply catalogue",_catalogue,SEA,WHITE)
		return
	if not catalog:
		for group in JSON.parse_string(FileAccess.get_file_as_string("res://runtime3d/data/supply.json")).items:
			if group.bay=="fleet":
				for variant in group.variants:catalog[variant.key]={"name":group.name,"power":variant.stats.function}
	var vehicle:Dictionary=catalog.get(fleet.sku,{"name":"Fleet vehicle","power":0})
	var order:Variant=ledger.get("order")
	var away:bool=order is Dictionary and order.get("vehicle")!=null
	var tile:=_panel(body,Rect2(0,0,1030,119),MINT if away else PALE)
	UI.mark(tile,"car",25,31,55,SEA)
	_label(tile,Rect2(107,16,538,48),vehicle.name,24,INK,830)
	_label(tile,Rect2(107,62,552,37),"Function %d    ·    %s"%[vehicle.power,"On delivery" if away else "Available"],18,MID)
	if away:
		return_clock=_label(tile,Rect2(550,10,453,41),"",20,INK,780,RIGHT)
		collect=_button(tile,Rect2(719,58,285,46),"Collect   ·   "+_money(order.payoutCents),_supplier.bind("collect"),SEA,WHITE)
		_update_clock()
	elif _allowed("purchasing"):_button(tile,Rect2(715,31,285,56),"Change vehicle",_catalogue,INK,WHITE)
	_label(body,Rect2(0,142,1030,48),"Delivery routes",25,INK,830)
	for i in ledger.routes.size():
		var route:Dictionary=ledger.routes[i]
		var y:int=201+i*89
		var seconds:=roundi(route.seconds*(105-vehicle.power*5)/100.)
		UI.block(body,Rect2(0,y,1030,1),PALE)
		_label(body,Rect2(3,y,285,81),route.name,20)
		_label(body,Rect2(313,y,220,81),"Function %d"%route.required,18,MID,610)
		_label(body,Rect2(501,y,130,81),"%d:%02d"%[floori(seconds/60.),seconds%60],18,MID)
		_label(body,Rect2(620,y,157,81),_money(route.payout),20,SEA,780,RIGHT)
		var active:bool=away and order.route==route.id
		var send:=_button(body,Rect2(806,y+16,223,50),"Dispatched" if active else "Send",_supplier.bind("send",{"route":route.id,"sku":fleet.sku}),MINT if active else PALE)
		send.disabled=away or vehicle.power<route.required

func _update_clock() -> void:
	var ms:=int(ledger.order.returnsAt)-int(ledger.now)-Time.get_ticks_msec()+shipment_tick
	var seconds:=maxi(0,ceili(ms/1000.))
	return_clock.text="Returns in %d:%02d"%[floori(seconds/60.),seconds%60] if seconds else "Ready to collect"
	collect.disabled=seconds>0 or busy

func _process(_delta:float) -> void:
	if suspended:return
	if page=="Deliveries" and is_instance_valid(collect) and collect.is_inside_tree():_update_clock()
	if not busy and not state.get("owner",false) and state.get("expiresAt")!=null and state.get("unlocked",false) and Time.get_ticks_msec()>check_at:
		check_at=Time.get_ticks_msec()+60000
		_request()
