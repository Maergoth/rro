extends Control
## A small, reversible set of choices over the driver's live view.
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("092638ee")
const MINT=Color("90e6cd")
const PAPER=Color("fff9eb")
var trip
var street
var stack:VBoxContainer
var buttons:Dictionary={}
var previous:Callable

func setup(host) -> void:
	trip=host
	street=host.street
	mouse_filter=MOUSE_FILTER_IGNORE
	size=Vector2(1600,900)
	trip.resized.connect(layout)
	layout()

func layout() -> void:
	var k:=minf(trip.size.x/1600.,trip.size.y/900.)
	scale=Vector2.ONE*k
	position=(trip.size-size*k)*.5

func page(title:String,back:Callable,count:int) -> void:
	for child in get_children():
		child.hide()
		child.queue_free()
	buttons.clear()
	previous=back
	var height:=86+mini(count,7)*71
	var pad:=Panel.new()
	UI.place(self,pad,Rect2(1074,roundf((885-height)*.5),463,height))
	pad.add_theme_stylebox_override("panel",UI.box(INK,Color("719aad66"),25))
	var b:=UI.button(pad,Rect2(14,13,54,46),"‹" if back.is_valid() else "×",go_back,27)
	UI.skin(b,Color("163f54"),Color.TRANSPARENT,Color("23617a"),18)
	buttons.back=b
	var header:=UI.text(pad,Rect2(81,11,361,49),title,24,PAPER,810)
	header.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var scroll:=ScrollContainer.new()
	UI.place(pad,scroll,Rect2(13,70,439,height-84))
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	stack=VBoxContainer.new()
	stack.add_theme_constant_override("separation",6)
	stack.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(stack)

func row(key:String,icon:String,title:String,detail:String,action:Callable) -> void:
	var b:=UI.button(stack,Rect2(),"",action,18)
	b.custom_minimum_size=Vector2(0,65)
	UI.skin(b,Color("143f53"),Color("245365"),Color("1c6471"),14)
	UI.mark(b,icon,16,17,31,MINT)
	var label:=UI.text(b,Rect2(62,5 if detail else 15,320,34),title,20,PAPER,760)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if detail:
		var sub:=UI.text(b,Rect2(63,34,322,24),detail,16,MINT,590)
		sub.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.mark(b,"right",384,20,24,MINT)
	buttons[key]=b
	if buttons.size()==2:b.grab_focus()

func go_back() -> void:
	if previous.is_valid():previous.call()
	else:trip.close_choices()

func distance(place:Dictionary) -> String:
	return street.hud.meters(street.position_2d.distance_to(street.door(place)))

func destinations() -> void:
	var work:=[]
	var food:=[]
	var friends:=[]
	var jobs:=[]
	var jobless:bool="game" in trip and trip.game and "bootstrap" in trip.game and not trip.game.bootstrap.get("employment") and trip.game.bootstrap.get("character",{}).get("homeRegionId","")==street.region
	var dealer:Dictionary={}
	var home:Dictionary={}
	for place in street.places:
		if jobless and place.kind=="restaurant" and not place.mine and not place.roleId:
			jobs.append(place.merged({"seeking":true}))
		if not place.accessible:continue
		if place.kind=="dealer":dealer=place
		elif place.kind=="home":
			if place.mine:home=place
			else:friends.append(place)
		elif place.kind=="restaurant":
			if place.mine or place.roleId or place.get("crew"):work.append(place)
			elif place.serving or place.isNpc:food.append(place)
	var here:bool=home and street.parked_address()==home.id
	var shared:bool="ride" in trip and trip.ride and street.driving
	page("Where to?",Callable(),1+int(shared)+int(not jobs.is_empty())+int(not dealer.is_empty())+int(not work.is_empty())+int(not food.is_empty())+int(not friends.is_empty())+int(not home.is_empty()))
	if shared and trip.ride.peer:row("ride","player",trip.ride.peer+" is riding","End shared ride",trip.ride.stop)
	if jobs:row("jobs","crew","Look for job","Choose a restaurant on GPS",directory.bind("Look for job",jobs,"crew"))
	if work.size()==1:row("work","server","Go to work",work[0].name,modes.bind(work[0],destinations))
	elif work:row("work","server","Go to work","",directory.bind("Work",work,"server"))
	if food:row("dine","guest","Dine out","",directory.bind("Dine out",food,"guest"))
	if home:
		if here:row("home","home","Return inside","",trip.return_inside.bind(home))
		else:row("home","home","Go home",distance(home),modes.bind(home,destinations))
	if friends:row("friends","player","Visit friends","",directory.bind("Visit friends",friends,"home"))
	if shared and not trip.ride.peer:row("ride","crew","Share a ride","Join with a code" if street.bicycle else "Invite a passenger or join a ride",share)
	row("drive","earth","Ride around" if street.bicycle else "Drive around","",trip.choose.bind({},"manual"))
	if dealer:row("dealer","car","Car shop","Browse vehicles   ·   "+distance(dealer),modes.bind(dealer,destinations))

