extends "res://scripts/grill_camera.gd"
## The fountain is built on the actual service counter by room_interiors.
## Use its local coordinates, including when a counter is rotated or wider.
const BOTTOM:=1.087
const HEIGHT:=.166
const SPOUT:=1.315
const Brewer=preload("res://scripts/brew_machine.gd")
var brewing:=false
var cup:Node3D
var liquid:MeshInstance3D
var stream:MeshInstance3D
var band:MeshInstance3D
var tap:=1
var _training:=false

func begin_training(view:Control) -> void:
	_training=true
	_view=view
	_id="training"
	_elapsed=DURATION
	active=true
	update(0.)

func _cylinder(parent:Node3D,radius:float,tint:Color,y:float,h:float) -> MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	mesh.radial_segments=28
	mesh.rings=1
	mesh.height=1.
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=.26
	if tint.a<1.:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var piece:=MeshInstance3D.new()
	piece.mesh=mesh
	piece.material_override=mat
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	piece.position.y=y
	piece.scale.y=h
	return piece

func _glass(model:Node3D) -> void:
	cup=Node3D.new()
	cup.name="PourGlass"
	model.add_child(cup)
	_cylinder(cup,.042,Color("b9f4ff34"),HEIGHT*.5,HEIGHT)
	_cylinder(cup,.0425,Color("c2e3e8"),0.,.008)
	_cylinder(cup,.043,Color("dbf8fa9c"),HEIGHT,.004)
	liquid=_cylinder(cup,.040,Color.WHITE,0.,.001)
	stream=_cylinder(cup,.005,Color.WHITE,0.,.001)
	band=_cylinder(cup,.043,Color("aff36793"),.1,.01)
	stream.hide()
	liquid.hide()
	band.hide()

func update(delta:float) -> void:
	if not active:return
	if not is_instance_valid(_view) or not is_instance_valid(_view.placed.get(_id)):
		finish()
		return
	var model:Node3D=_view.placed[_id]
	if not is_instance_valid(cup):_glass(model)
	cup.visible=not brewing
	cup.position=Vector3(.062+.086*tap,BOTTOM,-.172)
	var lens:Camera3D=_view.lens
	var center:=model.to_global(Vector3(.191,1.256,-.16))
	var span:=maxf(.59,.74*model.global_basis.x.length()*_view.size.y/maxf(1.,_view.size.x))
	if _training:span=.48
	var offset:=model.global_basis.z.normalized()+Vector3.UP*.12
	if brewing:
		center=model.to_global(Brewer.OFFSET+Brewer.FOCUS)
		offset=model.global_basis.z.normalized()+Vector3.UP*.23
	var aim:=Transform3D(Basis.IDENTITY,center+offset*span/(2.*tan(deg_to_rad(22.)))).looking_at(center,Vector3.UP)
	_elapsed=minf(DURATION,_elapsed+maxf(delta,0.))
	settled=_elapsed>=DURATION
	var t:=smoothstep(0.,DURATION,_elapsed)
	lens.fov=lerpf(_start_fov,44.,t)
	lens.near=.018
	lens.global_transform=aim if settled else _from.interpolate_with(aim,t)
	if _training:return
	for group:Dictionary in [_view.actors,_view.coworkers.crew,_view.diners.guests]:
		for key in group:
			var body:Node3D=group[key].actor
			if is_instance_valid(body) and body.global_position.distance_squared_to(lens.global_position)<.68:_hide(body)
	_light(lens)

func point(slot:int) -> Vector2:
	if not settled or not is_instance_valid(cup):return OFFSCREEN
	var world:Vector3=cup.get_parent().to_global(Vector3(.062+.086*slot,1.408,-.096))
	return _view.get_global_transform_with_canvas()*_view.project_to_floor(world)

func fill(level:float,goal:float,margin:float,color:Color,running:bool,over:bool) -> void:
	if not is_instance_valid(cup):return
	if _training:cup.position.x=.062+.086*tap
	var height:=HEIGHT*clampf(level,0.,1.)
	liquid.visible=height>.0001
	liquid.scale.y=maxf(.0001,height)
	liquid.position.y=height*.5
	liquid.material_override.albedo_color=color
	stream.visible=running
	stream.scale.y=SPOUT-BOTTOM-height
	stream.position.y=height+stream.scale.y*.5
	stream.material_override.albedo_color=color.lightened(.12)
	band.show()
	band.position.y=HEIGHT*goal
	band.scale.y=maxf(.003,HEIGHT*2.*margin)
	band.material_override.albedo_color=Color("ff5848d0") if over else Color("aafa68aa")

func finish() -> void:
	brewing=false
	if is_instance_valid(cup):
		cup.hide()
		cup.queue_free()
		cup=null
	if _training:_view=null
	super.finish()
