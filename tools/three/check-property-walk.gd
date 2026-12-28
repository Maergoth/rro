extends "check-home-doors.gd"
## Run headless after home-fixtures.mjs. Walk the production collision
## surfaces and open the real builder with a local property response.
const Apartment=Street.Block.Apartment
const Travel=preload("res://scripts/travel.gd")
const STOREY=Street.Block.Facade.STOREY
const FLOOR=Street.Block.Facade.FLOOR
const UNIT:=2
const STEP:=.07
var reads:=[]

func get_json(path:String,callback:Callable) -> void:
	reads.append(path)
	callback.call(true,layout("plot"),200)

func block_data(plan:Dictionary,facing:int) -> Dictionary:
	home.id=plan.home.siteId
	home.hasGarage=false
	var data:=street_data(plan.outside.snapshot,facing,"right")
	data.chunks=data.chunks.filter(func(c):return c.x==1 and c.z==1)
	return data

func walk_to(b:Street,point:Vector2,label:String) -> bool:
	var start:=b.position_2d
	var count:=ceili(point.distance_to(start)/STEP)
	for i in range(1,count+1):
		var next:=start.lerp(point,float(i)/count)
		var old:=b.ground_height()
		var step:=next-b.position_2d
		b.walk_axis(Vector2(step.x,0.))
		b.walk_axis(Vector2(0.,step.y))
		if next.distance_to(b.position_2d)>.001 or absf(old-b.ground_height())>.07:
			check(false,"%s blocked at %s, step %s, previous height %.3f"%[label,b.position_2d,next,old])
			return false
	return true

func flight(b:Street,stairs:Apartment,level:int,up:bool) -> bool:
	var side:=-.78 if up else .78
	var turn:=Apartment.TURN+.62
	var label:="Floor %d facing %d %s"%[level,stairs.facing,"up" if up else "down"]
	if not walk_to(b,stairs.point(side,.85),label):return false
	if not walk_to(b,stairs.point(side,turn),label):return false
	check(is_equal_approx(b.ground_height(),(level+(.5 if up else -.5))*STOREY),label+" half landing")
	if not walk_to(b,stairs.point(-side,turn),label):return false
	if not walk_to(b,stairs.point(-side,.85),label):return false
	if not walk_to(b,stairs.point(0.,.85),label):return false
	check(is_equal_approx(b.ground_height(),(level+(1 if up else -1))*STOREY),label+" full landing")
	return true

func check_lock(b:Street,level:int) -> void:
	b.yaw=facing_angle(Vector2(0.,-home.facing))
	b.pitch=0.
	b.nearest()
	var old:=events.size()
	press(b,KEY_E)
	check(b.locked_unit.contains("%d01"%(level+1)) and b.locked_unit.contains("Locked"),"Identify the locked landing")
	check(not b.nearby and not b.walk_through_door(Vector2.UP) and events.size()==old and not b.frozen,"Locked landing admitted the player")

func check_resume(b:Street,data:Dictionary) -> void:
	var trip:=FakeTrip.new()
	trip.street=b
	root.add_child(trip)
	var players:=StreetPlayers.new()
	players.setup(trip)
	players.report()
	var pose:Dictionary=trip.game.api.sent.back()
	trip.free()
	check(is_equal_approx(pose.get("y",0.),UNIT*STOREY),"Upper landing height missing from on-foot presence")
	var restored:=make(data.merged({"resume":pose}))
	check(restored.position_2d.distance_to(b.position_2d)<.001 and is_equal_approx(restored.ground_height(),UNIT*STOREY),"Resume lost the apartment floor")
	check(restored.nearby_door==b.nearby_door,"Resume pointed at another apartment")
	restored.free()

func block_signature(block:Street.Block) -> Array:
	var batches:=[]
	for draw:MultiMeshInstance3D in block.find_children("*","MultiMeshInstance3D",true,false):
		var mesh:=draw.multimesh
		batches.append([mesh.instance_count,hash(mesh.buffer),draw.transform,draw.layers,draw.cast_shadow])
	return [block.house_doors,block.solids,block.lamp_points,batches,block.apartments_by_id.keys()]

