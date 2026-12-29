extends SceneTree
## Compare the same walk with a network peer through a camera reversal,
## a mirror view and the transition from sloping pavement into a venue.
const Walkers=preload("res://scripts/city_walkers.gd")
const People=Walkers.People
const Actor=People.Actor
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Guest=preload("res://scripts/guest_meshes.gd")

class PeerStreet extends Node:
	var district=self
	var camera:Camera3D
	var player:=Vector2.ZERO
	var position_2d:=Vector2.ZERO
	var aim:=0.
	var vehicle_renderer:Vehicle.Look
	var activity:={"window_scale":Vector3.ONE}
	var paint:=ShaderMaterial.new()
	var sunlight=self
	func dress(actor:Actor,_roof:bool) -> void:
		assert(actor.rig and actor.surfaces)

class Rig extends Actor:
	var writes:=0
	var phase:=0.
	func pose(_action:int,t:float,_weight:=1.,_breath:=0.) -> void:
		writes+=1
		phase=t

class Ground:
	func height_at(p:Vector2) -> float:return 3.+p.x*.01

class Street extends Node:
	var camera:=Camera3D.new()
	var player:=Vector2.ZERO
	var position_2d:=Vector2.ZERO
	var aim:=0.
	var tilt:=0.
	var activity:={"window_scale":Vector3.ONE}
	var district:={"plan":{"restaurant_bounds":Rect2(6.,-4.,4.,8.)},"ground":Ground.new()}
	var furniture=self
	var exit_motion
	var mirrors:=false
	var passenger:=false
	var special:=false
	var surface_calls:=0
	func active() -> bool:return special
	func driving() -> bool:return mirrors
	func current_seat():return self if passenger else null
	func surface_at(p:Vector2,_height:float) -> float:
		surface_calls+=1
		return district.ground.height_at(p)+(.1 if district.plan.restaurant_bounds.has_point(p) else 0.)

func walker(people:People,z:float) -> Dictionary:
	var body:=Rig.new()
	var model:=Node3D.new()
	model.add_child(body)
	people.street.add_child(model)
	var g:={"point":Vector2(0.,z),"target":Vector2(3.,z),"height":3.,"target_height":3.03,
		"velocity":Vector2.ZERO,"heading":0.,"yaw":.3,"pace":0.,"mode":"foot","node":model,
		"body":body,"tick":0.,"stride":0.,"heard":Time.get_ticks_msec()*.001}
	people.others[str(z)]=g
	return g

func _initialize() -> void:
	create_timer(8.).timeout.connect(quit.bind(1))
	run.call_deferred()

class PausedOutfit:
	var batch:=Guest.ClothingBatch.new()
	var pause:=Semaphore.new()
	var first:=Semaphore.new()
	var cuts:Array[Guest.CutImport]=[]

	func load_pair() -> void:
		batch.read([cuts[0]])
		first.post()
		pause.wait()
		batch.read([cuts[1]])

func check_partial_delivery() -> void:
	var renderer:=Vehicle.Look.new()
	var work:=PausedOutfit.new()
	for id in ["person","slacks"]:
		var piece:=Guest.CutImport.new()
		piece.path=Actor.PATH%id
		piece.renderer_script=Vehicle.Look
		work.cuts.append(piece)
	var job:=Guest.OutfitImport.new([])
	job.batch=work.batch
	job.task=WorkerThreadPool.add_task(work.load_pair)
	work.first.wait()
	var finished:=job.advance(renderer)
	var installed:bool=renderer.wardrobe_templates.has(work.cuts[0].path)
	work.pause.post()
	assert(not finished and installed and job.task>=0)
	while not job.advance(renderer):await process_frame
	assert(renderer.wardrobe_templates.has(work.cuts[1].path) and not job.batch)
	renderer.free()
	print("First cut installed before the second file finished")

func start_outfit(peers:People,g:Dictionary) -> Actor:
	# Load synchronously so worker timing cannot hide a cancellation.
	peers.queue.erase(g.id)
	peers.start(g)
	peers.job.import.modules.clear()
	peers.build_step()
	return peers.job.actor

