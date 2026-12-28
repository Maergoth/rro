extends RefCounted
## Turn the server's own eyes toward the guest once. Track the moving head
## on screen after that, without making each nod move the player's camera.
const Face=preload("res://scripts/face_hint.gd")
const FACE_ROW:=.445
const TABLET_ROW:=.26
const TURN_SECONDS:=.24
var room
var party:String
var guest_key:String
var framed:=false
var start:Vector2
var target:Vector2
var elapsed:=-1.
var gaze:=-1.
var address:Dictionary={}
var speaking:=false

func setup(floor_view,party_id:String,seat:int) -> void:
	release()
	room=floor_view
	party=party_id
	# The party index spans joined tables. A chair index restarts at each top.
	guest_key=party+"/"+str(seat-1)

func set_speaking(value:bool) -> void:
	speaking=value
	if address:address.speaking=value

# Look up the speaking diner's own ink map once per live greeting. Both
# batched outfits and individual face meshes have a per-person ink material.
func greeting_face() -> ShaderMaterial:
	var guest:=_speaker()
	var actor:Node3D=guest.get("actor")
	if not is_instance_valid(actor) or not actor.is_visible_in_tree():return null
	var eye:Vector3=room.iso.lens.global_position
	var center:Vector3=Face.head_pose(actor)*Face.SKULL
	if not Face.clear_line(Vector2(eye.x,eye.z)*2.,Vector2(center.x,center.z)*2.,room.layout.get("walls",[])):return null
	for piece in actor.find_children("*","MeshInstance3D",true,false):
		if not piece.is_visible_in_tree() or not piece.mesh:continue
		for i in piece.mesh.get_surface_count():
			var paint:=piece.get_surface_override_material(i) as ShaderMaterial
			if paint and paint.get_shader_parameter("ink_map") and (paint.get_shader_parameter("portrait") or paint.get_shader_parameter("guest_fabric")):
				return paint
	return null

func _detach() -> void:
	if address:
		address.active=false
		address={}
	elapsed=-1.
	gaze=-1.
	framed=false

func release() -> void:
	_detach()
	room=null
	speaking=false

func _speaker() -> Dictionary:
	var view=room.iso
	var guest:Dictionary=view.diners.guests.get(guest_key,{})
	if guest:
		if guest.leaving or guest.has("trip") or guest.sit<.95:return {}
		return guest
	# A visiting player sits on their presence rig instead of an NPC rig.
	for booking in room.snapshot.get("parties",[]):
		if booking.id==party and booking.get("guestCharacterId"):
			return view.actors.get(booking.guestCharacterId,{}).get("seat",{})
	return {}

func update(delta:float,down:float=0.,track_only:=false) -> Vector2:
	if not is_instance_valid(room) or not is_instance_valid(room.iso) or not is_instance_valid(room.floor_hud):return Vector2.INF
	var guest:=_speaker()
	var actor:Node3D=guest.get("actor")
	if not is_instance_valid(actor) or not actor.is_visible_in_tree():
		_detach()
		return Vector2.INF
	if address and not is_same(address,guest.get("address")):_detach()
	var center:Vector3=Face.head_pose(actor)*Face.SKULL
	var lens:Camera3D=room.iso.lens
	# A manager can keep walking during a check-in. Follow the guest's
	# gesture without steering the camera or addressing them through walls.
	if track_only:
		var eye:=lens.global_position
		if eye.distance_squared_to(center)>25. or not Face.clear_line(Vector2(eye.x,eye.z)*2.,Vector2(center.x,center.z)*2.,room.layout.get("walls",[])):
			_detach()
			return Vector2.INF
	if elapsed<0.:
		var eye:=lens.global_position
		if not Face.clear_line(Vector2(eye.x,eye.z)*2.,Vector2(center.x,center.z)*2.,room.layout.get("walls",[])):return Vector2.INF
		var ray:Vector3=center-eye
		# The pelvis stays in the chair. Split a limited turn between the
		# guest's waist and neck even if approached from behind.
		var toward:Vector3=actor.global_basis.orthonormalized().inverse()*-ray
		var previous:Dictionary=guest.get("address",{})
		address={"active":true,"speaking":speaking,"at":guest.get("clock",0.),
			"attention":previous.get("attention",0.),"talk":previous.get("talk",0.),
			"yaw":clampf(atan2(toward.x,toward.z),-1.26,1.26),
			"pitch":clampf(-atan2(toward.y,Vector2(toward.x,toward.z).length()),-.44,-.035)}
		guest.address=address
		# Keep the original sightline. Tilting to read never accumulates
		# offsets or picks up the guest's animated head motion.
		start=Vector2(room.look_yaw,room.look_pitch)
		target=Vector2(atan2(-ray.x,-ray.z),atan2(ray.y,Vector2(ray.x,ray.z).length()))
		elapsed=0.
	down=clampf(down,0.,1.)
	if not track_only and (not framed or down!=gaze):
		gaze=down
		elapsed+=delta
		var t:=smoothstep(0.,TURN_SECONDS,elapsed)
		var row:=lerpf(FACE_ROW,TABLET_ROW,down)
		var rise:=atan((1.-2.*row)*tan(deg_to_rad(lens.fov)*.5))
		var pitch:=lerpf(start.y,clampf(target.y-rise,-1.35,1.23),t)
		var yaw:float=room.look_yaw if framed else lerp_angle(start.x,target.x,t)
		if not is_equal_approx(room.look_yaw,yaw) or not is_equal_approx(room.look_pitch,pitch):
			room.look_yaw=yaw
			room.look_pitch=pitch
			room.floor_hud._eye()
		framed=elapsed>=TURN_SECONDS
	if lens.is_position_behind(center):return Vector2.INF
	return room.iso.position+room.iso.project_to_floor(center)
