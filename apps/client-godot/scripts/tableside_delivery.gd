extends "res://scripts/table_delivery.gd"
## The working load uses the same cached meshes and placements as the
## worker's hands. Only this server's camera and prop positions change.
const TableCamera=preload("res://scripts/table_camera.gd")
var camera:=TableCamera.new()
var activity
var room
var view
var stage:Node3D
var platter:MeshInstance3D
var items:={}
var others:Array[MeshInstance3D]=[]
var prompt:Label
var covered:={}
var to_local_ui:=Transform2D.IDENTITY
var under_mouse:=-1
var closed:=false

static func can_open(game,task:Dictionary) -> bool:
	if not task.get("partyId") or task.get("challengeKind")!="tray":return false
	var ctx:Dictionary=task.context
	if ctx.get("practice") or ctx.get("guestChallenge") or not game.latest_snapshot.get("layout",{}).get("walkToWork"):return false
	if not (ctx.get("drinkCarried") or int(task.get("phaseIndex",0))>0 or (task.get("challenge") and task.challenge.get("recipe",{}).has("serving"))):return false
	if not is_instance_valid(game.current_floor):return false
	var scene=game.current_floor.get("iso")
	return is_instance_valid(scene) and is_instance_valid(scene.lens) and scene.lens.is_inside_tree()

func setup(challenge:Dictionary,phase:int) -> void:
	activity=get_parent()
	room=activity.game.current_floor
	view=room.iso
	_game=challenge
	_phase=phase
	ticket=challenge.recipe
	food=challenge.parts
	_prepare_handoffs(challenge)
	var task:Dictionary=activity.last_seen
	var data:Dictionary=activity.game.latest_snapshot
	instruction="Drag each item to a guest. Each handoff is final."
	prompt=UI.text(self,Rect2(306,811,748,55),instruction,19,PAPER,720,HORIZONTAL_ALIGNMENT_CENTER)
	prompt.add_theme_stylebox_override("normal",UI.box(INK,Color.TRANSPARENT,26))
	carry=UI.button(self,Rect2(1065,811,227,55),"Keep tray",activity.return_ticket,19)
	UI.skin(carry,SEA,SEA,Color("13908b"),26)
	stage=Node3D.new()
	stage.name="TableDelivery"
	view.room.add_child(stage)
	stage.hide()
	tree_exiting.connect(restore)
	if not _settings(data,task.partyId) or not _load_items(data,task):
		# Do not send a choice for a table which has disappeared in transit.
		_unavailable.call_deferred()
		return
	room.set_meta("placing_menus",true)
	camera.focus(view,room.local_id,by_seat)
	_caption()

func _unavailable() -> void:
	if closed or activity.finished:return
	activity.game.show_status("The table or tray has changed. Return to the table to try again.")
	activity.close()

func _settings(data:Dictionary,party_id:String) -> bool:
	var patrons:={}
	for party in data.get("parties",[]):
		if party.id!=party_id:continue
		if party.get("guestCharacterId"):patrons[1]=party.guestCharacterId
		for diner in party.get("guestSeats",[]):patrons[int(diner.seat)]=diner.characterId
		break
	for guest in guests:
		var seat:=int(guest.seat)
		var npc:Dictionary=view.diners.guests.get(party_id+"/"+str(seat-1),{})
		var setting:={}
		var aim:Transform3D
		if is_instance_valid(npc.get("plate")) and is_instance_valid(npc.get("cup")):
			aim=npc.aim
			setting={"plate":npc.plate.global_transform,"drink":view.room.global_transform*npc.cup.rest,
				"props":{"plate":npc.plate,"drink":npc.cup}}
		else:
			# Visiting players choose their own chair. Match guest_view's
			# place setting, including booths with a glass on the left.
			var chair:Dictionary=view.actors.get(patrons.get(seat,""),{}).get("seat",{})
			if not is_instance_valid(chair.get("model")):return false
			aim=chair.aim
			var world:Transform3D=view.room.global_transform*aim
			var offset:=preload("res://scripts/guest_view.gd").positions(chair)
			setting={"plate":world*offset.plate,"drink":world*offset.drink,"props":chair.get("props",{})}
		setting.face=view.room.to_global(aim.origin+Vector3.UP*1.18)
		by_seat[seat]=setting
	return not by_seat.is_empty()

