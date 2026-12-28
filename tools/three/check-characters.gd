extends SceneTree
## Drive a disposable local account through the same screens and HTTP routes as Play.
const NAMES:=["Elena Vargas","Jonah Park","Maya Reed"]
const DUTIES:=["cook","server","chef"]
const STARTING_CASH:=500_000
const ADDITIONAL_FEE:=100_000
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

func wait_for(condition: Callable,stage: String,timeout:=12000) -> bool:
	var until:=Time.get_ticks_msec()+timeout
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
	if not await wait_for(func():return not reply.is_empty(),"account roster"):return false
	if reply.get("error") or reply.characters.size()!=count or reply.cashCents!=reply.sharedCents:return fail("Unexpected shared wallet or duplicate character")
	if int(reply.cashCents)!=STARTING_CASH-spent:return fail("Checkout lost or created money")
	for person in reply.characters:
		if person.sharedCents!=reply.cashCents or person.cashCents!=reply.cashCents:return fail("Character cannot spend the full shared balance")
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

func escape() -> void:
	await process_frame
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ESCAPE
		key.pressed=down
		root.push_input(key,true)
		await process_frame

func check_garage(i: int) -> bool:
	var garage: Array=game.bootstrap.character.personalUpkeep.items.filter(func(item):return item.kind=="vehicle")
	var car:=cars[i]
	if car.is_empty():
		if not garage.is_empty():return fail("A used bike added a vehicle charge")
	elif garage.size()!=1 or garage.front().id!=car.sku or garage.front().monthlyCents!=car.monthlyCents:
		return fail("Wrong vehicle or monthly cost for "+NAMES[i])
	return true


func city_ready() -> bool:
	return is_instance_valid(game.city) and not game.city.pending and game.city.connected

func at_home(i:int) -> bool:
	if not await wait_for(city_ready,"enter neighbourhood for "+NAMES[i],45000):return false
	var city=game.city
	if game.bootstrap.character.id!=ids[i] or city.owned.id!=game.bootstrap.housing.parcel.id or city.builder:
		return fail("Wrong home or mode for "+NAMES[i])
	if not city.homes.any(func(h):return h.mine and not h.canBuild and h.ownerId==ids[i]):return fail("Wrong family or tenant permissions")
	if game.directory_view or game.car_context:return fail("Trip menu opened before boarding")
	return true

