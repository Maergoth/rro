extends "res://scripts/fountain_camera.gd"
## Frame the actual dispenser and the rail in the same room. One glass
## follows the selected spout and moves onto the pad the player indicates.
const Art=preload("res://scripts/dispenser_art.gd")
var gun:=false
var count:=4
var placing:=false
var pad:=-1
var transition:=0.

func update(delta:float) -> void:
	if not active:return
	if not is_instance_valid(_view) or not is_instance_valid(_view.placed.get(_id)):
		finish()
		return
	var model:Node3D=_view.placed[_id]
	if not is_instance_valid(cup):_glass(model)
	transition=move_toward(transition,1. if placing else 0.,delta/.3)
	var k:=smoothstep(0.,1.,transition)
	var start:=Vector3(Art.GUN.x,.943,Art.GUN.z) if gun else Vector3(Art.spout_x(tap,count),BOTTOM,-.172)
	var end:=pad_pos(pad) if pad>=0 else Vector3(.39,1.12,-.086) if gun else Vector3(0,1.02,.02)
	cup.position=start.lerp(end,k)+Vector3.UP*(sin(k*PI)*.18)
	var focus:Vector3=Art.GUN-Vector3.UP*.11 if gun else Vector3(.191,1.25,-.16)
	var tray:=Vector3(.45,1.02,-.33) if gun else Vector3(0,.95,.235)
	var center:=model.to_global(focus.lerp(tray,k))
	var span:=lerpf(.52 if gun else .62,.87,k)
	var across:=lerpf(.47 if gun else .58,1.16,k)
	span=maxf(span,across*model.global_basis.x.length()*_view.size.y/maxf(1.,_view.size.x))
	var angle:=lerpf(.12,1.27,k)
	var offset:=model.global_basis.z.normalized()*cos(angle)+Vector3.UP*sin(angle)
	var aim:=Transform3D(Basis.IDENTITY,center+offset*span/(2.*tan(deg_to_rad(22.)))).looking_at(center,Vector3.UP)
	_elapsed=minf(DURATION,_elapsed+maxf(delta,0.))
	settled=_elapsed>=DURATION
	var lens:Camera3D=_view.lens
	var t:=smoothstep(0.,DURATION,_elapsed)
	lens.fov=lerpf(_start_fov,44.,t)
	lens.near=.012
	lens.global_transform=aim if settled else _from.interpolate_with(aim,t)
	_clear_sightline(center)
	_light(lens)

func pad_pos(i:int) -> Vector3:
	return _view.bar_art._slot(i) if gun else Vector3(-.374+.217*(i%4),.924,.34-.2*(i>>2))

func anchor(p:Vector3) -> Vector2:
	if not active or not settled or not is_instance_valid(cup):return OFFSCREEN
	return _view.get_global_transform_with_canvas()*_view.project_to_floor(cup.get_parent().to_global(p))

func point(slot:int) -> Vector2:
	return anchor(Art.button(slot,count,gun))
