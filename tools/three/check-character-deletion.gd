extends SceneTree
## Isolated roster with delayed replies. Pass a screenshot directory after --.
const Roster=preload("res://scripts/character_list.gd")
const Looks=preload("res://runtime3d/appearance.gd")

class Offline:
	extends Control
	var api
	var other_names:=["Old name"]
	var posts:Array[Dictionary]=[]
	var reads:=0
	var reply:Callable
	var at_title:=false
	func post_json(path:String,data:Dictionary,callback:Callable) -> void:
		assert(path=="/v1/characters/delete" and not reply.is_valid())
		posts.append(data)
		reply=callback
	func get_json(path:String,callback:Callable) -> void:
		assert(path=="/v1/characters" and not reply.is_valid())
		reads+=1
		reply=callback
	func send(data:Dictionary,status:=200) -> void:
		var callback:=reply
		reply=Callable()
		callback.call(status==200,data,status)
	func show_title() -> void:
		at_title=true

var game:=Offline.new()
var roster:=Roster.new()
var people:Array[Dictionary]=[]

func _initialize() -> void:
	run.call_deferred()

func listing(others:Array,selected_id:String) -> Dictionary:
	return {"characters":others.duplicate(true),"cashCents":173420,"selectedId":selected_id,"newCharacterFeeCents":100000}

func shot(title:String) -> void:
	for frame in 4:await process_frame
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()=="headless" or not args:return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(args[0].path_join(title+".png"))==OK)

func tap(control:Control,double_click:=false) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.position=control.get_global_rect().get_center()
	root.push_input(motion,true)
	await process_frame
	assert(root.gui_get_hovered_control()==control)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=motion.position
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.double_click=down and double_click
		root.push_input(event,true)
	await process_frame

func key(code:Key) -> void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.pressed=down
		root.push_input(event,true)
	await process_frame

func enter(value:String) -> void:
	for character in value:
		var event:=InputEventKey.new()
		event.keycode=character.to_upper().unicode_at(0) as Key
		event.unicode=character.unicode_at(0)
		event.pressed=true
		root.push_input(event,true)
		event=event.duplicate()
		event.pressed=false
		root.push_input(event,true)
	await process_frame

func run() -> void:
	create_timer(35.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	preload("res://scripts/video_settings.gd").read_preferences(ConfigFile.new(),root)
	root.add_child(game)
	game.api=game
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.add_child(roster)
	for i in 3:
		var person_name:String=["Morgan Lee","Morgan Lee","Jamie Wood"][i]
		people.append({"id":str(i),"name":person_name,"level":3+i,"xp":6200+850*i,"roleId":["server","cook","chef"][i],
			"appearance":{"creator":Looks.visitor("roster",i)},"upkeepCents":2200,"starter":false})
	roster.setup(game,listing(people,"0"))
	await shot("characters")
	roster.people[2].name="W".repeat(40)
	await tap(roster.cards[2])
	await tap(roster.remove)
	await shot("long-name")
	assert(roster.typed_name.has_focus() and roster.confirm.disabled)
	await key(KEY_ESCAPE)
	assert(not roster.confirmation and roster.selection==2 and not game.at_title)
	roster.people[2].name=people[2].name
	await tap(roster.cards[1])
	await tap(roster.remove)
	await enter("morgan lee")
	assert(roster.confirm.disabled and roster.explanation.text)
	await tap(roster.cancel)
	assert(not roster.confirmation and not game.posts)
	await tap(roster.remove)
	assert(not roster.typed_name.text)
	await enter("Morgan Lee")
	assert(not roster.confirm.disabled)
	await shot("confirm")
	await key(KEY_ENTER)
	assert(not game.posts)
	await tap(roster.confirm)
	await tap(roster.confirm,true)
	roster.submit_delete()
	roster.choose(0)
	await key(KEY_ESCAPE)
	assert(game.posts==[{"id":"1","confirmName":"Morgan Lee"}])
	assert(roster.busy and roster.confirmation and roster.selection==1 and not game.at_title)
	game.send({"error":{"message":"Finish your shift first."}},409)
	assert(game.reads==1 and roster.busy)
	game.send(listing(people,"0"))
	await shot("refused")
	assert(not roster.confirmation and roster.failure.text=="Finish your shift first." and not roster.busy)
	await tap(roster.cards[1])
	await tap(roster.remove)
	await enter("Morgan Lee")
	await tap(roster.confirm)
	game.send(listing([people[0],people[2]],"0"))
	await shot("updated")
	assert(roster.cards.size()==2 and roster.current=="0" and not game.other_names)
	assert(roster.failure.visible and roster.actor_name.text=="Morgan Lee")
	await tap(roster.remove,true)
	assert(not roster.confirmation)
	await tap(roster.remove)
	await enter("Morgan Lee")
	# Even a renamed or stale row cannot be deleted from an open prompt.
	roster.people[0].name="Other name"
	await tap(roster.confirm)
	assert(game.posts.size()==2 and game.reads==2)
	game.send(listing([people[0],people[2]],"0"))
	await process_frame
	await tap(roster.remove)
	await enter("Morgan Lee")
	await tap(roster.confirm)
	assert(game.posts.back().id=="0")
	game.send({},0)
	game.send({},0)
	await shot("offline")
	assert(roster.confirm.text=="Refresh list" and not roster.typed_name.editable and not roster.busy)
	await tap(roster.confirm)
	assert(game.posts.size()==3 and game.reads==4)
	game.send(listing([people[0],people[2]],"0"))
	await process_frame
	assert(roster.failure.text.contains("still on") and not roster.confirmation)
	await tap(roster.remove)
	await enter("Morgan Lee")
	await tap(roster.confirm)
	assert(game.posts.size()==4 and game.posts.back().id=="0")
	game.send(listing([people[2]],"2"))
	await shot("last-character")
	assert(roster.people.size()==1 and roster.remove.disabled and roster.current=="2" and roster.selection==0)
	roster.ask_delete()
	assert(not roster.confirmation and not game.reply.is_valid())
	await tap(roster.back)
	assert(game.at_title)
	game.free()
	await create_timer(.1).timeout
	print("Verified typed deletion, duplicate names, cancel, Escape, busy state, stale data, reconnect, roster refresh and last character.")
	quit()