func create(i: int) -> bool:
	if i>0:
		await tap(game.roster.create)
	if not await wait_for(func():return is_instance_valid(game.current_editor),"new appearance"):return false
	var editor=game.current_editor
	var guide=editor.guide
	var fee:=0 if i==0 else ADDITIONAL_FEE
	var budget:=STARTING_CASH if i==0 else int(reply.sharedCents)-fee
	if guide.checkout.fee!=fee or editor.session.character.cashCents!=budget:return fail("Wrong creation fee or draft budget")
	if i>0 and (editor.session.character.name!="" or editor.session.character.styleShop.owned or editor.session.character.appearance.creator):return fail("New character inherited items or appearance")
	editor.choose([1,13,4][i],"head")
	editor.choose([8,16,3][i],"hair")
	editor.choose([5,3,7][i],"tone")
	editor.choose(1 if i==1 else 0,"broad")
	editor.dye(Color(["6f2838","243d5c","315746"][i]),"primary")
	guide.go_to(guide.REVIEW)
	await process_frame
	if not guide.hint.text.contains(editor.shop.money(budget)) or guide.hint.text.contains("Creation fee")!=(fee>0):return fail("Incorrect budget or fee on appearance review")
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
	if i==1:
		await tap(game.career_view.controls.title)
		var prompt=game.character_draft.leaving
		if not is_instance_valid(prompt) or not prompt.visible:return fail("Missing training discard prompt")
		await tap(prompt.cancel_button)
		if not is_instance_valid(train) or is_instance_valid(game.character_draft.leaving):return fail("Cancel did not return to training")
	train.role_buttons[DUTIES[i]].pressed.emit()
	train.preset_buttons[0].pressed.emit()
	if train.strengths or train.choices or not train.next.disabled:return fail("Path automatically allocated points")
	for key in train.stat_buttons.keys():train.stat_buttons[key].pressed.emit()
	train.next.pressed.emit()
	if not train.save.disabled:return fail("Skill point already spent")
	train.nodes[train.suggested_skill].pressed.emit()
	train.device_button.pressed.emit()
	if train.page!="devices" or train.picker.cards.size()!=4:return fail("Missing starter device options")
	train.picker.cards.tide.pressed.emit()
	if train.page!="skills" or train.device_id!="tide":return fail("Device selection didn't return to training")
	if i==0:
		train.device_button.pressed.emit()
		train.picker.confirm.pressed.emit()
		if train.device_id!="basic" or train.device_offer().price!=0:return fail("Could not return to the free phone")
	else:
		var charge:=int(train.device_offer().price)
		if charge!=19502:return fail("Starter phone price did not follow Charisma")
		budget-=charge
		spent+=charge
	train.save.pressed.emit()
	if not await wait_for(func():return is_instance_valid(game.car_picker) and game.car_picker.street!=null,"commute"):return false
	var b=game.car_picker.street
	var d=b.dealer
	if not d.first_visit or d.menu_open() or d.ledger.cash!=budget or d.offers.size()!=6:return fail("Wrong first-visit lot, offers or cash")
	if d.offer(0).priceCents!=40_000 or d.offer(1).priceCents!=50_000:return fail("Expected the budget cars in A1 and A2")
	if game.bootstrap.character.training.starter or game.bootstrap.character.styleShop.pending:return fail("Character should already be saved")
	if game.bootstrap.character.phoneModel!=("tide" if i else "basic"):return fail("Starter device missing from character")
	spent+=fee
	if not await roster_count(i+1):return false
	# All three take the free bike so the account can afford a full roster.
	cars.append({})
	d.browse()
	if i==0:await capture("characters-lot")
	d.sheet.buttons.bike.pressed.emit()
	d.sheet.buttons.take.pressed.emit()
	if not await wait_for(func():return d.offers.is_empty(),"collect bike"):return false
	b.position_2d=b.exit_point()
	b.nearest()
	b.interact()
	if not await wait_for(func():return is_instance_valid(game.home_picker),"starting home"):return false
	var homes=game.home_picker
	if homes.cash!=budget or len(homes.controls)!=5:return fail("Unexpected housing budget or choices")
	if i==0:await capture("housing-options")
	homes.controls.rent.pressed.emit()
	if not await wait_for(func():return not homes.rows.is_empty(),"rent listings"):return false
	if not homes.listings.any(func(h):return h.id=="studio") or homes.listings.any(func(h):return h.id=="plot"):return fail("Rental filter")
	if i==0:await capture("housing-map")
	if i!=1:
		await escape()
		if not is_instance_valid(homes) or homes.mode!="":return fail("Escape skipped the home options")
		homes.controls.family.pressed.emit()
		if not await wait_for(func():return not homes.rows.is_empty(),"family listings"):return false
	var region_id:String=homes.region.id
	var item:Dictionary=homes.listings.filter(func(h):return h.id==("studio" if i==1 else "house")).front()
	homes.controls.search.text=item.address
	homes.controls.search.text_changed.emit(item.address)
	homes.rows[item.parcel.id].pressed.emit()
	if homes.controls.confirm.disabled or homes.selected.parcel.id!=item.parcel.id:return fail("Location never selected")
	homes.controls.confirm.pressed.emit()
	if not await wait_for(city_ready,"chosen address",45000):return false
	if game.bootstrap.character.cashCents!=budget:return fail("Charged before signing")
	if i==1:
		if game.bootstrap.housing or game.city.nearest_sign().id!=item.parcel.id:return fail("Wrong rental viewing")
		game.city.interact()
		if not await wait_for(func():return game.directory_view and game.directory_view.market and not game.directory_view.market.loading,"rental sign"):return false
		var market=game.directory_view.market
		if market.parcel.id!=item.parcel.id:return fail("Rental sign changed address")
		market.controls.rent.pressed.emit()
		market.controls.confirm.pressed.emit()
		if not await wait_for(func():return not game.directory_view and game.city.owned and game.bootstrap.housing!=null,"physical lease"):return false
		budget-=int(item.rentCents)
		spent+=int(item.rentCents)
	if game.city.owned.id!=item.parcel.id:return fail("Wrong first address")
	if game.bootstrap.character.cashCents!=budget:return fail("Unexpected address charge")
	if not check_garage(i):return false
	if game.bootstrap.character.homeRegionId!=region_id or game.bootstrap.housing.tenure!=("rent" if i==1 else "family"):
		return fail("Wrong starting home or region")
	if not await roster_count(i+1):return false
	var created: Dictionary=reply.characters[i]
	if created.name!=NAMES[i] or created.starter or created.roleId!=DUTIES[i] or reply.selectedId!=created.id:return fail("Wrong active character after creation")
	ids.append(created.id)
	saved.append(created.appearance.duplicate(true))
	print("Created ",created.name," as ",created.roleId,". Shared wallet ",reply.cashCents)
	if not await at_home(i):return false
	if not await open_list():return false
	if game.roster.notice.text!="Cost: $1000":return fail("Missing additional character cost")
	if game.roster.selection!=i or game.roster.actor_name.text!=NAMES[i]:return fail("Roster did not resume the latest selection")
	return true

