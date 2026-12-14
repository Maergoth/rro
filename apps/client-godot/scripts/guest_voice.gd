extends AudioStreamPlayer
## Play the guest's exact words from the order pad or service board.
## Missing clips leave the visible request intact without guessing an order.
const CAST:=["m1","m2","m3","f1","f2","f3"]
# Match tableParty() in seat-service.ts, including its alternating speakers.
const SEAT_VOICES:=["m1","f1","m2","f2","m3","f3"]
const LINKS:=["the","a","an","some","and","through","ways"]
const DIRECTORY:="res://assets/sound/guests/"
var voice_id: String
var word_starts:=PackedFloat32Array()
var starts:=PackedFloat32Array()
var tracks: Array[AudioStreamOggVorbis]=[]
var cursor:=0
var mixer: Node
static var last_take: Dictionary={}
static var take_rng:=RandomNumberGenerator.new()

static func normalize(line:String) -> String:
	var key:=line.to_lower()
	for punctuation in ["…",".",",","!","?","’","'","“","”",":",";","—"]:
		key=key.replace(punctuation,"")
	return key.strip_edges()

static func match_phrases(line:String,index:Dictionary) -> Array:
	var lookup:={}
	var longest:=0
	for row in index.values():
		var key:=normalize(row[0])
		lookup[key]=row
		longest=maxi(longest,key.count(" ")+1)
	var words:=normalize(line).split(" ",false)
	var result:=[]
	var first:=0
	while first<words.size():
		var end:=mini(first+longest,words.size())
		while end>first:
			var phrase:=" ".join(words.slice(first,end))
			if lookup.has(phrase):
				result.append(lookup[phrase])
				break
			end-=1
		if end==first:return []
		first=end
	return result

static func decode_take(bank:FileAccess,base:int,span:Array) -> AudioStreamOggVorbis:
	if span.size()!=2:return null
	var start:=int(span[0])
	var length:=int(span[1])
	if start<0 or length<4 or base+start+length>bank.get_length():return null
	bank.seek(base+start)
	return AudioStreamOggVorbis.load_from_buffer(bank.get_buffer(length))

func recording(bank:FileAccess,base:int,clip:Array) -> AudioStreamOggVorbis:
	# Actor banks can carry extra takes with exactly the same playback time.
	# Keep the last choice across speakers, keyed by cast member and phrase.
	if clip.size()>5 and clip[5] is Array and not clip[5].is_empty():
		var key:=voice_id+"/"+str(clip[0])
		var count:int=1+clip[5].size()
		var n:=take_rng.randi_range(0,count-1)
		if last_take.has(key):n=(int(last_take[key])+take_rng.randi_range(1,count-1))%count
		last_take[key]=n
		if n and clip[5][n-1] is Array:
			var alternate:=decode_take(bank,base,clip[5][n-1])
			if alternate:return alternate
			last_take[key]=0
	return decode_take(bank,base,[clip[1],clip[2]])

func prepare(order:Dictionary) -> bool:
	if order.get("seen",false) or not order.get("line",""):return false
	voice_id=order.get("voice","")
	if voice_id not in CAST:voice_id=CAST[absi(str(order.table).hash())%CAST.size()]
	var path:=DIRECTORY+voice_id+".bank"
	if not FileAccess.file_exists(path):return false
	var bank:=FileAccess.open(path,FileAccess.READ)
	if not bank:return false
	var size:=bank.get_32()
	if size<=0 or size>bank.get_length()-4:return false
	var index:Variant=JSON.parse_string(bank.get_buffer(size).get_string_from_utf8())
	if not index is Dictionary:return false
	var clips:=match_phrases(order.line,index)
	if clips.is_empty():return false
	var audio_ms:=0.
	var gaps:=0.
	for clip in clips:
		var decoded:=recording(bank,4+size,clip)
		if not decoded:return false
		tracks.append(decoded)
		audio_ms+=float(clip[3])
		gaps+=float(clip[4])
	gaps-=float(clips[-1][4])
	# A new server budgets the recorded take and each phrase break. Older
	# tickets may only have an estimated total duration.
	var planned:Array=order.get("phraseGaps",[])
	# Checkbacks and practice have persistent captions, no timed recall.
	# Keep articles and number ranges together, with room between sentences.
	if not order.has("readMs"):
		planned=[]
		for i in clips.size():
			var left:=normalize(clips[i][0])
			var right:=normalize(clips[i+1][0]) if i+1<clips.size() else ""
			planned.append(60 if left in LINKS or right in LINKS else 340 if left=="please" else 175)
	var timed:=planned.size()==clips.size()
	var budget:=float(order.get("readMs",audio_ms+gaps+82.))-82.
	if budget<audio_ms*.64:return false
	pitch_scale=1. if timed else clampf((audio_ms+gaps*.38)/budget,.96,1.56)
	var gap_scale:=clampf((budget-audio_ms/pitch_scale)/maxf(1.,gaps),.15,1.9)
	var elapsed:=0.
	for clip in clips:
		starts.append(elapsed)
		var spoken_ms:=float(clip[3])/pitch_scale
		var count:=str(clip[0]).split(" ",false).size()
		for i in count:word_starts.append(elapsed+i*spoken_ms/count)
		var pause_ms:=float(planned[starts.size()-1]) if timed else float(clip[4])*gap_scale
		elapsed+=spoken_ms+pause_ms
	if word_starts.size()!=str(order.line).split(" ",false).size():return false
	mixer=get_tree().get_first_node_in_group("rro_audio")
	return true

# Run only when a fresh board opens. The caller can queue the next diner
# after the returned end time. Never read a missing phrase or a staff cue.
static func request(board:Control,line:String,seed_value:int,seat:=1,delay_ms:=0) -> int:
	if not board.is_visible_in_tree():return delay_ms
	var party:=str(board.get_meta("party_id",""))
	var first:=int(("table/"+party).sha256_buffer()[7]) if party else seed_value
	var voice:String=SEAT_VOICES[posmod(first+seat-1,SEAT_VOICES.size())]
	var reader:=new()
	board.add_child(reader)
	if not reader.prepare({"line":line,"voice":voice}):
		reader.free()
		return delay_ms
	var length_ms:=ceili(reader.starts[-1]+reader.tracks[-1].get_length()*1000.)
	var schedule:=reader.create_tween()
	if delay_ms:schedule.tween_interval(delay_ms*.001)
	schedule.tween_method(reader.at_time,0,length_ms,length_ms*.001)
	schedule.tween_interval(.08)
	schedule.tween_callback(reader.queue_free)
	board.visibility_changed.connect(reader.cancel_request)
	board.connect("played",reader.cancel_request.unbind(1))
	return delay_ms+length_ms

func cancel_request() -> void:
	stop()
	queue_free()

func at_time(ms:int) -> void:
	if is_queued_for_deletion():return
	volume_db=mixer.level("effects",.95) if is_instance_valid(mixer) else -4.
	if cursor>=starts.size() or ms<starts[cursor]:return
	# A slow frame can skip a beat. Never replay a backlog over the menu.
	while cursor+1<starts.size() and ms>=starts[cursor+1]:cursor+=1
	stream=tracks[cursor]
	var seek_seconds:=maxf(0.,(ms-starts[cursor]-30.)*.001*pitch_scale)
	if seek_seconds<stream.get_length():play(seek_seconds)
	cursor+=1
