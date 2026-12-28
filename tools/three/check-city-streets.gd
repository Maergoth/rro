extends SceneTree
## Called by check-city-streets.mjs. Use the street viewport and actual district
## without a player, input capture, moving traffic, HUD or network connection.
const Terrain=preload("res://scripts/city_terrain.gd")
const Neighborhood=preload("res://scripts/city_neighborhood.gd")
const Venue=preload("res://scripts/city_venue.gd")
const Surface=preload("res://scripts/world_surface.gd")
const Video=Surface.Video
var directory:=OS.get_environment("RRO_STREET_TEST")
var config:Dictionary
var district:Neighborhood
var camera:Camera3D
var view:=SubViewport.new()
var frames:={}
var failed:=false

func read(name:String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(name)))

func _initialize() -> void:
	if directory.is_empty():
		quit(1)
		return
	config=read("audit.json")
	if config.render:
		root.unfocusable=true
		root.gui_disable_input=true
		root.position=Vector2i(-32000,-32000)
		if not root.unfocusable or root.position.x>-10000 or DisplayServer.get_name()=="headless":
			quit(1)
			return
	elif DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func capture(name:String,p:Vector2,target:Vector2,eye:=Neighborhood.EYE,at:=Neighborhood.EYE) -> void:
	district.stream(p)
	district.gallery=district.ground.height_at(p)
	camera.position=district.world(p,district.gallery+eye)
	var point:=district.world(target,district.ground.height_at(target)+at)
	camera.look_at(point)
	for i in (9 if config.render else 1):
		district.stream(p)
		district.tick(p,.03,camera)
		await process_frame
	frames[name]={"camera":[p.x,camera.position.y,p.y],"look_at":[point.x,point.y,point.z]}
	if not config.render:return
	await RenderingServer.frame_post_draw
	var path:String=config.out.path_join(district.region+"-"+name+".png")
	if root.get_texture().get_image().save_png(path)!=OK:
		failed=true
		push_error("Could not save "+path)

# Count houses available for drawing at street level in all directions.
# An active house can still be behind the camera or another building.
func counts(p:Vector2) -> Dictionary:
	var result:={"50m":0,"100m":0,"185m":0,"300m":0,"500m":0,"active":0,"with_geometry":0}
	for lot:Dictionary in district.project.ordinary:
		if lot.model=="plot":continue
		var r:=p.distance_to(Vector2(lot.centerX,lot.centerZ))
		if r>500.:continue
		result["500m"]+=1
		if r<=300.:result["300m"]+=1
		if r>185.:continue
		result["185m"]+=1
		if r<=100.:result["100m"]+=1
		if r<=50.:result["50m"]+=1
		if not district.active.has(lot.id):continue
		result.active+=1
		var block:Node3D=district.active[lot.id]
		for mesh:GeometryInstance3D in block.find_children("*","GeometryInstance3D",true,false):
			if mesh.is_visible_in_tree() and (mesh.visibility_range_end<=0. or mesh.visibility_range_end>=r):
				result.with_geometry+=1
				break
	result["copse_trunks"]=0
	for grove in district.copses.live.values():
		if not grove:continue
		for trunk:Rect2 in grove.solids:
			var location:=trunk.get_center()
			result.copse_trunks+=1
			if not grove.city_bounds.encloses(trunk) or not district.copses.clear_ground(district.ground,location):
				failed=true
				push_error(district.region+" grove crossing an approach, pad or water at "+str(location))
	if not result["185m"] or result.with_geometry!=result["185m"]:
		failed=true
		push_error(district.region+" missing residences at spawn "+str(result))
	return result

