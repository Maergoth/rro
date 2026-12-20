extends "check-host-floor.gd"
## Replay the snapshots written by tests/alpha-floor.test.mjs, including the
## live host, assigned server, covering runner and bartender perspectives.
const Tray=preload("check-tray-carry.gd")
const Orders=preload("res://scripts/bar_tickets.gd")
var sound:=preload("res://scripts/sound.gd").new()
var complete:=false

func load_frame(key:String) -> Dictionary:
	var path:=OS.get_cmdline_user_args()[0].path_join(key+".json")
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func show_status(message:String) -> void:print(message)

func role(id:String,kind:String,data:Dictionary) -> void:
	current_role_id=kind
	room.local_id=id
	bootstrap.character.id=id
	room.set_snapshot(data)
	hud.refresh(data)

func seating(s:Dictionary,index:int) -> void:
	var id:String=s.tableObjectId
	role(s.host if index==0 else s.server,"host-busser" if index==0 else "server",s.before[index])
	approach("host-stand")
	await process_frame
	var plan:HostFloor=hud.picker.get_node("HostFloor")
	var previous:int=plan.tables[id].sectionIndex
	assert(plan.tables[id].serverId!=s.server)
	plan.select(id)
	for data in [s.during[index],s.after[index]]:
		hud.refresh(data)
		await process_frame
		plan=hud.picker.get_node("HostFloor")
		var t:Dictionary=plan.tables[id]
		assert(plan.selected==id and t.serverId==s.server and t.sectionIndex!=previous)
		var key:=hud.picker.find_child("SectionKey",true,false)
		var who:String="You" if index else t.serverName
		var swatch:Panel=key.get_children().filter(func(p):return p.get_child(0).text==who).front()
		assert(swatch.get_theme_stylebox("panel").bg_color==SectionColors.section_color(t.sectionIndex))
		assert(HostFloor.status_text(t)==("Sat · Blocked" if data==s.after[index] else "Blocked"))
	hud._close_picker()
	if index:
		hud.refresh(s.greeted)
		var notice=hud.crew_caption
		notice.update(hud,false,.16)
		assert(notice.visible and notice.words.text.begins_with("Nico greeted Table "))
		notice.update(hud,false,6.)
		hud.refresh(s.greeted)
		assert(not notice.visible and not notice.pending)
	complete=true

func service(d:Dictionary) -> void:
	role(d.bartender,"bartender",d.idle)
	var iso=room.iso
	var printer=iso.bar_art.orders
	var well:Node3D=iso.placed[d.wellId]
	var slip:MeshInstance3D=well.get_node("Receipt")
	iso.lens.position=well.transform*(Orders.SLOT+Vector3(0,.4,.85))
	assert(not slip.visible and printer.count==0)
	sound.last_fx.erase("room/bar_print")
	iso.update_snapshot(d.queued,d.bartender)
	assert(printer.count==2 and slip.visible)
	assert(sound.last_fx.has("room/bar_print"))
	assert(sound.room_sources.back().stream==sound.library.ticket_print)
	sound.last_fx.erase("room/bar_print")
	iso.update_snapshot(d.queued,d.bartender)
	assert(not sound.last_fx.has("room/bar_print"))
	iso.update_snapshot(d.ready,d.bartender)
	assert(printer.count==2 and slip.visible and printer.rows.all(func(r):return r.status[0].begins_with("Ready")))
	iso.update_snapshot(d.pickedUp,d.bartender)
	assert(printer.count==0 and not slip.visible)
	assert(not sound.last_fx.has("room/bar_print"))
	role(d.runner,"server",d.loaded)
	for data in [d.loaded,d.oneLeft]:
		iso.update_snapshot(data,d.runner)
		var host=iso.actors[d.runner]
		host.actor.hide()
		iso.serving_trays.pose(iso,host)
		assert(host.serving.get_child_count()==(2 if data==d.loaded else 1))
		assert(Tray.level_carry(iso,d.runner))
		assert(host.serving.get_parent()==iso.lens)
	iso.update_snapshot(d.empty,d.runner)
	assert(not iso.actors[d.runner].has("serving"))
	complete=true

func recipes() -> void:
	var editor:=preload("res://scripts/menu_editor.gd").new()
	var prices:=preload("res://scripts/menu_prices.gd").new()
	prices.editor=editor
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../packages/game-data/menu/catalog.json"))
	for item in catalog.items:editor.catalog[item.id]=item
	editor.drinks=["soda","orange","lime"]
	prices.slot="orange"
	assert(prices._eligible(editor.catalog.espresso))
	assert(not prices._eligible(editor.catalog.soda))
	assert(not prices._eligible(editor.catalog.house))
	editor.variations={"orange":"espresso"}
	prices.slot="lime"
	assert(not prices._eligible(editor.catalog.espresso))
	assert(prices._eligible(editor.catalog["peach-tea"]))
	# A deactivated slot may still have the recipe the owner just moved.
	editor.drinks.erase("lime")
	editor.variations.lime="espresso"
	editor.note=Label.new()
	editor.add_child(editor.note)
	editor._toggle_drink("lime")
	assert("lime" not in editor.drinks and editor.note.text.contains("already listed"))
	prices.free()
	editor.free()
	complete=true

func run() -> void:
	root.unfocusable=true
	create_timer(22.).timeout.connect(quit.bind(1))
	assert(OS.get_cmdline_user_args().size()==1)
	var s:=load_frame("seating")
	var d:=load_frame("drinks")
	root.add_child(sound)
	recipes()
	assert(complete)
	await prepare_floor(s.before[0],s.furniture,s.host)
	hud.set_process(false)
	for i in 2:
		complete=false
		await seating(s,i)
		assert(complete)
	complete=false
	service(d)
	assert(complete)
	print("PASS Harbor Light live host and server map update, handoff, drink recipes, ticket cue, loaded tray and partial delivery")
	quit()
