extends SceneTree
## Drive the real Cook controls with mouse events. The only available steaks
## are the ones this worker slices during the test.
const EXPECTED := [-12,12,0,6,-6]
class Fixture:
	extends "res://scripts/main.gd"
	func start_client() -> void:
		api.get_json("/v1/bootstrap",func(ok: bool,data: Dictionary,_code: int):
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"employee","cook"))

var screen=Fixture.new()
var portion_receipt: Dictionary={}
var pan_receipt: Dictionary={}
var task_id: String
var progress: String

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Portion fixture failed during %s — %s"%[progress,reason])
	quit(1)

func expect(condition: Callable,step: String) -> bool:
	progress=step
	var until:=Time.get_ticks_msec()+6000
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	if condition.call():return true
	fail("Timed out")
	return false

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join("career-portion-"+key+".png"))!=OK:
		fail("Could not save "+key)

func motion(start: Vector2,end: Vector2,held: bool) -> void:
	var event:=InputEventMouseMotion.new()
	event.position=end
	event.global_position=event.position
	event.relative=end-start
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event,true)

func press(local: Vector2,down: bool) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=local
	event.global_position=event.position
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed=down
	root.push_input(event,true)

func click(control: Control) -> void:
	await process_frame
	var center:=control.get_global_rect().get_center()
	motion(center,center,false)
	press(center,true)
	await process_frame
	press(center,false)
	await process_frame

func swipe(surface: Control,normalized_x: int,up: bool) -> void:
	var start:=surface.get_global_rect().position+Vector2(60+normalized_x*.90,340 if up else 60)
	var end:=start+Vector2(0,-280 if up else 280)
	motion(start,start,false)
	press(start,true)
	var last:=start
	for n in range(1,15):
		var pos:=start.lerp(end,n/14.)
		motion(last,pos,true)
		last=pos
		await process_frame
	press(end,false)
	await process_frame

func uncut() -> int:
	var total:=0
	for lot in screen.latest_snapshot.get("wholeStock",[]):
		if lot.protein=="steak":total+=int(lot.units)
	return total

func cut_vegetable(view,guide: int) -> void:
	var points: Array=view._game.sequence
	var a: Vector2=view.get_global_transform()*view.unpack_point(points[guide*2])
	var b: Vector2=view.get_global_transform()*view.unpack_point(points[guide*2+1])
	motion(a,a,false)
	press(a,true)
	for i in range(1,11):
		motion(a.lerp(b,(i-1)/10.),a.lerp(b,i/10.),true)
		await process_frame
	press(b,false)
	await process_frame

func steaks() -> Dictionary:
	var stock:={}
	for lot in screen.latest_snapshot.get("proteinDrawer",[]):
		if lot.protein=="steak":stock[int(lot.thickness)]=int(lot.portions)
	return stock

func grill_ticket() -> Button:
	for row in screen.current_task_panel.queue_box.get_children():
		if row is Button and row.get_meta("ticket","")==task_id and row.is_visible_in_tree():return row
	return null

func received(_id: String,result: Dictionary) -> void:
	if result.has("thicknesses"):portion_receipt=result
	if result.get("panActive") and result.get("taskId")==task_id:pan_receipt=result

func run() -> void:
	progress="joining the kitchen"
	# Render at the authored resolution even on a smaller Windows desktop.
	# root.push_input receives local viewport coordinates at the same scale.
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	task_id=OS.get_cmdline_user_args()[1]
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	screen.realtime.command_rejected.connect(func(_id,message):fail(message))
	screen.realtime.command_acknowledged.connect(received)
	if not await expect(func():return screen.realtime.authenticated and is_instance_valid(screen.current_task_panel) and uncut()>0,"initial inventory"):return
	await shot("shift")
	var before:=uncut()
	if not steaks().is_empty():fail("The test kitchen must begin without ready steaks");return
	await click(screen.portion_button)
	if not await expect(func():return is_instance_valid(screen.portion_board),"opening the prep board"):return
	var board=screen.portion_board
	await click(board.veg_tab)
	var pantry=board.pantry
	await click(pantry.tiles.tomato)
	if not pantry.visible or pantry.selected!="tomato":
		fail("Select tomatoes on the ingredients tab")
		return
	for i in 3:
		await cut_vegetable(pantry.board,i)
		if i==0:await shot("ingredients")
	if not await expect(func():return pantry.receipt and pantry.lots.tomato.portions==5,"filling the tomato tray"):return
	if pantry.receipt.dutyBonus!=1 or pantry.receipt.personalXp!=11 or pantry.lots.tomato.whole!=3:
		fail("Matching work should earn 10% more character XP and use one pack")
		return
	await shot("prepared")
	await click(board.meat_tab)
	await click(board.choices.steak)
	await click(board.surface)
	if board.cuts.size()!=0 or not portion_receipt.is_empty():
		fail("Clicking without a swipe must leave the strip loin intact")
		return
	var positions:=[176,400,600,812]
	for i in positions.size():
		progress="swipe %d"%(i+1)
		await swipe(board.surface,positions[i],i%2==1)
		if i<3 and (board.cuts.size()!=i+1 or uncut()!=before or not steaks().is_empty()):
			fail("Each complete pass should add one cut without consuming the package early")
			return
		if i==0:await shot("board")
	if not await expect(func():return board.result.has("thicknesses") and not portion_receipt.is_empty() and uncut()==before-1 and steaks().size()==5,"server receipt and updated inventory"):return
	var number:=func(value):return int(value)
	if board.result.runId!=portion_receipt.runId or board.result.thicknesses.map(number)!=EXPECTED or portion_receipt.thicknesses.map(number)!=EXPECTED:
		fail("The board must use the server's five thicknesses")
		return
	for width in EXPECTED:
		if steaks().get(width)!=1:fail("Expected one portion in each bin");return
	await shot("result")
	await click(board.again)
	if board.cuts or board.result or board.surface.protein!="steak":
		fail("Next cut must start a clean board")
		return
	await click(board.choices.medallion)
	await swipe(board.surface,200,true)
	if board.cuts.size()!=1 or board.surface.protein!="medallion":
		fail("The next package must support a fresh swipe")
		return
	await click(board.close_button)
	if not await expect(func():return not is_instance_valid(screen.portion_board) and is_instance_valid(grill_ticket()),"returning to the queue"):return
	if is_instance_valid(screen.activity_window):fail("Prep must not start the next job");return
	await click(grill_ticket())
	var panel=screen.current_task_panel
	if not await expect(func():return is_instance_valid(panel.begin) and panel.begin.is_visible_in_tree() and not panel.begin.disabled,"previewing the steak"):return
	await click(panel.begin)
	if not await expect(func():return is_instance_valid(screen.activity_window) and screen.activity_window.received and not screen.activity_window.waiting,"claiming the steak"):return
	var round_view=screen.activity_window
	var drawer=round_view.drawer
	await click(drawer.bins.steak[-12])
	if drawer.chosen!=-12 or round_view.pan_active or steaks().size()!=5:
		fail("Picking the thinner steak should only preview it")
		return
	await shot("drawer")
	await click(round_view.workspace.buttons[0])
	if not await expect(func():return not pan_receipt.is_empty() and round_view.pan_active and not round_view.waiting and steaks().size()==4,"starting a thin steak"):return
	if pan_receipt.portion.thicknessPct!=-12 or steaks().has(-12) or uncut()!=before-1:
		fail("Starting the grill consumed the wrong stock")
		return
	print("Verified portioning from swipe to grill")
	screen.free()
	await create_timer(.4).timeout
	quit()
