extends Node
## The same launcher runs in a parked car, on the street, at home and on shift.
const UI=preload("res://scripts/atlas_ui.gd")
const Tools=preload("res://scripts/phone_tools.gd")
const TEAL:=Color("75e5cb")
const WHITE:=Color("f5f8ff")
const PALE:=Color("bbcadf")
const NAVY:=Color("10192a")
const CARD:=Color("222f46")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const APPS:=["contacts","call","mail","messages","friends","finder","feed","camera","album","games","people"]
const FOLDERS:={
	"comms":["contacts","call","mail","messages","friends","finder"],
	"apps":["album","camera","calculator","notepad","store","web"],
	"utilities":["tow","options","support","main","quit"],
	"store":["gear","food","devices","homes","jobs"]}
const LABELS:={
	"home":"Home","comms":"Comms","contacts":"Contacts","call":"Call","mail":"Mail","messages":"Messages",
	"friends":"Friends","people":"Friends","finder":"Friend Finder","feed":"Social","games":"Games","restaurants":"Food",
	"apps":"Apps","album":"Photos","camera":"Camera","calculator":"Calculator","notepad":"Notepad","store":"Store",
	"web":"District Wiki","utilities":"Utilities","main":"Main menu","quit":"Desktop","options":"Options","support":"Support",
	"search":"Search","alarm":"Alarm","maps":"Maps","gear":"Clothes & gear","food":"Groceries","devices":"Devices",
	"homes":"Homes","jobs":"Jobs","forecast":"Weather","mailbox":"Mailbox","tow":"Tow"}
const MARKS:={
	"comms":"chat","contacts":"player","friends":"crew","people":"crew","feed":"earth","games":"play","restaurants":"server",
	"store":"cart","web":"earth","utilities":"sliders","main":"home","quit":"exit","options":"sliders","support":"info",
	"alarm":"clock","maps":"locate","gear":"hanger","food":"bag","devices":"mouse","homes":"home","jobs":"manager",
	"messages":"chat","finder":"player","apps":"bag","home":"home","tow":"car"}
const TINTS:=[Color("a5c4ff"),Color("92e1d5"),Color("ffd0a2"),Color("cdb7ff"),Color("fbb5cf")]
var host
var service
var comms
var basic:=false
var history:Array[String]=[]
var bar:Control
var dock:Control
var title:Label
var clock:Label
var connection:Label
var body:Control
var tools
var folder_grid:Control
var heading:Label
var home_widgets:Dictionary={}
var legacy:=false
var current:=""
var refresh_at:=0
var owner_menu

func setup(directory) -> void:
	host=directory
	service=host.game.phone_services
	comms=host.game.phone_comms
	service.bind_player()
	basic=host.phone.model=="basic"
	host.phone.rotated.connect(reflow)
	comms.changed.connect(update_widgets)
	service.changed.connect(update_widgets)
	_chrome()
	open_app("home")
	if not basic:service.weather(region())

func region() -> String:
	var city=host.game.get("city")
	if is_instance_valid(city):return city.region
	var trip=host.game.get("travel")
	if is_instance_valid(trip) and trip.region:return trip.region
	var world=host.game.get("current_floor")
	if is_instance_valid(world):
		var active:Dictionary=host.game.latest_snapshot
		var id:String=active.get("restaurant",{}).get("regionId","")
		if id:return id
	return host.game.bootstrap.character.homeRegionId

func _process(_dt:float) -> void:
	if refresh_at>Time.get_ticks_msec():return
	refresh_at=Time.get_ticks_msec()+1000
	if not host.phone.is_visible_in_tree():return
	if current in ["home","forecast"] and not basic:service.weather(region())
	if current in ["notepad","search","web"]:host.phone.refresh()

func _button(parent:Control,r:Rect2,key:String,fn:Callable,tint:=CARD,radius:=24) -> Button:
	var b:=UI.button(parent,r,"",fn)
	b.name=key.capitalize().replace(" ","")
	b.focus_mode=Control.FOCUS_NONE
	b.clip_text=true
	UI.skin(b,tint,Color.TRANSPARENT,tint.lightened(.10),radius)
	return b

