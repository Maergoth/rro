extends SceneTree
## Optional Vulkan review, with the same fixture as check-city-lateral.mjs.
## Requires an explicit --capture-stairs invocation from that script.
const District=preload("res://scripts/city_neighborhood.gd")
const Tour=District.Tour
const Surface=preload("res://scripts/world_surface.gd")
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Video=Surface.Video

class Pad:
	var lighting:=preload("res://scripts/city_lighting.gd").new()
	var h:=5.73
	func water_at(_point:Vector2) -> bool:return false
	func height_at(_point:Vector2) -> float:return h
	func register_block(block) -> void:lighting.register(block)

var out_dir:=OS.get_environment("RRO_STAIR_OUT")
var fixture:=OS.get_environment("RRO_LATERAL")
var city:=District.new()
var lens:=Camera3D.new()
var view:=SubViewport.new()
var lot:Dictionary
var stair:District.Block.Apartment
var frames:=0

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	root.position=Vector2i(-25000,-25000)
	if DisplayServer.get_name()=="headless" or not root.unfocusable or root.position.x>-10000 or not FileAccess.file_exists(fixture) or not DirAccess.dir_exists_absolute(out_dir):
		quit(1)
		return
	run.call_deferred()

func photo(id:String,eye:Vector3,target:Vector3) -> void:
	lens.position=eye
	lens.look_at(target)
	var p:=District.flat(eye)
	city.gallery=eye.y-District.EYE
	for i in 12:
		assert(root.unfocusable and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED,str([root.unfocusable,root.position,Input.mouse_mode]))
		city.ground.lighting.update(p)
		city.tick(p,.025,lens)
		await process_frame
	await RenderingServer.frame_post_draw
	var image:=view.get_texture().get_image()
	var path:=out_dir.path_join(id+".png")
	assert(image.get_width()>=1100)
	var code:=image.save_png(path)
	assert(code==OK)
	frames+=1
	print(id," ",eye," -> ",target," ",image.get_size())

func flight(x:float,z:float,y:float) -> Vector3:
	var p:=stair.point(x,z)
	return District.world(Vector2(p.y,-p.x) if lot.lateral else p,city.ground.h+y)

func near_unit(n:int) -> void:
	var at:=District.flat(flight(0.,.85,0.))
	city.gallery=city.ground.h+Tour.HEIGHT*n
	for i in 500:
		city.parcels.stream(city,at,false,true)
		if city.parcels.landings.get(lot.id)==n and not city.parcels.staging:return
		await process_frame
	assert(false,"Tower landing failed to complete")

func apartment(n:int,id:String) -> void:
	var tour:Tour=city.tours[lot.id if n==1 else lot.id+"/"+str(n)]
	var eye:=District.world(tour.point(Vector2(4.9,6.1)),tour.base+District.EYE)
	await photo(id,eye,District.world(tour.point(Vector2(3.55,1.88)),tour.base+.66))

