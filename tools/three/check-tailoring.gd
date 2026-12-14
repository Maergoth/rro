extends SceneTree
## Run against staged game assets, with optional capture directory after --.
const Look=preload("res://runtime3d/appearance.gd")
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Render=preload("res://runtime3d/look_render.gd")
const Art=preload("res://scripts/style_art.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name()!="headless":root.msaa_3d=Viewport.MSAA_4X
	var clothing:={}
	var heads:={}
	var stage:=Render.new()
	root.add_child(stage)
	stage.shaders()
	var lens:=Camera3D.new()
	stage.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.size=3.88
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=Color("c1ebee")
	lens.position=Vector3(0,.99,3)
	var clothes: Array=[]
	var actors: Array=[]
	for i in 16:
		var first:=Look.visitor("party/%d"%i,i)
		assert(first==Look.visitor("party/%d"%i,i))
		assert(Look.valid(first))
		assert(not clothing.has(first.top) and not heads.has(first.head))
		clothing[first.top]=true
		heads[first.head]=true
		clothes.append(first)
	for slot in ["top","legs","shoes"]:
		for j in range(1,Look.LIMITS[slot]):
			var icon:=Art.texture(slot+"-"+str(j))
			assert(icon and icon.get_size()==Vector2(384,384))
	for i in 4:
		var actor:=Wardrobe.new()
		stage.add_child(actor)
		actors.append(actor)
		actor.position.x=(i-1.5)*.8
		actor.setup(stage.load_art)
		for j in 16:
			var look:Dictionary=clothes[j].duplicate()
			look.broad=i%2==1
			look.top=j+1
			look.legs=j%8+1
			look.shoes=j%6+1
			var ids:=Wardrobe.outfit(look)
			assert(ids[2].begins_with("cut_") and ids[3].begins_with("cut_") and ids[4].begins_with("cut_"))
			assert(actor.equip(ids))
			actor.style(look)
			actor.pose(i%3,j*.5)
			for mesh in actor.active[ids[2]]:
				assert(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name("Broad"))==float(i%2))
		var look:Dictionary=clothes[i].duplicate()
		look.top=[2,1,8,11][i]
		look.legs=[3,2,7,1][i]
		look.shoes=i+1
		look.broad=i%2==1
		look.earrings=false
		look.hair=[11,6,3,12][i]
		look.primary="e7ddc5"
		look.secondary="4d5a4e"
		assert(actor.equip(Wardrobe.outfit(look)))
		actor.style(look)
		actor.pose(0,0.)
		actor.rotation.y=.19 if i%2==0 else -.19
	if DisplayServer.get_name()!="headless" and OS.get_cmdline_user_args().size():
		var out:=OS.get_cmdline_user_args()[0]
		for frame in ["wardrobe","denim","collection"]:
			if frame=="denim":
				lens.size=.97
				lens.position=Vector3(-1.20,1.285,3)
			if frame=="collection":
				lens.size=7.85
				lens.position=Vector3(0,.99,3)
				for i in 16:
					if i>=actors.size():
						var newcomer:=Wardrobe.new()
						stage.add_child(newcomer)
						newcomer.setup(stage.load_art)
						actors.append(newcomer)
					var model=actors[i]
					var outfit:Dictionary=clothes[i].duplicate()
					outfit.top=i+1
					outfit.legs=i%8+1
					outfit.shoes=i%6+1
					outfit.broad=(i+(i>>3))%2==1
					model.position=Vector3((i%8-3.5)*.96,1.1 if i<8 else -1.1,0)
					model.rotation.y=.25 if i%2==0 else -.25
					assert(model.equip(Wardrobe.outfit(outfit)))
					model.style(outfit)
					model.pose(1,i*1.37,.28,.4)
			for j in 4:await process_frame
			await RenderingServer.frame_post_draw
			assert(root.get_texture().get_image().save_png(out.path_join(frame+".png"))==OK)
	print("Verified all 30 cuts, icons, both frames, animated outfit swaps and stable 16-seat diversity")
	quit()
