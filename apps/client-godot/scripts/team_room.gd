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
var shop_button: Button
const ServiceClock=preload("res://scripts/regional_clock.gd")
var forecast: Label
var roles: Array

func setup(parent,house:="",initial:="server",owner:=false,duration:=1) -> void:
	ui=parent
	plain_house=house
	titleholder=owner
	role=initial
	roles=ui.data.character.training.roles
	var job=ui.data.get("employment")
	if not titleholder and plain_house and job and job.restaurantId==plain_house and job.get("promotion"):
		promotion=job.promotion
		hired_role=job.roleId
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
		# already has a job and must keep it, including the optional desk.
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
	role=suggested.role if suggested.get("house")==plain_house else "server"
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
	if plain_house or not crew.get("joined",false) or pending or leaving or saving_staff():return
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
		manual_duty=false
		titleholder=false
		returning_from_shop=false
		crew=data
		intro()
		return
	if crew==data:return
	if returning_from_shop:manual_duty=true
	if data.ready or not manual_duty:role=data.seat
	returning_from_shop=false
	crew=data
	titleholder=crew.leader
	if crew.house:staff_policy=crew.house.get("staffing",{})
	draw_team()

func clear() -> void:
	if is_instance_valid(roster):
		panel.remove_child(roster)
		roster.queue_free()
	roster=Control.new()
	panel.add_child(roster)
	roster.size=panel.size
	roster.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hours.hide()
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
	choose_duty(700,105,titleholder)
	var left=ui.panel(roster,Rect2(43,112,630,496),PALE,36)
	ui.label(left,Rect2(37,24,555,60),ui.data.character.training.classLabel,28,BLUE,820)
	if titleholder:
		paragraph(left,37,94,541,"You keep the menu, stock and seating controls on any job.")
		staffing(left,Rect2(37,183,217,54),plain_house)
		if staff_policy:
			var description: String="NPCs cover unfilled jobs." if staff_policy.enabled else "Players handle all stations."
			var caption=ui.label(left,Rect2(270,177,327,67),description+"\n"+("Set for this shift." if staff_policy.locked else "Saved for future shifts."),17,BLUE,720)
			caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	elif promotion:
		var current: String="—" if promotion.quality==null else "%.1f%%"%promotion.quality
		ui.label(left,Rect2(37,89,554,39),"Promoted   ·   Choose any job" if promotion.unlocked else "Hired as "+role_name(hired_role),22,GREEN,810)
		ui.label(left,Rect2(37,136,552,41),"%d / %d job XP    ·    %s / %d%% quality"%[promotion.xp,promotion.requiredXp,current,promotion.requiredQuality],19,BLUE,760)
		var note=ui.label(left,Rect2(37,180,545,68),"Meet both goals here to unlock other jobs. Quality averages your last 10 tickets as "+role_name(hired_role)+"." if not promotion.unlocked else "Your promotion lets you change jobs for each shift at this restaurant.",17,MID,620)
		note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	else:
		paragraph(left,37,107,541,"Your class reflects your skills. Choose a job for this shift. You can still cover other stations, and cross-training reduces the score penalty for doing so.")
	forecast=ui.label(left,Rect2(37,259,554,133),"",18,GREEN,760)
	refresh_forecast()
	hours.visible=titleholder
	if titleholder:
		prep_note=ui.label(roster,Rect2(710,566,588,72),"",17,GREEN,690)
		prep_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_prep_notice(hours.value)
	if titleholder:menu_button=ui.button(left,Rect2(37,410,228,55),"Edit menu",ui.game.open_menu.bind(plain_house),TEAL,BLUE,18)
	if ui.game.can_open_work_shop():shop_button=ui.button(left,Rect2(286 if titleholder else 37,410,228,55),"Gear shop",open_shop,ORANGE,BLUE,18)
	open_button=ui.button(roster,Rect2(921,30,320,58),"Clock in as "+role_name(role) if titleholder else "Clock in",clock_in,LIME,BLUE,19)

func _prep_notice(value: float) -> void:
	if not is_instance_valid(prep_note):return
	if hours.visible and int(value)>1:
		prep_note.text="5 min prep   ·   Choose a 1-hour shift to train without guests."
	else:
		prep_note.text="5 min prep   ·   Monthly training requires a 1-hour shift."
	prep_note.tooltip_text="Staff clock in during prep. After five minutes guests can enter unless the owner or manager reserves the hour for training."
	prep_note.mouse_filter=MOUSE_FILTER_STOP

func open_shop() -> void:
	if pending or leaving or saving_staff():return
	ui.game.open_work_shop({"house":plain_house,"role":role,"owner":titleholder,"hours":int(hours.value)})

