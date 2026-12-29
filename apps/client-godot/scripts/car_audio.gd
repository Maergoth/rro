extends Node
## The game mixer owns the samples and playback. A door can finish latching
## after the vehicle view disappears, and F8 and the effects slider still work.
const RATE:=16000
const HORN:="car_horn"
const OPEN:="car_unlatch"
const SHUT:="car_latch"
const CLICK:="car_switch"
var mixer
var last_horn:=-300

func setup() -> void:
	mixer=get_tree().get_first_node_in_group("rro_audio")
	if not mixer or mixer.library.has(HORN):return
	# Standalone drives can start without building a district.
	var samples:={}
	synthesize(samples)
	install(mixer.library,samples)

# The loader hands the worker a private dictionary. The scene, mixer
# and playback resources stay on the main thread.
static func synthesize(samples:Dictionary) -> void:
	samples[HORN]=horn_sample()
	# Each impact describes start, body frequency, damping time and gain.
	samples[OPEN]=mechanism([
		Vector4(0.,1040.,.009,.24),Vector4(.023,480.,.018,.31),
		Vector4(.068,176.,.034,.26),Vector4(.092,870.,.011,.11)])
	samples[SHUT]=mechanism([
		Vector4(0.,136.,.031,.28),Vector4(.021,81.,.058,.53),
		Vector4(.029,540.,.012,.23),Vector4(.053,279.,.024,.17)])
	samples[CLICK]=mechanism([
		Vector4(0.,1280.,.006,.27),Vector4(.018,760.,.008,.17)])

static func install(library:Dictionary,samples:Dictionary) -> void:
	for key:String in samples:
		if not library.has(key):library[key]=wave(samples[key])

func horn() -> void:
	var now:=Time.get_ticks_msec()
	if not is_instance_valid(mixer) or now-last_horn<270:return
	last_horn=now
	mixer.play_effect(HORN)

func door(open:bool) -> void:
	if is_instance_valid(mixer):mixer.play_effect(OPEN if open else SHUT)

func click() -> void:
	if is_instance_valid(mixer):mixer.play_effect(CLICK)

static func encode(pcm:PackedFloat32Array) -> PackedByteArray:
	var bytes:=PackedByteArray()
	bytes.resize(pcm.size()*2)
	for i in pcm.size():
		bytes.encode_s16(i*2,roundi(clampf(pcm[i],-1.,1.)*32767.))
	return bytes

static func sample_wave(pcm:PackedFloat32Array) -> AudioStreamWAV:
	return wave(encode(pcm))

static func wave(bytes:PackedByteArray) -> AudioStreamWAV:
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.data=bytes
	return stream

static func horn_sample() -> PackedByteArray:
	# A pair of gently saturated reeds. The higher voice starts a few
	# milliseconds later and falls away first as the horn is released.
	var pcm:=PackedFloat32Array()
	pcm.resize(roundi(.27*RATE))
	for i in pcm.size():
		var t:=float(i)/RATE
		var phase:=TAU*(t+.00036*exp(-125.*t))
		var low:=sin(397.*phase)+.31*sin(794.*phase)
		var high:=sin(508.*phase)+.23*sin(1016.*phase)
		var attack:=smoothstep(0.,.013,t)*(1.-smoothstep(.196,.27,t))
		var treble:=smoothstep(.005,.021,t)*(1.-smoothstep(.181,.237,t))
		pcm[i]=.35*tanh(low*attack+.81*high*treble)
	return encode(pcm)

static func mechanism(hits:Array[Vector4]) -> PackedByteArray:
	var random:=RandomNumberGenerator.new()
	random.seed=1367
	var pcm:=PackedFloat32Array()
	for hit in hits:
		var start:=roundi(hit.x*RATE)
		var count:=roundi(5.*hit.z*RATE)
		if start+count>pcm.size():pcm.resize(start+count)
		for i in count:
			var t:=float(i)/RATE
			var envelope:=exp(-t/hit.z)
			var phase:=TAU*hit.y*t*(1.+.12*envelope)
			var tone:=sin(phase)+.29*sin(phase*2.61)
			var snap:=random.randf_range(-.7,.7)*envelope
			pcm[start+i]+=hit.w*envelope*smoothstep(0.,.001,t)*(tone+snap)
	return encode(pcm)
