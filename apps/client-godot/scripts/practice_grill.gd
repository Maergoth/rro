extends Node
## Each practice burner keeps its own workspace, clock and technique.
## An unstarted recipe is only an offer. The server starts and grades heat.
const Station=preload("res://scripts/kitchen_games.gd")
const Stove=preload("res://scripts/stove_controls.gd")
const Drawer=preload("res://scripts/protein_drawer.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var host
var pans: Array[Dictionary]=[]
var focus:=0
var pending_since:=0
var initial: Dictionary
var reset: Button
var reference
var camera:=preload("res://scripts/grill_camera.gd").new()
var room
var appliance:=""
var positions:Array[int]=[]
var selectors:Array[Button]=[]

func setup(screen,data: Dictionary) -> void:
	host=screen
	initial=host.selection.duplicate()
	reference=preload("res://scripts/grill_target.gd").new()
	UI.place(host,reference,Rect2(6,135,248,600))
	reset=host.ui.button(host.panel,Rect2(601,20,193,57),"Reset grill",reset_grill,host.PALE,host.INK,18)
	reset.tooltip_text="Stop all your practice pans and return to the first cut."
	open_surface(int(data.practiceBurners))
	prepare(data)

func open_surface(count:int) -> void:
	room=host.ui.game.get("current_floor")
	if not is_instance_valid(room) or not is_instance_valid(room.iso):return
	var grill=room.iso.grill
	# Prefer a range with three free spots. Practice only draws local
	# previews, even if the house has no free burners during a drill.
	var best:=-1
	for id in room.iso.placed:
		var model:Node3D=room.iso.placed[id]
		var n:int=grill.capacity(model)
		if n<count:continue
		var available:Array[int]=[]
		var occupied:Array[int]=[]
		for pan in grill.live.values():
			if is_instance_valid(pan.root) and pan.root.get_parent()==model:occupied.append(pan.slot)
		for pos in range(1,n+1):
			if not occupied.has(pos):available.append(pos)
		if available.size()<=best:continue
		best=available.size()
		appliance=id
		positions=available+occupied
	if not appliance:return
	# Crop this room's rendered texture to the training card. The floor and
	# controls share screen coordinates, including when supersampled.
	var frame:Rect2=room.get_global_transform().affine_inverse()*host.area.get_global_rect()
	frame.size.y-=60.
	if not camera.begin(room,appliance,frame):return
	room.set_meta("overhead_grill",true)
	host.area.clip_contents=true
	var surface:=TextureRect.new()
	surface.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	surface.texture=room.iso.viewport_3d.get_texture()
	surface.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(host.area,surface,host.area.get_global_transform().affine_inverse()*room.iso.get_global_rect())
	UI.block(host.area,Rect2(0,400,960,60),Color("0d263cf4"))
	for i in count:
		var b:Button=host.ui.button(host.area,Rect2(10+173*i,405,165,48),"",switch_to.bind({"slot":i}),host.PALE,host.INK,16)
		b.clip_text=true
		b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		selectors.append(b)

func clear_pans() -> void:
	if is_instance_valid(reference):reference.hide()
	for item in pans:
		if is_instance_valid(item.get("drawer")):
			item.drawer.hide()
			item.drawer.queue_free()
		if item.has("preview") and is_instance_valid(room) and is_instance_valid(room.iso):room.iso.grill.clear_preview(item.preview)

func close_surface() -> void:
	clear_pans()
	if not selectors:return
	camera.finish()
	if is_instance_valid(room):room.remove_meta("overhead_grill")
	selectors.clear()

func _exit_tree() -> void:
	close_surface()

func prepare(data: Dictionary) -> void:
	clear_pans()
	for item in pans:
		if item.has("view"):
			item.view.hide()
			item.view.queue_free()
	pans.clear()
	focus=0
	var choices: Array=host.house_menu.mains.duplicate()
	var recipe: Dictionary=data.challenge.recipe
	if choices.size()>1:choices.erase(recipe.id)
	if not initial.has("menuId"):initial.practiceMainId=recipe.id
	host.selection=initial.duplicate()
	pans.append({"selection":host.selection.duplicate()})
	for i in range(1,int(data.practiceBurners)):
		var choice: String=choices[(i-1)%choices.size()]
		var order: Dictionary={"menuId":choice,"drinkId":host.selection.get("drinkId",host.house_menu.drinks[0]),"phase":0}
		if not initial.has("menuId"):order={"practiceMainId":choice}
		pans.append({"selection":order})
	install(data)

func install(data: Dictionary) -> void:
	reference.hide()
	var current: Dictionary=pans[focus]
	if current.has("view"):
		current.view.hide()
		current.view.queue_free()
		current.drawer.hide()
		current.drawer.queue_free()
	var view=Stove.new() if camera.active else Station.new()
	UI.place(host.area,view,Rect2(0,0,960,460))
	current.sample=data
	current.view=view
	current.selection=host.selection.duplicate()
	current.outcome={}
	host.workspace=view
	host.sample=data
	host.outcome={}
	host.again.hide()
	host.again.text="Retry burner"
	host.again.tooltip_text="Repeat this step on the selected burner. Other pans keep cooking."
	if is_instance_valid(host.advance):host.advance.hide()
	view.pan_pressed.connect(operate)
	view.food_selected.connect(switch_to)
	view.setup(data.challenge,int(host.selection.get("phase",0)))
	var drawer:=Drawer.new()
	current.drawer=drawer
	drawer.practice=true
	UI.place(host,drawer,Rect2(6,135,248,600))
	var recipe:Dictionary=data.challenge.recipe
	var kind:String=recipe.get("protein",Drawer.MENU.get(recipe.id,"") if recipe.get("portion") else "")
	# Practice always uses the recipe's standard heat clock and local sample stock.
	drawer.refresh([{"protein":kind,"handCut":true,"portions":1,"thickness":0},
		{"protein":kind,"handCut":false,"portions":1,"thickness":0}],data.example,recipe,false)
	drawer.visible=not kind.is_empty()
	drawer.changed.connect(redraw_rack)
	if camera.active:
		current.preview="practice/%d/%d"%[get_instance_id(),focus]
		current.erase("heat")
		view.bind_surface(room,camera,appliance)
		var shift:Vector2=host.area.size-view.size
		view.size=host.area.size
		for i in 2:view.buttons[i].position+=shift
		view.flip_button.position+=shift
		view.preview_id=current.preview
		view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.caption.text=view.instruction
	host.note.size.x=952
	host.note.text=data.challenge.assist+host.practice_target(data.challenge)
	host.status.text=host.ui.training_status()
	redraw_rack()

func store_view() -> void:
	var current: Dictionary=pans[focus]
	current.note=host.note.text
	current.width=host.note.size.x
	current.retry=host.again.visible
	if is_instance_valid(host.advance):
		current.advance=host.advance.visible
		current.next=host.advance.text
		host.advance.hide()
	current.view.hide()
	current.drawer.hide()

func switch_to(entry: Dictionary) -> void:
	if host.busy or focus==int(entry.slot):return
	if not pans[int(entry.slot)].has("view"):
		request(int(entry.slot))
		return
	store_view()
	focus=int(entry.slot)
	var current: Dictionary=pans[focus]
	host.selection=current.selection.duplicate()
	host.workspace=current.view
	host.sample=current.sample
	host.outcome=current.outcome
	host.workspace.show()
	if host.workspace._down_at>=0:reference.present(host.sample.challenge)
	else:reference.hide()
	current.drawer.visible=current.drawer.protein!="" and not current.outcome and host.workspace._down_at<0
	host.caption.text=host.workspace.instruction
	host.note.size.x=current.width
	host.note.text=current.note
	host.status.text=host.ui.training_status()
	host.again.visible=current.retry
	if is_instance_valid(host.advance):
		host.advance.visible=current.advance
		host.advance.text=current.next
	redraw_rack()

func request(slot: int=-1,restarting:=false) -> void:
	if host.busy:return
	host.busy=true
	# Keep the current station drawn and its heat advancing until the
	# replacement is ready. A failed offer leaves the old controls intact.
	reset.disabled=true
	host.again.disabled=true
	if is_instance_valid(host.advance):host.advance.disabled=true
	var selection: Dictionary=pans[slot].selection if slot>=0 else (initial if restarting else host.selection)
	var body: Dictionary={"shiftId":host.ui.game.current_shift_id,"kind":"sear","roleId":host.role,
		"requestId":Crypto.new().generate_random_bytes(16).hex_encode()}.merged(selection)
	host.ui.game.api.post_json(host.ROUTE,body,offered.bind(slot,restarting))

func offered(ok: bool,data: Dictionary,_code: int,slot: int,restarting: bool) -> void:
	host.busy=false
	reset.disabled=false
	host.again.disabled=false
	if is_instance_valid(host.advance):host.advance.disabled=false
	if not ok:
		if restarting:
			# The previous pans have already been cancelled.
			exit_station()
			return
		host.selection=pans[focus].selection.duplicate()
		host.caption.text=data.get("error",{}).get("message","Couldn’t set up this dish.")
		if is_instance_valid(host.advance) and not host.outcome.is_empty() and host.outcome.get("success") and int(host.selection.get("phase",0))+1<host.sample.phaseCount:
			host.advance.show()
		return
	if restarting:
		prepare(data)
		return
	if slot>=0:
		store_view()
		focus=slot
		host.selection=pans[slot].selection.duplicate()
	install(data)
	if slot>=0 and pans[focus].drawer.available():operate()

func operate() -> void:
	if host.busy or host.workspace._done:return
	if not pans[focus].drawer.available():return
	host.busy=true
	var body: Dictionary={"shiftId":host.ui.game.current_shift_id,"kind":"sear","roleId":host.role,"example":host.sample.example}
	pending_since=Time.get_ticks_msec()
	if host.workspace._down_at<0:
		body.startCooking=true
		host.ui.game.api.post_json(host.ROUTE,body,started)
	else:
		body.inputs=[0,roundi(absf(host.workspace.turn_degrees)),host.workspace.flips]
		host.ui.game.api.post_json(host.ROUTE,body,graded)

func started(ok: bool,data: Dictionary,_code: int) -> void:
	host.busy=false
	if not ok:
		host.note.text=data.get("error",{}).get("message","Try starting the food again.")
		return
	var delay:=floori((Time.get_ticks_msec()-pending_since)*.5)
	pans[focus].drawer.hide()
	reference.present(host.sample.challenge)
	host.workspace.show_pan(float(data.panScale),int(data.heatedMs)+delay)
	host.note.text=host.sample.challenge.assist+host.practice_target(host.sample.challenge)
	redraw_rack()

func graded(ok: bool,data: Dictionary,code: int) -> void:
	if ok:
		host.workspace.finish_pan()
		pans[focus].outcome=data
	host.feedback(ok,data,code,host.area)
	redraw_rack()

func sync_surface(delta:float) -> void:
	camera.update(delta)
	if not camera.active:return
	var grill=room.iso.grill
	for i in pans.size():
		var item:Dictionary=pans[i]
		if not item.has("preview") or not item.drawer.available():continue
		var pan=item.view
		var heat:float=pan._elapsed/Station.BROWNING_UNITS if pan._down_at>=0 or item.outcome else -1.
		var level:=roundi(heat*12.)
		if level!=item.get("heat") or not grill.previews.has(item.preview):
			grill.preview(room.iso.placed[appliance],positions[i],item.preview,item.sample.challenge.recipe,heat,int(item.selection.get("phase",0)))
			item.heat=level
		if pan.crosshatch or pan.technique=="onion":grill.turn(item.preview,pan.turn_degrees)
	# Training still uses the server's roll, just as the original 2D board
	# does. A missed cue leaves the manual check available.
	var challenge:Dictionary=host.sample.challenge
	var rank:=clampi(int(challenge.get("senseRank",0)),0,3)
	var remaining:=int(challenge.target)-int(host.workspace._elapsed)
	var tolerance:=int(challenge.tolerance)
	host.workspace.pan_cue=""
	if host.workspace._down_at>=0 and int(challenge.get("senseRoll",100))<Station.SENSE_CHANCE[rank] and remaining>=-tolerance and remaining<=tolerance+Station.SENSE_LEAD_MS[rank]:
		host.workspace.pan_cue="Ready to finish" if remaining<=tolerance else "Almost ready"
	host.workspace.project_burners()

func _process(delta: float) -> void:
	if not is_instance_valid(host) or not is_instance_valid(host.workspace):return
	if not pans[focus].has("view"):return
	if camera.active:sync_surface(delta)
	for i in pans.size():
		var item: Dictionary=pans[i]
		if not item.has("view") or item.view._down_at<0:continue
		var challenge: Dictionary=item.sample.challenge
		var slot: Dictionary=host.workspace.grill[i]
		slot.heat=item.view._elapsed/Station.BROWNING_UNITS
		slot.rotation=item.view.turn_degrees
		if item.view._elapsed>=int(challenge.target+challenge.tolerance+300):
			slot.cue="Burnt"
		host.workspace.queue_redraw()

func redraw_rack() -> void:
	var view=host.workspace
	if view._down_at<0 and not view._done:
		view.buttons[0].disabled=not pans[focus].drawer.available()
		if camera.active:view.buttons[0].text="Pick a cut" if view.buttons[0].disabled else view.action_caption(false)
	view.grill.clear()
	view.grill_focus=focus
	for i in pans.size():
		var item: Dictionary=pans[i]
		var slot:={"focus":i==focus,"menu":item.selection,"phase":item.selection.get("phase",0)}
		if item.selection.has("practiceMainId"):slot.menu={"menuId":item.selection.practiceMainId}
		if item.has("view"):
			var sample: Dictionary=item.sample
			var recipe: Dictionary=sample.challenge.recipe
			slot.menu={"menuId":recipe.id,"course":recipe.course,"tomato":Station.Recipe.is_tomato(recipe)}
			slot.duration=sample.challenge.target*sample.panScale/1000.
			slot.ticket={"slot":i}
			slot.needs_cut=not item.drawer.available()
			if item.view._down_at>=0:slot.owner="Cooking"
			if item.outcome:
				slot.owner="Finished"
				slot.result="%d%% match"%int(item.outcome.get("matchPercent",0)) if item.outcome.get("success") else "Try again"
				slot.heat=item.view._elapsed/Station.BROWNING_UNITS
				slot.rotation=item.view.turn_degrees
		else:slot.offer={"slot":i}
		if camera.active:
			slot.position=positions[i]
			var label:String=slot.menu.menuId.capitalize()
			for entry in host.house_menu.get("choices",[]):
				if entry.id==slot.menu.menuId:label=entry.label
			if item.has("sample"):label=Station.Recipe.plate_name(item.sample.challenge.recipe)
			var b:=selectors[i]
			b.text=("%d   "%positions[i] if item.has("view") else "+   ")+slot.get("result",label)
			b.tooltip_text=label
			UI.skin(b,host.LIME if i==focus else host.PALE,host.INK,host.WHITE,20)
		view.grill.append(slot)
	view.arrange_grill()
	if camera.active:sync_surface(0.)
	view.queue_redraw()

func reset_grill() -> void:
	if host.busy:return
	cancel(true)

func leave() -> void:
	cancel(false)

func cancel(restarting: bool) -> void:
	host.busy=true
	reset.disabled=true
	host.ui.game.api.post_json(host.ROUTE,{"shiftId":host.ui.game.current_shift_id,"cancelCooking":true},cancelled.bind(restarting))

func cancelled(ok: bool,data: Dictionary,_code: int,restarting: bool) -> void:
	host.busy=false
	reset.disabled=false
	if not ok:
		host.note.text=data.get("error",{}).get("message","Choose Back to retry.")
		return
	if restarting:
		request(-1,true)
		return
	exit_station()

func exit_station() -> void:
	set_process(false)
	close_surface()
	reset.hide()
	reset.queue_free()
	reference.queue_free()
	host.again.tooltip_text=""
	host.selection=initial.duplicate()
	host.selection.erase("practiceMainId")
	host.cooking=null
	host.leave()
	queue_free()
