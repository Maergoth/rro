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
var last:=0
var flags:={}
var failed:=false
var errors:={}

func _initialize() -> void:
	run.call_deferred()

func expect(condition:bool,why:String) -> void:
	if condition or failed:return
	failed=true
	push_error(why)

func run() -> void:
	room.playable=true
	root.add_child(room)
	room.size=Vector2(1280,720)
	room.set_process(false)
	root.add_child(link)
	link.realtime_error.connect(func(why:String):expect(false,why))
	link.snapshot_received.connect(frame)
	link.connect_world(OS.get_environment("RRO_TEST_URL"),OS.get_environment("RRO_TEST_TOKEN"))
	link.subscribe(OS.get_environment("RRO_FLOOR_SHIFT"))
	while not failed and not FileAccess.file_exists(OS.get_environment("RRO_FLOOR_MARK")):
		await process_frame
	var socket:=link.socket
	link.close()
	var until:=Time.get_ticks_msec()+2000
	while socket.get_ready_state()==WebSocketPeer.STATE_CLOSING and Time.get_ticks_msec()<until:
		socket.poll()
		await process_frame
	print("Upstairs ",flags.keys()," ramp errors ",errors)
	for i in 2:
		for step in ["seated","glass"]:
			expect(flags.has(step+str(i)),step+str(i))
		if role!="reconnected":expect(flags.has("climb"+str(i)),"Missed guest ascent")
		if role!="balcony":
			expect(flags.has("leave"+str(i)),"Missed guest descent")
			expect(not room.diners.guests.has(party+"/"+str(i)),"Guest did not leave")
	expect(flags.has("meal"),"Missing served food upstairs")
	if role!="reconnected":
		expect(flags.has("escort"),"Escort never on the flight")
		expect(flags.has("carry"),"No loaded tray on flight")
	if role!="balcony":expect(flags.has("clear"),"Busser did not reach table")
	room.free()
	link.free()
	if not failed:print("UPSTAIRS PASS ",role)
	quit(int(failed))

func frame(data:Dictionary) -> void:
	if failed:return
	room.update_snapshot(data,worker)
	if not last:
		room.eye_level(true)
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
		if role=="reconnected":
			for i in 2:
				var guest:Dictionary=room.diners.guests.get(party+"/"+str(i),{})
				expect(guest.get("sit")==1.,"Reconnect replayed a seated guest's entrance")
			print("Restored upper employee and diners")
	elif data.serverTime==last:
		# The manager's door and closing actions can share a timestamp.
		return
	else:expect(data.serverTime-last==1000,"Missing frame "+str(data.serverTime-last))
	last=int(data.serverTime)
	for i in 10:
		room.diners.animate(room,.1)
		room.coworkers.animate(room,.1)
		room._animate_players(.1)
		expect(is_equal_approx(room.actors[peer].actor.position.y,3.),"Upper employee moved to the wrong floor")
		for seat in 2:
			var g:Dictionary=room.diners.guests.get(party+"/"+str(seat),{})
			if not g:continue
			var level:float=g.actor.position.y
			check_ramp(g.actor.position,"guest")
			if level>.4 and level<2.6:
				flags[("leave" if g.leaving else "climb")+str(seat)]=true
			if g.sit==1.:
				expect(level>=2.99 and g.table==target,"Wrong seat")
				flags["seated"+str(seat)]=true
				if g.plate.visible:
					expect(g.plate.position.y>3. and g.plate.mesh!=null,"Plate below floor")
					flags.meal=true
				if g.cup.visible:
					expect(g.cup.position.y>3.,"Drink below floor")
					flags["glass"+str(seat)]=true
		for slot in data.dutySlots:
			if not room.coworkers.crew.has(slot.id):continue
			var c:Dictionary=room.coworkers.crew[slot.id]
			var y:float=c.actor.position.y
			check_ramp(c.actor.position,"crew")
			if y>.4 and y<2.6:
				if slot.npc.get("leadingPartyId")==party:flags.escort=true
				if c.has("serving"):flags.carry=true
			if slot.npc.get("activityId")=="host-busser-reset-sequence" and y==3. and c.actor.position.distance_to(room.placed[target].position)<1.75:
				flags.clear=true
	print("FRAME ",last)

func check_ramp(p:Vector3,who:String) -> void:
	if p.y<.01 or p.y>2.99:return
	expect(p.x>1.5 and p.x<3.,who+" crossed a stair rail")
	var error:=absf(p.y-clampf(5.5-p.z,0.,3.))
	if error>errors.get(who,0.):
		expect(error<.001,who+" skipped a landing "+str(p))
		errors[who]=error