func check_retirement() -> void:
	var street:=PeerStreet.new()
	root.add_child(street)
	var camera:=Camera3D.new()
	street.add_child(camera)
	street.vehicle_renderer=Vehicle.renderer_for(camera)
	street.paint.shader=preload("res://scripts/commute_surface.gdshader")
	street.paint.set_shader_parameter("day",1.)
	var peers:=People.new()
	street.add_child(peers)
	peers.watch_frontage(street)
	var row:={"id":"AJones","x":1.,"z":2.,"yaw":0.,"look":{}}
	for replace in [false,true]:
		peers.sync([row])
		var g:Dictionary=peers.others[row.id]
		# Stop at the exact cut where the passenger accepted the ride.
		var actor:=start_outfit(peers,g)
		assert(actor.rig and not actor.visible)
		await process_frame
		var imported:={}
		var load_cut:Callable=actor.load_part
		actor.load_part=func(path:String,index:int):
			var source:Node3D=load_cut.call(path,index)
			for mesh in source.find_children("*","MeshInstance3D",true,false):
				imported[mesh.get_instance_id()]=true
			return source
		var equipped:=actor.equip(["person","ines","tee","slacks"])
		assert(equipped)
		for pieces:Array in actor.loaded.values():
			for piece:MeshInstance3D in pieces:
				assert(imported.has(piece.get_instance_id()) and piece.get_parent()==actor.rig)
		actor.load_part=load_cut
		peers.tint()
		if replace:peers.rebuild(g,"foot","")
		else:
			peers.sync([])
			peers.sync([row])
		peers.build_step()
		assert(not peers.job and peers.queue.size()==1)
		# Start the replacement with the same ID before the queued
		# deletion runs. The old callback must not touch the new rig.
		var next:Dictionary=peers.others[row.id]
		var fresh:=start_outfit(peers,next)
		await process_frame
		assert(not is_instance_valid(actor) and is_instance_valid(fresh))
		for piece:MeshInstance3D in fresh.find_children("*","MeshInstance3D",true,false):
			assert(piece.mesh!=null)
		while not next.has("body"):
			peers.build_step()
			await process_frame
		assert(next.body.visible and next.body.rig and next.body.surfaces)
		assert(not fresh.tree_exiting.is_connected(People.discard_partial.bind(fresh)))
		peers.sync([])
		await process_frame
		assert(not is_instance_valid(next.body) and not peers.others)
	street.free()
	print("Interrupted passenger, replacement outfit and completed avatar retired")

func check_lookahead() -> void:
	var street:=PeerStreet.new()
	root.add_child(street)
	var lens:=Camera3D.new()
	street.add_child(lens)
	street.vehicle_renderer=Vehicle.renderer_for(lens)
	street.paint.shader=preload("res://scripts/commute_surface.gdshader")
	street.paint.set_shader_parameter("day",1.)
	var locals:=Walkers.Pedestrians.new()
	street.add_child(locals)
	locals.watch_frontage(street)
	var first:={"id":"one","x":1.,"z":0.,"yaw":0.,"look":{}}
	var other:={"id":"two","x":9.,"z":0.,"yaw":0.,"look":{},"name":"Inés"}
	locals.sync([first,other])
	assert(not locals.others.one.has("tag"))
	assert(locals.others.two.tag.text=="Inés" and not locals.others.two.tag.visible)
	locals.animate(.01)
	locals.animate(.01)
	assert(locals.job.id=="one" and locals.upcoming.id=="two")
	# With matching clothes, the second walker waits for the first one's
	# templates. Walk away before the first rig can be mounted.
	assert(locals.upcoming.outfit.task==-1 and locals.upcoming.outfit.modules.size()>0)
	locals.sync([other])
	while not locals.others.two.has("body"):
		locals.animate(.01)
		await process_frame
	assert(locals.others.two.body.visible and locals.others.two.body.surfaces)
	assert(not locals.upcoming and not locals.queue)
	street.free()
	print("Interrupted shared outfit recovered and only named commuters received a label")

func run() -> void:
	await check_partial_delivery()
	await check_retirement()
	await check_lookahead()
	var city:=Street.new()
	root.add_child(city)
	city.add_child(city.camera)
	var local:=Walkers.Pedestrians.new()
	var peers:=People.new()
	for group in [local,peers]:
		city.add_child(group)
		group.watch_frontage(city)
	var near:=walker(local,6.)
	var reference:=walker(peers,6.)
	var far:=walker(local,50.)
	var visible:=walker(local,-50.)
	for step in 24:
		local.animate(.01)
		assert(city.surface_calls==step)
		peers.animate(.01)
		assert(near.body.writes==reference.body.writes and near.body.phase==reference.body.phase)
		assert(near.node.transform.is_equal_approx(reference.node.transform))
		assert(far.stride==near.stride and far.point.x==near.point.x and far.pace==near.pace)
	assert(near.body.writes==12 and far.body.writes==0 and visible.body.writes==2)
	# Mouse input changes aim before the camera transform is refreshed.
	city.aim=PI
	local.animate(.001)
	assert(far.body.writes==1 and is_equal_approx(far.body.phase,far.stride*TAU))
	city.aim=0.
	for mode:String in ["mirrors","passenger","special"]:
		var before:int=far.body.writes
		city.set(mode,true)
		local.animate(.09)
		assert(far.body.writes==before+1)
		city.set(mode,false)
	near.point=Vector2(7.,0.)
	near.target=near.point
	local.animate(.01)
	assert(city.surface_calls==25 and is_equal_approx(near.height,3.17))
	# During an outfit import the lease is already valid. A quiet
	# pedestrian expires before a reserved seat, but the authoritative
	# roster always takes precedence over either fallback deadline.
	var seated:=walker(peers,7.)
	seated.home_pose={"kind":"sit"}
	seated.erase("body")
	reference.heard-=7.
	seated.heard-=7.
	peers.animate(.01)
	assert(peers.others.size()==1 and is_same(peers.others.values()[0],seated))
	seated.heard-=2.
	peers.animate(.01)
	assert(peers.others.is_empty())
	var bather:=walker(peers,8.)
	bather.home_pose={"kind":"bath"}
	peers.sync([])
	assert(peers.others.is_empty() and not bather.node.visible)
	city.free()
	print("City pedestrian cadence, terrain, stair sampling, instant turns and mirror views passed")
	quit()
