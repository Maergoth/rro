extends Node
## Sample gameplay separately from graphics submission and presentation.
## Only Advanced creates this node. No logging, readbacks or network probes.
const Hitches=preload("res://scripts/frame_hitches.gd")
const FRESH_MS:=1800
var views:Array[Viewport]=[]
var began:=0
var last:=0
var frames:=0
var elapsed:=0.
var busy:=0.
var gpu:=0.
var gpu_samples:=0
var measuring:=false

func _ready() -> void:
	process_priority=100000
	process_mode=PROCESS_MODE_ALWAYS
	measuring=DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()!="gl_compatibility"
	get_tree().physics_frame.connect(begin)
	get_tree().process_frame.connect(begin)

func _exit_tree() -> void:
	get_tree().physics_frame.disconnect(begin)
	get_tree().process_frame.disconnect(begin)
	track([])

func begin() -> void:
	if not began:began=Time.get_ticks_usec()

func track(next:Array[Viewport]) -> void:
	for v in views:
		if is_instance_valid(v) and v not in next and v.get_viewport_rid()!=Hitches.measured_view:
			RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),false)
	for v in next:
		if v not in views:RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	views=next

func _process(_dt:float) -> void:
	if not began:return
	var now:=Time.get_ticks_usec()
	var gap:=began-last
	var cpu_ms:=(now-began)*.001
	last=began
	began=0
	if gap<=0 or gap>500000:return
	var graphics:=0.
	if measuring:
		cpu_ms+=RenderingServer.get_frame_setup_time_cpu()
		for viewport in views:
			if not is_instance_valid(viewport):continue
			if viewport is SubViewport and viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED:continue
			var rid:=viewport.get_viewport_rid()
			cpu_ms+=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			graphics+=RenderingServer.viewport_get_measured_render_time_gpu(rid)
	if graphics>0.:
		gpu+=graphics
		gpu_samples+=1
	frames+=1
	elapsed+=gap*.001
	busy+=cpu_ms

# Wait is estimated idle time on the faster side of a pipelined frame.
# A configured limiter can also pace the frame. Only a timed host reply
# can attribute a slow simulation to the server rather than local pacing.
static func describe(frame_ms:float,cpu_ms:float,gpu_ms:float,cap:int,refresh:float,host_ms:int) -> String:
	var target:=1000./cap if cap>0 else 0.
	var screen:=1000./refresh if refresh>1. else 0.
	var budget:=maxf(target,screen)
	var status:String
	if host_ms>maxf(12.,frame_ms):
		status="Server capped  ·  %d ms wait"%host_ms
	elif frame_ms<=0.:
		return "  ·  Sampling…"
	elif budget>0. and absf(frame_ms-budget)<budget*.07 and maxf(cpu_ms,gpu_ms)<budget*.96:
		status=("VSync" if screen>=target else "Frame cap")+"  ·  ~%.1f ms wait"%maxf(0.,frame_ms-maxf(cpu_ms,gpu_ms))
	elif gpu_ms>=frame_ms*.75 and gpu_ms>cpu_ms*1.06:
		status="GPU capped  ·  ~%.1f ms wait"%(gpu_ms-cpu_ms)
	elif cpu_ms>=frame_ms*.75 and cpu_ms>gpu_ms*1.06:
		status="CPU capped  ·  ~%.1f ms wait"%(cpu_ms-gpu_ms) if gpu_ms>0. else "CPU busy  ·  %.1f ms"%cpu_ms
	elif gpu_ms<=0.:status="Frame  ·  %.1f ms"%frame_ms
	elif maxf(cpu_ms,gpu_ms)<frame_ms*.75:status="Other wait  ·  ~%.1f ms"%(frame_ms-maxf(cpu_ms,gpu_ms))
	else:status="CPU + GPU  ·  ~%.1f ms wait"%absf(cpu_ms-gpu_ms)
	var timing:="CPU %.1f ms    "%cpu_ms+("GPU %.1f ms"%gpu_ms if gpu_ms>0. else "GPU n/a")
	if host_ms>=0:timing+="    Server %d ms"%host_ms
	return " ·  "+status+"  \n "+timing+" "

func report(game,settings:Dictionary) -> String:
	if measuring:
		var next:Array[Viewport]=[get_viewport()]
		var area:SubViewport
		if is_instance_valid(game.current_floor):area=game.current_floor.iso.viewport_3d
		elif is_instance_valid(game.travel) and is_instance_valid(game.travel.street):area=game.travel.street.stage
		elif is_instance_valid(game.career_view):
			var market=game.career_view.housing_window
			if is_instance_valid(market) and is_instance_valid(market.builder):area=market.builder.view.viewport_3d
		if area and area.render_target_update_mode!=SubViewport.UPDATE_DISABLED:next.append(area)
		track(next)
	var host_ms:=-1
	var connection=game.realtime
	if is_instance_valid(connection) and connection.authenticated and connection.subscribed_shift_id and Time.get_ticks_msec()-connection.host_wait_at<FRESH_MS:
		host_ms=connection.host_wait_ms
	var rate:=DisplayServer.screen_get_refresh_rate(get_window().current_screen) if settings.vsync and DisplayServer.get_name()!="headless" else 0.
	var summary:=describe(elapsed/maxi(1,frames),busy/maxi(1,frames),gpu/maxi(1,gpu_samples),settings.fps,rate,host_ms)
	frames=0
	elapsed=0.
	busy=0.
	gpu=0.
	gpu_samples=0
	return summary
