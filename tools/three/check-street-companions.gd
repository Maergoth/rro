extends SceneTree
const Walkers=preload("res://scripts/city_walkers.gd")
const Animal=Walkers.Animal

class Street extends Node3D:
	var gallery:=0.
	var wall:=false
	var trip:={"unit":{"centerX":32.,"centerZ":43.,"width":20.,"depth":15.,"stories":20}}
	var origins:={}
	var ground
	func height_at(_p:Vector2) -> float:return 2.
	func clear_at(_from:Vector2,_to:Vector2,_radius:float) -> bool:return not wall

class Neighbourhood extends Node:
	const REPORT:=.55
	var elapsed:=0.
	var district:=Street.new()
	var camera:=Camera3D.new()
	var game:={"bootstrap":{"character":{}}}
	var ride:={"driver_id":"","rider":false}
	var furniture
	var exit_motion
	var busy:=false
	var player:=Vector2.ZERO
	var aim:=0.
	var tilt:=-.8
	var car
	var peers
	func driving() -> bool:return false
	func active() -> bool:return false
	func tell(_msg:String,_t:float) -> void:pass

func check_observer(city:Neighbourhood,event:Dictionary,kind:int,samples:Dictionary) -> void:
	# Use the packet made by E. A second player's next report can arrive
	# after the first third of a second, while the sound is already playing.
	var other:=Walkers.new()
	other.city=city
	other.people.street=city
	other.people.sync([{"id":event.walker,"x":event.x,"z":event.z,"y":0.,"yaw":0.,"look":{}}])
	for i in 8:
		other.people.build_step()
		if not other.people.job:break
	var g:Dictionary=other.people.others[event.walker]
	assert(g.pet.kind==kind and not g.has("body"))
	var mixer:=preload("res://scripts/sound.gd").new()
	root.add_child(mixer)
	mixer.settings.muted=false
	mixer.settings.effects=70
	preload("res://scripts/car_audio.gd").install(mixer.library,samples)
	var stamp:=1800000000000
	var sent:=event.duplicate()
	sent.at=stamp-610
	var report:={"serverTime":stamp,"players":[{"id":"neighbour","streetEvents":[sent]}]}
	other.sync(report)
	other.people.advance(g,.02,.02)
	assert(g.pet.head.rotation.x<-.1 and mixer.room_sources.size()==1)
	var voice:=mixer.room_sources[0]
	assert(voice.get_parent()==g.pet.head)
	assert(voice.stream==mixer.library["street_cat_purr" if kind<3 else "street_dog_huff"])
	assert(absf(voice.get_playback_position()-.30)<.04)
	mixer.last_fx.clear()
	other.people.advance(g,1.3,1.32)
	assert(not g.has("reaction"))
	other.sync(report)
	assert(not g.has("reaction"))
	sent.seq+=1
	sent.at=stamp-1650
	other.sync(report)
	other.people.advance(g,.02,1.34)
	assert(g.has("reaction") and mixer.room_sources.size()==1)
	other.people.free()
	mixer.free()

