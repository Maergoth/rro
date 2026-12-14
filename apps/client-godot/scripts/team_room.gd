extends Control

const BLUE=Color("114565")
const MID=Color("466d81")
const GREEN=Color("007e75")
const LIME=Color("beef69")
const WHITE=Color("fbfeff")
const PALE=Color("eaf6fa")
const TEAL=Color("bdeede")
const ORANGE=Color("ffe4a3")
const RED=Color("a33d35")
const UI=preload("res://scripts/atlas_ui.gd")
var ui
var panel: Panel
var roster: Control
var crew: Dictionary={}
var feedback: Label
var hours: SpinBox
var prep_note: Label
var code: LineEdit
var role:="server"
var waiting:=false
var pending:=false
var elapsed:=0.
var create_button: Button
var ready_button: Button
var open_button: Button
var menu_button: Button
var leaving:=false
var duty_buttons: Dictionary={}
var duty_bonus: Label
var plain_house: String=""
var titleholder:=false
var returning_from_shop:=false
var manual_duty:=false
var promotion: Dictionary={}
var hired_role:=""
var staff_policy: Dictionary={}
var staff_button
var wage_house:=""
var wage_policy: Dictionary={}
var wage_labels: Dictionary={}
var pay_timing: Label
var wage_request:=0
var wage_loading:=false
var wage_button: Button
var wage_editor
var shop_button: Button
const ServiceClock=preload("res://scripts/regional_clock.gd")
var forecast: Label
var traffic_text: Dictionary={}
var change_line: Label
const WINDOWS=[["breakfast","Breakfast","07:00 – 10:00"],["lunch","Lunch","11:00 – 14:00"],["dinner","Dinner","17:00 – 20:00"]]
var roles: Array

func _owns(house:String) -> bool:
	return ui.data.get("ownedRestaurants",[]).any(func(entry):return entry.id==house)

func _job(id:String) -> String:
	if roles.any(func(r):return r.id==id):return id
	var current:String=ui.data.character.get("activeRoleId","server")
	return current if roles.any(func(r):return r.id==current) else "server"

