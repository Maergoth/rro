extends RefCounted
## The NVIDIA fork resets frame generation whenever Vulkan replaces a swapchain.
## One resize is expected. A repeated reset during play leaves DLSS on but
## suspends interpolation for this session until the player explicitly retries.
const WATCH:="res://scripts/streamline_watch.gd"
var logger
var consecutive:=0
var last_reset:=-1
var previous:=0
var frames:=0
var total_us:=0
var reset_us:=0
var resets:=0
var paused:=false
var source:SubViewport

func track(view:SubViewport) -> void:
	if source==view:return
	stop()
	# Ownership and cleanup must work even on builds without the reset logger.
	source=view
	view.tree_exiting.connect(stop,CONNECT_ONE_SHOT)
	if not OS.has_method("add_logger") or not FileAccess.file_exists(WATCH):return
	logger=load(WATCH).new()
	OS.call("add_logger",logger)
	frames=0
	total_us=0
	reset_us=0
	resets=0
	previous=Time.get_ticks_usec()
	view.get_tree().process_frame.connect(_sample)

func stop() -> void:
	if not source:return
	if source.call("get_frame_generation"):source.call("set_frame_generation",false)
	if source.tree_exiting.is_connected(stop):source.tree_exiting.disconnect(stop)
	if logger:
		if source.is_inside_tree():source.get_tree().process_frame.disconnect(_sample)
		OS.call("remove_logger",logger)
	logger=null
	source=null
	consecutive=0
	last_reset=-1

func observe(now:int,count:int) -> bool:
	var interval:=now-previous
	previous=now
	if count==0:
		total_us+=interval
		frames+=1
		return false
	reset_us+=interval
	resets+=1
	consecutive=count+(consecutive if last_reset>=0 and now-last_reset<1000000 else 0)
	last_reset=now
	if consecutive>=3:paused=true
	return paused

func _sample() -> void:
	if not observe(Time.get_ticks_usec(),logger.take()):return
	stop()
	print("Frame generation paused after repeated Vulkan swapchain resets. DLSS remains active. Reset frame mean (ms) ",
		snappedf(.001*reset_us/resets,.01)," vs other frames ",snappedf(.001*total_us/maxi(1,frames),.01),
		" (",resets," reset frames, ",frames," other frames).")
