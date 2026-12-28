extends SceneTree
## Run from apps/client-godot with --script ../../tools/three/check-wall-joins.gd
## Optional -- --source checks the art library before the next model stage.
## Include --capture on a graphical backend to test for visible light leaks.
const Room=preload("res://scripts/iso_room.gd")
const Panels=preload("res://scripts/wall_tiles.gd")
var args:=OS.get_cmdline_user_args()
var errors:=0

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		errors+=1

func models(view) -> void:
	for id in ["painted-plaster","oak-panel","subway-tile","exposed-brick","glass-partition","stainless-kitchen","sage-plaster"]:
		for opening in view.finishes.OPENINGS:
			var label:String="wall-"+id+"-"+opening
			var key:String=view.ids[label]
			var model:Node3D=view.finishes.instantiate(view.library,key)
			var bounds:=AABB()
			var first:=true
			for item:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
				var box:=item.get_aabb()
				bounds=box if first else bounds.merge(box)
				first=false
				for i in item.mesh.get_surface_count():
					var surface:=item.mesh.surface_get_arrays(i)
					var points:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
					# A frame may reach its full width while its plaster stops short.
					for p in points:
						if absf(p.x)>.2495 and absf(p.x)<.24999:
							check(false,label+" has an inset wall skin")
							break
			check(absf(bounds.position.x+.25)<.00001 and absf(bounds.end.x-.25)<.00001,label+" misses the grid")
			check(absf(bounds.position.y)<.00001,label+" misses the floor")
			model.free()

func run() -> void:
	root.content_scale_size=Vector2i(1024,576)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	preload("res://scripts/video_settings.gd").read_preferences(ConfigFile.new(),root)
	for batch in [false,true]:
		var view:=Room.new()
		view.size=Vector2(1024,576)
		root.add_child(view)
		if "--source" in args:
			view.library=load("res://../../artwork/3d/library.gd").new(Room.MODEL_ROOT)
			view.finishes.register(view.ids,view.library.index)
		if not batch:models(view)
		view.map_size=Vector2(8.,5.)
		var edges:=[]
		for x in 16:
			var reverse:=x in [4,10]
			edges.append({"x":x,"y":1 if reverse else 2,"edge":"south" if reverse else "north",
				"wallStyleId":"painted-plaster" if x<8 else "sage-plaster",
				"openingType":"door" if x==2 else "window" if x==12 else "solid"})
		var panels=Panels.new() if batch else null
		view.place_walls(edges,{},panels)
		if batch:panels.build(view)
		check(view.walls.size()==16 and view.passages.size()==1,"Door or pivot count")
		check(is_equal_approx(view.passages[0].half*2.,Room.DoorCuts.FRAME),"Door frame width")
		view.eye_level(true)
		for row in view.walls:check(row[0].visible,"Cutaway lost a panel")
		var boxes:Array[AABB]=[]
		var headless:=DisplayServer.get_name()=="headless"
		var count:=0
		for model in view.dressing.get_children():
			for child in model.find_children("*","GeometryInstance3D",true,false):
				if child is MultiMeshInstance3D:
					var mm:MultiMesh=child.multimesh
					count+=mm.instance_count
					# Godot's dummy renderer returns identity for every instance.
					if headless:continue
					for i in mm.instance_count:
						boxes.append(child.global_transform*mm.get_instance_transform(i)*mm.mesh.get_aabb())
				elif child is MeshInstance3D:
					count+=1
					boxes.append(child.global_transform*child.get_aabb())
		check(count==16,"Missing or duplicate wall mesh")
		if batch and headless:
			boxes.clear()
			for row in view.walls:
				boxes.append(row[0].global_transform*AABB(Vector3(-.25,0.,0.),Vector3(.5,1.,0.)))
		boxes.sort_custom(func(a,b):return a.position.x<b.position.x)
		var end:=0.
		for box in boxes:
			check(absf(box.position.x-end)<.00001,"Gap or overlap at x="+str(end))
			end=box.end.x
		check(is_equal_approx(end,8.),"Missing wall segment")
		if "--capture" in args and not headless:
			view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
			view.lens.keep_aspect=Camera3D.KEEP_HEIGHT
			view.lens.fov=64.
			view.lens.look_at_from_position(Vector3(3.6,1.59,2.6),Vector3(4.,1.48,1.))
			view.lens.environment.background_mode=Environment.BG_COLOR
			view.lens.environment.background_color=Color.MAGENTA
			view.lens.environment.ambient_light_energy=.63
			for quality in [3,0]:
				view.library.relief.refresh(quality)
				view.finishes.refresh(view.library)
				for i in 4:await process_frame
				await RenderingServer.frame_post_draw
				var filename:="walls-%s-%d.png"%["batched" if batch else "direct",quality]
				var image:=view.viewport_3d.get_texture().get_image()
				check(image.save_png(ProjectSettings.globalize_path("user://"+filename))==OK,"Save "+filename)
				# Only test where there is solid plaster, excluding the window.
				for y in range(image.get_height()/5,image.get_height()*3/5,4):
					for x in range(0,image.get_width()*4/5):
						var color:=image.get_pixel(x,y)
						if minf(color.r,color.b)-color.g>.07:
							check(false,"Light leak in "+filename+" at "+str(Vector2i(x,y)))
							break
		view.eye_level(false)
		check(view.walls[0][0].scale.y<1. and view.walls[2][0].scale.y>1.,"Cutaway height")
		view.free()
	print("Checked 35 wall models, individual and batched runs, mixed finishes, openings and cutaways. Failures ",errors)
	quit(int(errors>0))
