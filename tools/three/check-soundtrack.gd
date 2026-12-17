extends SceneTree
## Decode each local record and test station schedules and mixer handoff.
const Records=preload("res://scripts/soundtrack.gd")
const Mixer=preload("res://scripts/sound.gd")
class Game extends Node:
	var activity_window:Node

var errors:Array[String]=[]
func check(ok:bool,message:String) -> void:
	if not ok:errors.append(message)

func _initialize() -> void:run.call_deferred()

func run() -> void:
	var titles:={}
	var times:=[]
	var duration:=0.
	for station in range(1,Records.LAST+1):
		if station==Records.MIX:continue
		check(Records.count(station)==10,"Ten tracks in "+Records.genre(station))
		for i in Records.count(station):
			var start:=Time.get_ticks_usec()
			var record:=Records.track(station,i)
			times.append(Time.get_ticks_usec()-start)
			var audio:AudioStreamOggVorbis=record.stream
			check(audio and not audio.loop,"Playable song "+record.title)
			if not audio:continue
			check(absf(audio.get_length()-Records.entry(station,i)[2])<.01,"Schedule duration "+record.title)
			duration+=audio.get_length()
			titles[record.title]=true
			check(Records.entry(station,i-10)[1]==record.title,"Station wraps backwards")
			check(record.genre==Records.genre(station),"Title includes the correct genre")
	check(titles.size()==100,"One hundred distinct records")
	var elapsed:=0.
	for i in Records.count(Records.MIX):
		var row:=Records.entry(Records.MIX,i)
		check(titles.erase(row[1]),"No repeats in Mix")
		check(Records.band(Records.MIX,i)!=Records.band(Records.MIX,i-1),"Interleave musical styles")
		var live:=Records.on_air(Records.MIX,elapsed+1.25)
		check(live.index==i and absf(live.position-1.25)<.001,"Clock alignment")
		elapsed+=row[2]
	check(titles.is_empty() and Records.on_air(Records.MIX,elapsed+.1).index==0,"Mix covers all tracks then wraps")
	check(Records.count(0)==0 and Records.on_air(0,42.).is_empty(),"Off is silent")
	var game:=Game.new()
	root.add_child(game)
	var mixer:=Mixer.new()
	game.add_child(mixer)
	await create_timer(.12).timeout
	mixer.music("awning")
	var notices:=[]
	mixer.track_changed.connect(func(title,genre):notices.append([title,genre]))
	mixer.set_playlist("jazz")
	var deck:AudioStreamPlayer=mixer.decks[mixer.active]
	check(deck.playing and mixer.station==1,"Jazz starts")
	mixer.set_playlist("jazz")
	check(notices.size()==1 and notices[0][1]=="Jazz","One title notice for repeated snapshots")
	check(mixer.decks[mixer.active]==deck,"Repeat snapshot keeps playhead")
	mixer.music("service")
	check(mixer.decks[mixer.active]==deck,"Shift HUD does not override restaurant")
	mixer.set_playlist("off")
	mixer._process(1.)
	check(not mixer.decks[0].playing and not mixer.decks[1].playing,"Quiet room")
	mixer.set_playlist("mix")
	check(mixer.decks[mixer.active].playing and mixer.station==7,"Switch stations live")
	mixer.set_playlist("")
	mixer._process(1.)
	check(mixer.current=="service" and mixer.decks[mixer.active].playing,"Exit restores the previous theme")
	mixer.car_radio_active=true
	mixer._process(1.)
	check(mixer.decks[mixer.active].volume_db<=-79.,"Dashboard radio suppresses the default song")
	mixer.car_radio_active=false
	mixer._process(1.)
	check(mixer.gain>0.,"Leaving radio restores normal gain")
	times.sort()
	print("Soundtrack checks ",duration," s, load us median ",times[50]," peak ",times.back()," errors ",errors)
	mixer.set_playlist("off")
	mixer._process(1.)
	await create_timer(.45).timeout
	game.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