func profile_streaming(b:Street,key:Vector2i) -> void:
	# Compare CPU time per stream() call on one unchanged approach. Include
	# street publication and light registration. No GPU work in headless.
	for allowance:int in [0,Street.Jobs.budget(120)]:
		var slices:=[]
		var totals:=[]
		for j in 33:
			b.batches[key].free()
			b.batches.erase(key)
			b.pending.append(key)
			var total:=0
			while b.pending:
				var start:=Time.get_ticks_usec()
				b.build_more(1,allowance)
				var elapsed:=Time.get_ticks_usec()-start
				total+=elapsed
				if j>=3:slices.append(elapsed)
			if j>=3:totals.append(total)
		slices.sort()
		totals.sort()
		print("Stream ",allowance," us allowance, ",snappedf(slices.size()/30.,.1)," calls/block, median block ",totals[15],
			" us, slice p50 ",slices[slices.size()/2]," us p95 ",slices[floori(.95*slices.size())]," us")

func check_streaming(b:Street) -> void:
	# A copy of the same shared building at the far edge of the stream.
	var center:=Street.Preparation.cell(home)
	var key:=center-Vector2i(3,0)
	var lots:Array=b.map_blocks[center].duplicate(true)
	for place in lots:place.x-=3.*Street.BLOCK
	b.map_blocks[key]=lots
	b.refresh_ring()
	check(b.pending==[key],"Expected just one approaching residential block")
	b.build_more(1,1)
	var interrupted:=b.staging_block
	check(interrupted!=null and not b.batches.has(key),"Exposed an unfinished apartment")
	# Changing a lease must discard any staged private rooms. The next
	# pass publishes only geometry from the latest lots.
	lots=lots.filter(func(p):return p.id!="other-flat")
	b.map_blocks[key]=lots
	b.refresh_ring()
	check(not is_instance_valid(interrupted),"Lease refresh retained a stale shell")
	for i in 80:
		b.stream()
		if b.batches.has(key):break
	check(b.batches.has(key) and not b.staging_block,"Distant apartment never became ready")
	if not b.batches.has(key):return
	var reference:=Street.Block.new()
	reference.build(Vector2(key)*Street.BLOCK,lots,b.paint,b.region,b.inside_id,b.roads.at(key),b.roads if b.roads.base else null)
	check(block_signature(b.batches[key])==block_signature(reference),"Staging changed geometry, doors, lighting or collision")
	reference.free()
	if "--profile" in OS.get_cmdline_user_args():profile_streaming(b,key)
	b.batches[key].free()
	b.batches.erase(key)
	b.map_blocks.erase(key)
	b.refresh_ring()

