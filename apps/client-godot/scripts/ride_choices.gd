extends Control
## A small, reversible set of choices over the driver's live view.
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("092638ee")
const MINT=Color("90e6cd")
const PAPER=Color("fff9eb")
const PAGE_SIZE:=72 # A full district can have 70 restaurants.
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
	size=Vector2(1600,900)
	trip.resized.connect(layout)
	layout()

func layout() -> void:
	var k:=minf(trip.size.x/1600.,trip.size.y/900.)
	scale=Vector2.ONE*k
	position=(trip.size-size*k)*.5

func page(title:String,back:Callable,count:int,paged:=false) -> void:
	page_title=title
	for child in get_children():
		child.hide()
		child.queue_free()
	buttons.clear()
	previous=back
	# Keep the short menu beside the wheel. Expand long directories across
	# the windscreen, with one line per stop only in very busy districts.
	compact=count>30
	columns=4 if compact else maxi(2 if paged else 1,ceili(count/10.))
	var rows:=ceili(float(count)/columns)
	var height:=78+rows*(41 if compact else 71)
	var width:=20+columns*(361 if compact else 443)
	pad=Panel.new()
	UI.place(self,pad,Rect2(1074 if columns==1 else roundf((1600-width)*.5),roundf((900-height)*.5),width,height))
	pad.add_theme_stylebox_override("panel",UI.box(INK,Color("719aad66"),25))
	var b:=UI.button(pad,Rect2(14,13,54,46),"‹" if back.is_valid() else "×",go_back,27)
	b.tooltip_text="Back" if back.is_valid() else "Close and continue"
	if not back.is_valid() and not street.destination:b.tooltip_text="Close and ride freely" if street.bicycle else "Close and drive freely"
	UI.skin(b,Color("163f54"),Color.TRANSPARENT,Color("23617a"),18)
	buttons.back=b
	var header:=UI.text(pad,Rect2(81,11,361,49),title,24,PAPER,810)
	header.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func row(key:String,icon:String,title:String,detail:String,action:Callable) -> void:
	var index:=buttons.size()-1
	var step:=Vector2(361,41) if compact else Vector2(443,71)
	var at:=Vector2(13,70)+Vector2(index%columns,floori(float(index)/columns))*step
	var b:=UI.button(pad,Rect2(at,step-Vector2(6,6)),"",action,18)
	b.tooltip_text=title+("\n"+detail if detail else "")
	UI.skin(b,Color("143f53"),Color("245365"),Color("1c6471"),14)
	if compact:
		UI.mark(b,icon,12,7,21,MINT)
		UI.text(b,Rect2(42,0,223,35),title,17,PAPER,720)
		UI.text(b,Rect2(265,0,77,35),detail.rsplit("   ·   ",true,1)[-1],16,MINT,590,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		UI.mark(b,icon,16,17,31,MINT)
		UI.text(b,Rect2(62,5 if detail else 15,320,34),title,20,PAPER,760)
		if detail:UI.text(b,Rect2(63,34,322,24),detail,16,MINT,590)
		UI.mark(b,"right",394,20,24,MINT)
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
	page("Where to?",Callable(),count)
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