func draw_team() -> void:
	clear()
	var house=crew.house
	var act: bool=house!=null and house.shiftId!=null
	if crew.leader:
		var invite=ui.button(roster,Rect2(377,31,336,54),"Invite   "+crew.invite,copy_code,PALE,BLUE,18)
		invite.tooltip_text="Copy your crew code"
	var left=ui.panel(roster,Rect2(43,106,648,527),PALE,32)
	ui.label(left,Rect2(24,10,432,53),house.name if house else "Choosing a property",24,BLUE,820)
	if house and crew.leader:menu_button=ui.button(left,Rect2(466,11,162,49),"Edit menu",ui.game.open_menu.bind(house.id),TEAL,BLUE,17)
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
	ui.label(left,Rect2(28,422,388,32),"%d ready or working    ·    ★ Owner"%count,16,GREEN,730)
	if house:
		staffing(left,Rect2(425,419,197,36),house.id)
		forecast=ui.label(left,Rect2(28,450,595,72),"",16,BLUE,690)
		refresh_forecast()
	choose_duty(710,103,true)
	if not house:
		if crew.leader:open_button=ui.button(roster,Rect2(895,32,336,54),"Choose property",ui.game.navigate_to.bind(ui.game.show_found_restaurant),ORANGE)
		feedback.text="Your group is together. Once the owner buys a property, each teammate can take a seat."
	elif crew.ready:
		if crew.leader or act:
			hours.visible=crew.leader and not act
			open_button=ui.button(roster,Rect2(918,32,324,54),"Clock in" if act else "Start prep",clock_in,LIME,BLUE,19)
		else:ui.label(roster,Rect2(863,30,389,54),"Waiting for the owner to start prep",18,GREEN,750)
		ready_button=ui.button(roster,Rect2(720,568,588,58),"Change duty",post.bind("unready"),ORANGE)
		feedback.text="Seats are held for ten minutes. Clock in as soon as prep starts."
	else:
		ready_button=ui.button(roster,Rect2(720,568,588,58),"Ready as "+role_name(role),ready,LIME,BLUE,20)
		feedback.text="Ready reserves your seat and accepts a job here. Only the owner pays the loan. Missing crew never block opening."
	if crew.leader:
		feedback.text="You keep the menu, stock and seating controls on every job. "+("Your seat is held for 10 minutes." if crew.ready else "Choose a job for this shift." if house else "Choose a property to get started.")
	if house and not staff_policy.get("enabled",true):
		feedback.text="NPC staff are off. Players cover every station."+(" You keep your owner controls." if titleholder else "")
	if house and not act:
		prep_note=ui.label(roster,Rect2(720,630,588,26),"",16,GREEN,690)
		_prep_notice(hours.value)
	ui.button(roster,Rect2(1059,667,262,48),("Confirm" if leaving else ("Disband crew" if crew.leader else "Leave crew")),leave,PALE,RED,17)
	feedback.size.x=965
	if not leaving and ui.game.can_open_work_shop():
		shop_button=ui.button(roster,Rect2(860,667,180,48),"Gear shop",open_shop,ORANGE,BLUE,17)
		feedback.size.x=791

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
			forecast.text=ServiceClock.headline(service)+"\n"+ServiceClock.forecast(service)
			forecast.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			forecast.tooltip_text=ServiceClock.details(service)
			forecast.mouse_filter=Control.MOUSE_FILTER_STOP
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

func choose_duty(x: int,y: int,desk: bool) -> void:
	var i:=0
	duty_buttons.clear()
	var bonus: String="+10% character XP for completing "+role_name(role)+" tasks"
	if role=="owner":bonus="Business desk   ·   Cover stations as needed"
	duty_bonus=ui.label(roster,Rect2(x+10,y-10,588,35),bonus,18,GREEN,780,HORIZONTAL_ALIGNMENT_CENTER)
	duty_bonus.tooltip_text="Your clock-in job sets the bonus. Covering other stations still earns regular XP."
	duty_bonus.mouse_filter=Control.MOUSE_FILTER_STOP
	for r in roles:
		if r.id=="owner" and not desk:continue
		var text: String=r.label+("     ·     "+str(r.branch) if r.branch else "")
		var b=ui.button(roster,Rect2(x+10,y+30+i*61,588,53),text,choose.bind(r.id),TEAL if r.id==role else PALE,BLUE,18)
		b.tooltip_text="Clock in as "+r.label+" to earn 10% more character XP on this job’s tasks."
		if r.id=="owner":b.tooltip_text="Cover the business desk. Financial control stays with the restaurant owner on any job."
		elif r.cover>0:b.tooltip_text+="\nCovering this station from another job costs %d quality points."%r.cover
		if promotion and not promotion.unlocked and r.id!=hired_role:
			b.disabled=true
			b.tooltip_text="Earn a promotion here to change jobs."
			b.add_theme_color_override("font_disabled_color",MID)
		duty_buttons[r.id]=b
		i+=1

func choose(id: String) -> void:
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
	pending=true
	var id: String=plain_house if plain_house else crew.house.id
	var duty:=role
	ui.game.api.post_json("/v1/restaurants/%s/shifts"%id,{"hours":int(hours.value)},func(ok: bool,data: Dictionary,_status: int):
		pending=false
		if ok:ui.game.join_shift(data.id,"employee",duty)
		else:feedback.text=data.error.message)
