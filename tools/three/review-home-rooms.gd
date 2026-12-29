extends "check-home-entry.gd"
## An isolated street camera. Use --rooms alone to check each camera and
## fixture headless, or add --render for an approved offscreen review.
const Closet=preload("res://scripts/home_closet.gd")
const Bath=preload("res://scripts/home_bath.gd")
var tour:Tour

func run() -> void:
	setup_address()
	await process_frame
	await visit_home("cold")
	tour=city.tours[lot.id]
	await ceiling_views()
	if lot.get("tower",false):
		await room_view("counter",Vector2(5.5,4.6),Vector2(3.5,7),.88)
		await room_view("kitchen",Vector2(5.5,4.5),Vector2(8.5,7.5),.82)
		await room_view("shower",Vector2(8.5,4.8),Vector2(8,1),1.)
		var cabinet:=model("shower")
		var closet:=Closet.new()
		closet.room=tour.rooms[0]
		assert(closet.begin(cabinet,true))
		var offset:=closet.framing*closet.distance
		lens.position=cabinet.to_global(Vector3(offset.x,1.058,offset.y))
		lens.look_at(cabinet.to_global(Vector3(0.,1.018,0.)))
		lens.fov=clampf(rad_to_deg(2.*atan(1.11/closet.distance)),58.,114.)
		closet.free()
		await inspect_view("shower-clearance")
	else:
		var tub:=model("brook-bath")
		var water:=Bath.new()
		tub.add_child(water)
		water.run(tub.get_meta("basin"),true)
		for hour in ["15:30","21:30"]:
			city.clock.localTime=hour
			city.daylight._sample(city.clock)
			for room in tour.rooms:room.outdoor_light(city.clock)
			var tag:="-day" if hour=="15:30" else "-night"
			await room_view("bath"+tag,Vector2(9.55,4.2),Vector2(9.55,1),.56)
			await room_view("hall"+tag,Vector2(9.5,14.5),Vector2(11,5),1.)
			await room_view("desk"+tag,Vector2(4.9,10.5),Vector2(2.5,15),.9)
			await room_view("kitchen"+tag,Vector2(12,8),Vector2(14,1),.9)
			await room_view("upstairs"+tag,Vector2(5.,6.5),Vector2(2.,1.8),.7,1)
			await room_view("laundry"+tag,Vector2(14.5,5.),Vector2(13.5,1.),.8,1)
			await room_view("landing"+tag,Vector2(9.5,14.5),Vector2(11,5),1.,1)
	tour=null
	city.free()
	await process_frame
	print("Entry passed ",lot.address)
	quit()

# The rocker and the lens share one opaque shader. The circuit state
# belongs to each room and should not darken a lamp one floor above.
func ceiling_views() -> void:
	var home:=tour.rooms[0]
	var light:=home.canopy.get_child(1) as MeshInstance3D
	var tile:Vector2i=home.overhead[0].get_meta("tile")
	var upstairs:Tour.Room=city.tours[lot.id+"/2"].rooms[0] if lot.get("tower",false) else tour.rooms[1]
	var other:=upstairs.canopy.get_child(1) as MeshInstance3D
	assert(light.mesh==other.mesh and not light.material_override and not other.material_override)
	lens.position=light.global_position+Vector3(.4,-.84,.26)
	lens.look_at(light.global_position)
	await inspect_view("ceiling-on")
	assert(not home.toggle_lights(tile))
	assert(light.material_override and not other.material_override)
	assert(light.material_override.shader==other.mesh.surface_get_material(0).shader)
	assert(light.material_override.get_shader_parameter("diffuser_glow")==Color.BLACK)
	await inspect_view("ceiling-off")
	assert(home.toggle_lights(tile) and not light.material_override)

func model(id:String) -> Node3D:
	var room:=tour.rooms[0]
	var item:Dictionary=room.draft.plan.objects.filter(func(p):return p.definitionId==id).front()
	return room.placements[item.id].model

func room_view(label:String,from:Vector2,towards:Vector2,y:float,level:=0) -> void:
	city.gallery=tour.base+level*Tour.HEIGHT
	lens.position=District.world(tour.point(from),city.gallery+District.EYE)
	lens.look_at(District.world(tour.point(towards),city.gallery+y))
	await inspect_view(label)

func inspect_view(label:String) -> void:
	var p:=District.flat(lens.position)
	for i in 12:
		assert(not render or (root.unfocusable and root.gui_disable_input and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED))
		city.ground.lighting.update(p)
		city.tick(p,.025,lens)
		await process_frame
	if render:
		await RenderingServer.frame_post_draw
		var image:=view.get_texture().get_image()
		var status:=image.save_png(fixture.get_base_dir().path_join(label+".png"))
		assert(status==OK)
