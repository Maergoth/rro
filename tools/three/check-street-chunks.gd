extends "check-commute-street.gd"
## Exercise the actual HTTP completion handler and travel sequence guard.
## Hold connections on loopback, injecting deterministic out-of-order replies.
const Api=preload("res://scripts/api_client.gd")
const Trip=preload("res://scripts/travel.gd")
var replies:=[]

func deliver(request:HTTPRequest,body:PackedByteArray) -> void:
	request.cancel_request()
	request.request_completed.emit(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),body)

func received(ok:bool,data:Dictionary,_status:int) -> void:
	replies.append([ok,data])

func check_batches() -> void:
	var palette:=["ffda81","4d7181","698d5c","557987","926244","40606c","b4765c"]
	for foliage in [true,false]:
		var cache:=[{},{}]
		for n in 60:
			var hex:String=palette[n%palette.size()]
			var tone:=Color(hex).srgb_to_linear()
			var kind:=Street.Block.surface_kind(hex,foliage,n)
			if kind==Street.Block.Surfaces.CLEAR:tone.a=0.
			elif kind!=-1:tone=Street.Block.Surfaces.tagged(tone,kind)
			check(Street.Block.instance_color(hex,foliage,n,cache)==tone,"Cached finish changed the colour or material")

func run() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	check_batches()
	var server:=TCPServer.new()
	assert(server.listen(0,"127.0.0.1")==OK)
	var api:=Api.new()
	root.add_child(api)
	api.server_url="http://127.0.0.1:%d"%server.get_local_port()
	var trip:=Trip.new()
	root.add_child(trip)
	trip.game={"api":api}
	var data:=fixture(8.)
	data.width=480
	data.depth=480
	data.vehicle=""
	trip.region=data.regionId
	var street:=make(data)
	street.activity.set_process(false)
	trip.street=street
	var packet:={"chunks":data.chunks}
	var stale:=JSON.stringify(packet).to_utf8_buffer()
	var lot:Dictionary=data.chunks[4].buildings[0]
	lot.name="Newest"
	var key:=Street.Preparation.cell(lot)
	var latest:=JSON.stringify(packet).to_utf8_buffer()
	lot.name=""
	check(stale.size()>32768,"Fixture must exercise background parsing")
	trip.stream(170.,170.)
	var older:HTTPRequest=api.get_child(-1)
	trip.stream(170.,170.)
	var newer:HTTPRequest=api.get_child(-1)
	deliver(newer,latest)
	deliver(older,stale)
	check(street.map_blocks[key][0].name=="","Large reply blocked the current frame")
	while api.get_child_count():await process_frame
	check(street.map_blocks[key][0].name=="Newest","Wrong street data after a superseded chunk")
	check(street.pending.has(key),"Changed lot missed the streaming queue")
	street.stream()
	check(street.batches.has(key),"Updated block failed to rebuild")
	# Short replies and unrelated paths retain their synchronous callbacks.
	api.post_json(Trip.PATH,{"action":"chunks"},received)
	deliver(api.get_child(-1),'{"chunks":[]}'.to_utf8_buffer())
	check(replies.size()==1 and replies[0][0] and replies[0][1].chunks.is_empty(),"Small chunk dispatch changed")
	replies.clear()
	api.post_json(Trip.PATH,{"action":"places"},received)
	deliver(api.get_child(-1),latest)
	check(replies.size()==1 and replies[0][0] and replies[0][1].chunks.size()==9,"Ordinary HTTP dispatch changed")
	api.request_json(Trip.PATH,HTTPClient.METHOD_POST,{"action":"chunks"},received,true)
	deliver(api.get_child(-1),(" ".repeat(33000)+"{").to_utf8_buffer())
	while api.get_child_count():await process_frame
	check(replies.size()==2 and not replies[1][0] and replies[1][1].has("error"),"Malformed district bypassed normal error handling")
	# Leaving while a worker owns bytes must not call a retired trip or
	# dispatch a partially decoded dictionary into the next street.
	api.post_json(Trip.PATH,{"action":"chunks"},received)
	deliver(api.get_child(-1),latest)
	api.free()
	trip.free()
	street.free()
	server.stop()
	await process_frame
	check(replies.size()==2,"Cancelled district response reached a caller")
	print("Street chunk checks ",errors," · ",latest.size()," bytes")
	quit(0 if errors.is_empty() else 1)
