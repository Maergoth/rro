extends SceneTree
## Replay a vacancy taken while the applicant is choosing. No profile or server.
const UI=preload("res://scripts/atlas_ui.gd")
const District=preload("res://scripts/district_explorer.gd")
const Career=preload("res://scripts/career_view.gd")
var api
var bootstrap:={"character":{"activeRoleId":"chef","homeRegionId":"us","training":{"roles":[{"id":"chef","label":"Chef","branch":""}]}},
	"ownedRestaurants":[],"employment":null,"world":{"countries":[]}}
var board:=District.new()
var refreshes:=0
var visits:=0
var joined:=""
var unavailable:=false
var pending:Dictionary={}
var venue:={"id":"npc1","isNpc":true,"jobOpenings":["host-busser","dishwasher"],"cell":0,"serving":false,
	"name":"The Row","style":"Bistro","concept":"French","rating":4.2,"sanitation":97,"liveShift":null,
	"market":{"share":13.1,"covers":0,"estimatedCovers":7,"remaining":73,"budget":80},
	"location":{"demand":54,"competition":3,"costIndex":82,"propertyValueCents":4321600,
		"reputationGrade":"B","competitionBand":"Low","priceCents":2625},
	"staff":[{"roleId":"chef","name":"Riley Gray","npc":true,"level":4},
		{"roleId":"server","name":"Monica Graham","npc":true,"level":2},
		{"roleId":"cook","name":"Mel Watts","npc":true,"level":1}]}

class MapStub:
	func select(_cell:int) -> void:pass
	func setup(_region:Dictionary,_cell:int) -> void:pass

# Exercise navigation before the district request completes, without a live account.
class PendingApi:
	extends RroApiClient
	var requests: Array[String]=[]
	var reply: Callable
	func get_json(path: String,callback: Callable) -> void:
		requests.append(path)
		reply=callback
	func post_json(path: String,_body:Dictionary,callback: Callable) -> void:
		requests.append(path)
		reply=callback

class OfflineClient:
	extends "res://scripts/main.gd"
	var planned:Dictionary
	var arrival:Callable
	func _ready() -> void:
		api=PendingApi.new()
		api.recover_missing=missing_employer
		add_child(api)
		entering_career=false
	func choose_trip(destination:Dictionary,direct:Callable) -> void:
		planned=destination
		arrival=direct
	func open_city(region:String,plan:Dictionary={}) -> void:
		# Work routes now install a street destination. Only our explicit
		# host-stand step may request wages or join the crew at the door.
		planned=plan.merged({"regionId":region})
		arrival=work_at_door.bind(plan.work,plan.role,plan.crew)
	func arrive() -> void:
		var action:=arrival
		arrival=Callable()
		planned={}
		action.call()

func check_navigation() -> void:
	var game:=OfflineClient.new()
	root.add_child(game)
	var coast:={"id":"us-gulf-coast","name":"Gulf Coast","demand":82,"costIndex":71,"sites":[],"capacity":10,"restaurantCount":3}
	game.bootstrap={"character":{"homeRegionId":coast.id,"phone":true,"name":"Alex","appearance":{},"level":1,"training":{"classLabel":"Chef"},"cashCents":500_000},
		"ownedRestaurants":[],"employment":null,"career":{"notice":"","aprBps":500,"balance":"Account","accountCents":500_000,"streak":0},
		"world":{"calendar":{"month":1,"day":1,"year":2026,"season":"Winter"},"activeEvents":[],"countries":[{"id":"us","name":"United States","regions":[coast]}]}}
	game.show_home()
	var home=game.career_view
	home.controls.work.pressed.emit()
	assert(home.board.region.id==coast.id and not home.globe and game.nav_stack.size()==1)
	home.board.back.pressed.emit()
	assert(not home.sheet and game.career_view==home)
	home.controls.World.pressed.emit()
	var world=game.career_view
	assert(world.globe and not world.board and game.nav_stack.size()==2)
	world.pick.pressed.emit()
	world.board.back.pressed.emit()
	assert(not world.sheet and game.career_view==world)
	check_closure(game,coast)
	check_work_routes(game,coast)
	game.free()

