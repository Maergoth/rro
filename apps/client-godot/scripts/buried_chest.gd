extends "res://scripts/scenery.gd"
## One compact batch per public treasure, streamed with the occupied quay.
func build(district:Node3D,material:ShaderMaterial,row:Dictionary) -> void:
	district.add_child(self)
	set_process(false)
	_paint=material
	position=Vector3(row.x,.025,row.z)
	rotation.y=fposmod(hash(row.id)*.00031,TAU)
	_rng.seed=hash(row.id)
	for i in 21:
		var direction:=Vector2.from_angle(TAU*i/21.)
		var v:Vector2=direction*_rng.randf_range(.48,.72)
		_crown(v.x,.025,v.y,.37,_rng.randf_range(.12,.31),.39,_pick(["815138","965c3d","b27b50","744a32"]))
	_crown(0.,.026,0.,1.45,.59,1.18,"91603c")
	# Tip the lid of a brass-bound oak chest through the soil.
	var box:=Node3D.new()
	add_child(box)
	box.position=Vector3(.17,.043,0)
	box.rotation=Vector3(.17,.31,.39)
	_box(0.,.11,0.,.78,.24,.447,"452f27")
	for i in 6:
		_box(i*.122-.305,.133,0.,.116,.20,.451,"84472c" if i%2 else "9b5031")
	for j in 5:
		var z:=(j-2)*.086
		var h:=.32-1.86*z*z
		_box(0,h-.05,z,.79,.105,.084,"a05d33")
		for side in [-1.,1.]:_box(side*.307,h,z,.053,.04,.087,"d99d47")
	for side in [-1.,1.]:
		_box(side*.307,.171,0,.057,.23,.48,"d99d47")
		for sign_z in [-1.,1.]:_box(0.,.212,sign_z*.237,.805,.035,.031,"ffcc66")
	_box(0.,.191,.254,.131,.144,.036,"f7b94c")
	_box(0.,.18,.276,.036,.061,.015,"493725")
	_bake(box)
