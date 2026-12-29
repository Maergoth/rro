extends SceneTree
## Called by check-city-streets.mjs. Use the street viewport and actual district
## without input capture, HUD or a network connection. With --activity, the
## actual street controller runs traffic and neighbourhood visits locally.
const Play=preload("res://scripts/city_play.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Neighborhood=preload("res://scripts/city_neighborhood.gd")
const Venue=preload("res://scripts/city_venue.gd")
const Surface=preload("res://scripts/world_surface.gd")
const Video=Surface.Video
var directory:=OS.get_environment("RRO_STREET_TEST")
var config:Dictionary
var district:Neighborhood
var camera:Camera3D
var view:SubViewport
var play:Play
var frames:={}
var failed:=false

func read(name:String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(name)))

func _initialize() -> void:
	if directory.is_empty():
		quit(1)
		return
	config=read("audit.json")
	if config.render:
		root.unfocusable=true
		root.gui_disable_input=true
		root.position=Vector2i(-32000,-32000)
		if not root.unfocusable or root.position.x>-10000 or DisplayServer.get_name()=="headless":
			quit(1)
			return
	elif DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func capture(name:String,p:Vector2,target:Vector2,eye:=Neighborhood.EYE,at:=Neighborhood.EYE) -> void:
	district.stream(p)
	district.gallery=district.ground.height_at(p)
	camera.position=district.world(p,district.gallery+eye)
	var point:=district.world(target,district.ground.height_at(target)+at)
	camera.look_at(point)
	if play:
		play.player=p
		play.aim=camera.rotation.y
		play.tilt=camera.rotation.x
		play.stops.stream()
		play.traffic.refresh=0.
	var warmup:=9 if config.render else 1
	if play:warmup=90 if name=="spawn" else 20
	var walks:={}
	var milestones:=[]
	var clock:=Time.get_ticks_usec()
	var count:=0
	for i in warmup:
		district.stream(p)
		if play:
			play.traffic.tick(.03)
			var people=play.walkers.people
			var stage:="admit" if not people.job else "decode" if not people.job.has("actor") else "dress"
			var start:=Time.get_ticks_usec()
			play.walkers.step(.03)
			var elapsed:=Time.get_ticks_usec()-start
			if name in ["spawn","street-day"]:
				var shown:=0
				for resident:Dictionary in people.others.values():
					if resident.has("body"):shown+=1
				if count!=shown:
					milestones.append([i+1,Time.get_ticks_usec()-clock,shown])
					count=shown
			if not walks.has(stage):walks[stage]=[]
			walks[stage].append(elapsed)
		district.tick(p,.03,camera)
		await process_frame
	frames[name]={"camera":[p.x,camera.position.y,p.y],"look_at":[point.x,point.y,point.z],
		"time":district.clock.localTime,"daylight":district.daylight.daylight,"rain":district.daylight.rain}
	if play:
		frames[name].walk_us=walks
		frames[name].walk_elapsed_us=Time.get_ticks_usec()-clock
		if name in ["spawn","street-day"]:
			frames[name].walk_ready=milestones
			var trace:=play.walkers.people.clothing_trace
			frames[name].outfit_us=trace.cuts
			trace.cuts=[]
			if name=="street-day":trace.clear()
		frames[name].cars=play.traffic.cars.values().filter(func(c):return c.has("node")).size()
		frames[name].traffic_imports=play.traffic.imports
		frames[name].traffic_reuse=play.traffic.reused
		frames[name].traffic_templates=play.traffic.templates.size()
		assert(play.traffic.templates.size()<=play.traffic.fleet.size())
		frames[name].pedestrians=play.walkers.visible.size()
		# This counts camera candidates only. Buildings and passing cars
		# can still obscure them, which must be checked in the actual PNG.
		# Compare the very same interpolated positions, including on the
		# frame a person crosses the edge of the view or the 60 m radius.
		var candidates:=0
		var feet:=[]
		var drawn:=0
		var framed:=0
		for walker:Dictionary in play.walkers.people.others.values():
			var foot:Vector3=walker.node.global_position
			feet.append([snappedf(foot.x,.01),snappedf(foot.z,.01)])
			var inside:=p.distance_squared_to(Vector2(foot.x,foot.z))<=3600. and camera.is_position_in_frustum(foot+Vector3.UP)
			if inside:candidates+=1
			if not walker.has("body") or not walker.body.is_visible_in_tree():continue
			drawn+=1
			if inside:framed+=1
		frames[name].pedestrians_in_frustum_60m=candidates
		frames[name].pedestrian_bodies=drawn
		frames[name].bodies_in_frustum_60m=framed
		frames[name].foot_positions=feet
	if not config.render:return
	await RenderingServer.frame_post_draw
	var path:String=config.out.path_join(district.region+"-"+name+".png")
	if root.get_texture().get_image().save_png(path)!=OK:
		failed=true
		push_error("Could not save "+path)

