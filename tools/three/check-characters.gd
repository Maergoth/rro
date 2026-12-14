extends SceneTree
## Drive a disposable local account through the same screens and HTTP routes as Play.
const NAMES:=["Elena Vargas","Jonah Park","Maya Reed"]
const DUTIES:=["cook","server","chef"]
const STARTING_CASH:=500_000
var game
var spent:=0
var cars: Array[Dictionary]=[]
var saved: Array=[]
var ids: Array=[]
var reply: Dictionary={}
var failed:=false

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> bool:
	failed=true
	push_error(message)
	quit(1)
	return false

func wait_for(condition: Callable,stage: String) -> bool:
	var until:=Time.get_ticks_msec()+12000
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	if not condition.call():return fail("Roster timeout at "+stage)
	return true

func capture(tag: String) -> void:
	if not "--render" in OS.get_cmdline_user_args():return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var out:=ProjectSettings.globalize_path("res://").path_join("../../run/models/career-"+tag+".png")
	if root.get_texture().get_image().save_png(out)!=OK:fail("Could not save "+tag)

func roster_count(count: int) -> bool:
	reply={}
	game.api.get_json("/v1/characters",func(ok: bool,data: Dictionary,_status: int):reply=data if ok else {"error":true})
	if not await wait_for(func():return not reply.is_empty(),"private roster"):return false
	if reply.get("error") or reply.characters.size()!=count or reply.cashCents!=STARTING_CASH-spent:return fail("Unexpected shared wallet or duplicate character")
	for i in saved.size():
		var person: Dictionary=reply.characters[i]
		if person.id!=ids[i] or person.name!=NAMES[i] or person.roleId!=DUTIES[i] or person.appearance!=saved[i]:return fail("Earlier character changed")
	return true

func open_list() -> bool:
	game.show_title()
	await process_frame
	game.title_screen.play.pressed.emit()
	return await wait_for(func():return is_instance_valid(game.roster) and not game.roster.cards.is_empty(),"list after Play")

func tap(b: Button) -> void:
	# Let deferred layout and screen transitions finish before hit testing.
	await process_frame
	await process_frame
	var center:=b.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=center
	root.push_input(motion,true)
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=center
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)
		await process_frame

func check_garage(i: int) -> bool:
	var garage: Array=game.bootstrap.character.personalUpkeep.items.filter(func(item):return item.kind=="vehicle")
	var car:=cars[i]
	if car.is_empty():
		if not garage.is_empty():return fail("A used bike added a vehicle charge")
	elif garage.size()!=1 or garage.front().id!=car.sku or garage.front().monthlyCents!=car.monthlyCents:
		return fail("Wrong vehicle or monthly cost for "+NAMES[i])
	return true

