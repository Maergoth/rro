extends "res://scripts/service_games.gd"
## Use the same timed inputs as practice. The buttons cover the physical taps.
var camera

func bind_fountain(surface) -> void:
	camera=surface
	# Service practice uses a 960 × 460 canvas. A projected tap can lie
	# outside that rectangle, particularly on the right of a wide fountain.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for b in buttons:
		b.hide()
		b.text=b.name
		b.add_theme_font_override("font",_font)
		b.add_theme_font_size_override("font_size",16)
		b.add_theme_color_override("font_color",PAPER)
		b.add_theme_stylebox_override("normal",UI.box(Color("102b39e8"),Color("dfecde"),10,1))
		for state in ["hover","pressed","focus"]:
			b.add_theme_stylebox_override(state,UI.box(SEA,MINT,10,2))
	if _mix.is_empty():buttons[0].text="Hold to pour"
	else:
		for i in buttons.size():
			var label:=str(_mix.parts[int(_mix.slots[i])].label)
			# Two short lines keep labels such as Sparkling water readable
			# on the narrower training counter.
			buttons[i].text=label.replace(" ","\n") if camera._training and label.length()>9 else label
	camera.tap=_slot(0)

func _slot(i:int) -> int:
	return i+(1 if buttons.size()<3 else 0)

func _draw() -> void:
	pass

func _process(delta:float) -> void:
	super._process(delta)
	if not is_instance_valid(camera) or not camera.active or not camera.settled or not is_visible_in_tree():return
	var local:=get_global_transform_with_canvas().affine_inverse()
	var spacing:=absf((local*camera.point(1)).x-(local*camera.point(0)).x)
	var selected:=maxi(0,_bottle)
	for i in buttons.size():
		var b:Button=buttons[i]
		b.visible=not _done
		var span:=minf(200.,spacing-5.)
		b.clip_text=true
		b.size=Vector2(span,52.)
		b.position=local*camera.point(_slot(i))-b.size*.5
		var letters:=maxi(b.text.get_slice("\n",0).length(),b.text.get_slice("\n",1).length())
		b.add_theme_font_size_override("font_size",clampi(floori(span*1.63/maxi(1,letters)),12,18))
		if _press_at<0 and (b.is_hovered() or b.has_focus()):selected=i
	camera.tap=_slot(selected)
	_fill(selected,_press_at>=0 and not _done)

func _finish() -> void:
	# The base game stops processing on release. Paint the last sample and
	# turn off the stream before handing the score back to the station.
	if is_instance_valid(camera) and camera.active:_fill(maxi(0,_bottle),false)
	super._finish()

func _fill(selected:int,running:bool) -> void:
	var source:Dictionary={} if not _mix else _mix.parts[int(_mix.slots[selected])]
	var unit:=float(source.get("msPerMl",5.))
	var goal_unit:=float(_mix.parts[_pour_part].msPerMl) if _mix else unit
	var capacity:float=_total*(1.28 if _mix.parts.size()==1 else 1.12) if _mix else FULL_MS/unit
	var color:=Color(source.color) if source else JUICES[_variant] as Color
	if _base_ml>0:color=Color(_mix.parts[0].color).lerp(color,minf(.8,_pour_ms/unit/maxf(1.,_base_ml)))
	camera.fill((_base_ml+_pour_ms/unit)/capacity,(_base_ml+_target/goal_unit)/capacity,
		_tolerance/goal_unit/capacity,color,running,_pour_ms>_target+_tolerance)

func _exit_tree() -> void:
	if _press_at>=0 and not _done:get_tree().call_group("rro_audio","end_pour")
