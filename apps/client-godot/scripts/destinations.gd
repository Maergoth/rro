extends Control
## Keep the selected character on stage. Only the right-hand action group
## changes between the travel and management pages.
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("103957")
const SEA=Color("007c80")
const MID=Color("466d81")
const WHITE=Color("fbfeff")
const PALE=Color("eaf6fa")
const LIME=Color("beef69")
var ui
var game
var page:Panel
var tools:Control
var destinations:Button
var manage:Button
var quick:Control

func setup(host,management:Control) -> void:
	ui=host
	game=ui.game
	tools=management
	mouse_filter=MOUSE_FILTER_IGNORE
	var tabs:Panel=ui.panel(self,Rect2(819,113,699,67),Color("155d86"),34)
	destinations=ui.button(tabs,Rect2(6,6,343,55),"Destinations",select.bind(false),WHITE,INK,21)
	manage=ui.button(tabs,Rect2(350,6,343,55),"Manage",select.bind(true),WHITE,INK,21)
	ui.controls.manage=manage
	ui.controls.destinations=destinations
	page=ui.panel(self,Rect2(819,196,699,581),WHITE,39,true)
	ui.label(page,Rect2(34,15,430,62),"Where to?",32,INK,870)
	ui.label(page,Rect2(290,19,373,54),ui.home.name,18,SEA,770,HORIZONTAL_ALIGNMENT_RIGHT)
	var job=ui.data.get("employment")
	var business=ui.data.ownedRestaurants.front() if ui.data.ownedRestaurants else null
	var address=ui.data.get("housing")
	if job:
		row(0,"go_work","server","Go to work",job.restaurantName,game.clock_in_to_job.bind(job))
	elif business:
		row(0,"go_work","owner","Go to work",business.name,game.travel_to_work.bind(business.id,""))
	else:
		row(0,"go_work","server","Find work","Explore local restaurants",game.show_find_work)
	row(1,"dine","guest","Dine out","Choose a restaurant" if job else "Requires a local job",ui.open_district.bind(ui.home,"Back to destinations"))
	if address and game.car_context.originId==address.get("siteId",""):
		row(2,"go_home","home","Get out at home",address.name+"   ·   "+address.regionName,game.leave_vehicle)
	elif address:
		row(2,"go_home","home","Go home",address.name+"   ·   "+address.regionName,go_home)
	else:
		row(2,"go_home","home","Find a home","Tour, rent or buy",ui.open_housing)
	var count:=int(ui.data.get("homeInvites",0))
	var message:="Invitations and keys" if not count else ("%d invitation"%count if count==1 else "%d invitations"%count)
	row(3,"friends","player","Visit friends",message,ui.open_housing.bind("","",true))
	row(4,"drive","car","Drive around","Explore the district",drive)
	quick=ui.panel(self,Rect2(819,795,699,76),Color("155d86"),38)
	for i in 3:
		var entry:Array=[["World","earth",game.navigate_to.bind(game.show_market_screen)],["Group up","player",ui.open_team],["Settings","info",ui.settings]][i]
		var action:Button=ui.button(quick,Rect2(8+i*230,8,223,60),"    "+entry[0],entry[2],Color("155d86"),WHITE,18,entry[1])
		UI.skin(action,Color("155d86"),Color.TRANSPARENT,Color("206993"),30)
	select(game.car_context.get("managing",false))

func row(index:int,key:String,icon:String,title:String,subtitle:String,action:Callable) -> void:
	var button:Button=ui.button(page,Rect2(26,83+index*97,647,86),"",action,LIME if index==0 else PALE,INK,19,"",25)
	ui.controls[key]=button
	ui.mark(button,17,14,58,icon,Color("d7f89e") if index==0 else WHITE,INK if index==0 else SEA)
	ui.label(button,Rect2(93,9,488,37),title,23,INK,830)
	ui.label(button,Rect2(94,45,488,30),subtitle,17,SEA if index==0 else MID,640)
	UI.mark(button,"right",590,29,28,INK if index==0 else SEA)

func select(managing:bool) -> void:
	# The world map rebuilds this page on return. Keep the original tab
	# until the player actually gets out of this car.
	if game.get("car_context"):game.car_context.managing=managing
	tools.visible=managing
	page.visible=not managing
	quick.visible=not managing
	if ui.controls.has("back"):
		ui.controls.back.tooltip_text="Back to destinations" if managing else "Get out"
	for b:Button in [destinations,manage]:
		var selected:bool=b==manage if managing else b==destinations
		UI.skin(b,WHITE if selected else Color("155d86"),Color.TRANSPARENT,WHITE if selected else Color("206993"),30)
		for state in ["normal","hover","pressed","focus"]:
			b.add_theme_color_override("font_"+("" if state=="normal" else state+"_")+"color",INK if selected else WHITE)

func go_home() -> void:
	var home:Dictionary=ui.data.housing
	var id:String=ui.data.character.id
	game.choose_trip({"kind":"home","id":home.get("siteId",""),"name":home.name,"ownerId":id,"regionId":home.regionId},game.open_address.bind(home.regionId,id))

func drive() -> void:
	game.choose_trip({"kind":"roam","regionId":ui.home.id,"name":ui.home.name},Callable())
