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
	const SUPPLY_PATH="res://runtime3d/supplier.gd"
	var activity_window
	var menu_window
	var opened_notes:=false
	func open_notes() -> void:opened_notes=true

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
					assert(pc.body.find_children("*","Label",true,false).any(func(l):return l.text=="1 on the way   ·   Need 1 more"))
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