func create(i: int) -> bool:
	if i>0:
		await tap(game.roster.create)
	if not await wait_for(func():return is_instance_valid(game.current_editor),"new appearance"):return false
	var editor=game.current_editor
	var guide=editor.guide
	if editor.session.character.cashCents!=STARTING_CASH-spent:return fail("New character got a fresh wallet")
	if i>0 and (editor.session.character.name!="" or editor.session.character.styleShop.owned or editor.session.character.appearance.creator):return fail("New character inherited items or appearance")
	editor.choose([1,13,4][i],"head")
	editor.choose([8,16,3][i],"hair")
	editor.choose([5,3,7][i],"tone")
	editor.choose(1 if i==1 else 0,"broad")
	editor.dye(Color(["6f2838","243d5c","315746"][i]),"primary")
	guide.go_to(guide.REVIEW)
	await process_frame
	var field: LineEdit=guide.name_field
	if i==1:
		field.text=NAMES[0].to_lower()
		field.text_changed.emit(field.text)
		guide.forward()
		if not editor.status.text.contains("already"):return fail("Duplicate name accepted")
	field.text=NAMES[i]
	field.text_changed.emit(field.text)
	if i==0:await capture("characters-name")
	guide.forward()
	if not await wait_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.training_view),"stats for "+NAMES[i]):return false
	var train=game.career_view.training_view
	train.role_buttons[DUTIES[i]].pressed.emit()
	train.preset_buttons[0].pressed.emit()
	if train.strengths or train.choices or not train.next.disabled:return fail("Path automatically allocated points")
	for key in train.stat_buttons.keys():train.stat_buttons[key].pressed.emit()
	train.next.pressed.emit()
	if not train.save.disabled:return fail("Skill point already spent")
	train.nodes[train.suggested_skill].pressed.emit()
	train.save.pressed.emit()
	if not await wait_for(func():return is_instance_valid(game.car_picker),"commute"):return false
	var choice=game.car_picker
	if choice.wallet!=STARTING_CASH-spent:return fail("Commute didn't use shared cash")
	var debit:=0
	if i>0:
		if not choice.buy.disabled or choice.choices.any(func(row):return row.priceCents<=choice.wallet):return fail("A second car should exceed the shared wallet")
		cars.append({})
		choice.bike.pressed.emit()
	else:
		var ix: int=choice.choices.find_custom(func(row):return row.priceCents==400_000)
		if ix<0:return fail("No entry-level car at the dealer")
		var car: Dictionary=choice.choices[ix]
		cars.append(car)
		debit=int(car.priceCents)
		choice.buttons[ix].pressed.emit()
		choice.buy.pressed.emit()
	if not await wait_for(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout),"loadout"):return false
	var store=game.current_editor.guide.loadout
	if int(store.shop.wallet.cashCents)!=STARTING_CASH-spent-debit:return fail("Draft commute cost incorrect")
	if i==0:
		if store.section!="gear" or store.controls.has("auction"):return fail("Starting shop must open without auction bids")
		store.controls.Jewelry.pressed.emit()
		store.buttons["earring-pair"].pressed.emit()
		store.current_action.pressed.emit()
		if not await wait_for(func():return not store.busy,"buy accessory"):return false
		if store.section!="bag" or "earring-pair" in store.state.equipped:return fail("A purchase should go into inventory first")
		store.current_action.pressed.emit()
		if not await wait_for(func():return not store.busy,"wear accessory"):return false
		if not "earring-pair" in store.state.equipped:return fail("First character failed to equip an accessory")
		if store.state.carried:return fail("Earrings used a Misc slot")
		debit=STARTING_CASH-store.shop.wallet.cashCents
	if not await roster_count(maxi(1,i)):return false
	if i==0 and reply.characters[0].appearance.creator:return fail("Saved before checkout")
	store.controls.continue_button.pressed.emit()
	if not await wait_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("solo"),"checkout for "+NAMES[i]):return false
	if not check_garage(i):return false
	spent+=debit
	if not await roster_count(i+1):return false
	var created: Dictionary=reply.characters[i]
	if created.name!=NAMES[i] or created.starter or created.roleId!=DUTIES[i] or reply.selectedId!=created.id:return fail("Wrong active character after creation")
	ids.append(created.id)
	saved.append(created.appearance.duplicate(true))
	print("Created ",created.name," as ",created.roleId,". Shared wallet ",reply.cashCents)
	if not await open_list():return false
	if game.roster.selection!=i or game.roster.actor_name.text!=NAMES[i]:return fail("Roster did not resume the latest selection")
	return true

func run() -> void:
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	if "--render" in OS.get_cmdline_user_args():
		preload("res://scripts/video_settings.gd").preset("Ultra")
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size=Vector2i(1600,900)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not await wait_for(func():return is_instance_valid(game.title_screen),"launch"):return
	game.title_screen.play.pressed.emit()
	for i in NAMES.size():
		if not await create(i):return
	await process_frame
	await tap(game.roster.cards[0])
	if game.roster.selection!=0 or game.roster.actor_name.text!=NAMES[0]:fail("Mouse selection failed");return
	game.roster.resume.grab_focus()
	await capture("characters")
	for emblem in game.roster.emblems:
		if emblem.get_child_count()!=1:fail("A roster portrait is missing");return
		if "--render" in OS.get_cmdline_user_args():
			var photo: Image=emblem.get_child(0).texture.get_image()
			if photo==null or photo.get_used_rect().get_area()==0:fail("A roster portrait is blank");return
	await tap(game.roster.resume)
	if not await wait_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("solo"),"switch to first character"):return
	if not await roster_count(3):return
	if not check_garage(0):return
	var first: Dictionary=game.bootstrap.character
	if first.id!=ids[0] or reply.selectedId!=ids[0] or first.appearance!=saved[0] or first.cashCents!=STARTING_CASH-spent or not "earring-pair" in first.styleShop.equipped:
		fail("First character lost their original gear or wallet after switching")
		return
	if not await open_list():return
	await tap(game.roster.create)
	if not await wait_for(func():return is_instance_valid(game.current_editor),"discard draft"):return
	var guide=game.current_editor.guide
	guide.go_to(guide.REVIEW)
	guide.name_field.text="Ava"
	guide.name_field.text_changed.emit("Ava")
	guide.back_to_title.pressed.emit()
	if not guide.leave_dialog.visible:fail("Discard warning missing for name-only edit");return
	guide.leave_dialog.get_ok_button().pressed.emit()
	if not await wait_for(func():return is_instance_valid(game.title_screen),"discard"):return
	if not await roster_count(3):return
	game.free()
	await create_timer(.15).timeout
	print("Roster passed: three characters, one car, two bikes, private gear, wallet, checkout, switching and discard.")
	quit(int(failed))
