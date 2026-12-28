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
	# These are the actual shader bytes. A lamp emits at zero while clear
	# glass at 135 skips texture detail without lighting up at dusk.
	var cache:=[{},{}]
	var tags=Street.Block.Surfaces.Tag
	# One repainted pigment for each role, including the old lamp, bark
	# and grass tints. A plain panel must never pick up a special finish.
	var roles:={tags.LAWN:8,tags.PAVING:16,tags.ASPHALT:24,tags.GRAVEL:32,
		tags.WOOD:40,tags.TILE:48,tags.SLATE:56,tags.SAND:64,tags.BRICK:72,
		tags.METAL:80,tags.BARK:120,tags.FABRIC:128,tags.CLEAR:135,tags.LAMP:0,
		tags.ENAMEL:209,tags.BRUSHED:210,tags.RUBBER:211,tags.DISPLAY:212,tags.MOULDING:213}
	for color in ["ffda81","40606c","698d5c","715543","374953","b56c50"]:
		for tag:String in roles:
			var tint:=Street.Block.instance_color(color+tag,false,cache)
			check(roundi(tint.a*255.)==roles[tag],"Repaint changed finish "+color+tag)
		check(Street.Block.instance_color(color,false,cache).a==1.,"Untagged paint inferred a finish from its hue")
		check(Street.Block.wall_coat(5,color)==color+"48" and Street.Block.wall_coat(2,color)==color,"Repaint changed brick or plaster")
	for pigment in ["4d7181","557987","4c626e","b4765c"]:
		for finish in [[-3,0],[-2,135],[8,72],[15,128],[4,40]]:
			var swatch:=Street.Block.Surfaces.swatch(pigment,finish[0])
			var window:=Street.Block.instance_color(swatch,false,cache)
			check(roundi(window.a*255.)==finish[1],"A reused tint changed finish "+swatch)
	for sample in [[Street.Block.LIGHT,0],[Street.Block.GLASS,135],[Street.Block.WOOD,40],["65635450",80]]:
		var tint:=Street.Block.instance_color(sample[0],false,cache)
		var expected:=Color(sample[0]).srgb_to_linear()
		check(roundi(tint.a*255.)==sample[1] and tint.is_equal_approx(Color(expected,tint.a)),"Palette changed finish or pigment "+sample[0])
		var crown:=Street.Block.instance_color(sample[0],true,cache)
		check(roundi(crown.a*255.)==112,"A reused tint changed a leaf to glass")
	var block:=Street.Block.new()
	for lit in [false,true]:
		var shop:={"style":1,"name":"Diner","kind":"scenery","facing":1,"lit":lit}
		var glass:=block.LIGHT if lit else block.GLASS
		block.window(0.,1.,0.,1.,1.5,glass,block.WHITE)
		var design:=Street.Block.Architecture.new(block,shop,"us-mid-atlantic",Vector3.ZERO,1.,block.WHITE,block.INK,glass)
		design.skyline()
		var panes:=0
		var eaves:=0
		for i in block._boxes.size():
			var hue:String=block._boxes[i][1]
			if hue.left(6) in ["9ba6ad","d4d9d2"]:
				eaves+=1
				check(roundi(Street.Block.instance_color(hue,false,cache).a*255.)==80,"Diner eaves lost their steel finish")
			if hue!=glass and not hue.begins_with("557987"):continue
			panes+=1
			var panel:=Street.Block.instance_color(hue,false,cache)
			check(roundi(panel.a*255.)==(0 if lit else 135),"Street and rooftop glass must respect the same occupancy")
		check(panes==2 and eaves==2,"Missing storefront, roof lantern or eaves")
		block._boxes.clear()
	var works:={"style":1,"name":"Smokehouse","kind":"scenery","facing":1}
	Street.Block.Architecture.new(block,works,"us-mid-atlantic",Vector3.ZERO,1.,block.WHITE,block.INK,block.GLASS).skyline()
	var bays:=0
	for i in block._boxes.size():
		var hue:String=block._boxes[i][1]
		if not hue.begins_with("67909e"):continue
		bays+=1
		check(roundi(Street.Block.instance_color(hue,false,cache).a*255.)==135,"Clerestory glass lost its clear finish")
	check(bays==3,"Missing clerestory windows")
	block._boxes.clear()
	var original:={}
	for extra in [false,true]:
		if extra:block._box(0.,0.,0.,1.,1.,1.,block.WHITE)
		block._building(1.,-10.,false)
		var lit_count:=0
		for row in block._boxes:
			var hue:String=row[1]
			if hue.left(6) not in Street.Block.WINDOWS:continue
			var code:=roundi(Street.Block.instance_color(hue,false,cache).a*255.)
			check(code in [0,135],"Missing window finish")
			if code==0:lit_count+=1
			if extra:check(original.get(row[0].origin)==code,"A trim piece changed the lights next door")
			else:original[row[0].origin]=code
		check(original.size()==8 and lit_count>0 and lit_count<8,"Missing lit or unlit house windows")
		block._boxes.clear()
	block._building(0.,0.,false)
	var doors:=0
	var roofs:=0
	for i in block._boxes.size():
		var row:Array=block._boxes[i]
		var size:Vector3=row[0].basis.get_scale()
		var packed:=Street.Block.instance_color(row[1],false,cache)
		if is_equal_approx(size.y,2.24):
			doors+=1
			check(roundi(packed.a*255.)==40,"Painted door inherited fabric")
		if is_equal_approx(size.z,7.44):
			roofs+=1
			check(roundi(packed.a*255.)==56,"Pitched roof inherited fabric")
	check(doors==2 and roofs==2,"Missing doors or roof slopes")
	block.free()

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