# A cardinal facade on a diagonal street can point the camera straight
# into a neighbour. Check both directions without moving the property.
func street_view(p:Vector2,forward:Vector2) -> Array[Vector2]:
	district.stream(p)
	var sidewalk:=p-forward*4.
	var target:=p+forward.orthogonal()*29.+forward*2.
	var best:=-1
	for step:float in [4.,7.,10.,1.]:
		var eye:=p-forward*step
		for sign_value:float in [1.,-1.]:
			var point:=p+forward.orthogonal()*29.*sign_value+forward*2.
			var clear:=0
			for i in range(16):
				var q:=eye.lerp(point,float(i)/29.)
				if not district.clear_at(q,q,.22):break
				clear+=1
			if clear>best:
				sidewalk=eye
				target=point
				best=clear
			if best>=12:return [sidewalk,target]
	return [sidewalk,target]

func sample(id:String,houses:Dictionary) -> void:
	var project:=read(id+".city")
	if project.revision!=config.revision:
		failed=true
		push_error("Unexpected survey revision for "+id)
		return
	var trip:Dictionary=project.trip
	var p:=Vector2(project.spawn.x,project.spawn.z)
	var f:=Vector2.UP.rotated(-project.spawn.yaw)
	var tangent:=f.orthogonal()
	frames={}
	district=Neighborhood.new()
	view.add_child(district)
	camera=Camera3D.new()
	district.add_child(camera)
	camera.near=.035
	camera.far=1300.
	camera.current=true
	district.clock={"localTime":"15:30","weather":{"cloud":.27}}
	district.configure(project,trip,houses,Terrain.new(),Venue.plan(trip))
	camera.environment=district.exterior
	district.open_restaurant()
	await capture("spawn",p,p+f)
	var stock:=counts(p)
	print(id," ",p," ",stock)
	await capture("entrance",p-f*9.,p+f*6.+tangent*3.5,Neighborhood.EYE,3.)
	await capture("street",p,p+tangent*30.+f*2.)
	# Preserve both of the original Tokyo study poses while the local
	# sign moves with the redeveloped address. Never use these for spawn.
	var overhead:=Vector2(353.55,7820.83) if id=="jp-kanto" else p
	await capture("aerial",overhead,overhead+Vector2.UP*.1,215.,0.)
	if id=="jp-kanto":
		await capture("comparison",Vector2(335.52,7802.261),Vector2(350.521,7799.267),Neighborhood.EYE,2.)
	var street:Array[Vector2]=[]
	for site:Dictionary in project.sites:
		var location:=Vector2(site.x,site.z)
		var forward:=Vector2.UP.rotated(-site.yaw)
		var along:=forward.orthogonal()
		if site.type=="urban":
			street=street_view(location,forward)
			await capture(site.type,street[0],street[1],Neighborhood.EYE,8.)
			await capture("urban-house",location-forward*11.,location+forward*4.+along*3.,Neighborhood.EYE,6.)
			await capture("urban-gardens",location-forward*16.,location+forward*45.+along*6.,72.,14.)
		else:
			await capture(site.type,location,location+along*15.+forward*2.)
			await capture(site.type+"-house",location-forward*7.,location+forward*8.+along*3.,Neighborhood.EYE,2.)
	var dusk:={"localTime":"18:28","weather":{"cloud":.24}}
	district.daylight._sample(dusk)
	district.ground.lighting.sync_sun()
	await capture("night",street[0],street[1],Neighborhood.EYE,8.)
	var file:=FileAccess.open(config.out.path_join(id+".json"),FileAccess.WRITE)
	if not file:
		failed=true
		push_error("Could not save street report for "+id)
	else:
		file.store_string(JSON.stringify({"region":id,"revision":config.revision,"clock":district.clock,
			"preset":config.preset,"rendered":config.render,"viewport":[view.size.x,view.size.y],
			"residences":stock,"sites":project.sites,"frames":frames},"  "))
	district.free()
	await process_frame

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.values.dlss=0
	Video.preset(config.preset)
	Video.apply_quality(root)
	var canvas:=Surface.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.own_world_3d=true
	canvas.mount(view)
	var houses:=read("houses.json")
	for id:String in config.ids:await sample(id,houses)
	print("Checked ",config.ids.size()," streets on ",config.revision)
	quit(int(failed))