func apartment_trip(facing:int) -> void:
	var state:=layout("studio")
	home.merge({"apartmentStories":4,"apartmentFloor":UNIT,"stories":4,"canBuild":false},true)
	var data:=block_data(state,facing)
	home.exterior={"objects":[]}
	var neighbor:=home.merged({"id":"other-flat","apartmentFloor":1,"mine":false,"accessible":false,"ownerId":""},true)
	data.places.append(neighbor)
	data.frontages[neighbor.id]=data.frontages[home.id].duplicate(true)
	data.frontages[neighbor.id].levels[0].erase("pieces")
	var b:=make(data)
	if facing<0:check_streaming(b)
	var key:=Vector2i(2,floori(state.outside.snapshot.width*.5))
	var block:Street.Block=b.batches[Street.Preparation.cell(home)]
	var stairs:Apartment=block.apartments_by_id.get(home.id)
	check(block.apartments_by_id.size()==1 and block.properties.has(neighbor.id),"Independent units need one shared stair")
	check(b.house_entrances(neighbor).has(key),"Missing private door for a neighbour")
	if not stairs or not b.house_entrances(home).has(key):
		check(false,"Missing exterior apartment staircase or unit door")
		b.free()
		return
	if not walk_to(b,stairs.point(0.,.85),"Sidewalk to lobby"):
		b.free()
		return
	for i in UNIT:
		check_lock(b,i)
		if i==1:
			neighbor.accessible=true
			b.nearest()
			check(b.nearby.get("id")==neighbor.id and not b.locked_unit,"Guest key selected the wrong upstairs neighbour")
			neighbor.accessible=false
		if not flight(b,stairs,i,true):
			b.free()
			return
	# A side opening leads back to the pavement on the ground only.
	for i in 26:b.walk_axis(Vector2(STEP,0.))
	check(absf(stairs.local(b.position_2d).x)<=Apartment.HALF and is_equal_approx(b.ground_height(),UNIT*STOREY),"Walked through a gallery rail")
	walk_to(b,stairs.point(0.,.85),"Return to upper landing")
	b.places[0].accessible=false
	check_lock(b,UNIT)
	b.places[0].accessible=true
	b.nearest()
	b.update_camera()
	check(b.nearby_door==key and not b.locked_unit,"Actual unit not available upstairs")
	check(is_equal_approx(b.lens.position.y,Street.Walking.EYE+UNIT*STOREY),"Incorrect eye height on landing")
	check_resume(b,data)
	var before:=events.size()
	check(b.walk_through_door(Vector2.UP) and events.size()==before+1 and b.entering_door==key,"Walk into the apartment at its own landing")
	var builder:=Builder.new()
	root.add_child(builder)
	builder.setup(self,state,false)
	builder.owner_id="host"
	builder.admission="owner"
	var view:=builder.view
	var bridge:=Frontage.new()
	builder.add_child(bridge)
	bridge.setup(builder,b)
	check(is_equal_approx(view.room.global_position.y,FLOOR+UNIT*STOREY),"Occupied apartment moved to the ground floor")
	view.motion.position=view.exits[key]-Vector2.DOWN*.5
	view.yaw=PI
	view.eye_camera()
	builder.aim()
	check(view.aiming_at_exit() and view.exit_door==key,"Apartment exit not reachable")
	var exits:=[]
	builder.closed.connect(func(_state):exits.append(bridge.depart()))
	builder.click(true)
	if exits!=[b]:
		check(false,"Leaving the apartment lost its street")
		builder.free()
		return
	root.add_child(b)
	b.show()
	b.update_camera()
	check(is_equal_approx(b.ground_height(),UNIT*STOREY) and stairs.local(b.position_2d).distance_to(Vector2(0.,.46))<.002,"Apartment exit missed its landing")
	for i in range(UNIT,0,-1):
		if not flight(b,stairs,i,false):break
	check(walk_to(b,Street.door(home),"Lobby to sidewalk") and is_zero_approx(b.ground_height()),"Could not descend to street level")
	b.free()
	await process_frame

func vacant_trip(facing:int) -> void:
	var plan:=layout("studio")
	var data:=block_data(plan,facing)
	home.exterior={"objects":[]}
	var address:=home.merged({"id":"lot-47","dwelling":true,"listingId":"studio","kind":"scenery","mine":false,"accessible":false},true)
	address.erase("exterior")
	address.erase("residential")
	var expected:=Street.point(home)+Vector2(Street.Block.Facade.entry_offset(home),facing*Street.Block.Facade.FRONT)
	data.places=[cafe]
	data.chunks[0].buildings.append(address)
	data.frontages={}
	var b:=make(data)
	var block:Street.Block=b.batches[Street.Preparation.cell(address)]
	var stair:Apartment=block.apartments_by_id.get(address.id)
	check(stair!=null and stair.stock and stair.origin.distance_to(expected)<.001,"Vacant stairs must align with the same unit after purchase")
	if stair:
		b.position_2d=stair.point(-2.,.85)
		if walk_to(b,stair.point(0.,.85),"Vacant lobby"):
			check_lock(b,0)
			if flight(b,stair,0,true):
				check_lock(b,1)
				flight(b,stair,1,false)
	b.free()
	await process_frame

