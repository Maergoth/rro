extends SceneTree
## Exercise the real Appearance buttons in an isolated test profile.
const Video=preload("res://scripts/video_settings.gd")
const Options=preload("res://scripts/graphics_panel.gd")
var panel:=Options.new()
var folder:String

func _initialize() -> void:
	run.call_deferred()

func capture(index: int) -> Image:
	var choice:Button=panel.rows.rim.choices[index]
	choice.pressed.emit()
	assert(Video.values.rim==index and Video.current_preset()=="High")
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var image:Image=panel.scene.scene.viewport_3d.get_texture().get_image()
	assert(image.save_png(folder.path_join("rim-"+choice.text.to_lower()+".png"))==OK)
	return image

func compare(first: Image,second: Image) -> int:
	var visible:=0
	var lift:=0.
	var clips:=0
	for y in first.get_height():
		for x in first.get_width():
			var a:=first.get_pixel(x,y)
			var b:=second.get_pixel(x,y)
			var diff:=b.get_luminance()-a.get_luminance()
			if diff>.05:visible+=1
			if b.r8>=254 and b.g8>=254 and a.g8<254:clips+=1
			lift+=diff
	var pixels:=first.get_width()*first.get_height()
	print(visible," visibly brighter pixels of ",pixels,", mean lift ",lift/pixels,", newly clipped ",clips)
	return int(visible<pixels*.001 or lift/pixels>.012 or clips>pixels*.002)

func run() -> void:
	folder=OS.get_cmdline_user_args()[0].replace("\\","/")
	if not OS.get_user_data_dir().replace("\\","/").begins_with(folder+"/"):
		push_error("Set APPDATA to the test profile before running the rim check.")
		quit(1)
		return
	Video.values={"fps":0,"vsync":false,"mode":"Windowed","cel":1,"ink":1,"rim":1}
	Video.preset("High")
	Video.apply_quality(root)
	root.add_child(panel)
	panel.open()
	panel.tabs.Appearance.pressed.emit()
	panel.scene.set_process(false)
	panel.scene.actor.pose(0,.5,1.,0.)
	var off:=await capture(0)
	var soft:=await capture(1)
	var bright:=await capture(2)
	print("Off to Soft")
	var failures:=compare(off,soft)
	print("Soft to Bright")
	failures+=compare(soft,bright)
	print("Off to Bright")
	failures+=compare(off,bright)
	quit(failures)