func check_reach(pet:Animal,id:String,samples:Dictionary) -> void:
	var city:=Neighbourhood.new()
	root.add_child(city)
	city.furniture=city
	city.add_child(city.district)
	var feet:=Node3D.new()
	city.district.add_child(feet)
	feet.position=Vector3(0.,0.,-1.)
	pet.reparent(feet,false)
	city.district.add_child(city.camera)
	city.camera.position=Vector3(0.,1.6,0.)
	city.camera.look_at(pet.head.global_position)
	var walkers:=Walkers.new()
	walkers.city=city
	walkers.people.street=city
	var g:={"id":id,"point":Vector2.UP,"height":0.,"node":feet,"pet":pet}
	g.merge({"heard":0.,"velocity":Vector2.ZERO,"heading":0.,"yaw":0.,"pace":0.,"target":Vector2(.08,-1.),"target_height":0.,"mode":"foot"})
	walkers.people.others[id]=g
	var phase:=pet.cycle
	walkers.people.advance(g,.05,.05)
	assert(pet.cycle!=phase and g.pace>0. and pet.feet[0].rotation.x!=0.)
	city.district.wall=true
	assert(not walkers.greet())
	city.district.wall=false
	city.district.gallery=.6
	assert(not walkers.greet())
	city.district.gallery=0.
	assert(walkers.greeting().begins_with("E    Pet") and walkers.greet())
	assert(not walkers.greet() and g.has("reaction"))
	walkers.hand.time=.8
	city.player=Vector2(0.,.46)
	assert(not walkers.hand.update_view(city))
	# A small step toward the dog is still within reach. Keep the view
	# above its head and the palm, even before movement cancels the stroke.
	for gap:float in [.53,.65,.84,1.22,1.]:
		city.player=Vector2(0.,gap-1.)
		city.camera.position=Vector3(0.,1.6,city.player.y)
		city.camera.look_at(pet.head.global_position)
		city.tilt=city.camera.rotation.x
		assert(walkers.hand.update_view(city))
		assert(city.camera.global_position.y-pet.head.global_position.y>.128*pet.scale.y+.25,str(pet.name))
		assert(city.camera.global_position.distance_to(walkers.hand.hand.global_position)>.21,str(pet.name))
	assert(walkers.hand.hand.global_position.distance_to(pet.head.global_position)<.26)
	assert(walkers.hand.arm.transform.is_finite())
	assert(pet.fur.local_stroke and pet.fur.crown and walkers.hand.hand.layers & Animal.Radiance.LAYER)
	var leaning:=city.camera.position.z
	assert(leaning<-.1)
	var message:={}
	walkers.attach(message)
	assert(message.streetEvents.size()==1 and message.streetEvents[0].speed==0.)
	check_observer(city,message.streetEvents[0],pet.kind,samples)
	walkers.sync({"serverTime":1800000000,"streetAck":[{"seq":1,"cost":0}]})
	assert(walkers.outbox.is_empty())
	city.player=Vector2.ONE
	assert(not walkers.hand.update_view(city))
	var crouched:=city.camera.position.y
	city.camera.position=Vector3(0.,1.6,0.)
	walkers.pet_camera()
	assert(not walkers.hand and is_equal_approx(city.camera.position.y,crouched))
	assert(is_equal_approx(city.camera.position.z,leaning))
	walkers.rise_time=.14
	city.camera.position=Vector3(0.,1.6,0.)
	walkers.pet_camera()
	assert(city.camera.position.y>crouched and city.camera.position.y<1.6)
	assert(city.camera.position.z>leaning and city.camera.position.z<0.)
	walkers.people.free()
	pet.reparent(root,false)
	city.free()

