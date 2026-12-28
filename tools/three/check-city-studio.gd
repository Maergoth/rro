extends SceneTree
## Reuse the surveyed lot and public dining room from check-city-access.mjs.
## Drive the real street controller with delayed acknowledgements and a
## controllable studio close event. Never access a live character.
class Client extends Control:
	var api:=self
	var phone_services
	var bootstrap:={"ownedRestaurants":[]}
	var requests:Array=[]
	var studio:=""
	var done:Callable

	func post_json(path:String,body:Dictionary,callback:Callable) -> void:
		requests.append({"path":path,"body":body,"callback":callback})

	func request_json(path:String,_method:int,body:Dictionary,callback:Callable,_quiet:bool) -> void:
		post_json(path,body,callback)

	func open_city_studio(id:String,on_closed:Callable) -> void:
		studio=id
		done=on_closed

	func reply(path:String,data:Dictionary,ok:=true) -> void:
		assert(requests.size()==1 and requests[0].path==path,path)
		requests.pop_front().callback.call(ok,data,200 if ok else 409)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	create_timer(20.).timeout.connect(quit.bind(1))
	run.call_deferred()

func build(city) -> void:
	var key:=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_B
	city._unhandled_key_input(key)

func run() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../run/world-pass/city-access/scene.json"))
	var city:=preload("res://scripts/city_play.gd").new()
	var game:=Client.new()
	root.add_child(game)
	game.add_child(city)
	city.set_process(false)
	var id:String=data.trip.restaurantId
	var region:String=data.project.region
	var address:Dictionary=data.trip.access
	var front:={"restaurantId":id,"venue":data.trip.venue,"name":data.trip.name,"access":address,"built":true}
	data.project.walks=[front]
	data.revision=data.project.revision
	data.spawn={"x":address.path[-1][0],"z":address.path[-1][1],"y":address.padCm*.01,"yaw":0.}
	city.setup(game,region)
	game.reply(city.PATH,data)
	city.update_hud(.1)
	assert(not city.hint.text.contains("Build restaurant"))
	build(city)
	assert(not game.requests and not game.studio)
	game.bootstrap.ownedRestaurants=[{"id":"second","regionId":region},{"id":id,"regionId":region}]
	city.update_hud(.1)
	assert(city.hint.text.contains("Build restaurant"))
	var gate:=city.player
	var pad:Dictionary=data.project.pads[int(data.trip.venue.cell)]
	city.owned=pad
	game.bootstrap.housing={"tenure":"owned"}
	city.update_hud(.1)
	assert(city.hint.text.contains("Build here") and not city.hint.text.contains("Build restaurant"))
	build(city)
	assert(not city.studio_site)
	game.reply(city.PATH,{},false)
	city.owned={}
	city.district.gallery+=2.6
	build(city)
	assert(not game.requests,"An upstairs location does not qualify")
	city.district.gallery-=2.6
	city.player=city.district.point(address.entrance)
	build(city)
	assert(not game.requests,"Road outside the lot must not open the studio")
	city.player=gate
	build(city)
	assert(game.requests[0].body.mode=="foot")
	game.reply(city.PATH,{},false)
	assert(not game.studio and not city.pending and not city.studio_site)
	build(city)
	game.reply(city.PATH,{"walks":[]})
	assert(not game.studio and not city.busy,"Do not open a replaced lot")
	var vacant:=front.duplicate()
	vacant.built=false
	city.service.sync({"walks":[vacant]})
	city.route_to({"id":id})
	assert(city.destination.id==id)
	build(city)
	game.reply(city.PATH,{"walks":[vacant]})
	assert(game.studio==id and city.busy and not city.visible and not city.captured)
	var prior:=city.district.dining
	var camera:=city.camera
	game.done.call()
	assert(city.visible and city.captured and not city.busy)
	game.reply(city.PATH,{"walks":[front]})
	var revised:Dictionary=data.trip.room.duplicate(true)
	revised.restaurant.name="Updated floor"
	game.reply("/v1/restaurants/%s/front-room"%id,{},false)
	assert(city.service.refresh_id==id and not city.busy)
	city.service.sync({"walks":[front]})
	game.reply("/v1/restaurants/%s/front-room"%id,revised)
	assert(city.district.dining!=prior and city.service.observer.staged==city.district.dining)
	assert(city.district.trip.room.restaurant.name=="Updated floor" and city.district.project.walks[0].built)
	assert(city.camera==camera and city.player==gate and not city.service.refresh_id)
	city.player=city.district.service_door-city.district.front*.45
	assert(city.service.owned_site()==id)
	var inside:=city.player
	build(city)
	game.reply(city.PATH,{})
	game.done.call()
	game.reply(city.PATH,{"walks":[front]})
	game.reply("/v1/restaurants/%s/front-room"%id,revised)
	assert(city.player==inside and city.camera==camera)
	city.connected=false
	game.free()
	await process_frame
	print("Regional restaurant studio location, ownership, cancellation and return passed")
	quit()
