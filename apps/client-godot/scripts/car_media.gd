extends Node3D
## The shared controls are station, tuning offset, blower and temperature.
## Each listener decodes and mixes the same local programme independently.
const UI=preload("res://scripts/atlas_ui.gd")
const Records=preload("res://scripts/soundtrack.gd")
const Tone=preload("res://scripts/car_audio.gd")
const LEVELS:=["OFF","I","II","III"]
const BASE=Color("0c1722")
const TEXT=Color("fff3da")
const KEY=Color("34424f")
const ICE=Color("81dbff")
const WARM=Color("ff946b")
var station:=0
var memory:int=Records.MIX
var cue:=0
var heat:=2
var fan:=0
var controls:Dictionary={}
var labels:Dictionary={}
var song:=AudioStreamPlayer.new()
var air:=AudioStreamPlayer.new()
var mixer
var next_check:=0
var last_index:=-1
var last_station:=-1
var last_cue:=-1
var volume:=0.
var breeze:=0.
static var airflow:AudioStreamWAV

func lettering(word:String,x:float,y:float,size:float,color:Color) -> Label3D:
	var node:=Label3D.new()
	node.font=UI.font(805)
	node.outline_size=0
	node.pixel_size=size/64.
	node.font_size=64
	node.modulate=color
	node.text=word
	node.position=Vector3(x,y,.01)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func button(t,key:String,word:String,x:float,y:float,w:float,color:Color) -> void:
	controls[key]=Rect2(x-w*.5,y-.024,w,.048)
	t.plate(Vector3(x,y,.003),w-.003,.045,.011,BASE,.009)
	t.plate(Vector3(x,y,.008),w-.008,.040,.008,KEY,.008)
	labels[key]=lettering(word,x,y,.020,color)

func build(t,cabin) -> void:
	# Keep the deck clear of the driver's forearm even at full lock.
	position=Vector3(cabin.center+.298,.691,-.365)
	rotation=Vector3(-.57,-.30,0.)
	t.place(Vector3(position.x,.522,-.54))
	t.plate(Vector3.ZERO,.32,.34,.13,BASE,.026)
	t.frame=transform
	t.plate(Vector3(0,0,-.014),.331,.185,.193,BASE,.030)
	t.plate(Vector3(0,0,-.008),.323,.177,.018,cabin.design.chrome,.026)
	t.plate(Vector3(0,0,-.004),.314,.169,.013,KEY,.021)
	t.plate(Vector3(0,.047,0),.295,.046,.007,BASE,.013)
	labels.song=lettering("RADIO OFF",0,.047,.024,cabin.accent)
	button(t,"radio","ON",-.108,-.006,.074,TEXT)
	button(t,"station","MIX",-.001,-.006,.140,TEXT)
	button(t,"next","NEXT",.107,-.006,.076,TEXT)
	button(t,"cooler","−",-.120,-.054,.051,ICE)
	button(t,"heat","+",.020,-.054,.051,WARM)
	labels.temp=lettering("",-.05,-.054,.023,TEXT)
	button(t,"fan","",.096,-.054,.099,TEXT)
	add_child(song)
	add_child(air)
	mixer=get_tree().get_first_node_in_group("rro_audio")
	visibility_changed.connect(suspend)
	update_labels()

func target(point:Vector2) -> String:
	for key in controls:
		if controls[key].has_point(point):return key
	return ""

func next_station() -> int:
	if memory==Records.MIX:return 1
	if memory==Records.LAST:return Records.MIX
	return memory+2 if memory==Records.MIX-1 else memory+1

func hint(key:String) -> String:
	match key:
		"radio":return "Turn radio off" if station else "Play "+Records.genre(memory)
		"station":return "Tune to "+Records.genre(next_station())
		"next":return "Next song"
		"cooler":return "Cooler" if heat>0 else "Maximum cooling"
		"heat":return "Warmer" if heat<4 else "Maximum heat"
		"fan":return "Fan off" if fan==3 else "Fan "+["low","medium","high"][fan]
	return ""

