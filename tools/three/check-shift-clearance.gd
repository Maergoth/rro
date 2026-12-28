extends SceneTree
## Headless layout checks for a draggable shift bar, an advanced FPS display
## and fixed-size workstations embedded in a scaled game canvas.
const Clearance=preload("res://scripts/shift_clearance.gd")
var shift_bar:=Control.new()
var fps_counter:=Control.new()

func _initialize() -> void:
	run.call_deferred()

func _check(widget:Control) -> void:
	var rect:=widget.get_global_rect()
	assert(rect.has_area() and rect.position.y>=0 and rect.end.y<=900.01)
	for obstacle in [shift_bar,fps_counter]:
		if obstacle.visible:assert(not rect.intersects(obstacle.get_global_rect()))

func run() -> void:
	root.add_child(shift_bar)
	shift_bar.size=Vector2(1200,80)
	shift_bar.scale=Vector2.ONE*1.5
	root.add_child(fps_counter)
	fps_counter.position=Vector2(10,121)
	fps_counter.size=Vector2(256,48)
	var work:=preload("res://scripts/bar_work.gd").new()
	root.add_child(work)
	work.size=Vector2(1280,720)
	work.game=self
	work._setup_controls()
	work.set_process(false)
	var activity:=preload("res://scripts/activity_round.gd").new()
	root.add_child(activity)
	activity.game=self
	activity.size=Vector2(1600,900)
	activity.set_process(false)
	activity.grill_queue=Panel.new()
	activity.add_child(activity.grill_queue)
	activity.grill_queue.size=Vector2(248,798)
	activity.grill_queue.position=Vector2(1336,51)
	activity.drawer=Panel.new()
	activity.add_child(activity.drawer)
	activity.drawer.size=Vector2(248,600)
	var hud:=preload("res://scripts/floor_hud.gd").new()
	root.add_child(hud)
	hud.add_child(hud.face_name)
	hud.add_child(hud.crew_caption)
	hud.game=self
	hud.size=Vector2(960,540)
	hud.set_process(false)
	hud.picker=Panel.new()
	hud.add_child(hud.picker)
	hud.picker.size=Vector2(534,516)
	assert(Clearance.top(activity,self)==177. and Clearance.top(work.stage,self)==220.)
	for y in [0.,332.,655.]:
		shift_bar.position.y=y
		work._fit_controls()
		activity._fit_station()
		hud._fit_picker()
		for control in [work.left,work.leave,work.slip,work.tools,activity.grill_queue,activity.drawer,hud.picker]:
			_check(control)
		assert(work.leave.get_global_rect().position.y>work.left.get_global_rect().end.y)
		assert(hud.picker.get_global_rect().end.y<540.01)
		assert(work.stage.scale.is_equal_approx(Vector2(.8,.8)))
	assert(Clearance.bottom(activity,self)==647.)
	shift_bar.hide()
	fps_counter.hide()
	work._fit_controls()
	activity._fit_station()
	hud._fit_picker()
	assert(work.left.position.y==65. and work.left.scale==Vector2.ONE)
	assert(activity.grill_queue.position.y==51. and activity.grill_queue.scale==Vector2.ONE)
	assert(hud.picker.position.y==12. and hud.picker.scale==Vector2.ONE)
	work.finished=true
	hud.free()
	print("PASS Workstation clearance with enlarged, repositioned and hidden shift headers, FPS and scaled stages.")
	quit()
