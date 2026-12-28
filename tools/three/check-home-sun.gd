extends "check-hardware-rt.gd"
## Opt-in Vulkan ray-query test after home-fixtures.mjs and rtx-stage.mjs.
## Use the staged client. A directory after -- receives the captures.
const Home=preload("res://scripts/home_room.gd")
const Draft=preload("res://scripts/home_draft.gd")
const Interactions=preload("res://scripts/home_interactions.gd")

func make_room() -> IsoRoom:
	return Home.new()

func look(view:Home,point:Vector2,yaw:float,pitch:float) -> void:
	view.motion.position=point*2.
	view.motion.snap()
	view.yaw=yaw
	view.pitch=pitch
	view.eye_camera()

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.values.merge({"lighting":4,"shadows":3,"reflections":0,"aa":4,"scale":100,
		"dlss":0,"fsr":0,"frame_gen":false,"vsync":false},true)
	Video.apply_quality(root)
	if (Video.rt_mask()&1)==0:
		push_error("Requires hardware ray-query lighting")
		root.add_child(room)
		quit(1)
		return
	var view:=room as Home
	view.player_visit=true
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../../run/housing-test/townhouse.json"))
	# Keep the real staircase, ceiling and entry. Open the interior sight
	# line so a partition cannot mask the east-facing test bays.
	var plan:Dictionary=data.home.layout
	plan.walls=plan.walls.filter(func(w):return w.edge=="north" and w.y==0 or w.edge=="south" and w.y==15 or w.edge=="west" and w.x==0 or w.edge=="east" and w.x==17)
	plan.objects=[]
	plan.switches=[{"x":8,"y":15,"edge":"south"}]
	var windows:=[]
	for wall in plan.walls:
		if wall.edge=="east" and int(wall.y) in [9,10,11]:
			wall.openingType="window"
			windows.append(wall)
	check(windows.size()==3,"Missing east bays")
	var draft:=Draft.new()
	draft.setup(data)
	view.setup(draft)
	view.perspective(true)
	view.switch_lights(false,{})
	view.outdoor_light({"localTime":"12:00"})
	var entry:SpotLight3D=view.weather.windows.filter(func(l):return not l.has_meta("bays")).front()
	for z in [3.4,2.5,1.75,1.1,.45]:
		look(view,Vector2(5.,z),PI,-.22)
		await sample("stairs-"+str(z))
		check(entry.shadow_enabled and entry.shadow_opacity>.98,"Stair shadow lost at z="+str(z))

	look(view,Vector2(4.1,5.),-1.44,-.42)
	view.outdoor_light({"localTime":"08:00"})
	var lit:=await sample("morning")
	var builds:int=view.hardware.effect.builds
	# Isolate the direct sun with identical geometry, lamps and ambient.
	var sun:Color=view.weather.sunlight
	view.weather.sunlight=Color.BLACK
	var plain:=await sample("sky-only")
	view.weather.sunlight=sun
	var area:=lit.get_size()
	var floor_crop:=Rect2i(area.x*2/10,area.y*45/100,area.x*4/10,area.y*33/100)
	var difference:=changed(lit.get_region(floor_crop),plain.get_region(floor_crop))
	check(difference>floor_crop.get_area()/25,"The sun did not reach the floor")
	view.outdoor_light({"localTime":"08:00","weather":{"cloud":1.}})
	await sample("overcast")
	check(view.weather.sunlight==Color.BLACK and view.hardware.effect.builds==builds,"Weather rebuilt the scene or kept the sun")
	view.outdoor_light({"localTime":"08:00"})
	var actions:=Interactions.new()
	actions.view=view
	actions.builder={"game":null}
	for state in ["closed","raised"]:
		for wall in windows:
			actions.current={"wall":wall,"id":str(wall.y)}
			actions.blind()
		await create_timer(.35).timeout
		var frame:=await sample(state)
		if state=="closed":
			check(changed(lit.get_region(floor_crop),frame.get_region(floor_crop))>=difference/2,"Blinds did not shade the room")
			view.weather.sunlight=Color.BLACK
			var shade:=await sample("closed-sky-only")
			check(changed(frame.get_region(floor_crop),shade.get_region(floor_crop))<difference/8,"Direct rays leaked through blinds")
		else:
			check(changed(lit.get_region(floor_crop),frame.get_region(floor_crop))<difference/20,"Sun did not return after raising blinds")
	actions.free()
	view.outdoor_light({"localTime":"01:00"})
	await sample("night")
	var effect=view.hardware.effect
	check(not effect.failed and effect.dispatches>0 and effect.builds==builds+2,"Unexpected hardware lighting or geometry updates")
	print("HARDWARE sunlight changed ",difference," floor pixels. Dispatches ",effect.dispatches,", builds ",effect.builds)
	view.outdoor_light({"localTime":"08:00"})
	Video.values.lighting=3
	Video.apply_quality(root)
	await sample("raster")
	check(not view.hardware.effect and not view.shadow_lights.is_empty(),"Raster fallback lost the window shadows")
	view.queue_free()
	for i in 3:await process_frame
	quit(1 if failed else 0)
