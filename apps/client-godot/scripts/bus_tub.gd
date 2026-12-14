extends RefCounted
## Hold the tub level in room metres, independently of the rig's size.
const GRIP=Vector3(.266,.199,0)
const ANCHOR=Vector3(0,.697,.355)
const PIECE_SCALE=Vector3(1.,.72,1.)

static func sync(view,worker:Dictionary,pieces:int) -> void:
	if int(worker.get("carried",0))==pieces:return
	worker.carried=pieces
	var actor=worker.actor
	if worker.has("tub"):
		worker.tub.free()
		worker.erase("tub")
	for piece in actor.active.get("tray",[]):piece.visible=pieces==0
	for link in actor.rig.get_children():
		if link is BoneAttachment3D and link.name.begins_with("Equip_") and "Hand" in link.name:link.visible=pieces==0
	if pieces==0:return
	var tub:=Node3D.new()
	actor.add_child(tub)
	tub.name="BusTub"
	worker.tub=tub
	tub.scale=Vector3.ONE/view.ACTOR_SCALE
	var model:Node3D=view.mounted_art(tub,"bus-tub-10",Vector3.ZERO)
	model.scale=PIECE_SCALE
	for i in mini(4,ceili(pieces/3.)):
		var x:=.114*(1 if i%2 else -1) if pieces>3 else 0.
		var dishes:Node3D=view.place(tub,"P019",Vector3(x,.214+floorf(i*.5)*.051,0),.48*i)
		dishes.scale=Vector3.ONE*(.655 if pieces>3 else .82)
	pose(worker,view.ACTOR_SCALE)

static func pose(worker:Dictionary,scale:float) -> void:
	var gait:=float(worker.stride)*TAU
	var sway:=Vector3(-.014*sin(gait),-.016-.009*cos(2*gait),.005*sin(gait))*float(worker.weight)
	var center:=ANCHOR+sway
	worker.tub.position=center/scale
	for sign_x in [-1.,1.]:
		var side:="_L" if sign_x>0 else "_R"
		var target:Vector3=center+GRIP*Vector3(sign_x,1,1)
		worker.actor.grip(side,target/scale,Vector3(-sign_x*.017,-.036,.083))
