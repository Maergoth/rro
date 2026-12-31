extends SceneTree
## Exercise the live effects, transition detection and dialogue mix without a save.
const Audio=preload("res://scripts/sound.gd")
const Foley=preload("res://scripts/room_foley.gd")
class Room:
	extends Control
	var activity_window:Control
	var room:=Node3D.new()
	var lens:=Camera3D.new()
	var placed:={}
	var actors:={}
	var eye_view:=true
	var foley:=Foley.new()

var view:=Room.new()
var sound:=Audio.new()
var foley:=Foley.new()

# Similar peaks concealed a 7 dB difference in sustained pour level.
# Compare actual decoded samples at the voice gain with ducking off.
func pour_level(player:AudioStreamPlayer) -> float:
	var decoder:=player.stream.instantiate_playback()
	decoder.start()
	var energy:=0.
	var count:=0
	for i in floori(5.*AudioServer.get_mix_rate()/1024.):
		var frames:=decoder.mix_audio(1.,1024)
		for frame in frames:energy+=frame.length_squared()
		count+=frames.size()
	decoder.stop()
	assert(energy>0. and count>0)
	return linear_to_db(sqrt(energy/(2.*count)))+player.volume_db

func _initialize() -> void:
	create_timer(6.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	root.add_child(view)
	view.add_child(sound)
	view.add_child(view.room)
	view.room.add_child(view.lens)
	sound.settings={"muted":false,"music":42,"effects":100}
	assert(sound.library.size()==Audio.MUSIC.size()+Audio.EFFECTS.size()+1)
	assert(sound.library.bar_print==sound.library.ticket_print)
	assert(not sound.library.fish_caught.loop and absf(sound.library.fish_caught.get_length()-2.2)<.05)
	assert(not sound.library.has("step"))
	var shoes:=preload("res://scripts/footfalls.gd").new()
	shoes.moved(Vector2.ZERO,sound)
	shoes.moved(Vector2(.6,0),sound)
	assert(sound.last_fx.has("floor_step1"))
	var used:=sound.voice
	shoes.moved(Vector2(.6,0),sound)
	shoes.moved(Vector2(70,0),sound)
	assert(used==sound.voice)
	shoes.moved(Vector2(70.65,0),sound)
	assert(sound.last_fx.has("floor_step0"))
	var jets:=Node.new()
	view.add_child(jets)
	sound.fixture("shower",jets)
	assert(sound.fixtures[0].playing and sound.fixtures[0].stream.loop)
	sound.settings.muted=true
	sound._update_effects()
	assert(sound.fixtures[0].volume_db<=-79.)
	sound.settings.muted=false
	sound._update_effects()
	assert(sound.fixtures[0].volume_db>-79.)
	jets.free()
	sound._update_effects()
	assert(sound.fixtures.is_empty())
	for name in Audio.EFFECTS:assert(sound.library[name].get_length()>.03)
	assert(sound.library.bottle_pour!=sound.library.soda_pour)
	var levels:={}
	for key in ["bottle_pour","soda_pour","soda_pour"]:
		assert(sound.library[key].get_length()>=5.)
		var stream=sound.voices[sound.voice]
		sound.play_effect(key)
		assert(stream.playing and stream.stream==sound.library[key])
		if not levels.has(key):levels[key]=pour_level(stream)
		sound.end_pour()
		assert(not stream.playing)
	print("Five-second mixed pour RMS at 100% effects (dBFS) ",levels)
	assert(absf(levels.bottle_pour-levels.soda_pour)<1.5)
	assert(sound.library.fall.get_length()>1.)
	var crash:={"impact":{"until":3010,"fall":true,"wet":false},"dropped":"tray"}
	sound.receipt(crash)
	assert(sound.last_fx.has("fall") and sound.last_fx.has("tray_drop") and not sound.last_fx.has("miss"))
	var index:=sound.voice
	sound.receipt(crash)
	assert(index==sound.voice)
	sound.receipt({"impact":{"until":8515,"fall":true,"wet":true},"dropped":"drink"})
	sound.receipt({"impact":{"until":12242,"fall":false}})
	sound.receipt({"pieces":4})
	sound.receipt({"equipment":"mop"})
	sound.receipt({"washingUntil":21899})
	sound.receipt({"doorLocked":true})
	sound.receipt({"drinkCarried":true})
	for key in ["slip","drink_drop","bump","rack_slide","bucket","handwash","deadbolt","glass_load"]:
		assert(sound.last_fx.has(key))
	var floor:={"shift":{"id":"test"},"serverTime":500,"layout":{"objects":[],"entrance":{"x":2,"y":-2}},"parties":[]}
	for key in ["service-station","table","pass","range"]:
		floor.layout.objects.append({"id":key,"definitionId":key})
		var node:=Node3D.new()
		view.room.add_child(node)
		node.position=Vector3(0.,0.,-1.)
		view.placed[key]=node
	foley.sync(view,floor,"me")
	assert(sound.room_sources.is_empty())
	floor.serverTime+=1000
	floor.parties=[{"id":"p","state":"waiting","tableObjectId":"table"}]
	foley.sync(view,floor,"me")
	assert(sound.last_fx.has("room/door_leaf"))
	floor.serverTime+=1000
	floor.parties[0].state="seated"
	floor.dutySlots=[{"npc":{"tray":{"id":"tray","ctx":{"drinkOnly":true}}}}]
	floor.kitchen={"burners":[{"taskId":"heat"}]}
	foley.sync(view,floor,"me")
	for key in ["room/chair","room/glass_load","room/sizzle"]:assert(sound.last_fx.has(key))
	assert(sound.room_sources.size()==4)
	foley.sync(view,floor,"me")
	assert(sound.room_sources.size()==4)
	floor.serverTime+=1000
	floor.parties[0].servedDrinkId="soda"
	floor.parties[0].platesOnTable=1
	foley.sync(view,floor,"me")
	assert(sound.last_fx.has("room/glass") and sound.last_fx.has("room/ceramic"))
	assert(sound.room_sources.size()==6)
	floor.layout.impacts=[{"id":"me","until":4400,"x":2.,"y":2.,"fall":true},
		{"id":"them","until":2750,"x":0.,"y":-2.,"fall":true,"wet":true,"dropped":"drink"}]
	floor.serverTime+=500
	foley.sync(view,floor,"me")
	assert(sound.room_sources.size()==6)
	assert(not sound.last_fx.has("room/fall"))
	assert(sound.last_fx.has("room/slip") and sound.last_fx.has("room/drink_drop"))
	assert(sound.room_sources[-2].stream==sound.library.slip and sound.room_sources[-1].stream==sound.library.drink_drop)
	assert(sound.room_sources[-1].position==Vector3(0,.1,-1.))
	sound.last_fx.erase("room/slip")
	foley.sync(view,floor,"me")
	assert(not sound.last_fx.has("room/slip"))
	var source:=sound.room_sources[-1]
	var base:=source.volume_db
	view.lens.position.z=6.
	sound._process(.01)
	assert(source.volume_db<base-12.)
	view.lens.position.z=0.
	var speech:=Node.new()
	view.add_child(speech)
	speech.add_to_group("guest_dialogue")
	sound._process(.15)
	assert(sound.duck<.3 and source.volume_db<base-10.)
	speech.free()
	sound._process(.6)
	assert(is_equal_approx(sound.duck,1.))
	sound.settings.muted=true
	sound._process(.1)
	assert(source.volume_db<=-79.)
	assert(sound.voices[0].volume_db<=-79.)
	var before:=sound.voice
	sound.play_effect("timer")
	assert(before==sound.voice)
	for node in sound.room_sources:
		node.stop()
		node.free()
	for node in sound.voices:
		node.stop()
		node.stream=null
	sound._process(.2)
	assert(sound.room_sources.is_empty())
	sound.settings.muted=false
	floor.tasks=[{"activityId":"cook-heat-control","partyId":"p","id":"burger"}]
	foley.sync(view,floor,"me")
	assert(sound.room_sources.size()==1 and sound.room_sources[0].stream==sound.library.ticket_print)
	sound.last_fx.erase("room/ticket_print")
	foley.sync(view,floor,"me")
	assert(not sound.last_fx.has("room/ticket_print"))
	sound.room_sources[0].stop()
	sound.room_sources[0].free()
	sound._process(.1)
	var restroom:=preload("res://scripts/restroom.gd").new()
	restroom.door=Node3D.new()
	view.room.add_child(restroom.door)
	for i in 2:restroom.door.add_child(Node3D.new())
	restroom.animate(view,.04)
	assert(sound.room_sources.size()==1 and sound.room_sources[0].stream==sound.library.panel_slide)
	sound.last_fx.erase("room/panel_slide")
	restroom.animate(view,.04)
	assert(not sound.last_fx.has("room/panel_slide"))
	sound.room_sources[0].stop()
	# The dummy mixer releases stopped playbacks on its own thread. Check
	# that freeing the room actually releases the streams before we quit.
	var pending:=sound.library.values().map(func(stream):return weakref(stream))
	view.queue_free()
	var deadline:=Time.get_ticks_msec()+2000
	await process_frame
	while pending.any(func(ref):return ref.get_ref()!=null):
		assert(Time.get_ticks_msec()<deadline,"The mixer retained a stream after the room closed")
		await process_frame
	print("Verified all ",Audio.EFFECTS.size()," effects, falls, bystander priority, tray drops, ticket printer, sliding doors, no replay, distance, ducking, mute and cleanup.")
	quit()
