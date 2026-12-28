extends Control
## Physical tool handling. Only completed scoops and strokes leave the client.
var work
var held:=""
var scoops:=0
var strokes:=0
var loaded:=false
var engaged:=false
var axis:=Vector2.ZERO
var origin:=Vector2.ZERO
var last_stroke:=0
var target:=false
var cursor:=Vector2.ZERO

func setup(panel) -> void:
	work=panel
	mouse_filter=MOUSE_FILTER_IGNORE
	work.stage.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func ice() -> int:
	return int(work.active.get("iceUnits",work.recipe.get("iceScoops",0)))

func shakes() -> int:
	return int(work.recipe.get("shakeStrokes",0))

func clear() -> void:
	cancel()
	scoops=0
	strokes=0
	work.camera.set_ice(0)

func cancel() -> void:
	if held=="glass":work.camera.carry_glass(Vector2.INF)
	elif held:work.camera.release_tool(held,false)
	if held=="shaker":strokes=0
	held=""
	loaded=false
	engaged=false
	target=false
	queue_redraw()

func instruction() -> String:
	if held=="glass":return "Release to empty" if target else "Drag to sink to restart"
	if held=="scoop":
		if not loaded:return "Dip the scoop into the ice"
		return "Release to add ice" if target else "Bring ice to the rim"
	if held=="shaker":
		if not engaged:return "Lower the tin onto the rim"
		if strokes<shakes():return "Shake back and forth   %d / %d"%[strokes,shakes()]
		return "Release to strain" if target else "Return to the rim to strain"
	if scoops<ice():return "Drag ice to the rim   %d / %d"%[scoops,ice()]
	if work._phase()=="shake":return "Drag the shaker to the rim"
	return ""

func handle(event:InputEvent) -> bool:
	if not work.active or not work.camera.settled or not event is InputEventMouse:return false
	if not held:
		if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:return false
		if work.gestures.held>=0 or work.gestures.dragging or work.pressed>=0 or work.camera.framing():return false
		var at:Vector2=event.position
		if scoops<ice() and (work.camera.on_tool("ice",at) or work.camera.on_tool("scoop",at)):
			if work._needs_ice(work.active):
				work._message("Fill the well from the ice machine.")
				return true
			held="scoop"
		elif work._phase()=="shake" and work.camera.on_tool("shaker",at):
			held="shaker"
		elif (work._phase()!="done" or work.keep.disabled or work.training) and (scoops or work.pours) and (work.camera.on_tool("cup",at) or work.camera.on_tool("rim",at)):
			held="glass"
		else:return false
		get_tree().call_group("rro_audio","play_effect","tool")
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_move(event.position)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		_drop()
	return true

func _move(point:Vector2) -> void:
	var cam=work.camera
	cursor=work.gestures._local(point)
	if held=="glass":
		target=cam.on_tool("sink",point)
		cam.carry_glass(point)
		work.hint.text=instruction()
		queue_redraw()
		return
	target=cam.on_tool("rim",point) or cam.on_tool("cup",point)
	var tilt:=0.
	if held=="scoop":
		if not loaded and cam.on_tool("ice",point):
			loaded=true
			get_tree().call_group("rro_audio","play_effect","ice_drop")
	elif not engaged and target:
		engaged=true
		axis=Vector2.ZERO
		origin=cursor
		last_stroke=Time.get_ticks_msec()
		get_tree().call_group("rro_audio","play_effect","glass_load")
	elif engaged:
		var distance:=cursor-origin
		tilt=clampf((distance.x-distance.y)/98.,-.82,.82)
		# Require a deliberate reversal along the first stroke's axis. Mouse
		# polling rate, small tremors and travelling farther don't add strokes.
		var now:=Time.get_ticks_msec()
		if strokes<shakes() and now-last_stroke>=90 and distance.length()>=62.:
			if axis==Vector2.ZERO:axis=distance.normalized()
			if distance.dot(axis)>=62.:
				strokes+=1
				last_stroke=now
				origin=cursor
				axis=-axis
				get_tree().call_group("rro_audio","play_effect","shaker")
	cam.carry_tool(held,cam.tool_at("rim") if target and (held=="scoop" or strokes==shakes()) else point,loaded,tilt,engaged)
	work.hint.text=instruction()
	queue_redraw()

func _drop() -> void:
	if held=="glass":
		if target:
			held=""
			work._drain()
		else:
			cancel()
			work._controls()
			work._paint()
		return
	var success:=target and (loaded if held=="scoop" else engaged and strokes==shakes())
	if success:
		if held=="scoop":
			scoops+=1
			work.camera.set_ice(scoops)
		work.camera.release_tool(held,true)
		get_tree().call_group("rro_audio","play_effect","ice_drop" if held=="scoop" else "glass")
		held=""
	cancel()
	work._controls()
	work._paint()

func _draw() -> void:
	if not held:return
	var center:Vector2=work.gestures._local(work.camera.tool_at("sink" if held=="glass" else "rim"))
	var color:=Color("98f8c8") if target else Color("fff2c6")
	draw_arc(center,32.,0.,TAU,48,color,2.,true)
	if held=="shaker" and engaged:
		for i in shakes():
			var p:=cursor+Vector2((i-(shakes()-1)*.5)*16.,-79.)
			draw_circle(p,7.,Color("12313e"))
			draw_circle(p,5.,Color("95ffce") if i<strokes else Color("71838a"))
