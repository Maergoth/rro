extends SceneTree
## Offline roster and title replay. Pass an optional screenshot folder after --.
const Title=preload("res://scripts/title_screen.gd")
const Roster=preload("res://scripts/character_list.gd")
const Looks=preload("res://runtime3d/appearance.gd")

class Offline:
	extends Control
	var api
	var selected:=""
	var other_names:=[]
	var fresh:=false
	var back:=false
	func post_json(path:String,data:Dictionary,callback:Callable) -> void:
		assert(path=="/v1/characters/select")
		selected=data.id
		callback.call(false,{"error":{"message":"Selection unavailable."}},409)
	func show_title() -> void:back=true
	func load_bootstrap(create:=false) -> void:fresh=create

func _initialize() -> void:
	run.call_deferred()

func shot(title:String) -> void:
	for frame in 5:await process_frame
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()=="headless" or not args:return
	await RenderingServer.frame_post_draw
	var path:=args[0].path_join(title+".png")
	assert(root.get_texture().get_image().save_png(path)==OK)

func tap(button:Button) -> void:
	var point:=button.get_global_rect().get_center()
	var move:=InputEventMouseMotion.new()
	move.position=point
	root.push_input(move,true)
	await process_frame
	assert(root.gui_get_hovered_control()==button)
	for pressed in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=point
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		root.push_input(click,true)
	await process_frame

func run() -> void:
	create_timer(25.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	preload("res://scripts/video_settings.gd").read_preferences(ConfigFile.new(),root)
	var game:=Offline.new()
	game.api=game
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title:=Title.new()
	game.add_child(title)
	title.setup("1.0.0")
	await shot("title")
	var buttons:=title.menu.find_children("*","Button",true,false)
	assert(buttons.map(func(b):return b.text)==["Play","Options","Quit"])
	assert(title.play.size.y>title.options.size.y and title.options.position.y==buttons[2].position.y)
	await tap(title.play)
	assert(title.play.disabled and title.options.disabled)
	title.retry("Try again.")
	assert(not title.play.disabled and not title.options.disabled)
	title.free()
	var names:=["Morgan Lee","Riley Park","Jamie Wood","Casey Scott","Emi Costa","Lee Harper"]
	var people:=[]
	for i in names.size():
		var look:=Looks.visitor("roster",i)
		people.append({"id":str(i),"name":names[i],"level":i+3,"xp":550+i*720,"upkeepCents":1450,
			"appearance":{"creator":look},"roleId":["cook","server","bartender","dishwasher","chef","host-busser"][i],"starter":i==5})
	for count in [1,3,6]:
		var roster:=Roster.new()
		game.add_child(roster)
		roster.setup(game,{"selectedId":str(count-1),"characters":people.slice(0,count),
			"cashCents":0 if count==6 else 432075,"streak":12 if count==6 else 0,"newCharacterFeeCents":100000})
		await shot("characters-"+str(count))
		assert(roster.checks.filter(func(c):return c.visible)==[roster.checks.back()])
		assert(roster.emblems.back().get_child_count()==1)
		assert(roster.actor_name.text==names[count-1] and roster.notice.text.contains("$1,000"))
		assert(roster.scroller.get_global_rect().encloses(roster.cards.back().get_global_rect()))
		assert(roster.create.disabled==(count==6) and not roster.resume.disabled)
		assert(roster.scroller.get_global_rect().end.y<roster.resume.get_global_rect().position.y)
		assert(roster.resume.get_global_rect().end.y<roster.create.get_global_rect().position.y)
		assert(roster.create.get_global_rect().end.y<900)
		if count==6:
			assert(roster.resume.text=="Continue setup" and roster.scroller.scroll_vertical>0)
		if count==3:
			await tap(roster.cards[0])
			assert(roster.checks[0].visible and not roster.checks[2].visible)
			await tap(roster.resume)
			assert(game.selected=="0" and roster.failure.visible and not roster.busy)
			await tap(roster.create)
			assert(game.fresh and roster.busy)
		if count==1:
			await tap(roster.find_child("Back",true,false))
			assert(game.back)
		roster.free()
	game.free()
	await create_timer(.1).timeout
	print("Verified title actions, roster size, scrolling, selection, fees and click targets.")
	quit()
