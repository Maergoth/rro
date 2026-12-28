extends Node
## Personal playback, local reminders and one pending GPS route survive scene changes.
## The only remote read here is the district weather when a paid device is in use.
signal changed
const UI=preload("res://scripts/atlas_ui.gd")
const Records=preload("res://scripts/soundtrack.gd")
const FILE:="user://phone_preferences.cfg"
var game
var audio:=AudioStreamPlayer.new()
var index:=0
var alarm:=0
var alarm_label:Label
var character:=""
var pending:Dictionary={}
var forecast:Array=[]
var district:=""
var forecast_next:=0
var forecast_error:=""
var tick:=0
var minute:=-1
var warning_until:=0

func setup(controller) -> void:
	game=controller
	add_child(audio)
	audio.finished.connect(next)
	var layer:=CanvasLayer.new()
	layer.layer=10
	add_child(layer)
	var canvas:=Control.new()
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	alarm_label=UI.text(canvas,Rect2(0,80,410,58),"",21,UI.PAPER,780,HORIZONTAL_ALIGNMENT_CENTER)
	alarm_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	alarm_label.position.x=(get_viewport().get_visible_rect().size.x-410.)*.5
	alarm_label.add_theme_stylebox_override("normal",UI.box(Color("14314d"),Color("7adfc8"),26,2))
	alarm_label.hide()

func bind_player() -> void:
	var id:=str(game.bootstrap.get("character",{}).get("id",""))
	if id==character:return
	audio.stop()
	audio.stream=null
	game.sound.personal_music=false
	character=id
	alarm_label.hide()
	index=0
	pending={}
	alarm=0
	district=""
	forecast=[]
	if not id:return
	var cfg:=ConfigFile.new()
	if cfg.load(FILE)==OK:alarm=int(cfg.get_value(character,"alarm",0))

func _process(_dt:float) -> void:
	var now:=Time.get_ticks_msec()
	if tick>now:return
	tick=now+250
	bind_player()
	if not character:return
	if playing():audio.volume_db=game.sound.level("music",.48*game.sound.duck)
	if warning_until and now>=warning_until:
		alarm_label.hide()
		warning_until=0
	var seconds:=int(Time.get_unix_time_from_system())
	if alarm>0 and seconds>=alarm:
		alarm_label.text="Alarm    ·    "+alarm_text()
		alarm_label.show()
		warning_until=now+10000
		game.sound.play_effect("alert")
		set_alarm(0)
	if floori(seconds/60.)!=minute:
		minute=floori(seconds/60.)
		changed.emit()

func set_alarm(unix:int) -> void:
	alarm=unix
	var cfg:=ConfigFile.new()
	cfg.load(FILE)
	cfg.set_value(character,"alarm",alarm)
	cfg.save(FILE)
	changed.emit()

func schedule(hour:int,mins:int) -> void:
	var now:=Time.get_time_dict_from_system()
	var left:int=(hour*60+mins-now.hour*60-now.minute)*60-now.second
	set_alarm(int(Time.get_unix_time_from_system())+int(left)+(86400 if left<=0 else 0))

func alarm_text() -> String:
	if not alarm:return "Set alarm"
	var time:=Time.get_time_dict_from_unix_time(alarm+int(Time.get_time_zone_from_system().bias)*60)
	return "%02d:%02d"%[time.hour,time.minute]

func playing() -> bool:
	return audio.playing and not audio.stream_paused

func track_name() -> String:
	return Records.entry(Records.MIX,index)[1]

func play_track() -> void:
	var song:=Records.track(Records.MIX,index)
	if not song.stream:
		game.show_status("This track is unavailable. Try the next song.")
		game.sound.personal_music=false
		return
	audio.stream=song.stream
	audio.stream_paused=false
	audio.volume_db=game.sound.level("music",.48*game.sound.duck)
	audio.play()
	game.sound.personal_music=true
	game.sound.track_changed.emit(song.title,song.genre)
	changed.emit()

func next() -> void:
	index=posmod(index+1,Records.count(Records.MIX))
	play_track()

func toggle() -> void:
	if not audio.stream or (not audio.playing and not audio.stream_paused):play_track()
	else:
		audio.stream_paused=not audio.stream_paused
		game.sound.personal_music=not audio.stream_paused
		changed.emit()

func weather(region:String) -> void:
	if not region or game.bootstrap.character.get("phoneModel")=="basic":return
	if region==district and Time.get_ticks_msec()<forecast_next:return
	if district!=region:forecast=[]
	district=region
	forecast_next=Time.get_ticks_msec()+300000
	forecast_error=""
	var requested_by:=character
	game.api.request_json("/v1/character/forecast?region="+region.uri_encode(),HTTPClient.METHOD_GET,{},func(ok:bool,data:Dictionary,_code:int):
		if character!=requested_by or region!=district:return
		if ok:forecast=data.get("hours",[])
		else:
			forecast_error="Forecast unavailable"
			forecast_next=Time.get_ticks_msec()+30000
		changed.emit(),true)

func plan(place:Dictionary,region:String) -> void:
	# A route can be the first phone action after selecting a character.
	# Bind now so the next alarm tick can't clear a newly chosen address.
	if game:bind_player()
	pending={"place":place,"region":region}

func apply_route(street) -> bool:
	if not pending or pending.region!=street.region:return false
	var place:Dictionary=pending.place
	if place.has("realty"):
		street.shopping_homes=true
		street.realty.selected=place.realty
		street.moved.emit(street.position_2d.x,street.position_2d.y)
	elif not street.has_navigation():return false
	var selected:=false
	for p in street.places:
		if p.id==place.id:
			place=p
			selected=true
			break
	if not selected and place.get("kind")!="pin":
		street.hud.tell("That destination is no longer available.")
		pending={}
		return false
	if place.kind=="pin" or not place.get("accessible",false):
		# A waypoint near a closed venue grants no right to enter it.
		var slot:Dictionary=street.street_slot(Vector2(place.x,place.z),street.yaw)
		place={"kind":"pin","id":"pin","name":place.name,"slot":slot,"x":slot.x,"z":slot.z,"facing":1}
	street.free_roam=true
	street.set_destination(place)
	street.hud.tell(str(place.name)+"   ·   Inspect the For Sale sign on foot" if pending.place.has("realty") else "GPS   ·   "+str(place.name))
	pending={}
	return true