# Count houses available for drawing at street level in all directions.
# An active house can still be behind the camera or another building.
func counts(p:Vector2) -> Dictionary:
	var result:={"50m":0,"100m":0,"185m":0,"300m":0,"500m":0,"active":0,"with_geometry":0}
	var distant:={}
	for layer in [district.skyline,district.low_roofs]:
		for page in layer.live.values():
			if not page.batch.is_visible_in_tree():continue
			for i in page.shown:
				distant[page.ids[page.order[i]]]=true
	result["distant_houses"]=0
	result["distant_towers"]=0
	for lot:Dictionary in district.project.ordinary:
		if lot.model=="plot":continue
		var r:=p.distance_to(Vector2(lot.centerX,lot.centerZ))
		if r>500.:continue
		result["500m"]+=1
		if r<=300.:
			result["300m"]+=1
			if district.active.has(lot.id)==distant.has(lot.id):
				failed=true
				push_error(district.region+" missing or doubled residence "+str(lot.id)+" "+str(lot.model))
			elif distant.has(lot.id):
				result["distant_towers" if lot.get("tower",false) else "distant_houses"]+=1
		if r>185.:continue
		result["185m"]+=1
		if r<=100.:result["100m"]+=1
		if r<=50.:result["50m"]+=1
		if not district.active.has(lot.id):continue
		result.active+=1
		var block:Node3D=district.active[lot.id]
		for mesh:GeometryInstance3D in block.find_children("*","GeometryInstance3D",true,false):
			if mesh.is_visible_in_tree() and (mesh.visibility_range_end<=0. or mesh.visibility_range_end>=r):
				result.with_geometry+=1
				break
	result["copse_trunks"]=0
	for grove in district.copses.live.values():
		if not grove:continue
		for trunk:Rect2 in grove.solids:
			var location:=trunk.get_center()
			result.copse_trunks+=1
			if not grove.city_bounds.encloses(trunk) or not district.copses.clear_ground(district.ground,location):
				failed=true
				push_error(district.region+" grove crossing an approach, pad or water at "+str(location))
	if not result["185m"] or result.with_geometry!=result["185m"]:
		failed=true
		push_error(district.region+" missing residences at spawn "+str(result))
	return result

# A cardinal facade on a diagonal street can point the camera straight
# into a neighbour. Check both directions without moving the property.
func street_view(p:Vector2,forward:Vector2) -> Array[Vector2]:
	district.stream(p)
	var sidewalk:=p-forward*4.
	var target:=p+forward.orthogonal()*29.+forward*2.
	var best:=-1
	for step:float in [4.,7.,10.,1.]:
		var eye:=p-forward*step
		for sign_value:float in [1.,-1.]:
			var point:=p+forward.orthogonal()*29.*sign_value+forward*2.
			var clear:=0
			for i in range(16):
				var q:=eye.lerp(point,float(i)/29.)
				if not district.clear_at(q,q,.22):break
				clear+=1
			if clear>best:
				sidewalk=eye
				target=point
				best=clear
			if best>=12:return [sidewalk,target]
	return [sidewalk,target]

func light(time:String,rain:=0.) -> void:
	district.clock={"localTime":time,"weather":{"cloud":.27 if not rain else .85,"rain":rain}}
	district.daylight._sample(district.clock)
	district.ground.lighting.sync_sun()
	district.dining.weather.update(district.dining,district.clock)
	district.dining.interiors.service({"shift":{"service":district.clock,"lightLevel":district.dining.light_level}})
	if play:play.walkers.sync({"serverTime":int(play.traffic.time*1000.),"clock":district.clock})

