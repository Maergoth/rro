extends SceneTree
## Replay both snapshots through the real employee screen without a live account.
const Layout=preload("res://scripts/shift_layout.gd")
const Editor=preload("res://scripts/hud_editor.gd")
const Common=preload("res://scripts/ui_layout.gd")
class Items extends RroApiClient:
	func request_json(path:String,method:int,_payload:Dictionary,callback:Callable,quiet:=false) -> void:
		assert(path=="/v1/character/inventory?gear=1&fishing=1" and method==HTTPClient.METHOD_GET and quiet)
		callback.call(true,{"cashCents":100,"fishing":{"catalog":[],"charms":[],"equipped":{},"basket":{}}},200)
class Fixture:
	extends "res://scripts/main.gd"
	var loading_home:=false
	func load_bootstrap(_new_character:=false,_gear:Dictionary={},_region:="",_outside:Dictionary={}) -> void:
		# Leave the old floor mounted while the home request is in flight.
		loading_home=true
	func _ready() -> void:
		realtime=RroRealtimeClient.new()
		add_child(realtime)
		theme=make_theme()
		presence_kind="employee"
		current_role_id="manager"
		timed_shift=true

var game:=Fixture.new()

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func frame(label:String) -> void:
	for i in 5:await process_frame
	assert(game.current_floor.get_global_rect()==game.get_global_rect())
	assert(game.shift_bar.row.get_global_rect().end.x<=game.size.x)
	assert(game.shift_bar.row.size.y<=42)
	assert(not game.current_task_panel.is_visible_in_tree())
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://../../run/models")
	var pixels:=root.get_texture().get_image()
	if label.begins_with("rush-"):assert(pixels.get_width()==int(label.trim_prefix("rush-")))
	assert(pixels.save_png(folder.path_join("shift-"+label+".png"))==OK)

