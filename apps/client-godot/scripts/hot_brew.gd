extends Control
## Moving the dial, compressing grounds and dunking a bag stay local until
## Keep. Both the live counter and practice use the same projected controls.
signal played(inputs:Array)
signal guide(text:String)
const UI=preload("res://scripts/atlas_ui.gd")
const Machine=preload("res://scripts/brew_machine.gd")
const INK:=Color("102938f5")
const GOLD:=Color("ffda95")
const MINT:=Color("9ee98c")
const PAPER:=Color("fffbef")
enum Stage { HEAT, PRESS, FILL, STEEP, READY }
enum Grip { NONE, DIAL, HANDLE, PUMP, BAG }
var machine:=Machine.new()
var instruction:=""
var _started:=0
var _trial:Dictionary
var _font:=UI.font(770)
var _counter
var _preview:SubViewport
var _lens:Camera3D
var _stage:=Stage.HEAT
var _held:=Grip.NONE
var _temp:=78
var _press:=0
var _duration:=0
var _immersion:=0
var _since:=-1
var _origin:=Vector2.ZERO
var _ready:=false
var _slide:=0.
var _travel:=0.
var _scale:=1.
var dial:Vector2
var pump:Vector2
var handle:Vector2
var cup:Vector2
var tag:Vector2

func setup(trial:Dictionary,_phase:int) -> void:
	_trial=trial
	_started=Time.get_ticks_msec()
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	_hint()
	# The round binds the physical counter synchronously after setup.
	_practice.call_deferred()

func bind_fountain(camera) -> void:
	_counter=camera
	camera.brewing=true
	camera.update(0.)
	machine.begin(camera.cup.get_parent(),_trial)
	_lens=camera._view.lens

func _practice() -> void:
	if _counter or not is_inside_tree():return
	_preview=SubViewport.new()
	_preview.own_world_3d=true
	_preview.size=Vector2i(size)
	_preview.msaa_3d=Viewport.MSAA_2X
	_preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(_preview)
	var stage:=Node3D.new()
	_preview.add_child(stage)
	var model:=MeshInstance3D.new()
	machine._start()
	Machine.shell(machine)
	model.mesh=machine._finish("Practice")
	stage.add_child(model)
	machine.begin(stage,_trial)
	_lens=Camera3D.new()
	stage.add_child(_lens)
	_lens.fov=44.
	_lens.near=.018
	_lens.environment=Environment.new()
	_lens.environment.background_mode=Environment.BG_COLOR
	_lens.environment.background_color=Color("244455")
	_lens.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_lens.environment.ambient_light_color=Color("dddddd")
	var target:Vector3=Machine.OFFSET+Machine.FOCUS
	_lens.position=target+Vector3(0,.138,.60)
	_lens.look_at(target)
	queue_redraw()

func _hint() -> void:
	match _stage:
		Stage.HEAT:instruction="Turn the dial to %d°C. Drag or scroll."%int(_trial.brew.temperatureC)
		Stage.PRESS:instruction="Drag the tamper down. Release in the green band."
		Stage.FILL:instruction="Hold the brass button. Release at %d ml."%int(_trial.recipe.ml)
		Stage.STEEP:instruction="Drag the tea bag into the cup. Lift it in the green band."
		Stage.READY:instruction="Ready to keep"
	guide.emit(instruction)

func _point(p:Vector3) -> Vector2:
	var world:=machine.body.to_global(p)
	if not _counter:return _lens.unproject_position(world)
	var view=_counter._view
	return get_global_transform_with_canvas().affine_inverse()*view.get_global_transform_with_canvas()*view.project_to_floor(world)

func _anchors() -> void:
	dial=_point(Machine.DIAL)
	pump=_point(Machine.PUMP)
	handle=_point(Machine.PRESS)
	cup=_point(Machine.CUP+Vector3.UP*machine.height*.72)
	tag=_point(Machine.TAG)
	_scale=clampf((dial.x-pump.x)/240.,.58,1.45)
	_travel=maxf(1.,_point(Machine.PRESS-Vector3.UP*Machine.DROP).y-handle.y)

func _knob_active() -> bool:
	return _stage in [Stage.HEAT,Stage.PRESS,Stage.FILL] and _held in [Grip.NONE,Grip.DIAL]

func _zone(p:Vector2) -> Grip:
	if _knob_active() and p.distance_to(dial)<97.*_scale:return Grip.DIAL
	if _stage==Stage.PRESS and p.distance_to(handle)<53.*_scale:return Grip.HANDLE
	if _stage==Stage.FILL and _slide<=0. and p.distance_to(pump)<62.*_scale:return Grip.PUMP
	if _stage==Stage.STEEP and (p.distance_to(tag)<46.*_scale or p.distance_to(_point(Machine.TAG-Vector3.UP*.08))<48.*_scale):
		return Grip.BAG
	return Grip.NONE