func _load_items(data:Dictionary,task:Dictionary) -> bool:
	var held:Dictionary=view.serving_trays.loads(data).get(room.local_id,{})
	var ctx:Dictionary=held.get("ctx",task.context).duplicate()
	# A resumed ticket needs its earlier dishes for seat correction. Leave
	# other tickets' already-served items off this tray.
	var ids:Array=ctx.get("ticketIds",[])
	if ids:
		ctx.handedOut=ctx.handedOut.duplicate()
		for i in ids.size():
			if ids[i]==task.id:ctx.handedOut[i]=0
	else:ctx.handedOut=[]
	platter=view.serving_trays.make_load(stage,held.get("meal",task.context),ctx)
	var style:String=ctx.get("traySize","large")
	camera.tray_radius=view.serving_trays.radius_for(style) if style else .17 if food[0].kind=="plate" else .105
	for node in platter.get_children():
		if node.get_meta("task_id",task.id)!=task.id:
			others.append(node)
			continue
		var i:=int(node.get_meta("ticket_index",node.get_meta("index")))
		items[i]={"node":node,"rest":node.transform}
	# An earlier handoff may have freed space for another ticket.
	# Those items are absent from the carrier but still belong on the table.
	if ids and items.size()<food.size():
		var missing:MeshInstance3D=view.serving_trays.make_load(stage,{},task.context.merged({"handedOut":[]},true))
		for node in missing.get_children():
			var i:=int(node.get_meta("index"))
			if not items.has(i) and i<placements.size() and placements[i]:
				node.reparent(platter,false)
				items[i]={"node":node,"rest":node.transform}
		missing.free()
	for i in food.size():
		if not items.has(i) or (placements[i] and not by_seat.has(placements[i])):return false
	return items.size()==food.size()

func set_orders(_rows:Array,_id:String,_server_time:int) -> void:
	# Floor snapshots may arrive between mouse down and mouse up.
	set_process(true)

func _screen(p:Vector3) -> Vector2:
	return to_local_ui*view.project_to_floor(p)

func _item_center(node:MeshInstance3D) -> Vector2:
	return _screen(node.to_global(node.get_aabb().get_center()))

func _radius(node:MeshInstance3D) -> float:
	var box:=node.get_aabb()
	return maxf(15.,_item_center(node).distance_to(_screen(node.to_global(box.get_center()+Vector3.RIGHT*box.size.x*.5))))

func source_at(i:int) -> Vector2:
	return _item_center(items[i].node)

func mat(seat:int) -> Vector2:
	return _screen(by_seat[seat].plate.origin)

func _at(p:Vector2) -> int:
	var found:=0
	var best:=INF
	for seat in by_seat:
		var s:Dictionary=by_seat[seat]
		var plate:=mat(seat)
		var radius:=clampf(plate.distance_to(_screen(s.plate.origin+camera.axes.x*.23)),18.,78.)
		var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,plate,_screen(s.face)))
		d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,plate,_screen(s.drink.origin))))
		if d<radius and d<best:
			best=d
			found=seat
	return found

func _pick_item(p:Vector2) -> int:
	var best:=INF
	var hit:=-1
	for i in food.size():
		if placements[i]:continue
		var d:=_hit_distance(p,items[i].node)
		if d<best:
			best=d
			hit=i
	for node in others:
		if _hit_distance(p,node)<best:return -2
	return hit

func _hit_distance(p:Vector2,node:MeshInstance3D) -> float:
	# Tall glasses near the edge of the lens have a visible side. A grab
	# can land anywhere from the base to the rim, just as when loading.
	var box:=node.get_aabb()
	var h:=Vector3.UP*box.size.y*.5
	var foot:=_screen(node.to_global(box.get_center()-h))
	var rim:=_screen(node.to_global(box.get_center()+h))
	var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,foot,rim))
	return d if d<=_radius(node)+5. else INF

func _cover(seat:int,kind:String) -> void:
	# A snapshot may already show a served dish underneath our moving
	# one. Preserve the diner's visibility and animation state on exit.
	var prop:MeshInstance3D=by_seat[seat].props.get(kind)
	if is_instance_valid(prop) and not covered.has(prop):
		covered[prop]=prop.layers
		prop.layers=0

func _pose_items() -> void:
	platter.global_transform=camera.tray_pose()
	for i in food.size():
		var node:MeshInstance3D=items[i].node
		var seat:int=placements[i]
		if seat:
			var kind:String=food[i].kind
			var pose:Transform3D=by_seat[seat][kind]
			_cover(seat,kind)
			if correcting and correcting[i]!=seat:
				var dest:Transform3D=by_seat[correcting[i]][kind]
				_cover(correcting[i],kind)
				var side:=Vector3.UP.cross(dest.origin-pose.origin).normalized()
				pose=pose.interpolate_with(dest,progress)
				pose.origin+=(Vector3.UP*.16+side*.13)*sin(PI*progress)
			node.global_transform=pose
		elif i==source:
			var pixel:Vector2=(to_local_ui.affine_inverse()*cursor)/view.size*Vector2(view.viewport_3d.size)
			var point:Vector3=view.lens.project_position(pixel,camera.tray_depth*.92)
			node.global_position=point-node.global_basis*node.get_aabb().get_center()
		else:node.transform=items[i].rest

