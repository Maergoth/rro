extends Control
## One transient title at a time. Preserve the header's layout, including
## route/name changes while the song is visible. Never intercept clicks.
const UI=preload("res://scripts/atlas_ui.gd")
var header:Label
var original:=Color.WHITE
var animation:Tween

func stop() -> void:
	if animation:animation.kill()
	if is_instance_valid(header):header.self_modulate=original
	header=null
	hide()
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(header):header.self_modulate=original

func display(parent:Control,target:Label,title:String,genre:String) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	name="NowPlaying"
	var height:=42.
	if is_instance_valid(target) and target.is_visible_in_tree() and target.size.x>=190.:
		header=target
		original=header.self_modulate
		header.self_modulate.a=0.
		header.add_child(self)
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		height=target.size.y
	else:
		parent.add_child(self)
		z_index=30
		var w:=clampf(parent.size.x-44.,220.,404.)
		set_anchors_preset(PRESET_CENTER_TOP)
		offset_left=-w*.5
		offset_right=w*.5
		offset_top=42.
		offset_bottom=offset_top+height
		var background:=Panel.new()
		background.add_theme_stylebox_override("panel",UI.box(Color("0b2532ed"),Color.TRANSPARENT,21))
		background.mouse_filter=MOUSE_FILTER_IGNORE
		add_child(background)
		background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.mark(self,"music",12.,(height-21.)*.5,21.,Color("a7edcd")).mouse_filter=MOUSE_FILTER_IGNORE
	var clip:=Control.new()
	clip.mouse_filter=MOUSE_FILTER_IGNORE
	clip.clip_contents=true
	add_child(clip)
	clip.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip.offset_left=44
	clip.offset_right=-16
	var text:=UI.text(clip,Rect2(0,0,1,height),title+("   ·   "+genre if genre else ""),18,Color("fff5dd"),720)
	text.clip_text=false
	text.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	var width:=text.get_combined_minimum_size().x
	text.size.x=width+1
	var travel:=maxf(0.,width-clip.size.x+2.)
	text.position.x=34.
	modulate.a=0.
	animation=create_tween()
	animation.tween_property(self,"modulate:a",1.,.21)
	animation.parallel().tween_property(text,"position:x",0.,.53).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	animation.tween_interval(.8)
	if travel>0.:
		animation.tween_property(text,"position:x",-travel,travel/70.)
	animation.tween_interval(2.)
	animation.tween_property(text,"position:x",-travel-38.,.35)
	animation.parallel().tween_property(self,"modulate:a",0.,.35)
	animation.tween_callback(stop)
