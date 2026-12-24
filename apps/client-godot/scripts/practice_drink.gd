extends Control
## Stage the entire glass at a private copy of the drinks station. Only Keep
## submits to the practice route, never floor.pour, task.action or bar.keep.
const UI=preload("res://scripts/atlas_ui.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
const Fountain=preload("res://scripts/fountain_pour.gd")
const Brewer=preload("res://scripts/hot_brew.gd")
const MISS:=Color("ac392e")
var host
var counter:=Control.new()
var studio:=preload("res://scripts/bar_training.gd").new()
var camera:=preload("res://scripts/fountain_camera.gd").new()
var pours:Array=[]
var steps:Array[Dictionary]=[]
var targets:Array[Label]=[]
var readings:Array[Label]=[]
var keep:Button
var redo:Button
var progress:Label
var submitted:=false
var last_sample:=-50

func setup(screen) -> void:
	host=screen
	var first:Dictionary=host.sample.challenge
	steps.append(first)
	for part:Dictionary in host.sample.drink.more:
		var step:=first.merged(part,true)
		step.recipe=first.recipe.merged({"phase":steps.size()},true)
		steps.append(step)
	host.heading.text="Make a drink   ·   "+str(first.recipe.drink)
	host.note.size.x=952
	UI.place(self,counter,Rect2(0,0,660,460))
	counter.add_child(studio)
	var room=host.ui.game.get("current_floor")
	var library=room.iso.library if is_instance_valid(room) and is_instance_valid(room.iso) else preload("res://runtime3d/library.gd").new()
	studio.setup(library)
	camera.begin_training(studio)
	var slip:Panel=host.ui.panel(self,Rect2(676,0,284,460),host.PALE,24)
	progress=host.ui.label(slip,Rect2(20,12,244,40),"",21,host.INK,860)
	var lines:=PackedStringArray()
	if first.has("brew"):
		lines.append("Water   ·   %d°C"%first.brew.temperatureC)
		if first.brew.has("pressure"):lines.append("Tamp   ·   %d%%"%first.brew.pressure)
		lines.append("Fill   ·   %d ml"%first.recipe.ml)
		if first.brew.has("steepMs"):lines.append("Steep   ·   %.2f s"%(first.brew.steepMs*.001))
	else:
		for part in first.mix.parts:lines.append("%s   ·   %d ml"%[part.label,part.ml])
	for i in lines.size():
		var y:=59+i*81
		var row:Panel=host.ui.panel(slip,Rect2(12,y,260,73),host.WHITE,14)
		targets.append(host.ui.label(row,Rect2(12,5,236,32),lines[i],17,host.INK,810))
		readings.append(host.ui.label(row,Rect2(12,35,236,30),"",16,host.MID,700))
	redo=host.ui.button(slip,Rect2(16,321,252,53),"Redo",_redo,host.WHITE,host.INK,18)
	redo.tooltip_text="Empty the entire glass and start again."
	keep=host.ui.button(slip,Rect2(16,386,252,56),"Keep drink   "+Bindings.shortcut(KEY_E),_keep,host.LIME,host.INK,19)
	keep.tooltip_text="Finish the drink to check your work."
	_redo()

func _redo() -> void:
	if host.busy or submitted:return
	pours.clear()
	keep.disabled=true
	redo.disabled=true
	host.again.hide()
	host.note.size.x=952
	host.outcome={}
	for line in readings:_reading(line,"Waiting",host.MID)
	_start_step()

func _start_step() -> void:
	if is_instance_valid(host.workspace):
		host.workspace.hide()
		host.workspace.queue_free()
	var index:=pours.size()
	var step:Dictionary=steps[index]
	var work=Brewer.new() if step.has("brew") else Fountain.new()
	host.workspace=work
	UI.place(counter,work,Rect2(Vector2.ZERO,counter.size))
	work.played.connect(_stage.bind(work),CONNECT_ONE_SHOT)
	work.setup(step,index)
	work.bind_fountain(camera)
	if step.has("brew"):
		work.guide.connect(host.caption.set_text)
		work.guide.connect(func(_instruction):redo.disabled=false)
		host.caption.text=work.instruction
		progress.text="Hot brewer"
		host.note.text="Check the temperature, technique and fill before keeping the drink."
	else:
		for button:Button in work.buttons:button.button_down.connect(redo.set_disabled.bind(false))
		var part:Dictionary=step.mix.parts[index]
		progress.text="Pour %d of %d"%[index+1,steps.size()]
		host.caption.text="Hold the %s tap. Release in the green band at %d ml."%[part.label,part.ml]
		host.note.text="Follow the recipe in order. Redo empties the whole glass."
		_reading(readings[index],"Ready to pour",host.GREEN)
	last_sample=-50
	set_process(true)

func _reading(line:Label,copy:String,tint:Color) -> void:
	if line.text==copy and line.get_theme_color("font_color")==tint:return
	line.text=copy
	line.add_theme_color_override("font_color",tint)

func _brew_readings(work:Brewer) -> void:
	var step:Dictionary=steps[0]
	var tea:bool=step.brew.has("steepMs")
	var heat:=absi(work._temp-int(step.brew.temperatureC))<=2
	_reading(readings[0],"%d°C"%work._temp,host.GREEN if heat else MISS)
	if not tea and work._stage>=Brewer.Stage.PRESS:
		var on_mark:=absi(work._press-int(step.brew.pressure))<=8
		_reading(readings[1],"%d%%"%work._press,host.GREEN if on_mark else MISS)
	if work._stage>=Brewer.Stage.FILL:
		var ml:=roundi(work._duration*float(step.recipe.ml)/step.target)
		var on_mark:=absi(work._duration-int(step.target))<=int(step.tolerance)
		_reading(readings[1 if tea else 2],"%d ml"%ml,host.GREEN if on_mark else MISS)
	if tea and work._stage>=Brewer.Stage.STEEP:
		var on_mark:=absi(work._immersion-int(step.brew.steepMs))<=int(step.tolerance)
		_reading(readings[2],"%.2f s"%(work._immersion*.001),host.GREEN if on_mark else MISS)

func _measure(slot:int,ms:int) -> void:
	var index:=pours.size()
	var step:Dictionary=steps[index]
	var tap:=int(step.mix.slots[slot])
	var part:Dictionary=step.mix.parts[tap]
	var caption:="%d ml"%roundi(ms/float(part.msPerMl))
	var on_mark:=absi(ms-int(step.target))<=int(step.tolerance)
	if tap!=index:caption+="   ·   Wrong tap"
	elif on_mark:caption+="   ·   On target"
	else:caption+="   ·   Short" if ms<step.target else "   ·   Over"
	_reading(readings[index],caption,host.GREEN if on_mark and tap==index else MISS)

func _process(_delta:float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(host.workspace):return
	var now:=Time.get_ticks_msec()
	if now-last_sample<50:return
	last_sample=now
	var work=host.workspace
	if work is Brewer:_brew_readings(work)
	elif work._press_at>=0:_measure(work._bottle,work._pour_ms)

func _stage(inputs:Array,work) -> void:
	if host.busy or submitted or host.workspace!=work or not work.is_visible_in_tree():return
	var ms:=int(inputs.back())
	var elapsed:=maxi(ms,Time.get_ticks_msec()-int(work._started))
	if work is Brewer:_brew_readings(work)
	else:
		_measure(inputs[0],ms)
		for tap in work.buttons:tap.hide()
	pours.append({"inputs":inputs,"elapsedMs":elapsed})
	if pours.size()<steps.size():
		_start_step()
		return
	set_process(false)
	progress.text="Check your drink"
	host.caption.text="Review the measures. Keep the drink for a score or redo the whole glass."
	host.note.text="Practice won’t send a glass to a guest or use any stock."
	keep.disabled=false

func _keep() -> void:
	if submitted or host.busy or keep.disabled or pours.size()!=steps.size():return
	submitted=true
	keep.disabled=true
	redo.disabled=true
	host.check_inputs(pours.duplicate(true))

func feedback(ok:bool,data:Dictionary) -> void:
	if not ok:
		if host.pending_grade:
			# A lost response may already have banked the grade. Resend
			# the same measures for that example before allowing a redo.
			host.caption.text="Retry the check to recover this drink’s score."
			return
		submitted=false
		redo.disabled=false
		keep.disabled=false
		host.again.text="New attempt"
		return
	keep.hide()
	redo.hide()
	progress.text="Passed" if data.success else "Try again"
	host.note.add_theme_color_override("font_color",host.GREEN if data.success else MISS)
	host.caption.text="Drink complete   ·   "+str(steps[0].recipe.drink) if data.success else "Check the missed measures and try the drink again."
	host.again.text="Make again" if data.success else "Retry drink"

func _unhandled_key_input(event:InputEvent) -> void:
	if not is_visible_in_tree() or not is_instance_valid(keep) or keep.disabled:return
	if is_instance_valid(host.ui.game.get("notebook")):return
	if event is InputEventKey and event.pressed and not event.echo and Bindings.code(event) in [KEY_E,KEY_ENTER,KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_keep()

func _notification(what:int) -> void:
	if what not in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:return
	if not is_visible_in_tree() or not is_instance_valid(host):return
	if host.workspace is Fountain and not host.workspace._done and host.workspace._press_at>=0:
		_redo()
		host.note.text="Pour interrupted. Start again with an empty glass."

func _exit_tree() -> void:
	camera.finish()
