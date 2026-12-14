extends SceneTree
## Staged client assets. Optionally save close-ups to an existing directory after --.
const Look=preload("res://runtime3d/appearance.gd")
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Render=preload("res://runtime3d/look_render.gd")
const Draft=preload("res://scripts/character_draft.gd")
const ROLES:=["server","chef","host-busser","dishwasher","manager"]
var lens:=Camera3D.new()

func _initialize() -> void:
	run.call_deferred()

func capture(file:String,subject:Vector3,width:float,yaw:=0.) -> void:
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().size():return
	lens.size=width
	lens.rotation.y=yaw
	lens.position=subject+lens.basis.z*3.
	for frame in 4:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(file+".png"))==OK)

func run() -> void:
	var stage:=Render.new()
	root.add_child(stage)
	stage.shaders()
	stage.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=Color("c1ebee")
	var actors: Array=[]
	var uniforms:={}
	for i in ROLES.size():
		var body:=Wardrobe.new()
		actors.append(body)
		stage.add_child(body)
		body.setup(stage.load_art)
		body.position.x=(i-2)*.735
		for j in 6:
			var identity:="Cafe-%d/%d"%[i,j]
			var staff:=Look.employee(identity,ROLES[i])
			assert(Look.valid(staff) and staff==Look.employee(identity,ROLES[i]))
			assert(staff.head==absi(identity.hash())%20)
			var clothing:=Wardrobe.outfit(staff)
			uniforms[str(clothing.slice(2,5))]=true
			assert(body.equip(clothing))
			body.style(staff)
			body.pose(0,0.)
	assert(uniforms.size()>12)
	await capture("employee-wardrobe",Vector3(0,.964,0),3.72)
	var actor: Wardrobe=actors[2]
	for coworker in actors:coworker.visible=coworker==actor
	var look:=Look.account({})
	var draft:=Draft.new({"bootstrap":{"inventory":{},"character":{"name":"Fit test","draftRevision":"offline"}}})
	for broad in [true,false]:
		look.broad=broad
		look.top=2
		look.legs=3
		Look.apply_accessories(look,["opal-cuff","timer","leather-belt","puzzle-book","pocket-notebook"])
		assert(actor.equip(Wardrobe.outfit(look)))
		actor.style(look)
		var saved:=draft.appearance(look)
		assert(not saved.has("opal_cuff") and not saved.has("pocket_watch"))
		assert(not actor.active.has("bracelet") and not actor.active.has("pocket_timer"))
		for pose in [1,2,0]:
			actor.pose(pose,1.24)
			await process_frame
			for key in ["opal_cuff","pocket_watch"]:
				var gem: MeshInstance3D=actor.jewelry[key]
				var joint: String="Forearm_L" if key=="opal_cuff" else "Pelvis"
				assert(gem.visible and gem.mesh.get_surface_count()>=4)
				var mount:=gem.get_parent().get_parent() as BoneAttachment3D
				assert(mount.bone_name==joint)
				var bone:=actor.rig.get_bone_global_pose(actor.rig.find_bone(joint))
				var expected: Vector3=bone*actor.rests[joint].affine_inverse()*gem.position
				assert(gem.global_position.distance_to(expected)<.001)
		var size:="broad" if broad else "slim"
		await capture("opal-"+size,actor.jewelry.opal_cuff.global_position,.25,.68)
		await capture("watch-"+size,actor.jewelry.pocket_watch.global_position,.30,-.10)
		if broad:await capture("waist-fit",Vector3(0,.96,0),.62,-.64)
		Look.apply_accessories(look,["charm"])
		assert(actor.equip(Wardrobe.outfit(look)))
		actor.style(look)
		assert(actor.active.has("bracelet") and not actor.jewelry.opal_cuff.visible and not actor.jewelry.pocket_watch.visible)
		for jewel in actor.jewelry.values():assert(not jewel.visible)
	print("Verified staff identity, uniform variety, both builds, accessory swaps and animated watch and cuff anchors")
	quit()
