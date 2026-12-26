extends Panel
## All input is projected against the unit used by the player. The server
## owns the pour clock and commits the drink only when a pad is selected.
const UI=preload("res://scripts/atlas_ui.gd")
const Camera=preload("res://scripts/tap_camera.gd")
const Art=preload("res://scripts/dispenser_art.gd")
var camera:=Camera.new()
var hud
var unit:=""
var options:Array=[]
var lines:Array[Button]=[]
var pads:Array[Button]=[]
var extras:Array[Button]=[]
var hint:Label
var rinse:Button
var request:=""
var task:=""
var committing:=""
var pressed:=-1
var held_ms:=0
var closed:=false
var selecting:=false
var auto_place:=-1
var disabled_pads:={}
var alert:=""
var reveal:=""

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
	hud.room.set_meta("overhead_grill",true)
	hud.game.realtime.command_acknowledged.connect(_ack)
	hud.game.realtime.command_rejected.connect(_reject)
	for i in camera.count:
		var b:=UI.button(self,Rect2(),str(i+1),_release.bind(i),15)
		b.focus_mode=Control.FOCUS_NONE
		b.button_down.connect(_start.bind(i))
		b.button_up.connect(_release.bind(i))
		b.mouse_entered.connect(_select.bind(i))
		b.disabled=i>=options.size()
		b.visible=false
		var tint:=Color(Art.HUES[i])
		UI.skin(b,tint.darkened(.25),Color("f9e8bc"),tint,12)
		lines.append(b)
	for i in 8:
		var b:=UI.button(self,Rect2(),str(i+1),_place.bind(i),19)
		b.mouse_entered.connect(_target.bind(i))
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
	var leave:=UI.button(self,Rect2(18,14,112,42),"Back",hud._close_picker,18)
	leave.name="Back"
	rinse=UI.button(self,Rect2(16,74,112,44),"Empty",_reset,17)
	rinse.hide()
	hint=UI.text(self,Rect2(),"",20,Color.WHITE,750,HORIZONTAL_ALIGNMENT_CENTER)
	hint.add_theme_constant_override("outline_size",7)
	hint.add_theme_color_override("font_outline_color",Color("071322"))
	sync()
	return true

func sync() -> void:
	disabled_pads.clear()
	if camera.gun:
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
	if request or task or pressed>=0 or selecting or i>=options.size():return
	camera.tap=i
	reveal=str(options[i].label)
	alert=""

func _start(i:int) -> void:
	if closed or request or task or pressing() or selecting or committing or i>=options.size():return
	if disabled_pads.size()>=8:
		alert="Pickup rail full. Clear a spot first."
		return
	_select(i)
	pressed=Time.get_ticks_msec()
	held_ms=0
	request=hud.game.realtime.send_command("floor.pour",hud.game.current_shift_id,{"stationId":unit,"line":i,"drink":options[i].id})
	get_tree().call_group("rro_audio","play_effect","pour")

func pressing() -> bool:
	return pressed>=0

func _release(i:int) -> void:
	if not pressing() or camera.tap!=i:return
	held_ms=clampi(Time.get_ticks_msec()-pressed,0,5000)
	pressed=-1
	get_tree().call_group("rro_audio","end_pour")
	if held_ms<80:
		_reset()
		alert="Hold the tap to fill the glass."
		return
	selecting=true
	camera.placing=true
	get_tree().call_group("rro_audio","play_effect","glass")

func _target(i:int) -> void:
	if not committing and not disabled_pads.has(i):camera.pad=i

func _place(i:int) -> void:
	if committing or not selecting or disabled_pads.has(i):return
	camera.pad=i
	auto_place=i
	alert=""

func _commit() -> void:
	if auto_place<0 or not task or committing:return
	for job in hud.data.tasks:
		if job.id!=task or not job.get("steps"):continue
		var step:Dictionary=job.steps[0]
		var part:={"action":step.actions[0],"elapsedMs":held_ms,"inputs":[0,held_ms]}
		committing=hud.game.realtime.send_command("task.action",hud.game.current_shift_id,{"taskId":task,"phase":0,"tapSlot":auto_place+1,"pours":[part]})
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
		hud._close_picker()
		hud.game.show_status("Drink on spot %d   ·   %s"%[camera.pad+1,options[camera.tap].label])

func _reject(id:String,message:String) -> void:
	if id==request:
		request=""
		_reset()
	elif id==committing:
		committing=""
		auto_place=-1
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
	selecting=false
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
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and pressing():_reset()

func _process(delta:float) -> void:
	if closed:return
	camera.update(delta)
	if not camera.active:
		hud._close_picker()
		return
	if not camera.settled:return
	var local:=get_global_transform_with_canvas().affine_inverse()
	var can_dispense:=is_zero_approx(camera.transition) and not selecting
	var spacing:=(local*camera.point(0)).distance_to(local*camera.point(1))
	for i in lines.size():
		var b:=lines[i]
		b.visible=can_dispense
		if not can_dispense:continue
		var span:=minf(spacing*.91,62.)
		b.size=Vector2(span,minf(span if camera.gun else 57.,57.))
		b.position=local*camera.point(i)-b.size*.5
		b.add_theme_font_size_override("font_size",clampi(int(span*.39),12,19))
		var name_in:String=options[i].label if i<options.size() else "—"
		b.text=name_in if span>float(name_in.length())*10. else str(i+1)
		b.tooltip_text=name_in
	for i in extras.size():
		var b:=extras[i]
		b.visible=can_dispense and not pressing()
		var cols:=maxi(1,floori((size.x-24.)/168.))
		b.size=Vector2(160,40)
		b.position=Vector2(12+(i%cols)*168,size.y-52-floorf(float(i)/cols)*46.)
	for i in pads.size():
		var b:=pads[i]
		b.visible=selecting and camera.transition>.98 and not disabled_pads.has(i)
		if not b.visible:continue
		var span:=clampf(size.y*.084,28.,66.)
		b.size=Vector2(span,span)
		b.position=local*camera.anchor(camera.pad_pos(i))-b.size*.5
	rinse.visible=selecting and not committing
	hint.position=Vector2(144,12)
	hint.size=Vector2(size.x-288,48)
	if pressing():
		held_ms=Time.get_ticks_msec()-pressed
		if held_ms>=5000:_release(camera.tap)
	if camera.tap<options.size():
		var drink:Dictionary=options[camera.tap]
		var ratio:=held_ms/maxf(1.,float(drink.ml)*drink.msPerMl)
		camera.fill(ratio/1.28,1./1.28,.036,Color(drink.color),pressing(),ratio>1.06)
	if alert:hint.text=alert
	elif committing or auto_place>=0:hint.text="Setting down "+reveal+"…"
	elif selecting:hint.text=reveal+"   ·   Choose an empty spot"
	elif pressing():hint.text=reveal+"   ·   Release at the line"
	else:hint.text=(reveal+"   ·   " if reveal else "")+"Hold a tap to pour"
	_commit()
