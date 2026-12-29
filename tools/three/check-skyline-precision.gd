extends SceneTree
## Opt-in Vulkan readback. Render a strip per address using the actual
## skyline vertex stage. Any rounded instance flag produces a red strip.
const Skyline=preload("res://scripts/city_skyline.gd")
const Horizon=preload("res://scripts/district_horizon.gdshader")
const COUNT:=105

func _initialize() -> void:
	if DisplayServer.get_name()=="headless" or not "--readback" in OS.get_cmdline_user_args():
		quit(1)
		return
	root.unfocusable=true
	root.gui_disable_input=true
	root.position=Vector2i(-32000,-32000)
	if not root.unfocusable or root.position.x>=-10000:
		quit(1)
		return
	run.call_deferred()

func run() -> void:
	var target:=SubViewport.new()
	target.size=Vector2i(COUNT*4,16)
	target.own_world_3d=true
	target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	target.add_child(Camera3D.new())
	var material:=ShaderMaterial.new()
	var shader:=Shader.new()
	var code:=Horizon.code
	# Keep the production unpack including the fractional style varying.
	code=code.left(code.find("\n}",code.find("void vertex()")))
	shader.code=code.replace("void vertex()", "uniform float height; varying flat int expected; void vertex()")+"""
	expected=INSTANCE_ID;
	POSITION=vec4((float(INSTANCE_ID)+VERTEX.x+.5)*2./105.-1.,VERTEX.y*2.,.5,1.);
}
void fragment(){
	bool ok=int(round(fract(detail.x)*128.))==expected && floor(detail.x)==7.;
	ok=ok && floor(levels)==height && int(fract(levels)*64.)==63;
	ALBEDO=ok ? vec3(0.,1.,0.) : vec3(1.,0.,0.);
}
"""
	material.shader=shader
	var lots:=[]
	lots.resize(COUNT)
	var found:=0
	for n in 10000:
		var id:="mx-central/home/%d/0"%(173+n*7919)
		var room:=posmod(hash(id),100001)%COUNT
		if lots[room]!=null:continue
		lots[room]={"id":id,"region":"mx-central","width":14.,"depth":14.,
			"centerX":20.,"centerZ":10.,"facing":-1,"lateral":true,"padCm":0.}
		found+=1
		if found==COUNT:break
	assert(found==COUNT)
	for height in [18,20]:
		for lot:Dictionary in lots:lot.stories=height
		material.set_shader_parameter("height",float(height))
		var page:=Skyline.Page.new(lots,BoxMesh.new(),material)
		page.batch.custom_aabb=AABB(Vector3(-1,-1,-2),Vector3(2,2,1))
		for i in COUNT:page.show_at(page.batch.multimesh,i,i)
		target.add_child(page.batch)
		for i in 3:await RenderingServer.frame_post_draw
		var pixels:=target.get_texture().get_image()
		for i in COUNT:
			var sample:=pixels.get_pixel(i*4+2,8)
			if sample.g<.7 or sample.r>.15:
				push_error("Height %d room %d decoded incorrectly: %s"%[height,i,sample])
				quit(1)
				return
		page.batch.free()
		print(COUNT," skyline codes survived Vulkan readback at ",height," storeys.")
	quit()