func check_closure(game:OfflineClient,coast:Dictionary) -> void:
	var api_stub:=game.api as PendingApi
	var profile:=game.bootstrap.duplicate(true)
	profile.character.merge({"draftRevision":1,"chooseTeam":false,"activeRoleId":"server"})
	profile.character.training.merge({"starter":false,"roles":[{"id":"server","label":"Server","branch":""}]})
	profile.inventory={}
	profile.employment={"restaurantId":"npc1","restaurantName":"Harbor Light Grill","regionId":coast.id,"roleId":"server","rating":2.0}
	profile.world.countries[0].regions[0].sites=[{"id":"npc1","location":{}}]
	var closed:=profile.duplicate(true)
	closed.employment=null
	closed.employerClosure={"restaurantName":"Harbor Light Grill","reason":"Guest ratings fell below 2.1."}
	closed.world.countries[0].regions[0].sites=[]
	for operation in ["wages","shifts","crew","world"]:
		game.bootstrap=profile.duplicate(true)
		game.show_home()
		var home=game.career_view
		assert(home.controls.work.text=="Go to work")
		assert(not api_stub.recover_missing.call("/v1/crew"))
		assert(not api_stub.recover_missing.call("/v1/restaurants/other/wages"))
		api_stub.requests.clear()
		if operation=="world":
			home._process(31.)
			assert(api_stub.requests==["/v1/world"])
			api_stub.reply.call(true,closed.world,200)
		else:
			if operation!="crew":
				home.controls.work.pressed.emit()
				assert(api_stub.requests.is_empty() and not home.team_room)
				assert(game.planned=={"work":"npc1","role":"server","crew":false,"regionId":coast.id})
				game.arrive()
				home=game.career_view
				assert(home.team_room.at_door and not game.travel)
				assert(api_stub.requests==["/v1/restaurants/npc1/wages"])
				if operation=="shifts":
					api_stub.reply.call(true,{"rates":{"server":1500}},200)
					home.team_room.open_button.pressed.emit()
					assert(not game.planned)
					assert(api_stub.requests.back()=="/v1/restaurants/npc1/shifts")
			assert(api_stub.recover_missing.call("/v1/restaurants/npc1/"+operation))
			assert(api_stub.recover_missing.call("/v1/restaurants/npc1/wages"))
		assert(api_stub.requests.count("/v1/bootstrap")==1 and api_stub.requests.back()=="/v1/bootstrap")
		game.shop_return={"house":"npc1","role":"server","hours":1}
		api_stub.reply.call(true,closed.duplicate(true),200)
		var fresh=game.career_view
		assert(not fresh.team_room and api_stub.requests.back()=="/v1/bootstrap")
		assert(fresh.controls.job_title.text=="Harbor Light Grill closed")
		assert(fresh.controls.job_info.text==closed.employerClosure.reason)
		assert(fresh.controls.team.text=="Group up" and fresh.controls.work.text=="Find work")
		fresh.controls.work.pressed.emit()
		assert(fresh.board.region.id==coast.id)
	print("Verified closed employer recovery on wages, shift open, crew and district refresh")

