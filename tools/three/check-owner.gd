extends SceneTree
class Fixture:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		theme=make_theme()
		api=RroApiClient.new()
		add_child(api)
		api.server_url=OS.get_cmdline_user_args()[0]
		api.session_token=OS.get_environment("RRO_TEST_TOKEN")
		first_character=true
		load_bootstrap()

var screen:=Fixture.new()
var errors:=0
var base:=ProjectSettings.globalize_path("res://").path_join("../../run/models/").simplify_path()
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		errors+=1
		push_error(what)

func screen_editor():
	for node in screen.get_children():
		if node is SubViewportContainer and not node.is_queued_for_deletion():return node.get_child(0).get_child(0)
	return null

func capture(title: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.path_join(title+".png"))

func click_at(site,pos: Vector2,down:=true) -> void:
	var click:=InputEventMouseButton.new()
	click.position=pos
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=down
	site._gui_input(click)

func tap(site,pos: Vector2) -> void:
	click_at(site,pos)
	click_at(site,pos,false)

func frames() -> void:
	for n in 5:await process_frame

func run() -> void:
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	while not screen_editor():await process_frame
	var editor=screen_editor()
	check(editor.shop.wallet.cashCents==450000,"Starting balance")
	editor.choose(11,"head")
	editor.choose(16,"hair")
	editor.choose(1,"broad")
	editor.dye(Color("d09b59"),"hair_secondary")
	editor.set_page(2)
	var shop=editor.shop
	for j in shop.roles.item_count:
		if shop.roles.get_item_metadata(j)=="server":
			shop.roles.select(j)
			shop.select_role(j)
	for j in shop.goods.size():
		if shop.goods[j].id=="server-click-pen":shop.show_item(j)
	shop.buy.pressed.emit()
	while shop.busy:await process_frame
	check(shop.wallet.cashCents<450000 and shop.owned("server-click-pen")==1,"Purchase")
	shop.wear.pressed.emit()
	while shop.busy:await process_frame
	check(editor.bodies[0].rig.has_node("Equip_I016_Spine"),"Missing equipment in creator")
	await capture("online-creator")
	editor.save_look()
	while editor.saving:await process_frame
	check(screen.bootstrap.character.appearance.creator.head==11,"Persist numbered face")
	while screen_editor():await process_frame
	screen.show_supplier()
	var vendor=screen_editor()
	while vendor.pending:await process_frame
	check(vendor.ledger.cash>0,"Restaurant funds")
	vendor.buy.pressed.emit()
	while vendor.pending:await process_frame
	check(vendor.ledger.items.size()==1,"Buy commercial van")
	vendor.task.pressed.emit()
	while vendor.pending:await process_frame
	check(vendor.ledger.order.vehicle=="catering-van-00","Dispatch")
	await capture("online-supply")
	vendor.leave()
	while screen_editor():await process_frame
	screen.open_studio(screen.SUPPLY_PATH,true)
	var garage=screen_editor()
	while garage.pending:await process_frame
	check(garage.matches.size()==12 and garage.ledger.workplaces.size()==1,"Workplace garage")
	for i in garage.matches.size():
		if garage.matches[i].variants[0].key=="riviera-open-speedster-00":
			garage.pick(i)
			garage.select_variant(0)
	check(garage.ledger.items.size()==1 and garage.ledger.items[0].sku=="riviera-open-speedster-00","Personal starter car")
	garage.travel.pressed.emit()
	while garage.pending:await process_frame
	check(garage.task.visible and not garage.task.disabled,"Dispatch ready")
	await capture("online-garage")
	garage.leave()
	while screen_editor():await process_frame
	screen.show_my_restaurant()
	var site=screen.current_site
	while site.plan.is_empty():await process_frame
	await frames()
	site.rebuild_pins()
	var bay=site.pins.filter(func(a):return a.slot=="space" and a.ref==1)[0]
	await capture("online-lot")
	tap(site,bay.point)
	await frames()
	await capture("online-ring")
	check(site.choices.size()==3,"Standard, accessible and remove bay")
	site.action_choice(site.choices[1])
	while site.pending:await process_frame
	check(site.plan.parking[1].space=="accessible-parking-bay-00","Accessible bay marked")
	check(site.iso.parked.has("driver1"),"Commuter parked")
	await frames()
	site.rebuild_pins()
	var edge=site.pins.filter(func(a):return a.slot=="east")[0]
	click_at(site,edge.point)
	click_at(site,edge.point+site.grid_pixel(Vector2.RIGHT)-site.grid_pixel(Vector2.ZERO),false)
	while site.pending:await process_frame
	check(site.plan.width==25 and site.plan.connections.size()==1,"Automatic door")
	await capture("online-sections")
	await frames()
	site.rebuild_pins()
	var anchor=site.pins.filter(func(a):return a.slot=="tabletop")[0]
	tap(site,anchor.point)
	await frames()
	site.action_choice(site.choices[1])
	site.action_choice(site.choices[0])
	while site.pending:await process_frame
	check(site.iso.placed[anchor.ref].has_node("Tabletop"),"Table fitting")
	var bench=site.tray.filter(func(i):return i.id=="waiting-bench")[0]
	site.begin_drag({"slot":"outdoor","sku":bench.variants[0].key,"ref":""},false)
	site.refresh_drag(site.at(Vector3(1,0,14)))
	check(not site.ok,"Marked parking excludes benches")
	site.refresh_drag(site.at(Vector3(14,0,10)))
	check(site.ok,"Free bench placement")
	await capture("online-ghost")
	site.finish_drag()
	while site.pending:await process_frame
	check(site.plan.outside.size()==1,"Position persisted")
	await capture("online-table")
	screen.open_studio(screen.SUPPLY_PATH,true)
	garage=screen_editor()
	while garage.pending:await process_frame
	check(garage.variation==0 and garage.chosen.variants[0].key=="riviera-open-speedster-00","Restore selected car")
	garage.task.pressed.emit()
	while garage.pending:await process_frame
	check(garage.ledger.order.vehicle=="riviera-open-speedster-00","Send personal vehicle")
	screen.free()
	# Allow the headless mixer to release its final audio buffers before shutdown.
	await create_timer(.15).timeout
	print("Verified owner session, errors ",errors)
	quit(int(errors>0))
