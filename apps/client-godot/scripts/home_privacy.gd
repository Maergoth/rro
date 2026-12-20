extends RefCounted
## Local and visiting players use the same temporary rig. Each viewport aims
## its own two bars, with ordinary depth testing against intervening scenery.
const Form=preload("res://scripts/home_mannequin.gd")
const CENTERS:=[Vector3(0,1.273,.01),Vector3(0,.802,0)]
var bars:Array[Node3D]=[]
var model
var water:=false
var seat:=Vector3.ZERO
var time:=0.

func begin(room,actor,profile:Dictionary,shower:bool) -> void:
	model=actor
	water=shower
	var look:Dictionary=room.appearance.account(profile.merged({"accessories":[]},true))
	var keep:=PackedStringArray(["person",room.wardrobe.HEADS[look.head]])
	for part in room.wardrobe.outfit(look):
		if part in room.wardrobe.HAIR:keep.append(part)
	actor.equip(keep)
	actor.style(look)
	Form.fit(actor,look.broad)
	room.renderer.contours.clear()
	for center:Vector3 in CENTERS:
		var band:=MeshInstance3D.new()
		var panel:=QuadMesh.new()
		panel.size=Vector2(.655,.157 if bars.is_empty() else .19)
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("090b10")
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		# Draw after translucent water, while still respecting solid walls.
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority=90
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
		panel.material=mat
		band.mesh=panel
		band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		actor.add_child(band)
		band.position=center
		var caption:=Label3D.new()
		caption.text="[CENSORED]"
		caption.render_priority=91
		caption.font=preload("res://scripts/atlas_ui.gd").font(800)
		caption.pixel_size=.0017
		caption.font_size=52
		caption.outline_size=0
		band.add_child(caption)
		bars.append(band)

func soak(basin:Dictionary,scale:float) -> void:
	var surface:=preload("res://scripts/home_bath.gd").new()
	model.add_child(surface)
	surface.rotation.y=-PI*.5
	surface.scale=Vector3.ONE/scale
	surface.run(basin,true)
	seat=Vector3(0,basin.height-.245,-.38*basin.r.x)/scale
	for child in model.get_children():
		if child is Label3D:child.position+=seat-Vector3(0,.9,.13)

func animate(camera:Camera3D,dt:float) -> void:
	time+=dt
	model.pose(0,0.,1.,sin(time*3.))
	var wave:=sin(time*5.9)
	var lean:=-.23+.012*sin(time*2.) if seat else 0.
	if seat:model.rig.set_bone_pose_position(model.bind.Pelvis[0],seat)
	model.swing_joint("Spine",Basis(Vector3.RIGHT,lean)*Basis(Vector3.UP,.06*wave))
	model.swing_joint("Head",Basis(Vector3.RIGHT,.1+.068*sin(time*4.1)))
	for s in [-1.,1.]:
		var side:="_R" if s<0 else "_L"
		var target:=Vector3(.105*s,1.18+s*.123*wave,.224)
		var tangent:=Vector3(-s,.2,.12)
		if water:
			target=Vector3(.136*s,1.65+s*.045*wave,.105+.052*cos(time*6.7))
			tangent=Vector3(-s,.86,-.34)
		elif seat:
			model.orient("Thigh"+side,Basis(Vector3.RIGHT,-1.98))
			model.orient("Shin"+side,Basis(Vector3.RIGHT,-1.15))
			model.orient("Foot"+side,Basis(Vector3.RIGHT,-1.04))
			target=seat+Vector3(.18*s,.22+.015*wave,.29)
			tangent=Vector3(-.2*s,-.12,1.)
		model.grip(side,target,tangent)
	for i in bars.size():
		var anchor:Node3D=bars[i]
		var center:Vector3=CENTERS[i]
		if seat:center=seat+Basis(Vector3.RIGHT,lean)*(center-Vector3.UP*.9)
		var eye:Vector3=model.to_local(camera.global_position)
		var offset:Vector3=eye-center
		# Preserve the projected width even when the viewer walks right up.
		# Depth testing still hides the bar behind walls and other bystanders.
		var depth:=maxf(.01,offset.length())
		var shift:=minf(.39,depth*.78)
		var toward:=offset/depth
		if camera.projection==Camera3D.PROJECTION_ORTHOGONAL:
			toward=(model.global_basis.inverse()*camera.global_basis.z).normalized()
			depth=INF
		else:
			shift=minf(shift,maxf(0.,depth-2.*camera.near/model.global_basis.get_scale().z))
		anchor.position=center+toward*shift
		anchor.scale=Vector3.ONE*(1.-shift/depth)
		# At a steep angle the full depth of the leg join projects vertically.
		# Give it extra coverage without stretching the lettering.
		var extra:=1.+.42*absf(toward.y) if i==1 else 1.
		anchor.scale.y*=extra
		anchor.get_child(0).position=toward*.008
		var facing:Basis=model.global_basis.orthonormalized().inverse()*camera.global_basis.orthonormalized()
		anchor.get_child(0).basis=Basis.from_scale(Vector3(1.,1./extra,1.))*facing
