extends SceneTree
## CPU-only replay. No network, live accounts, random arrivals or render timings.
const DT:=1./60.
const SAMPLES:=300
var room:=preload("res://scripts/iso_room.gd").new()
var diners=room.diners
var coworkers=room.coworkers

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(room)
	room.size=root.get_visible_rect().size
	room.set_process(false)
	var layout:={"width":26,"height":20,"cells":[],"walls":[],"objects":[]}
	for y in 20:
		for x in 26:layout.cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
	var parties:=[]
	for i in 6:
		var seat:="table"+str(i)
		layout.objects.append({"id":seat,"definitionId":"table-four","x":2+i%3*9,"y":2+floori(i/3.)*10,"rotation":0})
		parties.append({"id":seat,"size":4,"kind":"npc","tableObjectId":seat,
			"servicePhase":"server-contextual-greeting" if i%2==0 else "server-two-bite-check"})
	room.update_snapshot({"layout":layout})
	diners.sync(room,{"layout":layout,"parties":parties})
	for guest in diners.guests.values():
		guest.path.clear()
		guest.actor.position=guest.aim.origin
	for i in 6:
		var worker:Dictionary=coworkers._make(room,"Worker "+str(i),"server",Vector3(1.+i*2.,0,5.))
		worker.active=i%2==0
		worker.station="table"+str(i)
		coworkers._gesture(room,worker,{"npc":{"activityId":"server-contextual-greeting","tableObjectId":worker.station}},{},0,{})
		coworkers.crew[i]=worker
	assert(diners.guests.size()==24 and coworkers.crew.size()==6)
	for i in 36:diners.animate(room,.1)
	for guest in diners.guests.values():assert(guest.sit==1. and guest.actor.position.is_equal_approx(guest.aim.origin))
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=72.
	for eye in [Vector3(6.5,1.55,10.),Vector3(6.5,1.55,4.5),Vector3(6.5,1.55,.5)]:
		room.lens.position=eye
		room.lens.rotation=Vector3(-.12,0,0)
		sample("eye z=%.1f"%eye.z)
	var near:Dictionary=coworkers.crew[2]
	assert(near.pose_rate==5)
	room.lens.rotation.y=PI
	coworkers.animate(room,DT)
	assert(near.pose_rate==60,"Returning to the camera must restore nearby motion immediately")
	check_speaker(diners.guests.values().front())
	room.queue_free()
	await process_frame
	quit()

func check_speaker(guest:Dictionary) -> void:
	# A guest speaking directly to the player used to bypass the limiter.
	# The gesture clock advances only when the seated rig is actually posed.
	room.lens.position=guest.actor.global_position+Vector3(0,1.3,2.)
	room.lens.rotation=Vector3(-.12,0,0)
	guest.address={"active":true,"speaking":true,"at":guest.clock,"attention":0.,
		"talk":0.,"yaw":.35,"pitch":-.15}
	var saved:=Engine.max_fps
	for cap in [0,30,144]:
		Engine.max_fps=cap
		diners.animate(room,1./240.)
		var count:=0
		for i in 240:
			var previous:float=guest.address.at
			diners.animate(room,1./240.)
			if guest.address.at!=previous:count+=1
		print("Seated speaker at cap ",cap," with 240 frames: ",count," poses")
		assert(count==(30 if cap==30 else 60))
	Engine.max_fps=saved

func sample(label:String) -> void:
	for worker in [coworkers.crew[0],coworkers.crew[5]]:
		var start:Vector3=worker.actor.position
		worker.path=[start+Vector3.FORWARD*2.,start]
		worker.goal=start
	var costs:Array[int]=[]
	var guest_sum:=0
	var worker_sum:=0
	for frame in SAMPLES+12:
		var t0:=Time.get_ticks_usec()
		diners.animate(room,DT)
		var t1:=Time.get_ticks_usec()
		coworkers.animate(room,DT)
		var t2:=Time.get_ticks_usec()
		if frame<12:continue
		guest_sum+=t1-t0
		worker_sum+=t2-t1
		costs.append(t2-t0)
	for worker in coworkers.crew.values():
		assert(worker.path.is_empty() and worker.actor.position.is_equal_approx(worker.goal))
	costs.sort()
	print("Crowd %s · 24 diners %.3f ms + 6 staff %.3f ms · combined median %.3f / p95 %.3f ms"%[
		label,guest_sum/(SAMPLES*1000.),worker_sum/(SAMPLES*1000.),costs[SAMPLES/2]/1000.,costs[floori(SAMPLES*.95)]/1000.])
