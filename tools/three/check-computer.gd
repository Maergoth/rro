extends SceneTree
const Office=preload("res://scripts/company_computer.gd")

class DeskHost:
	extends Control
	var api:=preload("res://scripts/api_client.gd").new()
	var current_restaurant_id:=OS.get_environment("RRO_OFFICE_HOUSE")
	var bootstrap:={"career":{"aprBps":575}}
	var current_floor
	var current_site
	var career_view
	var travel
	const SUPPLY_PATH="res://runtime3d/supplier.gd"
	var activity_window
	var menu_window
	var opened_notes:=false
	func open_notes() -> void:opened_notes=true

class PhoneHost:
	extends Control
	var game
	var phone:=self
	var page:=self
	var busy:=false
	var notice:=Label.new()
	var destination:Dictionary={}
	func refresh() -> void:pass
	func navigate_restaurant(venue:Dictionary) -> void:destination=venue

var game:=DeskHost.new()
var pc

func _initialize() -> void:
	run.call_deferred()

func idle() -> void:
	await process_frame
	while pc.busy:await process_frame
	await process_frame
	print("Office   ",pc.page,"   ",pc.status.text)

func press(label:String) -> void:
	for b in pc.frame.find_children("*","Button",true,false):
		if b.text==label and not b.disabled:
			b.pressed.emit()
			return
	push_error("Missing button "+label)
	quit(1)

func test_logo() -> void:
	var editor=pc.logo_editor
	for label in editor.find_children("*","Label",true,false):
		assert(label.get_line_height()<=label.size.y+1)
	assert(editor.save.disabled and editor.layers.size()>1)
	var count:int=editor.layers.size()
	for shape in editor.Logo.SHAPES:
		var outline:PackedVector2Array=editor.board.polygon(editor.Logo.layer(shape,"112233",50,50,100,4,315))
		assert(Geometry2D.triangulate_polygon(outline).size()==(outline.size()-2)*3)
	editor.get_node("AddStar").pressed.emit()
	editor.hex.text="E3A041"
	editor.hex.text_changed.emit(editor.hex.text)
	assert(editor.layers.back().shape=="star" and editor.layers.back().color=="e3a041")
	assert(editor.layers.size()==count+1 and editor.preview.layers==editor.layers)
	var down:=InputEventMouseButton.new()
	down.position=Vector2(180,180)
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	editor.board.gui_input.emit(down)
	var motion:=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	for i in 4:
		motion.position=Vector2(180+i*12,180+i*24)
		editor.board.gui_input.emit(motion)
	down.pressed=false
	editor.board.gui_input.emit(down)
	assert(editor.layers.back().x==60 and editor.layers.back().y==70)
	press("Undo")
	assert(editor.layers.back().x==50 and editor.layers.back().y==50)
	press("Redo")
	editor.controls.angle.bar.value=78
	editor.controls.width.bar.value=73
	editor.controls.height.bar.value=48
	press("Lower")
	assert(editor.layers[count-1].angle==78 and editor.index==count-1)
	press("Raise")
	press("Duplicate")
	assert(editor.index==count+1)
	press("Delete")
	assert(editor.layers.back().width==73 and editor.layers.back().height==48)
	press("Reset")
	assert(editor.save.disabled and editor.layers.size()==count)
	press("Undo")
	press("Back")
	assert(game.menu_window==pc and not editor.save.disabled and pc.status.text.contains("discard"))
	var design:Array=editor.layers.duplicate(true)
	press("Save logo")
	press("Back")
	await idle()
	assert(pc.state.logo.revision==1 and pc.logo_editor.save.disabled and pc.logo_editor.layers==design)
	press("Refresh")
	await idle()
	assert(pc.logo_editor.layers==design)
	for i in 12:pc.logo_editor._add("heart")
	assert(pc.logo_editor.layers.size()==12 and pc.logo_editor.copy.disabled)
	for i in 12:pc.logo_editor._remove()
	assert(pc.logo_editor.layers.size()==1 and pc.logo_editor.remove.disabled)
	press("Refresh")
	assert(pc.status.text.contains("discard") and not pc.busy)
	press("Refresh")
	await idle()
	assert(pc.logo_editor.layers==design)
	await test_food(pc.state.logo.layers)

