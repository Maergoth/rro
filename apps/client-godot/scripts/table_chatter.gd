extends RefCounted
## One spatial source per occupied table. A single speaker takes a turn,
## sometimes getting a quick reply, sometimes a longer break between topics.
const BANK:="res://assets/sound/guests/murmurs.bank"
const TAKES:=8
const CAST:=6
var clips:Array[AudioStreamOggVorbis]=[]
var tables:Dictionary={}
var mixer:Node
var scan_in:=0.
var duck:=1.
var rng:=RandomNumberGenerator.new()
var loaded:=false

func _load_bank() -> void:
	loaded=true
	var file:=FileAccess.open(BANK,FileAccess.READ)
	if not file:return
	for i in CAST*TAKES:
		var length:=file.get_32()
		if length<=0 or length>file.get_length()-file.get_position():return
		var stream:=AudioStreamOggVorbis.load_from_buffer(file.get_buffer(length))
		if not stream:return
		clips.append(stream)

func _scan(view) -> void:
	var occupied:={}
	for guest in view.diners.guests.values():
		if guest.leaving or guest.sit<.7 or not guest.table:continue
		if not occupied.has(guest.table):occupied[guest.table]=[]
		occupied[guest.table].append(guest.actor.position+Vector3.UP*1.05)
	for player in view.actors.values():
		if not player.has("seat"):continue
		var table:String=player.seat.table
		if not occupied.has(table):occupied[table]=[]
		occupied[table].append(player.actor.position+Vector3.UP*1.05)
	for key in tables.keys():
		if occupied.has(key):continue
		tables[key].speaker.stop()
		tables[key].speaker.queue_free()
		tables.erase(key)
	for key in occupied:
		if not tables.has(key):
			var speaker:=AudioStreamPlayer3D.new()
			# The slider must stay effective even with the ear against the
			# speaker. Use a bounded rolloff below, with 3D panning here.
			speaker.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
			speaker.panning_strength=.78
			view.room.add_child(speaker)
			tables[key]={"speaker":speaker,"voice":rng.randi_range(0,CAST-1),
				"next":rng.randf_range(.35,2.8),"seat":-1,"last":-1,"gain":0.}
		tables[key].seats=occupied[key]

func update(view,delta:float) -> void:
	if not is_instance_valid(mixer):
		mixer=view.get_tree().get_first_node_in_group("rro_audio")
		if not is_instance_valid(mixer):return
	scan_in-=delta
	if scan_in<=0.:
		scan_in=.18
		_scan(view)
	if not tables:return
	if not loaded:_load_bank()
	if clips.size()!=CAST*TAKES:return
	# Stay quiet through the pauses *inside* an order too.
	var listening:=is_instance_valid(view.get_tree().get_first_node_in_group("guest_dialogue"))
	duck=move_toward(duck,.105 if listening else 1.,delta*(9. if listening else 1.4))
	var mix:=float(mixer.level("effects",1.))
	var density:=1./sqrt(maxf(1.,tables.size()*.35))
	for state in tables.values():
		var speaker:AudioStreamPlayer3D=state.speaker
		if mix<=-79.:
			speaker.stop()
			continue
		if not speaker.playing:
			state.next-=delta
			if state.next>0.:continue
			var count:int=state.seats.size()
			state.seat=(state.seat+1)%count
			speaker.position=state.seats[state.seat]
			var take:int=((state.voice+state.seat)%CAST)*TAKES+rng.randi_range(0,TAKES-1)
			if take==state.last:take+=1 if take%TAKES<TAKES-1 else -1
			state.last=take
			speaker.stream=clips[take]
			speaker.pitch_scale=rng.randf_range(.94,1.06)
			state.gain=rng.randf_range(.17,.27) if count>1 else .13
			state.next=rng.randf_range(4.,9.) if count==1 else rng.randf_range(.25,1.2) if rng.randf()<.55 else rng.randf_range(2.,5.5)
			speaker.play()
		var distance_squared:=speaker.position.distance_squared_to(view.lens.position)
		var level:float=state.gain*duck*density/(1.+.075*distance_squared)
		speaker.volume_db=maxf(-80.,mix+linear_to_db(level))
