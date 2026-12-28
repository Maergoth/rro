extends Panel
## All input is projected against the unit used by the player. The server
## owns the pour clock and commits the drink on pickup or placement.
const UI=preload("res://scripts/atlas_ui.gd")
const Camera=preload("res://scripts/tap_camera.gd")
const Art=preload("res://scripts/dispenser_art.gd")
const Clearance=preload("res://scripts/shift_clearance.gd")
const Hand=preload("res://scripts/drink_hand.gd")
var camera:=Camera.new()
var hud
var unit:=""
var options:Array=[]
var lines:Array[Button]=[]
var pads:Array[Button]=[]
var extras:Array[Button]=[]
var hint:Label
var measure:Label
var back:Button
var rinse:Button
var request:=""
var task:=""
var committing:=""
var pressed:=-1
var held_ms:=0
var missed_ms:=0
var limit_ms:=5000
var available:Dictionary={}
var closed:=false
var selecting:=false
var auto_place:=-1
var carry:=false
var dragging:=false
var cursor:=Vector2.ZERO
var hand:=Rect2()
var grip:=Vector2.ZERO
var grip_radius:=0.
var face:=UI.font(740)
var disabled_pads:={}
var alert:=""
var reveal:=""
var scooping:=false
var loaded:=false
var ice_scoops:=0
var choosing_ice:=false

func start(owner_hud,station:Dictionary,gun:bool) -> bool:
	hud=owner_hud
	unit=station.objectId
	camera.gun=gun
	camera.count=station.get("capacity",4)
	camera.tap=0
	options=hud.data.get("softDrinks",[]).slice(0,camera.count)
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not camera.begin(hud.room,unit,Rect2(Vector2.ZERO,size)):return false
	if gun:
		choosing_ice=true
		camera.show_ice(true)
	hud.room.set_meta("overhead_grill",true)
	hud.game.realtime.command_acknowledged.connect(_ack)
	hud.game.realtime.command_rejected.connect(_reject)
	for i in camera.count:
		var b:=UI.button(self,Rect2(),str(i+1),_release.bind(i),15)
		b.focus_mode=Control.FOCUS_NONE
		b.button_down.connect(_start.bind(i))
		# Godot releases GUI focus when the physical gun leaves its dock.
		# Only the mouse release in _input should put it down.
		if not gun:b.button_up.connect(_release.bind(i))
		b.mouse_entered.connect(_select.bind(i))
		b.mouse_exited.connect(_deselect.bind(i))
		b.disabled=i>=options.size()
		b.visible=false
		var tint:=Color(Art.HUES[i])
		UI.skin(b,tint.darkened(.25),Color("f9e8bc"),tint,12)
		lines.append(b)
	for i in 8:
		var b:=UI.button(self,Rect2(),str(i+1),_place.bind(i),19)
		b.visible=false
		UI.skin(b,Color("0b2836b0"),Color("9bd8c6"),Color("198d83"),25)
		pads.append(b)
	# Specialty recipes still use their own measured mixing and brewing steps.
	if not gun:
		for drink in hud.data.get("pourMenu",[]):
			if hud.data.get("softDrinks",[]).any(func(t):return t.id==drink.id):continue
			var b:=UI.button(self,Rect2(),drink.label,_special.bind(drink.id),16)
			b.clip_text=true
			b.tooltip_text=drink.label
			extras.append(b)
	back=UI.button(self,Rect2(18,14,112,42),"Back",hud._close_picker,18)
	back.name="Back"
	rinse=UI.button(self,Rect2(16,74,112,44),"Empty",_reset,17)
	rinse.hide()
	hint=readout(17)
	measure=readout(18)
	layout_controls()
	sync()
	return true

func readout(pt:int) -> Label:
	var label:=UI.text(self,Rect2(),"",pt,Color.WHITE,750,HORIZONTAL_ALIGNMENT_CENTER)
	label.mouse_filter=MOUSE_FILTER_IGNORE
	var skin:=UI.box(Color("071c29ed"),Color("699490"),10)
	skin.set_content_margin_all(8)
	label.add_theme_stylebox_override("normal",skin)
	label.hide()
	return label

