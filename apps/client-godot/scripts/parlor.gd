extends ColorRect
## Only opening a game leases it or subscribes this player. No game traffic
## in room snapshots. The machine sends poses at 6 Hz only while watched.
const UI=preload("res://scripts/atlas_ui.gd")
const ART=preload("res://scripts/parlor_art.gd")
const SCRIPTS={"pool-table":"parlor_pool","dart-board":"parlor_darts","pinball":"parlor_pinball"}
var host
var machine
var channel:Dictionary
var status:Label
var shell:=Control.new()
var pending:=false
var period:=0.
var elapsed:=0.
var last_pose:=[]
var ended:=false
var fans:=0
signal closed

func enter(game,where:Dictionary) -> void:
	host=game
	channel=where.duplicate()
	name="Parlor"
	color=Color("090f19d8")
	mouse_filter=MOUSE_FILTER_STOP
	add_child(shell)
	shell.size=Vector2(1280,786)
	resized.connect(_fit)
	_fit()
	UI.block(shell,Rect2(0,0,1280,63),Color("0c1a28"))
	UI.text(shell,Rect2(20,0,441,63),ART.TITLES[channel.sku],26,Color("ffe390"),800)
	status=UI.text(shell,Rect2(464,0,574,63),"Connecting…",19,Color("d4f7ed"),640,HORIZONTAL_ALIGNMENT_RIGHT)
	var back:=UI.button(shell,Rect2(1060,8,200,46),"Leave    Esc",close)
	back.focus_mode=FOCUS_NONE
	UI.skin(back,Color("243749"),Color("4b6075"),Color("344e64"),14)
	send("open")

func _fit() -> void:
	shell.scale=Vector2.ONE*minf((size.x-30.)/1280.,(size.y-20.)/786.)
	shell.position=(size-shell.size*shell.scale)*.5

func _input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _process(dt:float) -> void:
	if ended or not is_instance_valid(machine):return
	elapsed+=dt
	if pending:return
	period-=dt
	if period>0:return
	period=1./6. if machine.watching or fans else 1.
	send("sync")

func send(action:String) -> void:
	var body:=channel.duplicate()
	body.action=action
	if action=="sync" and not machine.watching and fans:
		var pose:Array=machine.pack_state()
		if pose==last_pose and elapsed<1.:return
		last_pose=pose.duplicate()
		body.frame=pose
	pending=true
	elapsed=0.
	if action=="open":host.api.post_json("/v1/parlor",body,opened.bind(weakref(self),host.api,channel))
	else:host.api.post_json("/v1/parlor",body,received)

# An early Escape can unload the game before the lease reaches us. Free that
# particular lease as soon as it arrives, without touching a newer visit.
static func opened(ok:bool,data:Dictionary,code:int,reference:WeakRef,api,where:Dictionary) -> void:
	var screen=reference.get_ref()
	if screen and screen.is_inside_tree() and not screen.is_queued_for_deletion():
		screen.received(ok,data,code)
	elif ok and data.has("lease") and is_instance_valid(api) and api.is_inside_tree():
		api.post_json("/v1/parlor",where.merged({"action":"leave","lease":data.lease}),Callable())

func received(ok:bool,data:Dictionary,_code:int) -> void:
	pending=false
	if is_queued_for_deletion() or not is_inside_tree():return
	if not ok or data.get("ended",false):
		ended=true
		status.text=data.get("message","Game ended" if ok else "Connection interrupted")
		if is_instance_valid(machine):machine.process_mode=PROCESS_MODE_DISABLED
		get_tree().create_timer(1.6).timeout.connect(close)
		return
	channel.lease=data.lease
	channel.seq=data.seq
	if not is_instance_valid(machine):
		machine=load("res://scripts/"+SCRIPTS[channel.sku]+".gd").new()
		machine.watching=bool(data.watching)
		if "sound" in machine:machine.sound=host.get("sound")
		UI.place(shell,machine,Rect2(0,63,1280,720))
		if machine.watching:machine.mouse_filter=MOUSE_FILTER_IGNORE
		else:machine.grab_focus()
	fans=int(data.viewers)
	if machine.watching:
		status.text="Watching live"
		if data.get("frame",[]):machine.accept_state(data.frame)
	else:
		status.text=("%d watching"%fans) if fans else ""
		if fans:period=minf(period,.16)
		else:last_pose.clear()

func close() -> void:
	if is_queued_for_deletion():return
	release_machine()
	queue_free()
	closed.emit()

func _exit_tree() -> void:
	release_machine()

func release_machine() -> void:
	if channel.get("lease") and is_instance_valid(host) and is_instance_valid(host.api) and host.api.is_inside_tree():
		host.api.post_json("/v1/parlor",channel.merged({"action":"leave"}),Callable())
		channel.erase("lease")
