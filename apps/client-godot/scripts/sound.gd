extends Node
signal track_changed(title:String,genre:String)
## One local mix per game window. Neither UI sounds nor music wait for the host.
const FILE := "user://sound.cfg"
const ROOT := "res://assets/sound/"
const Records=preload("res://scripts/soundtrack.gd")
const MUSIC := ["awning","blueprint","service"]
const EFFECTS := ["tap","back","page","select","credit","complete","miss","door","alert","rank",
	"chop","build","ceramic","glass","paper","sponge","splash","sizzle","pour","wrench","bin",
	"scour","sweep","vacuum","fish_caught","soda_pour","bottle_pour","ice_drop","shaker",
	"bump","fall","slip","tray_drop","drink_drop","plate_load","glass_load","rack_slide",
	"bucket","tool","handwash","door_leaf","chair","deadbolt","timer","wind","panel_slide","ticket_print",
	"paving_step0","paving_step1","grass_step0","grass_step1","floor_step0","floor_step1",
	"linen","bath_fill","bath_drain","shower","cutlery"]
const LEVEL := {"linen":.32,"cutlery":.34,"bath_fill":.29,"bath_drain":.29,"shower":.21,
	"paving_step0":.23,"paving_step1":.27,"floor_step0":.22,"floor_step1":.22,"grass_step0":.18,"grass_step1":.18,
	"tap":.32,"alert":.68,"back":.58,"select":.57,"page":.58,"sizzle":.82,"fish_caught":.72,
	# The bottle recording has 6.4 dB more sustained energy than the valve.
	"scour":.44,"sweep":.50,"vacuum":.36,"soda_pour":.33,"bottle_pour":.16,"ice_drop":.55,"shaker":.38,
	"fall":1.32,"slip":1.25,"bump":.99,"drink_drop":.96,"tray_drop":1.02,"rack_slide":.83,
	"handwash":.54,"bucket":.93,"wind":.25,"timer":.47,"sponge":.72,"splash":.68}
const COOLDOWN := {"alert":600,"wind":100,"tap":50,"chop":50,"sponge":128,"splash":140,"ceramic":55,
	"scour":135,"sweep":185,"vacuum":610,
	"handwash":4500,"chair":1600,"door_leaf":1800,"panel_slide":1000,"deadbolt":500,"timer":1500,"sizzle":450,
	"plate_load":390,"glass_load":390,"rack_slide":550,"fall":900,"slip":900,"bump":520,"ticket_print":1350}
var settings := {"music":43,"effects":72,"muted":false}
var library := {}
var decks: Array[AudioStreamPlayer]=[]
var voices: Array[AudioStreamPlayer]=[]
var last_fx := {}
var active := 0
var voice := 0
var current := ""
var car_radio_active:=false
var personal_music:=false
var background:=""
var station:=-1
var station_epoch_ms:=0
var check_broadcast:=0.
var mix := 0.
var gain := 0.
var last_warning := ""
var rng := RandomNumberGenerator.new()
var fixtures:Array[AudioStreamPlayer]=[]
var room_sources:Array[AudioStreamPlayer3D]=[]
var duck:=1.
var last_impact:=0

func _ready() -> void:
	add_to_group("rro_audio")
	load_settings()
	for key in MUSIC+EFFECTS:
		var path:String=ROOT+key+".ogg"
		var stream:=Records.clip(path,key in MUSIC or key=="shower")
		if not stream:
			push_warning("Missing sound "+key)
			continue
		library[key]=stream
	# Reuse the receipt mechanism, but a kitchen ticket sent in the same
	# course must not consume the bar printer's cooldown.
	if library.has("ticket_print"):library["bar_print"]=library.ticket_print
	for i in 14:
		var track:=AudioStreamPlayer.new()
		track.volume_db=-80
		add_child(track)
		if i<2:decks.append(track)
		else:voices.append(track)
	get_tree().node_added.connect(watch)

func load_settings() -> void:
	var cfg:=ConfigFile.new()
	if cfg.load(FILE)!=OK:return
	for key in ["music","effects"]:
		settings[key]=clampi(int(cfg.get_value("mix",key,settings[key])),0,100)
	settings.muted=bool(cfg.get_value("mix","muted",false))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F8:
		set_mix("muted",not settings.muted)
		get_tree().call_group("rro_mixer","refresh")
		get_viewport().set_input_as_handled()

func save_settings() -> void:
	var cfg:=ConfigFile.new()
	for key in settings:cfg.set_value("mix",key,settings[key])
	if cfg.save(FILE)!=OK:push_warning("Unable to save audio settings.")

func set_mix(key: String,value: Variant) -> void:
	settings[key]=bool(value) if key=="muted" else clampi(int(value),0,100)
	_update_effects()
	save_settings()

