extends SceneTree
## Exercise the subviewport's audio listener and a real response, with
## --headless --audio-driver Dummy and no online account or private bank.
const Voice=preload("res://scripts/guest_voice.gd")
const Chatter=preload("res://scripts/table_chatter.gd")
class Room:
	extends Node
	var room:=Node3D.new()
	var lens:=Camera3D.new()
	var diners:={"guests":{}}
	var actors:={}
	var effects:=1.
	func level(_channel:String,_strength:float) -> float:
		return linear_to_db(effects) if effects else -80.

var view:=Room.new()
var chatter:=Chatter.new()

func _initialize() -> void:
	create_timer(10.).timeout.connect(quit.bind(1))
	run.call_deferred()

func guest(table:String,position:Vector3) -> Dictionary:
	var actor:=Node3D.new()
	view.room.add_child(actor)
	actor.position=position
	return {"actor":actor,"table":table,"sit":1.,"leaving":false}

func run() -> void:
	root.add_child(view)
	var sub:=SubViewport.new()
	view.add_child(sub)
	sub.own_world_3d=true
	sub.audio_listener_enable_3d=true
	sub.add_child(view.room)
	view.room.add_child(view.lens)
	view.lens.position.y=1.05
	chatter.rng.seed=54
	chatter.mixer=view
	var turns:=[]
	chatter.turn.connect(func(ids,seat,duration):turns.append([ids[seat],duration]))
	var guests:Dictionary=view.diners.guests
	guests.a=guest("north",Vector3(-1,0,-1))
	guests.b=guest("north",Vector3(0,0,-1))
	guests.c=guest("east",Vector3(2,0,-2))
	guests.d=guest("waiting",Vector3(2,0,-3))
	guests.d.sit=0.
	chatter.update(view,.2)
	assert(chatter.tables.size()==2 and chatter.clips.size()==48)
	chatter.update(view,3.)
	await physics_frame
	await physics_frame
	var north:Dictionary=chatter.tables.north
	var speaker:AudioStreamPlayer3D=north.speaker
	assert(speaker.playing and chatter.tables.east.speaker.playing)
	assert(turns.size()==1 and turns[0][0]=="a" and turns[0][1]>0.)
	assert(speaker.position.x==-1. and speaker.get_viewport()==sub)
	assert(speaker.panning_strength>1. and north.gain>=.29 and north.gain<=.46)
	var full:=speaker.volume_db
	guests.a.actor.position.x=1.
	chatter.update(view,.2)
	assert(speaker.position.x==1. and is_equal_approx(speaker.volume_db,full))
	guests.a.actor.position.x=-1.
	chatter.update(view,.2)
	view.effects=.5
	chatter.update(view,.03)
	assert(absf(speaker.volume_db-full+6.02)<.05)
	var response:=Voice.new()
	view.add_child(response)
	assert(response.prepare({"line":"Just the cola, thanks.","voice":"m2"}))
	response.at_time(0)
	chatter.update(view,.14)
	assert(speaker.volume_db<full-24.)
	response.free()
	view.effects=1.
	chatter.update(view,1.)
	assert(is_equal_approx(chatter.duck,1.))
	view.lens.position.z=8.
	chatter.update(view,.03)
	assert(speaker.volume_db<full-20.)
	speaker.stop()
	var pause:float=north.next
	assert(pause>.2)
	chatter.update(view,pause*.5)
	assert(not speaker.playing)
	chatter.update(view,pause)
	assert(speaker.position.x==0.)
	assert(turns.size()==2 and turns[1][0]=="b")
	view.effects=0.
	chatter.update(view,.1)
	assert(not speaker.playing)
	chatter.update(view,10.)
	assert(not speaker.playing and turns.size()==3 and turns[2][0]=="a")
	guests.a.leaving=true
	guests.b.leaving=true
	chatter.update(view,.25)
	assert(not chatter.tables.has("north"))
	assert(speaker.is_queued_for_deletion())
	view.queue_free()
	await process_frame
	# Give the dummy mixer a buffer to release the stopped guest voices.
	await create_timer(.12).timeout
	print("Verified 48 murmurs, occupied tables, reply turns, distance, ducking, effects, mute and seat release.")
	quit()
