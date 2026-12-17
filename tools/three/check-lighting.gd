extends SceneTree
# Render the same room and pose so a change of light cannot hide in the animation.
const Video = preload("res://scripts/video_settings.gd")
var sample
var folder := ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func snapshot(label: String, lighting: int, shadows: int) -> Image:
	Video.values.merge({"lighting":lighting,"shadows":shadows},true)
	Video.apply_quality(root)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = sample.scene.viewport_3d.get_texture().get_image()
	if img.save_png(folder.path_join("light-"+label+".png")) != OK:
		push_error("Couldn't write "+label)
		failures+=1
	var reds := 0
	var clips := 0
	var count := 0
	var average := 0.
	for y in img.get_height():
		for x in img.get_width():
			var px := img.get_pixel(x,y)
			if px.is_equal_approx(img.get_pixel(2,2)):continue
			count+=1
			average+=px.get_luminance()
			if px.r8>=254:reds+=1
			if px.r8>=254 and px.g8>=254:clips+=1
	print(label," mean ",snappedf(average / maxf(count,1),.001)," red 254+ ",reds," RG 254+ ",clips," of ",count)
	if count<5000 or clips>count*.03 or average/maxf(count,1)<.23:
		push_error("Missing, clipped or underexposed room in "+label)
		failures+=1
	return img

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	Video.values = {"fps":0, "vsync":false,"mode":"Windowed","cel":1,"ink":1,"rim":1}
	Video.preset("High")
	Video.apply_quality(root)
	var wrap := Control.new()
	root.add_child(wrap)
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sample = preload("res://scripts/graphics_preview.gd").new()
	wrap.add_child(sample)
	sample.position = Vector2(36,20)
	sample.set_process(false)
	sample.actor.pose(0,.5,1.,0.)
	await snapshot("flat",0,0)
	await snapshot("sun",0,2)
	await snapshot("lamp",1,1)
	var base := await snapshot("shadows",1,2)
	var high := await snapshot("high",2,2)
	# Contacts should be visible, without moving the whole room to a darker tone.
	var delta := 0.
	for y in high.get_height():
		for x in high.get_width():
			delta+=absf(base.get_pixel(x,y).get_luminance()-high.get_pixel(x,y).get_luminance())
	delta/=high.get_width()*high.get_height()
	if delta<.00005 or delta>.012:
		push_error("Contact shading missing or too broad (%f)"%delta)
		failures+=1
	await snapshot("deep",3,3)
	sample.turn(1)
	await snapshot("east",2,2)
	sample.turn(1)
	await snapshot("reverse",2,2)
	quit(failures)
