extends SceneTree
## Exercise rivalry purchases and repeated regular orders in isolated live visits.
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
		api.get_json("/v1/bootstrap",func(ok: bool,data: Dictionary,_code: int) -> void:
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"guest",""))

var screen := Fixture.new()
var stage := "joining the visiting table"
var receipt: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Guest fixture failed while "+stage+" — "+reason)
	quit(1)

func pick(picker: OptionButton,index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:
		fail("Could not save "+file)

func select_button(button: Button) -> void:
	button.button_pressed=true
	button.pressed.emit()

func signal_server(step: String) -> void:
	var marker:=FileAccess.open(OS.get_environment("RRO_GUEST_MARKER")+"."+step,FileAccess.WRITE)
	if not marker:
		fail("Could not advance service")
		return
	marker.close()

func regular_orders(panel, cash_before: int) -> void:
	stage="checking ordinary orders at a challenge-restricted restaurant"
	if not screen.guest_restriction or not panel.send_order.disabled:
		fail("Ordering should be visible but closed until greeting")
		return
	select_button(panel.challenge_tab)
	if is_instance_valid(panel.purchase):
		fail("This guest cannot challenge their own workplace")
		return
	select_button(panel.more_tab)
	signal_server("greet")
	while panel.send_order.disabled:await process_frame
	if panel.dishes.special.is_visible_in_tree() or not panel.dishes.tasting.is_visible_in_tree() or not panel.units.visible:
		fail("Menu must show only available dishes and offered quantities")
		return
	var costs:=[5000,800,2500]
	for i in costs.size():
		stage="checking regular order "+str(i+1)
		var main:="house" if i==1 else "tasting"
		var quantity:=2 if i==0 else 1
		select_button(panel.dishes[main])
		select_button(panel.pair_order if quantity==2 else panel.single)
		var amount:=int(costs[i])
		if panel.send_order.disabled or not panel.send_order.text.contains("$%.2f"%(amount/100.)):
			fail("Incorrect regular order total")
			return
		if i==0:await capture("career-reorder.png")
		receipt={}
		panel.send_order.pressed.emit()
		var command: String=panel.pending
		panel.send_order.pressed.emit()
		if command=="" or panel.pending!=command:
			fail("Regular order did not guard duplicate clicks")
			return
		while receipt.is_empty() or panel.pending!="" or panel.current.is_empty():await process_frame
		cash_before-=amount
		if receipt.costCents!=amount or not screen.wallet_label.text.contains("$%.2f"%(cash_before/100.)):
			fail("Wrong regular order debit")
			return
		if panel.current.quantity!=quantity or panel.current.main!=main or panel.current.stage!="call":
			fail("The menu selection did not match the live order")
			return
		if panel.send_order.is_visible_in_tree() or not panel.send_order.disabled or not panel.timer.is_visible_in_tree():
			fail("A second order is possible before delivery")
			return
		if i==0:
			var time_text: String=panel.timer.text
			await create_timer(1.15).timeout
			if panel.timer.text==time_text:
				fail("Call countdown did not advance")
				return
			await capture("career-reorder-wait.png")
		signal_server("answer"+str(i))
		while not panel.current.answeredAt:await process_frame
		if panel.current.stage=="call" or not panel.timer.text.contains("Answered") or panel.remaining!=2:
			fail("Waiting time did not stop on answer or a challenge was consumed")
			return
		signal_server("deliver"+str(i))
		while not panel.current.is_empty() or panel.send_order.disabled:await process_frame
	signal_server("check")
	while not panel.send_order.disabled:await process_frame
	if panel.may_order:
		fail("Ordering remained open during payment")
		return
	signal_server("finish")
	await review_result(panel)

func run() -> void:
	create_timer(25.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	screen.realtime.command_acknowledged.connect(func(_id: String,result: Dictionary):
		if result.has("costCents"):receipt=result)
	while not is_instance_valid(screen.guest_orders) or not screen.realtime.authenticated:await process_frame
	var panel=screen.guest_orders
	var cash_before:=int(screen.bootstrap.character.cashCents)
	if screen.duty_clock().contains("<null>"):
		fail("Guest clock shows a null role")
		return
	if not panel.more.is_visible_in_tree() or panel.challenges.is_visible_in_tree():
		fail("Guests should land on regular ordering")
		return
	if OS.get_cmdline_user_args()[2]=="regular":
		await regular_orders(panel,cash_before)
		return
	select_button(panel.challenge_tab)
	if screen.presence_kind!="guest" or screen.guest_restriction or not is_instance_valid(panel.target):
		fail("Guest requests unavailable "+screen.guest_restriction)
		return
	stage="quoting an expert tasting menu"
	var task_id:=OS.get_cmdline_user_args()[1]
	var count:=int(OS.get_cmdline_user_args()[2])
	var total:=6000*count
	var price:="$%.2f"%(total/100.)
	var target_index: int=-1
	for i in panel.target.item_count:
		if panel.target.get_item_metadata(i)==task_id:target_index=i
	if target_index<=0:
		fail("The party's arrival ticket is missing")
		return
	pick(panel.request,4)
	pick(panel.intensity,2)
	pick(panel.target,target_index)
	if panel.purchase.disabled or not panel.purchase.text.contains("$60.00") or not panel.preview.text.contains("3.50"):
		fail("Incorrect cost or time preview")
		return
	if panel.portions.visible:
		fail("An existing ticket cannot be doubled")
		return
	if count==1:await capture("career-guest.png")
	stage="waiting for the employee to claim the selected ticket"
	var marker:=FileAccess.open(OS.get_environment("RRO_GUEST_MARKER"),FileAccess.WRITE)
	if not marker:
		fail("Could not signal the employee")
		return
	marker.close()
	while panel.target.selected==target_index:await process_frame
	if panel.target.selected!=-1 or not panel.purchase.disabled:
		fail("The ticket changed without requiring a new selection")
		return
	panel.purchase.pressed.emit()
	if panel.pending!="":
		fail("A stale selection caused a purchase")
		return
	stage="confirming another refresh cannot silently select a different purchase"
	marker=FileAccess.open(OS.get_environment("RRO_GUEST_MARKER")+".reselect",FileAccess.WRITE)
	if not marker:
		fail("Could not request a second refresh")
		return
	marker.close()
	while panel.target.item_count<2:await process_frame
	if panel.target.selected!=-1 or not panel.purchase.disabled:
		fail("The ticket's return silently enabled a different purchase")
		return
	stage="buying a new tasting request"
	pick(panel.target,0)
	if panel.purchase.disabled or not panel.purchase.text.contains("$60.00"):
		fail("No option to buy a separate request")
		return
	if panel.portions.is_visible_in_tree()!=(count==2):
		fail("The quantity controls must respect the restaurant menu")
		return
	if count==2:
		stage="checking two independent tickets and their combined price"
		pick(panel.request,1)
		panel.two.button_pressed=true
		panel.two.pressed.emit()
		if panel.purchase.disabled or not panel.purchase.text.contains("$38.00"):
			fail("Two $8 chef’s specials should cost $38 at expert difficulty")
			return
		pick(panel.request,2)
		if not panel.purchase.disabled or not panel.two.button_pressed:
			fail("An ineligible request became a single purchase")
			return
		pick(panel.request,4)
		pick(panel.target,1)
		if not panel.purchase.disabled or not panel.two.button_pressed:
			fail("A pair switched to a targeted purchase")
			return
		panel.purchase.pressed.emit()
		if panel.pending!="":
			fail("An ineligible pair was sent")
			return
		pick(panel.target,0)
		if panel.purchase.disabled or not panel.purchase.text.contains(price) or not panel.preview.text.contains("$60.00"):
			fail("Pair must show its combined price and unit cost")
			return
		await capture("career-pair.png")
	panel.purchase.pressed.emit()
	var command_id: String=panel.pending
	panel.purchase.pressed.emit()
	if command_id=="" or panel.pending!=command_id or not panel.purchase.disabled:
		fail("Duplicate purchase was possible")
		return
	while receipt.is_empty() or panel.pending!="":await process_frame
	if receipt.costCents!=total or receipt.intensity!="expert" or receipt.challenge!="tasting-menu" or receipt.targetMode!="created-task":
		fail("Unexpected receipt")
		return
	if receipt.taskIds.size()!=count or (count==2 and receipt.taskIds[0]==receipt.taskIds[1]):
		fail("Each request must get a distinct service ticket")
		return
	if panel.remaining!=2-count or not panel.purchase.disabled or not panel.notice.text.contains(price):
		fail("Missing receipt or cooldown")
		return
	if not screen.wallet_label.text.contains("$%.2f"%((cash_before-total)/100.)):
		fail("The displayed wallet did not deduct the request cost")
		return
	signal_server("paid")
	await review_result(panel)

func review_result(panel) -> void:
	stage="checking the final read-only guest review"
	while not panel.visit_done:await process_frame
	await process_frame
	var posted: Dictionary={}
	for review in screen.latest_snapshot.visitorReviews:
		if review.partyId==panel.party_id:posted=review
	if posted.is_empty() or panel.send_order.is_visible_in_tree() or (is_instance_valid(panel.purchase) and panel.purchase.is_visible_in_tree()):
		fail("No final review or the purchase controls remain visible")
		return
	var visible_lines: Array=[]
	for control in panel.get_children():
		if not control.is_visible_in_tree():continue
		if not control is Label:
			fail("Review must be read-only")
			return
		visible_lines.append(control.text)
	if not ("%.1f / 5"%posted.rating) in visible_lines or not posted.summary in visible_lines:
		fail("The displayed review must match the server's rating and summary")
		return
	print("Verified guest order")
	quit(0)