func check_work_routes(game:OfflineClient,coast:Dictionary) -> void:
	var api_stub:=game.api as PendingApi
	var data:=game.bootstrap
	data.employment={"restaurantId":"npc1","restaurantName":"The Row","regionId":coast.id,"roleId":"server","rating":3.5}
	game.board_vehicle(coast.id,"house",{},"bike")
	api_stub.requests.clear()
	game.career_view.controls.go_work.pressed.emit()
	assert(game.planned.work=="npc1" and not game.career_view.team_room and not api_stub.requests)
	game.arrive()
	assert(game.career_view.team_room.at_door and api_stub.requests==["/v1/restaurants/npc1/wages"])
	# Parking at the restaurant is not a host-stand interaction.
	game.board_vehicle(coast.id,"npc1",{},"bike")
	api_stub.requests.clear()
	game.career_view.controls.go_work.pressed.emit()
	assert(game.planned.work=="npc1" and not game.career_view.team_room and not api_stub.requests)
	game.arrive()
	assert(game.career_view.team_room.at_door and api_stub.requests==["/v1/restaurants/npc1/wages"])
	data.employment=null
	data.ownedRestaurants=[{"id":"bistro","name":"Bistro","regionId":coast.id,"treasuryCents":35000}]
	data.opening={"open":true}
	data.career.debtCents=0
	game.board_vehicle(coast.id,"house",{},"bike")
	api_stub.requests.clear()
	game.career_view.controls.go_work.pressed.emit()
	assert(game.planned.work=="bistro" and not game.career_view.team_room and not api_stub.requests)
	game.arrive()
	assert(game.career_view.team_room.at_door and api_stub.requests==["/v1/crew"])
	api_stub.reply.call(true,{"joined":false},200)
	assert(game.career_view.team_room.titleholder and game.career_view.team_room.duty_buttons.has("server"))
	data.ownedRestaurants=[]
	game.show_home()
	api_stub.requests.clear()
	game.career_view.controls.team.pressed.emit()
	var crew:={"joined":true,"leader":false,"ready":false,"seat":"server","people":[],
		"house":{"id":"bistro","name":"Bistro","regionId":coast.id,"shiftId":null}}
	api_stub.reply.call(true,crew,200)
	var room=game.career_view.team_room
	assert(not room.ready_button and room.duty_buttons.is_empty() and not room.at_door)
	room.ready()
	room.clock_in()
	room.open_button.pressed.emit()
	assert(game.planned.work=="bistro" and api_stub.requests==["/v1/crew"])
	game.arrive()
	api_stub.reply.call(true,crew,200)
	room=game.career_view.team_room
	assert(room.at_door and room.ready_button and room.duty_buttons.has("server"))
	assert(api_stub.requests.back()=="/v1/restaurants/bistro/wages")
	print("Verified work routes for the employee, owner, crew and a car parked on site")

func _initialize() -> void:
	run.call_deferred()

func clock_in_to_job(_job) -> void:pass
func can_open_work_shop() -> bool:return false

var joined_size:=0
func join_shift(id:String,kind:String,role:String,count:=2) -> void:
	joined_size=count
	assert(kind=="guest" and role.is_empty())
	joined=id

func get_json(route:String,reply:Callable) -> void:
	if route=="/v1/crew":
		reply.call(true,{"joined":true,"leader":false,"ready":false,"seat":"chef","people":[],
			"house":{"id":"npc1","regionId":"jp","name":"The Row","shiftId":null}},200)
	elif route=="/v1/world":
		refreshes+=1
		reply.call(true,{"countries":[]},200)
	else:
		assert(route=="/v1/regions/us/restaurants")
		reply.call(true,{"restaurants":[venue.duplicate(true)],"application":pending.duplicate(),
			"jobScores":{"dishwasher":{"average":89.2,"samples":13}}},200)

func post_json(route:String,data:Dictionary,reply:Callable) -> void:
	if route=="/v1/restaurants/npc1/visit":
		assert(data=={"partySize":1})
		visits+=1
		if unavailable:
			venue.liveShift={"id":"prep"}
			reply.call(false,{"error":{"message":"The crew is getting ready."}},409)
		else:reply.call(true,{"id":"walk-in"},200)
		return
	if route=="/v1/character/withdraw-application":
		assert(data.id==pending.id)
		pending={}
		reply.call(true,{"ok":true},200)
		return
	assert(route=="/v1/restaurants/npc1/apply" and data.roleId=="dishwasher")
	if data.get("wait",false):
		pending={"id":"ticket","restaurantId":"npc1","roleId":"dishwasher","position":2,"total":3}
		reply.call(true,{"application":pending,"employment":null},202)
		return
	venue.jobOpenings=[]
	reply.call(false,{"error":{"message":"That job isn’t open."}},409)