func run() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	root.size=Vector2i(1600,900)
	root.position=Vector2i(-25000,-25000)
	root.content_scale_size=root.size
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	Video.read_preferences(ConfigFile.new(),root)
	Video.reset_appearance()
	Video.preset("High")
	Video.values.merge({"ink":3,"rim":0,"scale":100,"dlss":0,"fsr":0,"frame_gen":false},true)
	Video.apply_quality(root)
	root.unfocusable=true
	root.gui_disable_input=true
	root.position=Vector2i(-25000,-25000)
	print("Stair viewport ",[root.size,root.position,root.unfocusable,Input.mouse_mode])
	var surface:=Surface.new()
	root.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.own_world_3d=true
	view.handle_input_locally=false
	surface.mount(view)
	view.add_child(city)
	city.add_child(lens)
	lens.near=.035
	lens.far=1300.
	lens.current=true
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(fixture))
	lot=data.cases[1].site.duplicate()
	lot.merge({"tower":true,"model":"studio","stories":20,"homePlan":"studio"},true)
	city.region=lot.region
	city.houses=data.houses
	city.ground=Pad.new()
	city.ground.h=lot.padCm*.01
	city.add_child(city.sun)
	city.daylight_setup()
	city.ground.lighting.install(city.paint,city.paint.duplicate(),city.daylight,city.sun)
	lens.environment=city.exterior
	var renderer:=Vehicle.renderer_for(lens)
	city.ground.lighting.bind_camera(lens,renderer.strokes)
	city.parcels.parcels[int(lot.lot)]=lot
	city.origins[Vector2i(floori(lot.x/160.),floori(lot.z/160.))]=[lot]
	city.gallery=city.ground.h
	city.parcels.stream(city,Vector2(lot.centerX,lot.centerZ))
	stair=city.active[lot.id].apartments_by_id[lot.id]
	await photo("01-start",flight(-.74,.52,District.EYE),flight(-.74,3.5,1.34))
	await apartment(1,"02-lower-flat")
	await near_unit(10)
	var y:=Tour.HEIGHT*10.
	await photo("03-switchback",flight(.56,stair.TURN+.97,y+stair.RISE+District.EYE),flight(.48,.63,y+Tour.HEIGHT+.40))
	await apartment(10,"04-upper-flat")
	await near_unit(19)
	y=Tour.HEIGHT*19.
	await photo("05-roof",flight(-.98,1.23,y+District.EYE),flight(.48,.12,y+1.25))
	await photo("06-descent",flight(.79,1.05,y+District.EYE),flight(.73,4.15,y-.68))
	await near_unit(1)
	await photo("07-return",flight(-.74,.52,District.EYE),flight(-.74,3.5,1.34))
	city.parcels.clear(city,lot.id)
	await process_frame
	lot=data.cases[1].site.duplicate()
	var home:Dictionary=data.houses.terrace.duplicate(true)
	var extra:Dictionary=home.layout.upperFloors[0].duplicate(true)
	for obj in extra.objects:obj.id+="-third"
	home.layout.upperFloors.append(extra)
	home.snapshot.levels.append(home.snapshot.levels[1].duplicate(true))
	city.parcels.parcels[int(lot.lot)]=lot
	city.parcels.tenants[int(lot.lot)]={0:home}
	city.parcels.build(city,lot,true)
	var tour:Tour=city.tours[lot.id]
	# Review the actual furnished terrace with a standing player's lens.
	var room=tour.rooms[0]
	for shot in [["08-study",Vector2(3.85,9.72),Vector2(2.48,14.95),.83],
			["09-kitchen",Vector2(11.23,8.29),Vector2(14.37,1.45),1.01],
			["10-hall",Vector2(8.2,10.76),Vector2(8.98,5.15),1.13]]:
		var cell:Vector2=shot[1]
		assert(room.motion.allowed(cell),"Obstructed review position "+shot[0])
		await photo(shot[0],District.world(tour.point(cell),tour.base+District.EYE),District.world(tour.point(shot[2]),tour.base+shot[3]))
	var steps:=Vector2(tour.rooms[1].draft.steps.get_center())
	y=tour.base+Tour.HEIGHT
	var hallway:=steps+Vector2(-2.5,2.6)
	tour.rooms[1].motion.position=hallway
	assert(tour.rooms[1].motion.allowed(hallway))
	await photo("11-through",District.world(tour.point(hallway),y+District.EYE),District.world(tour.point(steps),y+.98))
	var start:=steps+Vector2(-.5,1.5)
	tour.rooms[2].motion.position=start
	assert(tour.rooms[2].motion.allowed(start))
	city.gallery=tour.base+2.*Tour.HEIGHT
	var at:=tour.point(start)
	var push:=(tour.point(start+Vector2.UP)-at).normalized()
	var shaft:=tour.rooms[0].stairs
	for i in 12:
		at=city.walk(at,push*.05)
		push=push.rotated(-city.turn_delta)
		city.turn_delta=0.
	var h:=city.gallery
	assert(shaft.walking() and shaft.lower==1 and h<tour.base+2.*Tour.HEIGHT)
	at=city.walk(at,-push*.05)
	assert(city.gallery>h and shaft.walking())
	await photo("12-reverse",District.world(at,city.gallery+District.EYE),District.world(tour.point(steps+Vector2(-.52,-.64)),city.gallery+.05))
	city.ground.lighting.cancel_jobs()
	print("Stair captures ",frames)
	quit(int(frames!=12))