func update_labels() -> void:
	labels.temp.text="%d°C"%(17+heat*2)
	labels.temp.modulate=ICE.lerp(WARM,.25*heat)
	labels.fan.text="FAN "+LEVELS[fan]
	labels.fan.modulate=TEXT if fan==0 else labels.temp.modulate
	labels.station.text=Records.genre(memory).to_upper()
	labels.radio.text="OFF" if station else "ON"
	if not station:labels.song.text="RADIO OFF"
	next_check=0

func press(key:String) -> void:
	match key:
		"radio":station=0 if station else memory
		"station":
			station=next_station()
			memory=station
			cue=0
		"next":
			station=memory
			var now:=Time.get_unix_time_from_system()
			var at:=Records.on_air(station,now+cue*.001)
			var total:=0.
			for i in Records.count(station):total+=float(Records.entry(station,i)[2])
			cue=roundi(1000.*fposmod(cue*.001+at.remaining+.05,total))
		"cooler","heat":
			heat=clampi(heat+(-1 if key=="cooler" else 1),0,4)
			if not fan:fan=1
		"fan":fan=(fan+1)%4
	update_labels()

func restore(data:Dictionary) -> void:
	station=int(data.radio)
	if station:memory=station
	cue=int(data.cue)
	heat=int(data.heat)
	fan=int(data.fan)
	update_labels()

func suspend() -> void:
	if is_visible_in_tree():return
	if song.playing:song.stop()
	if air.playing:air.stop()
	if is_instance_valid(mixer) and volume>0.:mixer.car_radio_active=false
	volume=0.
	breeze=0.
	next_check=0
	last_station=-1

func _exit_tree() -> void:
	if is_instance_valid(mixer) and volume>0.:mixer.car_radio_active=false

func tune() -> void:
	if not station:
		if song.playing:song.stop()
		last_station=-1
		return
	var current:=Records.on_air(station,Time.get_unix_time_from_system()+cue*.001)
	if last_station==station and last_index==current.index and last_cue==cue:return
	var track:=Records.track(station,current.index)
	last_index=int(current.index)
	last_station=station
	last_cue=cue
	labels.song.text=track.title
	song.stream=track.stream
	if is_instance_valid(mixer) and song.stream:mixer.track_changed.emit(track.title,track.genre)
	if song.stream:
		song.volume_db=-80.
		song.play(current.position)

func update(dt:float) -> void:
	if not is_visible_in_tree():return
	if Time.get_ticks_msec()>=next_check:
		tune()
		next_check=Time.get_ticks_msec()+160
	if not is_instance_valid(mixer):return
	if song.playing or volume>0.:
		volume=move_toward(volume,.60 if song.playing else 0.,dt*1.8)
		mixer.car_radio_active=song.playing
		song.volume_db=mixer.level("music",volume*mixer.duck)
	if fan or breeze>0.:
		breeze=move_toward(breeze,fan*.23,dt*1.55)
		if not air.playing:
			if not airflow:airflow=fan_noise()
			air.stream=airflow
			air.volume_db=-80.
			air.play()
		air.pitch_scale=.74+fan*.12
		air.volume_db=mixer.level("effects",breeze)
		if breeze==0.:air.stop()

static func fan_noise() -> AudioStreamWAV:
	var pcm:=PackedFloat32Array()
	pcm.resize(Tone.RATE)
	var rng:=RandomNumberGenerator.new()
	rng.seed=84902
	var low:=0.
	var slow:=0.
	for i in pcm.size():
		low=lerpf(low,rng.randf_range(-.19,.19),.32)
		slow=lerpf(slow,low,.095)
		pcm[i]=(low-slow+.014*sin(TAU*126.*i/Tone.RATE))*minf(1.,minf(i,pcm.size()-1-i)/86.)
	var result:=Tone.sample_wave(pcm)
	result.loop_mode=AudioStreamWAV.LOOP_FORWARD
	result.loop_end=pcm.size()
	return result