func level(key: String,amount: float) -> float:
	if settings.muted:return -80.
	return linear_to_db(maxf(.0001,float(settings[key])*.01*amount))

func music(key: String) -> void:
	if not library.has(key):return
	background=key
	if station<0 and key!=current:_cue(key,library[key])

func set_playlist(key:String,clock_offset:=0) -> void:
	# Align restaurant speakers to the existing realtime handshake. System
	# clock skew and timezone differences cannot select different records.
	if station_epoch_ms!=clock_offset:
		station_epoch_ms=clock_offset
		check_broadcast=0.
	# An empty key means we've left the restaurant. Off is a deliberate
	# silent room, including when a new shift HUD requests the service theme.
	var selected:=-1
	if key!="":
		selected=Records.STATIONS.find_custom(func(label):return label.to_lower()==key)
		if selected<0:selected=Records.MIX
	if station==selected:return
	station=selected
	if station>0:_broadcast()
	elif station<0 and background!="":_cue(background,library[background])
	else:_cue("off",null)

func _broadcast() -> void:
	var now:=(Time.get_ticks_msec()+station_epoch_ms)*.001 if station_epoch_ms else Time.get_unix_time_from_system()
	var live:=Records.on_air(station,now)
	check_broadcast=minf(15.,live.remaining)
	var key:="station/%d/%d"%[station,live.index]
	if current!=key or not decks[active].playing:
		var track:=Records.track(station,live.index)
		_cue(key,track.stream,live.position)
		if track.stream:track_changed.emit(track.title,track.genre)
	elif absf(decks[active].get_playback_position()-live.position)>.45:
		decks[active].seek(live.position)

func _cue(key:String,stream:AudioStream,position:=0.) -> void:
	current=key
	active=1-active
	decks[active].stop()
	decks[active].stream=stream
	decks[active].volume_db=-80
	if stream:decks[active].play(position)
	mix=0.
	last_warning=""

func _process(delta: float) -> void:
	if station>0:
		check_broadcast-=delta
		if check_broadcast<=0.:_broadcast()
	var talking:=is_instance_valid(get_tree().get_first_node_in_group("guest_dialogue"))
	duck=move_toward(duck,.28 if talking else 1.,delta*(7. if talking else 1.5))
	_update_effects()
	if current.is_empty():return
	mix=minf(mix+delta*1.16,1.)
	var busy:=is_instance_valid(get_parent().activity_window)
	gain=move_toward(gain,0. if car_radio_active or personal_music else .245 if busy else .47,delta*1.1)
	decks[active].volume_db=level("music",gain*mix*duck)
	var old:=decks[1-active]
	if old.playing:
		old.volume_db=level("music",gain*(1.-mix)*duck)
		if mix>=1.:old.stop()

# Water follows the physical fixture and stops the instant it is put
# away or the room closes. Don't borrow a one-shot voice for a loop.
func fixture(key:String,mount:Node) -> void:
	if not library.has(key) or not is_instance_valid(mount):return
	var player:=AudioStreamPlayer.new()
	player.stream=library[key]
	player.set_meta("amount",LEVEL[key]*.47)
	player.volume_db=level("effects",LEVEL[key]*.47*duck)
	mount.add_child(player)
	fixtures.append(player)
	player.finished.connect(player.queue_free)
	player.play()

func _update_effects() -> void:
	for i in range(fixtures.size()-1,-1,-1):
		var source:=fixtures[i]
		if not is_instance_valid(source) or not source.is_inside_tree():
			fixtures.remove_at(i)
		else:source.volume_db=level("effects",source.get_meta("amount")*duck)
	for player in voices:
		if player.playing:player.volume_db=level("effects",player.get_meta("amount",1.)*duck)
	for i in range(room_sources.size()-1,-1,-1):
		var player:=room_sources[i]
		if not is_instance_valid(player) or not player.is_inside_tree():
			room_sources.remove_at(i)
			continue
		var ear:=player.get_viewport().get_camera_3d()
		var distance:=ear.global_position.distance_squared_to(player.global_position) if ear else 0.
		player.volume_db=level("effects",player.get_meta("amount")*duck/(1.+.11*distance))

func _allow(key:String,room:=false) -> bool:
	if settings.muted or not settings.effects or not library.has(key):return false
	# Each appliance already rings once per grip. Simultaneous alarms are distinct.
	if room and key=="timer":return true
	var now:=Time.get_ticks_msec()
	# A creator choice can also call celebrate() on release. Keep one click.
	if key=="select" and now-last_fx.get("tap",-1000)<150:return false
	var id:="room/"+key if room else key
	var interval:int=COOLDOWN.get(key,115)
	if now-last_fx.get(id,-10000)<(maxi(550,interval) if room else interval):return false
	last_fx[id]=now
	return true