func layout_controls() -> Vector2:
	var bounds:=Clearance.band(self,hud.game)
	back.position.y=maxf(12.,bounds.x)
	rinse.position.y=back.position.y+back.size.y+8.
	return bounds

func follow(point:Vector2,bounds:Vector2) -> void:
	# Stay off the pointer, selected nozzle and glass. Work in the same
	# local space as the controls even with a scaled or relocated header.
	hint.visible=not hint.text.is_empty()
	var font:=hint.get_theme_font("font")
	var width:=font.get_string_size(hint.text,HORIZONTAL_ALIGNMENT_LEFT,-1,hint.get_theme_font_size("font_size")).x
	hint.size=Vector2(minf(size.x-16.,ceilf(width)+22.),40.)
	var x:=point.x+26.
	if x+hint.size.x>size.x-8.:x=point.x-hint.size.x-26.
	var y:=point.y-hint.size.y-30.
	if y<bounds.x:y=point.y+30.
	hint.position=Vector2(clampf(x,8.,maxf(8.,size.x-8.-hint.size.x)),clampf(y,bounds.x,maxf(bounds.x,bounds.y-hint.size.y)))

func sync() -> void:
	disabled_pads.clear()
	if camera.gun:
		available.clear()
		for item in hud.data.get("bar",{}).get("inventory",[]):
			available[item.id]=int(item.available)
		for glass in hud.data.get("bar",{}).get("ready",[]):
			if glass.wellId==unit:disabled_pads[int(glass.slot)-1]=true
	else:
		var other:=0
		for job in hud.data.get("tasks",[]):
			var c:Dictionary=job.context
			if not hud._drink_pickup(job) or c.get("barWell") or c.get("dispenserId",unit)!=unit:continue
			if c.get("dispensedSlot"):disabled_pads[int(c.dispensedSlot)-1]=true
			else:other+=1
		for i in 8:
			if other and not disabled_pads.has(i):
				disabled_pads[i]=true
				other-=1

func _special(drink:String) -> void:
	if not request and not task and not committing:hud._pour(drink)

func _select(i:int) -> void:
	if camera.held or request or task or pressed>=0 or selecting or i>=options.size():return
	camera.tap=i
	reveal=str(options[i].label)
	alert=""

func _deselect(i:int) -> void:
	if i==camera.tap and not (camera.held or pressing() or selecting or task or request):reveal=""

func remaining() -> int:
	if not camera.gun or camera.tap>=options.size():return -1
	var id:String=options[camera.tap].id
	return available.get("sparkling-water" if id=="sparkling" else id,-1)

func _start(i:int) -> void:
	if closed or request or task or pressing() or selecting or committing or scooping or i>=options.size():return
	_select(i)
	if camera.gun:
		var stock:=remaining()
		if stock>=0 and stock<options[i].ml:
			alert="%s   ·   %d ml left. Replace the pack at the bar."%[reveal,stock]
			return
		limit_ms=mini(5000,floori(stock*options[i].msPerMl)) if stock>=0 else 5000
		# Taking the gun directly skips the ice. Keep the projection stable
		# during the pour if the player grabbed it from the wider view.
		choosing_ice=false
		camera.held=true
		return
	_begin_stream()

func _begin_stream() -> void:
	if pressing() or held_ms+missed_ms>=limit_ms:return
	pressed=Time.get_ticks_msec()
	if not request and not task:
		request=hud.game.realtime.send_command("floor.pour",hud.game.current_shift_id,{"stationId":unit,"line":camera.tap,"drink":options[camera.tap].id})
	get_tree().call_group("rro_audio","play_effect","soda_pour")

func pressing() -> bool:
	return pressed>=0

func _meter() -> void:
	if not pressing():return
	var now:=Time.get_ticks_msec()
	var dt:=clampi(now-pressed,0,limit_ms-held_ms-missed_ms)
	pressed=now
	if not camera.gun or camera.aimed:held_ms+=dt
	else:missed_ms+=dt

