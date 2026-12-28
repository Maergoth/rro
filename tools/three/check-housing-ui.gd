extends SceneTree
## Generate fixture responses with node tools/three/home-fixtures.mjs.
## No server or saved profile is used by this replay.
class PendingApi:
	extends RroApiClient
	var path_now:String
	var body:Dictionary
	var reply:Callable
	var owned:Dictionary={}
	var posts:=0
	func get_json(path:String,callback:Callable) -> void:
		path_now=path
		reply=callback
	func post_json(path:String,payload:Dictionary,callback:Callable) -> void:
		if path=="/v1/housing/visits":
			if payload.action!="leave":
				callback.call(true,{"data":owned,"people":[],"version":owned.version,"access":"owner","canMove":true,"visitId":"test"},200)
			return
		posts+=1
		path_now=path
		body=payload
		reply=callback
	func send(result:Dictionary,code:=200) -> void:
		if result.get("home"):owned=result
		var response:=reply
		reply=Callable()
		response.call(code==200,result,code)

class Offline:
	extends "res://scripts/main.gd"
	var outside_region:=""
	func step_outside(_address:String,region:String,_parked:={},_outside=null,_resume:=false,_exit_door:={}) -> void:
		outside_region=region
	func choose_trip(_destination:Dictionary,direct:Callable) -> void:
		direct.call()
	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		api=PendingApi.new()
		add_child(api)
		phone_services=preload("res://scripts/phone_services.gd").new()
		api.add_child(phone_services)
		phone_services.setup(self)
		sound.library.clear()
		theme=make_theme()

var game:=Offline.new()
var files:=""
var output:=""

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	files=args[0] if args else ProjectSettings.globalize_path("res://../../run/housing-test")
	if args.size()>1:output=args[1]
	run.call_deferred()

func read_state(file:String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(files.path_join(file+".json")))

func choose_lot(market,api:PendingApi) -> void:
	var posted:=api.posts
	var selected:String=market.selected
	assert(not market.controls.has("buy") and not market.controls.has("loan") and not market.controls.has("rent"))
	market.controls.parcel.pressed.emit()
	assert(api.path_now.begins_with("/v1/housing/parcels?"))
	api.send({"size":market.state.parcelSizes[0],"cols":2,"rows":2,"rowAddresses":["101 Alder Street","102 Bay Street"],
		"vacant":[0,1,3],"listings":market.state.listings})
	market.picker.select(1)
	market.picker.controls.confirm.pressed.emit()
	assert(api.posts==posted and not market.prompt and not market.parcel and not market.street_offer)
	assert(game.outside_region==market.region_id and game.phone_services.pending.region==market.region_id)
	var route:Dictionary=game.phone_services.pending.place
	assert(route.kind=="pin" and route.name=="103 Alder Street" and route.realty.lot==1)
	# The mock does not stream the street. Re-open the market as the sign
	# does, with a fresh server quote for the addressed site.
	market.street_offer=route.realty
	var quote:Dictionary=market.state.duplicate(true)
	quote.streetParcel=quote.parcelSizes[0].merged({"lot":1,"address":route.name})
	market.refresh()
	assert(api.path_now.contains("&lot=1&shape=single"))
	api.send(quote)
	assert(market.selected==selected and market.controls.has("buy") and not market.controls.has("parcel"))
	assert(market.parcel.address=="103 Alder Street")

func reopen_after_sign(api:PendingApi,state:Dictionary):
	api.send(state)
	assert(api.path_now=="/v1/bootstrap")
	var updated:=profile()
	updated.housing=state.home
	updated.character.cashCents=state.cashCents
	api.send(updated)
	game.career_view.controls.Homes.pressed.emit()
	api.send(state)
	return game.career_view.housing_window

func check_flat_sign(world) -> void:
	var quote:=read_state("empty")
	quote.area="city"
	quote.streetParcel=quote.parcelSizes[0].merged({"lot":7,"address":"42 Test Avenue","availableUnits":[1.,3.],"sharedModel":"studio"})
	quote.listings=[quote.listings[0]]
	var api:=game.api as PendingApi
	var market:=preload("res://scripts/housing_market.gd").new()
	world.add_child(market)
	market.street_offer={"lot":7,"shape":"single","listingId":"studio","title":"Studio apartment"}
	market.setup(world,quote.regionId)
	api.send(quote)
	assert(market.controls.unit.text.contains("201"))
	market.controls.unit.pressed.emit()
	assert(market.controls.unit.text.contains("401"))
	market.controls.tour.pressed.emit()
	assert(api.path_now.ends_with("&preview=studio&apartmentFloor=3"))
	api.send({"error":{"message":"Try again"}},503)
	assert(market.controls.unit.text.contains("401"))
	market.controls.rent.pressed.emit()
	market.controls.confirm.pressed.emit()
	assert(api.body.apartmentFloor==3 and api.body.parcel.lot==7)
	market.free()
	api.reply=Callable()
	api.posts=0

