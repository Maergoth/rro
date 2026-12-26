extends SceneTree
const Budget=preload("res://scripts/frame_budget.gd")
const Video=preload("res://scripts/video_settings.gd")
func _initialize() -> void:
	var prefs:=ConfigFile.new()
	for saved in [false,true,"advanced",2,"invalid"]:
		prefs.set_value("display","show_fps",saved)
		Video.read_preferences(prefs,root)
		assert(is_same(Video.values.show_fps,saved if saved in Video.VALUES.show_fps else false))
	assert(Budget.describe(10.,9.,4.,0,0.,2).contains("CPU capped  ·  ~5.0 ms"))
	assert(Budget.describe(10.,4.,9.,0,0.,0).contains("GPU capped  ·  ~5.0 ms"))
	assert(Budget.describe(16.7,5.,5.,60,0.,0).contains("Frame cap"))
	assert(Budget.describe(16.7,5.,5.,0,60.,-1).contains("VSync"))
	assert(Budget.describe(16.7,5.,5.,0,60.,42).contains("Server capped  ·  42 ms wait"))
	assert(Budget.describe(40.,8.,0.,0,0.,-1).contains("GPU n/a"))
	assert(not Budget.describe(40.,8.,0.,0,0.,-1).contains("capped"))
	print("FPS modes, config migration, CPU/GPU pacing, host overrun and frame limits passed")
	quit()
