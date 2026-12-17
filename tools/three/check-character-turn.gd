extends SceneTree
## Test the staged rig as well as the camera-independent turn integrator.
const Turn=preload("res://scripts/character_turn.gd")
const Floor=preload("res://scripts/restaurant_floor.gd")
const Realtime=preload("res://scripts/realtime_client.gd")

func _initialize() -> void:
	run.call_deferred()

func _face(actor) -> Vector3:
	var head:Basis=actor.rig.get_bone_global_pose(actor.bind.Head[0]).basis
	return (head*actor.rests.Head.basis.inverse()).z.normalized()

func run() -> void:
	create_timer(8.).timeout.connect(quit.bind(1))
	var art=load("res://runtime3d/look_render.gd").new()
	var actor=load("res://runtime3d/wardrobe.gd").new()
	root.add_child(actor)
	actor.setup(art.load_art)
	var g:={"actor":actor,"travelled":0.}
	var floor_view:=Floor.new()
	floor_view.iso=Floor.IsoRoom.new()
	root.add_child(floor_view.iso)
	floor_view.local_id="test"
	floor_view.iso.actors.test=g
	var rt:=Realtime.new()
	floor_view.look_input.connect(rt.send_look)
	rt.look_received.connect(floor_view.iso.set_look)
	floor_view.look_yaw=-PI+.43
	floor_view.look_pitch=.25
	floor_view._share_look()
	assert(g.look.is_equal_approx(Vector2(.43,.25)))
	assert(is_equal_approx(floor_view.look_yaw,-PI+.43) and floor_view.look_pitch==.25)
	for i in 60:Turn.advance(g,0.,1./60.)
	actor.pose(1,0.,0.)
	Turn.pose(g)
	assert(actor.rotation.y==0. and _face(actor).is_equal_approx((Basis(Vector3.UP,.43)*Basis(Vector3.RIGHT,-.25)).z))
	rt.look_received.emit("test",Vector2(-.35,-1.3))
	for i in 60:Turn.advance(g,0.,1./60.)
	actor.pose(1,0.,0.)
	Turn.pose(g)
	assert(actor.rotation.y==0. and _face(actor).x<-.2 and _face(actor).y<-.5 and _face(actor).y>-.65)
	# A large target change should lead at the neck and ease the body around.
	g.look=Vector2(2.4,0.)
	var prior:float=actor.rotation.y
	for i in 120:
		Turn.advance(g,0.,1./60.)
		assert(absf(g.twist)<=Turn.MAX_TWIST+.0001)
		assert(absf(angle_difference(prior,actor.rotation.y))<=Turn.BODY_SPEED/60.+.0001)
		if i==4:assert(actor.rotation.y==0. and g.twist>.2)
		if i==9:
			actor.pose(1,0.,0.)
			Turn.pose(g)
			assert(actor.rotation.y>0. and _face(actor).x>.7)
			for foot in ["Foot_L","Foot_R"]:
				assert(actor.rig.get_bone_global_pose(actor.bind[foot][0]).origin.distance_to(actor.rests[foot].origin)<.001)
		prior=actor.rotation.y
	assert(absf(actor.rotation.y-2.4)<.02 and absf(g.twist)<.02)
	actor.rotation.y=PI-.15
	g.gaze=actor.rotation.y
	g.look=Vector2(-PI+.17,0.)
	for i in 60:Turn.advance(g,0.,1./60.)
	assert(is_equal_approx(actor.rotation.y,PI-.15) and absf(g.twist-.32)<.001)
	g.seat={}
	g.look=Vector2(1.,.23)
	for i in 60:Turn.advance(g,0.,1./60.,true)
	assert(is_equal_approx(actor.rotation.y,PI-.15) and absf(g.twist+Turn.MAX_TWIST)<.0001)
	# Walking diners also have a seat number before they sit down.
	g.seat=1
	g.erase("look")
	g.travelled=.03
	for i in 120:Turn.advance(g,-.7,1./60.)
	assert(absf(actor.rotation.y+.7)<.01 and absf(g.twist)<.01)
	assert(rt.pending_commands.is_empty() and not rt.has_inputs())
	rt.free()
	floor_view.iso.free()
	floor_view.free()
	actor.free()
	art.free()
	print("Verified glances, neck limits, planted feet, smooth follow, angle wrapping, seated and walking turns.")
	quit()