func save(title:String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty():return
	for frame in 5:await process_frame
	await RenderingServer.frame_post_draw
	var path:=OS.get_cmdline_user_args()[0]
	if root.get_texture().get_image().save_png(path.path_join(title+".png"))!=OK:quit(1)

func check_capacity() -> void:
	var game:=OfflineClient.new()
	root.add_child(game)
	var host:=Career.new()
	host.game=game
	host.data=bootstrap
	root.add_child(host)
	host.set_process(false)
	UI.block(host,Rect2(0,0,1600,900),Color("b0dfef"))
	var listings:=[]
	var args:=OS.get_cmdline_user_args()
	if args and FileAccess.file_exists(args[0].path_join("work-map.json")):
		listings=JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("work-map.json")))
	else:
		var sample:={"region":{"id":"us","name":"Sample","market":{"cells":[]}},"restaurants":[]}
		for n in [32,102,256,184]:
			var cell:int=sample.restaurants.size()
			var house:=venue.duplicate(true)
			house.merge({"cell":cell,"name":"Room %d"%n,"seats":n,"areaSqFt":4500,"burners":8},true)
			sample.restaurants.append(house)
			sample.region.market.cells.append({"cell":cell,"x":.2+cell*.2,"y":.5,"resources":{},"forSale":false})
		listings.append(sample)
	for item in listings:
		var district:=District.new()
		UI.place(host,district,Rect2(0,0,1600,900))
		district.set_process(false)
		game.bootstrap=bootstrap.duplicate(true)
		game.bootstrap.character.homeRegionId=item.region.id
		district.setup(host,item.region,"Back")
		district.receive(true,item,200)
		var town=district.town
		assert(district.shortcuts.size()==item.restaurants.filter(func(v):return v.seats>=100).size())
		var last:=9999
		for cell in district.shortcuts:
			var seats:=int(town.shops[cell].seats)
			assert(seats>=100 and seats<=last)
			last=seats
			assert(town._at(town._point(cell)+Vector2(town._radius(cell)-1,0))==cell)
		town.zoom=3.
		town.pan=Vector2(700,480)
		town._position()
		var biggest:int=district.shortcuts.keys()[0]
		district.shortcuts[biggest].pressed.emit()
		assert(district.current==biggest and town.selected==biggest)
		assert(Rect2(Vector2.ZERO,town.size).has_point(town._point(biggest)))
		assert(district.sidebar.find_children("*","Label",true,false).any(func(node):return node.text.contains(" burners")))
		town.reset_view()
		if item.region.id=="us-mid-atlantic":await save("find-work")
		district.free()
	host.free()
	game.free()
	print("Verified large restaurant pins and shortcuts in ",listings.size()," districts")