func profile() -> Dictionary:
	var district:={"id":"us-mid-atlantic","name":"Mid-Atlantic","demand":82,"costIndex":71,"sites":[],"capacity":10,"restaurantCount":3,
		"service":{"localTime":"11:45","label":"Lunch","nextLabel":"Dinner","changeTime":"17:00","timeZone":"America/New_York"}}
	var coast:=district.merged({"id":"us-pacific-northwest","name":"Pacific Northwest"},true)
	return {"character":{"id":"fixture","homeRegionId":coast.id,"name":"Alex","appearance":{},"level":1,"draftRevision":1,"chooseTeam":false,
		"training":{"classLabel":"Chef","starter":false},"cashCents":25000000,"styleShop":{}},
		"ownedRestaurants":[],"inventory":{},"employment":null,"career":{"notice":"","aprBps":500,"accountCents":25000000,"streak":0},
		"world":{"calendar":{"month":1,"day":1,"year":2026,"season":"Winter"},"activeEvents":[],"countries":[{"id":"us","name":"United States","regions":[coast,district]}]}}

func shot(title:String) -> void:
	if DisplayServer.get_name()=="headless" or output.is_empty():return
	for frame in 5:await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(output.path_join(title+".png"))!=OK:quit(1)

func run() -> void:
	if not FileAccess.file_exists(files.path_join("empty.json")):
		push_error("Generate housing fixtures with node tools/three/home-fixtures.mjs")
		quit(1)
		return
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	var api:=game.api as PendingApi
	game.bootstrap=profile()
	game.show_market_screen(true)
	assert(not game.career_view.controls.has("Homes"))
	game.show_home()
	var dashboard=game.career_view
	assert(dashboard.controls.has("Homes"))
	dashboard.controls.Homes.pressed.emit()
	assert(api.path_now=="/v1/housing?regionId=us-pacific-northwest")
	dashboard.back()
	assert(not dashboard.sheet)
	dashboard.controls.World.pressed.emit()
	var world=game.career_view
	world.modulate.a=1.
	check_flat_sign(world)
	await shot("world")
	world.region_rows["us-mid-atlantic"].pressed.emit()
	world.controls.Homes.pressed.emit()
	var ui=world.housing_window
	assert(api.path_now=="/v1/housing?regionId=us-mid-atlantic")
	api.send({"error":{"message":"Try again."}},503)
	assert(ui.controls.has("retry") and ui.status.text=="Try again.")
	ui.controls.retry.pressed.emit()
	var empty:=read_state("empty")
	api.send(empty)
	assert(game.bootstrap.character.styleShop.wardrobe==empty.wardrobe)
	assert(ui.rows.size()==9 and ui.controls.has("route"))
	ui.controls.areas.city.pressed.emit()
	assert(api.path_now=="/v1/housing?regionId=us-mid-atlantic&area=city")
	api.send(empty.merged({"area":"city"},true))
	ui.controls.areas.suburb.pressed.emit()
	assert(api.path_now=="/v1/housing?regionId=us-mid-atlantic&area=suburb")
	api.send(empty)
	await shot("homes")
	assert(not ui.controls.has("tour") and ui.controls.has("route"))
	assert(not ui.builder and not ui.state.home and not ui.changed and api.posts==0)
	ui.rows.plot.pressed.emit()
	assert(not ui.controls.has("rent") and not ui.controls.has("buy") and ui.controls.has("route"))
	await shot("plot")
	ui.rows.loft.pressed.emit()
	choose_lot(ui,api)
	ui.controls.rent.pressed.emit()
	assert(ui.prompt)
	await shot("review")
	world.back()
	assert(not ui.prompt and api.posts==0 and ui.selected=="loft")
	ui.controls.rent.pressed.emit()
	ui.controls.confirm.pressed.emit()
	ui.controls.confirm.pressed.emit()
	world.back()
	assert(api.posts==1 and ui.busy and world.sheet)
	assert(api.path_now=="/v1/housing" and api.body=={"regionId":empty.regionId,"area":"suburb","version":empty.version,"action":"rent","listingId":"loft","parcel":{"lot":1,"shape":"single"},"expectedCents":-int(empty.listings[1].rentCents)})
	var rental:=read_state("loft")
	ui=reopen_after_sign(api,rental)
	world=game.career_view
	assert(ui.controls.has("leave") and ui.controls.has("visit") and ui.controls.has("build"))
	assert(ui.controls.build.text.contains("Furniture"))
	await shot("rental")
	ui.controls.buy.pressed.emit()
	ui.controls.confirm.pressed.emit()
	assert(api.body.action=="buy" and api.body.listingId=="loft" and api.body.version==rental.version)
	api.send({"error":{"message":"Balance changed."}},409)
	assert(api.path_now=="/v1/housing?regionId=us-mid-atlantic&area=suburb" and api.posts==2)
	api.send(rental)
	assert(ui.status.text=="Balance changed." and ui.controls.has("leave"))
	ui.controls.leave.pressed.emit()
	ui.controls.confirm.pressed.emit()
	assert(api.body.action=="move-out")
	var small:=empty.duplicate(true)
	small.cashCents=10
	api.send(small)
	assert(ui.controls.has("route") and not ui.controls.has("rent") and not ui.controls.has("buy"))
	ui.refresh()
	api.send(empty)
	ui.rows.cottage.pressed.emit()
	choose_lot(ui,api)
	ui.controls.buy.pressed.emit()
	ui.controls.confirm.pressed.emit()
	var furnished:=read_state("furnished")
	ui=reopen_after_sign(api,furnished)
	world=game.career_view
	assert(ui.controls.has("sell") and not ui.controls.has("rent"))
	await shot("owned")
	assert(ui.details.find_children("*","Label",true,false).any(func(l):return l.text.contains("Stamina") and l.text.contains("Charisma")))
	ui.controls.build.pressed.emit()
	assert(not ui.builder.touring and not ui.builder.view.eye_view)
	await shot("builder")
	ui.builder.nav.back.pressed.emit()
	await process_frame
	assert(not ui.builder)
	ui.controls.visit.pressed.emit()
	assert(not ui.builder.touring and ui.builder.view.eye_view)
	await shot("visit")
	ui.builder.unlock()
	ui.builder.nav.back.pressed.emit()
	await process_frame
	assert(not ui.builder and ui.state.home.id=="cottage")
	ui.rows.estate.pressed.emit()
	assert(ui.controls.has("manage") and ui.controls.has("route"))
	choose_lot(ui,api)
	ui.controls.loan.pressed.emit()
	assert(ui.prompt and not ui.busy)
	world.back()
	world.back()
	world.controls.Homes.pressed.emit()
	ui=world.housing_window
	api.send(furnished)
	ui.rows.estate.pressed.emit()
	ui.controls.manage.pressed.emit()
	assert(ui.selected=="cottage")
	ui.controls.sell.pressed.emit()
	ui.controls.confirm.pressed.emit()
	assert(api.body.action=="sell")
	var packed:=empty.duplicate(true)
	packed.inventory=read_state("estate").inventory
	api.send(packed)
	ui.controls.storage.pressed.emit()
	assert(ui.controls.has("bed"))
	await shot("storage")
	ui.controls.bed.pressed.emit()
	ui.controls.confirm.pressed.emit()
	assert(api.body.action=="sell-item" and api.body.itemId==packed.inventory.filter(func(item):return item.definitionId=="bed")[0].id)
	api.send(empty)
	assert(ui.tab=="storage" and not ui.controls.has("bed"))
	world.back()
	ui.rows.plot.pressed.emit()
	choose_lot(ui,api)
	ui.controls.buy.pressed.emit()
	ui.controls.confirm.pressed.emit()
	var plot:=read_state("plot")
	ui=reopen_after_sign(api,plot)
	world=game.career_view
	ui.controls.activity.pressed.emit()
	assert(ui.tab=="activity")
	await shot("activity")
	world.back()
	ui.controls.back.pressed.emit()
	assert(game.career_view.market.id=="us-mid-atlantic" and game.nav_stack.size()==2)
	game.career_view.back()
	assert(game.career_view.controls.Homes.text.strip_edges()=="My home")
	game.career_view.controls.Homes.pressed.emit()
	assert(api.path_now=="/v1/housing?regionId=us-mid-atlantic")
	api.send(plot)
	assert(game.career_view.housing_window.selected=="plot")
	game.career_view.back()
	assert(not game.career_view.sheet)
	game.career_view.controls.World.pressed.emit()
	world=game.career_view
	world.controls.Homes.pressed.emit()
	ui=world.housing_window
	var away:=plot.duplicate(true)
	away.regionId="us-pacific-northwest"
	for listing in away.listings:
		listing.regionId=away.regionId
		listing.regionName="Pacific Northwest"
	api.send(away)
	ui.rows.cottage.pressed.emit()
	ui.controls.manage.pressed.emit()
	assert(api.path_now=="/v1/housing?regionId=us-mid-atlantic&area=suburb")
	api.send(plot)
	assert(ui.selected=="plot" and ui.controls.has("sell"))
	world.back()
	assert(api.path_now=="/v1/housing?regionId=us-pacific-northwest&area=suburb")
	api.send(away)
	assert(ui.selected=="cottage" and ui.controls.has("manage"))
	world.back()
	assert(not world.sheet and world.globe.visible)
	world.controls.Homes.pressed.emit()
	ui=world.housing_window
	api.send(away)
	ui.rows.estate.pressed.emit()
	ui.controls.manage.pressed.emit()
	api.send(plot)
	ui.controls.sell.pressed.emit()
	ui.controls.confirm.pressed.emit()
	api.send(empty)
	assert(api.path_now=="/v1/housing?regionId=us-pacific-northwest&area=suburb")
	away.home=null
	api.send(away)
	assert(ui.selected=="estate" and ui.controls.has("route"))
	choose_lot(ui,api)
	ui.controls.rent.pressed.emit()
	ui.controls.confirm.pressed.emit()
	assert(api.body.regionId=="us-pacific-northwest" and api.body.listingId=="estate")
	game.free()
	await process_frame
	await process_frame
	print("Verified housing navigation, prices, conflicts, purchases, releases, bonuses, storage, receipts and regional return")
	quit(0)
