extends "check-commute-street.gd"
## Probe the posed skeleton, independently of the cockpit's arm solver.
## Pass a screenshot directory after -- to inspect three steering positions.
const STEPS:=24

func sample(cockpit,sign_x:float,limits:Dictionary,previous:Dictionary) -> void:
	var actor=cockpit.actor
	var rig:Skeleton3D=actor.rig
	var side:="_L" if sign_x>0. else "_R"
	var upper:Transform3D=rig.get_bone_global_pose(actor.bind["UpperArm"+side][0])
	var lower:Transform3D=rig.get_bone_global_pose(actor.bind["Forearm"+side][0])
	var hand:Transform3D=rig.get_bone_global_pose(actor.bind["Hand"+side][0])
	var rest_hand:Transform3D=actor.rests["Hand"+side]
	var rest_lower:Transform3D=actor.rests["Forearm"+side]
	var spin:Basis=hand.basis*rest_hand.basis.inverse()
	# tools/three/wardrobe.py authors Grip on two distinct rest poses. Measure
	# the middle of the finger curl in control space, including the fork pivot.
	var p:Vector3=(Vector3(-.032,-.983,.182) if sign_x>0 else Vector3(-.946,.259,.321)).normalized()
	var f:Vector3=(Vector3.LEFT if sign_x>0 else Vector3(.25,.97,-.05)).slide(p).normalized()
	var local:Transform3D=cockpit.controls.global_transform.affine_inverse()*rig.global_transform
	var center:=local*(hand.origin+spin*(p*.067+f*.029))
	var contact:Vector3=cockpit.contact_point(sign_x)
	var forearm:=(hand.origin-lower.origin).normalized()
	var flex:=rad_to_deg((lower.origin-upper.origin).angle_to(forearm))
	limits.flex_min=minf(limits.flex_min,flex)
	limits.flex_max=maxf(limits.flex_max,flex)
	limits.gap_mm=maxf(limits.gap_mm,1000.*center.distance_to(contact))
	limits.bend=maxf(limits.bend,rad_to_deg(forearm.angle_to(spin*p)))
	# Subtract the swing that aligns the forearm. The residual is twist
	# across the wrist seam, even on the tray-carrying right arm.
	var reference:=spin*(rest_hand.origin-rest_lower.origin).normalized()
	var aligned:=Basis(Quaternion(reference.normalized(),forearm))*spin
	var actual:=lower.basis*rest_lower.basis.inverse()
	limits.twist=maxf(limits.twist,rad_to_deg(actual.get_rotation_quaternion().angle_to(aligned.get_rotation_quaternion())))
	var expected:=Vector3.DOWN if cockpit.bike else -Vector3(contact.x,contact.y,0.).normalized()
	limits.curl=maxf(limits.curl,rad_to_deg(expected.angle_to(local.basis*spin*f)))
	var rotation:=spin.get_rotation_quaternion()
	if previous.has(side):
		limits.jump=maxf(limits.jump,rad_to_deg(rotation.angle_to(previous[side])))
	previous[side]=rotation

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	for sku in ["bike","cargo-bicycle-01","vesper-wedge-supercar-00"]:
		var data:=fixture(13.)
		data.vehicle=sku
		data.boarded=true
		var b:=make(data)
		var cockpit=b.cockpit
		check(cockpit.actor.scale.is_equal_approx(Vector3.ONE*preload("res://scripts/world_scale.gd").ACTOR),sku+" seated player scale")
		check(b.driving and b.bicycle==(sku!="vesper-wedge-supercar-00"),sku+" seat")
		check(is_instance_valid(cockpit.hands) and cockpit.hands.skin.get_bind_count()==4,sku+" fitted hands")
		var left:Vector3=cockpit.contact_point(1.)
		var right:Vector3=cockpit.contact_point(-1.)
		check(left.x<0. and right.is_equal_approx(Vector3(-left.x,left.y,left.z)),sku+" mirrored grips")
		if b.bicycle:
			check(left.distance_to(Vector3(-.246,0.,0.))<.025,sku+" handlebar grip")
		else:
			check(absf(left.length()-.189)<.005 and absf(left.z)<.005,sku+" wheel rim")
		var limits:={"flex_min":180.,"flex_max":0.,"gap_mm":0.,"bend":0.,"twist":0.,"jump":0.,"curl":0.}
		var previous:={}
		var first:=Basis.IDENTITY
		b.pitch=-.83 if b.bicycle else -.57
		b.speed=3.
		b.hud.refresh(1.)
		for i in range(-STEPS,STEPS+1):
			b.steering=float(i)/STEPS
			b.update_camera(.3 if i==-STEPS else 1./60.)
			if i==-STEPS:first=cockpit.controls.basis
			for sign_x in [-1.,1.]:sample(cockpit,sign_x,limits,previous)
			if i in [-STEPS,0,STEPS]:await shot("%s-grip-%d"%[sku,i])
		print(sku," grip ranges (mm, degrees) ",limits)
		check(first.x.angle_to(cockpit.controls.basis.x)>.3,sku+" steering reaches both locks")
		check(limits.gap_mm<1.,sku+" palms stay on grips")
		check(limits.flex_min>1. and limits.flex_max<135.,sku+" elbows stay flexed")
		check(limits.bend<(25. if b.bicycle else 45.) and limits.twist<1.,sku+" wrists remain aligned with forearms")
		check(limits.curl<60.,sku+" fingers close around the control")
		check(limits.jump<4.,sku+" hands turn continuously")
		if b.bicycle:
			b.steering=0.
			b.update_camera(.3)
			var lever:Node3D=cockpit.levers[0]
			var rest:=lever.rotation.y
			b.speed=1.
			b.update_camera(.15)
			check(cockpit.hands.get_blend_shape_value(0)>.99 and lever.rotation.y>rest+.3,sku+" brake squeeze")
			await shot(sku+"-braking")
			b.update_camera(.2)
			check(cockpit.hands.get_blend_shape_value(0)<.01 and is_equal_approx(lever.rotation.y,rest),sku+" release brakes")
		b.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