func run() -> void:
	api=self
	check_navigation()
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	await check_capacity()
	root.content_scale_size=Vector2i(610,860)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var host:=Career.new()
	host.game=self
	host.data=bootstrap
	root.add_child(host)
	host.set_process(false)
	# Reproduce a local-time refresh with the venue already open.
	host.globe=WorldGlobe.new()
	host.add_child(host.globe)
	host.pick=Button.new()
	host.add_child(host.pick)
	var coast:={"id":"us","name":"Gulf Coast","demand":82,"costIndex":71,"sites":[]}
	host.nation={"id":"us","name":"United States","regions":[coast]}
	host.choose(coast)
	var original:=host.details
	var pane:=host.overlay()
	for i in 3:
		host.choose(coast)
		assert(host.details==original and original.get_index()<pane.get_index())
		assert(host.region_rows.size()==1)
	host.dismiss()
	host.globe.hide()
	host.details.hide()
	host.pick.hide()
	UI.block(host,Rect2(0,0,610,860),Color("b0dfef"))
	UI.place(host,board,Rect2(-975,-20,1600,900))
	board.set_process(false)
	board.ui=host
	board.game=self
	board.town=MapStub.new()
	board.region={"id":"us","market":{}}
	board.notice=Label.new()
	board.add_child(board.notice)
	board.report=Label.new()
	board.add_child(board.report)
	board.refresh()
	assert(board.ready_for_input and board.controls.has("work"))
	assert(board.report.text.contains("1 open") and not board.region.sites[0].serving)
	assert(board.sidebar.get_children().any(func(node):return node is Label and node.text.contains("7 guests estimated")))
	assert(board.sidebar.get_node("Hiring").get_child(-1).text.contains("Host / Busser"))
	var summary=District.Town.shop_summary(venue.location)
	assert(summary[1].contains("$43,216") and summary[1].contains("$26.25") and not summary[1].contains("pts"))
	assert(board.sidebar.find_children("*","Label",true,false).any(func(node):return node.text=="$43,216"))
	await save("details")
	bootstrap.character.homeRegionId="jp"
	board.select_site(0)
	assert(not board.controls.has("work") and not board.sidebar.has_node("Hiring") and not board.controls.has("visit"))
	board.jobs()
	assert(board.roles.is_empty() and not is_instance_valid(board.role_sheet))
	bootstrap.character.homeRegionId="us"
	board.select_site(0)
	board.controls.work.pressed.emit()
	assert(board.roles.keys()==["host-busser","dishwasher"])
	board.choose_role("chef")
	assert(board.role=="host-busser")
	board.roles.dishwasher.pressed.emit()
	await save("jobs")
	board.controls.hire.pressed.emit()
	assert(refreshes==2 and board.notice.text=="That job isn’t open.")
	assert(not board.controls.has("work") and board.role_sheet==null and board.roles.is_empty())
	assert(board.sidebar.get_node("Hiring").get_child(-1).text=="No openings")
	bootstrap.employment={"restaurantId":"elsewhere","regionId":"us"}
	board.select_site(0)
	board.controls.visit.pressed.emit()
	board.controls.confirm.pressed.emit()
	assert(visits==1 and joined=="walk-in")
	unavailable=true
	board.controls.visit.pressed.emit()
	board.controls.confirm.pressed.emit()
	assert(visits==2 and refreshes==3 and not board.controls.has("visit"))
	assert(board.notice.text=="The crew is getting ready.")
	board.visit_npc()
	assert(visits==2)
	venue.liveShift={"id":"live"}
	venue.serving=true
	bootstrap.character.homeRegionId="jp"
	board.refresh()
	board.controls.visit.pressed.emit()
	board.controls.sizes[15].pressed.emit()
	assert(board.party_size==16)
	board.controls.confirm.pressed.emit()
	assert(joined_size==16)
	assert(visits==2 and joined=="live" and board.region.sites[0].serving)
	bootstrap.employment={"restaurantId":"npc1"}
	board.select_site(0)
	assert(board.controls.work.text=="Go to work")
	bootstrap.employment=null
	venue.isNpc=false
	venue.liveShift=null
	venue.serving=false
	venue.jobOpenings=null
	board.refresh()
	assert(board.report.text.contains("0 open") and not board.controls.has("visit"))
	assert(not board.controls.has("work") and board.vacancies().is_empty())
	bootstrap.character.homeRegionId="us"
	venue.waitingRoles=["dishwasher"]
	board.refresh()
	board.controls.work.pressed.emit()
	board.roles.dishwasher.pressed.emit()
	assert(board.controls.rating.text.contains("89.2%") and board.controls.hire.text.contains("waitlist"))
	board.controls.hire.pressed.emit()
	assert(not pending.is_empty() and not bootstrap.employment)
	board.controls.work.pressed.emit()
	board.roles.dishwasher.pressed.emit()
	assert(board.controls.rating.text.contains("#2 of 3") and board.controls.hire.text.contains("Withdraw"))
	board.controls.hire.pressed.emit()
	assert(pending.is_empty())
	venue.erase("waitingRoles")
	board.refresh()
	board.select_site(0)
	await save("player")
	board.controls.work.pressed.emit()
	assert(board.roles.size()==6 and board.role=="chef" and not board.roles.has("owner"))
	await save("player-jobs")
	board.controls.cancel.pressed.emit()
	venue.barWells=1
	venue.hourlyCents={"server":1500,"bartender":3725}
	board.refresh()
	board.controls.work.pressed.emit()
	assert(board.roles.size()==7 and board.roles.has("bartender"))
	assert(board.roles.bartender.get_child(-1).text=="$37.25/hr")
	assert(board.roles.server.get_child(-1).text=="$15/hr + tips")
	assert(board.roles.bartender.get_rect().end.y<board.controls.hire.position.y)
	board.roles.bartender.pressed.emit()
	assert(board.role=="bartender" and "Bartender" in board.controls.hire.text)
	venue.liveShift={"id":"player-live"}
	venue.serving=true
	bootstrap.employment={"restaurantId":"elsewhere","regionId":"us"}
	board.controls.cancel.pressed.emit()
	board.refresh()
	board.controls.visit.pressed.emit()
	board.controls.confirm.pressed.emit()
	assert(visits==2 and joined=="player-live")
	bootstrap.employment=null
	host.open_team()
	var room=host.team_room
	assert(room.duty_buttons.is_empty() and not room.ready_button and not room.can_take_seat())
	room.ready()
	bootstrap.employment={"restaurantId":"npc1"}
	assert(room.can_take_seat())
	bootstrap.employment=null
	room.titleholder=true
	assert(room.can_take_seat())
	print("Verified local vacancies, 409s, remote visits, existing hires and crew restrictions")
	quit(0)
