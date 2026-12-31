extends "profile-relay.gd"
const Parking=preload("res://scripts/public_parking.gd")
var visits:Array=[]

# The dummy renderer doesn't retain instance colors. Record the actual
# nozzle and line colors at submission, including while the grip is pressed.
class HoseSample extends "res://scripts/dispenser_handle.gd":
	var colors:=PackedColorArray()
	func part(at:Transform3D,a:Vector3,b:Vector3,width:float,tone:Color) -> void:
		colors.push_back(tone)
		super.part(at,a,b,width,tone)

func check_finishes(block) -> void:
	# Inspect the staged model at the central gas dispenser and the EV
	# pedestal. Check their own vertices so a nearby badge can't mask a
	# missing material on the actual pump.
	var shell:Array=block.station.Kit.meshes[0].surface_get_arrays(0)
	var points:PackedVector3Array=shell[Mesh.ARRAY_VERTEX]
	var tints:PackedColorArray=shell[Mesh.ARRAY_COLOR]
	for center in [Vector3(0.,0.,.858),Vector3(7.4,0.,0.)]:
		var found:={}
		for i in points.size():
			var p:Vector3=points[i]-center
			if absf(p.x)>.765 or p.y>2.12:continue
			var code:=roundi(tints[i].a*255.)
			if p.y<.19:
				# The curbed island is one 6.19 m slab beneath a row.
				if absf(points[i].z)<3.1 and code==16:found[code]=true
			elif absf(p.z)<.735:found[code]=true
		for code in [16,209,210,211,212]:
			check(found.has(code),"Missing concrete, enamel, alloy, rubber or display finish at "+str([center,code]))
	for pane in block.station.windows.panes:
		var mat:=pane.mesh.material as ShaderMaterial
		check(mat==block.station.windows.film and mat.shader==preload("res://scripts/relay_glass.gdshader"),"Storefront lost its shared glass")
	# Inspect the dynamic batch before upload as well as the baked shell.
	var fixture:=Street.Block.new()
	fixture._paint=block._paint
	fixture.facade(relay,"us-mid-atlantic")
	var panels:={}
	var palette:=[{},{}]
	for row in fixture._boxes:
		var dimensions:=Vector3i((row[0].basis.get_scale()*1000.).round())
		var code:=roundi(Street.Block.instance_color(row[1],false,palette).a*255.)
		if dimensions==Vector3i(161,34,5570):panels["light"]=code
		if dimensions==Vector3i(98,3450,222):panels["window frame"]=code
		if dimensions==Vector3i(201,430,161):panels["holster"]=code
		if dimensions==Vector3i(27940,20,27940):panels["apron"]=code
	check(panels=={"light":0,"window frame":210,"holster":213,"apron":24},"Station finish mismatch "+str(panels))
	fixture.free()
	for ev in [false,true]:
		var probe:=HoseSample.new()
		root.add_child(probe)
		probe.setup(block._paint,0.,0.,1.,ev)
		for pigment in ["ffda81","40606c"]:
			probe.colors.clear()
			probe.accent=Color(pigment)
			probe.move(probe.holster.translated(Vector3.RIGHT),true)
			var grip:=probe.colors[3]
			check(roundi(grip.a*255.)==213 and Color(grip,1.).is_equal_approx(Color(pigment).srgb_to_linear()),"Repainted grip lost molded finish")
			check(roundi(probe.colors[1].a*255.)==210 and roundi(probe.colors[9].a*255.)==210,"Coupling or trigger lost brushed finish")
			for n in probe.SEGMENTS:
				check(roundi(probe.colors[-n-1].a*255.)==211,"Moving hose lost rubber finish")
		check(probe.cursor==probe.TOOL_PARTS+probe.SEGMENTS,"Handle offsets must match the hose clearance test")
		var socket:=Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(3.,.84,-.3))
		probe.port(true,socket,false)
		check(not probe.unlatched and probe.flap_angle==0.,"Parked inlet should be covered")
		probe.held_by="nearby"
		probe.port(true,socket,false)
		probe.hinge.custom_step(.11)
		check(not probe.socket_open and probe.flap_angle>0. and probe.flap_angle<probe.OPEN_ANGLE,"Cover lifts while the observer still sees a carried lead")
		probe.port(true,socket,true)
		probe.colors.clear()
		probe.move(socket,true)
		check(not probe.hinge and probe.flap_angle==probe.OPEN_ANGLE,"Early docking must clear the cover")
		check(probe.cursor<=probe.multimesh.instance_count and probe.cursor==probe.multimesh.visible_instance_count,"Fittings fit one batch")
		check(probe.colors.count(probe.brass)==(5 if ev else 0),"Five contacts only on EV socket")
		probe.held_by=""
		probe.port(false)
		check(not probe.unlatched and probe.flap_angle==0. and probe.cursor==probe.TOOL_PARTS+probe.SEGMENTS,"No parts left on released car")
		probe.free()

