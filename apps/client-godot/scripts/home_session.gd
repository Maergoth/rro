extends Node
const Bindings=preload("res://scripts/control_bindings.gd")
## Only an occupied room has a session. Pose updates contain a version so
## the server only returns the scene when another occupant commits an edit.
const PATH:="/v1/housing/visits"
const PERIOD:=.2
var builder
var api
var owner_id:String
var visit_id:String
var local_id:String
var is_resident:=false
var waiting:=false
var until_sync:=PERIOD
var pending_bed:=""
var setting_spawn:=false
var connected_at:=0
var offline:=false
var invitation:=""
var people:Array=[]
var frontage
var next_street_ms:=0

func setup(screen,joined:Dictionary) -> void:
	builder=screen
	api=screen.game.api
	local_id=screen.game.bootstrap.character.id
	owner_id=joined.ownerId
	is_resident=owner_id==local_id and not screen.draft.state.get("livesElsewhere",false)
	visit_id=joined.visitId
	for person in joined.people:
		if person.id==local_id:
			builder.change_level(int(person.get("floor",0)))
			builder.view.motion.position=Vector2(person.x,person.y)
			builder.view.motion.snap()
			builder.view.yaw=float(person.get("yaw",0.))
			if builder.view.eye_view:builder.view.eye_camera()
			builder.aim()
			break
	receive(joined)

func update_residence(snapshot:Dictionary) -> void:
	if snapshot.has("wardrobe") and builder.game.bootstrap.character.has("styleShop"):
		builder.game.bootstrap.character.styleShop.wardrobe=snapshot.wardrobe
	if not snapshot.has("isResident") or is_resident==snapshot.isResident:return
	is_resident=snapshot.isResident
	if builder.closet.active and builder.closet.activity!="shower" and not builder.closet.can_use():
		builder.closet.close()
	builder.aim()

func receive(snapshot:Dictionary) -> void:
	connected_at=Time.get_ticks_msec()
	offline=false
	people=snapshot.people
	builder.view.occupants(people,local_id)
	if snapshot.has("streetPlayers") and is_instance_valid(frontage) and frontage.looking_out():
		frontage.observers.sync(snapshot.streetPlayers)
	var open:=""
	for person in snapshot.people:
		if person.id!=local_id and person.get("gathering",false):
			open=person.displayName
			break
	if open and open!=invitation and not builder.group_state.get("joined",false):
		builder.say(open+Bindings.hint(" opened a crew   ·   G   Group up"))
	invitation=open
	builder.permissions(snapshot.canMove,snapshot.access)
	update_residence(snapshot)
	if snapshot.has("data") and snapshot.version>builder.draft.state.version:
		builder.receive_layout(snapshot.data)
	elif builder.tool=="stairs":builder.aim()

func _process(dt:float) -> void:
	if not visit_id or waiting or builder.pending:return
	until_sync-=dt
	if until_sync>0:return
	waiting=true
	var pos:Vector2=builder.view.motion.position
	var version:int=builder.draft.state.version
	if builder.newer:version=builder.newer.version
	var pose:={"action":"sync","ownerId":owner_id,"visitId":visit_id,
		"version":version,"x":pos.x,"y":pos.y,"yaw":builder.view.yaw,"floor":builder.draft.level}
	if builder.draft.level>=builder.draft.old_floors.size():
		# A proposed storey is local until Save. Keep the last valid server
		# position and the lease while drafting, without a phantom upstairs pose.
		for key in ["x","y","yaw","floor"]:pose.erase(key)
	builder.closet.share_pose(pose)
	builder.interactions.share_bath(pose)
	# Piggyback only when a first-person sightline reaches the street. Keep
	# outfit cache hints at the same cadence as an ordinary trip.
	var now:=Time.get_ticks_msec()
	if now>=next_street_ms and is_instance_valid(frontage) and frontage.looking_out():
		next_street_ms=now+1000
		pose.streetKnown=frontage.observers.others.keys().slice(0,64)
	# Wait for a fresh pose on the same floor before registering a bed.
	var bed:=pending_bed
	pending_bed=""
	api.post_json(PATH,pose,synced.bind(bed,version))

func sleep_here(id:String) -> void:
	if not visit_id or not id or setting_spawn:return
	pending_bed=id
	setting_spawn=true
	until_sync=0.

func slept(ok:bool,result:Dictionary,_status:int) -> void:
	setting_spawn=false
	if not visit_id:return
	if not ok:
		builder.say(result.get("error",{}).get("message","Couldn't set spawn. Try sleeping again."))
		return
	builder.game.bootstrap.character.attributes=result.attributes
	builder.draft.state.bonuses=result.bonuses
	builder.draft.state.residents=result.residents
	builder.draft.state.livesElsewhere=false
	update_residence(result.merged({"isResident":true}))
	var share:="   ·   Furniture shared by %d residents"%result.residents if result.residents>1 else ""
	builder.say("Spawn set on floor %d%s   ·   Move to get up"%[int(result.floor)+1,share])

func synced(ok:bool,result:Dictionary,status:int,bed:="",requested_version:=0) -> void:
	if not visit_id:return
	waiting=false
	until_sync=PERIOD
	if bed:
		if ok and not builder.pending and result.version==requested_version:
			api.post_json(PATH,{"action":"sleep","ownerId":owner_id,"visitId":visit_id,
				"version":requested_version,"bedId":bed},slept)
		else:
			setting_spawn=false
			builder.say("Spawn unchanged. Try sleeping again.")
	if pending_bed:until_sync=0.
	# A save may have overtaken an in-flight pose update.
	if builder.pending:return
	if not ok:
		if status in [401,403,404,409] or Time.get_ticks_msec()-connected_at>20000:
			builder.visit_ended(result.get("error",{}).get("message","This visit has ended."))
			return
		if not offline:builder.say("Trying to reconnect…")
		offline=true
		until_sync=2.
	elif result.version>=builder.draft.state.version:
		receive(result)

func save(payload:Dictionary) -> void:
	payload.ownerId=owner_id
	payload.visitId=visit_id
	if local_id!=owner_id:
		var layout:={"objects":payload.layout.objects}
		if payload.layout.has("upperFloors"):
			layout.upperFloors=payload.layout.upperFloors.map(func(plan):return {"objects":plan.objects} if plan.has("objects") else {})
		payload.layout=layout
	api.post_json(PATH,payload,saved)

func saved(ok:bool,result:Dictionary,status:int) -> void:
	if not visit_id:return
	if not ok:
		builder.saved(false,result,status)
		until_sync=0.
		return
	builder.saved(true,result.data,status)
	receive(result)

func leave() -> void:
	if not visit_id:return
	var previous:=visit_id
	visit_id=""
	if is_instance_valid(api) and api.is_inside_tree() and not api.is_queued_for_deletion():
		api.post_json(PATH,{"action":"leave","ownerId":owner_id,"visitId":previous},Callable())

func _exit_tree() -> void:
	leave()