func _chrome() -> void:
	UI.block(host.bounds,Rect2(0,0,1320,1320),Color("20251e") if basic else NAVY)
	bar=Control.new()
	host.bounds.add_child(bar)
	clock=UI.text(bar,Rect2(32,0,145,42),"",23,WHITE,810)
	connection=UI.text(bar,Rect2(),"",19,PALE,680,HORIZONTAL_ALIGNMENT_RIGHT)
	dock=Control.new()
	host.bounds.add_child(dock)
	var back_btn:=_button(dock,Rect2(22,4,106,58),"back",back,NAVY)
	UI.mark(back_btn,"left",31,8,42,WHITE)
	back_btn.tooltip_text="Back   ·   Esc"
	var home_btn:=_button(dock,Rect2(0,4,182,58),"home",open_app.bind("home"),NAVY)
	home_btn.tooltip_text="Home"
	var pill:=UI.block(home_btn,Rect2(22,26,138,7),WHITE)
	pill.name="GestureBar"
	var shut:=_button(dock,Rect2(0,4,110,58),"close",host.close,NAVY)
	UI.mark(shut,"close",38,12,34,PALE)
	shut.tooltip_text="Put away   ·   P"
	# Physical drag is captured by personal_phone before SubViewport input.
	var turn:=_button(dock,Rect2(0,0,112,68),"rotate",rotate,CARD,28)
	turn.tooltip_text="Drag or click to turn the phone"
	turn.draw.connect(_arrows.bind(turn))
	layout_chrome()

func _arrows(btn:Button) -> void:
	for angle in [0.,PI]:
		var center:=Vector2(56,34)
		btn.draw_arc(center,20,angle+.2,angle+2.48,28,TEAL,4,true)
		var tip:=center+Vector2.from_angle(angle+2.48)*20
		var radial:=Vector2.from_angle(angle+2.48)
		var arrow:=radial.orthogonal()
		btn.draw_colored_polygon(PackedVector2Array([tip-arrow*9,tip+arrow*5+radial*8,tip+arrow*5-radial*8]),TEAL)

func rotate() -> void:
	host.phone.set_wide(not host.phone.wide)

func layout_chrome() -> void:
	var dims:Vector2=host.bounds.size
	bar.size=Vector2(dims.x,42)
	connection.position=Vector2(dims.x-580,0)
	connection.size=Vector2(548,42)
	dock.position=Vector2(0,dims.y-70.)
	dock.size=Vector2(dims.x,70)
	dock.get_node("Home").position.x=dims.x*.5-91.
	dock.get_node("Close").position.x=dims.x-238.
	dock.get_node("Rotate").position.x=dims.x-122.

func _clear() -> void:
	if is_instance_valid(host.page):
		host.page.hide()
		host.page.queue_free()
	home_widgets.clear()
	tools=null
	body=null
	heading=null
	folder_grid=null
	title=null
	legacy=false

func shell() -> void:
	_clear()
	var tab:String=host.tab
	legacy=tab in ["jobs","food","devices"]
	var dark:bool=tab=="home" or FOLDERS.has(tab)
	host.page=Panel.new()
	host.page.name="Page_"+tab
	host.bounds.add_child(host.page)
	host.page.clip_contents=true
	var color:Color=(Color("262f21") if basic else NAVY) if dark else host.PAPER
	host.page.add_theme_stylebox_override("panel",UI.box(color,Color.TRANSPARENT,0))
	if tab!="home":
		title=UI.text(host.page,Rect2(30,0,620,80),LABELS.get(tab,tab.capitalize()),36,WHITE if dark else host.INK,840)
	host.notice=UI.text(host.page,Rect2(),"",19,PALE if dark else host.RUST,720,CENTER)
	host.notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_layout_page()
	host.phone.refresh()