func _gui_input(event:InputEvent) -> void:
	if not _ready or _stage==Stage.READY:return
	if event is InputEventMouseMotion:
		if _held!=Grip.NONE:_drag(event.position)
		mouse_default_cursor_shape=Control.CURSOR_DRAG if _held!=Grip.NONE else Control.CURSOR_POINTING_HAND if _zone(event.position)!=Grip.NONE else Control.CURSOR_ARROW
		return
	if not event is InputEventMouseButton:return
	var p:Vector2=event.position
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed and _zone(p)==Grip.DIAL:
		_turn(_temp+(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1))
		_accept_heat()
		return
	if event.button_index!=MOUSE_BUTTON_LEFT:return
	if event.pressed and _held==Grip.NONE:
		_origin=p
		_held=_zone(p)
		match _held:
			Grip.DIAL:_drag(p)
			Grip.PUMP:
				_since=Time.get_ticks_msec()
				_sound("pour")
			Grip.BAG:_sound("paper")
			Grip.HANDLE:_sound("tap")
	elif not event.pressed and _held!=Grip.NONE:
		if _since<0:_drag(p)
		_release()

func _sound(key:String) -> void:
	get_tree().call_group("rro_audio","play_effect",key)

func _turn(value:int) -> void:
	value=clampi(value,75,100)
	if _temp!=value:_sound("tap")
	_temp=value

func _accept_heat() -> void:
	if _stage!=Stage.HEAT:return
	_stage=Stage.FILL if machine.tea else Stage.PRESS
	_hint()

func _drag(p:Vector2) -> void:
	match _held:
		Grip.DIAL:
			var delta:=p-dial
			if delta.length()>20.*_scale:
				_turn(roundi((atan2(delta.x,-delta.y)+2.3)*25./4.6+75.))
		Grip.HANDLE:
			_press=clampi(roundi((p.y-_origin.y)*100./_travel),0,100)
			machine.tamper.position=Machine.PRESS-Vector3.UP*Machine.DROP*_press/100.
		Grip.BAG:
			var drop:Vector3=Machine.CUP+Vector3(-.013,machine.height*.47+.064,.065)
			var target:=p-_origin+tag
			var blend:=(target.x-tag.x)/maxf(1.,cup.x-tag.x)
			var at_cup:=p.distance_to(cup)<85.*_scale or (absf(p.x-cup.x)<57.*_scale and p.y>cup.y-113.*_scale and p.y<cup.y+70.*_scale)
			if at_cup and _since<0:
				_since=Time.get_ticks_msec()
				_sound("splash")
			elif not at_cup and _since>=0:
				_release()
				return
			var fraction:=1. if at_cup else clampf(blend,0.,1.)*.77
			machine.sachet.rotation.x=.68*fraction
			machine.sachet.position=Machine.TAG.lerp(drop,fraction)

func _sample() -> void:
	if _since<0:return
	var spent:=clampi(Time.get_ticks_msec()-_since,0,5000)
	if _held==Grip.PUMP:_duration=spent
	elif _held==Grip.BAG:_immersion=spent

func _release() -> void:
	_sample()
	var grip:=_held
	_held=Grip.NONE
	_since=-1
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	match grip:
		Grip.DIAL:_accept_heat()
		Grip.HANDLE:
			machine.tamper.position=Machine.PRESS
			if _press==0:return
			_stage=Stage.FILL
			_slide=.35
			_sound("rack_slide")
			_hint()
		Grip.PUMP:
			get_tree().call_group("rro_audio","end_pour")
			if _duration<=0:return
			if machine.tea:
				_stage=Stage.STEEP
				_hint()
			else:_complete()
		Grip.BAG:
			machine.sachet.position=Machine.TAG
			machine.sachet.rotation.x=0.
			if _immersion>0:_complete()

func _complete() -> void:
	_stage=Stage.READY
	_sound("ceramic")
	played.emit([0,_temp,_immersion if machine.tea else _press,_duration])