func check_profiles() -> void:
	var store:=Layout.new()
	store.path="user://shift-hud-drill.json"
	var file:=FileAccess.open(store.path,FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	store.read()
	assert(store.profiles.manager==Layout.profile())
	assert(Layout.profile().physical.slot==2 and Layout.profile().mental.slot==3)
	var raw:={"physical":{"slot":99,"scale":-1,"filter":true},"mental":{"slot":2},"prompt":null,"crew":"bad"}
	assert(Layout.profile(raw)==Layout.profile())
	for mode in [1,2]:
		assert(not Layout.meter_visible(mode,80.,120.,false,false,false))
		assert(Layout.meter_visible(mode,30.,120.,false,false,false))
		assert(Layout.meter_visible(mode,50.,120.,false,true,false))
		assert(Layout.meter_visible(mode,50.,120.,false,false,true))
	assert(Layout.meter_visible(1,80.,120.,true,false,false))
	for size in [Vector2(800,450),Vector2(1280,720),Vector2(1600,900),Vector2(3440,1440),Vector2(3840,2160)]:
		for pct in Layout.SCALES:
			var p:=Layout.profile()
			for item in p.values():item.scale=pct
			for a in 4:
				for b in 4:
					Layout.move(p,"physical",a)
					Layout.move(p,"mental",b)
					assert(p.physical.slot!=p.mental.slot)
					var pos:=Layout.geometry(p,size)
					var safe:=Rect2(0,90,size.x,size.y-90)
					assert(safe.encloses(pos.prompt.bounds))
					for key in ["physical","mental"]:
						var box:=Rect2(pos[key].center,Vector2.ZERO).grow(67.*pos[key].factor)
						assert(safe.encloses(box) and not box.intersects(pos.prompt.bounds))
					assert(pos.physical.center.distance_to(pos.mental.center)>134.*pos.physical.factor)

func check_editor(strip:InputEventKey,escape:InputEventKey) -> void:
	var hud=game.current_floor.floor_hud
	assert(not game.shift_bar.actions.has_node("HudLayout"))
	hud.layouts.path="user://shift-hud-drill.json"
	hud.layouts.read()
	hud.apply_layout()
	hud._sheet("hud_editor")
	await frame("hud-edit")
	var editor:=hud.sheet as Editor
	assert(is_instance_valid(editor) and hud.input_blocked() and editor.roles.size()==7)
	assert(editor.get_rect().encloses(editor.card.get_global_rect()))
	var down:=InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	down.position=editor.areas.physical.get_center()
	editor._drag(down)
	var drag:=InputEventMouseMotion.new()
	drag.position=editor.preview.size-Vector2.ONE
	editor._drag(drag)
	assert(editor.drafts.manager.physical.center[0]>.9 and editor.drafts.manager.mental==Layout.profile().mental)
	down.pressed=false
	editor._drag(down)
	editor.slots[3].pressed.emit()
	assert(editor.drafts.manager.physical.slot==3 and editor.drafts.manager.mental.slot==2)
	# Exercise swap, then save the usual left / right order with custom filters.
	editor.slots[2].pressed.emit()
	assert(editor.drafts.manager.physical.slot==2 and editor.drafts.manager.mental.slot==3)
	editor.plus.pressed.emit()
	editor.filters[2].pressed.emit()
	editor.panels.crew.pressed.emit()
	editor.slots[0].pressed.emit()
	editor.filters[1].pressed.emit()
	editor.roles.server.pressed.emit()
	editor.copy_button.pressed.emit()
	editor.roles.bartender.pressed.emit()
	editor.copy_button.pressed.emit()
	editor.panels.prompt.pressed.emit()
	editor.filters[1].pressed.emit()
	editor.slots[0].pressed.emit()
	assert(editor.drafts.manager.prompt.slot==1 and hud.profile==Layout.profile())
	var path:String=hud.layouts.path
	hud.layouts.path="user://no-such-directory/hud.json"
	editor.card.get_node("Save").pressed.emit()
	assert(editor.visible and editor.note.text.contains("save") and hud.profile==Layout.profile())
	hud.layouts.path=path
	editor.card.get_node("Save").pressed.emit()
	await frame("hud-saved")
	assert(hud.profile.physical.scale==110 and hud.profile.physical.filter==2)
	assert(hud.crew_caption.handoffs_only and not hud.input_blocked())
	var fresh:=Layout.new()
	fresh.path=path
	fresh.read()
	assert(fresh.profiles==hud.layouts.profiles and fresh.profiles.server==fresh.profiles.manager)
	assert(fresh.profiles.cook==Layout.profile())
	game.current_role_id="bartender"
	hud.refresh(game.latest_snapshot)
	assert(hud.profile==fresh.profiles.bartender and hud.profile.prompt.slot==0)
	game.current_role_id="manager"
	hud.refresh(game.latest_snapshot)
	hud._input(strip)
	hud._sheet("hud_editor")
	editor=hud.sheet
	editor._reset()
	editor._input(escape)
	await frame("hud-canceled")
	assert(hud.profile==fresh.profiles.manager and hud.profile.physical.scale==110)
	hud._input(strip)
	hud._sheet("hud_editor")
	editor=hud.sheet
	editor._reset()
	editor._save()
	await frame("hud-reset")
	fresh.read()
	assert(hud.profile==Layout.profile() and fresh.profiles.manager==Layout.profile())
	assert(not hud.crew_caption.handoffs_only and fresh.profiles.bartender.prompt.slot==0)
	print("Verified role HUD layouts, drag, size, filtering, safety bounds, recovery, failed save, reload, reset and cancel.")

func check_rush(active:Dictionary) -> void:
	var hud=game.current_floor.floor_hud
	var previous:=root.size
	var canvas:=root.content_scale_size
	var muted:=AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0,true)
	hud.layouts.read()
	game.current_role_id="server"
	# Replay the assigned and covered snapshots while both meters are low.
	for width in [1280,3840]:
		root.size=Vector2i(width,width*9/16)
		if DisplayServer.get_name()=="headless":root.content_scale_size=root.size
		var rush:Dictionary=active.duplicate(true)
		var presence:Dictionary=rush.presences[0]
		presence.roleId="server"
		var row:Dictionary={"partyId":rush.parties[0].id,"tableLabel":"T12","serverId":presence.characterId}
		rush.hostStand={"tables":[row]}
		rush.vitals.merge({"physical":17,"mental":22,"physicalMax":130,"mentalMax":110,
			"physicalCost":0,"mentalCost":0,"exhausted":true,"firstAid":null,"recoverySpot":null},true)
		hud.crew_caption.reset()
		game.on_realtime_snapshot(rush)
		await process_frame
		var covered:=rush.duplicate(true)
		covered.hostStand.tables[0].merge({"greetedBy":"Robin","greeterId":"coworker"})
		game.on_realtime_snapshot(covered)
		await frame("rush-%d"%width)
		var cue=hud.crew_caption
		assert(hud.profile.physical.slot==2 and hud.profile.mental.slot==3)
		assert(hud.panel_bounds.physical.center.x<hud.size.x*.5 and hud.panel_bounds.mental.center.x>hud.size.x*.5)
		assert(hud.profile.physical.filter==2 and cue.handoffs_only)
		assert(cue.visible and cue.words.text=="Robin greeted Table 12 for you.")
		assert(hud.info.visible and hud.info.text=="Take a break in the walk-in or on the outdoor pad",hud.info.text)
		assert(not cue.get_global_rect().intersects(hud.info.get_global_rect()))
		assert(hud.get_global_rect().encloses(cue.get_global_rect()))
		assert(hud.room.motion.energy==17 and hud.data.vitals.mental==22)
	root.content_scale_size=canvas
	root.size=previous
	game.current_role_id="manager"
	game.on_realtime_snapshot(active)
	AudioServer.set_bus_mute(0,muted)
	print("Verified saved server HUD with low health, silent handoff and recovery prompt.")

