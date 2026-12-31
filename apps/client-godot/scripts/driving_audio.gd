extends Node
## Only the occupied vehicle mixes sound. A rider hears the same engine
## shifts as the driver without transmitting tachometer or audio state.
const Records=preload("res://scripts/soundtrack.gd")
const PATH:="res://assets/sound/road/"
const VOICES:=5
const MOTOR:=0
const LOAD:=1
const TIRES:=2
const WIND:=3
const BRAKE:=4
var street
var mixer
var layers:Array[AudioStreamPlayer]=[]
var levels:=PackedFloat32Array()
var clips:={}
var hit:=AudioStreamPlayer.new()
var impact_gain:=0.
var impact_at:=-1000
var last_speed:=0.
var brake:=0.
var running:=false
var cabin_filter:AudioEffectLowPassFilter
var engine_bus:=""
var opening:=1.

func _init() -> void:
	add_child(hit)

func setup(view,mount:Node=null) -> void:
	street=view
	var owner_node:Node=mount if mount else view
	owner_node.add_child(self)
	mixer=get_tree().get_first_node_in_group("rro_audio")
	if not mixer:
		set_process(false)
		return
	owner_node.visibility_changed.connect(visibility)
	levels.resize(VOICES)
	for n in VOICES:
		var layer:=AudioStreamPlayer.new()
		layer.volume_db=-80.
		add_child(layer)
		layers.append(layer)

func visibility() -> void:
	if not get_parent().is_visible_in_tree():silence()

func silence() -> void:
	if running:
		for layer in layers:layer.stop()
		running=false
		levels.fill(0.)
		brake=0.
		last_speed=0.
	if hit.playing:hit.stop()

func _exit_tree() -> void:
	if engine_bus:
		var slot:=AudioServer.get_bus_index(engine_bus)
		if slot>0:AudioServer.remove_bus(slot)
		cabin_filter=null
		engine_bus=""

# Isolate vehicle noise. The radio, dialog and UI stay clear. Build the
# filter on first use, never while looking out the window from indoors.
func cabin_noise(amount:float,dt:float) -> void:
	if not cabin_filter:
		engine_bus="Cabin_"+str(get_instance_id())
		AudioServer.add_bus()
		var channel:=AudioServer.bus_count-1
		AudioServer.set_bus_name(channel,engine_bus)
		cabin_filter=AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(channel,cabin_filter)
		for voice in layers:voice.bus=engine_bus
		opening=amount
	opening=move_toward(opening,amount,dt*3.7)
	cabin_filter.cutoff_hz=lerpf(1250.,19500.,opening*opening)

func clip(key:String,loop:=true) -> AudioStreamOggVorbis:
	if not clips.has(key):clips[key]=Records.clip(PATH+key+".ogg",loop)
	return clips[key]

func impact(severity:float) -> void:
	if not is_instance_valid(mixer) or not get_parent().is_visible_in_tree() or street.frozen:return
	var now:=Time.get_ticks_msec()
	if now-impact_at<185 or severity<=0.:return
	impact_at=now
	var strength:=clampf(severity,0.,1.)
	impact_gain=.145+.7*sqrt(strength)
	hit.stream=clip("spokes" if street.bicycle else "dent",false)
	hit.pitch_scale=1.32-.54*strength
	hit.volume_db=mixer.level("effects",impact_gain)
	hit.play()

func layer(slot:int,key:String,pitch:float,amount:float,dt:float) -> void:
	var player:=layers[slot]
	var gain:=lerpf(levels[slot],amount*lerpf(.43,1.,opening),1.-exp(-dt*17.))
	levels[slot]=gain
	if gain<.0008:
		if player.playing:player.stop()
		return
	if player.stream!=clip(key):player.stream=clips[key]
	player.pitch_scale=clampf(pitch,.24,3.1)
	player.volume_db=mixer.level("effects",gain)
	if not player.playing:player.play()

static func block(recipe:String) -> String:
	match recipe:
		"woody","tailfin","muscle","gt","hyper":return "eight"
		"trail","wedge","tuner","speedster":return "six"
	return "four"

func _process(dt:float) -> void:
	if not get_parent().is_visible_in_tree() or street.frozen or not street.focused:
		silence()
		return
	if hit.playing:hit.volume_db=mixer.level("effects",impact_gain)
	if not street.driving or (street.dealer and street.dealer.seated and not street.dealer.testing):
		if running:silence()
		return
	var speed:=absf(street.speed)
	var coast:=(last_speed-speed)/dt if dt>0. and running else 0.
	last_speed=speed
	running=true
	var airflow:=0.
	if street.bicycle:
		if cabin_filter:cabin_noise(1.,dt)
		airflow=1.
		var cadence:=smoothstep(.04,1.3,speed)
		# A powered crank pulls the chain. Releasing the pedals ticks the hub.
		var freewheel:=smoothstep(.62,1.55,coast)
		layer(MOTOR,"chain",speed*.16,.124*cadence*(1.-freewheel),dt)
		layer(LOAD,"hub",speed*.17,.117*cadence*freewheel,dt)
		brake=street.cockpit.braking
	else:
		var cabin=street.cockpit.cabin_view
		var cluster=cabin.cluster
		cabin_noise(1. if cabin.roadster else maxf(maxf(cabin.window_drop[0],cabin.window_drop[1]),maxf(cabin.swing[0],cabin.swing[1])),dt)
		airflow=lerpf(.24,1.,opening)
		if cluster.electric:
			layer(MOTOR,"electric",.38+speed*.069,(.047+.092*absf(cluster.motor_load))*smoothstep(.1,2.5,speed),dt)
			layer(LOAD,"intake",1.,0.,dt)
		else:
			var pitch:=float(cluster.engine_rpm)/2400.
			var power:float=cluster.throttle
			layer(MOTOR,block(street.vehicle_recipe),pitch,.092+.127*power+.048*minf(pitch,1.8),dt)
			layer(LOAD,"intake",.47+.63*pitch,.089*power,dt)
		brake=smoothstep(1.5+.13*speed,12.,coast)
	var pace:=speed/(10. if street.bicycle else 32.)
	var roll:=smoothstep(.04,2.,speed)
	layer(TIRES,"tire",.61+pace*.71,(.046+.098*pace)*roll,dt)
	layer(WIND,"wind",.74+pace*.45,airflow*.129*smoothstep(.02,1.19,pace),dt)
	layer(BRAKE,"brake",.81+.34*pace,.109*brake*roll,dt)
