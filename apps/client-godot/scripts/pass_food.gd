extends SubViewport
## Render the loose portions together once. Dragging reuses regions of the
## same transparent texture, so the plate belongs only to the pass surface.
const TILE:=256
const Props=preload("res://scripts/service_props.gd")
var regions:={}
var models:=Props.new()

func bake(recipe:Dictionary) -> void:
	var parts:={}
	if recipe.get("artId") and not recipe.has("burger"):
		var data:={"menuId":recipe.artId,"temperature":recipe.get("temperature","")}
		parts.main=models.serving(data,0,false,true)
		if recipe.get("modifiers",[]):
			data.modifiers=recipe.modifiers
			parts.finished=models.serving(data,0,false,true)
	for slot in ["sideArt","secondSideArt"]:
		if not recipe.get(slot):continue
		var side:Dictionary=recipe[slot]
		var data:={"side":side.id,"sideModifiers":side.get("modifiers",[])}
		parts[slot]=models.serving(data,0,false,true)
	if parts.is_empty():return
	own_world_3d=true
	transparent_bg=true
	size=Vector2i(TILE*parts.size(),TILE)
	msaa_3d=Viewport.MSAA_2X
	render_target_update_mode=SubViewport.UPDATE_ONCE
	var eye:=Camera3D.new()
	eye.projection=Camera3D.PROJECTION_ORTHOGONAL
	eye.size=1.
	eye.position.z=3.
	var light:=Environment.new()
	light.background_mode=Environment.BG_COLOR
	light.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	light.ambient_light_color=Color("fff8ed")
	light.ambient_light_energy=.55
	eye.environment=light
	add_child(eye)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-37,-27,0)
	sun.light_energy=.73
	add_child(sun)
	for key in parts:
		var part:=MeshInstance3D.new()
		part.mesh=parts[key]
		var main:bool=key in ["main","finished"]
		var tilt:=Basis(Vector3.RIGHT,1.17)*Basis(Vector3.UP,-.83 if main else .72)
		var bounds:AABB=Transform3D(tilt,Vector3.ZERO)*part.get_aabb()
		var factor:=.95/maxf(.001,maxf(bounds.size.x,bounds.size.y))
		var index:=regions.size()
		part.basis=tilt.scaled(Vector3.ONE*factor)
		part.position=Vector3(index-(parts.size()-1)*.5,0,0)-bounds.get_center()*factor
		add_child(part)
		regions[key]=Rect2(index*TILE,0,TILE,TILE)

func paint(canvas:CanvasItem,key:String,center:Vector2,diameter:float) -> bool:
	if not regions.has(key):return false
	var extent:=Vector2.ONE*diameter
	var rect:=Rect2(center-extent*.5,extent)
	var tex:=get_texture()
	canvas.draw_texture_rect_region(tex,Rect2(rect.position+Vector2(1.,3.)*diameter/140.,extent),regions[key],Color("45281052"))
	canvas.draw_texture_rect_region(tex,rect,regions[key])
	return true