func walk_tokyo(phase:String) -> void:
	var routes:=preload("res://scripts/city_walk_routes.gd").new()
	routes.network(district.ground,Vector2(353.55,7820.83),150.)
	var gates:=[]
	var homes:Array[Dictionary]=[]
	for address:String in ["6 Takada Station Avenue","18 Haruno Crossing Way"]:
		for lot:Dictionary in district.project.ordinary:
			if lot.address!=address:continue
			gates.append(routes.gate(routes.home_path(lot)[-1]))
			homes.append(lot)
			break
	assert(gates.size()==2 and gates.min()>=0)
	var path:=routes.graph.get_point_path(gates[0],gates[1])
	assert(path.size()>2)
	if phase=="rain":path.reverse()
	district.stream(path[0])
	district.gallery=district.ground.height_at(path[0])
	var length:=await follow(path)
	assert(length>0. and length<75.,"Missing near-side crossing on the Takada junction")
	print("Tokyo public walk ",phase," ",snappedf(length,.1)," m, ",path.size()," waypoints")
	if phase=="rain":return
	# Sample the walker's actual arrival, with traffic and the local crowd
	# still moving. Keep the early eastbound camera cut for comparison.
	var corner:=path[path.size()-1]
	await capture("pavement-"+phase,corner,corner+Vector2(29.,6.),Neighborhood.EYE,6.)
	var lot:Dictionary=homes[1]
	var block:Neighborhood.Block=district.active[lot.id]
	var stair:Neighborhood.Block.Apartment=block.apartments_by_id[lot.id]
	var course:=PackedVector2Array([path[-1],Terrain.Survey.home_walk(lot),Terrain.Survey.home_porch(lot)])
	var levels:=4
	for i in levels:
		for q:Vector2 in [Vector2(-.77,.85),Vector2(-.77,stair.TURN+.66),Vector2(.77,stair.TURN+.66),Vector2(.77,.85),Vector2(0.,.85)]:
			course.append(district.flat(block.transform*district.world(stair.point(q.x,q.y))))
	var height:=block.position.y+levels*stair.Facade.STOREY
	play.destination=play.directions.property_stop(district,lot,{"apartmentFloor":levels,"mine":true})
	assert(Vector2(play.destination.x,play.destination.z)==course[2])
	await follow(course)
	assert(not play.destination,"Apartment directions did not finish at unit 501")
	assert(absf(district.gallery-height)<.02 and stair.end_flight>levels)
	var look:=district.flat(block.transform*district.world(stair.point(-.77,stair.TURN+.66)))
	var p:=course[-1]
	var eyes:=height+Neighborhood.EYE
	await capture("landing-"+phase,p,look,eyes-district.ground.height_at(p),eyes+.3-district.ground.height_at(look))
	district.gallery=height
	play.destination=play.directions.property_stop(district,lot,{"apartmentFloor":1})
	assert(play.route_guide().contains("Downstairs"),"No guide to a lower door")
	course.reverse()
	await follow(course)
	assert(not play.destination,"Apartment directions did not finish at unit 201")
	assert(absf(district.gallery-district.ground.height_at(path[-1]))<.03)

func follow(path:PackedVector2Array) -> float:
	var p:=path[0]
	var length:=0.
	var ticks:=0
	for i in range(1,path.size()):
		var target:=path[i]
		var stops:=0
		while p.distance_to(target)>.01:
			var direction:=p.direction_to(target)
			var next:=district.walk(p,p.move_toward(target,.18)-p)
			if next.distance_to(target)>=p.distance_to(target)-.005:
				stops+=1
				if stops>120:
					failed=true
					push_error("Blocked Tokyo sidewalk at "+str(p)+" toward "+str(target))
					return -1.
			else:stops=0
			length+=next.distance_to(p)
			p=next
			play.player=p
			camera.position=district.world(p,district.gallery+Neighborhood.EYE)
			camera.look_at(district.world(p+direction,district.gallery+Neighborhood.EYE))
			play.aim=camera.rotation.y
			district.stream(p,false,true)
			if play.destination:
				var floor_index:=int(play.destination.apartmentFloor)
				var gate=play.destination.building
				var cue:=play.route_guide()
				if not play.destination:
					var base:float=district.active[gate].position.y
					assert(absf(district.gallery-base-floor_index*play.directions.Facade.STOREY)<.24,"Route ended on another floor")
				else:assert(cue.contains("Unit %d01"%(floor_index+1)),cue)
			play.traffic.tick(.05)
			play.walkers.step(.05)
			district.tick(p,.05,camera)
			ticks+=1
			if ticks%3==0:await process_frame
	print("Travelled ",snappedf(length,.1)," m in ",ticks," movement steps")
	return length

