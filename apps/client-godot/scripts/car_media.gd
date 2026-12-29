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
var title:=""
var title_started:=0
var last_index:=-1
var last_station:=-1
var last_cue:=-1
var volume:=0.
var setting:=6
var last_volume:=6
var fahrenheit:=false
var listener:=""
var show_level_until:=0
const PRESETS:="user://car-radio.cfg"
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

func _enter_tree() -> void:
	mixer=get_tree().get_first_node_in_group("rro_audio")

func build(t,cabin) -> void:
	fahrenheit=cabin.fahrenheit
	var nav:Node3D=cabin.navigation
	var lcd:bool=cabin.touch_display()
	var y_offset:=-.236 if lcd else -.047
	var x_offset:=.048 if cabin.side_keys() and lcd else 0.
	transform=nav.transform.translated_local(Vector3(x_offset,y_offset,.007))
	t.frame=transform
	var metal:Color=cabin.design.chrome
	t.plate(Vector3(0,0,-.011),.33,.174,.019,BASE,.014)
	t.plate(Vector3(0,0,-.005),.323,.166,.012,metal,.012)
	t.plate(Vector3(0,0,-.002),.318,.161,.012,KEY,.009)
	t.plate(Vector3(0,.047,.004),.203,.049,.009,BASE,.006)
	var tint:Color=cabin.accent if lcd else Color("ffb857") if cabin.design.wood else Color("a7f2d8")
	labels.song=lettering("RADIO OFF",0,.047,.021,tint)
	for side in [-1,1]:
		var x:float=side*.13
		var key:="radio" if side<0 else "next"
		controls[key]=Rect2(x-.029,.01,.058,.067)
		for piece in [[.032,.011,BASE],[.027,.017,metal],[.024,.022,KEY],[.021,.024,BASE]]:
			t.tube(Vector3(x,.042,.005),Vector3(x,.042,piece[1]),piece[0],piece[2],24)
		for notch in 7:
			var a:float=(notch-3)*.56
			t.plate(Vector3(x+sin(a)*.029,.042+cos(a)*.029,.013),.002,.002,.002,tint)
		labels[key]=lettering("ON" if side<0 else "››",x,.042,.016 if side<0 else .023,TEXT)
		labels[key].position.z=.025
	button(t,"station","MIX",0.,-.005,.196,tint)
	button(t,"quieter","−",-.128,-.005,.051,tint)
	button(t,"louder","+",.128,-.005,.051,tint)
	button(t,"cooler","−",-.120,-.054,.051,ICE)
	button(t,"heat","+",.020,-.054,.051,WARM)
	labels.temp=lettering("",-.05,-.054,.023,TEXT)
	button(t,"fan","",.096,-.054,.099,TEXT)
	add_child(song)
	add_child(air)
	visibility_changed.connect(suspend)
	load_presets(cabin.listener)
	update_labels()

func load_presets(id:String) -> void:
	if not id or listener==id:return
	listener=id
	var settings:=ConfigFile.new()
	if settings.load(PRESETS)!=OK or not settings.has_section(id):return
	memory=clampi(int(settings.get_value(id,"station",Records.MIX)),1,Records.LAST)
	station=memory if settings.get_value(id,"playing",false) else 0
	setting=clampi(int(settings.get_value(id,"volume",6)),0,10)
	update_labels()

func save_presets() -> void:
	if not listener:return
	var settings:=ConfigFile.new()
	if FileAccess.file_exists(PRESETS) and settings.load(PRESETS)!=OK:return
	settings.set_value(listener,"station",memory)
	settings.set_value(listener,"playing",station!=0)
	settings.set_value(listener,"volume",setting)
	if settings.save(PRESETS)!=OK:push_warning("Could not remember the radio preset.")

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
		"quieter","louder":return ("Volume down" if key=="quieter" else "Volume up")+"   ·   %d%%"%(setting*10)
		"cooler":return "Cooler" if heat>0 else "Maximum cooling"
		"heat":return "Warmer" if heat<4 else "Maximum heat"
		"fan":return "Fan off" if fan==3 else "Fan "+["low","medium","high"][fan]
	return ""

func update_labels() -> void:
	var c:=17+heat*2
	labels.temp.text="%d°F"%roundi(c*1.8+32.) if fahrenheit else "%d°C"%c
	labels.temp.modulate=ICE.lerp(WARM,.25*heat)
	labels.fan.text="FAN "+LEVELS[fan]
	labels.fan.modulate=TEXT if fan==0 else labels.temp.modulate
	labels.station.text=Records.genre(memory).to_upper()
	labels.radio.text="OFF" if station else "ON"
	if not station:
		title=""
		labels.song.text="RADIO OFF"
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
		"mute":
			if setting:
				last_volume=setting
				setting=0
			else:setting=last_volume
			show_level_until=Time.get_ticks_msec()+1550
		"quieter","louder":
			setting=clampi(setting+(1 if key=="louder" else -1),0,10)
			show_level_until=Time.get_ticks_msec()+1550
	if key in ["radio","station","next","quieter","louder","mute"]:save_presets()
	update_labels()

func restore(data:Dictionary) -> void:
	station=int(data.radio)
	if station:memory=station
	cue=int(data.cue)
	heat=int(data.heat)
	fan=int(data.fan)
	setting=clampi(int(data.get("volume",setting)),0,10)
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
	title=track.title
	title_started=Time.get_ticks_msec()
	_show_title()
	song.stream=track.stream
	if is_instance_valid(mixer) and song.stream:mixer.track_changed.emit(track.title,track.genre)
	if song.stream:
		song.volume_db=-80.
		song.play(current.position)

func _show_title() -> void:
	if Time.get_ticks_msec()<show_level_until:
		labels.song.text="VOL   %d%%"%(setting*10)
		return
	if not station:labels.song.text="RADIO OFF"
	if title.is_empty():return
	var label:Label3D=labels.song
	var start:=0
	var width:=int(.185/label.pixel_size)
	if label.font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size).x>width:
		var steps:=floori(maxi(0,Time.get_ticks_msec()-title_started-1350)/190.)
		start=posmod(steps,title.length()+3)
	var line:=(title+"   "+title).substr(start,title.length())
	while line and label.font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size).x>width:
		line=line.left(-1)
	if label.text!=line:label.text=line

func update(dt:float) -> void:
	if not is_visible_in_tree():return
	if Time.get_ticks_msec()>=next_check:
		tune()
		_show_title()
		next_check=Time.get_ticks_msec()+160
	if not is_instance_valid(mixer):return
	if song.playing or volume>0.:
		volume=move_toward(volume,setting*.10 if song.playing else 0.,dt*1.8)
		mixer.car_radio_active=song.playing and setting>0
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
