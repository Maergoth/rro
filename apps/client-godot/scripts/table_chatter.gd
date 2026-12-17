extends RefCounted
## One spatial source per occupied table. A single speaker takes a turn,
## sometimes getting a quick reply, sometimes a longer break between topics.
const BANK:="res://assets/sound/guests/murmurs.bank"
const TAKES:=8
const CAST:=6
signal turn(members:Array,seat:int,duration:float)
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
	var members:={}
	for id in view.diners.guests:
		var guest:Dictionary=view.diners.guests[id]
		if guest.leaving or guest.sit<.7 or not guest.table:continue
		if not occupied.has(guest.table):
			occupied[guest.table]=[]
			members[guest.table]=[]
		members[guest.table].append(id)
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
			speaker.panning_strength=1.3
			view.room.add_child(speaker)
			tables[key]={"speaker":speaker,"voice":rng.randi_range(0,CAST-1),
				"next":rng.randf_range(.35,2.8),"seat":-1,"last":-1,"gain":0.}
		tables[key].seats=occupied[key]
		tables[key].members=members.get(key,[])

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
	# Base the crowd mix on nearby voices. Far-away seats should not drown
	# out or turn down the conversation immediately beside the listener.
	var nearby:=0.
	for state in tables.values():
		var seats:Array=state.seats
		var seat:Vector3=seats[clampi(state.seat,0,seats.size()-1)]
		nearby+=1./(1.+.14*seat.distance_squared_to(view.lens.position))
	var density:=1./sqrt(maxf(1.,nearby*.48))
	for state in tables.values():
		var speaker:AudioStreamPlayer3D=state.speaker
		var muted:=mix<=-79.
		if muted and speaker.playing:speaker.stop()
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
			state.gain=rng.randf_range(.29,.46) if count>1 else .22
			state.next=rng.randf_range(4.,9.) if count==1 else rng.randf_range(.25,1.2) if rng.randf()<.55 else rng.randf_range(2.,5.5)
			var duration:float=speaker.stream.get_length()/speaker.pitch_scale
			if state.members.size()>1:turn.emit(state.members,state.seat,duration)
			# Keep the social rhythm when sound effects are muted.
			if muted:
				state.next+=duration
				continue
			speaker.play()
		# Follow the speaking seat, including a table being joined or moved.
		speaker.position=state.seats[clampi(state.seat,0,state.seats.size()-1)]
		var distance_squared:=speaker.position.distance_squared_to(view.lens.position)
		var level:float=state.gain*duck*density/(1.+.16*maxf(0.,distance_squared-1.))
		speaker.volume_db=maxf(-80.,mix+linear_to_db(level))