func spatial(key:String,room:Node3D,point:Vector3,amount:float,offset:=0.) -> void:
	# An expired report must not consume a voice or start a cooldown.
	if offset>0. and (not library.has(key) or offset>=library[key].get_length()):return
	var urgent:=key in ["fall","slip","bump","tray_drop","drink_drop","timer","bar_print"]
	if room_sources.size()>=6 and not urgent:return
	if not _allow(key,true):return
	if room_sources.size()>=6:
		# A nearby crash may interrupt ordinary room sounds, never a guest
		# voice. Keep the body and dropped-object sounds on separate sources.
		var oldest:=0
		for i in room_sources.size():
			if not is_instance_valid(room_sources[i]) or not room_sources[i].get_meta("urgent",false):
				oldest=i
				break
		var old:=room_sources[oldest]
		room_sources.remove_at(oldest)
		if is_instance_valid(old):
			old.stop()
			old.queue_free()
	var player:=AudioStreamPlayer3D.new()
	player.stream=library[key]
	player.pitch_scale=rng.randf_range(.93,1.07)
	# Use a bounded rolloff so a very close source cannot undo the slider.
	player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.panning_strength=.77
	player.max_db=-9.
	player.set_meta("amount",amount)
	player.set_meta("urgent",urgent)
	room.add_child(player)
	player.position=point
	player.finished.connect(player.queue_free)
	room_sources.append(player)
	_update_effects()
	player.play(offset)

func play_effect(key: String) -> void:
	if key in ["pour","soda_pour","bottle_pour"]:
		end_pour()
		last_fx.erase(key)
	if not _allow(key):return
	var player:=voices[voice]
	voice=(voice+1)%voices.size()
	player.stream=library[key]
	player.pitch_scale=rng.randf_range(.942,1.05) if "_step" in key or key in ["chop","sponge","ceramic","paper","wrench","bin","build","splash","glass","rack_slide","glass_load","plate_load","wind","bucket","tool","fall","slip","bump","tray_drop","drink_drop"] else 1.
	var amount: float=LEVEL.get(key,1.)*.47
	player.set_meta("amount",amount)
	player.volume_db=level("effects",amount*duck)
	player.play()

static func impact_sound(hit:Dictionary) -> String:
	return "slip" if hit.get("wet") else "fall" if hit.get("fall") else "bump"

static func drop_sound(result:Dictionary) -> String:
	return "drink_drop" if result.get("dropped")=="drink" else "tray_drop" if result.get("dropped")=="tray" else ""

func receipt(result:Dictionary) -> void:
	# A movement acknowledgement may be replayed after reconnect. Only
	# one body impact and one dropped object belong to the same fall.
	if result.has("impact"):
		var hit:Dictionary=result.impact
		if int(hit.until)<=last_impact:return
		last_impact=int(hit.until)
		play_effect(impact_sound(hit))
		var drop:=drop_sound(result)
		if drop:play_effect(drop)
	elif result.get("traySpilled"):play_effect("tray_drop")
	elif result.has("equipment"):play_effect("bucket" if result.equipment=="mop" else "tool")
	elif result.get("washingUntil",0)>0:play_effect("handwash")
	elif result.get("bagCarried") or result.get("bagRemoved"):play_effect("bin")
	elif result.get("rewash") or result.get("washed"):play_effect("splash")
	elif result.get("pieces",0)>0 or result.get("cleanCarried"):play_effect("rack_slide")
	elif result.get("drinkCarried"):play_effect("glass_load")
	elif result.has("doorLocked") and not result.has("state"):play_effect("deadbolt")

func end_pour() -> void:
	for player in voices:
		if player.playing and player.stream in [library.get("pour"),library.get("soda_pour"),library.get("bottle_pour")]:player.stop()

func warnings(snapshot: Dictionary,id: String) -> void:
	var names:=PackedStringArray()
	for task in snapshot.get("tasks",[]):
		if task.get("claimedByCharacterId")==id and task.get("context",{}).get("panCue"):
			names.append(str(task.id))
	var warning:=",".join(names)
	if warning!="" and warning!=last_warning:play_effect("alert")
	last_warning=warning

func watch(node: Node) -> void:
	if node is BaseButton and get_parent().is_ancestor_of(node):
		# Moving existing controls onto a handheld screen re-enters the tree.
		var callback:=button.bind(node)
		if not node.button_down.is_connected(callback):node.button_down.connect(callback)

func button(control: BaseButton) -> void:
	if control.disabled:return
	var parent:=control.get_parent()
	while parent and parent!=get_parent():
		if parent.has_signal("played"):return
		parent=parent.get_parent()
	var caption: String=control.text.strip_edges().to_lower() if control is Button else ""
	if caption.begins_with("back") or caption.begins_with("cancel") or caption.begins_with("return"):play_effect("back")
	elif caption.begins_with("next") or caption.begins_with("play"):play_effect("page")
	else:play_effect("tap")
