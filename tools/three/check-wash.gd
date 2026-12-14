extends SceneTree
## A real authenticated game client. The disposable process supplies an isolated
## data directory and a one-use career token. No title screen interaction needed.
class TestSession:
	extends RroSessionStore
	func load_server_url() -> String:return OS.get_environment("RRO_CAREER_URL")
	func load_token() -> String:return OS.get_environment("RRO_CAREER_TOKEN")
	func save_server_url(_url: String) -> void:pass
	func save_token(_token: String) -> void:pass
	func clear() -> void:pass

class Fixture:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		store=TestSession.new()
		super._ready()
	func load_server_url() -> String:return store.load_server_url()
	func start_client() -> void:
		api.get_json("/v1/bootstrap", func(ok: bool, data: Dictionary, _code: int) -> void:
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"employee","dishwasher"))

var screen := Fixture.new()
var stage := "joining service"

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Wash fixture failed while " + stage + " — " + reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	var image:=root.get_texture().get_image()
	if image.save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func run() -> void:
	create_timer(38.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	stage="training"
	screen.open_staff(true)
	var hub=screen.staff_hub
	hub.practice_role("dishwasher")
	var drill=hub.drills
	while not drill.options.has("rack"):await process_frame
	drill.options.rack.pressed.emit()
	while not is_instance_valid(drill.workspace):await process_frame
	if not drill.sample.has("wash") or drill.workspace.load_items.size()!=3:return fail("Expected three pieces in training")
	await capture("career-wash-practice.png")
	wash(drill.workspace,true)
	await process_frame
	if not drill.rack_strokes or not drill.workspace.get("sorting"):return fail("No sorting board after practice strokes")
	sort_rack(drill.workspace)
	while drill.busy:await process_frame
	if not drill.outcome.get("success") or drill.outcome.restedGranted!=1000:return fail("Invalid practice score "+str(drill.outcome))
	hub.close_hub()
	while is_instance_valid(screen.staff_hub):await process_frame
	stage="washing the load"
	var job: Dictionary=screen.latest_snapshot.tasks.filter(func(t):return t.has("rackSteps"))[0]
	if job.rackSteps.size()!=4:return fail("Need three washes then sorting")
	screen.current_task_panel.start_rack(job)
	while not is_instance_valid(screen.activity_window):await process_frame
	var work=screen.activity_window
	if work.activity_title.text!="Wash and sort":return fail("Expected wash and sort title")
	var planned: Array=job.rackSteps[0].challenge.washLoad
	for i in 3:
		while work.phase!=i or work.waiting:await process_frame
		if work.workspace.load_items!=planned or work.workspace._kind!="scrub":return fail("Load changed")
		await capture("career-wash-live-"+str(i)+".png")
		wash(work.workspace,i%2==1)
		await process_frame
	stage="sorting the last dish"
	while work.waiting or work.phase<3:await process_frame
	if work.phase!=3 or work.workspace._game.kind!="rack":return fail("No final sort")
	await capture("career-sort-live.png")
	sort_rack(work.workspace)
	stage="waiting for the next dirty load in the same window"
	while work.task_id==job.id or work.phase<0:await process_frame
	if screen.activity_window!=work or not work.release.visible:return fail("Could not continue or step away")
	if screen.latest_snapshot.cleanup.dishes!=3:return fail("Expected one clean rack and 3 dirty dishes")
	for mode in ["dishes","prep"]:
		stage="scrubbing "+mode
		var jobs: Array=screen.latest_snapshot.tasks.filter(func(t):return t.context.get("cleanup")==mode or t.context.get("surface")==mode)
		if jobs.is_empty():return fail("Missing "+mode)
		if mode=="prep":screen._open_station(jobs[0])
		elif work.task_id!=jobs[0].id:return fail("Unexpected next dish")
		work=screen.activity_window
		for phase in int(jobs[0].phaseCount):
			while work.phase!=phase or work.waiting:await process_frame
			if not phase:await capture("career-wash-"+mode+".png")
			wash(work.workspace,phase==1)
			await process_frame
		while not is_instance_valid(work.continue_button):await process_frame
		if mode=="dishes":
			await create_timer(2.0).timeout
			if not is_instance_valid(work) or not work.continue_button.visible:return fail("Results timed out")
			var accept:=InputEventKey.new()
			accept.pressed=true
			accept.keycode=KEY_E
			root.push_input(accept,true)
			accept.pressed=false
			root.push_input(accept,true)
		else:work.continue_button.pressed.emit()
		await process_frame
	if screen.shift_tasks_completed!=3 or screen.latest_snapshot.cleanup.dishes!=0:return fail("Final receipts did not clear work")
	print("Verified wash, scour, sort, training, transfer to live and station cleanup.")
	screen.realtime.close()
	# Let the dummy audio device release its active Ogg packets before exit.
	for player in screen.sound.decks+screen.sound.voices:
		player.stop()
		player.stream=null
	screen.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit()

func button(point: Vector2,down: bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event,true)

func drag(first:Vector2,last:Vector2) -> void:
	button(first,true)
	var event:=InputEventMouseMotion.new()
	event.position=last
	event.relative=last-first
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)
	button(last,false)

func wash(view,scour:bool) -> void:
	var at: Vector2=view.global_position
	if view.stain_data:
		var edge:Vector2=at+view.ORIGIN+Vector2(2,2)
		var press:=InputEventMouseButton.new()
		press.position=edge
		press.button_index=MOUSE_BUTTON_RIGHT if scour else MOUSE_BUTTON_LEFT
		press.button_mask=MOUSE_BUTTON_MASK_RIGHT if scour else MOUSE_BUTTON_MASK_LEFT
		press.pressed=true
		root.push_input(press,true)
		if view.scour!=scour:return fail("Wrong pad")
		var prior:=edge
		for sweep in 5:
			if not view.remaining:break
			for y in range(22,440,30):
				for x in [2,458]:
					var move:=InputEventMouseMotion.new()
					move.button_mask=press.button_mask
					move.position=at+view.ORIGIN+Vector2(x,y)
					move.relative=move.position-prior
					root.push_input(move,true)
					prior=move.position
		if view._done or view.remaining:return fail("Dish should be clean but not submitted before release")
		press.position=prior
		press.pressed=false
		press.button_mask=0
		root.push_input(press,true)
		return
	for sweep in 2:
		for y in range(22,440,30):
			if view._done:return
			var start:=at+Vector2(51,y+10)
			drag(start,start+Vector2(456,0))
	if not view._done:fail("Dirt could not be cleared")

func sort_rack(view) -> void:
	var at: Vector2=view.global_position
	var sorter=view.sorting
	drag(at+sorter.source(0),at+Vector2(400,201))
	if sorter.next!=0:return fail("An invalid drop counted")
	for i in range(sorter.items.size()-1,-1,-1):
		drag(at+sorter.source(i),at+Vector2(163+317*sorter.items[i],410))
	if not view._done or sorter.drops!=sorter.items:return fail("Sort lost the source order")