func bare_plot() -> void:
	var plan:=layout("plot")
	home.erase("apartmentFloor")
	home.erase("apartmentStories")
	home.merge({"buildSite":true,"canBuild":true,"stories":1,"planWidth":plan.outside.planWidth,"planHeight":plan.outside.planHeight},true)
	var data:=block_data(plan,-1)
	home.exterior=plan.outside.exterior
	var b:=make(data)
	var trip:=Travel.new()
	root.add_child(trip)
	trip.street=b
	trip.region=data.regionId
	trip.game=self
	b.build_requested.connect(trip.build_on_site)
	var point:=Street.point(home)
	walk_to(b,point+Vector2(-4.3,0.),"Walk just outside the property")
	b.nearest()
	press(b,KEY_B)
	check(not b.build_site and not trip.lot_editor and not reads,"Building offered outside the deed")
	walk_to(b,point,"Walk onto the vacant parcel")
	b.nearest()
	check(b.build_site.get("id")==home.id and not b.house_entrances(home),"Bare deed must be buildable without a doorway")
	b.seated=Vector3.ONE
	press(b,KEY_B)
	b.seated=Vector3.ZERO
	check(not trip.lot_editor and not reads,"Seated player opened building tools")
	var start:=b.position_2d
	var before:=events.size()
	press(b,KEY_B)
	check(reads==["/v1/housing?regionId="+data.regionId] and not requested and events.size()==before,"B should fetch the deed without a visit")
	if is_instance_valid(trip.lot_editor) and is_instance_valid(trip.lot_editor.builder):
		var builder:Builder=trip.lot_editor.builder
		check(b.frozen and not b.visible and builder.building and builder.from_ground and not builder.session,"B did not open the street editor")
		check(builder.draft.plan.buildSite and not builder.draft.plan.walls and not builder.view.player_visit,"Vacant ground opened as a residence")
		builder.back()
		await process_frame
		check(not is_instance_valid(trip.lot_editor) and b.visible and not b.frozen and b.position_2d==start,"Closing the builder moved the player or left the street frozen")
	else:check(false,"B did not open the builder")
	b.places[0].canBuild=false
	b.nearest()
	press(b,KEY_B)
	check(not b.build_site and reads.size()==1 and not requested,"Build offered without permission")
	trip.free()
	b.free()

func profile_units() -> void:
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	paint.set_shader_parameter("district_sun",true)
	for n in [1,4]:
		var flats:=[]
		for i in n:
			var shell:Dictionary=layout("studio").outside.snapshot
			if i:shell.levels[0].erase("pieces")
			flats.append({"id":"s"+str(i),"x":170.,"z":170.,"kind":"home","facing":-1,"residential":true,
				"apartmentStories":5,"apartmentFloor":i+1,"snapshot":shell,"exterior":{},"hasGarage":false,
				"stories":1,"style":1,"name":"Unit","mine":i==0,"accessible":i==0})
		var times:=[]
		var stages:={}
		for j in 33:
			var started:=Time.get_ticks_usec()
			var block:=Street.Block.new()
			block.build(Vector2(160,160),flats,paint,"us-mid-atlantic","",".",null,true)
			while block.parts:
				var label:=block.parts[0].get_method()
				var at:=Time.get_ticks_usec()
				block.assemble()
				if not stages.has(label):stages[label]=[]
				if j>=3:stages[label].append(Time.get_ticks_usec()-at)
			if j>=3:times.append(Time.get_ticks_usec()-started)
			if j==32:
				var batches:=block.find_children("*","MultiMeshInstance3D",true,false)
				var count:=0
				for batch in batches:count+=batch.multimesh.instance_count
				times.sort()
				print(n," leased of 4, block median ",times[15]," us p95 ",times[28]," us ",batches.size()," batches ",count," instances")
				for part in stages:
					var samples:Array=stages[part]
					samples.sort()
					print("  ",part," p50 ",samples[samples.size()/2]," us p95 ",samples[floori(.95*samples.size())]," us")
				check(block.properties.size()==n and block.apartments_by_id.size()==1,"All flats must share just one core")
			block.free()

func run() -> void:
	if DisplayServer.get_name()!="headless" or not configure_benchmark():
		quit(1)
		return
	if "--profile" in OS.get_cmdline_user_args():profile_units()
	for facing in [-1,1]:
		await apartment_trip(facing)
		await vacant_trip(facing)
	await bare_plot()
	print("Physical apartment stairs and street building checks ",errors)
	quit(int(not errors.is_empty()))
