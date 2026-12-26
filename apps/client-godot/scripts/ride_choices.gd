extends Control
## The Maps directory occupies one pane on the device glass.
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("092638ee")
const MINT=Color("90e6cd")
const PAPER=Color("fff9eb")
const PAGE_SIZE:=7
var trip
var street
var pad:Panel
var columns:int
var compact:bool
var buttons:Dictionary={}
var previous:Callable
var page_title:=""

func setup(host) -> void:
	trip=host
	street=host.street
	mouse_filter=MOUSE_FILTER_IGNORE
	size=Vector2(500,664)

func page(title:String,back:Callable,count:int,paged:=false) -> void:
	page_title=title
	for child in get_children():
		child.hide()
		child.queue_free()
	buttons.clear()
	previous=back
	compact=count>PAGE_SIZE
	columns=2 if compact else 1
	pad=Panel.new()
	UI.place(self,pad,Rect2(Vector2.ZERO,size))
	pad.add_theme_stylebox_override("panel",UI.box(INK,Color.TRANSPARENT,20))
	var b:=UI.button(pad,Rect2(12,12,50,48),"‹" if back.is_valid() else "×",go_back,28)
	UI.skin(b,Color("163f54"),Color.TRANSPARENT,Color("23617a"),18)
	buttons.back=b
	var header:=UI.text(pad,Rect2(75,10,174 if paged else 410,52),title,23,PAPER,810)
	header.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if street.hud and street.hud.has_method("refresh_device"):street.hud.refresh_device()

func row(key:String,icon:String,title:String,detail:String,action:Callable) -> void:
	var index:=buttons.size()-1
	var step:=Vector2(239,116) if compact else Vector2(478,84)
	var at:=Vector2(14,72)+Vector2(index%columns,floori(float(index)/columns))*step
	var b:=UI.button(pad,Rect2(at,step-Vector2(6,7)),"",action,18)
	UI.skin(b,Color("143f53"),Color("245365"),Color("1c6471"),14)
	if compact:
		UI.mark(b,icon,16,14,31,MINT)
		UI.text(b,Rect2(14,49 if not detail else 44,204,35),title,21,PAPER,740)
		if detail:UI.text(b,Rect2(14,77,204,23),detail,16,MINT,560)
	else:
		UI.mark(b,icon,16,22,32,MINT)
		UI.text(b,Rect2(62,8 if detail else 19,370,36),title,21,PAPER,760)
		if detail:UI.text(b,Rect2(63,41,373,26),detail,16,MINT,590)
		UI.mark(b,"right",435,26,24,MINT)
	buttons[key]=b

func go_back() -> void:
	if previous.is_valid():previous.call()
	else:trip.close_choices()

func distance(place:Dictionary) -> String:
	var address:String=place.get("address","")
	var parking=preload("res://scripts/public_parking.gd")
	var spaces:="" if not parking.count(place) else "  ·  P" if parking.first(place) else "  ·  Lot full"
	return (address+"   ·   " if address else "")+street.hud.meters(street.position_2d.distance_to(street.door(place)))+spaces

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
	var stations:=[]
	var clinics:=[]
	var home:Dictionary={}
	for place in street.places:
		if jobless and place.kind=="restaurant" and not place.mine and not place.roleId:
			jobs.append(place.merged({"seeking":true}))
		if not place.accessible:continue
		if place.kind=="dealer":dealers.append(place)
		elif place.kind=="fishing":piers.append(place)
		elif place.kind=="fuel":stations.append(place)
		elif place.kind=="clinic":clinics.append(place)
		elif place.kind=="home":
			if place.mine:home=place
			else:friends.append(place)
		elif place.kind=="restaurant":
			if place.mine or place.roleId or place.get("crew"):work.append(place)
			elif place.serving or place.isNpc:food.append(place)
	var here:bool=home and parked_at(home)
	var can_shop:bool=trip.has_method("shop_homes")
	var count:=int(can_shop)+int(not home.is_empty())
	for options in [jobs,dealers,piers,stations,clinics,work,food,friends]:
		if options:count+=1
	page("Explore",Callable(),count)
	if jobs:row("jobs","crew","Look for job","Choose a restaurant",directory.bind("Look for job",jobs,"crew"))
	if work.size()==1:row("work","server","Go to work",work[0].name+"   ·   "+work[0].get("address",""),modes.bind(work[0],destinations))
	elif work:row("work","server","Go to work","",directory.bind("Work",work,"server"))
	if food:row("dine","guest","Dine out","",directory.bind("Dine out",food,"guest"))
	if home:
		if here:row("home","home","Get out at home",home.get("address",""),trip.get_out.bind(home))
		else:row("home","home","Go home",distance(home),modes.bind(home,destinations))
	if can_shop:row("homes","home","Shop homes","Hide for-sale signs" if street.get("shopping_homes") else "Show for-sale signs",trip.shop_homes)
	if friends:row("friends","player","Visit friends","",directory.bind("Visit friends",friends,"home"))
	if dealers.size()==1:row("dealer","car","Car shop","Browse vehicles   ·   "+distance(dealers[0]),modes.bind(dealers[0],destinations))
	elif dealers:row("dealer","car","Car shops","%d locations   ·   Vehicles and repairs"%dealers.size(),directory.bind("Car shops",dealers,"car"))
	if piers:row("fishing","earth","Fishing","Tackle, bait and fishing piers",directory.bind("Fishing",piers,"earth"))
	if stations:row("fuel","fuel","Fuel & charge","Relay   ·   Gas, EV charging and snacks",directory.bind("Fuel & charge",stations,"fuel"))
	if clinics:row("clinic","clinic","Clinics","Park and check in at reception",directory.bind("Clinics",clinics,"clinic"))

func directory(title:String,places:Array,icon:String,start:=0) -> void:
	page(title,destinations,mini(PAGE_SIZE,places.size()-start),places.size()>PAGE_SIZE)
	var p:Vector2=street.position_2d
	places.sort_custom(func(a,b):return p.distance_squared_to(street.point(a))<p.distance_squared_to(street.point(b)))
	for place in places.slice(start,start+PAGE_SIZE):
		row(place.id,icon,place.name,distance(place),modes.bind(place,directory.bind(title,places,icon,start)))
	# Invitations can exceed the district's restaurant cap.
	if places.size()>PAGE_SIZE:
		var x:=pad.size.x-252
		buttons.prior=UI.button(pad,Rect2(x,13,52,46),"‹",directory.bind(title,places,icon,start-PAGE_SIZE),24)
		buttons.prior.disabled=start==0
		UI.text(pad,Rect2(x+54,13,128,46),"%d–%d of %d"%[start+1,mini(start+PAGE_SIZE,places.size()),places.size()],16,MINT,620,HORIZONTAL_ALIGNMENT_CENTER)
		buttons.next=UI.button(pad,Rect2(x+184,13,52,46),"›",directory.bind(title,places,icon,start+PAGE_SIZE),24)
		buttons.next.disabled=start+PAGE_SIZE>=places.size()

func parked_at(place:Dictionary) -> bool:
	return street.driving and street.parked_address()==place.id and street.position_2d.distance_to(street.point(street.parking))<.5

func modes(place:Dictionary,back:Callable) -> void:
	if parked_at(place):
		trip.get_out(place)
		return
	var auto:bool=street.can_auto()
	page(place.name,back,2 if auto else 1)
	row("manual","car","Manual",distance(place),trip.choose.bind(place,"manual"))
	if auto:row("automatic","earth","Auto drive" if street.car else "Walk","",trip.choose.bind(place,"automatic"))