func _process(delta:float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(machine.body):return
	if _counter and (not _counter.active or not _counter.settled):return
	_ready=true
	_anchors()
	if _slide>0.:
		_slide=maxf(0.,_slide-delta)
		var t:=1.-_slide/.35
		var lift:=smoothstep(0.,.53,t)
		machine.tamper.position=Machine.PRESS+Vector3.UP*.035*lift
		machine.basket.position=Vector3(lerpf(Machine.PRESS.x,Machine.CUP.x,smoothstep(.45,1.,t)),.171+lift*.109,Machine.CUP.z)
		machine.basket.rotation.y=-.91*t
	_sample()
	if _since>=0 and Time.get_ticks_msec()-_since>=5000:_release()
	var level:=_duration/float(_trial.target)*.78
	machine.update(Time.get_ticks_msec()*.001,level,_immersion/float(_trial.brew.get("steepMs",1)),_held==Grip.PUMP)
	queue_redraw()

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and _held!=Grip.NONE:_release()

func _exit_tree() -> void:
	if _held==Grip.PUMP:get_tree().call_group("rro_audio","end_pour")
	machine.close()

func _label(p:Vector2,caption:String,color:=PAPER) -> void:
	var pt:=roundi(19.*_scale)
	var span:=_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt)
	var h:=17.*_scale
	draw_line(p-Vector2.RIGHT*span.x*.5,p+Vector2.RIGHT*span.x*.5,INK,h*2.)
	for side in [-.5,.5]:draw_circle(p+Vector2.RIGHT*span.x*side,h,INK,true,-1.,true)
	draw_string(_font,p+Vector2(-span.x*.5,pt*.34),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,color)

func _ring(p:Vector2,r:float) -> void:
	draw_arc(p,r*_scale,0.,TAU,52,INK,6.*_scale,true)
	draw_arc(p,r*_scale,0.,TAU,52,GOLD,3.*_scale,true)

func _gauge(p:Vector2,h:float,value:float,target:float,tolerance:float,caption:String,direction:=1.) -> void:
	var end:=p+Vector2.DOWN*h*direction
	draw_line(p,end,INK,20.*_scale)
	draw_line(p.lerp(end,maxf(0.,target-tolerance)),p.lerp(end,minf(1.,target+tolerance)),MINT,13.*_scale)
	var pos:=p.lerp(end,minf(1.,value))
	draw_line(pos-Vector2.RIGHT*16.*_scale,pos+Vector2.RIGHT*16.*_scale,PAPER,4.*_scale)
	_label(pos+Vector2.RIGHT*87.*_scale,caption)

func _angle(c:float) -> float:
	return (c-75.)/25.*4.6-2.3-PI*.5

func _draw() -> void:
	if _preview:draw_texture_rect(_preview.get_texture(),Rect2(Vector2.ZERO,size),false)
	if not _ready:return
	var radius:=74.*_scale
	var target:=float(_trial.brew.temperatureC)
	draw_circle(dial,radius*.72,INK,true,-1.,true)
	draw_arc(dial,radius,_angle(75.),_angle(100.),48,INK,13.*_scale,true)
	draw_arc(dial,radius,_angle(target-2),_angle(target+2),20,MINT,10.*_scale,true)
	for i in 26:
		var d:=Vector2.from_angle(_angle(i+75))*radius
		draw_line(dial+d*.94,dial+d*(1.12 if i%5==0 else 1.),PAPER,2.*_scale)
	var hand:=Vector2.from_angle(_angle(_temp))
	draw_line(dial+hand*radius*.54,dial+hand*radius*1.13,GOLD,5.*_scale,true)
	_label(dial,"%d°C"%_temp)
	if _stage==Stage.HEAT:_label(dial+Vector2.DOWN*radius*.81,"%d°C"%int(target),MINT)
	elif _stage==Stage.PRESS:
		_ring(_point(machine.tamper.position),38.)
		_gauge(handle+Vector2.RIGHT*74.*_scale,_travel,_press/100.,float(_trial.brew.pressure)/100.,.08,"Tamp")
	elif _stage==Stage.FILL:
		if _slide<=0.:_ring(pump,54.)
		var bottom:=_point(Machine.CUP)
		var h:=bottom.y-_point(Machine.CUP+Vector3.UP*machine.height).y
		var unit:=.78/float(_trial.target)
		_gauge(bottom+Vector2.RIGHT*123.*_scale,h,_duration*unit,.78,float(_trial.tolerance)*unit,"%d ml"%roundi(float(_trial.recipe.ml)*_duration/float(_trial.target)),-1.)
	elif _stage==Stage.STEEP:
		if _since<0:
			_ring(_point(machine.sachet.position),32.)
			_ring(cup,60.)
		var ratio:=float(_immersion)/float(_trial.brew.steepMs)
		_gauge(cup+Vector2(121,74)*_scale,156.*_scale,.7*ratio,.7,float(_trial.tolerance)/float(_trial.brew.steepMs)*.7,"Steep",-1.)
