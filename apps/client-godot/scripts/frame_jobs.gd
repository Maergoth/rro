extends RefCounted
## One allowance across the active street and rooms. No callbacks or scene
## references survive a frame. The calling owner keeps its own queue.
const Hitches=preload("res://scripts/frame_hitches.gd")
const MAX_DEFER:=4
static var frame:=-1
static var spent:=0
static var allowance:=0
static var deferred:={}
static var rescued:=false

static func budget(fps:int) -> int:
	# Save most of the target frame for drawing, inputs and actual play.
	return clampi(int(160000./maxi(1,fps if fps>0 else 120)),700,3000)

static func _begin(next:int,cap:int) -> void:
	if frame==next:return
	frame=next
	spent=0
	rescued=false
	allowance=budget(cap)

static func start(kind:StringName,essential:=false) -> int:
	_begin(Engine.get_process_frames(),Engine.max_fps)
	var now:=maxi(1,Time.get_ticks_usec())
	if not essential and DisplayServer.get_name()!="headless" and not _admit(kind):return 0
	return now

static func _admit(kind:StringName) -> bool:
	if spent>=allowance:
		if not deferred.has(kind):deferred[kind]=frame
		if rescued or frame-int(deferred[kind])<MAX_DEFER:return false
		# At most one overdue unit per frame, even under constant travel.
		rescued=true
	deferred.erase(kind)
	return true

static func slice_us(maximum:int) -> int:
	# Zero means "drain" to the room builder, so never hand it zero.
	return maxi(1,mini(maximum,allowance-spent))

static func finish(kind:StringName,started:int) -> void:
	if not started:return
	var ended:=Hitches.record(kind,started)
	spent+=maxi(0,ended-started)
