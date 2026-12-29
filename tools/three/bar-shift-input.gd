extends RefCounted
## Send viewport gestures through the actual work surface in a live shift.
## The panel owns the command and its acknowledgement, including teardown.
const Work=preload("res://scripts/bar_work.gd")
const Audio=preload("res://scripts/sound.gd")
var current_floor:=preload("res://scripts/restaurant_floor.gd").new()
var realtime
var current_shift_id:String
var latest_snapshot:Dictionary
var bootstrap:Dictionary
var panel:Work
var tree:SceneTree
var profile:String
var sound:Audio

func send_movement(direction:Vector2) -> void:
	assert(direction==Vector2.ZERO)

func pointer(point:Vector2,button:=0,down:=false) -> void:
	var event:InputEventMouse=InputEventMouseButton.new() if button else InputEventMouseMotion.new()
	event.position=panel.stage.get_global_transform_with_canvas()*point
	if button:
		event.button_index=button
		event.pressed=down
	panel._input(event)

func drag(from:Vector2,to:Vector2) -> void:
	pointer(from,MOUSE_BUTTON_LEFT,true)
	pointer(to)
	pointer(to,MOUSE_BUTTON_LEFT,false)

func tool(kind:String) -> Vector2:
	return panel.gestures._local(panel.camera.tool_at(kind))

func shot(label:String) -> void:
	if not profile:return
	assert(tree.root.unfocusable and tree.root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED)
	await RenderingServer.frame_post_draw
	var image:=tree.root.get_texture().get_image()
	assert(image.get_size()==tree.root.size)
	assert(image.save_png(profile.path_join(label+".png"))==OK)

func pour(ingredient:Dictionary,short_measure:=false) -> void:
	var hand:=panel.gestures
	var i:=panel.order.find(ingredient)
	assert(i>=0)
	var grip:=hand._local(panel.camera.bottle_at(i))
	pointer(grip)
	pointer(grip,MOUSE_BUTTON_LEFT,true)
	pointer(hand.target)
	var voice:AudioStreamPlayer=sound.voices[sound.voice]
	pointer(hand.target,MOUSE_BUTTON_RIGHT,true)
	assert(panel.pressed==i and panel.camera._stream.visible and panel.gauge.visible)
	assert(voice.playing and voice.stream==sound.library.bottle_pour)
	var target:=roundi(1000.*ingredient.ml/ingredient.mlPerSec)
	var start:=Time.get_ticks_msec()
	if short_measure:target=int(target*.5)
	while Time.get_ticks_msec()-start<target:await tree.process_frame
	assert(panel._measure>0. and panel._goal==ingredient.ml)
	pointer(hand.target,MOUSE_BUTTON_RIGHT,false)
	assert(hand.returning and not voice.playing)
	pointer(hand.home)
	await tree.create_timer(.5).timeout
	pointer(hand.home,MOUSE_BUTTON_LEFT,false)
	assert(hand.held<0)

func setup(parent) -> void:
	tree=parent
	realtime=parent.link
	current_shift_id=parent.shift
	latest_snapshot=parent.frame
	bootstrap={"character":{"id":parent.local_id}}
	current_floor.iso=parent.room
	profile=parent.profile if parent.rendered else ""
	current_floor.layout=parent.frame.layout

func show_status(line:String) -> void:
	print(line)

func inspect(parent) -> void:
	setup(parent)
	var card:=preload("res://scripts/guest_id.gd").new()
	tree.root.add_child(card)
	card.at_seat(self,parent.party,2)
	var holder:String=parent.party+"/1"
	for pass_id in 2:
		while card.command:await tree.process_frame
		assert(card.card.seat==2)
		var portrait=card.desk.find_child("Guest",true,false)
		assert(portrait.get_meta("identity")==holder)
		var photo=card.desk.find_child("Photo",true,false)
		var match_face:bool=photo.get_meta("identity")==holder
		assert(match_face==(pass_id==1))
		for i in 15:await tree.process_frame
		await shot("id-"+str(pass_id))
		if match_face:card.accept.pressed.emit()
		else:card.refuse.pressed.emit()
	await card.returned
	card.queue_free()
	await tree.process_frame
	current_floor.free()

class ReplyHud extends Control:
	func input_blocked() -> bool:return false

func listen(parent,result:Dictionary) -> void:
	setup(parent)
	var hud:=ReplyHud.new()
	tree.root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_floor.floor_hud=hud
	current_floor.size=hud.size
	var guest:Dictionary=parent.room.diners.guests[parent.party+"/1"]
	var aim:Vector3=guest.actor.global_position+Vector3.UP*1.14
	parent.room.lens.look_at_from_position(aim+guest.aim.basis.z*1.42+Vector3.UP*.4,aim)
	preload("res://scripts/guest_reply.gd").present(self,result)
	var answer=hud.get_node("GuestReply")
	for i in 18:
		parent.room.diners.animate(parent.room,.025)
		await tree.process_frame
	assert(answer.speaker.guest_key==parent.party+"/1" and guest.address.speaking)
	assert("Seat 2" in answer.tag.text and result.guestReply.text in answer.words.text)
	await shot("late-meal")
	hud.free()
	current_floor.free()

func mix(parent) -> Dictionary:
	setup(parent)
	sound=Audio.new()
	tree.root.add_child(sound)
	panel=Work.new()
	tree.root.add_child(panel)
	panel.setup(self,parent.well)
	await tree.create_timer(.65).timeout
	assert(panel.active.openPour and panel.recipe.id==parent.drink)
	await pour(panel.recipe.ingredients.front(),true)
	drag(tool("rim"),tool("sink"))
	assert(not panel.pours and not panel.pending and panel._phase()=="pour")
	await shot("02-sink")
	await tree.create_timer(.5).timeout
	drag(tool("ice"),tool("rim"))
	assert(panel.prep.scoops==1)
	await shot("03-ice")
	await tree.create_timer(.6).timeout
	for ingredient:Dictionary in panel.recipe.ingredients:await pour(ingredient)
	assert(panel._phase()=="shake")
	var rim:=tool("rim")
	pointer(tool("shaker"),MOUSE_BUTTON_LEFT,true)
	pointer(rim)
	for i in panel.prep.shakes():
		await tree.create_timer(.14).timeout
		pointer(rim+Vector2(80 if i%2==0 else -80,0))
		assert(panel.prep.strokes==i+1)
		if i==1:await shot("04-shaker")
	pointer(rim,MOUSE_BUTTON_LEFT,false)
	await tree.create_timer(.6).timeout
	assert(panel._phase()=="garnish")
	panel.taps[panel.GARNISH.find(panel.recipe.garnish)].button_down.emit()
	assert(panel._phase()=="done")
	await shot("05-ready")
	drag(panel.gestures.glass,panel.gestures.hand.get_center())
	var id:=panel.pending
	assert(not id.is_empty())
	while not parent.receipts.has(id):await tree.process_frame
	var result:Dictionary=parent.receipts[id]
	parent.receipts.erase(id)
	sound.free()
	current_floor.free()
	return result