func _layout_page() -> void:
	var space:Vector2=host.bounds.size-Vector2(0,112)
	var page:Control=host.page
	if legacy:
		var k:=minf(space.x/980.,space.y/772.)
		page.scale=Vector2.ONE*k
		page.size=Vector2(980,772)
		page.position=Vector2(0,42)+(space-page.size*k)*.5
	else:
		page.position=Vector2(0,42)
		page.size=space
	if title:
		title.size.x=page.size.x-64.
		title.visible=host.tab!="games" or page.size.y>page.size.x
	host.notice.position=Vector2(24,page.size.y-56.)
	host.notice.size=Vector2(page.size.x-48,52)

func reflow() -> void:
	layout_chrome()
	_layout_page()
	if current=="home":_home()
	elif FOLDERS.has(current):_folder()
	elif current in APPS:host.apps.reflow()
	elif is_instance_valid(body):_fit_body()
	update_widgets()

func _fit_body() -> void:
	body.position=Vector2(20,80)
	body.size=host.page.size-Vector2(40,136)

func available(slug:String) -> bool:
	if basic and slug in ["games","forecast"]:return false
	if host.at_work and slug in ["food","devices","gear","homes"]:return false
	return true

func back() -> void:
	if host.busy:return
	if is_instance_valid(tools) and tools.article!="":
		tools._return()
		return
	if current=="tow" and is_instance_valid(body) and body.back():return
	if current in APPS and host.apps.back():return
	if current=="home":host.close()
	else:open_app(history.pop_back() if history else "home",false)

func open_app(slug:String,push:=true,peer:Dictionary={}) -> void:
	if host.busy or not available(slug):return
	if slug in ["main","quit","options"]:
		system_action(slug)
		return
	if current=="jobs" and slug!="jobs":host.employer={}
	if slug=="homes":
		host.homes()
		return
	if slug=="gear":
		host.clothes()
		return
	if current in APPS:host.apps.leave()
	if slug=="home":history.clear()
	elif push and current and current!=slug:history.append(current)
	current=slug
	host.tab=slug
	if slug in APPS:
		host.apps.open(slug,peer)
	elif slug in ["devices","food","jobs"]:
		if slug=="jobs":host.jobs()
		elif not host.supplies:
			shell()
			host.request({"action":"view"})
		elif slug=="devices":host.devices()
		else:host.groceries()
	else:
		shell()
		if slug=="home":_home()
		elif FOLDERS.has(slug):_folder()
		elif slug=="restaurants":
			body=preload("res://scripts/phone_food.gd").new()
			host.page.add_child(body)
			_fit_body()
			body.setup(host)
		elif slug=="tow":
			body=preload("res://scripts/phone_tow.gd").new()
			host.page.add_child(body)
			_fit_body()
			body.setup(host)
		elif slug=="maps":
			body=preload("res://scripts/phone_maps.gd").new()
			host.page.add_child(body)
			_fit_body()
			body.setup(host)
		else:
			tools=Tools.new()
			body=tools
			host.page.add_child(body)
			_fit_body()
			tools.setup(self,slug)
	update_widgets()

func system_action(slug:String) -> void:
	host.hide()
	# Preserve the game menu's safe leave/clock-out path and confirmation.
	if slug=="options":
		host.game.show_graphics()
		host.game.video_panel.dismissed.connect(_resume,CONNECT_ONE_SHOT)
	else:
		host.game.system_confirmation("title" if slug=="main" else "quit",_resume)

func _resume() -> void:
	host.show()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	host.phone.refresh()

func icon(parent:Control,slug:String,center:Vector2,radius:float,tint:Color) -> void:
	var holder:=Panel.new()
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,holder,Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2))
	holder.add_theme_stylebox_override("panel",UI.box(tint if not basic else Color("c4d0a7"),Color.TRANSPARENT,roundi(radius*.69)))
	if MARKS.has(slug):UI.mark(holder,MARKS[slug],radius*.33,radius*.33,radius*1.34,NAVY)
	else:holder.draw.connect(_glyph.bind(holder,slug,radius))

