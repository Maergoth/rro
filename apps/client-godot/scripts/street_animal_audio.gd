extends RefCounted
# Short, dry reactions for the existing positional effects mixer. Produce
# PCM on the same worker that reads the other sounds for the street.
const Samples=preload("res://scripts/car_audio.gd")
const PURR:="street_cat_purr"
const HUFF:="street_dog_huff"

static func prepare(samples:Dictionary,vehicle:bool,animals:bool) -> void:
	if vehicle:Samples.synthesize(samples)
	if animals:
		samples[PURR]=voice(true)
		samples[HUFF]=voice(false)

static func voice(cat:bool) -> PackedByteArray:
	var noise:=RandomNumberGenerator.new()
	noise.seed=379 if cat else 814
	var pcm:=PackedFloat32Array()
	var duration:=1.24 if cat else .72
	pcm.resize(roundi(Samples.RATE*duration))
	var phase:=0.
	var low:=0.
	var breath:=0.
	for i in pcm.size():
		var t:float=float(i)/Samples.RATE
		var air:float=noise.randf_range(-1.,1.)
		low+=.061*(air-low)
		breath+=.48*(air-breath)
		var hiss:=breath-low
		var envelope:=smoothstep(0.,.048,t)*(1.-smoothstep(duration-.16,duration,t))
		if cat:
			# Each glottal pulse excites a short soft vibration. Slow at
			# the change of breath, with some of the rumble audible above bass.
			var inhale:=sin(t*5.7)
			phase=fposmod(phase+(25.4+1.8*inhale+.47*low)/Samples.RATE,1.)
			var trill:=sin(phase*TAU*3.45)+.48*sin(phase*TAU*6.8)
			var grain:=trill*exp(-4.9*phase)+.12*sin(phase*TAU*2.)
			pcm[i]=(.46+.41*absf(inhale))*envelope*(.49*grain+.09*hiss+.14*low)
		else:
			# Two uneven, breathy exhales through an open mouth.
			var first:=exp(-112.*(t-.146)*(t-.146))
			var second:=exp(-76.*(t-.458)*(t-.458))
			phase+=TAU*(195.+42.*first+19.*second+7.*low)/Samples.RATE
			var chest:=.085*sin(phase)+.043*sin(2.*phase+.36)
			pcm[i]=envelope*(first+.64*second)*(.47*hiss+.36*low+chest)
	return Samples.encode(pcm)

static func respond(animal:Node3D,cat:bool,offset:float) -> void:
	if not animal.is_inside_tree():return
	var mixer=animal.get_tree().get_first_node_in_group("rro_audio")
	if mixer:mixer.spatial(PURR if cat else HUFF,animal,Vector3.ZERO,.83 if cat else .54,offset)
