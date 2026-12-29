extends "check-city-client.gd"
## Use the normal sign, Maps and door controls on either side of an update.
var stage:=OS.get_environment("HOME_STAGE")
var lot_id:=OS.get_environment("HOME_LOT")
var address:=OS.get_environment("HOME_ADDRESS")

func verify_sign(city,lot:Dictionary) -> void:
	var board=city.district.parcels.boards[lot_id]
	var sides:=[]
	for part in board.get_children():
		if part is Label3D and part.text==address:sides.append(signf(part.position.z))
	assert(sides.size()==2 and sides.has(1.) and sides.has(-1.),address)
	assert(city.district.flat(board.position).distance_to(Vector2(lot.sign[0],lot.sign[1]))<.01)

func maps(city,lot:Dictionary,owner:bool) -> void:
	key(KEY_M)
	var atlas=game.directory_view.launcher.body
	check_addresses(city,atlas,lot)
	for term:String in ["My home",address] if owner else [address]:
		atlas._results(term)
		var match_row:Button=atlas.rows.get_child(0)
		assert(address in match_row.text)
		if owner:assert(match_row.text=="My home\n"+address)
		else:assert("My home" not in match_row.text)
		match_row.pressed.emit()
		assert(atlas.chosen.id==lot_id and atlas.preview and not atlas.route.disabled)
		assert(atlas.preview[-1].distance_to(Vector2(lot.sign[0],lot.sign[1]))<.01)
	atlas.route.pressed.emit()
	assert(not game.directory_view and city.destination.id==lot_id and city.destination.address==address)

func run() -> void:
	assert(DisplayServer.get_name()=="headless")
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.load_bootstrap()
	while not is_instance_valid(game.city) or game.city.pending:await process_frame
	var city=game.city
	assert(city.connected,city.notice.text)
	var lot:Dictionary=city.parcels.values().filter(func(p):return p.id==lot_id)[0]
	assert(lot.address==address)
	if stage=="buy":
		assert(city.nearest_sign().id==lot_id)
		verify_sign(city,lot)
		maps(city,lot,false)
		var market=await inspect(city,lot)
		assert(market.parcel.address==address)
		market.controls.buy.pressed.emit()
		market.controls.confirm.pressed.emit()
		while game.directory_view or not city.owned:await process_frame
		assert(city.owned.id==lot_id and game.bootstrap.housing.address==address)
	else:
		var mine:=stage=="owner"
		var allowed:=stage!="locked"
		var home:Dictionary=city.homes.filter(func(h):return h.siteId==OS.get_environment("HOME_SITE"))[0]
		assert(home.address==address and home.mine==mine and home.accessible==allowed)
		assert(home.has("layout")==allowed)
		if mine:assert(game.bootstrap.housing.address==address and city.owned.id==lot_id)
		if lot.model=="studio":verify_sign(city,lot)
		else:assert(not city.district.parcels.boards.has(lot_id))
		maps(city,lot,mine)
		var porch:Vector2=city.player
		assert(city.district.tours.has(lot_id)==allowed)
		for i in 24:city.district.tick(porch,.02,city.camera)
		assert(walk(city,porch+Vector2.UP*1.45)==allowed)
		if allowed:
			assert(city.visiting()==home.siteId)
			assert(walk(city,porch))
		else:assert(not city.visiting())
	print("Home update passed ",stage," ",address)
	await finish()