func discard_new() -> bool:
	await tap(game.roster.create)
	if not await wait_for(func():return is_instance_valid(game.current_editor),"discard draft"):return false
	var guide=game.current_editor.guide
	guide.go_to(guide.REVIEW)
	guide.name_field.text="Ava"
	guide.name_field.text_changed.emit("Ava")
	await tap(guide.back_to_title)
	if not guide.leave_dialog.visible:return fail("Discard warning missing for name-only edit")
	await capture("discard-edits")
	await tap(guide.shuffle_button if guide.shuffle_button.visible else guide.back_to_title)
	if not guide.leave_dialog.visible:return fail("A background click closed the warning")
	await tap(guide.leave_dialog.cancel_button)
	if guide.leave_dialog.visible or guide.name_field.text!="Ava":return fail("Cancel lost the name or left the dialog open")
	await tap(guide.back_to_title)
	await escape()
	if guide.leave_dialog.visible or guide.step!=guide.REVIEW:return fail("Escape left the review step")
	await tap(guide.back_to_title)
	await tap(guide.leave_dialog.close_button)
	if guide.leave_dialog.visible or guide.name_field.text!="Ava":return fail("Close lost the name or left the dialog open")
	await tap(guide.back_to_title)
	await tap(guide.leave_dialog.discard_button)
	if not await wait_for(func():return is_instance_valid(game.title_screen),"discard"):return false
	if not await roster_count(2):return false
	return await open_list()

func sign_in(create_account:bool,old_server:=false)->bool:
	if not await wait_for(func():return is_instance_valid(game.status_label),"sign-in form"):return false
	var form=game.status_label.get_parent()
	var fields:={}
	for widget in form.get_children():
		if widget is LineEdit:fields[widget.placeholder_text]=widget
	if fields.size()!=5:return fail("Unexpected account fields")
	var original:String=game.api.server_url
	if old_server:game.api.server_url=OS.get_environment("RRO_TEST_OLD_URL")
	fields["New username" if create_account else "Username or email"].text="RiverCrew"
	if create_account:fields.Email.text="river@example.invalid"
	var secret:LineEdit=fields["Password (6+ characters)" if create_account else "Password"]
	secret.text="Isolated-test-2026"
	secret.text_submitted.emit(secret.text)
	if not secret.text.is_empty():return fail("Password left in the form")
	if old_server:
		if not await wait_for(func():return game.status_label.text.contains("update and restart"),"legacy server message"):return false
		game.api.server_url=original
		return true
	return await wait_for(func():return not game.api.session_token.is_empty(),"account accepted")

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
	var accounts:=OS.has_environment("RRO_TEST_OLD_URL") and "--accounts" in OS.get_cmdline_user_args()
	if accounts:
		if not await sign_in(true,true) or not await sign_in(true):return
		if not await wait_for(func():return is_instance_valid(game.current_editor),"first creator"):return
		game.api.session_token=""
		game.show_login()
		if not await sign_in(false):return
		if not await wait_for(func():return is_instance_valid(game.current_editor),"unfinished character"):return
	for i in NAMES.size():
		if not await create(i):return
		if accounts and i==0:
			game.api.session_token=""
			game.show_login()
			if not await sign_in(false):return
			if not await wait_for(func():return is_instance_valid(game.roster) and game.roster.cards.size()==1,"returning character list"):return
			print("Account flow passed. Legacy response, sign-up, unfinished creator and completed roster.")
		if i==1 and not await discard_new():return
	if game.roster.create.disabled or reply.cashCents<ADDITIONAL_FEE:fail("Remaining shared cash should cover another character");return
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
	if not await at_home(0):return
	if not await roster_count(3):return
	if not check_garage(0):return
	var first: Dictionary=game.bootstrap.character
	if first.id!=ids[0] or reply.selectedId!=ids[0] or first.appearance!=saved[0] or first.cashCents!=reply.characters[0].cashCents or first.styleShop.pending:
		fail("First character lost their original gear or wallet after switching")
		return
	game.free()
	await create_timer(.15).timeout
	print("Roster passed for one free and two paid characters, Motor Row offers, bikes, shared wallet, first and returning homes, switching and discard.")
	quit(int(failed))
