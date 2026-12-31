extends Node3D
## A reach anchored to the pet's moving crown. User movement and the
## normal first-person camera still own facing, movement and collision.
const Animal=preload("res://scripts/street_animals.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
const CROWN:=.128
const MAX_RISE:=.35
const REACH:=1.3
var hand:MeshInstance3D
var arm:MeshInstance3D
var pet:Animal
var eye_height:float
var time:=0.
var start:Vector2
var lowered:=0.
var lean:=Vector3.ZERO
var pitch:=0.

func reach(target:Animal,character:Dictionary,at:Vector2) -> void:
	var pigment:Color=Appearance.palette(Appearance.account(character)).skin
	var skin:=pigment.to_html(false)
	var nail:=pigment.lerp(Color("ffe3cf"),.28).to_html(false)
	var shape:=[[Vector3(0.,0.,.021),Vector3(.049,.024,.069),skin],
		[Vector3(-.04,-.008,-.008),Vector3(.018,.017,.043),skin],
		[Vector3(-.055,-.021,-.033),Vector3(.014,.015,.034),skin]]
	for i in 4:
		var x:float=(i-1.5)*.022
		var tip:float=[.089,.098,.092,.074][i]
		shape.append([Vector3(x,0.,-.047),Vector3(.012,.013,.038),skin])
		shape.append([Vector3(x,-.012,-tip+.009),Vector3(.011,.013,.028),skin])
		shape.append([Vector3(x,-.001,-tip),Vector3(.008,.003,.01),nail])
	hand=Animal.form("palm/"+skin,shape)
	arm=Animal.form("arm/"+skin,[[Vector3.ZERO,Vector3(.045,.044,.56),skin]])
	add_child(hand)
	add_child(arm)
	pet=target
	# Fit to the animal once, so a lifted chin or a step doesn't bob the
	# camera. Leave room above the crown for the hand and the taller ears.
	eye_height=pet.head_height()+CROWN*pet.scale.y+.34
	start=at
	hide()

func update_view(city) -> bool:
	if not is_instance_valid(pet) or city.driving() or city.ride.driver_id or city.exit_motion or city.furniture.active() or city.busy or city.player.distance_squared_to(start)>.24:return false
	var camera:Camera3D=city.camera
	var base:Vector3=pet.get_parent().position
	# A step off the curb or back from an outstretched arm can end a
	# stroke before the general movement limit. Allow a little drift.
	if absf(base.y-city.district.gallery)>MAX_RISE+.05 or city.player.distance_to(Vector2(base.x,base.z))>REACH+.1:return false
	var crown:=pet.head.global_position+Vector3.UP*CROWN*pet.scale.y
	if (crown-camera.global_position).normalized().dot(-camera.global_basis.z)<.64:return false
	var amount:=smoothstep(0.,.36,time)*(1.-smoothstep(1.37,1.8,time))
	var fore:=Vector3.FORWARD.rotated(Vector3.UP,city.aim)
	var right:=Vector3.RIGHT.rotated(Vector3.UP,city.aim)
	# Lower into a crouch, stroke between the ears and withdraw. Always
	# compute relative to this frame's original standing camera.
	var crouch:=clampf(camera.position.y-base.y-eye_height,0.,.84)
	lowered=crouch*amount
	# Preserve space for the muzzle as the animal turns to face us.
	var gap:=(base-camera.position).dot(fore)-pet.head.position.z*pet.scale.z
	var reach_distance:=clampf((gap-.18)*.65,0.,.39)
	lean=fore*(amount*reach_distance)
	camera.position+=Vector3.DOWN*lowered+lean
	var local_crown:Vector3=city.district.to_local(crown)
	var offset:=local_crown-camera.position
	camera.rotation.x=lerp_angle(city.tilt,atan2(offset.y,Vector2(offset.x,offset.z).length()),amount*.86)
	pitch=camera.rotation.x-city.tilt
	var elbow:=camera.position+right*.31-Vector3.UP*.35-fore*.18
	var end:=local_crown+fore*(.042*sin(12.*time))+Vector3.UP*(.025+.008*cos(12.*time))
	hand.position=(elbow-Vector3.UP*.38).lerp(end,amount)
	hand.rotation=Vector3(-.16+.12*cos(12.*time),city.aim+.16,-.13)
	# Transform the actual heel of the palm into the moving head's frame.
	# An off-axis reach or a tilt should move the compressed patch with it.
	pet.fur.local_stroke=true
	var palm:=hand.global_position-hand.global_basis.y*.024
	pet.fur.press(pet.head.to_local(palm),smoothstep(.24,.4,time)*(1.-smoothstep(1.32,1.51,time)))
	var wrist:=hand.position+hand.basis.z*.071
	arm.position=elbow.lerp(wrist,.5)
	arm.basis=Basis.looking_at(elbow-wrist,fore)*Basis.from_scale(Vector3(1.,1.,elbow.distance_to(wrist)))
	visible=amount>.01
	return true
