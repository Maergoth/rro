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

func run() -> void:
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	while not screen_editor():await process_frame
	var editor=screen_editor()
	check(editor.shop.wallet.cashCents==3500000,"Starting balance")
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
	check(shop.wallet.cashCents<3500000 and shop.owned("server-click-pen")==1,"Purchase")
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
	screen.free()
	await process_frame
	print("Verified owner session, errors ",errors)
	quit(int(errors>0))