func station() -> void:
	# Reuse the reference street, shade and pump sight lines at a real
	# server-selected stop. Keep its surveyed elevation on slopes.
	var stops=play.stops
	var fuels:Array=stops.places.filter(func(site):return site.kind=="fuel")
	if fuels.is_empty():
		failed=true
		push_error(district.region+" has no Relay address")
		return
	var site:Dictionary=fuels.front()
	var origin:=Vector2(site.x,site.z)
	light("15:30")
	await capture("approach",origin+Vector2(8.,-13.),origin,53.,0.)
	frames.approach.site=site.id
	if config.get("approaches"):
		if not stops.batches.has(stops.Preparation.cell(site)):
			failed=true
			push_error("No fuel stop at "+str(site.id))
		return
	for phase:String in ["day","night","rain"]:
		if phase=="rain":light("18:18",.78)
		else:light("15:30" if phase=="day" else "21:00")
		var poses:=[
			["relay",Vector2(-12.62,-6.74),Vector3(.39,.185,1.)],
			["pump",Vector2(-2.6,-1.48),Vector3(1.,-.205,.29)],
			["market",Vector2(-3.3,5.7),Vector3(.26,.002,1.)]]
		if phase=="rain":poses.resize(1)
		for pose:Array in poses:
			var p:Vector2=origin+pose[1]
			var ray:Vector3=pose[2]
			var target:=p+Vector2(ray.x,ray.z)
			var key:String=pose[0]+"-"+phase
			var h:=float(site.level)+Neighborhood.EYE
			await capture(key,p,target,h-district.ground.height_at(p),h+ray.y-district.ground.height_at(target))
			frames[key].site=site.id
			if not stops.batches.has(stops.Preparation.cell(site)):
				failed=true
				push_error("Relay absent at "+str(site.id))

func matched(id:String,sites:Array) -> void:
	var location:=Vector2(sites[0].x,sites[0].z)
	var forward:=Vector2.UP.rotated(-sites[0].yaw)
	var street:=street_view(location,forward)
	if id=="jp-kanto":
		# Stay on the original eastbound sight line even when poles or a
		# newly planted tree would change the automatic direction score.
		street.assign([Vector2(371.51,7840.62),Vector2(400.51,7846.62)])
		assert(district.clear_at(street[0],street[0],.22))
	var overhead:=Vector2(353.55,7820.83) if id=="jp-kanto" else location
	for phase:String in ["day","night"]:
		light("15:30" if phase=="day" else "21:00")
		await capture("street-"+phase,street[0],street[1],Neighborhood.EYE,8.)
		await capture("overhead-"+phase,overhead,overhead+Vector2.UP*.1,215.,0.)
		await capture("roofs-"+phase,overhead+Vector2(-32.,-42.),overhead+Vector2(24.,42.),85.,13.)
		if id=="jp-kanto":
			await capture("takada-"+phase,Vector2(335.52,7802.261),Vector2(350.521,7799.267),Neighborhood.EYE,2.6)
			if play:await walk_tokyo(phase)
			await capture("haruno-"+phase,Vector2(363.2,7837.7),Vector2(370.5,7846.25),Neighborhood.EYE,2.5)
			await capture("crossing-"+phase,Vector2(343.7,7823.2),Vector2(380.,7836.),Neighborhood.EYE,5.)
			await capture("upper-"+phase,Vector2(368.,7844.),Vector2(334.,7802.),14.4,4.)
		elif id=="us-gulf-coast":
			await capture("danneel-"+phase,Vector2(2596.,6678.6),Vector2(2602.,6666.),Neighborhood.EYE,2.5)
		elif id=="fr-provence":
			for site:Dictionary in sites.slice(1):
				var p:=Vector2(site.x,site.z)
				var f:=Vector2.UP.rotated(-site.yaw)
				await capture(site.type+"-"+phase,p-f*10.,p+f*4.+f.orthogonal()*3.,Neighborhood.EYE,2.)
	light("18:18",.78)
	if id=="jp-kanto" and play:await walk_tokyo("rain")
	await capture("wet-dusk",street[0],street[1],Neighborhood.EYE,8.)
	if config.get("relay"):await station()
	for key:String in frames:
		if not key.ends_with("-day"):continue
		var other:Dictionary=frames[key.replace("-day","-night")]
		var frame:Dictionary=frames[key]
		assert(frame.camera==other.camera and frame.look_at==other.look_at)
		assert(frame.daylight>.99 and other.daylight<.01)

