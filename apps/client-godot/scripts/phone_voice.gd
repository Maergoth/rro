extends Node
## One 40 ms packet carries the call ID and 480 logarithmically companded samples.
## Neither the microphone nor the receive buffer outlives the accepted call.
const HZ:=12000
const FRAMES:=480
const LOG_256:=5.54517744448
var capture:AudioEffectCapture
var mic:AudioStreamPlayer
var speaker:AudioStreamPlayer
var playback:AudioStreamGeneratorPlayback
var bus_name:String
var source_frames:=0
var id:int

static func encode(source:PackedVector2Array,call_id:int) -> PackedByteArray:
	var packet:=PackedByteArray()
	if source.size()<FRAMES:return packet
	packet.resize(4+FRAMES)
	packet.encode_u32(0,call_id)
	var prev:=0
	for i in FRAMES:
		var end:=floori((i+1.)*source.size()/FRAMES)
		var value:=0.
		for j in range(prev,end):
			value+=source[j].x+source[j].y
		value=clampf(value*.5/(end-prev),-1.,1.)
		packet[i+4]=128+roundi(signf(value)*127.*log(1.+255.*absf(value))/LOG_256)
		prev=end
	return packet

static func decode(packet:PackedByteArray,call_id:int) -> PackedVector2Array:
	var output:=PackedVector2Array()
	if packet.size()!=4+FRAMES or packet.decode_u32(0)!=call_id:return output
	output.resize(FRAMES)
	for i in FRAMES:
		var value:float=(packet[i+4]-128.)/127.
		output[i]=Vector2.ONE*signf(value)*(exp(minf(absf(value),1.)*LOG_256)-1.)/255.
	return output

func start(call_id:int) -> void:
	id=call_id
	if DisplayServer.get_name()=="headless":return
	var generator:=AudioStreamGenerator.new()
	generator.mix_rate=HZ
	generator.buffer_length=.18
	speaker=AudioStreamPlayer.new()
	speaker.stream=generator
	add_child(speaker)
	speaker.play()
	playback=speaker.get_stream_playback() as AudioStreamGeneratorPlayback

func unmute() -> bool:
	if mic:return true
	if not id or DisplayServer.get_name()=="headless" or not ProjectSettings.get_setting("audio/driver/enable_input",false):return false
	if AudioServer.get_input_device_list().is_empty():return false
	source_frames=roundi(AudioServer.get_mix_rate()*.04)
	if source_frames<FRAMES:return false
	bus_name="Phone input %d"%get_instance_id()
	var index:=AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,bus_name)
	# Capture on a dedicated muted bus so no local sidetone or game audio
	# enters the call. The game mix only controls received speech.
	AudioServer.set_bus_mute(index,true)
	capture=AudioEffectCapture.new()
	capture.buffer_length=.20
	AudioServer.add_bus_effect(index,capture)
	mic=AudioStreamPlayer.new()
	mic.bus=bus_name
	mic.stream=AudioStreamMicrophone.new()
	add_child(mic)
	mic.play()
	if mic.playing:return true
	mute()
	return false

func mute() -> void:
	if not mic:return
	mic.stop()
	mic.queue_free()
	mic=null
	var index:=AudioServer.get_bus_index(bus_name)
	if index>0:AudioServer.remove_bus(index)
	capture.clear_buffer()
	capture=null

func transmit(socket:WebSocketPeer) -> void:
	if not capture:return
	if socket.get_current_outbound_buffered_amount()>4*(FRAMES+4) or capture.get_frames_available()>source_frames*3:
		capture.clear_buffer()
		return
	while capture.can_get_buffer(source_frames):
		var packet:=encode(capture.get_buffer(source_frames),id)
		if packet.is_empty() or socket.put_packet(packet)!=OK:return

func receive(packet:PackedByteArray,volume:float) -> void:
	if not playback or not playback.can_push_buffer(FRAMES):return
	var frames:=decode(packet,id)
	if not frames.is_empty():
		speaker.volume_db=volume
		playback.push_buffer(frames)

func stop() -> void:
	mute()
	if speaker:speaker.stop()
	playback=null
	id=0

func _exit_tree() -> void:
	stop()