func fit_pet(id:String,interrupt:=false) -> Animal:
	var crowd:=Walkers.Pedestrians.new()
	var holder:=Node3D.new()
	root.add_child(holder)
	var record:={"id":id,"node":holder,"generation":1}
	crowd.others[id]=record
	crowd.queue.append(id)
	var hottest:=0
	for frame in 500:
		var start:=Time.get_ticks_usec()
		crowd.build_step()
		hottest=maxi(hottest,Time.get_ticks_usec()-start)
		if interrupt and not frame:
			crowd.remove(id)
			assert(not record.has("pet"))
		if not crowd.job:break
		await process_frame
	assert(not crowd.job)
	if interrupt:
		assert(not record.has("pet"))
		crowd.free()
		return null
	var pet:Animal=record.pet
	assert(Animal.prepared(pet.kind))
	print(pet.name," longest assembly slice ",hottest," us")
	pet.reparent(root,false)
	crowd.others.clear()
	crowd.free()
	holder.free()
	return pet

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	const Voices=preload("res://scripts/street_animal_audio.gd")
	var samples:={}
	Voices.prepare(samples,false,true)
	assert(samples.size()==2 and samples[Voices.PURR].size()>samples[Voices.HUFF].size())
	for key:String in samples:
		var bytes:PackedByteArray=samples[key]
		var peak:=0
		var power:=0.
		for i in range(0,bytes.size(),2):
			var val:=bytes.decode_s16(i)
			power+=float(val*val)
			peak=maxi(peak,absi(val))
		var rms:=sqrt(power/(bytes.size()*.5))/32768.
		assert(peak<32760 and rms>.015 and rms<.26)
		assert(bytes.decode_s16(0)==0 and absi(bytes.decode_s16(bytes.size()-2))<2)
		print(key," RMS ",snappedf(rms,.001)," peak ",peak)
	var selected:={}
	var count:=0
	for i in 9000:
		var id:="home/%d/visit"%i
		var kind:=Animal.variety(id)
		if kind>=0:
			selected[kind]=id
			count+=1
		assert(Animal.variety("commuter/%d"%i)==-1)
	assert(count>180 and count<420 and selected.size()==6)
	var fibers:=0
	await fit_pet(selected[0],true)
	for i in 6:
		var pet:=await fit_pet(selected[i])
		assert(pet.head_height()>.3 and pet.head_height()<.8)
		assert(Animal.variety(selected[i])==i)
		for frame in 500:
			pet.groom(.016,5.,0.)
			if pet.fur.units.size()==9:break
			await process_frame
		assert(pet.fur.units.size()==9)
		for part:MeshInstance3D in pet.find_children("*","MeshInstance3D",true,false):
			assert(part.layers & Animal.Radiance.LAYER)
		var total:=0
		for unit in pet.fur.units:
			assert(unit.fur.visible and unit.fur.mesh.get_surface_count()==1)
			total+=unit.fur.mesh.surface_get_array_len(0)/5
		assert(total>4500)
		fibers+=total
		pet.position.x+=.035
		pet.walk(.08,.08,1.,.8)
		assert(pet.cycle>0. and pet.feet[0].rotation.x*pet.feet[1].rotation.x<0.)
		var phase:=pet.cycle
		pet.walk(.033,0.,0.,.8)
		assert(pet.cycle==phase and pet.eyes.scale.y<.75)
		for ear in pet.ears:assert(ear.transform.is_finite())
		pet.groom(.016,1.,.8)
		var state:Dictionary=pet.fur.units[0]
		assert(state.bend.length()>.001 and pet.head.rotation.x<-.2)
		for frame in 130:pet.groom(.016,1.,0.)
		assert(state.bend.length()<.0001)
		pet.groom(.016,12.,0.)
		assert(not state.fur.visible)
		check_reach(pet,selected[i],samples)
		pet.free()
	var repeat:=await fit_pet(selected[0])
	repeat.groom(.016,2.,0.)
	assert(repeat.fur.task<0)
	repeat.free()
	var birds:=Walkers.Birds.new()
	root.add_child(birds)
	birds.fly(4.,Vector2(32,43),2.)
	assert(birds.visible and birds.get_child_count()==5)
	var before:Vector3=birds.get_child(0).position
	birds.fly(5.,Vector2(32,43),2.)
	assert(birds.get_child(0).position.distance_to(before)>10.)
	birds.fly(17.,Vector2.ZERO,0.)
	assert(not birds.visible)
	var highrise:=Street.new()
	highrise.ground=highrise
	birds.fly(68.,Vector2(32,43),2.,highrise)
	assert(birds.altitude>20.*Walkers.Birds.Tower.H+2.)
	highrise.free()
	birds.free()
	var size:=Vector2(4.,2.)
	assert(Walkers.contact(Vector2.ZERO,Vector2.UP*1.5,Vector2.UP,size,Vector2(0.,-2.35)))
	assert(Walkers.contact(Vector2.ZERO,Vector2.DOWN,Vector2.DOWN,size,Vector2(0.,2.53)))
	assert(not Walkers.contact(Vector2.ZERO,Vector2.UP,Vector2.UP,size,Vector2(1.4,-2.45)))
	assert(not Walkers.contact(Vector2.ZERO,Vector2.ZERO,Vector2.UP,size,Vector2(0.,-2.)))
	print("STREET_ANIMALS_OK visits=",count," / 9000 coats=",selected.size()," tufts=",fibers)
	quit()