func _process(delta:float) -> void:
	if closed or not camera.active:return
	camera.update(delta)
	if not camera.active or not is_instance_valid(stage):
		_unavailable()
		return
	if not camera.settled:return
	stage.show()
	to_local_ui=get_global_transform_with_canvas().affine_inverse()*view.get_global_transform_with_canvas()
	_pose_items()
	if source>=0:
		hover=_available_seat(cursor)
		queue_redraw()

func _caption(note:="") -> void:
	carry.disabled=_done or source>=0
	if _done:
		prompt.text="Saving…"
		return
	carry.text="Save and leave" if started_serving() else "Keep tray"
	var text:String=instruction
	if note:text=note
	elif source>=0 or under_mouse>=0:
		var row:Dictionary=food[source if source>=0 else under_mouse]
		text=row.label
		if row.get("side") and not text.contains(row.side):text+="  ·  "+row.side
	elif under_mouse==-2:text="This drink is for another table."
	prompt.text="%d left    ·    %s"%[placements.count(0),text]
	mouse_default_cursor_shape=CURSOR_DRAG if source>=0 else CURSOR_POINTING_HAND if under_mouse>=0 else CURSOR_ARROW
	queue_redraw()

func _verify_drink(seat:int) -> String:
	var task:Dictionary=activity.last_seen
	if not task.context.get("looseBar"):return ""
	var bar:Dictionary=activity.game.latest_snapshot.get("bar",{})
	# A drink can be mixed before an order and taken off the menu during
	# the walk to the table. Check the original recipe in either list.
	var alcohol:=false
	for item in bar.get("menu",[])+bar.get("offMenu",[]):
		if item.id==task.context.get("drinkId"):
			alcohol=item.alcoholic
			break
	if not alcohol:return ""
	for check in bar.get("ids",[]):
		if check.partyId==task.partyId and int(check.seat)==seat:
			if int(check.age)<21:return "Under 21. Offer a nonalcoholic drink."
			# The server accounts for any second drink already on order.
			return ""
	activity.inspect_seat(seat)
	return "Check ID before handing over the glass."

func _gui_input(event:InputEvent) -> void:
	if closed or _done or not camera.settled or is_instance_valid(activity.inspection):return
	if event is InputEventMouseMotion:
		cursor=event.position
		if source>=0:
			hover=_available_seat(cursor)
			_pose_items()
			queue_redraw()
		else:
			under_mouse=_pick_item(cursor)
			_caption()
		accept_event()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		cursor=event.position
		var note:=""
		if event.pressed:
			under_mouse=_pick_item(cursor)
			if under_mouse>=0:source=under_mouse
		elif source>=0:
			var seat:=_available_seat(cursor)
			if not seat:note="Already served here." if _at(cursor) else "Drop on a guest or their place setting."
			elif food[source].kind=="drink":note=_verify_drink(seat)
			under_mouse=-1
			_handoff(0 if note else seat)
		_pose_items()
		_caption(note)
		accept_event()

func _draw() -> void:
	if closed or not camera.settled or _done:return
	if source>=0 and hover:
		var point:=_screen(by_seat[hover][food[source].kind].origin)
		var radius:=clampf(point.distance_to(_screen(by_seat[hover][food[source].kind].origin+camera.axes.x*.18)),17.,64.)
		draw_arc(point,radius,0.,TAU,48,INK,7.,true)
		draw_arc(point,radius,0.,TAU,48,Color("72edd5"),4.,true)
	elif source<0 and under_mouse>=0:
		draw_arc(source_at(under_mouse),_radius(items[under_mouse].node)+4.,0.,TAU,48,PAPER,3.,true)

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:cancel_drag()

func cancel_drag() -> void:
	if closed or source<0:return
	source=-1
	under_mouse=-1
	hover=0
	_caption()

func show_receipt(report:String,data:Dictionary) -> void:
	carry.hide()
	prompt.hide()
	activity.footer.reparent(activity,false)
	activity.footer.position=Vector2(304,756)
	activity.result.text="Moving the order to the right seats…" if correcting else "Table served"
	if data.get("remake"):activity.result.text="Remake requested"
	if report and not activity.effect.text:activity.effect.text=report
	if correcting:
		activity.countdown.reparent(activity.footer,false)
		activity.countdown.position=Vector2(761,32)
		activity.countdown.add_theme_color_override("font_color",PAPER)

func restore() -> void:
	if closed:return
	closed=true
	camera.finish()
	for prop in covered:
		if is_instance_valid(prop):prop.layers=covered[prop]
	if is_instance_valid(stage):
		stage.hide()
		stage.queue_free()
	if is_instance_valid(room) and room.has_meta("placing_menus"):room.remove_meta("placing_menus")