func _stop_stream() -> void:
	if not pressing():return
	_meter()
	pressed=-1
	get_tree().call_group("rro_audio","end_pour")

func _ice_problem() -> String:
	var state:Dictionary=hud.data.get("bar",{}).get("ice",{}).get(unit,{})
	if int(state.get("crackedAt",0))>0:return "Glass in ice. Clear the well before scooping."
	if int(state.get("remaining",1))<1:return "Ice bin empty. Refill from the kitchen."
	return ""

func _choose_ice(units:int) -> void:
	choosing_ice=false
	ice_scoops=units
	camera.set_ice(units)
	camera.show_ice(false)
	alert=""
	reveal=""

func _scoop_input(event:InputEventMouse) -> bool:
	if not choosing_ice or not camera.settled or camera.ice_transition<.99 or camera.transition>0.:return false
	var at:=event.position
	if not scooping:
		if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:return false
		if camera.on_tool("cup",at):
			_choose_ice(0)
			return true
		if not camera.on_tool("scoop",at) and not camera.on_tool("ice",at):return false
		alert=_ice_problem()
		if alert:return true
		scooping=true
		loaded=false
	if camera.on_tool("ice",at):loaded=true
	camera.carry_tool("scoop",at,loaded)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		alert=_ice_problem()
		var success:=loaded and alert.is_empty() and camera.on_tool("rim",at)
		camera.release_tool("scoop",success)
		scooping=false
		loaded=false
		if success:
			_choose_ice(1)
			get_tree().call_group("rro_audio","play_effect","glass")
		elif not alert:alert="Drag through the ice and release over the rim."
	return true

# Project the actual glass into local space. While dragging it remains
# upright and follows the cursor in 3D, clear of the rail and other cups.
func _pickup(bounds:Vector2,local:Transform2D) -> void:
	var span:=clampf(size.y*.12,72.,108.)
	hand=Rect2(size.x-span-28.,bounds.y-span-24.,span,span)
	var cup:=camera.cup
	var half_height:Vector3=Vector3.UP*camera.HEIGHT*.5
	var center:Vector3=cup.position+half_height
	grip=local*camera.anchor(center)
	var edge:=local*camera.anchor(center+Vector3(.045,0,0))
	grip_radius=maxf(26.,grip.distance_to(edge)+6.)
	if dragging or carry:
		var view=hud.room.iso
		var at:Vector2=local.affine_inverse()*(hand.get_center() if carry else cursor)
		var pixel:Vector2=view.get_global_transform_with_canvas().affine_inverse()*at
		pixel*=Vector2(view.viewport_3d.size)/view.size.max(Vector2.ONE)
		var lens:Camera3D=view.lens
		var depth:float=-lens.to_local(cup.get_parent().to_global(center)).z
		cup.global_position=lens.project_position(pixel,maxf(.24,depth-.18))-cup.get_parent().global_basis*half_height
	queue_redraw()

func _glass_input(event:InputEventMouse) -> bool:
	if not selecting or camera.transition<.99 or committing or carry or auto_place>=0:return false
	var at:=get_global_transform_with_canvas().affine_inverse()*event.position
	if dragging and event is InputEventMouseMotion:
		cursor=at
		return true
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return false
	if event.pressed:
		if grip.distance_to(at)>grip_radius:return false
		dragging=true
		cursor=at
		alert=""
		return true
	if not dragging:return false
	dragging=false
	if Hand.hit(hand,at):
		carry=true
	elif camera.on_tool("sink",event.position):
		camera.drain_glass()
		_reset()
		alert="Glass emptied."
	else:
		for i in pads.size():
			if pads[i].visible and pads[i].get_rect().has_point(at):
				_place(i)
				return true
		alert="Drop on your hand or a free pad."
	return true

func _draw() -> void:
	if not selecting or camera.transition<.99:return
	Hand.draw(self,hand,face,carry or (dragging and Hand.hit(hand,cursor)))
	if not dragging and not carry and not committing and auto_place<0:
		draw_circle(grip,grip_radius,Color("ffd178"),false,2.,true)