func test_food(design:Array) -> void:
	game.bootstrap.character={"id":OS.get_environment("RRO_FOOD_CHARACTER"),"homeRegionId":OS.get_environment("RRO_FOOD_REGION")}
	var host:=PhoneHost.new()
	host.game=game
	root.add_child(host)
	host.add_child(host.notice)
	var food:=preload("res://scripts/phone_food.gd").new()
	host.add_child(food)
	food.size=Vector2(732,1072)
	food.setup(host)
	while food.pending:await process_frame
	assert(food.loaded and food.venues.size()>1 and not food.shortcuts.get_child(0) is Button)
	var venue:Dictionary=food.venues.filter(func(v):return v.id==game.current_restaurant_id)[0]
	assert(venue.logo==design and not venue.favorite)
	food.search.text=venue.name
	food.search.text_changed.emit(food.search.text)
	var pin:Button=food.rows.get_child(1)
	assert(pin.tooltip_text.contains(venue.name))
	pin.pressed.emit()
	while food.pending:await process_frame
	assert(venue.favorite and food.shortcuts.get_child_count()==1)
	food.refresh.pressed.emit()
	while food.pending:await process_frame
	for dimensions in [Vector2(520,720),Vector2(1280,524),Vector2(732,1072)]:
		food.size=dimensions
		await process_frame
		for label in food.find_children("*","Label",true,false):
			assert(label.get_line_height()<=label.size.y+1)
		assert(food.refresh.get_rect().end.x<=dimensions.x and food.scroll.get_rect().end.y<=dimensions.y)
		var first:Button=food.shortcuts.get_child(0)
		assert(first.get_child(0).layers==design and first.tooltip_text==venue.name)
		first.mouse_entered.emit()
		assert(food.caption.text==venue.name)
		first.mouse_exited.emit()
		assert(food.caption.text=="")
		first.pressed.emit()
		assert(host.destination.id==venue.id and host.destination.regionId==venue.regionId)
	food.rows.get_child(1).pressed.emit()
	while food.pending:await process_frame
	assert(not food.shortcuts.get_child(0) is Button)
	food.search.text="no results"
	food.search.text_changed.emit(food.search.text)
	assert(food.rows.get_child_count()==1 and food.rows.get_child(0) is Label)
	food.refresh.pressed.emit()
	host.queue_free()
	game.bootstrap.erase("character")
	await process_frame

func test_hiring() -> void:
	var balance:int=pc.state.summary.treasuryCents
	var hires:=0
	for pair in [["cook",1,"epic"],["chef",0,"epic"],["chef",0,"legendary"]]:
		var seat:Button=pc.body.find_child("Seat_%s_%d"%[pair[0],pair[1]],true,false)
		seat.pressed.emit()
		var candidate:Dictionary=pc.state.hiring.candidates.filter(func(a):return a.rarity==pair[2]).front()
		pc.body.find_child("Offer_"+candidate.id,true,false).pressed.emit()
		var action:Button=pc.body.find_child("SignContract",true,false)
		assert(action.text.begins_with("Replace" if hires==2 else "Hire") and not action.disabled)
		action.pressed.emit()
		assert(not pc.busy and action.text.begins_with("Confirm"))
		action.pressed.emit()
		await idle()
		balance-=int(candidate.feeCents)
		assert(pc.state.summary.treasuryCents==balance)
		var signed:Dictionary=pc.state.hiring.slots.filter(func(s):return s.roleId==pair[0] and s.slotIndex==pair[1]).front()
		assert(signed.employee.id==candidate.id and signed.employee.name==candidate.name)
		hires+=1
	var release:Button=pc.body.find_child("SignContract",true,false)
	assert(release.text.begins_with("Dismiss"))
	release.pressed.emit()
	release.pressed.emit()
	await idle()
	assert(pc.state.summary.treasuryCents==balance)
	assert(pc.state.hiring.slots.filter(func(s):return s.employee!=null).size()==1)