func check_header_layouts() -> void:
	var bar=game.shift_bar
	var old_size:=root.content_scale_size
	var window_size:=root.size
	var original:Array=game.bootstrap.character.web
	game.bootstrap.character.web=[{"role":"manager","key":"hire","rank":3,"xp":312,"points":2},
		{"role":"host-busser","key":"host","rank":2,"xp":290,"points":0}]
	bar.growth.second=-1
	bar.refresh()
	for area in [Vector2i(3840,2160),Vector2i(1280,720),Vector2i(800,450),Vector2i(1600,900)]:
		if DisplayServer.get_name()=="headless":root.size=area
		root.content_scale_size=area
		for i in 4:await process_frame
		assert(game.size.is_equal_approx(Vector2(area)))
		assert(game.get_global_rect().grow(1.).encloses(bar.flyout.get_global_rect()))
		for action in bar.flyout.find_children("*","Button",true,false):
			if action.is_visible_in_tree():assert(game.get_global_rect().grow(1.).encloses(action.get_global_rect()),action.text)
		var edge:=0.
		for child in bar.row.get_children():
			if not child.visible:continue
			var rect:Rect2=child.get_global_rect()
			assert(rect.position.x>=edge and rect.end.x<=area.x+1.,str(child.name))
			if child is Button:assert(rect.size.y>=29.,str(child.name))
			edge=rect.end.x
		if bar.title.visible:
			assert(bar.title.size.x>=89. and bar.title.tooltip_text and bar.title.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
		assert(bar.clock.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
		if area.x>=1280:
			assert(bar.growth.visible and bar.growth.bonus.size.x>=45)
			assert(bar.growth.bonus.tooltip_text.contains("XP") and bar.growth.bonus.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
			for track in bar.growth.tracks:
				assert(track.visible and track.tooltip_text.contains("Rank") and track.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
		if area.x==800:assert(not bar.growth.visible and not bar.regional.visible)
		if DisplayServer.get_name()=="headless":
			for target in [bar.title,bar.growth.bonus,bar.inventory_button,bar.toggle]:
				if not target.is_visible_in_tree():continue
				var mouse:=InputEventMouseMotion.new()
				mouse.position=target.get_global_rect().get_center()
				mouse.global_position=mouse.position
				root.push_input(mouse,true)
				assert(root.gui_get_hovered_control()==target,str(target.name))
	root.content_scale_size=old_size
	if DisplayServer.get_name()=="headless":root.size=window_size
	game.bootstrap.character.web=original
	bar.growth.second=-1
	bar.refresh()
	print("Verified live skill readouts, hover targets and service buttons at 800, 1280, 1600 and 3840 logical widths.")

func inventory_check() -> void:
	var bar=game.shift_bar
	var hud=game.current_floor.floor_hud
	var area:=game.get_global_rect().grow(1)
	game.api=Items.new()
	game.add_child(game.api)
	for percent in [75,150]:
		Common.restore({"zoom":percent,"panels":{"header":{"scale":percent},"inventory":{"scale":percent,"center":[.5,.5]}}})
		call_group("ui_scale_views","refresh_ui_scale")
		for i in 3:await process_frame
		assert(area.encloses(bar.row.get_global_rect()))
		assert(bar.inventory_button.is_visible_in_tree() and area.encloses(bar.inventory_button.get_global_rect()))
		var key:=InputEventKey.new()
		key.pressed=true
		key.keycode=KEY_I
		if percent==75:hud._input(key)
		else:bar.inventory_button.pressed.emit()
		var sheet=hud.sheet
		assert(is_instance_valid(sheet) and hud.input_blocked())
		sheet.page("Fishing")
		await process_frame
		assert(sheet.tab=="Fishing" and sheet.angler==null)
		assert(area.encloses(sheet.inventory_panel.get_global_rect()))
		if percent==150:key.keycode=KEY_ESCAPE
		sheet._input(key)
		await process_frame
		assert(not is_instance_valid(hud.sheet) and not hud.input_blocked())
	Common.restore({})
	call_group("ui_scale_views","refresh_ui_scale")
	print("Verified shared header, Shift inventory access, read-only fishing, scale limits and input release.")

func run() -> void:
	create_timer(24.).timeout.connect(quit.bind(1))
	check_profiles()
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.current_shift_id=data.prep.shift.id
	game.current_restaurant_id=data.prep.restaurant.id
	game.bootstrap={"character":{"id":data.prep.presences[0].characterId,"training":{"roles":[]},"web":[]},
		"content":{"roleEquipment":{"items":[]}}}
	game.latest_snapshot=data.prep
	game.show_shift()
	var bar=game.shift_bar
	var hud=game.current_floor.floor_hud
	await frame("prep")
	assert(hud.looking and not bar.actions.visible)
	assert(bar.phase.text=="Doors in 01:00")
	assert(bar.clock.text.contains("00:04:00"))
	assert(not hud._orb_hovered(hud.get_local_mouse_position()))
	for button in bar.find_children("*","Button",true,false):assert(not button.text.contains("Tickets"))
	var escape:=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	var strip:=InputEventKey.new()
	strip.pressed=true
	strip.keycode=KEY_TAB
	hud._input(strip)
	await frame("tools")
	await check_header_layouts()
	assert(bar.actions.is_visible_in_tree() and not hud.looking)
	assert(not game.training_button.is_visible_in_tree() and game.prep_strip.is_visible_in_tree())
	assert(hud._orb_hovered(hud.get_local_mouse_position()))
	assert(not hud._orb_hovered(hud.get_local_mouse_position()+Vector2(80,80)))
	await check_editor(strip,escape)
	hud._input(strip)
	hud._input(escape)
	game.on_realtime_snapshot(data.active)
	await frame("open")
	assert(bar.phase.text=="Open" and not bar.actions.is_visible_in_tree())
	var seat_test:Dictionary=data.active.duplicate(true)
	seat_test.parties=[{"id":"a","state":"waiting"}]
	seat_test.hostStand={"tables":[null,{},{"partyId":null},{"partyId":"a","held":true}]}
	var prep=game.prep_strip
	prep.refresh(seat_test)
	assert("1 party waiting" in prep.notice.text and "seated" not in prep.notice.text)
	seat_test.parties.append({"id":"b","state":"ordering"})
	seat_test.hostStand.tables=[{"partyId":"b"},{"partyId":"b"}]
	prep.refresh(seat_test)
	assert("1 party seated" in prep.notice.text and "1 party waiting" in prep.notice.text)
	seat_test.hostStand.tables.append({"partyId":"a"})
	prep.refresh(seat_test)
	assert("2 parties seated" in prep.notice.text and "waiting" not in prep.notice.text)
	seat_test.hostStand.floorTables=[null,{},{"partyId":null,"sat":false},{"partyId":"a","held":true,"sat":false},
		{"partyId":"b","held":true,"sat":true},{"partyId":"b","held":true,"sat":true}]
	prep.refresh(seat_test)
	assert("1 party seated" in prep.notice.text and "1 party waiting" in prep.notice.text)
	seat_test.hostStand.floorTables[3].sat=true
	prep.refresh(seat_test)
	assert("2 parties seated" in prep.notice.text and "waiting" not in prep.notice.text)
	prep.refresh(data.active)
	await inventory_check()
	await check_rush(data.active)
	var request:Dictionary=data.active.duplicate(true)
	request.parties[0].checkInRequest={"partyId":request.parties[0].id}
	game.on_realtime_snapshot(request)
	assert(not bar.tablet_requests.visible)
	request.layout.pos.tablets=true
	game.on_realtime_snapshot(request)
	assert(bar.tablet_requests.visible and "Guest requests" in bar.tablet_requests.text)
	request.parties[0].erase("checkInRequest")
	game.on_realtime_snapshot(request)
	assert(bar.tablet_requests.visible and bar.tablet_requests.text=="Handheld POS")
	hud._input(strip)
	bar.tablet_requests.pressed.emit()
	assert(hud.picker.has_node("HostFloor") and not bar.actions.visible)
	hud._input(escape)
	game.on_realtime_snapshot(data.active)
	assert(not bar.tablet_requests.visible)
	data.active.shift.doorLocked=true
	game.on_realtime_snapshot(data.active)
	assert(bar.phase.text=="Door locked")
	game.show_status("Door locked")
	await frame("notice")
	var last_clock:String=bar.clock.text
	game.leave_shift_ui()
	assert(game.loading_home and game.latest_snapshot.is_empty() and is_instance_valid(game.current_floor))
	bar.last_second=-1
	bar._process(0.)
	assert(bar.phase.text=="Door locked" and bar.clock.text==last_clock)
	print("Verified shift bar, full viewport, prep, hover, menu, service, door states and clock-out.")
	game.sound.set_process(false)
	for deck in game.sound.decks:deck.stop()
	await process_frame
	game.queue_free()
	# The audio mixer releases the last door and menu cues on its own thread.
	await create_timer(.55).timeout
	quit()