func setup(parent,house:="",initial:="server",duration:=1) -> void:
	ui=parent
	plain_house=house
	titleholder=_owns(house)
	roles=ui.data.character.training.roles.filter(func(r):return r.id!="owner")
	role=_job(initial)
	var job=ui.data.get("employment")
	if not titleholder and plain_house and job and job.restaurantId==plain_house and job.get("promotion"):
		promotion=job.promotion
		hired_role=_job(job.roleId)
		if not promotion.unlocked:role=hired_role
	panel=ui.panel(self,Rect2(113,79,1374,742),WHITE,49,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(panel,Rect2(47,21,768,68),"Group up" if not house else "Choose your duty",37,BLUE,860)
	ui.button(panel,Rect2(1277,28,54,54),"",close,PALE,BLUE,17,"close")
	feedback=ui.label(panel,Rect2(46,657,1260,62),"",18,MID,660)
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hours=SpinBox.new()
	hours.min_value=1
	hours.max_value=24
	hours.value=duration
	hours.suffix="h"
	panel.add_child(hours)
	hours.position=Vector2(795,36)
	hours.size=Vector2(106,47)
	hours.value_changed.connect(_prep_notice)
	hours.hide()
	if not plain_house:
		refresh()
	elif titleholder and not initial:
		# Use the same suggested seat as Group up. An explicit shop return
		# already has a job and must keep it.
		feedback.text="Checking available stations…"
		ui.game.api.get_json("/v1/crew",_owner_stations)
	else:
		draw_solo()
		if titleholder:
			ui.game.api.get_json("/v1/restaurants/%s/npc-staff"%plain_house,func(ok: bool,data: Dictionary,_status: int):
				if ok:
					staff_policy=data
					draw_solo())

func _owner_stations(ok: bool,data: Dictionary,_status: int) -> void:
	var suggested: Dictionary=data.get("ownerDuty",{}) if ok else {}
	role=_job(suggested.role if suggested.get("house")==plain_house else "")
	staff_policy=data.get("ownerStaff",{})
	draw_solo()

func saving_staff() -> bool:
	return is_instance_valid(staff_button) and staff_button.pending

func staffing(parent,area: Rect2,house: String) -> void:
	staff_button=preload("res://scripts/npc_staff_switch.gd").new()
	parent.add_child(staff_button)
	staff_button.position=area.position
	staff_button.size=area.size
	staff_button.configure(ui.game,house,staff_policy,titleholder)
	staff_button.saved.connect(func(settings: Dictionary):
		staff_policy=settings
		if plain_house:draw_solo()
		else:
			crew.house.staffing=settings
			draw_team())

func close() -> void:
	if not plain_house:ui.game.load_bootstrap()
	else:ui.dismiss()

func _process(delta: float) -> void:
	if plain_house or not crew.get("joined",false) or pending or leaving or saving_staff() or is_instance_valid(wage_editor):return
	elapsed+=delta
	if elapsed>2.5:refresh()

func refresh() -> void:
	elapsed=0.
	pending=true
	ui.game.api.get_json("/v1/crew",response)

func post(action: String,payload: Dictionary={}) -> void:
	if pending or saving_staff():return
	pending=true
	payload.action=action
	ui.game.api.post_json("/v1/crew",payload,response)

func response(ok: bool,data: Dictionary,_status: int) -> void:
	pending=false
	elapsed=0.
	if not ok:
		feedback.text=data.get("error",{}).get("message","Could not update your crew.")
		return
	if not data.joined:
		wage_house=""
		wage_policy={}
		manual_duty=false
		titleholder=false
		returning_from_shop=false
		crew=data
		intro()
		return
	if crew==data:return
	if returning_from_shop:manual_duty=true
	if data.ready or not manual_duty:role=_job(data.seat)
	returning_from_shop=false
	crew=data
	titleholder=crew.house!=null and _owns(crew.house.id)
	if crew.house:staff_policy=crew.house.get("staffing",{})
	draw_team()

func clear() -> void:
	if is_instance_valid(roster):
		panel.remove_child(roster)
		roster.queue_free()
	open_button=null
	wage_button=null
	pay_timing=null
	wage_labels.clear()
	roster=Control.new()
	panel.add_child(roster)
	roster.size=panel.size
	roster.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hours.hide()
	traffic_text.clear()
	change_line=null
	prep_note=null
	feedback.text=""

func intro() -> void:
	clear()
	var left=ui.panel(roster,Rect2(44,118,626,500),Color("e0f8f3"),33)
	ui.mark(left,38,34,76,"owner",LIME,BLUE)
	ui.label(left,Rect2(37,127,550,58),"Start a restaurant together",32,BLUE,850)
	paragraph(left,37,197,543,"Create the crew and share your code. Choose a property when you're ready. You alone own the business, sign the loan and set opening days.")
	create_button=ui.button(left,Rect2(38,385,550,68),"Create crew",post.bind("create"),LIME,BLUE,22)
	var right=ui.panel(roster,Rect2(692,118,635,500),PALE,33)
	ui.mark(right,38,34,76,"player",TEAL,BLUE)
	ui.label(right,Rect2(37,127,550,58),"Join friends",32,BLUE,850)
	paragraph(right,37,193,544,"Enter the owner's code in the same world. You keep your own money, skills and gear.")
	code=LineEdit.new()
	right.add_child(code)
	code.position=Vector2(38,294)
	code.size=Vector2(554,61)
	code.placeholder_text="10-character invite code"
	code.alignment=HORIZONTAL_ALIGNMENT_CENTER
	code.max_length=10
	code.add_theme_font_size_override("font_size",24)
	ui.button(right,Rect2(38,385,554,68),"Join crew",func():post("join",{"invite":code.text}),TEAL,BLUE,22)
	feedback.text="Five friends can start together. NPCs cover any missing duties. A crew can have up to ten people."

func paragraph(parent,x: int,y: int,w: int,value: String) -> void:
	var t=ui.label(parent,Rect2(x,y,w,151),value,21,MID,590)
	t.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	t.vertical_alignment=VERTICAL_ALIGNMENT_TOP

func draw_solo() -> void:
	clear()
	choose_duty(700,105)
	var left=ui.panel(roster,Rect2(43,112,630,496),PALE,36)
	var venue: String=""
	if ui.data.employment and ui.data.employment.restaurantId==plain_house:venue=ui.data.employment.restaurantName
	for house in ui.data.ownedRestaurants:
		if house.id==plain_house:venue=house.name
	ui.label(left,Rect2(31,13,568,45),venue+("   ·   Owner" if titleholder else ""),25,BLUE,830)
	var now=ui.panel(left,Rect2(24,67,582,105),BLUE,24)
	forecast=ui.label(now,Rect2(21,10,539,46),"",25,WHITE,830)
	change_line=ui.label(now,Rect2(22,54,535,37),"",17,TEAL,680)
	for i in WINDOWS.size():
		var item: Array=WINDOWS[i]
		var y:=187+46*i
		ui.label(left,Rect2(37,y,159,40),item[1],19,BLUE,800)
		ui.label(left,Rect2(211,y,173,40),item[2],17,MID,650)
		traffic_text[item[0]]=ui.label(left,Rect2(398,y,190,40),"",18,GREEN,790,HORIZONTAL_ALIGNMENT_RIGHT)
	if titleholder:
		staffing(left,Rect2(31,338,273,50),plain_house)
		menu_button=ui.button(left,Rect2(316,338,282,50),"Edit menu",ui.game.open_menu.bind(plain_house),TEAL,BLUE,18)
	else:
		var hired: String="Hired as "+role_name(hired_role) if promotion and not promotion.unlocked else "Choose a job for this shift"
		ui.label(left,Rect2(36,341,545,49),hired,20,GREEN,790)
	refresh_forecast()
	hours.hide()
	if titleholder:
		prep_note=ui.label(roster,Rect2(710,566,588,72),"",17,GREEN,690)
		prep_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_prep_notice(hours.value)
	ui.button(left,Rect2(31,406,273,58),"Service Standards",ui.game.show_service_standards,WHITE,BLUE,18)
	if ui.game.can_open_work_shop():shop_button=ui.button(left,Rect2(316,406,282,58),"Shop",open_shop,ORANGE,BLUE,18)
	open_button=ui.button(roster,Rect2(921,30,320,58),"Clock in as "+role_name(role) if titleholder else "Clock in",clock_in,LIME,BLUE,19)
	show_wages(plain_house)

func _prep_notice(_value: float) -> void:
	if is_instance_valid(prep_note):prep_note.text="5 minutes to prep before guests enter."

func open_shop() -> void:
	if pending or leaving or saving_staff():return
	ui.game.open_work_shop({"house":plain_house,"role":role,"hours":int(hours.value)})

func draw_team() -> void:
	clear()
	var house=crew.house
	var act: bool=house!=null and house.shiftId!=null
	if crew.leader:
		var invite=ui.button(roster,Rect2(377,31,336,54),"Invite   "+crew.invite,copy_code,PALE,BLUE,18)
		invite.tooltip_text="Copy your crew code"
	var left=ui.panel(roster,Rect2(43,106,648,527),PALE,32)
	ui.label(left,Rect2(24,10,432,53),house.name if house else "Choosing a property",24,BLUE,820)
	if titleholder:menu_button=ui.button(left,Rect2(466,11,162,49),"Edit menu",ui.game.open_menu.bind(house.id),TEAL,BLUE,17)
	var count:=0
	for i in crew.people.size():
		var m: Dictionary=crew.people[i]
		var y: int=65+36*i
		if m.ready:count+=1
		var state: String="Working" if m.working else "Ready" if m.ready else "Waiting"
		var person: String=m.name+("  ★" if m.leader else "")+("  (you)" if m.me else "")
		ui.label(left,Rect2(23,y,149,36),person,16,BLUE,780)
		ui.label(left,Rect2(177,y,212,36),m.classLabel,15,MID)
		ui.label(left,Rect2(394,y,133,36),role_name(role if m.me and not m.working else m.role),16,BLUE,740)
		ui.label(left,Rect2(532,y,107,36),state,15,GREEN if m.ready else MID,800)
	ui.label(left,Rect2(28,422,388,32),"%d ready or working    ·    ★ %s"%[count,"Owner" if house else "Crew leader"],16,GREEN,730)
	if house:
		staffing(left,Rect2(425,419,197,36),house.id)
		forecast=ui.label(left,Rect2(28,450,595,72),"",16,BLUE,690)
		refresh_forecast()
	choose_duty(710,103)
	if not house:
		if crew.leader:open_button=ui.button(roster,Rect2(895,32,336,54),"Choose property",ui.game.navigate_to.bind(ui.game.show_found_restaurant),ORANGE)
		feedback.text="Your group is together. Once the crew leader buys a property, each teammate can take a seat."
	elif crew.ready:
		if titleholder or act:
			hours.hide()
			open_button=ui.button(roster,Rect2(918,32,324,54),"Clock in" if act else "Start prep",clock_in,LIME,BLUE,19)
		else:ui.label(roster,Rect2(863,30,389,54),"Waiting for the owner to start prep",18,GREEN,750)
		ready_button=ui.button(roster,Rect2(720,568,588,58),"Change duty",post.bind("unready"),ORANGE)
		feedback.text="Seats are held for ten minutes. Clock in as soon as prep starts."
	else:
		ready_button=ui.button(roster,Rect2(720,568,588,58),"Ready as "+role_name(role),ready,LIME,BLUE,20)
		feedback.text="Ready reserves your seat and accepts a job here. Only the owner pays the loan. Missing crew never block opening."
	if titleholder:
		feedback.text="You own this restaurant. You keep its controls on every job. "+("Your seat is held for 10 minutes." if crew.ready else "Choose a job for this shift.")
	if house and not staff_policy.get("enabled",true):
		feedback.text="NPC staff are off. Players cover every station."+(" You keep your owner controls." if titleholder else "")
	if house and not act:
		prep_note=ui.label(roster,Rect2(720,630,588,26),"",16,GREEN,690)
		_prep_notice(hours.value)
	ui.button(roster,Rect2(1059,667,262,48),("Confirm" if leaving else ("Disband crew" if crew.leader else "Leave crew")),leave,PALE,RED,17)
	feedback.size.x=965
	if not leaving and ui.game.can_open_work_shop():
		shop_button=ui.button(roster,Rect2(860,667,180,48),"Shop",open_shop,ORANGE,BLUE,17)
		feedback.size.x=791
	if house:show_wages(house.id,not wage_policy.is_empty() and act!=wage_policy.locked)

func refresh_forecast() -> void:
	if not is_instance_valid(forecast):return
	var zone: String=ui.data.character.homeRegionId if ui.data.character.homeRegionId else ""
	if plain_house:
		for house in ui.data.ownedRestaurants:
			if house.id==plain_house:zone=house.regionId
		if ui.data.employment and ui.data.employment.restaurantId==plain_house:zone=ui.data.employment.regionId
	elif crew.get("house"):zone=crew.house.regionId
	for country in ui.data.world.countries:
		for region in country.regions:
			if region.id!=zone:continue
			var service: Dictionary=region.get("service",{})
			var venue_id: String=plain_house if plain_house else crew.house.id
			var pace: Dictionary={}
			for site in region.get("sites",[]):
				if site.id==venue_id:
					pace=site.location.get("pace",{})
					break
			var period: String=service.get("period","off")
			var status: String=pace.get(period,"Busy") if service.get("rush",false) else "Quiet"
			forecast.text=ServiceClock.headline(service)+"   ·   "+status
			var change:=ServiceClock.forecast(service)
			if is_instance_valid(change_line):
				change_line.text=change
				for key in traffic_text:
					traffic_text[key].text=pace.get(key,"Busy")
					traffic_text[key].add_theme_color_override("font_color",GREEN if pace.get(key)=="Busiest" else MID)
			else:
				forecast.text+="\n"+change
			return

func leave() -> void:
	if not leaving:
		leaving=true
		draw_team()
		feedback.text="This removes the group invitation and reservations. Your property and any accepted jobs stay in place. Close to cancel."
	else:
		leaving=false
		post("leave",{"confirm":true})

func copy_code() -> void:
	DisplayServer.clipboard_set(crew.invite)
	feedback.text="Crew code copied. Share it only with the friends you want in your group."

func ready() -> void:
	post("ready",{"roleId":role,"house":crew.house.id})

func role_name(id: String) -> String:
	for entry in roles:
		if entry.id==id:return entry.label
	return id.capitalize()

func choose_duty(x: int,y: int) -> void:
	var i:=0
	duty_buttons.clear()
	var paid: bool=not plain_house.is_empty() or crew.get("house")!=null
	var bonus: String="+10% character XP on "+role_name(role)+" tasks"
	duty_bonus=ui.label(roster,Rect2(x+19,y,408 if paid else 570,35),bonus,17,GREEN,780,HORIZONTAL_ALIGNMENT_LEFT if paid else HORIZONTAL_ALIGNMENT_CENTER)
	duty_bonus.tooltip_text="Your clock-in job sets the bonus. Covering other stations still earns regular XP."
	duty_bonus.mouse_filter=Control.MOUSE_FILTER_STOP
	if paid:
		wage_button=ui.button(roster,Rect2(x+433,y-2,165,36),"",wage_options,TEAL,BLUE,16)
		wage_button.add_theme_color_override("font_disabled_color",MID)
		pay_timing=ui.label(roster,Rect2(x+400,y,175,35),"Paid at clock-out",16,MID,700,HORIZONTAL_ALIGNMENT_RIGHT)
	for r in roles:
		var name_text: String=r.label+("   ·   "+str(r.branch) if r.branch else "")
		var b=ui.button(roster,Rect2(x+10,y+46+i*68,588,60),"",choose.bind(r.id),TEAL if r.id==role else PALE,BLUE,18)
		b.name="Duty_"+r.id
		b.tooltip_text="Clock in as "+r.label+" to earn 10% more character XP on this job’s tasks."
		if promotion and not promotion.unlocked and r.id!=hired_role:
			b.disabled=true
			b.tooltip_text=""
		UI.mark(b,r.id,22,17,27,MID if b.disabled else GREEN)
		ui.label(b,Rect2(65,0,327 if paid else 490,61),name_text,18,MID if b.disabled else BLUE,760)
		if paid:
			wage_labels[r.id]=ui.label(b,Rect2(392,0,172,61),"",18,MID if b.disabled else GREEN,790,HORIZONTAL_ALIGNMENT_RIGHT)
		duty_buttons[r.id]=b
		i+=1

func show_wages(house: String,force:=false) -> void:
	if house!=wage_house or force:
		wage_house=house
		wage_request+=1
		wage_policy={}
		wage_loading=true
		ui.game.api.get_json("/v1/restaurants/%s/wages"%house,wages_received.bind(house,wage_request))
	update_wages()

func wages_received(ok: bool,data: Dictionary,_status: int,house: String,request: int) -> void:
	if not is_inside_tree() or house!=wage_house or request!=wage_request:return
	wage_loading=false
	wage_policy=data if ok else {}
	if not ok:feedback.text=data.get("error",{}).get("message","Could not load wages.")
	update_wages()

func update_wages() -> void:
	if not is_instance_valid(wage_button):return
	var rates: Dictionary=wage_policy.get("rates",{})
	for id in wage_labels:
		var label: Label=wage_labels[id]
		label.text=ui.money(rates[id])+"/hr"+(" + tips" if id=="server" else "") if rates.has(id) else "…"
	if is_instance_valid(open_button):open_button.disabled=not rates.has(role)
	var locked: bool=wage_policy.get("locked",false)
	wage_button.visible=titleholder or (not wage_loading and not rates)
	pay_timing.visible=not wage_button.visible
	wage_button.disabled=wage_loading or locked or (not rates.is_empty() and not wage_policy.get("canEdit",false))
	wage_button.text="Loading…" if wage_loading else "Retry wages" if not rates else "Wages locked" if locked else "Edit wages"
	wage_button.tooltip_text="Wages stay fixed until this shift ends." if locked else ""

func wage_options() -> void:
	if pending or saving_staff() or wage_loading or is_instance_valid(wage_editor):return
	if wage_policy.is_empty():
		feedback.text=""
		show_wages(wage_house,true)
		return
	if not titleholder or not wage_policy.canEdit or wage_policy.locked:return
	panel.hide()
	wage_editor=preload("res://scripts/wage_editor.gd").new()
	UI.place(self,wage_editor,Rect2(0,0,1600,900))
	wage_editor.setup(ui,wage_house,wage_policy,roles)
	wage_editor.closed.connect(func(settings: Dictionary):
		wage_editor=null
		panel.show()
		if settings:
			wage_policy=settings
			update_wages()
			feedback.text="Hourly wages saved."
		else:show_wages(wage_house,true))

func choose(id: String) -> void:
	if not duty_buttons.has(id):return
	if (pending and plain_house) or saving_staff():return
	if promotion and not promotion.unlocked and id!=hired_role:return
	if crew.get("ready",false):
		feedback.text="Press Change duty to release your held seat first."
		return
	role=id
	manual_duty=true
	if plain_house:draw_solo()
	else:draw_team()

func clock_in() -> void:
	if pending or saving_staff():return
	if not plain_house and not crew.ready:return
	if not wage_policy.get("rates",{}).has(role):return
	pending=true
	var id: String=plain_house if plain_house else crew.house.id
	var duty:=role
	var offered:=int(wage_policy.rates[duty])
	ui.game.api.post_json("/v1/restaurants/%s/shifts"%id,{"hours":1},func(ok: bool,data: Dictionary,_status: int):
		if not is_inside_tree() or id!=wage_house:return
		if ok:ui.game.join_shift(data.id,"employee",duty,2,offered,join_error)
		else:join_error(data))

func join_error(data: Dictionary) -> void:
	if not is_inside_tree():return
	pending=false
	feedback.text=data.get("error",{}).get("message","Could not clock in.")
	show_wages(wage_house,true)