func run() -> void:
	Street.Bindings.apply(Street.Bindings.defaults())
	var data:=fixture(14.)
	data.places.append(relay)
	var b:=make(data)
	b.activity.set_process(false)
	b.fuel_requested.connect(func(place):visits.append(place.id))
	b.board()
	var key:=Street.Preparation.cell(relay)
	var block:=b.batches[key] as Street.Block
	check(block.station!=null and b.map_blocks[key].size()==1,"Only the station occupies its block")
	check(block.station.windows.panes.size()==2,"Front glass flanks the usable entrance")
	var assembly=block.station.Kit.meshes
	check(assembly.size()==3 and block.station.Kit.relief!=null,"Staged station and relief map load")
	for part in assembly:
		check(part.get_surface_count()==1 and part.surface_get_array_index_len(0)>0,"Single indexed batch per finish group")
	check_finishes(block)
	var center:=Street.point(relay)
	var room:=Street.Weather.new()
	room.setup(Environment.new())
	var banks:=Street.Weather.banks
	check(banks and banks.get_size()==Vector2(2048,256) and banks.get_image().has_mipmaps(),"Staged cloud relief")
	for sky:ShaderMaterial in [room.sky,b.sunlight.weather.sky]:
		check(sky.get_shader_parameter("bank_relief")==banks and sky.get_shader_parameter("relay_sky")==1.,"Same cloud cover on both sides of a window")
	for cell:Vector2i in [key,key+Vector2i(2,0)]:
		var tag:int=b.roads.zones[4*(cell.x+cell.y*b.roads.cells.x)]
		check(not (tag&128),"Street finish is independent of nearby service stations")
	var relief:Image=block.station.Kit.relief.get_image()
	check(relief.get_format()==Image.FORMAT_RGBA8 and relief.has_mipmaps(),"Filtered two-panel relief atlas")
	var coverage:=[0,0,0,0]
	for y in range(0,512,8):
		for x in range(0,512,8):
			var tap:=relief.get_pixel(x,y)
			for channel in 4:
				if tap[channel]>.04:coverage[channel]+=1
	for count in coverage:check(count>40,"Missing letter relief or occlusion channel "+str(coverage))
	for handle in block.station.handles:
		if handle.electric:check(handle.holster.origin.z<center.y,"Charge cable faces the approach")
	var left:=center-Vector2(3.7,0.)
	var right:=center+Vector2(3.7,0.)
	b.car_length=5.19
	b.car_width=2.38
	for at in [left,right]:
		for dz in range(-10,7):
			check(b.contacts.contact(b,at+Vector2(0.,dz),0.,true)=="","Pump lane obstructed at "+str([at,dz]))
		check(b.legal_pose(at,0.),"Restore a driver at the pump")
	for n in Parking.count(relay):
		var bay:=Parking.slot(relay,n)
		var road:=Parking.entrance(bay)
		check(b.roads.contains(road,.1),"No approach to station parking")
		for i in 10:
			check(b.contacts.contact(b,road.lerp(Street.point(bay),i*.1),bay.yaw,true)=="","Bay blocked "+str(n))
	var parked:=b.parking.duplicate()
	b.set_destination(relay)
	b.start_auto()
	check(b.route.slot.kind=="pump" and Street.point(b.route.slot).is_equal_approx(left),"GPS approach to lane one")
	b.update_pumps([left,right])
	check(b.route.slot.kind=="lot","Both pumps busy, use a shop space")
	b.update_pumps([left])
	check(Street.point(b.route.slot).is_equal_approx(right) and b.hud.route(b.position_2d,relay)[-1].is_equal_approx(right),"Open second pump")
	play_route(b)
	check(b.driving and b.speed==0. and not b.automatic and b.parking==parked and not b.destination,"Pump stop stays seated without a new reservation")
	check(b.position_2d.is_equal_approx(right) and b.hud.action.text.contains("Step out to refuel"),"Stopped gasoline prompt "+b.hud.action.text)
	b.energy.kind="electric"
	b.hud.refresh(.2)
	check(b.hud.action.text.contains("Step out to charge"),"Electric prompt")
	press(b,KEY_E)
	check(visits.is_empty() and b.doors_open(),"Driver opens the door instead of opening a service menu")
	b.cockpit.cabin_view.operate(b)
	b.speed=.4
	b.nearest()
	press(b,KEY_E)
	check(visits.is_empty() and not b.fuel_station,"No service while moving")
	b.speed=0.
	b.position_2d=center+Vector2(0.,-7.05)
	b.nearest()
	check(not b.fuel_station,"No service outside pump range")
	stop_in_space(b,Parking.slot(relay,4))
	exit_driver_door(b)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(not b.driving and b.parking.placeId==relay.id and b.can_board(),"Shop parking exits within boarding reach")
	var saved:=b.parking
	for angle in [0.,PI*.5,-PI*.5,PI]:
		b.parking={"x":right.x,"z":right.y,"kind":"street","yaw":angle}
		b.park_model(b.parking)
		b.position_2d=right+Vector2(1.98,0.)
		b.nearest()
		check(b.refuel.available and b.refuel.available.electric,"A turned EV has an accessible charge port")
		if b.refuel.available:
			var h=b.refuel.available
			check(h.socket.basis.z.dot(h.holster.origin-b.car.position)>=0.,"Port faces its pump")
	b.parking=saved
	b.park_model(saved)
	var walk:=Street.door(relay)
	check(walk.distance_to(center)<17. and b.walkable(walk),"Walkable counter in service range")
	check(not b.walkable(center+Vector2(0.,14.)) and not b.walkable(center),"Counter and dispenser solid")
	for i in 53:check(b.walkable(walk-Vector2(0.,i*.1)),"Shop entrance open")
	b.position_2d=walk
	b.nearest()
	b.hud.timer=0.
	b.hud.refresh(1.)
	check(b.hud.action.text.contains("snacks"),"Counter prompt "+b.hud.action.text)
	press(b,KEY_E)
	check(visits==["fuel-0"],"On-foot interaction")
	for i in 600:
		if block.station.actor and block.station.actor.visible:break
		await process_frame
	check(block.station.actor and block.station.actor.visible and block.station.actor.rig,"Clerk and outfit loaded")
	var clerk:WeakRef=weakref(block.station.actor)
	b.position_2d=Vector2(415.,415.)
	b.stream()
	check(not clerk.get_ref(),"Station actor unloaded")
	b.free()
	data.vehicle=""
	b=make(data)
	b.position_2d=left+Vector2(-5.,-10.)
	b.set_destination(relay)
	b.start_auto()
	for i in range(ceili(b.route.length/.1)):
		var p:=b.route.line.sample_baked(i*.1)
		check(b.walkable(p),"Blocked pedestrian route at "+str(p))
	play_route(b)
	check(not b.driving and b.position_2d.distance_to(walk)<.1 and b.fuel_station==relay,"On-foot GPS terminates at counter")
	b.free()
	await process_frame
	print("Relay station checks ",errors)
	quit(int(not errors.is_empty()))
