extends SceneTree
## Paired with check-upstairs-service.mjs, using the production network reader and room.
const Room=preload("res://scripts/iso_room.gd")
const Link=preload("res://scripts/realtime_client.gd")
var room:=Room.new()
var link:=Link.new()
var role:=OS.get_environment("RRO_FLOOR_ROLE")
var worker:=OS.get_environment("RRO_FLOOR_ACTOR")
var peer:=OS.get_environment("RRO_FLOOR_PEER")
var target:=OS.get_environment("RRO_FLOOR_TABLE")
var other:=OS.get_environment("RRO_FLOOR_OTHER")
var party:=OS.get_environment("RRO_FLOOR_PARTY")
var count:=int(OS.get_environment("RRO_FLOOR_COUNT"))
var last:=0
var flags:={}
var failed:=false
var errors:={}
const Video=preload("res://scripts/video_settings.gd")
const SIZE=Vector2i(1280,720)
var folder:=OS.get_environment("RRO_FLOOR_CAPTURE")
var shots:={}
var frames:Array[Dictionary]=[]
var steps:={}
var flight_start:={}
var previous:={}
var separation:={}
var closest:={}
var sample:={}
var aisle:={}
var aisle_gap:={}
var aisle_closest:={}

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	if folder:
		root.position=Vector2i(-25000,-25000)
		if not root.unfocusable or root.position.x>-10000 or RenderingServer.get_current_rendering_driver_name()!="vulkan":
			quit(1)
			return
	elif DisplayServer.get_name()!="headless":
		quit(1)
		return
	assert(OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"))
	run.call_deferred()

func expect(condition:bool,why:String) -> void:
	if condition or failed:return
	failed=true
	push_error(why)

func run() -> void:
	if folder:
		root.size=SIZE
		root.content_scale_size=SIZE
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		Video.read_preferences(ConfigFile.new(),root)
		Video.reset_appearance()
		Video.preset("High")
		Video.values.merge({"fps":60,"vsync":false,"rim":0,"scale":100,"dlss":0,"fsr":0,"frame_gen":false},true)
		Video.apply_quality(root)
		root.unfocusable=true
		root.position=Vector2i(-25000,-25000)
		print("Isolated camera ",root.unfocusable," ",root.position," mouse ",Input.mouse_mode)
		assert(Video.rt_mask()==0)
	room.playable=true
	root.add_child(room)
	room.size=Vector2(1280,720)
	room.set_process(false)
	print("Service room ready")
	root.add_child(link)
	link.realtime_error.connect(func(why:String):expect(false,why))
	link.snapshot_received.connect(func(value:Dictionary):frames.append(value))
	link.connect_world(OS.get_environment("RRO_TEST_URL"),OS.get_environment("RRO_TEST_TOKEN"))
	link.subscribe(OS.get_environment("RRO_FLOOR_SHIFT"))
	while not failed and not FileAccess.file_exists(OS.get_environment("RRO_FLOOR_MARK")):
		while frames and not failed:await frame(frames.pop_front())
		await process_frame
	var socket:=link.socket
	link.close()
	var until:=Time.get_ticks_msec()+2000
	while socket.get_ready_state()==WebSocketPeer.STATE_CLOSING and Time.get_ticks_msec()<until:
		socket.poll()
		await process_frame
	print("Upstairs ",flags.keys()," ramp errors ",errors)
	print("Flights ",steps.keys())
	print("Closest passes ",separation)
	print("Top aisle ",aisle_gap)
	for pair in aisle_gap:
		expect(aisle_gap[pair]>.49,"Top aisle overlap "+pair+" "+str(aisle_gap[pair])+" at "+str(aisle_closest[pair]))
	if role in ["lobby","reconnected"] and room.diners.guests:
		for g in room.diners.guests.values():print("Pending exit ",g.seat," ",g.actor.position," ",g.path.slice(0,3))
		for c in room.coworkers.crew.values():print("Colleague ",c.role," ",c.actor.position," ",c.path.slice(0,3))
	# Compare full traversals on the continuously connected client. The
	# upstairs observer's handoff deliberately splits one shift in two.
	if role=="lobby":
		for kind in ["server","host-busser","guest"]:
			for heading in [" up"," down"]:
				expect(steps.has(kind+heading),"Missed "+kind+heading)
	for actors in separation:
		expect(separation[actors]>.49,"Overlapping "+actors+" "+str(separation[actors])+" at "+str(closest[actors]))
	var early:=role=="balcony" and count==4
	for i in count:
		expect(flags.has("seated"+str(i)),"Missing seat "+str(i))
		if not early:expect(flags.has("glass"+str(i)),"Missing glass "+str(i))
		if role in ["lobby","balcony"]:expect(flags.has("climb"+str(i)),"Missed guest ascent")
		if role in ["lobby","reconnected"]:
			expect(flags.has("leave"+str(i)),"Missed guest descent")
			expect(not room.diners.guests.has(party+"/"+str(i)),"Guest did not leave")
	if not early:expect(flags.has("meal"),"Missing served food upstairs")
	if role in ["lobby","balcony"]:expect(flags.has("escort"),"Escort never on the flight")
	if role in ["lobby","delivery"] or (role=="balcony" and not early):expect(flags.has("carry"),"No loaded tray on flight")
	if role in ["lobby","reconnected"]:expect(flags.has("clear"),"Busser did not reach table")
	room.free()
	link.free()
	if not failed:print("UPSTAIRS PASS ",role)
	quit(int(failed))

func capture(label:String,seats:=false) -> void:
	if not folder or shots.has(label):return
	shots[label]=true
	assert(root.unfocusable and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED,str(root.position))
	var upper:=role!="lobby"
	var eye:=Vector3(2.25,4.58,1.55) if upper else Vector3(2.25,1.58,7.)
	var look:=Vector3(2.25,2.18,4.)
	if seats:
		look=room.placed[target].position+Vector3.UP*.85
		eye=look+Vector3(-1.7,.75,1.6)
	elif label=="landing":
		look=Vector3(2.25,3.5,2.65) if upper else Vector3(2.25,1.,5.35)
		eye=Vector3(1.28,4.58,1.25) if upper else Vector3(2.25,1.58,7.5)
	room.lens.look_at_from_position(eye,look)
	for i in (0 if label in ["rejoin","handoff"] else 5):
		room._check_frontage(.016)
		await process_frame
	await RenderingServer.frame_post_draw
	var image:=room.viewport_3d.get_texture().get_image()
	assert(image.get_size()==SIZE and image.save_png(folder.path_join(label+".png"))==OK)
	print("Captured ",label)

func check_grip(member:Dictionary) -> void:
	var tray:MeshInstance3D=member.serving
	var actor=member.actor
	expect(tray.is_visible_in_tree() and tray.mesh!=null and tray.get_child_count()>0,"Loaded tray not restored")
	var radius:=preload("res://scripts/carried_tray.gd").radius_for(tray.get_meta("size","large"))
	var centre:Vector3=actor.transform*tray.position
	expect(actor.basis.z.normalized().dot(Vector3.FORWARD)>.99 and absf(centre.x-2.25)+radius<.67,
		"First loaded tray faces the rail "+str(centre))
	for side in ["Hand_L","Hand_R"]:
		var hand:Transform3D=actor.rig.get_bone_global_pose(actor.bind[side][0])
		var rest:Transform3D=actor.rests[side]
		var palm:=Vector3(.312,.757,.046) if side=="Hand_L" else Vector3(-.473,1.307,.247)
		var in_tray:=tray.to_local(actor.to_global(hand*(rest.affine_inverse()*palm)))
		expect(absf(in_tray.y)<.065 and Vector2(in_tray.x,in_tray.z).length()<radius+.025,
			"Tray missed "+side+" "+str(in_tray)+" radius "+str(radius))

func frame(data:Dictionary) -> void:
	if failed:return
	if not last:print("Received opening snapshot")
	room.update_snapshot(data,worker)
	if not last:
		print("Opening room populated")
		room.eye_level(true)
		room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
		room.lens.fov=70.
		room.lens.near=.035
		expect(is_equal_approx(room.placed[target].position.y-room.placed[other].position.y,3.),"Stacked tables")
		expect(room.placed[target].is_visible_in_tree() and room.placed[other].is_visible_in_tree(),"Missing table")
		expect(room.commercial.stairs.size()==1,"Missing stairs")
		expect(is_equal_approx(room.actors[peer].actor.position.y,3.),"Upper worker lost elevation")
		for part in ["WalnutStair","LandingRail","StairGuard"]:
			var piece:=room.room.find_child(part,true,false) as MeshInstance3D
			expect(piece!=null and piece.is_visible_in_tree() and piece.mesh!=null,"Missing "+part)
		for level in 2:
			var lit:=false
			for lamp in room.overhead:
				if floori(lamp.position.y/3.)==level and lamp.visible and lamp.light_energy>0.:lit=true
			expect(lit,"No active light on storey "+str(level))
		if role=="delivery":
			var carried:=false
			for member in room.coworkers.crew.values():
				if member.role!="server" or not member.has("serving"):continue
				var foot:Vector3=member.actor.position
				if foot.y<=0. or foot.y>=3.:continue
				check_grip(member)
				check_ramp(foot,"server",member.identity)
				carried=true
			expect(carried,"Missing a loaded server on the stairs at reconnect")
			await capture("handoff")
		if role=="reconnected":
			for member in room.coworkers.crew.values():
				var actor=member.actor
				if member.has("serving") or actor.carrying:continue
				var hand:Vector3=actor.rig.get_bone_global_pose(actor.bind.Hand_R[0]).origin
				expect(hand.distance_to(actor.rests.Hand_R.origin)>.05,"Crew still in bind pose on reconnect")
			var served:=false
			for i in count:
				var guest:Dictionary=room.diners.guests.get(party+"/"+str(i),{})
				expect(guest.get("sit")==1.,"Reconnect replayed a seated guest's entrance")
				expect(guest.actor.is_visible_in_tree() and guest.actor.position.y>=2.99,"Missing seated actor on reconnect")
				if guest.plate.is_visible_in_tree() and guest.cup.is_visible_in_tree():served=true
			expect(served,"Missing meal on reconnect")
			print("Restored upper employee and diners")
			await capture("rejoin",true)
	elif data.serverTime==last:
		# The manager's door and closing actions can share a timestamp.
		return
	else:expect(data.serverTime-last==1000,"Missing frame "+str(data.serverTime-last))
	var first:=not last
	last=int(data.serverTime)
	for i in 10:
		sample.clear()
		aisle.clear()
		room.diners.animate(room,.1)
		room.coworkers.animate(room,.1)
		room._animate_players(.1)
		expect(is_equal_approx(room.actors[peer].actor.position.y,3.),"Upper employee moved to the wrong floor")
		for seat in count:
			var g:Dictionary=room.diners.guests.get(party+"/"+str(seat),{})
			if not g:continue
			var level:float=g.actor.position.y
			check_ramp(g.actor.position,"guest",g.identity)
			if count==4 and g.leaving and absf(level-(.25 if role=="lobby" else 2.75))<.07:
				await capture("landing")
			if level>.4 and level<2.6:
				flags[("leave" if g.leaving else "climb")+str(seat)]=true
				if absf(level-1.5)<.25:await capture("leaving" if g.leaving else "seating")
			if g.sit==1.:
				expect(level>=2.99 and g.table==target,"Wrong seat")
				flags["seated"+str(seat)]=true
				if g.plate.visible:
					expect(g.plate.position.y>3. and g.plate.mesh!=null,"Plate below floor")
					flags.meal=true
					if role!="lobby":await capture("meal",true)
				if g.cup.visible:
					expect(g.cup.position.y>3.,"Drink below floor")
					flags["glass"+str(seat)]=true
		for slot in data.dutySlots:
			if not room.coworkers.crew.has(slot.id):continue
			var c:Dictionary=room.coworkers.crew[slot.id]
			var y:float=c.actor.position.y
			check_ramp(c.actor.position,c.role,slot.id)
			if y>.4 and y<2.6:
				if slot.npc.get("leadingPartyId")==party:flags.escort=true
				if c.has("serving"):flags.carry=true
				var task:String=str(slot.npc.get("activityId",""))
				if absf(y-1.5)<.25:
					if slot.npc.get("leadingPartyId")==party:await capture("escort")
					if slot.npc.has("tray") and c.has("serving"):await capture("delivery")
					if task=="host-busser-reset-sequence":await capture("busser")
			if slot.npc.get("activityId")=="host-busser-reset-sequence" and y==3. and c.actor.position.distance_to(room.placed[target].position)<1.75:
				flags.clear=true
	if first:print("Opening animation played")
	print("FRAME ",last)

func check_ramp(p:Vector3,who:String,id:String) -> void:
	if p.y>=2.45 and p.z<=3.05 and p.x<=5.5:
		for other:Dictionary in aisle.values():
			var key:String=other.who+" "+who
			var gap:=Vector2(p.x-other.p.x,p.z-other.p.z).length()
			if gap<aisle_gap.get(key,INF):
				aisle_gap[key]=gap
				aisle_closest[key]=[last,other.id,other.p,id,p]
		aisle[id]={"id":id,"who":who,"p":p}
	if p.y<.01 or p.y>2.99:
		var floor_y:=roundi(p.y)
		if flight_start.has(id) and previous[id]!=floor_y:
			steps[who+(" up" if floor_y==3 else " down")]=true
		previous[id]=floor_y
		flight_start.erase(id)
		var z:=absf(p.z-(2.5 if floor_y==3 else 5.5))
		if z>.251 or absf(p.x-2.25)>.501:return
		if Vector2(.692-absf(p.x-2.25),z).length()<=.299:
			var g:Dictionary=room.diners.guests.get(id,{})
			expect(false,who+" too close to landing post "+str(p)+" next "+str(g.get("path",[]).slice(0,3)))
	else:expect(absf(p.x-2.25)<=.281,who+" too close to a rail at "+str(p))
	if previous.has(id) and p.y>.4 and p.y<2.6:flight_start[id]=true
	for other:Dictionary in sample.values():
		var key:String=other.who+" "+who
		var gap:=Vector2(p.x-other.p.x,p.z-other.p.z).length()
		if gap<separation.get(key,INF):
			separation[key]=gap
			closest[key]=[last,other.id,other.p,id,p]
	sample[id]={"id":id,"who":who,"p":p}
	var error:=absf(p.y-clampf(5.5-p.z,0.,3.))
	if error>errors.get(who,0.):
		expect(error<.001,who+" skipped a landing "+str(p))
		errors[who]=error