func _glyph(canvas:Control,slug:String,r:float) -> void:
	canvas.draw_set_transform(Vector2.ONE*r,0.,Vector2.ONE*r/32.)
	match slug:
		"search":
			canvas.draw_circle(Vector2(-4,-4),12,NAVY,false,4,true)
			canvas.draw_line(Vector2(5,5),Vector2(16,16),NAVY,5,true)
		"mail","mailbox":
			canvas.draw_rect(Rect2(-19,-13,38,26),NAVY,false,3)
			canvas.draw_polyline(PackedVector2Array([Vector2(-19,-12),Vector2(0,2),Vector2(19,-12)]),NAVY,3,true)
		"calculator":
			canvas.draw_rect(Rect2(-14,-20,28,40),NAVY,false,3)
			canvas.draw_rect(Rect2(-9,-15,18,8),NAVY)
			for i in 6:canvas.draw_circle(Vector2(-8+8*(i%3),1+10*floori(i/3.)),2.6,NAVY)
		"camera":
			canvas.draw_rect(Rect2(-19,-12,38,26),NAVY,false,4)
			canvas.draw_circle(Vector2.ZERO,7,NAVY,false,4,true)
			canvas.draw_rect(Rect2(-11,-17,16,6),NAVY)
		"call":
			canvas.draw_arc(Vector2(14,-14),29,PI*.5,PI,25,NAVY,7,true)
			canvas.draw_rect(Rect2(-21,-18,14,10),NAVY)
			canvas.draw_rect(Rect2(8,8,10,14),NAVY)
		"album":
			canvas.draw_rect(Rect2(-19,-14,38,28),NAVY,false,3)
			canvas.draw_circle(Vector2(9,-6),4,NAVY)
			canvas.draw_polyline(PackedVector2Array([Vector2(-18,10),Vector2(-5,-4),Vector2(4,5),Vector2(9,1),Vector2(18,10)]),NAVY,3,true)
		"notepad":
			canvas.draw_rect(Rect2(-14,-18,28,36),NAVY,false,3)
			for y in [-9,-1,7]:canvas.draw_line(Vector2(-9,y),Vector2(9,y),NAVY,3)
		"music":canvas.draw_circle(Vector2.ZERO,20,NAVY)
		"pause":
			for x in [-10,4]:canvas.draw_rect(Rect2(x,-13,7,26),NAVY)
		"skip","start":
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-9,-14),Vector2(-9,14),Vector2(11,0)]),NAVY)
			if slug=="skip":canvas.draw_rect(Rect2(12,-13,4,26),NAVY)

func _reset_grid() -> Control:
	if is_instance_valid(folder_grid):
		folder_grid.hide()
		folder_grid.queue_free()
	home_widgets.clear()
	folder_grid=Control.new()
	UI.place(host.page,folder_grid,Rect2(Vector2.ZERO,host.page.size))
	return folder_grid

func _tile(parent:Control,slug:String,r:Rect2,i:int) -> void:
	var b:=_button(parent,r,slug,open_app.bind(slug),Color("39402e") if basic else CARD,14 if basic else 32)
	b.tooltip_text=LABELS[slug]
	var middle:=Vector2(r.size.x*.5,r.size.y*.39)
	var radius:=minf(50.,r.size.y*.245)
	if FOLDERS.has(slug) and slug!="store":
		for j in 4:
			var p:=middle+Vector2(-.57 if j%2==0 else .57,-.57 if j<2 else .57)*radius
			icon(b,FOLDERS[slug][j],p,radius*.51,TINTS[(i+j)%5])
	else:icon(b,slug,middle,radius,TINTS[i%5])
	UI.text(b,Rect2(0,r.size.y-50,r.size.x,40),LABELS[slug],21 if r.size.x<150 else 24,WHITE,720,CENTER)

