extends SceneTree
## Replay a vacancy taken while the applicant is choosing. No profile or server.
const UI=preload("res://scripts/atlas_ui.gd")
const District=preload("res://scripts/district_explorer.gd")
const Career=preload("res://scripts/career_view.gd")
var api
var bootstrap:={"character":{"activeRoleId":"chef"},"ownedRestaurants":[],"employment":null}
var board:=District.new()
var refreshes:=0
var visits:=0
var joined:=""
var unavailable:=false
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

func _initialize() -> void:
	run.call_deferred()

func clock_in_to_job(_job) -> void:pass

var joined_size:=0
func join_shift(id:String,kind:String,role:String,count:=2) -> void:
	joined_size=count
	assert(kind=="guest" and role.is_empty())
	joined=id

func get_json(route:String,reply:Callable) -> void:
	if route=="/v1/world":
		refreshes+=1
		reply.call(true,{"countries":[]},200)
	else:
		assert(route=="/v1/regions/us/restaurants")
		reply.call(true,{"restaurants":[venue.duplicate(true)]},200)

func post_json(route:String,data:Dictionary,reply:Callable) -> void:
	if route=="/v1/restaurants/npc1/visit":
		assert(data=={"partySize":1})
		visits+=1
		if unavailable:
			venue.liveShift={"id":"prep"}
			reply.call(false,{"error":{"message":"The crew is getting ready."}},409)
		else:reply.call(true,{"id":"walk-in"},200)
		return
	assert(route=="/v1/restaurants/npc1/apply" and data.roleId=="dishwasher")
	venue.jobOpenings=[]
	reply.call(false,{"error":{"message":"That job isn’t open."}},409)

func save(title:String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty():return
	for frame in 5:await process_frame
	await RenderingServer.frame_post_draw
	var path:=OS.get_cmdline_user_args()[0]
	if root.get_texture().get_image().save_png(path.path_join(title+".png"))!=OK:quit(1)

func run() -> void:
	api=self
	root.content_scale_size=Vector2i(610,860)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var host:=Career.new()
	host.game=self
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
	board.refresh()
	board.controls.visit.pressed.emit()
	board.controls.sizes[15].pressed.emit()
	assert(board.party_size==16)
	board.controls.confirm.pressed.emit()
	assert(joined_size==16)
	assert(visits==2 and joined=="live" and board.region.sites[0].serving)
	bootstrap.employment={"restaurantId":"npc1"}
	board.select_site(0)
	assert(board.controls.work.text=="Clock in")
	bootstrap.employment=null
	venue.isNpc=false
	venue.liveShift=null
	venue.serving=false
	venue.jobOpenings=null
	board.refresh()
	assert(board.report.text.contains("0 open") and not board.controls.has("visit"))
	await save("player")
	board.controls.work.pressed.emit()
	assert(board.roles.size()==6 and board.role=="chef" and not board.roles.has("owner"))
	await save("player-jobs")
	venue.liveShift={"id":"player-live"}
	venue.serving=true
	board.controls.cancel.pressed.emit()
	board.refresh()
	board.controls.visit.pressed.emit()
	board.controls.confirm.pressed.emit()
	assert(visits==2 and joined=="player-live")
	print("Verified vacancies, 409s, existing hire, idle and live NPC visits, prep gate and player venues")
	quit(0)