func sample(id:String,houses:Dictionary) -> void:
	var project:=read(id+".city")
	if project.revision!=config.revision:
		failed=true
		push_error("Unexpected survey revision for "+id)
		return
	var trip:Dictionary=project.trip
	var p:=Vector2(project.spawn.x,project.spawn.z)
	var f:=Vector2.UP.rotated(-project.spawn.yaw)
	var tangent:=f.orthogonal()
	frames={}
	var clock:={"localTime":"15:30","weather":{"cloud":.27}}
	if config.get("activity"):
		play=Play.new()
		root.add_child(play)
		play.set_process(false)
		play.setup(root,id,{},"review")
		play.marker.hide()
		play.player=p
		play.build_district({"project":project,"trip":trip,"houses":houses,"clock":clock,"revision":config.revision})
		view=play.view
		district=play.district
		camera=play.camera
		district.stream(p)
		play.build_activity({})
		play.walkers.people.clothing_trace={"origin":Time.get_ticks_usec(),"cuts":[]}
		play.traffic.sync_time(1720000000000)
		# Both clocks come from the same reply in play. Starting walkers at
		# zero used to jump all their routes on the first change of light.
		play.walkers.sync({"serverTime":1720000000000,"clock":clock})
	else:
		district=Neighborhood.new()
		view.add_child(district)
		camera=Camera3D.new()
		district.add_child(camera)
		camera.near=.035
		camera.far=1300.
		camera.current=true
		district.clock=clock
		district.configure(project,trip,houses,Terrain.new(),Venue.plan(trip))
		camera.environment=district.exterior
		district.open_restaurant()
	await capture("spawn",p,p+f)
	var stock:=counts(p)
	print(id," ",p," ",stock)
	if config.get("approaches"):
		await station()
	elif config.get("pairs"):
		await matched(id,project.sites)
	else:await survey_views(id,project.sites,p,f,tangent)
	report(id,project.sites,stock)
	if play:
		play.free()
		play=null
	else:district.free()
	await process_frame

func survey_views(id:String,sites:Array,p:Vector2,f:Vector2,tangent:Vector2) -> void:
	await capture("entrance",p-f*9.,p+f*6.+tangent*3.5,Neighborhood.EYE,3.)
	await capture("street",p,p+tangent*30.+f*2.)
	# Preserve both of the original Tokyo study poses while the local
	# sign moves with the redeveloped address. Never use these for spawn.
	var overhead:=Vector2(353.55,7820.83) if id=="jp-kanto" else p
	await capture("aerial",overhead,overhead+Vector2.UP*.1,215.,0.)
	if id=="jp-kanto":
		await capture("comparison",Vector2(335.52,7802.261),Vector2(350.521,7799.267),Neighborhood.EYE,2.)
	var street:Array[Vector2]=[]
	for site:Dictionary in sites:
		var location:=Vector2(site.x,site.z)
		var forward:=Vector2.UP.rotated(-site.yaw)
		var along:=forward.orthogonal()
		if site.type=="urban":
			street=street_view(location,forward)
			await capture(site.type,street[0],street[1],Neighborhood.EYE,8.)
			await capture("urban-house",location-forward*11.,location+forward*4.+along*3.,Neighborhood.EYE,6.)
			await capture("urban-gardens",location-forward*16.,location+forward*45.+along*6.,72.,14.)
		else:
			await capture(site.type,location,location+along*15.+forward*2.)
			await capture(site.type+"-house",location-forward*7.,location+forward*8.+along*3.,Neighborhood.EYE,2.)
	light("18:28")
	await capture("night",street[0],street[1],Neighborhood.EYE,8.)

func report(id:String,sites:Array,stock:Dictionary) -> void:
	var file:=FileAccess.open(config.out.path_join(id+".json"),FileAccess.WRITE)
	if not file:
		failed=true
		push_error("Could not save street report for "+id)
	else:
		file.store_string(JSON.stringify({"region":id,"revision":config.revision,"clock":district.clock,
			"preset":config.preset,"rendered":config.render,"viewport":[view.size.x,view.size.y],
			"residences":stock,"sites":sites,"frames":frames},"  "))

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.values.dlss=0
	Video.preset(config.preset)
	Video.apply_quality(root)
	if not config.get("activity"):
		var canvas:=Surface.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view=SubViewport.new()
		view.own_world_3d=true
		canvas.mount(view)
	var houses:=read("houses.json")
	for id:String in config.ids:await sample(id,houses)
	print("Checked ",config.ids.size()," streets on ",config.revision)
	quit(int(failed))