func directory(title:String,places:Array,icon:String) -> void:
	page(title,destinations,places.size())
	var p:Vector2=street.position_2d
	places.sort_custom(func(a,b):return p.distance_squared_to(street.point(a))<p.distance_squared_to(street.point(b)))
	for place in places:row(place.id,icon,place.name,distance(place),modes.bind(place,directory.bind(title,places,icon)))

func modes(place:Dictionary,back:Callable) -> void:
	if street.parked_address()==place.id and street.position_2d.distance_to(street.point(street.parking))<.5:
		trip.return_inside(place)
		return
	var shared:bool="ride" in trip and trip.ride and not trip.ride.peer.is_empty()
	page(place.name,back,2 if shared else 3)
	row("manual","car","Manual",distance(place),trip.choose.bind(place,"manual"))
	row("automatic","earth","Automatic","",trip.choose.bind(place,"automatic"))
	if not shared:row("skip","arrow","Skip","",trip.choose.bind(place,"skip"))

func note(message:String) -> void:
	var detail:=UI.text(stack,Rect2(),message,18,MINT,620,HORIZONTAL_ALIGNMENT_CENTER)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size=Vector2(0,65)

func share(message:="") -> void:
	var offer:bool=trip.ride.can_offer()
	page("Share a ride",destinations,2+int(offer)+int(not message.is_empty()))
	if message:note(message)
	if offer:row("offer","car","Offer the front seat","Create a one-time code",trip.ride.request)
	var code:=LineEdit.new()
	code.custom_minimum_size=Vector2(0,65)
	code.placeholder_text="Ride code"
	code.max_length=8
	code.alignment=HORIZONTAL_ALIGNMENT_CENTER
	code.add_theme_font_override("font",UI.font(780))
	code.add_theme_font_size_override("font_size",26)
	code.add_theme_stylebox_override("normal",UI.box(Color("07202c"),MINT,14))
	stack.add_child(code)
	var submit:=func():
		if code.text.strip_edges().length()!=8:
			code.grab_focus()
			code.select_all()
			code.placeholder_text="Enter all 8 characters"
			return
		trip.ride.request(code.text.strip_edges())
	code.text_submitted.connect(func(_text:String):submit.call())
	row("join","crew","Join ride","Meet the driver in this district",submit)
	buttons.code=code
	if not offer:code.grab_focus()

func joining() -> void:
	page("Connecting…",trip.ride.stop,1)
	row("cancel","player","Cancel","",trip.ride.stop)

func invitation(code:String) -> void:
	page("Front seat open",trip.ride.stop,3)
	var label:=UI.text(stack,Rect2(),code,37,PAPER,820,HORIZONTAL_ALIGNMENT_CENTER)
	label.custom_minimum_size=Vector2(0,65)
	buttons.invitation=label
	note("Share this code with one friend in your district. Valid for 90 seconds.")
	row("cancel","player","Close invitation","",trip.ride.stop)