func _folder() -> void:
	var tiles:=_reset_grid()
	var entries:Array=FOLDERS[current].filter(available)
	var cols:=3 if not host.phone.wide else mini(4 if entries.size()==4 else 3,entries.size())
	var w:float=(tiles.size.x-64.-(cols-1)*18.)/cols
	var top:=114 if host.phone.wide else 196
	for i in entries.size():
		_tile(tiles,entries[i],Rect2(32+(i%cols)*(w+18),top+floori(float(i)/cols)*220,w,196),i)
	if current=="store":
		host.notice.text="Clock out to order household items." if host.at_work else "Available cash    "+UI.money(host.game.bootstrap.character.get("cashCents",0))

func _home() -> void:
	var panel:=_reset_grid()
	var wide:bool=host.phone.wide
	var w:=616 if wide else 712
	var x:=28
	var search:=_button(panel,Rect2(x,18,w,82 if wide else 92),"search",open_app.bind("search"),Color("323c32") if basic else Color("34435c"),44)
	icon(search,"search",Vector2(48,search.size.y*.5),27,TEAL)
	UI.text(search,Rect2(93,0,w-119,search.size.y),"Search apps & District Wiki",26,WHITE,600)
	var y:=115 if wide else 136
	var h:=144 if wide else 170
	var card:=Panel.new()
	UI.place(panel,card,Rect2(x,y,w,h))
	card.add_theme_stylebox_override("panel",UI.box(Color("424735") if basic else Color("243d4b"),Color.TRANSPARENT,32))
	var cover:=Control.new()
	UI.place(card,cover,Rect2(22,h*.5-50,100,100))
	cover.draw.connect(func():
		cover.draw_circle(Vector2(50,50),50,Color("0c1725"))
		for i in 5:cover.draw_circle(Vector2(50,50),27+4*i,Color("456172"),false,1.4,true)
		cover.draw_circle(Vector2(50,50),20,Color("ffbe82"))
		cover.draw_circle(Vector2(50,50),5,NAVY))
	home_widgets.track=UI.text(card,Rect2(148,h*.5-44,w-334,51),"",27,WHITE,810)
	home_widgets.genre=UI.text(card,Rect2(148,h*.5+9,w-334,40),"",20,TEAL,640)
	var play:=_button(card,Rect2(w-174,h*.5-41,82,82),"play",service.toggle,Color.TRANSPARENT,41)
	home_widgets.play=play
	var skip:=_button(card,Rect2(w-88,h*.5-41,78,82),"skip",service.next,Color.TRANSPARENT,39)
	icon(skip,"skip",Vector2(39,41),30,PALE)
	skip.tooltip_text="Next song"
	y=275 if wide else 328
	h=148 if wide else 193
	var tray:=Panel.new()
	UI.place(panel,tray,Rect2(x,y,w,h))
	tray.add_theme_stylebox_override("panel",UI.box(CARD,Color.TRANSPARENT,30))
	UI.text(tray,Rect2(28,8,w-56,43),"Mailbox",24,WHITE,810)
	for i in 2:
		var slug: String=["messages","mail"][i]
		var slot:=_button(tray,Rect2(16+i*(w*.5-6),54,w*.5-26,h-68),slug,open_app.bind(slug),Color("31435d"),23)
		icon(slot,slug,Vector2(44,slot.size.y*.5),24,TINTS[i])
		home_widgets[slug]=UI.text(slot,Rect2(85,0,slot.size.x-94,slot.size.y),"",22,WHITE,710)
	y=441 if wide else 546
	h=166 if wide else 180
	for i in 3:
		var slug:String=["feed","alarm","maps"][i]
		var r:=Rect2(x if i==0 else x+w-158 if i==2 else x+176,y,158 if i!=1 else w-352,h)
		_tile(panel,slug,r,i+1)
		if i==1:home_widgets.alarm=panel.get_node("Alarm").get_child(-1)
	var right:=680 if wide else 28
	var top:=36 if wide else 754
	if basic:
		var brick:=_button(panel,Rect2(right,top,w,196),"upgrade",open_app.bind("devices") if not host.at_work else open_app.bind("support"),Color("384132"),14)
		UI.text(brick,Rect2(28,23,w-56,70),"BRICK  5",37,Color("dee7a2"),850)
		UI.text(brick,Rect2(28,91,w-56,60),"Help & support" if host.at_work else "Upgrade for weather & games    ›",25,WHITE,630)
	else:
		var weather:=_button(panel,Rect2(right,top,w,196),"forecast",open_app.bind("forecast"),CARD,32)
		home_widgets.weather=weather
		weather.draw.connect(draw_weather.bind(weather))
	var folders:=["comms","games","restaurants","apps","utilities"]
	if basic:folders.erase("games")
	var width:float=(w+10.)/folders.size()
	y=266 if wide else 982
	for i in folders.size():
		_tile(panel,folders[i],Rect2(right+i*width,y,width-10,163 if wide else 185),i)
	if wide:
		for i in 3:_tile(panel,["store","notepad","camera"][i],Rect2(right+i*(w+12)/3.,450,(w+12)/3.-12,156),i)
	update_widgets()

