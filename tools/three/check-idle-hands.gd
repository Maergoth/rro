extends SceneTree
## Measure both idle palms in model space on the actual staged wardrobe.
const Art=preload("res://runtime3d/look_render.gd")
const Character=preload("res://runtime3d/wardrobe.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
var actor:=Character.new()
var failed:=false

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func shot(title:String) -> void:
	var args:=OS.get_cmdline_user_args()
	if not args or DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(title+".png"))

func joint(id:String) -> Transform3D:
	return actor.rig.get_bone_global_pose(actor.bind[id][0])

func check(ok:bool,text:String) -> void:
	if not ok:
		push_error(text)
		failed=true

func run() -> void:
	root.content_scale_size=Vector2i(960,540)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	RenderingServer.set_default_clear_color(Color("8ae4f4"))
	var art:=Art.new()
	root.add_child(art)
	art.shaders()
	root.add_child(actor)
	actor.setup(art.load_art)
	var look:=Appearance.DEFAULT.duplicate()
	look.merge({"top":0,"apron":2,"legs":0,"shoes":0,"tray":false,"towel":false,"tone":2},true)
	check(actor.equip(Character.outfit(look)),"Creator outfit")
	actor.style(look)
	var lens:=Camera3D.new()
	root.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=.63
	lens.position=Vector3(0.,.853,1.5)
	actor.pose(0,0.)
	var left:=joint("Hand_L")
	var right:=joint("Hand_R")
	var l:Basis=left.basis*actor.rests.Hand_L.basis.inverse()
	var r:Basis=right.basis*actor.rests.Hand_R.basis.inverse()
	# Test the actual middle fingertips and thumbs from studies.py. The
	# tray's Grip blend-shape axes aren't aligned with the open fingers.
	var fingers_l:=l*Vector3(-.023,-.156,.026)
	var fingers_r:=r*Vector3(-.147,.034,.064)
	var thumb_l:=l*Vector3(-.024,-.091,.059)
	var thumb_r:=r*Vector3(-.067,.039,.087)
	var reflect_x:=Vector3(-1.,1.,1.)
	print("Wrists ",left.origin," ",right.origin," fingers ",fingers_l," ",fingers_r," thumbs ",thumb_l," ",thumb_r)
	check(left.origin.distance_to(right.origin*reflect_x)<.001,"Idle wrists should hang together")
	check((fingers_r*reflect_x).distance_to(fingers_l)<.015,"Relaxed fingers")
	check(thumb_l.z>.04 and thumb_r.z>.04 and thumb_l.x<0. and thumb_r.x>0.,"Thumbs face forward and inward")
	await shot("hands-front")
	actor.rotation.y=.88
	await shot("hands-side")
	actor.rotation.y=0.
	actor.pose(1,PI*.4)
	await shot("hands-walk")
	actor.pose(2,PI)
	check(joint("Hand_L").origin.y>left.origin.y+.2,"Free arm can still reach")
	look.tray=true
	check(actor.equip(Character.outfit(look)),"Tray outfit")
	actor.pose(0,0.)
	check(joint("Hand_R").origin.distance_to(actor.rests.Hand_R.origin)<.001,"Tray stays level in bind pose")
	lens.position.y=1.255
	lens.size=.88
	await shot("hands-tray")
	print("Idle hands ", "fail" if failed else "pass")
	quit(1 if failed else 0)
