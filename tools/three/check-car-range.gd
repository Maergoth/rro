extends "check-car-cabin.gd"
## Exercise all personal car trims with real meshes. Passing a directory
## captures the entry model of each range plus the top track special.
const Design=preload("res://scripts/car_design.gd")
const Paint=preload("res://runtime3d/coach_finish.gd")
const CoachFinish=preload("res://scripts/car_paint.gd")

# Test the triangles, including panels whose origin and all four corners
# are outside the doorway. These trim batches have no collision shapes.
func crosses(faces:PackedVector3Array,a:Vector3,b:Vector3) -> bool:
	for i in range(0,faces.size(),3):
		var p:=faces[i]
		var q:=faces[i+1]
		var r:=faces[i+2]
		if minf(p.z,minf(q.z,r.z))>maxf(a.z,b.z) or maxf(p.z,maxf(q.z,r.z))<minf(a.z,b.z):continue
		if Geometry3D.segment_intersects_triangle(a,b,p,q,r)!=null:return true
	return false

func check_doorway(b:Street,sku:String) -> void:
	var cab=b.cockpit.cabin_view
	var fixed:PackedVector3Array=cab.get_node("Cockpit").mesh.get_faces()
	check(not b.exterior_model.visible and b.cockpit.visible,"One active cabin "+sku)
	var cutoff:float=b.exterior_model.get_meta("hood_material").get_shader_parameter("bonnet")
	var hood:MeshInstance3D=cab.get_node("Bonnet")
	var edge:Vector3=hood.transform*(Vector3.RIGHT*cutoff)
	check(cutoff>0. and edge.z<=cab.COWL_Z+.01,"Bonnet clears the dash "+sku)
	for side:float in [-1.,0.,1.]:
		var seam:=Vector3(cab.center+cab.half*.94*side,1.034,cab.COWL_Z+.03)
		check(crosses(fixed,seam,seam-Vector3.UP*.024),"Seal across windscreen "+sku)
	for i in 2:
		var door:Node3D=cab.doors[i]
		var skin:PackedVector3Array=door.get_node("DoorTrim").mesh.get_faces()
		var side:=i*2.-1.
		var normal:=Vector3.RIGHT*side*.085
		for sample:Vector2 in [Vector2(-.395,.46),Vector2(-.075,.79),Vector2(.18,.55),Vector2(.43,.86)]:
			var p:=Vector3(cab.center+side*cab.half,sample.y,sample.x)
			var id:=sku+" door "+str(i)+" "+str(sample)
			check(not crosses(fixed,p-normal,p+normal),"Fixed liner clear "+id)
			for swing:float in [0.,.5,1.,0.]:
				cab.move_door(i,swing)
				var inv:=door.transform.affine_inverse()
				var a:=inv*(p-normal)
				var z:=inv*(p+normal)
				check(crosses(skin,a,z)==(swing==0.) and crosses(skin,z,a)==(swing==0.),"Both faces follow hinge "+id)
	var shelf:=Vector3(cab.center+cab.half*.85,.28,.48)
	check(not crosses(fixed,shelf,shelf+Vector3.UP*.58),"Rear shelf clear of front seats "+sku)
	if not cab.roadster:
		var roof:=Vector3(cab.center,.961+cab.pane_height,-cab.frame.back-b.cockpit.position.z-.16)
		check(crosses(fixed,roof-Vector3.UP*.1,roof+Vector3.UP*.2),"Headliner reaches rear glass "+sku)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var items:Array=JSON.parse_string(FileAccess.get_file_as_string("res://runtime3d/data/vehicles.bin")).items
	items.sort_custom(func(a,b):return a.variants[0].priceCents<b.variants[0].priceCents)
	var colors:={}
	for roll in range(1,33):colors[Paint.color_name(roll)]=Paint.color(roll)
	check(colors.size()==24 and colors.has_all(["White","Grey","Black"]),"Shared car paint palette")
	var total:=0
	var cameras:=0
	var styles:={}
	var digital_count:=0
	var visual:=DisplayServer.get_name()!="headless" and output!=""
	var sheet:Image
	if visual:sheet=Image.create(1800,1352,false,Image.FORMAT_RGB8)
	for item in items:
		if not Design.MODELS.has(item.recipe):continue
		for i in item.variants.size():
			var variant:Dictionary=item.variants[i]
			var data:=fixture(11.)
			if visual and i!=0 and not (item.recipe=="hyper" and i==5):continue
			data.vehicle=variant.key
			if not visual:data.paintSeed=total%24+1
			# Some players get in while the cabin is still being assembled.
			data.boarded=visual or i==0
			data.destination=cafe
			data.chunks=data.chunks if visual else []
			var b:=make(data)
			if not data.boarded:
				var deadline:=Time.get_ticks_msec()+2000
				while b.driver and Time.get_ticks_msec()<deadline:
					if b.driver.task>=0:OS.delay_msec(1)
					b.prepare_driver()
				for n in (2*i-1):b.prepare_driver()
				check(b.building_cabin and not b.cockpit.visible,"Partial build "+variant.key)
				b.board()
				check(not b.building_cabin and b.cockpit.visible,"Board midway "+variant.key)
			if b.blend:b.blend.kill()
			b.veil.hide()
			b.hud.hide()
			var cab=b.cockpit.cabin_view
			var design=cab.design
			var shell:ShaderMaterial=b.exterior_model.get_child(0).get_child(0).get_active_material(0)
			for param in ["clear_coat","rainbow"]:
				check(cab.material.get_shader_parameter(param)==shell.get_shader_parameter(param),"Cabin finish "+variant.key+" "+param)
			var name:String=item.recipe
			check(design.price>0 and design.price==roundi(variant.priceCents/100.),"Catalog "+variant.key)
			check(design.recipe==name and design.grade==i,"Trim "+variant.key)
			styles[design.family]=true
			var rear:bool=design.price>=3000 or name=="comet"
			check(cab.touch_display()==rear,"Built-in GPS by trim "+variant.key)
			if rear:cameras+=1
			total+=1
			b.speed=11.
			press(b,KEY_L)
			press(b,KEY_L)
			look(b,-.256,-.485)
			check(cab.cluster.last_speed==25,"Speed "+variant.key)
			var station:Transform3D=cab.cluster.transform*cab.cluster.energy_panel.transform
			var rig=b.cockpit
			var frame_mesh:PackedVector3Array=cab.get_node("Cockpit").mesh.get_faces()
			# A gauge can be active and still unreadable behind the steering
			# wheel. Trace the digit bounds on the real trim from its eye.
			var to_wheel:Transform3D=rig.controls.transform.affine_inverse()
			var steering:PackedVector3Array=rig.controls.get_node("Steering").mesh.get_faces()
			var speed:Label3D=cab.cluster.speed
			check(speed.visible==cab.cluster.digital and (speed.text=="25" if speed.visible else speed.text.is_empty()),"Single speed readout "+variant.key)
			for x:float in [-1.,0.,1.]:
				if not speed.visible:break
				for y:float in [-1.,1.]:
					var glyph:=speed.position+Vector3(x*31.,y*25.,0.)*speed.pixel_size
					var sample:Vector3=cab.cluster.transform*glyph
					check(not crosses(steering,to_wheel*rig.eye,to_wheel*sample),"Speed visible through wheel "+variant.key)
					check(not crosses(frame_mesh,rig.eye,sample),"Speed visible over column "+variant.key)
			for corner in [Vector3(-.034,.012,0),Vector3(.035,.012,0),Vector3(.035,-.015,0),Vector3(-.035,-.015,0)]:
				var target:Vector3=station*corner
				var start:Vector3=rig.eye
				check(not crosses(steering,to_wheel*start,to_wheel*target) and not crosses(frame_mesh,start,target),"Unobstructed energy gauge %s %s steering=%s digital=%s"%[variant.key,corner,crosses(steering,to_wheel*start,to_wheel*target),cab.cluster.digital])
			check(cab.cluster.beam_mode==2 and cab.cluster.beam_signal.visible,"High beam "+variant.key)
			var glass:bool=name=="comet" or (name in ["wedge","hyper","muscle","tuner","rally"] and design.price>=6500)
			check(cab.cluster.digital==glass,"Instruments "+variant.key)
			if glass:
				digital_count+=1
				check(cab.cluster.meter.visible and cab.cluster.meter.texture!=null,"Active meter "+variant.key)
				check(cab.cluster.meter.region_rect.position.x==(480 if name=="comet" else 0),"Meter origin "+variant.key)
			if not visual:
				check_doorway(b,variant.key)
				# Every bundled trim can sample the paint before GPU upload.
				var source:=Street.Preparation.ArtImport.new(Street.Preparation.Art.path(item.code,i))
				source.parse()
				var paint:=CoachFinish.imported(source.state,i)
				check(paint.a>0.,"Legacy paint sample "+variant.key)
				var reference:Vector4=shell.get_shader_parameter("paint_reference")
				check(reference.w>0. and reference==Paint.paint_reference(item.code+"-V"+str(i)),"Body mask "+variant.key)
				var color:=Paint.color(data.paintSeed)
				var linear:=color.srgb_to_linear()
				check(shell.get_shader_parameter("body_rgb")==Vector3(linear.r,linear.g,linear.b),"Paint uniform "+variant.key)
				check(Color(color,.46).is_equal_approx(cab.body_paint),"Hood and doors "+variant.key)
				check(cab.frame.open==(name=="speedster") and cab.half>=cab.frame.half,"Cabin fit "+variant.key)
				check(shell.get_shader_parameter("upholstery")==design.leather,"Same upholstery in both views "+variant.key)
				check(shell.get_shader_parameter("inlay")==design.trim,"Same inlay in both views "+variant.key)
				var hood:ShaderMaterial=b.exterior_model.get_meta("hood_material")
				check(hood.get_shader_parameter("body_rgb")==shell.get_shader_parameter("body_rgb"),"Same hood color "+variant.key)
				var imperial:Texture2D=cab.cluster.paint.albedo_texture
				b.hud.speed_unit="km/h"
				b.update_camera(.08)
				check(cab.cluster.last_speed==40 and cab.cluster.paint.albedo_texture!=imperial,"Metric "+variant.key)
				b.hud.speed_unit="mph"
				b.update_camera(.08)
				check(cab.cluster.last_speed==25 and cab.cluster.paint.albedo_texture==imperial,"Restore mph "+variant.key)
			if name=="comet":
				check(cab.cluster.motor_load>0. and cab.cluster.engine_rpm==0. and cab.cluster.gear.text=="D","Power")
				b.speed=7.
				b.update_camera(.25)
				check(cab.cluster.motor_load<0.,"Regen")
				check(cab.cluster.meter.region_rect.end.x==480 and cab.cluster.meter.position.x<0.,"Recovered power "+variant.key)
			if visual:
				await shot(variant.key)
				if i==0:
					var frame:=root.get_texture().get_image()
					frame.convert(Image.FORMAT_RGB8)
					frame.resize(600,338,Image.INTERPOLATE_LANCZOS)
					var cell:=styles.size()-1
					sheet.blit_rect(frame,Rect2i(0,0,600,338),Vector2i(cell%3*600,floori(cell/3.)*338))
			b.speed=-2.
			b.update_camera(.2)
			check(cab.cluster.gear.text=="R","Reverse "+variant.key)
			if visual:
				check((cab.navigation.display.material_override!=null)==rear,"Camera "+variant.key)
				if name=="comet":await shot("backing")
			b.speed=0.
			b.update_camera(.1)
			check(not cab.navigation.display.material_override,"Navigation "+variant.key)
			point_at(b,cab.wheel.global_position,"horn")
			if cab.touch_display():point_at(b,cab.navigation.global_position,"map")
			else:
				check(not cab.has_gps() and not cab.navigation.screen,"radio without built-in navigation")
				b.has_phone=true
				b.update_camera(.1)
				point_at(b,cab.mount.global_position,"mount")
				click(b)
				point_at(b,cab.phone.global_position,"map")
			check(cab.media.controls.size()==8,"All media controls present "+variant.key)
			for key in cab.media.controls:
				var label:Label3D=cab.media.labels[key]
				point_at(b,label.global_position,key)
			for j in 3:point_at(b,cab.navigation.to_global(cab.button_at(j)),["beams","route","mute"][j])
			for j in 2:
				point_at(b,cab.doors[j].to_global(Vector3((1.-2.*j)*.08,.71,.45)),"door"+str(j))
				var pane:MeshInstance3D=cab.windows[j]
				for swing in [0.,1.]:
					cab.open[j]=swing>0.
					cab.move_door(j,swing)
					for level in [0,2,1,0]:
						cab.lowered[j]=level==1
						cab.cracked[j]=level==2
						cab.animate(1.)
						check(pane.visible==(level!=1) and pane.get_parent()==cab.doors[j],"window stays with its door")
						if pane.visible:
							var bounds:=pane.mesh.get_aabb()
							check(absf(bounds.position.y+pane.position.y-.961)<.001,"glass meets seal")
							check(absf(bounds.size.y-cab.pane_height*(.54 if level==2 else 1.))<.001,"glass travel")
							check(bounds.size.z<1.2 and bounds.size.z>.83,"glass clears pillars")
			b.free()
			await process_frame
	check(styles.size()==12 and (visual or total==72),"Full range")
	if visual:sheet.save_png(output.path_join("range.png"))
	print("Cars ",total,", families ",styles.size(),", reverse cameras ",cameras,", digital clusters ",digital_count,", failures ",errors.size())
	quit(1 if errors else 0)
