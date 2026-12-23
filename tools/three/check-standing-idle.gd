extends SceneTree
## Use the staged wardrobe to catch changes to elbow reach or planted feet.
const Idle=preload("res://scripts/standing_idle.gd")
const Crew=preload("res://scripts/live_coworkers.gd")

func _initialize() -> void:
	run.call_deferred()

func _bone(actor,id:String) -> Vector3:
	return actor.rig.get_bone_global_pose(actor.bind[id][0]).origin

func run() -> void:
	create_timer(8.).timeout.connect(quit.bind(1))
	var art=load("res://runtime3d/look_render.gd").new()
	var actor=load("res://runtime3d/wardrobe.gd").new()
	root.add_child(actor)
	actor.setup(art.load_art)
	var g:={"actor":actor,"goal":Vector3.ZERO,"variant":12,"active":false,"station":"prep"}
	var view:={"ACTOR_SCALE":preload("res://scripts/world_scale.gd").ACTOR,"actors":{}}
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	var crew:=Crew.new()
	var slot:={"id":"a","npc":{}}
	var chat:={"partnerId":"b","intent":"chat","startedAt":6500,"until":12000}
	crew._gesture(view,g,slot,chat,7500,{"b":Vector3.RIGHT})
	assert(is_equal_approx(g.yaw,PI*.5) and g.voice%2==0 and g.since==-1. and g.ends==4.5)
	var peer:={"goal":Vector3.RIGHT,"variant":2,"active":false,"station":"prep"}
	crew._gesture(view,peer,{"id":"b","npc":{}},chat.merged({"partnerId":"a"},true),7500,{"a":Vector3.ZERO})
	assert(is_equal_approx(peer.yaw,-PI*.5) and peer.voice%2==1 and peer.since==g.since)
	for intent in ["phone","idle","chat","lean","check","prep","wash","coach"]:
		var left:=_bone(actor,"Hand_L")
		var right:=_bone(actor,"Hand_R")
		var movement:=0.
		for sample in 121:
			var t:=sample/24.
			Idle.pose(g,intent,t,g.voice,5.-t)
			for foot in ["Foot_L","Foot_R"]:
				assert(_bone(actor,foot).distance_to(actor.rests[foot].origin)<.001)
			movement=maxf(movement,maxf(_bone(actor,"Hand_L").distance_to(left),_bone(actor,"Hand_R").distance_to(right)))
			if intent=="phone" and t>1. and t<4.:
				assert(g.phone.visible and g.phone.position.y>1.19 and g.phone.position.z>.36)
				assert(g.phone.position.distance_to(_bone(actor,"Hand_L"))<.14)
		assert(movement>.09 and not g.phone.visible)
	Idle.pose(g,"phone",1.)
	Idle.clear(g)
	assert(not g.phone.visible)
	actor.free()
	art.free()
	print("Verified idle poses, paired turns, phone pickup and release, and anchored feet.")
	quit()
