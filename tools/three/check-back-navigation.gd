extends SceneTree
## Drive menu controls on an isolated client. No login, network or save files.

class OfflineApi:
	extends RroApiClient
	var reads: Array[String]=[]
	func get_json(path: String,_callback: Callable) -> void:
		reads.append(path)
	func post_json(path: String,_body:Dictionary,_callback: Callable) -> void:
		reads.append(path)

class OfflineClient:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		api=OfflineApi.new()
		add_child(api)

func _initialize() -> void:
	run.call_deferred()

func escape(echo:=false) -> void:
	var key:=InputEventKey.new()
	key.keycode=KEY_ESCAPE
	key.pressed=true
	key.echo=echo
	root.push_input(key,true)
	key=key.duplicate()
	key.pressed=false
	key.echo=false
	root.push_input(key,true)
	await process_frame

func shift_menus(game: OfflineClient) -> void:
	game.clear_screen()
	game.current_floor=RestaurantFloor.new()
	game.add_child(game.current_floor)
	var social:=preload("res://scripts/social_panel.gd").new()
	game.add_child(social)
	game.social=social
	social.game=game
	social.me="me"
	social.people=Button.new()
	game.add_child(social.people)
	social.presences={"sam":{"kind":"guest","name":"Sam"}}
	social.roster()
	social.conversation("sam")
	social.input.text="meet at the pass"
	await escape(true)
	assert(social.mode=="chat")
	await escape()
	assert(social.mode=="roster" and social.drafts.sam=="meet at the pass")
	assert(game.current_floor.visits_blocked)
	await escape()
	assert(not social.mode and not game.current_floor.visits_blocked)

	var plan:=preload("res://scripts/host_floor.gd").new()
	plan.tables={"t1":{"party":"p","label":"T1"}}
	var orders:=preload("res://scripts/pos_orders.gd").new()
	game.add_child(orders)
	orders.setup(plan,{"hostStand":{"tables":[]},"serverTime":0,
		"posChecks":[{"partyId":"p","totalCents":1250,"creditCents":0,"discountCents":0,"percent":0,"locked":false}]},"t1")
	orders.discount_choices.show()
	assert(orders.step_back() and plan.selected=="t1" and not orders.discount_choices.visible)
	assert(orders.step_back() and not plan.selected)
	assert(not orders.step_back())
	plan.free()

func press_back(screen: Control) -> void:
	await process_frame
	var buttons:=screen.find_children("Back","Button",true,false).filter(func(b):return b.is_visible_in_tree())
	assert(buttons.size()==1,"The active screen should offer a single Back action.")
	var b: Button=buttons[0]
	assert(b.text.begins_with("Back") and b.focus_mode==Control.FOCUS_ALL)
	assert(b.position.x<120 and b.position.y<95 and b.size.y>=44)
	var mouse:=InputEventMouseMotion.new()
	mouse.position=b.get_global_rect().get_center()
	root.push_input(mouse,true)
	await process_frame
	assert(root.gui_get_hovered_control()==b,"Another control is covering Back.")
	for pressed in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=mouse.position
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		root.push_input(click,true)
	await process_frame

func run() -> void:
	preload("res://scripts/video_settings.gd").read_preferences(ConfigFile.new(),root)
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var game:=OfflineClient.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.show_login()
	await press_back(game)
	assert(game.title_screen and game.title_screen.menu.visible)
	game.title_screen.settings.open(false)
	game.title_screen.settings.open_mixer()
	assert(game.title_screen.settings.back.get_global_rect().position.x>=800)
	assert(game.title_screen.settings.mixer.get_global_rect().position.x>=800)
	await press_back(game)
	assert(game.title_screen.settings.visible and not game.title_screen.settings.mixer)
	await press_back(game)
	assert(not game.title_screen.settings.visible)
	var region:={"id":"us-gulf-coast","name":"Gulf Coast","demand":82,"costIndex":71,"sites":[],"capacity":10,"restaurantCount":3}
	game.bootstrap={"character":{"id":"sam","name":"Sam","homeRegionId":region.id,"appearance":{},"level":1,"training":{"starter":false,"classLabel":"Chef"},"cashCents":500000},
		"ownedRestaurants":[],"employment":null,"career":{"notice":"","aprBps":500,"streak":0},
		"world":{"calendar":{"month":1,"day":1,"year":2026,"season":"Winter"},"activeEvents":[],"countries":[{"id":"us","name":"United States","regions":[region]}]}}
	game.show_home()
	var home=game.career_view
	home.controls.Settings.pressed.emit()
	home.controls.graphics.pressed.emit()
	assert(game.video_panel.visible and not home.sheet.visible and not game.video_panel.shade.visible)
	await escape()
	assert(not game.video_panel and home.sheet.visible and home.controls.graphics.has_focus())
	home.controls.reset.pressed.emit()
	await press_back(home)
	assert(home.controls.reset.is_visible_in_tree())
	await press_back(home)
	assert(not home.sheet and home.controls.back.visible)
	home.controls.work.pressed.emit()
	await press_back(home)
	assert(game.career_view==home and not home.sheet)
	home.controls.World.pressed.emit()
	var world=game.career_view
	world.pick.pressed.emit()
	await press_back(world)
	assert(game.career_view==world and world.market==region and not world.sheet)
	await press_back(world)
	assert(game.nav_stack.size()==1 and game.career_view.controls.has("Settings"))
	home=game.career_view
	await press_back(home)
	assert(home.sheet and home.controls.confirm_switch.is_visible_in_tree() and home.controls.keep_playing.has_focus())
	assert(not game.api.reads.has("/v1/characters"))
	await escape()
	assert(not home.sheet)
	home.controls.Settings.pressed.emit()
	home.controls.characters.pressed.emit()
	await escape()
	assert(home.controls.characters.is_visible_in_tree() and not game.api.reads.has("/v1/characters"))
	await escape()
	assert(not home.sheet)
	await escape()
	assert(is_instance_valid(game.career_view.housing_window) and not game.api.reads.has("/v1/characters"))
	game.show_home()
	home=game.career_view
	home.controls.Settings.pressed.emit()
	home.controls.characters.pressed.emit()
	home.controls.confirm_switch.pressed.emit()
	assert(game.api.reads.back()=="/v1/characters")
	game.board_vehicle(region.id,"lot",{},"car")
	home=game.career_view
	home.controls.manage.pressed.emit()
	home.controls.Settings.pressed.emit()
	home.controls.reset.pressed.emit()
	await escape()
	assert(home.controls.reset.is_visible_in_tree())
	await escape(true)
	assert(home.controls.reset.is_visible_in_tree())
	await escape()
	assert(not home.sheet and home.management.visible)
	home.controls.World.pressed.emit()
	await escape()
	home=game.career_view
	assert(home.management.visible and game.nav_stack.size()==1)
	await escape()
	assert(not home.management.visible and home.controls.go_work.is_visible_in_tree())
	game.api.reads.clear()
	game.bootstrap.character.training.roles=[{"id":"server","label":"Server","branch":""}]
	game.bootstrap.employment={"restaurantId":"row","restaurantName":"The Row","regionId":region.id,"roleId":"server","rating":3.5}
	game.work_at_door("row","server")
	await process_frame
	assert(game.career_view.team_room.at_door)
	await escape()
	assert(game.travel.origin_id=="row" and not game.current_shift_id)
	assert(game.api.reads==["/v1/restaurants/row/wages","/v1/commute"])
	await shift_menus(game)
	game.free()
	await create_timer(.25).timeout
	print("Verified Back and Escape across settings, district, world, dashboard, character selection, duty, chat and POS.")
	quit()