func run() -> void:
	create_timer(20.).timeout.connect(func():quit(1))
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.add_child(game.api)
	game.api.session_token=OS.get_environment("RRO_CAREER_TOKEN")
	game.api.server_url=OS.get_environment("RRO_CAREER_URL")
	Office.open(game,"test-computer")
	pc=game.menu_window
	await idle()
	if OS.get_environment("RRO_OFFICE_TEST")=="owner":
		assert(pc.state.owner and pc.state.unlocked)
		press("N    Notes")
		assert(game.opened_notes)
		for name in pc.NAV:
			var b:=pc.frame.get_node("Page"+name) as Button
			b.pressed.emit()
			await idle()
			assert(pc.page==name)
			if DisplayServer.get_name()!="headless":
				await process_frame
				await RenderingServer.frame_post_draw
				var folder:=ProjectSettings.globalize_path("res://../../run/models")
				assert(root.get_texture().get_image().save_png(folder.path_join("computer-"+name.to_lower()+".png"))==OK)
			match name:
				"Overview":
					press("Guest feedback")
					press("Back")
					assert(not pc.reviewing_feedback and pc.page=="Overview")
				"Logo":await test_logo()
				"Hiring":await test_hiring()
				"Crew":
					pc.body.find_child("Rateserver",true,false).value=1850
					press("Save wages")
					await idle()
					assert(pc.state.wages.rates.server==1850)
				"Calendar":
					press("Save schedule")
					await idle()
				"Orders":
					assert(pc.ledger.pos.canBuy)
					press("Order ingredients")
					assert(game.menu_window!=pc and pc.suspended)
					while game.menu_window.loading:await process_frame
					assert(game.menu_window.data)
					game.menu_window.close()
					await idle()
					assert(game.menu_window==pc and pc.frame.visible)
					press("Edit menu")
					await idle()
					assert(game.menu_window!=pc and pc.suspended)
					game.menu_window.close()
					await idle()
					assert(game.menu_window==pc and pc.page=="Orders")
					press("Open catalogue")
					assert(game.menu_window!=pc and pc.suspended)
					while game.menu_window.editor.pending:await process_frame
					assert(game.menu_window.editor.ledger)
					game.menu_window.close()
					await idle()
					assert(game.menu_window==pc and pc.page=="Orders")
				"Bar":
					assert(pc.state.bar.menu.size()>=14)
					var bottles:Array=pc.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("+1 "))
					assert(bottles.size()==7)
					bottles[0].pressed.emit()
					await idle()
					assert(pc.state.bar.stock[0].incoming==pc.state.bar.stock[0].unitMl)
					# A shortage below the first page moves up and has an
					# exact order size, while an inbound case cannot double bill.
					var stock:Dictionary=pc.state.bar.stock.back()
					stock.demand={"ml":stock.available+stock.reserve+1200,"shortMl":1200,"units":2,"labels":["Summer punch"],"count":6}
					pc._bar_section(false,0)
					await process_frame
					var labels:Array=pc.body.find_children("*","Label",true,false).map(func(l):return l.text)
					assert("1200 ml short" in labels and "6 drinks   ·   Summer punch" in labels)
					assert(pc.body.find_children("*","Button",true,false).any(func(b):return b.text.begins_with("+2 ") and not b.disabled))
					stock.incoming=stock.unitMl
					stock.demand.units=1
					pc._bar_section(false,0)
					await process_frame
					assert(pc.body.find_children("*","Label",true,false).any(func(l):return l.text=="2000 ml on the way   ·   Need 1 more"))
					press("Drinks")
					press("Next")
					assert(pc.bar_offset==7)
					press("Previous")
					assert(pc.bar_offset==0)
				"Equipment":
					assert(pc.state.equipment.size()>1)
					pc.body.find_child("Installed1",true,false).pressed.emit()
					assert(pc.selected)
					var unit:Dictionary=pc.state.equipment.filter(func(item):
						return item.upgrades and item.upgrades[0].rank<=4)[0]
					pc.selected=unit.objectId
					pc._draw_screen()
					var start:float=pc.state.summary.treasuryCents
					var offer:Dictionary=unit.upgrades[0]
					var buy:Button=pc.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Upgrade"))[0]
					buy.pressed.emit()
					assert(buy.text.begins_with("Confirm") and not pc.busy)
					buy.pressed.emit()
					await idle()
					assert(pc.state.summary.treasuryCents==start-offer.costCents)
				"Deliveries":
					press("Send")
					await idle()
					assert(pc.collect.disabled)
				"Access":
					pc.body.find_child("Grantdeliveries",true,false).pressed.emit()
					var edit:=pc.body.find_child("ComputerPassword",true,false) as LineEdit
					assert(edit.secret)
					edit.text="Pastries!"
					edit.text_changed.emit(edit.text)
					press("Save password & access")
					assert(edit.text.is_empty())
					await idle()
					assert(pc.state.configured and pc.state.grants==["deliveries"])
	elif OS.get_environment("RRO_OFFICE_TEST")=="sections":
		pc.frame.get_node("PageSections").pressed.emit()
		await idle()
		assert(pc.state.sections.canEdit and not pc.state.sections.manual)
		var first:Dictionary=pc.state.sections.tables.front()
		var other:Dictionary=pc.state.sections.servers.filter(func(s):return s.id!=first.serverId).front()
		pc.body.rows[other.id].card.pressed.emit()
		pc.body.plan.select(first.tableObjectId)
		press("Save changes")
		await idle()
		press("Refresh")
		await idle()
		assert(pc.state.sections.manual and pc.body.original[first.tableObjectId]==other.id)
		press("Reset to auto")
		press("Confirm reset")
		await idle()
		assert(not pc.state.sections.manual and pc.body.original[first.tableObjectId]==first.serverId)
	else:
		assert(pc.state.configured and not pc.state.unlocked and not pc.frame.has_node("PageOverview"))
		var edit:=pc.body.find_child("ComputerPassword",true,false) as LineEdit
		assert(edit.secret)
		edit.text="Pastries!"
		press("Unlock")
		await idle()
		assert(pc.state.unlocked and not pc.state.owner and not pc.frame.has_node("PageAccess"))
		assert(not pc.frame.has_node("PageLogo") and not pc.frame.has_node("PageHiring"))
		assert(pc.frame.has_node("PageDeliveries") and not pc.frame.has_node("PageOrders"))
		pc.frame.get_node("PageSections").pressed.emit()
		await idle()
		assert(not pc.state.sections.canEdit and not pc.body.save and pc.state.sections.tables)
		for t in pc.state.sections.tables:
			assert(pc.body.plan._hitboxes.has(t.tableObjectId))
			assert(pc.body.rows.has(t.serverId) and pc.body.plan.tables[t.tableObjectId].serverName==t.serverName)
		for row in pc.state.sections.servers:
			assert(pc.body.rows[row.id].seats==row.seats and pc.body.rows[row.id].labels.size()==row.tableCount)
			var numbers:Label=pc.body.rows[row.id].names
			assert(numbers.get_visible_line_count()==numbers.get_line_count())
		pc.frame.get_node("PageCalendar").pressed.emit()
		await idle()
		assert(pc.body.find_children("*","Button",true,false).filter(func(b):return b.disabled).size()>=7)
		pc.frame.get_node("PageDeliveries").pressed.emit()
		await idle()
		assert(pc.collect.disabled)
		press("Lock computer")
		await idle()
		assert(not pc.state.unlocked and not pc.frame.has_node("PageOverview"))
	press("Back")
	await process_frame
	assert(game.menu_window==null)
	print("Office verified   ",OS.get_environment("RRO_OFFICE_TEST"))
	quit()