func _input(event:InputEvent) -> void:
	if closed or not event is InputEventMouse:return
	if _glass_input(event) or _scoop_input(event):
		get_viewport().set_input_as_handled()
		return
	if not camera.held:return
	if event is InputEventMouseMotion:
		_meter()
		camera.aim_at(event.position)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			if event.pressed:
				camera.aim_at(event.position)
				_begin_stream()
			else:_stop_stream()
			get_viewport().set_input_as_handled()
		elif event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			_release(camera.tap)

func _release(i:int) -> void:
	if camera.tap!=i or not (camera.held if camera.gun else pressing()):return
	_stop_stream()
	camera.dock()
	if held_ms<80:
		_reset()
		alert="Drag to the rim and hold right-click to pour." if camera.gun else "Hold the tap to fill the glass."
		return
	selecting=true
	if camera.gun:camera.show_ice(false)
	camera.placing=true
	get_tree().call_group("rro_audio","play_effect","glass")

func _place(i:int) -> void:
	if committing or carry or not selecting or disabled_pads.has(i):return
	camera.pad=i
	auto_place=i
	alert=""

func _commit() -> void:
	if (auto_place<0 and not carry) or not task or committing:return
	for job in hud.data.tasks:
		if job.id!=task or not job.get("steps"):continue
		var step:Dictionary=job.steps[0]
		var part:={"action":step.actions[0],"elapsedMs":held_ms+missed_ms,"inputs":[0,held_ms]}
		var payload:={"taskId":task,"phase":0,"pours":[part]}
		if carry:payload.destination="carry"
		else:payload.tapSlot=auto_place+1
		if camera.gun:payload.iceScoops=ice_scoops
		committing=hud.game.realtime.send_command("task.action",hud.game.current_shift_id,payload)
		auto_place=-1
		return

func _ack(id:String,result:Dictionary) -> void:
	if closed:return
	if id==request:
		request=""
		task=str(result.taskId)
	elif id==committing:
		committing=""
		task=""
		var label:String=options[camera.tap].label
		var feedback:="Carrying "+label if carry else "Drink on spot %d   ·   %s"%[camera.pad+1,label]
		hud._close_picker()
		hud.game.show_status(feedback)

func _reject(id:String,message:String) -> void:
	if closed:return
	if id==request:
		request=""
		_reset()
	elif id==committing:
		committing=""
		auto_place=-1
		carry=false
		camera.pad=-1
	else:return
	alert=message

func _reset() -> void:
	if committing:return
	if pressing():get_tree().call_group("rro_audio","end_pour")
	if task: hud.game.realtime.send_command("task.release",hud.game.current_shift_id,{"taskId":task})
	request=""
	task=""
	pressed=-1
	held_ms=0
	missed_ms=0
	camera.dock()
	if camera.gun:
		scooping=false
		loaded=false
		ice_scoops=0
		choosing_ice=true
		camera.clear_ice()
	selecting=false
	dragging=false
	carry=false
	grip_radius=0.
	queue_redraw()
	auto_place=-1
	camera.placing=false
	camera.pad=-1
	alert=""

func leave() -> void:
	if closed:return
	closed=true
	if is_instance_valid(hud) and is_instance_valid(hud.room):
		if is_instance_valid(hud.game) and is_instance_valid(hud.game.realtime):_reset()
		hud.room.set_meta("overhead_grill",false)
	camera.finish()

func _exit_tree() -> void:
	leave()

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		dragging=false
		if pressing() or camera.held or scooping:_reset()

