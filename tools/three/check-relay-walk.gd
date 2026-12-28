extends "check-relay.gd"
## Exercise identical street actors on a regular block and at the forecourt.
const Radiance=preload("res://scripts/street_radiance.gd")

func outfit_ready(people) -> bool:
	for step in 600:
		if people.wardrobe_ready(true):return true
		await process_frame
	push_error("Walker import timed out")
	quit(1)
	return false

func sample_pose(people,actor) -> int:
	var elapsed:=Time.get_ticks_usec()
	for t in 120:
		people.pose_walker(actor,float(t)*TAU/60.,1.)
	return Time.get_ticks_usec()-elapsed

func run() -> void:
	Street.Bindings.apply(Street.Bindings.defaults())
	var data:=fixture(14.)
	data.places.append(relay)
	var b:=make(data)
	var people:=b.activity
	people.set_process(false)
	b.prepare_driver(true)
	var inside:=Vector3(relay.x-14.24,.008,relay.z+.78)
	var outside:=inside+Vector3.RIGHT*119.
	var cap:Mesh
	var plain:=0
	var dressed:=0
	var arrivals:=PackedInt32Array()
	for i in 6:
		var outfit:=people.Appearance.visitor("us-mid-atlantic/pedestrian/"+str(i),i)
		outfit.hair=[13,12,10,0,22,2][i]
		if i<2:
			outfit.merge({"head":10,"top":8,"legs":1,"shoes":1,"broad":i==1},true)
		people.next_look=outfit
		people.next_parts=people.Actor.outfit(outfit)
		people.outfit=people.Import.new(people.next_parts)
		if not await outfit_ready(people):return
		var started:=Time.get_ticks_usec()
		var actor:=people.make_walker()
		arrivals.append(Time.get_ticks_usec()-started)
		actor.position=outside
		people.pose_walker(actor,.28,1.)
		check(actor.has_meta(&"relay_tailoring"),"Walkers on regular blocks receive shared clothing finishes")
		check(actor.has_meta(&"street_light"),"Daylight follows the actor outside Relay")
		var skin:ShaderMaterial=actor.surfaces.person[1][0][0]
		var old_tint=skin.get_shader_parameter("outdoor_tint")
		plain+=sample_pose(people,actor)
		actor.position=inside
		people.pose_walker(actor,.28,1.)
		dressed+=sample_pose(people,actor)
		var look=actor.get_meta(&"relay_tailoring")
		check(look.enabled and not look.paints.is_empty(),"Local pedestrian finishes enabled")
		check(look.tags.has(look.HEAD) and look.tags.has(look.SHIRT),"Head and torso shaded")
		check(look.tags.count(look.NECK)==1 and look.tags.count(look.ARMS)==4,"Distinct neck and continuous arm shading")
		if actor.hair_piece:
			check(actor.hair_piece.get_surface_override_material(0).get_shader_parameter("relay_cut")==look.LOCKS,"Salon hair uses local highlights")
		if i<2:
			check(look.extra.size()==5,"Fitted collar, name pin, watch, pockets and locks")
			if i==0:cap=look.extra[0].mesh
			else:check(cap==look.extra[0].mesh,"Walkers share their accent geometry")
		if i==2:check(not look.tags.has(look.LOCKS),"Bald pedestrian keeps chosen style")
		for mesh in actor.find_children("*","MeshInstance3D",true,false):
			check(mesh.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and
				mesh.layers&Radiance.LAYER!=0,"Actor casts into street shadow "+mesh.name)
		var uniforms:=b.sunlight.uniforms.filter(func(item):return item.get_ref()!=null).size()
		check(uniforms>0,"Local daylight tracks the active wearer")
		if i==0:
			var fields:={}
			for param in skin.shader.get_shader_uniform_list():fields[param.name]=true
			check(fields.has("relay_cut") and fields.has("street_power"),"Street skin uses the lighting shader")
			people.walkers.append({"node":actor})
			b.lens.position=inside
			actor.show()
			b.sunlight.ground_walkers(b)
			check(b.sunlight.shoe_marks.visible_instance_count==2,"Both feet cast contacts")
		var count:=actor.find_children("*","MeshInstance3D",true,false).size()
		for t in 24:
			people.pose_walker(actor,float(t)*TAU/24.,1.)
			var head:Transform3D=actor.rig.get_bone_global_pose(actor.bind.Head[0])
			check(head.is_finite() and head.basis.determinant()>0.,"Finite relaxed pose")
		actor.position=outside
		actor.show()
		b.position_2d=Vector2(outside.x,outside.z)
		people.pose_walker(actor,.28,1.)
		check(look.enabled,"An actor keeps the same clothes while crossing in front of us")
		actor.hide()
		people.pose_walker(actor,.28,1.)
		check(look.enabled and actor.get_meta(&"relay_tailoring")==look,"Reuse finishes when a pooled actor returns")
		check(skin.get_shader_parameter("street_power")>=0. and skin.get_shader_parameter("outdoor_tint")==old_tint,"Keep consistent daylight on other blocks")
		for paint in look.paints:check(paint.get_shader_parameter("relay_cut")>0,"Keep the surface finish")
		for node in look.extra:check(node.visibility_range_end<=24.,"Bound accent draw distance")
		for mesh in actor.find_children("*","MeshInstance3D",true,false):
			check(mesh.layers&Radiance.LAYER!=0,"Keep the street shadow layer "+mesh.name)
		if i==0:
			actor.show()
			b.lens.position=outside
			b.sunlight.ground_walkers(b)
			check(b.sunlight.shoe_marks.visible_instance_count==2,"Ground both feet on regular blocks too")
			b.lens.position=inside
			b.sunlight.ground_walkers(b)
			check(b.sunlight.shoe_marks.visible_instance_count==0,"Skip distant foot shadows")
			people.walkers.pop_back()
			actor.hide()
		actor.position=inside
		people.pose_walker(actor,.28,1.)
		check(b.sunlight.uniforms.filter(func(item):return item.get_ref()!=null).size()==uniforms,"Reuse registered paints")
		check(actor.find_children("*","MeshInstance3D",true,false).size()==count,"Reuse attached details")
		var retained:WeakRef=weakref(actor)
		actor.free()
		check(not retained.get_ref(),"Released the pedestrian and its fitted meshes")
	# A player model keeps the equipped choices. It can inherit local color
	# and lighting, but no staff pin or extra garments.
	if not await outfit_ready(people):return
	var peer:=people.next_walker
	var colors:Dictionary=people.next_look
	peer.style(colors)
	people.tint_new_meshes()
	var counts:=peer.find_children("*","MeshInstance3D",true,false).size()
	var paint_before:={}
	for part in peer.surfaces:
		for material in peer.surfaces[part][1]:
			paint_before[material[0]]=material[0].get_shader_parameter("pigment")
	people.RelayPedestrian.dress(peer,colors,true,b.sunlight)
	check(peer.get_meta(&"relay_profile").enabled,"Peer uses the district lighting")
	check(peer.find_children("*","MeshInstance3D",true,false).size()==counts,"No player clothing changes")
	for paint in paint_before:
		var swatch=paint.get_shader_parameter("relay_swatch")
		check(paint.get_shader_parameter("pigment")==paint_before[paint] and (swatch==null or swatch.a==0.),"Preserve all peer dyes")
	people.RelayPedestrian.dress(peer,colors,false,b.sunlight)
	check(not peer.get_meta(&"relay_profile").enabled,"Peer returns to default profile")
	b.free()
	await process_frame
	print("Headless CPU microseconds per pose for regular/Relay ",plain/720.," / ",dressed/720.,". Walker setup ",arrivals)
	print("Relay walk checks ",errors)
	quit(int(not errors.is_empty()))
