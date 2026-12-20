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
var page_title:=""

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
	page_title=title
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
	var address:String=place.get("address","")
	return (address+"   ·   " if address else "")+street.hud.meters(street.position_2d.distance_to(street.door(place)))

func access_changed() -> void:
	if page_title=="Visit friends":
		var keys:Array=street.places.filter(func(p):return p.kind=="home" and p.accessible and not p.mine)
		if keys:directory("Visit friends",keys,"home")
		else:destinations()
	elif not previous.is_valid() or buttons.has("manual"):destinations()

func destinations() -> void:
	var work:=[]
	var food:=[]
	var friends:=[]
	var jobs:=[]
	var jobless:bool="game" in trip and trip.game and "bootstrap" in trip.game and not trip.game.bootstrap.get("employment") and trip.game.bootstrap.get("character",{}).get("homeRegionId","")==street.region
	var dealers:=[]
	var piers:=[]
	var home:Dictionary={}
	for place in street.places:
		if jobless and place.kind=="restaurant" and not place.mine and not place.roleId:
			jobs.append(place.merged({"seeking":true}))
		if not place.accessible:continue
		if place.kind=="dealer":dealers.append(place)
		elif place.kind=="fishing":piers.append(place)
		elif place.kind=="home":
			if place.mine:home=place
			else:friends.append(place)
		elif place.kind=="restaurant":
			if place.mine or place.roleId or place.get("crew"):work.append(place)
			elif place.serving or place.isNpc:food.append(place)
	var here:bool=home and parked_at(home)
	var shared:bool="ride" in trip and trip.ride and street.driving
	var can_shop:bool=trip.has_method("shop_homes")
	page("Where to?",Callable(),1+int(can_shop)+int(shared)+int(not jobs.is_empty())+int(not dealers.is_empty())+int(not piers.is_empty())+int(not work.is_empty())+int(not food.is_empty())+int(not friends.is_empty())+int(not home.is_empty()))
	if shared and trip.ride.peer:row("ride","player",trip.ride.peer+" is riding","End shared ride",trip.ride.stop)
	if jobs:row("jobs","crew","Look for job","Choose a restaurant",directory.bind("Look for job",jobs,"crew"))
	if work.size()==1:row("work","server","Go to work",work[0].name+"   ·   "+work[0].get("address",""),modes.bind(work[0],destinations))
	elif work:row("work","server","Go to work","",directory.bind("Work",work,"server"))
	if food:row("dine","guest","Dine out","",directory.bind("Dine out",food,"guest"))
	if home:
		if here:row("home","home","Get out at home",home.get("address",""),trip.get_out.bind(home))
		else:row("home","home","Go home",distance(home),modes.bind(home,destinations))
	if can_shop:row("homes","home","Shop homes","Tour, rent or buy",trip.shop_homes)
	if friends:row("friends","player","Visit friends","",directory.bind("Visit friends",friends,"home"))
	if shared and not trip.ride.peer:row("ride","crew","Carpool","Check for an open seat" if street.bicycle else "Offer a seat or find a ride nearby",share)
	row("drive","earth","Ride around" if street.bicycle else "Drive around","",trip.choose.bind({},"manual"))
	if dealers.size()==1:row("dealer","car","Car shop","Browse vehicles   ·   "+distance(dealers[0]),modes.bind(dealers[0],destinations))
	elif dealers:row("dealer","car","Car shops","%d locations   ·   Vehicles and repairs"%dealers.size(),directory.bind("Car shops",dealers,"car"))
	if piers:row("fishing","earth","Fishing","Tackle, bait and fishing piers",directory.bind("Fishing",piers,"earth"))

func directory(title:String,places:Array,icon:String) -> void:
	page(title,destinations,places.size())
	var p:Vector2=street.position_2d
	places.sort_custom(func(a,b):return p.distance_squared_to(street.point(a))<p.distance_squared_to(street.point(b)))
	for place in places:row(place.id,icon,place.name,distance(place),modes.bind(place,directory.bind(title,places,icon)))

func parked_at(place:Dictionary) -> bool:
	return street.driving and street.parked_address()==place.id and street.position_2d.distance_to(street.point(street.parking))<.5

func modes(place:Dictionary,back:Callable) -> void:
	if parked_at(place):
		trip.get_out(place)
		return
	page(place.name,back,2)
	row("manual","car","Manual",distance(place),trip.choose.bind(place,"manual"))
	row("automatic","earth","Automatic","",trip.choose.bind(place,"automatic"))

func note(message:String) -> void:
	var detail:=UI.text(stack,Rect2(),message,18,MINT,620,HORIZONTAL_ALIGNMENT_CENTER)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size=Vector2(0,65)

func share() -> void:
	trip.ride.nearby()

func seats(rides:Array,message:="") -> void:
	var offer:bool=trip.ride.can_offer() and not message
	page("Carpool",destinations if street.driving else trip.close_choices,maxi(1,rides.size())+int(offer)+1)
	if offer:row("offer","car","Offer the front seat","One crew member at this curb",trip.ride.request)
	if not rides:note(message if message else "No open seats nearby. Meet your driver at the curb.")
	for ride in rides:
		row(ride.driverId,"crew","Ride with "+ride.name,"Front seat   ·   "+street.hud.meters(ride.distance),trip.ride.request.bind(ride.driverId))
	row("refresh","player","Check again","",share)

func joining() -> void:
	page("Connecting…",trip.ride.stop,1)
	row("cancel","player","Cancel","",trip.ride.stop)

func invitation() -> void:
	page("Front seat open",trip.ride.stop,2)
	note("A crew member can press R at this curb to hop in.")
	row("close_seat","car","Close seat","Wait up to 90 seconds",trip.ride.stop)