func _process(delta:float) -> void:
	if closed:return
	camera.update(delta)
	if not camera.active:
		hud._close_picker()
		return
	var bounds:=layout_controls()
	if not camera.settled:return
	var local:=get_global_transform_with_canvas().affine_inverse()
	var can_dispense:=is_zero_approx(camera.transition) and not selecting and not camera.held and camera.offset==Vector3.ZERO and not scooping
	if camera.gun and camera.ice_transition>0. and camera.ice_transition<1.:can_dispense=false
	var spacing:=(local*camera.point(0)).distance_to(local*camera.point(1))
	var row_spacing:=absf((local*camera.point(0)).y-(local*camera.point(camera.count>>1)).y) if camera.gun else 0.
	for i in lines.size():
		var b:=lines[i]
		b.visible=can_dispense
		if not can_dispense:continue
		var span:=minf(spacing*.91,62.)
		var height:=minf(row_spacing*.89,span) if camera.gun else 57.
		b.add_theme_font_size_override("font_size",clampi(int(minf(height,span)*.39),12,19))
		var name_in:String=options[i].label if i<options.size() else "—"
		# The wide ice view uses only the colored physical buttons. Number
		# labels would force a minimum height larger than the actual row.
		b.text="" if height<20. else name_in if span>float(name_in.length())*10. else str(i+1)
		b.size=Vector2(span,height)
		b.position=local*camera.point(i)-b.size*.5
	for i in extras.size():
		var b:=extras[i]
		b.visible=can_dispense and not pressing()
		var cols:=maxi(1,floori((size.x-24.)/168.))
		b.size=Vector2(160,40)
		b.position=Vector2(12+(i%cols)*168,bounds.y-52-floorf(float(i)/cols)*46.)
	for i in pads.size():
		var b:=pads[i]
		b.visible=selecting and camera.transition>.98 and not disabled_pads.has(i)
		if not b.visible:continue
		var span:=clampf(size.y*.084,28.,66.)
		b.size=Vector2(span,span)
		b.position=local*camera.anchor(camera.pad_pos(i))-b.size*.5
	rinse.visible=(selecting or (ice_scoops>0 and not camera.held)) and not committing
	measure.hide()
	if pressing():
		_meter()
		if held_ms+missed_ms>=limit_ms:_release(camera.tap)
	if camera.tap<options.size():
		var drink:Dictionary=options[camera.tap]
		var ratio:=held_ms/maxf(1.,float(drink.ml)*drink.msPerMl)
		camera.pour(ratio,Color(drink.color),pressing())
		if camera.gun and camera.held:
			measure.text="%d / %d ml"%[roundi(ratio*drink.ml),drink.ml]
			measure.size=Vector2(164,40)
			measure.add_theme_color_override("font_color",Color("ff9778") if ratio>1.06 else Color("aff367") if ratio>=.94 else Color.WHITE)
			var foot:Vector2=local*camera.anchor(Art.CUP)
			measure.position=Vector2(foot.x-82.,minf(foot.y+12.,bounds.y-42.))
			measure.show()
	if selecting and camera.transition>=.99:_pickup(bounds,local)
	if alert:hint.text=alert
	elif carry:hint.text="Picking up "+reveal+"…"
	elif committing or auto_place>=0:hint.text="Setting down "+reveal+"…"
	elif dragging and camera.on_tool("sink",get_global_transform_with_canvas()*cursor):hint.text="Release to empty the glass"
	elif selecting:hint.text=reveal+"   ·   Drag glass to hand" + (" or an empty pad" if disabled_pads.size()<8 else "")
	elif scooping:hint.text="Release over the rim" if loaded else "Scoop through the ice"
	elif choosing_ice:
		if reveal:hint.text=reveal+" without ice"
		else:hint.text="Drag ice to the rim or tap the empty glass for no ice."
	elif camera.held:
		hint.text=reveal+"   ·   "+("Aim at the rim" if not camera.aimed else "Release right to stop" if pressing() else "Release left to place" if held_ms else "Hold right-click to pour")
	elif pressing():hint.text=reveal+"   ·   Release at the line"
	elif camera.gun:
		var stock:=remaining()
		hint.text=(reveal+("   ·   %d ml left"%stock if stock>=0 else "")+"   ·   " if reveal else "")+"Left-drag a button to the glass"
	else:hint.text=(reveal+"   ·   " if reveal else "")+"Hold a tap to pour"
	follow(get_local_mouse_position(),bounds)
	_commit()
