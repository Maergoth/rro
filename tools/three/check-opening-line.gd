extends SceneTree
## Local snapshot replay with production guest rigs, entrance and seats.
const Room=preload("res://scripts/iso_room.gd")
const Strip=preload("res://scripts/prep_strip.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var current_role_id:="manager"
var bootstrap:={"character":{"id":"lead"}}
var current_shift_id:="shift"
var room:=Room.new()
var strip:=Strip.new()
var data: Dictionary
var first:={"id":"a","size":2,"arrivedAt":1000}
var second:={"id":"b","size":3,"arrivedAt":181000}
var path: String

func _initialize() -> void:
	run.call_deferred()

func layout() -> Dictionary:
	var cells:=[]
	var walls:=[]
	var flags:=[]
	var objects:=[]
	for y in 16:
		for x in 24:
			cells.append({"x":x,"y":y,"surfaceId":"sealed-concrete" if x<15 else "rubber-kitchen"})
			flags.append(0)
			for side in ["north","south","west","east"]:
				if (y==0 and side=="north") or (y==15 and side=="south") or (x==0 and side=="west") or (x==23 and side=="east"):
					walls.append({"x":x,"y":y,"wallStyleId":"painted-plaster","edge":side,"openingType":"door" if y==0 and side=="north" and x==2 else "solid"})
	for place in [["host-stand",0,2],["table-two",4,1],["table-four",9,1],["booth",1,9],["plants",1,13],
		["range",16,3],["prep",20,5],["pass",15,6],["dish-machine",20,11],["service-station",15,10]]:
		objects.append({"id":place[0],"definitionId":place[0],"x":place[1],"y":place[2],"rotation":0})
	return {"width":24,"height":16,"cells":cells,"walls":walls,"objects":objects,
		"collision":{"width":24,"height":16,"cells":flags,"boxes":[[-.1,1.8,1.7,3.8],[3.9,.9,6.1,3.1],[8.9,.9,12.1,3.1]]},
		"entrance":{"x":2.5,"y":.5,"edge":"north"},"lot":{"area":"City","width":24,"height":16}}

func apply(at: int,line: Array) -> void:
	data.serverTime=at
	data.shift.openingQueue=line
	room.update_snapshot(data)
	strip.refresh(data)

func advance(seconds: float) -> void:
	for i in roundi(seconds*20):room.diners.animate(room,.05)

func check_waiting() -> bool:
	var a:Dictionary=room.diners.guests["a/0"]
	var b:Dictionary=room.diners.guests["a/1"]
	var c:Dictionary=room.diners.guests["b/0"]
	var axis:Vector3=a.actor.position.direction_to(b.actor.position)
	var faced:=false
	var phones:={}
	var staggered:=false
	for i in 420:
		room.diners.animate(room,.1)
		if not a.actor.position.is_equal_approx(a.wait) or not b.actor.position.is_equal_approx(b.wait):return false
		if a.actor.basis.z.normalized().dot(axis)>.9 and b.actor.basis.z.normalized().dot(-axis)>.9:faced=true
		var holding:=false
		for g in [a,b]:
			if g.has("phone") and g.phone.visible:
				if holding:return false
				holding=true
				if g.phone.position.y>1.1:phones[g.identity]=true
		if holding and not (c.has("phone") and c.phone.visible):staggered=true
		if faced and phones.size()==2 and staggered and holding:return true
	return false

func save(name:String) -> void:
	if DisplayServer.get_name()=="headless":return
	strip.size.y=strip.get_combined_minimum_size().y
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(path.path_join(name+".png"))!=OK:quit(1)

func run() -> void:
	path=OS.get_cmdline_user_args()[0]
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var page:=Control.new()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(page,Rect2(0,0,1600,900),Color("0a2941"))
	room.playable=true
	UI.place(page,room,Rect2(0,56,1600,844))
	room.set_process(false)
	UI.place(page,strip,Rect2(10,6,1580,43))
	strip.game=self
	strip.shift_id=current_shift_id
	data={"layout":layout(),"parties":[],"restaurant":{"ownerCharacterId":"lead","isNpc":true},
		"shift":{"id":"shift","prepUntil":301000,"state":"open","openedAt":1000,"closesAt":3601000}}
	apply(1000,[first])
	assert(strip.visible and strip.clock.text.contains("5:00"))
	assert(not strip.seating.visible and not strip.declare.visible and strip.can_edit_menu)
	current_role_id="server"
	strip.refresh(data)
	assert(not strip.can_edit_menu)
	current_role_id="manager"
	var diners=room.diners
	var lead=diners.guests["a/0"].actor
	var start: Vector3=lead.position
	advance(3.)
	assert(lead.position!=start and lead.position.z<0)
	apply(181000,[first,second])
	advance(3.)
	assert(diners.guests.size()==5 and strip.notice.text.begins_with("5 guests"))
	assert(strip.notice.text=="5 guests outside")
	data.proteinDrawer=[]
	data.drawers=[{"kind":"protein","items":[{"reserve":6}]}]
	strip.refresh(data)
	assert(strip.notice.text.contains("walk-in"))
	data.erase("drawers")
	data.erase("proteinDrawer")
	for g in diners.guests.values():
		assert(not g.has("tag") and not g.has("sign") and not g.has("stem"))
		assert(g.actor.position.z<0 and not g.table and not g.plate and not g.cup)
		assert(Rect2(0,0,room.size.x,room.size.y).has_point(room.project_to_floor(g.actor.position)))
	for i in 4:await process_frame
	await save("outside")
	if not check_waiting():
		push_error("The pair must face each other, take separate phone turns and stay in line")
		quit(1)
		return
	var before:Vector3=lead.position
	var next=diners.guests["b/0"].actor
	var old_spot:Vector3=next.position
	data.shift.prepUntil=null
	data.parties=[{"id":"a","kind":"npc","tableObjectId":"table-two","size":2,"specialGuest":"friend"}]
	apply(301000,[second])
	for id in ["a/0","a/1","b/0","b/1","b/2"]:
		var guest:Dictionary=diners.guests[id]
		assert(not guest.has("phone") or not guest.phone.visible)
	assert(diners.guests["a/0"].actor==lead and lead.position==before)
	assert(diners.guests["a/0"].special=="friend")
	advance(1.15)
	assert(lead.position.z>0 and next.position.z<0 and next.position!=old_spot)
	assert(not diners.guests["b/0"].has("tag"))
	await save("admitted")
	advance(9.)
	assert(diners.guests["a/0"].sit==1. and next.position.z<0)
	var visitor:Dictionary=diners.guests["a/0"]
	var mark:MeshInstance3D=visitor.sign
	assert(mark.visible and not visitor.has("tag") and not visitor.has("stem"))
	var paint:StandardMaterial3D=mark.mesh.surface_get_material(0)
	assert(not paint.no_depth_test and paint.albedo_color.a<.75 and paint.billboard_mode==BaseMaterial3D.BILLBOARD_ENABLED)
	var eye:=room.lens.global_transform
	room.eye_view=true
	room.lens.global_position=mark.global_position+Vector3.BACK
	var cell:=Vector2i(floori(mark.global_position.x*2.),floori(mark.global_position.z*2.)+1)
	var wall:={"x":cell.x,"y":cell.y,"edge":"north","openingType":"solid"}
	diners.sight_walls=[wall]
	diners._place_star(room,visitor)
	assert(not mark.visible)
	wall.openingType="door"
	diners._place_star(room,visitor)
	assert(mark.visible)
	room.eye_view=false
	room.lens.global_transform=eye
	data.parties.append({"id":"b","kind":"npc","tableObjectId":"table-four","size":3})
	apply(311000,[])
	assert(not strip.visible)
	advance(12.)
	assert(diners.guests["b/0"].actor==next and diners.guests["b/0"].sit==1.)
	assert(diners.guests["b/0"].special=="")
	data.parties=[]
	apply(340000,[])
	advance(20.)
	assert(diners.guests.is_empty())
	data.shift.merge({"seatingLeadMinutes":30,"lastSeatingMinutes":0,"lastSeatingReached":true,"seatingLocked":true,"seatingLimit":0},true)
	strip.refresh(data)
	assert(strip.visible and strip.clock.text=="Last seating" and not strip.seating.visible)
	data.restaurant.isNpc=false
	data.balance={"covers":0,"salesCents":0,"costCents":0,"serviceCents":0,"prepaidCents":0,"cashAfterCents":0,"cashCents":0,"loanCents":0}
	strip.expanded=true
	strip.refresh(data)
	assert(strip.plan.visible and not strip.seating.visible)
	data.shift.manualClose=true
	data.balance.merge({"wagesCents":390,"npcWagesCents":812})
	strip.refresh(data)
	assert(not strip.plan.stop.visible and strip.plan.figures["Crew pay"].text=="$3.90")
	assert(strip.plan.figures["NPC pay"].text=="$8.12")
	data.shift.manualClose=false
	strip.refresh(data)
	assert(strip.plan.stop.visible and not strip.plan.figures["Crew pay"].get_parent().visible)
	for minutes in [0,2,5]:
		assert(strip.plan.options[minutes].text=="%d min"%(30+minutes) and strip.plan.options[minutes].disabled)
	data.shift.merge({"lastSeatingMinutes":2,"seatingLocked":false},true)
	strip.refresh(data)
	assert(strip.seating.visible and not strip.limits[8].disabled and strip.notice.text.contains("30 min"))
	assert(strip.plan.options[2].disabled and not strip.plan.options[0].disabled)
	data.shift.merge({"lastSeatingMinutes":0,"lastSeatingReached":false,"seatingLimit":8},true)
	strip.expanded=false
	data.canDeclareTraining=true
	data.shift.prepUntil=301000
	apply(183000,[first,second])
	assert(strip.seating.visible and strip.declare.visible and strip.can_edit_menu)
	assert(diners.guests.size()==5 and diners.guests["a/0"].path.is_empty())
	var late=diners.guests["a/0"].actor
	assert(late.position.z<0)
	var angle:=room.angle
	room.key_input(KEY_E)
	apply(200000,[first,second])
	assert(room.angle!=angle and late==diners.guests["a/0"].actor)
	data.shift.closedTraining=true
	apply(201000,[])
	advance(1.)
	assert(late.position.z<0)
	advance(9.)
	assert(diners.guests.is_empty() and not strip.seating.visible)
	print("Verified opening line, NPC and owner clocks, two admissions, persistent actors, late join, final seating and closed training")
	quit()