func draw_weather(canvas:Control) -> void:
	var font:=UI.font(700)
	var w:=canvas.size.x
	var hours:Array=service.forecast
	if not hours:
		canvas.draw_string(font,Vector2(0,104),service.forecast_error if service.forecast_error else "Checking the local sky…",CENTER,w,24,PALE)
		return
	for i in hours.size():
		var sample:Dictionary=hours[i]
		var x:=w*(i+.5)/hours.size()
		var f:=Vector2(x,92)
		var night:bool=int(sample.time.left(2))<sample.sunrise or int(sample.time.left(2))>=sample.sunset
		canvas.draw_string(font,Vector2(x-58,44),"Now" if not i else sample.time,CENTER,116,21,WHITE)
		if sample.cloud<.8:
			canvas.draw_circle(f,22,Color("c0dbff") if night else Color("ffd968"))
			if night:canvas.draw_circle(f+Vector2(9,-6),19,CARD)
		if sample.cloud>.22 or sample.rain>.01:
			for p in [Vector2(-16,9),Vector2(2,2),Vector2(20,9)]:canvas.draw_circle(f+p,16,Color("d9e8f6"))
		if sample.rain>.01:
			for j in 3:canvas.draw_line(f+Vector2(-14+j*14,32),f+Vector2(-18+j*14,40),Color("73c8fa"),4,true)
		var desc:="Rain" if sample.rain>.01 else "Overcast" if sample.cloud>.8 else "Clouds" if sample.cloud>.22 else "Clear"
		canvas.draw_string(font,Vector2(x-58,167),desc,CENTER,116,20,TEAL)

func update_widgets() -> void:
	if not is_instance_valid(host) or host.is_queued_for_deletion():return
	var time:=Time.get_time_dict_from_system()
	clock.text="%02d:%02d"%[time.hour,time.minute]
	connection.text=("Brick 5" if basic else "District") + ("   ·   Call "+str(comms.call_state.state) if comms.call_state else "   ·   Online" if comms.online else "   ·   Connecting")
	if current=="home" and home_widgets:
		var play:Button=home_widgets.play
		for child in play.get_children():
			play.remove_child(child)
			child.queue_free()
		icon(play,"pause" if service.playing() else "start",Vector2(41,41),34,TEAL)
		play.tooltip_text="Pause" if service.playing() else "Play"
		home_widgets.track.text=service.track_name()
		home_widgets.track.tooltip_text=home_widgets.track.text
		home_widgets.genre.text="District Mix   ·   "+("Playing" if service.playing() else "Paused")
		home_widgets.alarm.text=service.alarm_text()
		for key in ["messages","mail"]:
			var total:=int(comms.unread.get(key,0))
			home_widgets[key].text=LABELS[key]+"   ·   "+str(total)+" new"
		if home_widgets.has("weather"):home_widgets.weather.queue_redraw()
	if is_instance_valid(tools):tools.update_status()
	host.phone.refresh()
