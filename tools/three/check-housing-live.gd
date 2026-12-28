extends SceneTree
## Launched only by check-housing-live.mjs against a throwaway loopback server.
class Client:
	extends "res://scripts/main.gd"
	func choose_trip(_destination:Dictionary,direct:Callable) -> void:
		direct.call()
	func _ready() -> void:
		api=RroApiClient.new()
		api.server_url=OS.get_environment("RRO_TEST_URL")
		api.session_token=OS.get_environment("RRO_TEST_TOKEN")
		add_child(api)
		phone_services=preload("res://scripts/phone_services.gd").new()
		api.add_child(phone_services)
		phone_services.setup(self)
		sound.library.clear()
		theme=make_theme()

var game:=Client.new()

func _initialize() -> void:
	if not OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	run.call_deferred()

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.api.get_json("/v1/bootstrap",func(ok:bool,result:Dictionary,_code:int):
		assert(ok)
		game.bootstrap=result)
	while game.bootstrap.is_empty():await process_frame
	game.show_home()
	game.career_view.controls.Homes.pressed.emit()
	var market=game.career_view.housing_window
	while market.loading:await process_frame
	assert(market.selected=="studio")
	market.controls.parcel.pressed.emit()
	var picker=market.picker
	picker.choices.wide.pressed.emit()
	while picker.controls.confirm.disabled:await process_frame
	picker.controls.next.pressed.emit()
	var chosen:String=picker.address.text
	picker.controls.confirm.pressed.emit()
	var trip=game.travel
	while not is_instance_valid(trip.street):await process_frame
	var street=trip.street
	var requested:Dictionary=street.realty.selected
	assert(requested.shape=="wide" and not game.directory_view and not street.driving)
	var side:=-1. if fposmod(requested.point.y,40.)<20. else 1.
	street.position_2d=requested.point+Vector2(0,1.6*side)
	street.yaw=0. if side>0 else PI
	street.pitch=-.21
	street.stream()
	while not street.realty.target:
		await process_frame
		street.nearest()
	assert(street.realty.target==requested)
	street.interact()
	while not game.directory_view or game.directory_view.market.loading:await process_frame
	market=game.directory_view.market
	assert(market.parcel.shape=="wide" and market.parcel.address==chosen)
	var pavement:Vector2=street.position_2d
	market.controls.tour.pressed.emit()
	while game.directory_view:await process_frame
	assert(trip.tour and trip.street==street and street.position_2d==pavement)
	var tour=trip.tour
	var addressed:Dictionary=street.tour_place
	assert(addressed.address==chosen and addressed.parcelShape=="wide" and not addressed.mine)
	var key:=Vector2i(2,trip.threshold.staged.draft.entry.x)
	var gate:Transform2D=street.house_entrances(addressed)[key]
	street.position_2d=gate.origin+gate.y*.55
	street.yaw=-Vector2.UP.angle_to(-gate.y)
	street.pitch=0.
	street.update_camera()
	street.nearest()
	assert(street.nearby==addressed)
	street.interact()
	while not tour.builder:await process_frame
	assert(tour.builder.touring and not tour.builder.session and tour.builder.view.eye_view)
	tour.builder.view.exit_door=key
	tour.builder.exit_to_street()
	while tour.builder:await process_frame
	assert(street.visible and not street.frozen and trip.street==street)
	street.position_2d=pavement
	street.yaw=0. if side>0 else PI
	street.pitch=-.21
	street.update_camera()
	street.nearest()
	assert(street.realty.target==requested)
	street.interact()
	while not game.directory_view or game.directory_view.market.loading:await process_frame
	market=game.directory_view.market
	assert(market.parcel.address==chosen and market.selected=="studio")
	market.controls.rent.pressed.emit()
	market.controls.confirm.pressed.emit()
	while game.directory_view:await process_frame
	assert(not street.tour_place)
	assert(is_instance_valid(trip.street) and game.bootstrap.housing.address==chosen)
	game.show_home()
	game.career_view.controls.Homes.pressed.emit()
	market=game.career_view.housing_window
	while market.loading:await process_frame
	assert(market.state.home.tenure=="rent" and market.state.home.address==chosen)
	assert(not market.controls.has("exterior"))
	market.controls.build.pressed.emit()
	while market.busy:await process_frame
	var room=market.builder
	room.catalog.tabs.Garden.pressed.emit()
	var editor=room.garden
	assert(editor.tabs.Building.disabled)
	editor.controls.grounds.pressed.emit()
	editor.controls.designs.terrace.pressed.emit()
	room.back()
	assert(not room.dialog and not editor.draft.has("grounds"))
	editor.controls.grounds.pressed.emit()
	editor.controls.designs.orchard.pressed.emit()
	editor.controls.apply_grounds.pressed.emit()
	room.nav.undo.pressed.emit()
	assert(not editor.draft.has("grounds"))
	room.nav.redo.pressed.emit()
	editor.cards.roses.pressed.emit()
	editor.aim(Vector2i(1,2))
	editor.drop()
	room.nav.save.pressed.emit()
	while room.pending:await process_frame
	assert(room.draft.state.outside.exterior.objects.size()==1,room.notice)
	assert(room.looking and not room.building and not room.catalog.visible)
	room.select("piece","floor-lamp","")
	assert(room.piece.is_empty())
	var toggle:=InputEventKey.new()
	toggle.pressed=true
	toggle.keycode=KEY_B
	room._input(toggle)
	assert(room.building and room.catalog.visible)
	room.view.look(Vector2(0,150))
	room.select("piece","floor-lamp","")
	assert(room.issue.is_empty(),room.issue)
	room.click(true)
	assert(room.draft.costs==7500)
	room.save()
	while room.pending:await process_frame
	assert(not room.draft.dirty(),room.notice)
	assert(room.looking and not room.building and room.draft.state.bonuses.dexterity==.1)
	var first_id:String=room.draft.plan.objects[0].id
	var ref:WeakRef=weakref(room.view)
	room.unlock()
	room.back()
	await process_frame
	assert(ref.get_ref()==null)
	market.controls.buy.pressed.emit()
	market.controls.confirm.pressed.emit()
	while market.busy:await process_frame
	market.controls.build.pressed.emit()
	while market.busy:await process_frame
	room=market.builder
	assert(room.draft.state.home.tenure=="own")
	var stroke:Dictionary=room.draft.wall_stroke(Vector2(.5,0),Vector2(1.5,0),"solid","lagoon-zellige")
	assert(not stroke.issue)
	room.draft.commit("walls",stroke.rows)
	room.draft.repaint(Rect2i(0,0,2,2),"ink-checker")
	room.refresh()
	assert(room.draft.plan.objects[0].id==first_id)
	room.pick(room.draft.plan.objects[0])
	room.store()
	room.save()
	while room.pending:await process_frame
	assert(room.draft.state.bonuses.is_empty())
	assert(room.draft.state.home.layout.cells[0].surfaceId=="ink-checker")
	assert(room.draft.state.home.layout.walls.any(func(w):return w.wallStyleId=="lagoon-zellige"))
	assert(room.looking and not room.building)
	room.start_build()
	room.toggle_view()
	room.select("piece","floor-lamp",first_id)
	room.pointer=room.pixel(Vector2(3.5,2.5))
	room.aim()
	assert(room.issue.is_empty(),room.issue)
	room.click(true)
	assert(room.draft.costs==0)
	room.save()
	while room.pending:await process_frame
	assert(room.draft.plan.objects[0].id==first_id)
	room.unlock()
	room.back()
	await process_frame
	market.controls.build.pressed.emit()
	while market.busy:await process_frame
	room=market.builder
	room.catalog.tabs.Garden.pressed.emit()
	editor=room.garden
	assert(not editor.tabs.Building.disabled)
	assert(editor.draft.objects[0].definitionId=="roses" and editor.draft.grounds=="orchard")
	editor.tabs.Building.pressed.emit()
	editor.cards.hip.pressed.emit()
	room.catalog.tabs.Furniture.pressed.emit()
	var existing=room.draft.plan.objects[0]
	var proposed=existing.merged({"x":4},true)
	assert(not room.draft.placement_issue(proposed))
	room.draft.move(proposed)
	room.refresh()
	assert(room.draft.yard_dirty() and room.draft.plan.objects[0].x==4)
	room.nav.save.pressed.emit()
	while room.pending:await process_frame
	assert(room.draft.state.outside.exterior.roof.styleId=="hip" and room.draft.plan.objects[0].x==4,room.notice)
	# The newly purchased studio can grow to the same height as a vacant
	# lot. Unsaved upper floors must not send invalid poses to the server.
	room.start_build()
	room.catalog.switch("Build")
	for floor_number in range(2,21):
		room.catalog.cards.add_level.pressed.emit()
		assert(room.draft.level==floor_number-1 and room.draft.floors.size()==floor_number,room.notice)
	room.draft.repaint(Rect2i(0,0,1,1),"ink-checker")
	room.refresh()
	while room.session.waiting:await process_frame
	room.session._process(1.)
	while room.session.waiting:await process_frame
	assert(room.draft.level==19 and room.session.visit_id and not room.session.offline)
	room.nav.save.pressed.emit()
	while room.pending:await process_frame
	assert(not room.draft.dirty() and room.draft.level==19 and room.draft.plan.cells[0].surfaceId=="ink-checker",room.notice)
	room.unlock()
	room.back()
	await process_frame
	market.controls.build.pressed.emit()
	while market.busy:await process_frame
	room=market.builder
	assert(room.draft.floors.size()==20 and room.draft.floors[0].objects[0].id==first_id)
	room.change_level(19)
	assert(room.draft.plan.cells[0].surfaceId=="ink-checker" and room.draft.plan.cells[1].unfinished and not room.draft.costs)
	room.unlock()
	room.back()
	await process_frame
	game.show_my_restaurant()
	var site=game.current_site
	while site.plan.is_empty():await process_frame
	var count:int=site.plan.objects.size()
	site.toggle_view()
	var offer=site.plan.equipmentShop.offers.filter(func(o):return o.definitionId=="mop-bucket" and o.rank==1)[0]
	site.pick_tool("object",offer.definitionId,offer)
	# Aim for the first open tile near the entrance in the default starter layout.
	for i in 32:
		if site.ok:break
		site.walk.look(Vector2(80,0))
		site.refresh_drag(site.size*.5)
	assert(site.ok and site.iso.eye_view,"No placement available")
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	site._input(click)
	while site.pending:await process_frame
	assert(site.plan.objects.size()==count+1 and site.walk.looking,site.status)
	site.toggle_view()
	game.queue_free()
	await process_frame
	print("Housing round trip complete")
	quit()
